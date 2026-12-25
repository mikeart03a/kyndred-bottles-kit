# Running Kyndred (Windows) on Linux via Bottles

This kit lets you run the Windows **Kyndred** desktop app (`Kyndred_*_x64-setup.exe`, a Tauri + Edge WebView2 app — tested with **v1.2.0**, **v1.2.3**, **v1.2.5**, **v1.2.9**, and **v1.2.11**) cleanly on Linux using **Bottles**.

## Why Normal Wine / Default Bottles Fails

Three separate issues break Kyndred out of the box under Wine/Bottles:

1. **NSIS WebView2 installer conflict (Error 4):** If Edge WebView2 is already installed in the bottle, the NSIS setup tries to install an older WebView2 runtime and aborts with *"Higher version already installed"*. Extracting `Kyndred.exe` and `frame_bench.exe` directly from the NSIS installer with `7z` sidesteps this completely.
2. **Wine `ole32.dll` (`RevokeDragDrop`) crash:** On startup, Tauri calls `RevokeDragDrop` on Edge WebView2's child windows. Older/upstream Wine (`soda-11.0-10`, Wine 11.21, `ge-proton11-12`) dereferences a cross-process `IDropTarget` pointer and segfaults. **Steam's Proton Experimental** includes the `GetWindowThreadProcessId` check that fixes this crash.
3. **Black / frozen WebView2 window:** Chromium/WebView2's hardware GPU compositor freezes to a black window over Wine/DXVK, and Tauri overrides the `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` environment variable. Setting `--disable-gpu --disable-gpu-compositing` through the **Windows WebView2 Group Policy registry keys** forces Edge WebView2 to merge the flags anyway.

---

## Requirements

- **Bottles** (Flatpak recommended)
- **Steam** with **Proton Experimental** installed (look under *Library → Tools → Proton Experimental*)
- **`7z`**
  - Debian / Ubuntu / Mint: `sudo apt install 7zip` (or `p7zip-full`)
  - Arch / SteamOS / CachyOS: `sudo pacman -S 7zip`
  - Fedora: `sudo dnf install 7zip`
- Your downloaded `Kyndred_1.2.11_x64-setup.exe` *(or pass `--latest` to the script to auto-download & verify the newest release)*

## Tested Environment

This kit should work across distros (especially when using Bottles via Flatpak), but it was built and tested specifically on:

- **OS:** Linux Mint 22.3 (Zena) — Ubuntu 24.04 LTS base
- **Desktop / Display Server:** Cinnamon 6.6.9 on **X11** *(not tested on Wayland/XWayland—mileage may vary on Arch/Fedora Wayland desktops, especially for system tray and overlay behavior)*
- **Kernel:** Linux `7.0.0-44-generic`
- **Bottles:** `67.12` (Flatpak via Flathub; previously tested on `67.10`/`67.11`)
- **Runner:** Steam **Proton Experimental** (`experimental-11.0-20261203b-x86_64`) copied as `proton-experimental-wine`
- **Edge WebView2 Runtime:** `158.0.4370.61`
- **Kyndred:** `v1.2.0`, `v1.2.3`, `v1.2.5`, `v1.2.9`, and `v1.2.11` (`windows-x86_64`)

---

## Quick Setup

### Step 1: Copy Proton Experimental into Bottles as a Runner
```bash
chmod +x setup-kyndred-bottles.sh
./setup-kyndred-bottles.sh
```
*(This makes a standalone copy of Proton Experimental's Wine engine inside Bottles as `proton-experimental-wine`—it does not modify Steam's files.)*

### Step 2: Import the Bottles Config
1. **Fully quit** (`Ctrl+Q`) and reopen **Bottles** so it sees the new `proton-experimental-wine` runner.
2. Open Bottles' menu (**☰**) → **Preferences / Import & Export** → **Import from Backup** → **Configuration** and select `kyndred-bottles-config.yml`.
3. Wait for Bottles to create the `Kyndred` bottle and install its dependencies (`allfonts`, `vcredist2022`, `webview2`).

### Step 3: Extract & Register Kyndred
Auto-download the latest official Windows release (with SHA256 verification) and install it into the bottle:
```bash
./setup-kyndred-bottles.sh --latest
```
*(Or pass a local installer you already downloaded: `./setup-kyndred-bottles.sh ~/Downloads/Kyndred_1.2.11_x64-setup.exe`.)*

### Step 4: Launch
**Fully quit (`Ctrl+Q`) and reopen Bottles**, open the **Kyndred** bottle, and click **Play** on **Kyndred**!

> **Kyndred 1.2.3+ tip:** Starting in `1.2.3`, Kyndred automatically hides the main app window after you sign in and leaves only the desktop overlay active. If you only see the overlay (or a black backdrop), click **Open Kyndred** from the Kyndred system tray icon to bring the main app window back.

*(Optional: Click **`⋮` → Add Desktop Entry** next to Kyndred to pin it to your Linux application menu. If Bottles is Flatpak, grant `xdg-data/applications` in Flatseal so desktop entries work.)*

