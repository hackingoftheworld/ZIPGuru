#!/bin/bash
# ZIPGuru universal build — Intel (x86_64) + Apple Silicon (arm64),
# macOS 11 Big Sur through the latest macOS.
# Double-click this file. It produces a DMG; open it and drag
# ZIPGuru into the Applications folder to install.

cd "$(dirname "$0")" || exit 1
clear
echo "=================================================="
echo "  Building ZIPGuru (Intel + Apple Silicon)"
echo "  Runs on macOS 11 Big Sur or newer"
echo "=================================================="
echo

if ! xcodebuild -version >/dev/null 2>&1; then
    echo "Xcode was not found."
    echo "Install Xcode (free) from the App Store, open it once and"
    echo "accept its terms, then double-click this file again."
    echo "Xcode is only needed once, to build the app."
    echo "After the DMG is created, other Macs can install without Xcode."
    open "https://apps.apple.com/app/xcode/id497799835"
    echo
    read -r -p "Press Enter to close..."
    exit 1
fi

if [ ! -f "ZIPGuru/Assets.xcassets/AppIcon.appiconset/icon_1024.png" ]; then
    echo "Generating app icon..."
    python3 Scripts/generate_icon.py >/dev/null
fi

echo "Build started. The first build needs internet (to download ZIPFoundation)."
echo "It may take 2-5 minutes. Please do not close Terminal."
echo

if ! xcodebuild \
    -project ZIPGuru.xcodeproj \
    -scheme ZIPGuru \
    -configuration Release \
    -derivedDataPath build \
    -destination "generic/platform=macOS" \
    ARCHS="arm64 x86_64" \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="-" \
    DEVELOPMENT_TEAM="" \
    build; then
    echo
    echo "Build failed. Please send a screenshot of the error above"
    echo "so it can be fixed."
    echo
    read -r -p "Press Enter to close..."
    exit 1
fi

APP="build/Build/Products/Release/ZIPGuru.app"

echo
echo "App built. Architectures inside it:"
lipo -archs "$APP/Contents/MacOS/ZIPGuru"
echo "(arm64 = Apple Silicon, x86_64 = Intel — both must be present)"
echo

echo "Creating DMG..."
rm -rf dist staging
mkdir -p dist staging
cp -R "$APP" staging/
ln -s /Applications staging/Applications
hdiutil create -volname "ZIPGuru" -srcfolder staging -ov -format UDZO \
    "dist/ZIPGuru-Universal.dmg" >/dev/null
rm -rf staging

echo
echo "=================================================="
echo "  DONE!"
echo "  The DMG is opening — drag ZIPGuru into the"
echo "  Applications folder to install it."
echo "  The DMG is also saved at: dist/ZIPGuru-Universal.dmg"
echo "  It installs on any Intel or Apple Silicon Mac"
echo "  running macOS 11 or newer."
echo "=================================================="
echo

open "dist/ZIPGuru-Universal.dmg"
read -r -p "Press Enter to close..."
