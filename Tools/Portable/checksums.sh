#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}/Delivery"
shasum -a 256 FaceCapt-2.2.0-Windows-x64.zip FaceCapt-2.2.0-macOS-arm64.zip > SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt
