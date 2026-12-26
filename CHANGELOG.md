# Changelog

## 0.1.2 — 26 December 2026
- **Terminal install + command line**: install or update with one
  Terminal command (`curl -fsSL .../install.sh | bash`) — no DMG
  dragging and no "Open Anyway" step, because the installer clears
  the macOS quarantine flag (ZIPGuru is not notarized yet). The
  installer also creates the `zipguru` command: `zipguru extract
  file.zip [--output folder] [--merge]`, `zipguru update`,
  `zipguru --version`, `zipguru --help`. The Free 5-at-a-time limit
  applies in Terminal too; Premium is unlimited once activated
- New **Premium** section: Google Drive Downloader preview (locked).
  Premium unlocks downloading whole Google Drive folders — all
  subfolders in the same structure, ultra-fast segmented downloading,
  live speed meter, auto-resume when the internet cuts, and an
  internet-saved counter. ZIP extraction remains free. The Premium
  licence is device-locked: one licence, one Mac only,
  non-transferable
- **Premium registration form** in the Premium tab: full name, Gmail,
  phone (optional), with this Mac's serial number and app version
  filled automatically. **Copy My Details** and **Send Details by
  Email** send your information to the seller after payment; the
  licence key is made only for your Gmail and this Mac
- New **Updates** screen: current version and release date, what's new,
  and one-click update checking against GitHub Releases
- Free extraction limit: up to **5 ZIP files at a time** in the Free
  version (clear message when the limit is reached; finishing or
  clearing a batch frees slots). Premium extraction is unlimited
- Version shown in the app header: Version 0.1.2 • 26 December 2026

## 1.1.0
- Universal Binary: Intel (x86_64) + Apple Silicon (arm64)
- Support for macOS 11 Big Sur through the latest macOS (previously 26.2 only)
- Background extraction, so the app never freezes on large archives
- Merge, duplicate-rename, and Trash settings now fully work
- Default output folder: `Downloads/ZIPGuru-Output`
- Drag and drop (files and folders), Finder right-click Open With
- Cancel button, clear on-screen error messages, app icon
- Path-traversal protection (`../` entries cannot write outside the output folder)
- One-click build script and GitHub Actions universal DMG build

## 1.0.0
- First version: select ZIP files, select an output folder, extract
