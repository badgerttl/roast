#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build/cache
if [ "$#" -eq 0 ]; then set -- Pulse Beacon Grove Brew Steep Scratch Chord; fi
mkdir -p .build/icons
cp Artwork/Individual.swift .build/icons/main.swift
swiftc -module-cache-path .build/cache .build/icons/main.swift Artwork/Steep.swift -o .build/IndividualIcons
for name in "$@"; do
    case "$name" in
        Pulse) sources=(Individual/Monitor.swift Roast/Metrics.swift) ;;
        Beacon) sources=(-D BEACON Individual/Monitor.swift Roast/Metrics.swift) ;;
        Brew) ./build.sh; sources=() ;;
        Scratch) sources=(Individual/Scratch.swift Individual/Conversions.swift) ;;
        Grove) sources=("Individual/$name.swift") ;;
        Steep) sources=(Individual/Steep.swift Roast/Alarm.swift) ;;
        Chord) sources=(Individual/Chord.swift Roast/Shortcuts.swift) ;;
        *) echo "Unknown app $name" >&2; exit 1 ;;
    esac
    bundle="$name.app/Contents"
    mkdir -p "$bundle/MacOS"
    if [ "$name" != Brew ]; then
    swiftc -target "$(uname -m)-apple-macos14.0" -module-cache-path .build/cache Individual/main.swift "${sources[@]}" -o ".build/$name"
    mv -f ".build/$name" "$bundle/MacOS/$name"
    sed "s/Brew/$name/g" Info.plist > "$bundle/Info.plist"
    fi
    .build/IndividualIcons "$name"
    mkdir -p "$bundle/Resources"
    iconutil -c icns ".build/$name.iconset" -o "$bundle/Resources/$name.icns"
    plutil -insert CFBundleIconFile -string "$name.icns" "$bundle/Info.plist"
    ./sign-app.sh "$name.app"
done
