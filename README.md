# ZIPGuru

Ek simple macOS app jo bahut saari ZIP files ek saath, aaram se extract karta hai.
A simple macOS app to extract many ZIP files at once, easily.

**Universal Binary — Intel (x86_64) + Apple Silicon (arm64)**
**macOS 11 Big Sur se latest macOS tak**

![ZIPGuru icon](ZIPGuru/Assets.xcassets/AppIcon.appiconset/icon_256.png)

## Features

- ZIP files drag & drop karo — ek saath bahut saari, ya pura folder
- Finder me ZIP par right-click → Open With → ZIPGuru
- Default output folder `Downloads/ZIPGuru-Output` — kuch chunna nahi padta
- Har ZIP ki live progress, % aur chal rahi file ka naam
- Merge mode: sab files ek folder me, ya har ZIP ka alag folder
- Duplicate naam par auto-rename — `photo.jpg` hai to `photo (1).jpg` banegi
- Extract ke baad ZIP ko Trash me bhejne ka option (sirf safal extract par)
- Beech me rokne ke liye Roko / Cancel button
- Background extraction — badi ZIP par bhi app hang nahi hota
- Safety: ZIP ke andar ke `../` wale raste output folder se bahar file nahi likh sakte

## Install

### Sabse aasan — DMG download karo
GitHub repo ke **Actions** tab se latest build ka `ZIPGuru-Universal.dmg`
artifact download karo, ya **Releases** se DMG lo. DMG khol kar ZIPGuru ko
Applications folder par drag kar do.

Pehli baar kholne par Mac rok sakta hai (ye App Store signed app nahi hai):
ZIPGuru par **right-click → Open** dabao, ya System Settings →
Privacy & Security → **Open Anyway**. Uske baad hamesha aaram se khulega.

### Khud build karo
Xcode laga ho to `Build-ZIPGuru.command` par double-click karo.
(GitHub se clone kiya hai aur double-click na chale to pehle Terminal me
`chmod +x Build-ZIPGuru.command` chala lo.)
Universal app + DMG ban kar khud khul jayega.

Ya Xcode me `ZIPGuru.xcodeproj` khol kar Run dabao.

## Requirements

- macOS 11 Big Sur ya usse naya
- Intel ya Apple Silicon — dono chalega
- Build karne ke liye Xcode 16+ (sirf build ke liye, chalane ke liye nahi)

macOS 10.15 Catalina ya usse purane par nahi chalega — aaj ka Xcode
macOS 11 se neeche ka app banata hi nahi.

## Tech

SwiftUI + [ZIPFoundation](https://github.com/weichsel/ZIPFoundation),
App Sandbox ke saath (sirf Downloads + user-chuni files ka access).
