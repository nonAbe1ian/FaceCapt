#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build Review
sdk="${1:-FaceCapt.app/Contents/Frameworks}"
swiftc -O -target arm64-apple-macosx14.0 -module-cache-path Build/SwiftCache \
  -F "$sdk" -framework FaceCaptKit -Xlinker -rpath -Xlinker "${sdk:A}" \
  Sources/Views/Theme.swift Tests/{GPUProof,Continuity}.swift -o Build/Continuity
