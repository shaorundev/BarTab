#!/bin/bash
# Builds BarTab.app (ad-hoc signed) and a zip ready for a GitHub release.
#
#   scripts/build-app.sh             this Mac's architecture, fast
#   scripts/build-app.sh --universal Apple Silicon + Intel, what releases ship
#
# Output: build/BarTab.app, build/BarTab-<version>.zip, build/BarTab-<version>.zip.sha256
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
BUNDLE_ID=${BUNDLE_ID:-io.github.bartab.BarTab}
eval "$(scripts/version.sh)"

archs=("$(uname -m)")
[ "${1:-}" = "--universal" ] && archs=(arm64 x86_64)

bins=()
for arch in "${archs[@]}"; do
  echo "==> building $arch"
  swift build -c release --product BarTab --triple "$arch-apple-macosx14.0"
  bins+=(".build/$arch-apple-macosx/release/BarTab")
done

app=build/BarTab.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
lipo -create "${bins[@]}" -output "$app/Contents/MacOS/BarTab"
sed -e "s/__BUNDLE_ID__/$BUNDLE_ID/" \
    -e "s/__MARKETING_VERSION__/$MARKETING_VERSION/" \
    -e "s/__BUILD_NUMBER__/$BUILD_NUMBER/" \
    -e "s/__DISPLAY_VERSION__/$DISPLAY_VERSION/" \
    Resources/Info.plist > "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$app/Contents/PkgInfo"
plutil -lint "$app/Contents/Info.plist" >/dev/null

# Ad-hoc signature: no certificate needed; required for the binary to run on Apple Silicon.
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"

zip="build/BarTab-$DISPLAY_VERSION.zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
(cd build && shasum -a 256 "$(basename "$zip")" > "$(basename "$zip").sha256")
echo "==> $app ($DISPLAY_VERSION, build $BUILD_NUMBER, ${archs[*]})"
echo "==> $zip"
