#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build
clang -mmacosx-version-min=14.0 -std=c11 -O3 -Wall -Wextra -c Sources/Capture/Crop.c -o Build/Crop.o
swiftc -O -whole-module-optimization -swift-version 5 -target arm64-apple-macosx14.0 \
  -module-cache-path Build/SwiftCache -import-objc-header Sources/Capture/Crop.h \
  Sources/Parameters.swift Sources/Capture/{FaceFrame,Expressions,Tracker}.swift \
  Tests/{Fixture,Inspect}.swift Build/Crop.o -o Build/InspectEngine
