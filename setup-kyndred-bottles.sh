#!/usr/bin/env bash
set -euo pipefail

# Kyndred (Windows Tauri/WebView2) -> Bottles helper script
#
# Usage:
#   ./setup-kyndred-bottles.sh [path/to/Kyndred_x.y.z_x64-setup.exe] [BottleName]
#
# What this script does:
#   1. Copies Steam's "Proton - Experimental/files" Wine engine into Bottles as
#      a standalone runner named "proton-experimental-wine" (leaves Steam untouched).
#   2. Verifies ole32.dll contains the cross-process RevokeDragDrop fix.
#   3. If an installer .exe path is provided and the bottle already exists:
#      - Extracts Kyndred.exe and frame_bench.exe directly from the NSIS archive
#        (bypassing the EdgeWebView2 "Higher version already installed" error 4).
#      - Applies the WebView2 Registry Policy fix for black/frozen windows.
#      - Registers Kyndred in the bottle's Programs list.

INSTALLER_PATH="${1:-}"
BOTTLE_NAME="${2:-Kyndred}"
RUNNER_NAME="proton-experimental-wine"

# Detect Bottles runners directory (Flatpak or native)
if [[ -d "$HOME/.var/app/com.usebottles.bottles/data/bottles" ]]; then
    BOTTLES_DATA="$HOME/.var/app/com.usebottles.bottles/data/bottles"
    BOTTLES_CLI=(flatpak run --command=bottles-cli com.usebottles.bottles)
elif [[ -d "$HOME/.local/share/bottles" ]]; then
    BOTTLES_DATA="$HOME/.local/share/bottles"
    BOTTLES_CLI=(bottles-cli)
else
    echo "Error: Could not find Bottles data directory. Launch Bottles once first." >&2
    exit 1
fi

# Find Steam's Proton - Experimental/files directory
PROTON_CANDIDATES=(
    "$HOME/.steam/root/steamapps/common/Proton - Experimental/files"
    "$HOME/.local/share/Steam/steamapps/common/Proton - Experimental/files"
    "$HOME/.steam/debian-installation/steamapps/common/Proton - Experimental/files"
    "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/common/Proton - Experimental/files"
)

PROTON_FILES=""
for candidate in "${PROTON_CANDIDATES[@]}"; do
    if [[ -d "$candidate/bin" && -x "$candidate/bin/wine" ]]; then
        PROTON_FILES="$(readlink -f "$candidate")"
        break
    fi
done

if [[ -z "$PROTON_FILES" ]]; then
    echo "Error: Could not find Steam's 'Proton - Experimental'." >&2
    echo "Install 'Proton Experimental' in Steam (Tools) and re-run this script." >&2
    exit 1
fi

RUNNER_DIR="$BOTTLES_DATA/runners/$RUNNER_NAME"
echo "==> Installing standalone Bottles runner '$RUNNER_NAME' from:"
echo "    $PROTON_FILES"
mkdir -p "$BOTTLES_DATA/runners"
rm -rf "$RUNNER_DIR"
cp -a "$PROTON_FILES" "$RUNNER_DIR"

# Optional sanity check for the Proton ole32 RevokeDragDrop fix
OLE32="$RUNNER_DIR/lib/wine/x86_64-windows/ole32.dll"
if command -v objdump >/dev/null 2>&1 && [[ -f "$OLE32" ]]; then
    if objdump -d "$OLE32" | grep -A 35 "<RevokeDragDrop>:" | grep -q "GetWindowThreadProcessId"; then
        echo "==> Verified: ole32.dll includes the cross-process RevokeDragDrop fix."
    else
        echo "Warning: ole32.dll in this Proton build may not include the RevokeDragDrop fix." >&2
        echo "         Make sure 'Proton Experimental' is updated in Steam." >&2
    fi
fi

