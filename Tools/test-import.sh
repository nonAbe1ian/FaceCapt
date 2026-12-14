#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
sdk="$PWD/FaceCapt.app/Contents/Frameworks"
mkdir -p Build/SwiftCache
swiftc -O -target arm64-apple-macosx14.0 -module-cache-path Build/SwiftCache -F "$sdk" -framework FaceCaptKit \
    -Xlinker -rpath -Xlinker "$sdk" Tests/{GPUProof,ModelImport}.swift -o Build/ModelImport
Build/ModelImport Model/Denia/Denia.model3.json "$@"
