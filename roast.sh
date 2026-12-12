#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/cache
sources=(Sources/{Core,Cup,Power,Model,Views}.swift Roast/{Alarm,Metrics,Shortcuts,Sound}.swift
         Individual/{Monitor,Chord,Steep,Scratch,Conversions,Grove}.swift Center/Activity.swift Center/main.swift)
case "${1:-}" in
  "") architectures=("$(uname -m)"); bundle=Roast.app; flags=(-Onone) ;;
  --universal) architectures=(arm64 x86_64); bundle=.build/universal/Roast.app; flags=(-O) ;;
  *) echo "Usage: ./roast.sh [--universal]" >&2; exit 2 ;;
esac
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
binaries=()
for arch in "${architectures[@]}"; do
  echo "Building Roast for $arch"
  binary=".build/Roast-$arch"
  if [[ "$bundle" == Roast.app ]]; then binary=".build/Roast-local"; fi
  swiftc -target "$arch-apple-macos14.0" -module-cache-path .build/cache -D CENTER -D BEACON \
    "${flags[@]}" "${sources[@]}" -o "$binary"
  binaries+=("$binary")
done
if [[ ${#binaries[@]} == 1 ]]; then
  mv -f "${binaries[0]}" "$bundle/Contents/MacOS/Roast"
else
  lipo -create "${binaries[@]}" -output "$bundle/Contents/MacOS/Roast"
fi
sed 's/Brew/Roast/g' Info.plist > "$bundle/Contents/Info.plist"
cp Artwork/Roast.icns "$bundle/Contents/Resources/RoastBean.icns"
rm -f "$bundle/Contents/Resources/Roast.icns"
plutil -insert CFBundleIconFile -string RoastBean.icns "$bundle/Contents/Info.plist"
./sign-app.sh "$bundle"
