# Changelog

## 1.2.0
- New **Drive Downloader** tab: paste a Google Drive folder link and the
  whole folder downloads directly as original files — every subfolder in
  the same structure, no 2 GB ZIP parts to extract
- Ultra-fast FDM-style segmented downloading: large files (over 50 MB)
  split into up to 8 parallel segments, with Normal (4 connections),
  Fast (8, default), and Ultra Fast (16) speed modes. Segment progress
  is saved next to each partial file, so resume is per segment
- Live speed meter: current speed in MB/s and Mbps with an arc gauge,
  peak speed, downloaded/total, percentage, ETA, and active files
- Auto-resume when the internet cuts: downloads pause with every byte
  kept and resume automatically from the exact byte where they stopped
  when the connection returns (also after app restart). Google Drive
  throttling (403/429) backs off and reduces connections instead of
  failing files
- Prominent "Save downloads to" destination picker for any drive, with
  free space for the chosen folder and re-check when changed after scan
- Internet saved counter: already-downloaded files are skipped and
  partial files resume instead of restarting, with the saved data shown
  in the progress and finish report
- Scan first: total files, subfolders, and total size before downloading,
  plus a free-space check that warns before a full drive stops the job
- Automatic retries, a clear failed-file list with Retry Failed, and
  size verification for every completed file
- Works with folders shared as "Anyone with the link" (no sign-in needed);
  outgoing network access enabled in the app sandbox for downloads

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
