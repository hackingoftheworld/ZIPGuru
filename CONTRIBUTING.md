# Contributing

1. Open `ZIPGuru.xcodeproj` in Xcode 16 or newer, or run `Build-ZIPGuru.command`.
2. The code uses SwiftUI with MVVM: `Models/`, `ViewModels/`, `Services/`, `Views/`.
3. Do not use APIs newer than macOS 11 without an `#available` check —
   the app must run from Intel Big Sur through the latest Apple Silicon macOS.
4. After every change, test with a real ZIP file: merge on and off,
   duplicate file names, and the error message for a corrupted ZIP.
5. In your pull request, describe what changed and how you tested it.
