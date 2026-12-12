#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build/individual-tests
sed 's/^app.run()$/try! checkUtility()/' Individual/main.swift > .build/individual-tests/main.swift
for name in Pulse Beacon Grove Steep Scratch Chord; do
    case "$name" in
        Pulse|Beacon) sources=(Individual/Monitor.swift Roast/Metrics.swift) ;;
        Scratch) sources=(Individual/Scratch.swift Individual/Conversions.swift) ;;
        Grove) sources=("Individual/$name.swift") ;;
        Steep) sources=(Individual/Steep.swift Roast/Alarm.swift) ;;
        Chord) sources=(Individual/Chord.swift Roast/Shortcuts.swift) ;;
    esac
    binary=".build/individual-tests/${name}Check.app/Contents/MacOS/${name}Check"
    mkdir -p "$(dirname "$binary")"
    flag=$(echo "$name" | tr '[:lower:]' '[:upper:]')
    swiftc -D "$flag" -module-cache-path .build/cache .build/individual-tests/main.swift "${sources[@]}" Tests/IndividualChecks.swift -o "$binary"
    sed "s/Brew/${name}Check/g" Info.plist > "$(dirname "$binary")/../Info.plist"
    codesign -fs - ".build/individual-tests/${name}Check.app"
    "$binary"
done
