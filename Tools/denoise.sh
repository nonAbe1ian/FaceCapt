#!/bin/zsh
# Optional offline artwork build. No calls to this tool from the runtime.
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p Build/Denoise/{gentle,paint,extended} Build/Deps/models Build/SwiftCache
python="${DENOISE_PYTHON:-Build/Deps/env/bin/python}"
if [[ ! -x "$python" ]]; then
  python3 -m venv Build/Deps/env
  Build/Deps/env/bin/python -m pip install -r Tools/Denoise/requirements.txt
fi
# v1.5.0 calls its generic method esrgan60_l0 even when overriding DOWN.
# Set the official 80% / 0.0006 gentle preset. The CLI preserves source alpha.
PYTHONPATH=Tools/Denoise "$python" -c 'import denoise; denoise.DOWN=0.8; denoise.main()' \
    Artwork/Original --models Build/Deps/models --out Build/Denoise/gentle --l0 0.0006 "$@"
PYTHONPATH=Tools/Denoise "$python" -c 'import denoise; denoise.DOWN=0.8; denoise.main()' \
    Artwork/Extension/Half.png Artwork/Extension/Signs.png Artwork/Extension/Joined.png Artwork/Extension/Behind.png Artwork/Extension/Elbow.png --models Build/Deps/models --out Build/Denoise/extended --l0 0.0006 "$@"
swiftc -O -module-cache-path Build/SwiftCache Tools/Denoise/main.swift -o Build/Protect
Build/Protect Artwork/Original Build/Denoise/gentle Build/Denoise/paint
Build/Protect Artwork/Extension Build/Denoise/extended Artwork/Extension/Processed Half Signs Joined Behind Elbow
for stem in Denia BlinkRound BlinkSmile; do
    cp Build/Denoise/paint/"$stem.png" Artwork/
done
echo 'Texture masters are ready. Run Tools/make-model.sh --layers to rebuild the model and the editable stack.'
