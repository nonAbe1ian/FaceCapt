#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build
swiftc -O -whole-module-optimization -module-cache-path Build/SwiftCache Sources/{Parameters,Strands,Mood}.swift Tools/Artist/*.swift -o Build/Artist
Build/Artist "$@"
