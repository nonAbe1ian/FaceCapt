#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
sdk="$PWD/FaceCapt.app/Contents/Frameworks"
swiftc -O -module-cache-path Build/SwiftCache -F "$sdk" -framework FaceCaptKit \
    -Xlinker -rpath -Xlinker "$sdk" Tests/FaceSignals.swift Windows/Signals.swift -o Build/Windows/Signals
Build/Windows/Signals | node Windows/signals.cjs
