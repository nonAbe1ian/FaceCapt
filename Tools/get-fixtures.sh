#!/bin/zsh
# Optional offline test assets. These do not go into the app or distribution.
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p Build/{Fixtures,HandFixtures,ExpressionFixtures}
get_facecapt_fixture() {
    local directory="$1" name="$2" expected="$3" base="$4" target
    target="Build/$directory/$name"
    if [[ -f "$target" && "$(shasum -a 256 "$target" | cut -d' ' -f1)" == "$expected" ]]; then
        echo "OK  $name"; return
    fi
    if [[ "${checkOnly}" == yes ]]; then echo "Missing or changed fixture $name" >&2; return 1; fi
    local tmp
    tmp="$(mktemp "$target.part.XXXXXX")"
    if ! curl --proto '=https' --proto-redir '=https' --fail --location --silent --show-error \
             --max-time 120 --retry 2 -o "$tmp" "$base/$name"; then
        echo "Could not fetch $name" >&2; return 1
    fi
    [[ "$(shasum -a 256 "$tmp" | cut -d' ' -f1)" == "$expected" ]] || { echo "Checksum changed for $name" >&2; return 1; }
    mv "$tmp" "$target"
    echo "Verified $name"
}
checkOnly=no
if [[ "${1:-}" == "--check" ]]; then checkOnly=yes;fi
google="https://storage.googleapis.com/mediapipe-assets"
reference="https://raw.githubusercontent.com/google-ai-edge/mediapipe/master/mediapipe/tasks/testdata/vision"
openface="https://cdn.jsdelivr.net/gh/TadasBaltrusaitis/OpenFace@master/samples"
commons="https://upload.wikimedia.org/wikipedia/commons"
get_facecapt_fixture Fixtures portrait.jpg a6f11efaa834706db23f275b6115058fa87fc7f14362681e6abe14e82749de3e "$google"
get_facecapt_fixture Fixtures portrait_expected_blendshapes.pbtxt 3f8f698d8ed81346c6f13d1cc85190fd4a58b021e664d336997d29818b8ffbb6 "$reference"
get_facecapt_fixture Fixtures portrait_expected_face_landmarks.pbtxt dae959456f001015278f3a1535bd03c9fa0990a3df951135645ce23293be0613 "$reference"
get_facecapt_fixture HandFixtures cats_and_dogs.jpg a2eaa7ad3a1aae4e623dd362a5f737e8a88d122597ecd1a02b3e1444db56df9c "$google"
get_facecapt_fixture HandFixtures fist.jpg 43fa1cabf3f90d574accc9a56986e2ee48638ce59fc65af1846487f73bb2ef24 "$google"
get_facecapt_fixture HandFixtures pointing_up.jpg ecf8ca2611d08fa25948a4fc10710af9120e88243a54da6356bacea17ff3e36e "$google"
get_facecapt_fixture HandFixtures right_hands.jpg 4b5134daa4cb60465535239535f9f74c2842aba3aa5fd30bf04ef5678f93d87f "$google"
get_facecapt_fixture HandFixtures thumb_up.jpg 5d673c081ab13b8a1812269ff57047066f9c33c07db5f4178089e8cb3fdc0291 "$google"
get_facecapt_fixture HandFixtures victory.jpg 84cb8853e3df614e0cb5c93a25e3e2f38ea5e4f92fd428ee7d867ed3479d5764 "$google"
get_facecapt_fixture ExpressionFixtures default.wmv b6c4879cbe14f85412d33be9c0854d3920aacc26f90115868c94e40f836a316c "$openface"
get_facecapt_fixture ExpressionFixtures changeLighting.wmv b656ad942a31edb413e5bea169bccccf4f32357c03f86903c1f761e472f3ea93 "$openface"
get_facecapt_fixture ExpressionFixtures 2015-10-15-15-14.avi 18cb0ab4ac4cb2a6fcaecb1099b19855ea89efcb457d52d1c63b3f501b5fdd5f "$openface"
get_facecapt_fixture ExpressionFixtures Universal_emotions7.JPG 993193c3207179af985de6a8c4b1eff07d1fc11fcc4ef02e248bb916e7a06ec7 "$commons/4/4d"
get_facecapt_fixture ExpressionFixtures Human_Expressions.jpg bae5b3f53a55755ada06e5c86a6fef8c1718aa06e53a48d89a71878fe1392447 "$commons/7/75"
