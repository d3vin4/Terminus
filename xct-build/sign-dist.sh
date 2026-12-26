#!/usr/bin/env bash
# Sign Terminus IPA with an Apple Distribution / Ad Hoc / Enterprise certificate.
# Usage: ./sign-dist.sh DIST.p12 PASSWORD DIST.mobileprovision [bundle-id] [out.ipa]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
P12="${1:?p12}"; PASSWORD="${2:?password}"; PROV="${3:?mobileprovision}"
BUNDLE="${4:-com.xct.probe2}"
OUT="${5:-$ROOT/Terminus-dist.ipa}"
ZS="$PREFIX/share/xct/tools/zsign/bin/zsign"
TMP="$(mktemp -d "$PREFIX/tmp/terminus-sign.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

openssl cms -verify -noverify -inform DER -in "$PROV" -out "$TMP/profile.plist" >/dev/null 2>&1 \
  || openssl smime -verify -noverify -inform DER -in "$PROV" -out "$TMP/profile.plist" >/dev/null 2>&1
python3 - "$TMP/profile.plist" "$TMP/ent.plist" "$BUNDLE" <<'PY'
import plistlib, sys
prof = plistlib.load(open(sys.argv[1], "rb"))
ent = dict(prof.get("Entitlements", {}))
bundle = sys.argv[3]
appid = ent.get("application-identifier", "")
team = ent.get("com.apple.developer.team-identifier") or (appid.split(".", 1)[0] if "." in appid else "")
ent["application-identifier"] = f"{team}.{bundle}" if team else appid
groups = ent.get("keychain-access-groups")
if isinstance(groups, list):
    ent["keychain-access-groups"] = [
        f"{team}.{bundle}" if isinstance(g, str) and g.endswith(".*") else g for g in groups
    ]
# Distribution builds must not carry get-task-allow.
ent.pop("get-task-allow", None)
ent["get-task-allow"] = False
plistlib.dump(ent, open(sys.argv[2], "wb"), fmt=plistlib.FMT_XML)
print("bundle:", ent.get("application-identifier"), "get-task-allow:", ent["get-task-allow"])
PY

rm -rf "$TMP/stage" && mkdir -p "$TMP/stage/Payload"
cp -R "$ROOT/work/build/out/src.app" "$TMP/stage/Payload/Terminus.app"
mv "$TMP/stage/Payload/Terminus.app/src" "$TMP/stage/Payload/Terminus.app/Terminus"
cp "$ROOT/../resources/"*.hwx "$TMP/stage/Payload/Terminus.app/"
python3 - "$TMP/stage/Payload/Terminus.app/Info.plist" "$BUNDLE" <<'PY'
import plistlib, sys
p = sys.argv[1]; d = plistlib.load(open(p, "rb"))
d["CFBundleExecutable"] = "Terminus"; d["CFBundleIdentifier"] = sys.argv[2]
d["CFBundleName"] = "Terminus"; d["CFBundleDisplayName"] = "Terminus"
plistlib.dump(d, open(p, "wb"))
PY
"$ZS" -k "$P12" -p "$PASSWORD" -m "$PROV" -b "$BUNDLE" -e "$TMP/ent.plist" -o "$OUT" "$TMP/stage" >/dev/null 2>&1
echo "signed -> $OUT ($(wc -c < "$OUT") bytes)"
