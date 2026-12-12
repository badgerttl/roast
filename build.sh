#!/bin/bash
set -eu
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
mkdir -p .build Brew.app/Contents/MacOS
swiftc -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o .build/Brew
mv -f .build/Brew Brew.app/Contents/MacOS/Brew
cp Info.plist Brew.app/Contents/
./sign-app.sh "Brew.app"
