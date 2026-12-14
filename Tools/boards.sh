#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build Review
swiftc -O -whole-module-optimization -module-cache-path Build/SwiftCache Sources/Parameters.swift \
  Sources/Views/{Theme,StageArt}.swift Tools/Boards/main.swift -o Build/Board
Build/Board
