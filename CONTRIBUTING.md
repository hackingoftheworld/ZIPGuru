# Contributing

1. Xcode 16+ me `ZIPGuru.xcodeproj` kholo, ya `Build-ZIPGuru.command` chalao.
2. Code SwiftUI + MVVM hai: `Models/`, `ViewModels/`, `Services/`, `Views/`.
3. macOS 11 se nayi API mat use karo bina `#available` check ke —
   app ko Intel Big Sur se latest Silicon tak chalna hai.
4. Har change ke baad ek asli ZIP se test karo: merge on/off,
   duplicate naam, aur ek kharab ZIP par error message.
5. Pull request me batao kya badla aur kaise test kiya.
