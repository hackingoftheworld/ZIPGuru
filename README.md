# ZIPGuru

[![Build ZIPGuru Universal DMG](https://github.com/hackingoftheworld/ZIPGuru/actions/workflows/build.yml/badge.svg)](https://github.com/hackingoftheworld/ZIPGuru/actions/workflows/build.yml)

A fast, simple macOS app to extract many ZIP files at once and to download
whole Google Drive folders directly — built as a
**Universal Binary for Intel and Apple Silicon**, running on
**macOS 11 Big Sur through the latest macOS**.

## Main Features

### Google Drive folder downloader
- Paste the **main folder link** and every file in the folder **and all
  subfolders** downloads automatically, in the **same folder structure**
- Files arrive as **original files** — no 2 GB ZIP parts, nothing to extract
- **Ultra fast, FDM style**: large files (over 50 MB) split into parallel
  segments downloaded at the same time, like Free Download Manager.
  Speed modes: **Normal** (4 connections), **Fast** (8, default), and
  **Ultra Fast** (16 connections, best on fast internet). If Google Drive
  throttles (403/429), ZIPGuru backs off and reduces connections
  automatically, then speeds back up — files do not fail
- **Live speed meter**: big current speed in **MB/s and Mbps** with an arc
  gauge, peak speed, downloaded/total, percentage, ETA, and active files
- **Choose where to save**: a clear "Save downloads to" row with a
  **Choose Folder…** button for any drive (Expansion, Seagate Hub,
  Downloads), free space shown for that exact folder, and the structure
  created inside it as `<chosen folder>/<MainFolderName>/subfolders`.
  Changing the destination after scanning re-checks free space
- **Scan before download**: total files, subfolder count, and total size,
  plus a **free-space check** that warns before a full drive stops the job
- **Auto-resume when internet cuts**: downloads pause with every byte kept
  (segment progress is saved next to each partial file) and resume
  automatically from the exact byte where they stopped the moment the
  connection returns — also after quitting and reopening the app
- **Internet saved**: files already downloaded are skipped and partial
  files resume instead of restarting; ZIPGuru shows how much internet
  data that saved, e.g. "Internet saved: 3.2 GB"
- Every finished file is **size-verified**; failed files retry automatically
  and are listed with a **Retry Failed** button
- The folder must be shared as **"Anyone with the link"** in Google Drive
  (right-click folder → Share → change access). No Google sign-in is needed
  in ZIPGuru. Google Docs/Sheets native files cannot be downloaded this way;
  regular files (video, photo, ZIP, PDF, etc.) work

### Batch extraction
- Extract **many ZIP files in one queue** — add them all, press Extract once
- **Drag and drop** ZIP files or a whole folder straight into the window
- Pick files or a folder with the file picker; a folder's ZIPs are added automatically
- Open any ZIP from Finder with **right-click → Open With → ZIPGuru**
- **Live progress** for every file: percentage, current file name, and overall progress
- **Cancel** button to stop a running extraction safely

### Smart output options
- Default output folder `Downloads/ZIPGuru-Output` — nothing to configure
- **Merge mode**: extract everything into one folder, or give each ZIP its own folder
- **Duplicate protection**: `photo.jpg` already exists? The new one becomes
  `photo (1).jpg`, so nothing is overwritten by accident
- Optional **move ZIP to Trash** after a successful extraction
- One-click **Open Output Folder** when the job is done
- Clear status messages and the exact reason if a file fails

### Performance and safety
- Extraction runs in the **background**, so the app never freezes on large archives
- **Path-traversal protection**: entries like `../` inside a ZIP cannot write
  files outside your chosen output folder
- macOS junk files (`__MACOSX`, `.DS_Store`, `._*`) are skipped automatically
- Symlinks inside archives are not created, for safety
- App Sandbox enabled — access only to Downloads, folders you select, and
  outgoing network connections for Google Drive downloads

### Compatibility
- **Universal Binary**: Intel (x86_64) + Apple Silicon (arm64) in a single app
- **macOS 11 Big Sur or newer**, up to the latest macOS
- Small download: the DMG is about 1.2 MB

## Install

1. Download `ZIPGuru-Universal.dmg` from the
   [Actions tab](https://github.com/hackingoftheworld/ZIPGuru/actions)
   (latest successful run → Artifacts) or from Releases.
2. Open the DMG and drag **ZIPGuru** into **Applications**.
3. First launch: if macOS blocks the app (it is not App Store signed),
   right-click ZIPGuru and choose **Open**, or use
   System Settings → Privacy & Security → **Open Anyway**.
   After that it opens normally every time.

## How to Use

### Extract ZIP
1. Drag ZIP files into the window, or click the select-files button.
2. Check the output folder (default: `Downloads/ZIPGuru-Output`).
3. Click Extract — or just press Enter.
4. Open the output folder to see your extracted files.

### Download a Google Drive folder
1. In Google Drive, right-click the main folder → Share → set access to
   **"Anyone with the link"**, then copy the folder link.
2. Open the **Drive Downloader** tab in ZIPGuru and paste the link.
3. Click **Scan Folder** — check the file count and total size.
4. In **Save downloads to**, click **Choose Folder…** and pick any drive
   or folder (default: Downloads). Check the free space shown. ZIPGuru
   creates `<chosen folder>/<Drive folder name>` with all subfolders inside.
5. Pick a speed mode (Fast is a good default; Ultra Fast for fast
   internet) and click **Download**. Watch the live speed meter.
   If the internet cuts, do nothing — downloading resumes by itself from
   where it stopped. Finished files are skipped, and ZIPGuru reports how
   much internet data that saved.

## Build from Source

Requirements: Xcode 16 or newer (build only; not needed to run the app).

- Double-click `Build-ZIPGuru.command` — it builds the universal app,
  verifies both architectures, and creates `dist/ZIPGuru-Universal.dmg`.
  If you cloned from GitHub and double-click does not run it, first run
  `chmod +x Build-ZIPGuru.command` in Terminal.
- Or open `ZIPGuru.xcodeproj` in Xcode and press Run.
- Every push to `main` also builds the DMG automatically with GitHub Actions.
  Pushing a tag such as `v1.1.0` attaches the DMG to a GitHub Release.

App icon PNGs are generated by `Scripts/generate_icon.py`
(Python standard library only), so no binary images are stored in the repo.

## Tech Stack

- Swift + SwiftUI, MVVM architecture (`Models`, `ViewModels`, `Services`, `Views`)
- [ZIPFoundation](https://github.com/weichsel/ZIPFoundation) for archive extraction
- GitHub Actions on a macOS runner for the universal build and DMG packaging

## Note on Older macOS

macOS 10.15 Catalina and older are not supported. Current Xcode cannot build
apps targeting anything older than macOS 11, so Big Sur (2020) is the floor —
every Intel Mac from that era and every Apple Silicon Mac is covered.
