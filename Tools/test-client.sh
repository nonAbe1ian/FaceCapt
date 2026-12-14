#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build Review
sdk="${1:-FaceCapt.app/Contents/Frameworks}"
SWIFTC=(swiftc -O -assert-config Debug -target arm64-apple-macosx14.0 -module-cache-path Build/SwiftCache
        -F "$sdk" -framework FaceCaptKit -Xlinker -rpath -Xlinker "${sdk:A}")
"${SWIFTC[@]}" Tests/{Controls,HandSamples}.swift -o Build/Controls
"${SWIFTC[@]}" Tests/{Client,Fixture}.swift Samples/CameraClient.swift -o Build/VerifyCurrent
"${SWIFTC[@]}" Sources/Views/*.swift Sources/App/Scene.swift Tests/{Fixture,HandSamples,GPUProof,WindowCheck}.swift -o Build/WindowCheck

