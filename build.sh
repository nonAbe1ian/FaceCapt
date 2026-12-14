#!/bin/zsh
# macOS 14+, Apple Silicon. Uses Command Line Tools only.
set -euo pipefail
cd "${0:A:h}"
mkdir -p Build/SwiftCache
product="${FACECAPT_PRODUCT_DIR:-$PWD}"
mkdir -p "$product"
SWIFTC=(swiftc -O -whole-module-optimization -swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path Build/SwiftCache)
if [[ ! -e Resources/FaceCapt.icns || Tools/icon.swift -nt Resources/FaceCapt.icns ]]; then
    mkdir -p Build/FaceCapt.iconset
    swiftc -module-cache-path Build/SwiftCache Tools/icon.swift -o Build/Icon
    Build/Icon
    iconutil -c icns Build/FaceCapt.iconset -o Resources/FaceCapt.icns
fi
for part in FaceMesh Expression; do
    package="Resources/$part.mlpackage"
    compiled="Build/$part.mlmodelc"
    if [[ ! -e "$compiled/coremldata.bin" || "$package/Data/com.apple.CoreML/model.mlmodel" -nt "$compiled" ||
          "$package/Data/com.apple.CoreML/weights/weight.bin" -nt "$compiled" ]]; then
        swiftc -module-cache-path Build/SwiftCache Tools/compile-ml.swift -o Build/MLCompiler
        Build/MLCompiler "$package"
    fi
done
if [[ ! -f Model/Denia/Denia.moc3 || "${1:-}" == "--model" ]]; then
    Tools/make-model.sh
fi

stage="$(mktemp -d "$PWD/Build/Package.XXXXXX")"
# The staging directory is freshly allocated. Never accumulate runnable
# copies of older builds after a verified replacement.
cleanup_facecapt_build() {
    if [[ "$stage" == "$PWD"/Build/Package.?????? && -d "$stage" && ! -L "$stage" ]]; then
        /bin/rm -rf -- "$stage"
    fi
}
trap cleanup_facecapt_build EXIT
app="$stage/FaceCapt.app/Contents"
framework="$app/Frameworks/FaceCaptKit.framework"
version="$framework/Versions/A"
module="$version/Modules/FaceCaptKit.swiftmodule/arm64-apple-macos"
mkdir -p "$app/MacOS" "$app/Resources" "$version/Resources/Notices" "${module:h}"
ln -s A "$framework/Versions/Current"
for part in FaceCaptKit Resources Modules; do ln -s "Versions/Current/$part" "$framework/$part"; done
cp Resources/Framework.plist "$version/Resources/Info.plist"
cp -R Build/{FaceMesh,Expression}.mlmodelc "$version/Resources/"
for notice in Purism MediaPipe VirtualCamera4Mac AnimeDenoise; do
    cp "ThirdParty/$notice/LICENSE" "$version/Resources/Notices/$notice-LICENSE.txt"
    cp "ThirdParty/$notice/README.md" "$version/Resources/Notices/$notice.md"
done

clang -mmacosx-version-min=14.0 -std=c99 -O3 -fvisibility=hidden -c Sources/Renderer/Purism.c -o "$stage/Purism.o"
clang -mmacosx-version-min=14.0 -std=c11 -O3 -fvisibility=hidden -c Sources/Capture/Crop.c -o "$stage/Crop.o"
"${SWIFTC[@]}" -parse-as-library -module-name FaceCaptKit -enable-library-evolution \
    -emit-library -emit-module -emit-module-path "$module.swiftmodule" \
    -emit-module-interface-path "$module.swiftinterface" \
    -Xlinker -install_name -Xlinker @rpath/FaceCaptKit.framework/Versions/A/FaceCaptKit \
    -I Sources/Native Sources/*.swift Sources/{Capture,Renderer,Kit}/*.swift \
    "$stage/Purism.o" "$stage/Crop.o" -o "$version/FaceCaptKit"

cp Resources/Info.plist "$app/"
cp Resources/{FaceCapt.icns,MoodStrip.png} "$app/Resources/"
cp -R Model/Denia "$app/Resources/"
"${SWIFTC[@]}" -module-name FaceCapt -F "$app/Frameworks" -framework FaceCaptKit \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    Sources/{Views,App}/*.swift -o "$app/MacOS/FaceCapt"
plutil -lint "$app/Info.plist" "$version/Resources/Info.plist"
codesign --force --sign - --timestamp=none "$framework"
codesign --force --sign - --timestamp=none --entitlements Resources/App.entitlements "$stage/FaceCapt.app"
codesign --verify --strict --deep "$stage/FaceCapt.app"
if [[ -e "$product/FaceCapt.app" ]]; then
    [[ "$(plutil -extract CFBundleIdentifier raw "$product/FaceCapt.app/Contents/Info.plist")" == "local.nonabelian.FaceCapt" ]] ||
        { echo "Unexpected app at destination, leaving it untouched."; exit 1; }
    mv "$product/FaceCapt.app" "$stage/previous.app"
fi
if ! mv "$stage/FaceCapt.app" "$product/FaceCapt.app"; then
    [[ ! -d "$stage/previous.app" ]] || mv "$stage/previous.app" "$product/FaceCapt.app"
    exit 1
fi
echo "$product/FaceCapt.app"
