#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p Build Review
clang -mmacosx-version-min=14.0 -std=c99 -O3 -c Sources/Renderer/Purism.c -o Build/PurismMeet.o
swiftc -O -target arm64-apple-macosx14.0 -module-cache-path Build/SwiftCache \
  -import-objc-header Sources/Renderer/Bridge.h Sources/*.swift Sources/Renderer/*.swift Sources/Kit/Meeting.swift \
  Sources/Views/{Theme,StageArt,MeetingPanel}.swift Tests/MeetingCheck.swift Build/PurismMeet.o -o Build/MeetingCheck
if [[ "${1:-}" == "--probe" ]]; then
    folder="Build/VirtualProbe.app/Contents"
    mkdir -p "$folder/MacOS" "$folder/Resources/Denia"
    cp Build/MeetingCheck "$folder/MacOS/VirtualProbe"
    ditto Model/Denia "$folder/Resources/Denia"
    cat > "$folder/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.nonabelian.FaceCapt.VirtualProbe</string>
<key>CFBundleName</key><string>FaceCapt Virtual Probe</string>
<key>CFBundleExecutable</key><string>VirtualProbe</string>
<key>LSUIElement</key><true/>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>NSCameraUsageDescription</key><string>只回读 VirtualCamera4Mac 里的达妮娅测试动作，检查会议软件能否收到画面。不打开物理相机，不保存或上传视频。</string>
</dict></plist>
PLIST
    codesign --force --sign - --timestamp=none --entitlements Resources/App.entitlements Build/VirtualProbe.app
fi
