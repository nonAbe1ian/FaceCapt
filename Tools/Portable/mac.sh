#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
app="${1:-FaceCapt.app}"
tag="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
name="FaceCapt-$tag-macOS-arm64.zip"
mkdir -p Delivery Build/Deps
companion="Build/Deps/VirtualCamera4Mac-0.0.7.zip"
if [[ ! -f "$companion" ]]; then
    curl --fail --location --retry 3 --proto '=https' -o "$companion" \
      https://github.com/m96-chan/VirtualCamera4Mac/releases/download/v0.0.7/VirtualCamera4Mac.zip
fi
echo "d8423ec46f861918a647a9ef8624aae2ef8e4d528ca4bc85d8cdfae3334de0b5  $companion" | shasum -a 256 -c -
codesign --verify --deep --strict "$app"
stage="$(mktemp -d "$PWD/Build/Portable.XXXXXX")"
cleanup_facecapt_portable() {
    if [[ "$stage" == "$PWD"/Build/Portable.?????? && -d "$stage" && ! -L "$stage" ]]; then
        /bin/rm -rf -- "$stage"
    fi
}
trap cleanup_facecapt_portable EXIT
dest="$stage/FaceCapt"
mkdir -p "$dest/可选组件"
ditto "$app" "$dest/FaceCapt.app"
ditto -xk "$companion" "$dest/可选组件"
cp Tools/Portable/mac.txt "$dest/使用说明.txt"
cp ThirdParty/VirtualCamera4Mac/LICENSE "$dest/可选组件/LICENSE.txt"
cp ThirdParty/VirtualCamera4Mac/README.md "$dest/可选组件/README.md"
ditto -c -k --keepParent --norsrc --noextattr "$dest" "$stage/$name"
ditto -xk "$stage/$name" "$stage/verify"
v="$stage/verify/FaceCapt"
codesign --verify --strict --deep "$v/FaceCapt.app"
codesign --verify --strict --deep "$v/可选组件/VirtualCamera4Mac.app"
diff -qr Model/Denia "$v/FaceCapt.app/Contents/Resources/Denia"
cmp "$app/Contents/MacOS/FaceCapt" "$v/FaceCapt.app/Contents/MacOS/FaceCapt"
mv -f "$stage/$name" Delivery/
echo "Verified Delivery/$name"