### Upgrading to a Newer Kyndred Version Later
When Kyndred releases an update (instead of running the in-app NSIS updater), just re-run Step 3 with `--latest`:
```bash
./setup-kyndred-bottles.sh --latest
```
*(Or pass a downloaded installer path directly: `./setup-kyndred-bottles.sh ~/Downloads/Kyndred_<new-version>_x64-setup.exe`.)*

---

## Manual Setup (Without the Helper Script)

1. Copy `<Steam>/steamapps/common/Proton - Experimental/files` to:
   - Flatpak Bottles: `~/.var/app/com.usebottles.bottles/data/bottles/runners/proton-experimental-wine`
   - Native Bottles: `~/.local/share/bottles/runners/proton-experimental-wine`
2. Restart Bottles and import `kyndred-bottles-config.yml` (Configuration Backup).
   - It automatically sets up the `webview2-fix-black-window` **Registry Rule** (`HKLM` and `HKCU\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments` → `"*"="--disable-gpu --disable-gpu-compositing"`).
3. Extract `Kyndred.exe` and `frame_bench.exe` from `Kyndred_*_x64-setup.exe` using `7z x -tNsis` into the bottle's `drive_c/users/<your-user>/AppData/Local/Kyndred/`.
4. Click **Add Shortcuts...** inside the bottle and select `Kyndred.exe`.

---

## Known Limitations

### Desktop Companion Overlay (`--overlay`) Renders an Opaque Black Backdrop

Kyndred spawns an interactive desktop character inside a full-screen transparent overlay window (`Kyndred.exe --overlay`). On Windows, this relies on DWM per-pixel alpha transparency + DirectComposition so your desktop and other windows remain visible behind the character.

Under Wine/Proton on Linux (especially with WebView2 software compositing enabled), that full-screen transparent overlay breaks in two ways:

1. **Opaque black backdrop:** The transparent area cannot composite alpha against the Linux desktop, so it renders as **solid opaque black** covering your wallpaper and open windows while active.
2. **Non-interactive / click-through focus:** Clicking on the character does **not** interact with the desktop companion—instead, focus falls through to whatever window is behind the overlay, bringing that background window to the front.

![Desktop character overlay rendering with a solid black backdrop over the Linux Mint desktop](assets/overlay-black-backdrop.png)

- **Workaround:** Use the main Kyndred window normally and disable/hide the desktop character overlay. Starting in **Kyndred `1.2.8` / `1.2.9`**, you can also turn off **Stay on top** under **Settings → Display** so other apps (Discord, Firefox, etc.) can cover the overlay cleanly instead of being hidden behind it.

---

## Changelog

### v1.0.5 (2026-12-25)
- Verified end-to-end upgrade and launch compatibility with **Kyndred 1.2.11** (including `1.2.10` changes) on **Bottles 67.12**.
- Added `--latest` mode to `setup-kyndred-bottles.sh`: automatically fetches the newest Windows release from `getkyndred.com/desktop/latest.json`, verifies its SHA256 checksum against `SHA256SUMS-windows-x86_64`, extracts the binaries, and updates the bottle in place.

### v1.0.4 (2026-12-21)
- Verified end-to-end upgrade and launch compatibility with **Kyndred 1.2.9** on **Bottles 67.12**.
- Added a **Kyndred 1.2.8+ / 1.2.9 tip** under Known Limitations noting the new **Stay on top** toggle (*Settings → Display*) so other windows can cover the overlay.
- Updated example installer paths to `Kyndred_1.2.9_x64-setup.exe`.

### v1.0.3 (2026-12-13)
- Verified full end-to-end upgrade and launch compatibility with **Kyndred 1.2.5** and **Bottles 67.12** (Flatpak).
- Updated tested environment details and example installer commands for `v1.2.5`.

### v1.0.2 (2026-12-06)
- Verified compatibility with **Kyndred 1.2.3** (same Tauri 1.8.3 / WebView2 stack as 1.2.0).
- Added a **Kyndred 1.2.3+ tip** explaining how to reopen the main window from the system tray (*Open Kyndred*) when it auto-hides after sign-in.
- Added upgrade instructions and updated `setup-kyndred-bottles.sh` to avoid duplicating the `Kyndred` program entry when upgrading an existing bottle in place.

### v1.0.1 (2026-12-06)
- Added the **Known Limitations** section and screenshot (`assets/overlay-black-backdrop.png`) documenting the desktop character overlay (`--overlay`) opaque black backdrop and click-through focus behavior under Wine/X11.
- Updated `Notes` inside `kyndred-bottles-config.yml` with the overlay caveat.

### v1.0.0 (2026-12-05)
- Initial release with portable Bottles configuration (`kyndred-bottles-config.yml`), embedded WebView2 Group Policy Registry Rule (`--disable-gpu --disable-gpu-compositing`), helper script (`setup-kyndred-bottles.sh`), and manual setup guide for **Kyndred 1.2.0**.
