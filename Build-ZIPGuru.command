#!/bin/bash
# ZIPGuru Universal build — Intel (x86_64) + Apple Silicon (arm64), macOS 11 Big Sur se latest tak.
# Is file par double-click karo. Aakhir me DMG banega, use khol kar
# ZIPGuru ko Applications folder par drag kar do. Bas, install ho gaya.

cd "$(dirname "$0")" || exit 1
clear
echo "=================================================="
echo "  ZIPGuru ban raha hai (Intel + Apple Silicon)"
echo "  macOS 11 Big Sur se latest macOS tak chalega"
echo "=================================================="
echo

if ! xcodebuild -version >/dev/null 2>&1; then
    echo "Xcode nahi mila."
    echo "Pehle App Store se Xcode (free) install karo, ek baar khol kar"
    echo "uski shartein maan lo, phir is file par dobara double-click karo."
    echo "Xcode sirf ek baar app banane ke liye chahiye."
    echo "DMG ban jane ke baad dusre Mac par bina Xcode install hoga."
    open "https://apps.apple.com/app/xcode/id497799835"
    echo
    read -r -p "Band karne ke liye Enter dabao..."
    exit 1
fi

if [ ! -f "ZIPGuru/Assets.xcassets/AppIcon.appiconset/icon_1024.png" ]; then
    echo "App icon bana raha hu..."
    python3 Scripts/generate_icon.py >/dev/null
fi

echo "Build shuru... pehli baar internet lagega (ZIPFoundation download hoga)."
echo "2-5 minute lag sakte hain, Terminal band mat karna."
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
    echo "Build fail ho gaya. Upar laal wala error Muse ko screenshot bhej do,"
    echo "wahi dekh kar theek kar dunga."
    echo
    read -r -p "Band karne ke liye Enter dabao..."
    exit 1
fi

APP="build/Build/Products/Release/ZIPGuru.app"

echo
echo "App ban gaya. Uske andar ye chips hain:"
lipo -archs "$APP/Contents/MacOS/ZIPGuru"
echo "(arm64 = Apple Silicon, x86_64 = Intel — dono hone chahiye)"
echo

echo "DMG bana raha hu..."
rm -rf dist staging
mkdir -p dist staging
cp -R "$APP" staging/
ln -s /Applications staging/Applications
hdiutil create -volname "ZIPGuru" -srcfolder staging -ov -format UDZO \
    "dist/ZIPGuru-Universal.dmg" >/dev/null
rm -rf staging

echo
echo "=================================================="
echo "  HO GAYA!"
echo "  DMG khul raha hai — ZIPGuru ko Applications"
echo "  folder par drag kar do, install ho jayega."
echo "  DMG yahan bhi rakha hai: dist/ZIPGuru-Universal.dmg"
echo "  Ye DMG kisi bhi Intel ya Apple Silicon Mac"
echo "  (macOS 11 ya usse naya) par install ho jayega."
echo "=================================================="
echo

open "dist/ZIPGuru-Universal.dmg"
read -r -p "Band karne ke liye Enter dabao..."
