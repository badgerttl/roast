#!/bin/bash
set -eu
cd "$(dirname "$0")"
dir=.build/center
mkdir -p "$dir/Check.app/Contents/MacOS"
sed '/^importTools()$/d;s/^app.run()$/verifyCenter()/' Center/main.swift > "$dir/main.swift"
sed 's/Brew/Check/g' Info.plist > "$dir/Check.app/Contents/Info.plist"
swiftc -module-cache-path .build/cache Sources/{Core,Cup,Power,Model,Views}.swift -D CENTER -D BEACON Roast/{Alarm,Metrics,Shortcuts,Sound}.swift Individual/{Monitor,Chord,Steep,Scratch,Conversions,Grove}.swift Center/Activity.swift Tests/CenterChecks.swift "$dir/main.swift" -o "$dir/Check.app/Contents/MacOS/Check"
codesign -fs - "$dir/Check.app"
"$dir/Check.app/Contents/MacOS/Check"
