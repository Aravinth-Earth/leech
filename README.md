# Leech 🩸

A native disk explorer built with [Blood](https://github.com/anomalyco/blood). Find large files, review worktrees and clear build caches. This fork adds a Linux build: native Wayland/X11 window, the same liquid map and 3D cutaway, freedesktop Trash, file-manager reveal.

Started with no folder, the window opens on a welcome screen — nothing is read until you pick **This Computer**, **Home** or **Open…**. `leech FOLDER` skips it and scans straight away.

Leech draws the disk as it scans. Larger tiles use more space. Red shows folders worth a closer look, such as build output, package caches and local model downloads. Switch to **3D** to see every level from the scanned folder through the folders you have opened, down to the traced file — the largest under the current folder, or the item picked in the map. Each layer has its own size scale.

![Leech showing the path from a sample workspace to node_modules](docs/leech.png)

## Install (Linux)

Grab the latest release: https://github.com/Aravinth-Earth/leech/releases

- **.deb** (system install): `sudo apt install ./leech_<ver>_amd64.deb`, then run `leech`
- **tarball** (no root): unpack `leech-<ver>-linux-x64.tar.gz`, run `./install-local.sh`; it
  installs to `~/.local/bin/leech` with the desktop entry

To update: at startup Leech checks GitHub for a newer release in the background. The footer holds the update place — a quiet **Check updates** button; while it runs the footer says “Checking…” and then the answer (“Leech is up to date (v0.2.2).” or the error); when a newer release exists the button becomes a highlighted **Update 0.1.8**. Clicking it (or `leech --update`) downloads the release, verifies `SHA256SUMS.txt` and replaces the binary (and `libwgpu_native.so`) in a user install; a read-only `.deb` install prints the download link instead. `leech --version` prints the current version.

To cut a release: bump `VERSION` in `update.blood`, tag `v<version>` and push the tag —
`.github/workflows/release.yml` builds the tarball, the `.deb` and `SHA256SUMS.txt` and attaches
them to the GitHub Release. `packaging/build-release.sh <version>` does the same build locally
into `dist/`.

## Build and run

### macOS

Use an Apple silicon Mac with macOS 15 or later, Xcode Command Line Tools 16.3 or later and [Blood](https://blood-lang.org). The project pins Blood 0.0.20 and the UI library revision.

```sh
git clone https://github.com/cyriltovena/leech.git
cd leech
blood build leech.main --release -o leech
./leech "$HOME"
```

### Linux

Needs Clang 19 or newer, a Vulkan driver, `wgpu-native` v29 in `/usr/local`, and the development packages for Wayland, XCB, xkbcommon, FreeType, HarfBuzz, Fontconfig and D-Bus. On Ubuntu:

```sh
sudo apt install clang libwayland-dev libxcb1-dev libxcb-randr0-dev libxcb-render0-dev \
  libxkbcommon-dev libfreetype-dev libharfbuzz-dev libfontconfig-dev libdbus-1-dev
# unpack the wgpu-linux-x86_64-release.zip from https://github.com/gfx-rs/wgpu-native/releases/tag/v29.0.1.1
sudo cp -r include/webgpu /usr/local/include/ && sudo cp lib/libwgpu_native.so /usr/local/lib/
```

Point `BLOOD_CC` at a clang wrapper when the headers or libraries live outside the system paths the compiler trusts (see `docs/linux-build.md` for a wrapper and a build without root), then:

```sh
blood build leech.main --release -o leech
./leech "$HOME"        # or ./leech / for the whole machine
./leech "$HOME" --time  # print scan statistics without a window
```

`gio trash` (GLib) moves folders to the Trash; `trash-put` from trash-cli is the fallback. Reveal uses `org.freedesktop.FileManager1` over D-Bus, then `xdg-open`.

The UI library is vendored under `vendor/ui`; this fork adds custom WGSL material slots to its Linux wgpu backend, which the map's liquid shaders use (`vendor/README.md`).

On Wayland compositors that leave decorations to the client (GNOME), Leech draws its own window controls at the window's top-right corner, and dragging the window's outer edge resizes it (the pointer turns into a resize arrow on the frame) — minimize, maximize, close, as dark circles with light glyphs — and dragging the header moves the window. On X11, KDE, sway and other compositors with server-side decorations, the compositor's title bar is used instead.

## Find and review folders

- Search by path or category. Combine categories with size and age filters. **Matches only** resizes the map to show the results.

- Click a folder to inspect it. Use **Reveal** to check it in your file manager (Finder on macOS).

- In **Cleanup**, check multiple folders across pages. In 3D, open **Review folders** first. Select **Review** to see the paths and combined size. Use **Back** to edit the selection.

- Click **This Computer** (`This Mac` on macOS) to clear the file trace and return to the root. Drag the 3D map to turn it.

- On Linux, **Open…** asks the desktop (zenity, kdialog or yad) for another folder and starts a new scan
  there; **Home** and **This Computer** switch to `$HOME` and the whole machine in one click. **This
  Computer** reads `/proc/self/mountinfo` and scans every mounted block filesystem together: one tile
  per volume (the root filesystem as *System disk*, other disks under their mount name), each with its
  own tree, while temps, snaps, fuse portals and kernel filesystems stay out. Without `/proc` it falls
  back to `/` alone. The launcher entry (`packaging/install-desktop.sh`) puts Leech in the application
  menu with *Scan Home* and *Scan This Computer* actions, and accepts a folder as its first argument
  (`leech ~/projects`).

**Check each path before you move it.** Leech uses file and folder names to identify cleanup candidates. A match can still contain files you need. The confirmation moves the selected folders to the desktop Trash. Each move can succeed or fail independently. Leech never empties the Trash. The size estimate can differ from the space you recover.

## Git worktrees

Worktrees and individual large files are for inspection only. Run Git checks only on repositories you trust. Local checks use cached remote information. The optional GitHub check uses an authenticated `gh` CLI to look up the commit and pull requests on GitHub. Leech does not fetch, push or remove worktrees.

## Development

```sh
blood test
blood check
blood lint
```

Run `./leech "$HOME" --time` to print scan statistics without opening a window. The optional `--render` mode writes raw BGRA frames to standard output. Use sample folders for recordings because paths and file names are visible.

Linux differences from the macOS build:

- The liquid shaders (`vessel_fs`, `halo_fs`, `flow_fs`) are WGSL on Linux through the vendored UI
  library's material slots, MSL on macOS. When a shader fails to compile, the map falls back to
  flat tiles.
- Cleanup uses the freedesktop.org Trash through `gio trash` or `trash-put` instead of macOS Trash.
- Mount points other than the scanned root are skipped, the same way the macOS build skips other volumes.
- The scanner reads `getdents64` names plus one `statx(2)` per entry; APFS clones have no Linux counterpart, so hard links are the only shared blocks.
- The number font is DejaVu Serif (`/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf`).

[MIT license](LICENSE)
