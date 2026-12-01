#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
app_dir="$(pwd)/dist/Коммунальные расчёты.app"
executable=".build/XcodeUniversal/Build/Products/Release/CommunalCalculationsApp"
iconset=".build/AppIcon.iconset"

mkdir -p "$iconset"
swift scripts/make-app-icon.swift Resources/AppIcon.svg .build/AppIcon-1024.png
sips -z 16 16 .build/AppIcon-1024.png --out "$iconset/icon_16x16.png" >/dev/null
sips -z 32 32 .build/AppIcon-1024.png --out "$iconset/icon_16x16@2x.png" >/dev/null
sips -z 32 32 .build/AppIcon-1024.png --out "$iconset/icon_32x32.png" >/dev/null
sips -z 64 64 .build/AppIcon-1024.png --out "$iconset/icon_32x32@2x.png" >/dev/null
sips -z 128 128 .build/AppIcon-1024.png --out "$iconset/icon_128x128.png" >/dev/null
sips -z 256 256 .build/AppIcon-1024.png --out "$iconset/icon_128x128@2x.png" >/dev/null
sips -z 256 256 .build/AppIcon-1024.png --out "$iconset/icon_256x256.png" >/dev/null
sips -z 512 512 .build/AppIcon-1024.png --out "$iconset/icon_256x256@2x.png" >/dev/null
sips -z 512 512 .build/AppIcon-1024.png --out "$iconset/icon_512x512.png" >/dev/null
sips -z 1024 1024 .build/AppIcon-1024.png --out "$iconset/icon_512x512@2x.png" >/dev/null
/usr/bin/iconutil -c icns -o Resources/AppIcon.icns "$iconset"

xcodebuild \
    -scheme CommunalCalculationsApp \
    -destination 'generic/platform=macOS' \
    -configuration Release \
    -derivedDataPath .build/XcodeUniversal \
    ARCHS='arm64 x86_64' \
    ONLY_ACTIVE_ARCH=NO \
    build

mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$executable" "$app_dir/Contents/MacOS/CommunalCalculationsApp"
cp Resources/Info.plist "$app_dir/Contents/Info.plist"
cp Resources/AppIcon.icns "$app_dir/Contents/Resources/AppIcon.icns"
cp Resources/AppIcon.svg "$app_dir/Contents/Resources/AppIcon.svg"
printf 'APPL????' > "$app_dir/Contents/PkgInfo"
/usr/bin/codesign --force --deep --sign - "$app_dir"
/usr/bin/codesign --verify --deep --strict "$app_dir"

printf 'Built: %s\n' "$app_dir"
