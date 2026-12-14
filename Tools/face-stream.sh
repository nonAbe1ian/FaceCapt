#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build/ExpressionFixtures
clang -mmacosx-version-min=14.0 -std=c11 -O3 -Wall -Wextra -c Sources/Capture/Crop.c -o Build/CropStream.o
swiftc -O -assert-config Debug -whole-module-optimization -swift-version 5 -target arm64-apple-macosx14.0 \
    -module-cache-path Build/SwiftCache -import-objc-header Sources/Capture/Crop.h \
    Sources/*.swift Sources/Capture/{FaceFrame,Expressions,Tracker,Measurements,Solver}.swift \
    Tests/{ExpressionStream,ExpressionSheets}.swift Build/CropStream.o -o Build/ExpressionStream
if [[ "${1:-}" == "--run" ]]; then Build/ExpressionStream "$(command -v ffmpeg)"; fi
