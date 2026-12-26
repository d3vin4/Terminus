#!/usr/bin/env bash
# Package Terminus.app from work/build/out/src.app with full Info.plist + resources.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
BUNDLE="${1:-com.xct.probe2}"
OUT="${2:-$ROOT/../Terminus-iphone12,5-24A437-unsigned.ipa}"
rm -rf stage && mkdir -p stage/Payload/Terminus.app
cp -R work/build/out/src.app/* stage/Payload/Terminus.app/
mv stage/Payload/Terminus.app/src stage/Payload/Terminus.app/Terminus
cp ../resources/*.hwx stage/Payload/Terminus.app/
python3 - "$ROOT/../src/info.plist" "$ROOT/work/build/out/src.app/Info.plist" \
          "$ROOT/stage/Payload/Terminus.app/Info.plist" "$BUNDLE" <<'PY'
import plistlib, sys
src = plistlib.load(open(sys.argv[1], "rb"))
built = plistlib.load(open(sys.argv[2], "rb"))
out = dict(src)
# keep xct platform keys, merge our full Terminus plist on top
for k, v in built.items():
    if k.startswith("DT") or k == "MinimumOSVersion":
        out.setdefault(k, v)
out["CFBundleExecutable"] = "Terminus"
out["CFBundleIdentifier"] = sys.argv[4]
out["CFBundleName"] = "Terminus"
out["CFBundleDisplayName"] = "Terminus"
out["CFBundleDevelopmentRegion"] = "en"
out["CFBundleShortVersionString"] = "1.0"
out["CFBundleVersion"] = "1"
assert "UIApplicationSceneManifest" in out, "scene manifest missing"
plistlib.dump(out, open(sys.argv[3], "wb"), fmt=plistlib.FMT_XML)
print("Info.plist keys:", len(out), "scene:", "TerminusSceneDelegate" in str(out["UIApplicationSceneManifest"]))
PY
ldid -S stage/Payload/Terminus.app/Terminus
python3 - "$ROOT/stage" "$OUT" <<'PY'
import os, sys, zipfile
root, out = sys.argv[1], sys.argv[2]
app = os.path.join(root, "Payload", "Terminus.app")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("Payload/", b"")
    for dp, _, fs in os.walk(app):
        for f in fs:
            p = os.path.join(dp, f)
            z.write(p, os.path.relpath(p, root))
print("packed", out, os.path.getsize(out))
PY
