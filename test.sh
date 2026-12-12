#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build
swiftc -module-cache-path .build/cache Sources/Core.swift Sources/Power.swift Tests/main.swift -o .build/tests
.build/tests
