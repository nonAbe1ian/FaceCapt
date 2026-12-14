#!/bin/zsh
# Publish a single verified archive. Temporary app and SDK copies stay in the private staging area.
set -euo pipefail
cd "${0:A:h:h}"
app="${1:-FaceCapt.app}"
tag="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
# One stable destination per workspace, even when the bundle version changes.
name="FaceCapt"
codesign --verify --strict --deep "$app"
diff -qr Model/Denia "$app/Contents/Resources/Denia"
mkdir -p Delivery Build
root="$PWD"
stage="$(mktemp -d "$root/Build/Release.XXXXXX")"
cleanup_facecapt_release() {
    if [[ "$stage" == "$root"/Build/Release.?????? && -d "$stage" && ! -L "$stage" ]]; then
        /bin/rm -rf -- "$stage"
    fi
}
trap cleanup_facecapt_release EXIT
dest="$stage/$name"
mkdir -p "$dest"/{SDK,Review}
ditto "$app" "$dest/FaceCapt.app"
ditto "$app/Contents/Frameworks/FaceCaptKit.framework" "$dest/SDK/FaceCaptKit.framework"
cp -R Model Editable Artwork Samples README.md FaceCapt.png "$dest/"
# Keep the sources directly buildable after extraction. Share the same
# artwork, application resources and model instead of nesting a second zip.
for component in Resources Sources Tests ThirdParty Tools Windows build.sh; do
    /usr/bin/rsync -a --exclude='.DS_Store' --exclude='__pycache__' --exclude='*.pyc' "$component" "$dest/"
done
for f in Denia.mp4 Window.png Layers.png Inbetweens.png Denoise.png Meeting.png Geometry.json \
         Physics.json Shape.json Frames.json Meeting.json Hands.json Gestures.png HandPanel.png \
         Neutral.png Neutral.metrics.json Heart.png Profile.png GestureDemo.mp4 ArmMotion.json \
         HandSkeleton.png MoodPanel.png Expressions.png ExpressionDemo.mp4 Elbows.png Controls.json Rendering.json \
         LiveExpressions.png LiveExpressions.mp4 ExpressionTracking.json ExpressionControls.json TrackingPanel.png; do
    if [[ -f "Review/$f" ]]; then cp "Review/$f" "$dest/Review/"; fi
done
ditto -c -k --keepParent --norsrc --noextattr "$dest" "$stage/$name.zip"
ditto -xk "$stage/$name.zip" "$stage/verify"
v="$stage/verify/$name"
codesign --verify --strict --deep "$v/FaceCapt.app"
codesign --verify --strict "$v/SDK/FaceCaptKit.framework"
diff -qr "$v/Model" Model
diff -qr "$v/Editable" Editable
diff -qr "$v/Sources" Sources
diff -qr "$v/Resources" Resources
cmp "$v/FaceCapt.app/Contents/Resources/MoodStrip.png" "$v/Resources/MoodStrip.png"
cmp "$v/SDK/FaceCaptKit.framework/FaceCaptKit" "$v/FaceCapt.app/Contents/Frameworks/FaceCaptKit.framework/FaceCaptKit"
[[ -x "$v/build.sh" && -x "$v/Tools/expressions.sh" ]]
[[ "$(plutil -extract CFBundleShortVersionString raw "$v/SDK/FaceCaptKit.framework/Resources/Info.plist")" == "$tag" ]]
swiftc -O -target arm64-apple-macosx14.0 -module-cache-path Build/SwiftCache -F "$v/SDK" -framework FaceCaptKit \
  -Xlinker -rpath -Xlinker @executable_path/SDK "$v"/Samples/*.swift -o "$v/Example"
# Exercise the packaged client interface and synthetic controls without
# opening a camera or requiring any private fixtures on the build machine.
FACECAPT_SWIFT_CACHE="$root/Build/SwiftCache" "$v/Tools/expressions.sh" "$v/SDK" >/dev/null
mv -f "$stage/$name.zip" Delivery/
(
    cd Delivery
    shasum -a 256 "$name.zip" > "$name.sha256"
    shasum -a 256 -c "$name.sha256"
)
echo "Verified Delivery/$name.zip ($tag) with the app, framework, client, model and editable layers"
