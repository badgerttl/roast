#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build/RoastCheck.app/Contents/MacOS
swiftc -D ROAST_TEST -module-cache-path .build/cache Sources/{Core,Cup,Power,Model,Views}.swift Roast/*.swift Tests/RoastChecks.swift -o .build/RoastCheck.app/Contents/MacOS/RoastCheck
sed 's/Brew/RoastCheck/g' Info.plist > .build/RoastCheck.app/Contents/Info.plist
codesign -fs - .build/RoastCheck.app
.build/RoastCheck.app/Contents/MacOS/RoastCheck
