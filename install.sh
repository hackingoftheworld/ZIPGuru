#!/bin/bash
#
# ZIPGuru installer for macOS.
#
# Install or update ZIPGuru from Terminal — no DMG dragging and no
# "Open Anyway" trip to Settings > Privacy & Security:
#
#   curl -fsSL https://raw.githubusercontent.com/hackingoftheworld/ZIPGuru/main/install.sh | bash
#
# Or install from a DMG you already downloaded:
#
#   ./install.sh /path/to/ZIPGuru-Universal.dmg
#
# What this script does:
#   1. Downloads the latest ZIPGuru DMG from GitHub Releases
#      (or uses the local DMG path you pass as an argument).
#   2. Copies ZIPGuru.app into /Applications, replacing any old copy.
#   3. Removes the macOS quarantine flag from the app, so it opens
#      normally — no "Open Anyway" step. (ZIPGuru is not notarized
#      yet; this is the free workaround. See the README.)
#   4. Creates the `zipguru` command in /usr/local/bin so the app can
#      be operated from Terminal:  zipguru --help
#
# Your Mac may ask for your password once (sudo) if /Applications or
# /usr/local/bin is not writable by your user. That is normal.

set -euo pipefail

REPO="hackingoftheworld/ZIPGuru"
APP_NAME="ZIPGuru.app"
INSTALL_DIR="/Applications"
CLI_LINK="/usr/local/bin/zipguru"

say()  { printf '%s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# Run a command with sudo only when the target is not writable.
run_privileged() {
    local target="$1"; shift
    if [ -w "$target" ]; then
        "$@"
    else
        say "Administrator permission is needed for $target — you may be asked for your Mac password."
        sudo "$@"
    fi
}

if [ "$(uname -s)" != "Darwin" ]; then
    fail "ZIPGuru is a macOS app. This installer only runs on a Mac."
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/zipguru-install.XXXXXX")"
MOUNT_POINT="$TMP_DIR/mount"
mkdir -p "$MOUNT_POINT"
MOUNTED=0

cleanup() {
    if [ "$MOUNTED" = "1" ]; then
        hdiutil detach "$MOUNT_POINT" -quiet >/dev/null 2>&1 || \
            hdiutil detach "$MOUNT_POINT" -force -quiet >/dev/null 2>&1 || true
    fi
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

DMG_PATH=""
if [ $# -ge 1 ]; then
    # Local-file mode: ./install.sh /path/to/ZIPGuru.dmg
    DMG_PATH="$1"
    [ -f "$DMG_PATH" ] || fail "DMG file not found: $DMG_PATH"
    say "Installing ZIPGuru from local file: $DMG_PATH"
else
    say "Finding the latest ZIPGuru release on GitHub..."
    API_JSON="$TMP_DIR/release.json"
    if ! curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" \
            -H "Accept: application/vnd.github+json" -o "$API_JSON"; then
        fail "No ZIPGuru release is published on GitHub yet, or there is no internet connection.
Download the DMG from https://github.com/$REPO/actions (latest successful run, Artifacts),
then run:  ./install.sh /path/to/ZIPGuru-Universal.dmg"
    fi

    # Find the .dmg asset download URL without needing jq.
    DMG_URL="$(grep -o '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*\.dmg"' "$API_JSON" \
        | head -n 1 | sed -E 's/.*"(https:[^"]+)"/\1/')"
    if [ -z "$DMG_URL" ]; then
        fail "The latest GitHub release has no DMG attached yet.
Download the DMG from https://github.com/$REPO/actions (latest successful run, Artifacts),
then run:  ./install.sh /path/to/ZIPGuru-Universal.dmg"
    fi

    DMG_PATH="$TMP_DIR/ZIPGuru.dmg"
    say "Downloading: $DMG_URL"
    curl -fL --progress-bar "$DMG_URL" -o "$DMG_PATH" \
        || fail "Download failed. Check your internet connection and try again."
fi

say "Opening the disk image..."
hdiutil attach "$DMG_PATH" -nobrowse -readonly -mountpoint "$MOUNT_POINT" -quiet \
    || fail "Could not open the DMG. The file may be corrupted — download it again."
MOUNTED=1

APP_SOURCE="$(find "$MOUNT_POINT" -maxdepth 2 -name "$APP_NAME" -type d | head -n 1)"
[ -n "$APP_SOURCE" ] || fail "$APP_NAME was not found inside the DMG."

say "Installing $APP_NAME into $INSTALL_DIR..."
if [ -e "$INSTALL_DIR/$APP_NAME" ]; then
    run_privileged "$INSTALL_DIR" rm -rf "$INSTALL_DIR/$APP_NAME"
fi
run_privileged "$INSTALL_DIR" ditto "$APP_SOURCE" "$INSTALL_DIR/$APP_NAME"

# Remove the quarantine flag macOS puts on downloaded apps. Without
# this, first launch is blocked and needs Settings > Privacy &
# Security > Open Anyway. ZIPGuru is not notarized yet, so the
# installer clears the flag for you.
say "Removing the quarantine flag (so no 'Open Anyway' step is needed)..."
run_privileged "$INSTALL_DIR/$APP_NAME" \
    xattr -dr com.apple.quarantine "$INSTALL_DIR/$APP_NAME" 2>/dev/null || true

hdiutil detach "$MOUNT_POINT" -quiet >/dev/null 2>&1 || true
MOUNTED=0

# Command-line access: `zipguru` in Terminal runs the same app binary.
say "Creating the 'zipguru' Terminal command..."
run_privileged "/usr/local" mkdir -p "/usr/local/bin"
run_privileged "/usr/local/bin" ln -sf \
    "$INSTALL_DIR/$APP_NAME/Contents/MacOS/ZIPGuru" "$CLI_LINK"

say ""
if "$CLI_LINK" --version >/dev/null 2>&1; then
    "$CLI_LINK" --version
fi
say "ZIPGuru is installed successfully."
say ""
say "Open the app:        open -a ZIPGuru"
say "Use from Terminal:   zipguru --help"
say "Extract ZIP files:   zipguru extract file.zip"
say ""
say "No 'Open Anyway' step is needed — the app opens normally."
