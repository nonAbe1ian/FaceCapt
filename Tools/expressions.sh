#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build Review
sdk="${1:-FaceCapt.app/Contents/Frameworks}"
swiftc -O -assert-config Debug -target arm64-apple-macosx14.0 -module-cache-path "${FACECAPT_SWIFT_CACHE:-Build/SwiftCache}" \
    -F "$sdk" -framework FaceCaptKit -Xlinker -rpath -Xlinker "${sdk:A}" \
    Tests/{FaceSignals,ExpressionCheck}.swift -o Build/ExpressionCheck
Build/ExpressionCheck
