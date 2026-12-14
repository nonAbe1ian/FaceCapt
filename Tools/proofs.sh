#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build Review
clang -std=c99 -O3 -c Sources/Renderer/Purism.c -o Build/Purism.o
clang -std=c99 -O3 -c Tools/Proofs/Offline.c -o Build/Offline.o
swiftc -module-cache-path Build/SwiftCache -import-objc-header Tools/Proofs/Offline.h \
    Sources/*.swift Sources/Renderer/Model.swift Tools/Artist/{Geometry,Atlas}.swift \
    Tests/TrackingReplay.swift Tools/Proofs/*.swift Build/Purism.o Build/Offline.o -o Build/Proofs
Build/Proofs "$@"
