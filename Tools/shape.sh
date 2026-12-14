#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build Review
clang -std=c99 -O3 -c Sources/Renderer/Purism.c -o Build/Purism.o
swiftc -O -assert-config Debug -whole-module-optimization -module-cache-path Build/SwiftCache \
  -import-objc-header Sources/Renderer/Bridge.h Sources/*.swift Sources/Renderer/Model.swift \
  Tools/Quality/*.swift Build/Purism.o -o Build/Shape
Build/Shape "$@"
