#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
mkdir -p Build/SwiftCache Review
clang -c -O3 -mmacosx-version-min=14.0 Sources/Capture/Crop.c -o Build/CropHands.o
SWIFTC=(swiftc -O -assert-config Debug -whole-module-optimization -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path Build/SwiftCache)
"${SWIFTC[@]}" Sources/Capture/Hands.swift Tests/HandFixture.swift -o Build/HandFixture
"${SWIFTC[@]}" -enable-library-evolution -I Sources/Native Sources/*.swift Sources/Capture/*.swift Tests/HandStream.swift Build/CropHands.o -o Build/HandStream
if [[ "${1:-}" == "--run" ]]; then
    Build/HandFixture Build/HandFixtures/*.jpg Build/Fixtures/portrait.jpg Editable/Layers/{FingerHeartR,PeaceR,PalmR,HeartHands}.png
    Build/HandStream
fi
