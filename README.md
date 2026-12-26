# ZIPGuru

<p align="center"><img src="docs/logo.svg" alt="ZIPGuru logo" width="128" height="128"></p>

[![Build ZIPGuru Universal DMG](https://github.com/hackingoftheworld/ZIPGuru/actions/workflows/build.yml/badge.svg)](https://github.com/hackingoftheworld/ZIPGuru/actions/workflows/build.yml)

A fast, simple macOS app to extract many ZIP files at once — built as a
**Universal Binary for Intel and Apple Silicon**, running on
**macOS 11 Big Sur through the latest macOS**.

**Version 0.1.2 • 26 December 2026**

## Main Features

### Google Drive Downloader — Premium feature
Downloading whole Google Drive folders is a **ZIPGuru Premium** feature,
shown in the app as a locked Premium section:

- Paste the **main folder link** and every file in the folder **and all
  subfolders** downloads automatically, in the **same folder structure**
  — original files, no 2 GB ZIP parts, nothing to extract
- **Ultra-fast segmented downloading**, FDM style, with Normal, Fast and
  Ultra Fast speed modes
- **Live speed meter** in MB/s and Mbps, with peak speed and ETA
- **Auto-resume when the internet cuts** — downloading continues from
  the exact point where it stopped, even after restarting the app
- **Save to any drive**, with a free-space check before starting
- **Internet saved** counter: completed files are skipped and partial
  files resume instead of restarting

ZIP extraction is free for up to **5 ZIP files at a time**; Premium
removes the limit for unlimited extraction. The **Premium licence is
locked to your Gmail and your Mac's serial number** — one licence,
one Mac only, non-transferable, safe and personal. Fill the
registration form in the Premium tab (name, Gmail, phone optional,
serial number filled automatically) and send your details after
payment; you receive the Premium app with a licence key made only
for your Gmail and your Mac.

### Batch extraction
- Extract **up to 5 ZIP files in one queue** in the Free version — add
  them all, press Extract once (Premium: unlimited extraction)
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
  outgoing network connections for update checking

### Compatibility
- **Universal Binary**: Intel (x86_64) + Apple Silicon (arm64) in a single app
- **macOS 11 Big Sur or newer**, up to the latest macOS
- Small download: the DMG is about 1.2 MB

## Install from Terminal (recommended — no "Open Anyway")

ZIPGuru is not notarized by Apple yet, so installing from the DMG makes
macOS block the first launch and sends you to
Settings → Privacy & Security → **Open Anyway** every time. Installing
from Terminal avoids that completely. Paste this one line into
Terminal and press Enter:

```bash
curl -fsSL https://raw.githubusercontent.com/hackingoftheworld/ZIPGuru/main/install.sh | bash
```

The installer downloads the latest release DMG, copies **ZIPGuru**
into **Applications**, removes the macOS quarantine flag so the app
opens normally, and creates the `zipguru` Terminal command. Your Mac
may ask for your password once. The same command also updates
ZIPGuru to the latest version later.

Already downloaded the DMG? Install from the local file instead:

```bash
./install.sh /path/to/ZIPGuru-Universal.dmg
```

> Honest note: the proper long-term fix is Apple Developer
> notarization ($99/year), which removes the warning for DMG users
> too. Until then, the Terminal install above is the free workaround.
> ZIPGuru is **not** notarized — the installer simply clears the
> quarantine flag on your own Mac, the same thing "Open Anyway" does.

### Install from DMG (alternative)

1. Download `ZIPGuru-Universal.dmg` from the
   [Actions tab](https://github.com/hackingoftheworld/ZIPGuru/actions)
   (latest successful run → Artifacts) or from Releases.
2. Open the DMG and drag **ZIPGuru** into **Applications**.
3. First launch: if macOS blocks the app, right-click ZIPGuru and
   choose **Open**, or use
   System Settings → Privacy & Security → **Open Anyway**.
   After that it opens normally every time.

### Troubleshooting: macOS says "malware", "damaged", or "unidentified developer"

This is the standard macOS Gatekeeper warning for an app that has
not gone through Apple's paid notarization program. It does **not**
mean ZIPGuru contains malware — macOS shows similar wording for
any unnotarized app downloaded from the internet, because the
download carries a quarantine flag and Apple has no developer
certificate on file for it.

Safest install, with no warning at all — use the Terminal
one-liner above:

```bash
curl -fsSL https://raw.githubusercontent.com/hackingoftheworld/ZIPGuru/main/install.sh | bash
```

If you prefer the DMG: drag ZIPGuru into Applications, then
right-click it and choose **Open**, or go to System Settings →
Privacy & Security → **Open Anyway**. You only do this once;
after that ZIPGuru opens normally.

Always download ZIPGuru only from the official GitHub page:
<https://github.com/hackingoftheworld/ZIPGuru>. If a copy from
anywhere else warns you, delete it and download from GitHub.

Honest note: permanently removing this warning for DMG installs
needs an Apple Developer ID certificate and notarization
($99/year). ZIPGuru is not notarized yet, so until then the
Terminal install is the warning-free route.

## Use from Terminal

After the Terminal install, ZIPGuru works as a command-line tool too:

```bash
zipguru --help                 # all commands
zipguru --version              # show version
zipguru extract wedding.zip    # extract to ~/Downloads/ZIPGuru-Output
zipguru extract part1.zip part2.zip --output ~/Desktop/Wedding
zipguru extract *.zip --merge  # everything into one folder
zipguru update                 # check for a newer version
zipguru                        # open the app window
```

Without `--merge`, each ZIP gets its own folder named after the ZIP
file. The Free version extracts up to **5 ZIP files at a time** from
Terminal as well; Premium is unlimited once activated.

## How to Use

### Extract ZIP
1. Drag ZIP files into the window, or click the select-files button.
2. Check the output folder (default: `Downloads/ZIPGuru-Output`).
3. Click Extract — or just press Enter.
4. Open the output folder to see your extracted files.

### Google Drive Downloader (Premium)
Open the **Drive Downloader (Premium)** tab to see what Premium offers.
To buy Premium, fill the registration form on that tab (full name,
Gmail, phone optional — your Mac's serial number is filled
automatically) and press **Copy My Details** or **Send Details by
Email** after payment. You will receive the Premium app with a
licence key locked to your Gmail and that Mac only — it cannot be
transferred to another computer.

### Check for updates
Open the **Updates** tab to see your version, what's new, and check for
a newer release in one click.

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
