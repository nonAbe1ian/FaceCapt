#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build
clang -mmacosx-version-min=14.0 -std=c99 -O3 -c Sources/Renderer/Purism.c -o Build/Purism.o
swiftc -O -whole-module-optimization -swift-version 5 -target arm64-apple-macosx14.0 \
  -module-cache-path Build/SwiftCache -import-objc-header Sources/Renderer/Bridge.h \
  Sources/*.swift Sources/Renderer/*.swift Tests/GPUProof.swift Tests/MetalInspect.swift \
  Build/Purism.o -o Build/InspectRender
