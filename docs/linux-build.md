# Building Leech on Linux

The Linux build needs the same toolchain as any `ui` app built with Blood:

- Blood 0.0.20 (pinned in `package.blood`; the `blood` CLI installs it on first use)
- Clang 19 or newer (the `ui` package is C23)
- a Vulkan driver
- `wgpu-native` v29 headers and `libwgpu_native.so`
- development headers for Wayland, XCB, xkbcommon, FreeType, HarfBuzz, Fontconfig, D-Bus

## System paths (standard)

On a machine where you may install packages, `pkg/ui/README.md`'s layout is all you need:
headers in `/usr/include`, `wgpu-native` in `/usr/local/{include,lib}`, and `blood build`.

```sh
blood pkg fetch
blood build leech.main --release -o leech
LD_LIBRARY_PATH=/usr/local/lib ./leech "$HOME"
```

## Without root

Blood confines an external FFI package (`ui`, fetched from Git) to its package folder,
`/usr/include` and `/usr/local/include` / `/usr/local/lib`. It also compiles external C
sources with `-fno-gnu-inline-asm`; the `ui` Linux host writes its `.deplibs` entries with
inline assembly. Two workarounds make a rootless build work:

1. Put the headers and libraries in a private prefix (`~/.local/prefix/include`,
   `~/.local/prefix/lib`) and use [bubblewrap](https://github.com/containers/bubblewrap) to
   bind-mount it over `/usr/local` for each build. Every path then looks like
   `/usr/local/include/...` to the compiler's confinement check.
2. Point `BLOOD_CC` at a small clang wrapper that adds the include dirs and re-enables GNU
   inline assembly (`-fgnu-inline-asm` before `--`).

The prefix can be filled from Debian/Ubuntu `.deb` files extracted with `dpkg-deb -x` and
from the `wgpu-linux-x86_64-release.zip` release archive, so nothing needs a package manager.

`wgpu-cc` wrapper used for this build:

```sh
#!/usr/bin/env bash
real="$HOME/.local/sysroot/usr/lib/llvm-21/bin/clang"
args=(); sep=0
for a in "$@"; do
  if [[ "$a" == "--" && $sep -eq 0 ]]; then args+=("-fgnu-inline-asm" "--"); sep=1; else args+=("$a"); fi
done
[[ $sep -eq 0 ]] && args+=("-fgnu-inline-asm")
exec "$real" -DUI_LINUX_HAS_WGPU=1 \
  -I/usr/local/include/freetype2 -I/usr/local/include/harfbuzz -I/usr/local/include/dbus-1.0 \
  "${args[@]}"
```

Build and test:

```sh
prefix="$HOME/.local/prefix"
bwrap --bind / / --dev-bind /dev /dev --proc /proc \
  --ro-bind "$prefix/include" /usr/local/include \
  --ro-bind "$prefix/lib" /usr/local/lib \
  --setenv BLOOD_CC "$HOME/.local/bin/wgpu-cc-prefix" \
  --setenv PATH "$HOME/.blood/bin:/usr/bin:/bin" \
  --chdir "$PWD" \
  blood test

# and the binary
bwrap ... --chdir "$PWD" blood build leech.main --release -o leech
LD_LIBRARY_PATH="$install_prefix/lib" ./leech "$HOME" --time
```

`LD_LIBRARY_PATH` supplies `libwgpu_native.so` at runtime when it does not live in
`/usr/local/lib`.

## What differs from the macOS build

| Part | macOS | Linux |
| --- | --- | --- |
| Folder listing | `getattrlistbulk(2)` | `getdents64` + one `statx(2)` per entry |
| Free space | `struct statfs` (BSD layout) | `struct statfs` (Linux layout) |
| Map | Metal liquid shaders | flat red tiles (no custom material in the `ui` wgpu backend) |
| 3D cutaway | yes | off (`dress_flow` returns false) |
| Trash | macOS Trash via `/usr/bin/trash` | freedesktop Trash: `gio trash`, then `trash-put` |
| Reveal | Finder via `/usr/bin/open -R` | `org.freedesktop.FileManager1.ShowItems`, then `xdg-open` |
| Mount points | skipped through `ATTR_DIR_MOUNTSTATUS` | skipped when `st_dev` differs from the folder |
| Hard links | counted once | counted once (same as macOS) |
| APFS clones | counted once through clone ID | not applicable |
| System roots | `/System/Volumes/Data` alias | none |
| Number font | New York (`/System/Library/Fonts/NewYork.ttf`) | DejaVu Serif (`/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf`) |
| Whole-machine label | `This Mac` | `This Computer` |
