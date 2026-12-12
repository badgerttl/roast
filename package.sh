#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
app=.build/universal/Roast.app
case "${1:-}" in
  "") tag=preview ;;
  --release)
    : "${DEVELOPER_ID_APPLICATION:?Set DEVELOPER_ID_APPLICATION to a Developer ID Application signing identity}"
    : "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool Keychain profile}"
    tag=release ;;
  *) echo "Usage: ./package.sh [--release]" >&2; exit 2 ;;
esac
mkdir -p dist
MAC_SIGNING_IDENTITY=- ./roast.sh --universal
architectures=$(lipo -archs "$app/Contents/MacOS/Roast")
for required in arm64 x86_64; do
  [[ " $architectures " == *" $required "* ]] || { echo "Missing $required" >&2; exit 1; }
done
if [[ "$tag" == release ]]; then
  codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID_APPLICATION" "$app"
  ditto -c -k --keepParent "$app" .build/notarize.zip
  xcrun notarytool submit .build/notarize.zip --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
  spctl --assess --type execute "$app"
fi
codesign --verify --strict --all-architectures "$app"
name="Roast-$version-macOS-universal-$tag.zip"
ditto -c -k --keepParent --norsrc "$app" ".build/$name"
verify=$(mktemp -d .build/package-check.XXXXXX)
trap 'rm -rf "$verify"' EXIT
ditto -x -k ".build/$name" "$verify"
codesign --verify --strict --all-architectures "$verify/Roast.app"
if [[ "$tag" == release ]]; then xcrun stapler validate "$verify/Roast.app"; fi
mv -f ".build/$name" "dist/$name"
(cd dist && shasum -a 256 "$name" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
echo "Created dist/$name"