# Resolve custom_bottles_path from data.yml if configured
BOTTLES_ROOT="$BOTTLES_DATA/bottles"
if [[ -f "$BOTTLES_DATA/data.yml" ]]; then
    CUSTOM_PATH="$(awk -F': ' '/^custom_bottles_path:/{print $2}' "$BOTTLES_DATA/data.yml" | tr -d "\"' \r")"
    if [[ -n "$CUSTOM_PATH" && -d "$CUSTOM_PATH" ]]; then
        BOTTLES_ROOT="$CUSTOM_PATH"
    fi
fi

BOTTLE_DIR="$BOTTLES_ROOT/$BOTTLE_NAME"

if [[ -z "$INSTALLER_PATH" ]]; then
    echo ""
    echo "Runner '$RUNNER_NAME' is ready!"
    echo "Next steps in Bottles:"
    echo "  1. Fully restart Bottles (Ctrl+Q, then reopen)."
    echo "  2. Import 'kyndred-bottles-config.yml' via:"
    echo "     Menu -> Import & Export -> Import from Backup -> Configuration"
    echo "  3. Re-run this script with your Kyndred installer path to extract & register it:"
    echo "     $0 ~/Downloads/Kyndred_1.2.3_x64-setup.exe $BOTTLE_NAME"
    exit 0
fi

if [[ ! -f "$INSTALLER_PATH" ]]; then
    echo "Error: Installer not found: $INSTALLER_PATH" >&2
    exit 1
fi

if [[ ! -d "$BOTTLE_DIR/drive_c" ]]; then
    echo "Error: Bottle '$BOTTLE_NAME' not found at: $BOTTLE_DIR" >&2
    echo "Import 'kyndred-bottles-config.yml' in Bottles first, then re-run this script." >&2
    exit 1
fi

if ! command -v 7z >/dev/null 2>&1; then
    echo "Error: '7z' (p7zip-full / 7zip) is required to extract the NSIS installer." >&2
    exit 1
fi

APP_DIR="$BOTTLE_DIR/drive_c/users/$USER/AppData/Local/Kyndred"
TMP_EXTRACT="$(mktemp -d)"
trap 'rm -rf "$TMP_EXTRACT"' EXIT

echo "==> Extracting Kyndred binaries from NSIS installer..."
7z x -y -tNsis -o"$TMP_EXTRACT" "$INSTALLER_PATH" Kyndred.exe frame_bench.exe >/dev/null

mkdir -p "$APP_DIR"
cp -f "$TMP_EXTRACT/Kyndred.exe" "$APP_DIR/"
if [[ -f "$TMP_EXTRACT/frame_bench.exe" ]]; then
    cp -f "$TMP_EXTRACT/frame_bench.exe" "$APP_DIR/"
fi

echo "==> Switching bottle '$BOTTLE_NAME' to runner '$RUNNER_NAME'..."
"${BOTTLES_CLI[@]}" edit -b "$BOTTLE_NAME" --runner "$RUNNER_NAME"

echo "==> Applying WebView2 Group Policy registry keys (prevents black/frozen window)..."
WINEPREFIX="$BOTTLE_DIR" "$RUNNER_DIR/bin/wine" reg add \
    'HKLM\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments' \
    /v '*' /t REG_SZ /d '--disable-gpu --disable-gpu-compositing' /f >/dev/null
WINEPREFIX="$BOTTLE_DIR" "$RUNNER_DIR/bin/wine" reg add \
    'HKCU\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments' \
    /v '*' /t REG_SZ /d '--disable-gpu --disable-gpu-compositing' /f >/dev/null
WINEPREFIX="$BOTTLE_DIR" "$RUNNER_DIR/bin/wineserver" -w

if "${BOTTLES_CLI[@]}" programs -b "$BOTTLE_NAME" 2>/dev/null | grep -qx -- "- Kyndred"; then
    echo "==> 'Kyndred' is already registered in Bottles Programs (updated binaries in place)."
else
    echo "==> Registering Kyndred in Bottles Programs..."
    "${BOTTLES_CLI[@]}" add -b "$BOTTLE_NAME" -n Kyndred -p "$APP_DIR/Kyndred.exe"
fi

echo ""
echo "Done! Fully quit and reopen Bottles, then click Play on Kyndred."
