# Leech 🩸

A native macOS disk explorer built with [Blood](https://github.com/anomalyco/blood) and Metal.

Leech draws the disk as it scans. Larger tiles use more space. Red shows folders worth a closer look, such as build output, package caches and local model downloads. Switch to **3D** to follow a large file through its parent folders. Each layer has its own size scale.

![Leech showing the path from a sample workspace to node_modules](docs/leech.png)

## Build and run

Use an Apple silicon Mac with macOS 15 or later, Xcode Command Line Tools 16.3 or later and [Blood](https://blood-lang.org). The project pins Blood 0.0.20 and the UI library revision.

```sh
git clone https://github.com/cyriltovena/leech.git
cd leech
blood build leech.main --release -o leech
./leech "$HOME"
```

Pass a folder to limit the scan. Use `./leech /` for **This Mac**. macOS can restrict access to some folders. Leech reports skipped folders. Press **⌘R** to rescan.

## Build a local macOS app

With the prerequisites above, run these commands from the repository root.

```sh
./scripts/package-macos.sh
mkdir -p "$HOME/Applications"
mv -i dist/Leech.app "$HOME/Applications/"
```

For upgrades, quit Leech and replace the previous app in Finder. Press **⌘Space** and type **Leech** to open it. Launching without a folder starts the This Mac scan. To scope a scan, use `open -n "$HOME/Applications/Leech.app" --args "$HOME/Documents"`.

Pass an existing arm64 release executable to the script to skip compilation, for example `./scripts/package-macos.sh ./leech`. The app is ad hoc signed for local use. Public distribution requires separate signing and notarization for normal Gatekeeper acceptance.

## Find and review folders

- Search by path or category. Combine categories with size and age filters. **Matches only** resizes the map to show the results.
- Click a folder to inspect it. Use **Reveal** to check it in Finder.
- In **Cleanup**, check multiple folders across pages. In 3D, open **Review folders** first. Select **Review** to see the paths and combined size. Use **Back** to edit the selection.
- Click **This Mac** to clear the file trace and return to the root. Drag the 3D map to turn it.

**Check each path before you move it.** Leech uses file and folder names to identify cleanup candidates. A match can still contain files you need. The confirmation moves the selected folders to the macOS Trash. Each move can succeed or fail independently. Leech never empties the Trash. The size estimate can differ from the space you recover.

## Git worktrees

Worktrees and individual large files are for inspection only. Run Git checks only on repositories you trust. Local checks use cached remote information. The optional GitHub check uses an authenticated `gh` CLI to look up the commit and pull requests on GitHub. Leech does not fetch, push or remove worktrees.

## Development

```sh
blood test
blood check
blood lint
```

Run `./leech "$HOME" --time` to print scan statistics without opening a window. The optional `--render` mode writes raw BGRA frames to standard output. Use sample folders for recordings because paths and file names are visible.

[MIT license](LICENSE)
