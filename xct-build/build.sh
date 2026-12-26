#!/usr/bin/env bash
# Build Terminus IPA on Termux/Android (xct) with proper -lcompression link.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
SDK="$PREFIX/share/xct-sdks/iPhoneOS26.5.sdk"
cd "$ROOT"
~/Xcode-termux/xct clean >/dev/null 2>&1
ZSIGN_BIN="$PREFIX/share/xct/tools/zsign/bin/zsign" \
  ~/Xcode-termux/xct build --p12 "$PREFIX/share/xct/private/cert/cert.p12" \
  --p12-password 'P12Apple.com' \
  --provision "$PREFIX/share/xct/private/cert/cert.mobileprovision" \
  -o Terminus.ipa
# xct doesn't link -lcompression; relink the final Mach-O against the SDK tbd.
rm -f work/build/obj/compression_stub.c.o
clang++ -target arm64-apple-ios14.0 -isysroot "$SDK" -fuse-ld=lld -O0 \
  -Qunused-arguments work/build/obj/*.o \
  -o work/build/out/src.app/src -lcompression
ldid -S work/build/out/src.app/src
"$ROOT/package.sh" "${BUNDLE_ID:-com.xct.probe2}" "$ROOT/../Terminus-iphone12,5-24A437-unsigned.ipa"
echo "linked $(wc -c < work/build/out/src.app/src) bytes"
