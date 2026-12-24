# Building Leech on Linux

The Linux build needs the same toolchain as any `ui` app built with Blood:

- Blood 0.0.21 (the compiler in use; the UI library is vendored under `vendor/ui`)
- Clang 19 or newer (the `ui` package is C23)
- a Vulkan driver
- `wgpu-native` v29 headers and `libwgpu_native.so`
- development headers for Wayland, XCB, xkbcommon, FreeType, HarfBuzz, Fontconfig, D-Bus

## System paths (standard)

On a machine where you may install packages, headers in `/usr/include` and `wgpu-native` in
`/usr/local/{include,lib}` are enough:

```sh
blood build leech.main --release -o leech
LD_LIBRARY_PATH=/usr/local/lib ./leech "$HOME"
```

## Without root

Fill a private prefix from `.deb` files (`apt-get download …` then `dpkg-deb -x`), the LLVM
release tarball, and `wgpu-linux-x86_64-release.zip`, then point `BLOOD_CC` at a clang wrapper
that adds the include and library dirs. Because `ui` is a workspace member, Blood does not
confine its headers to the package root, so the private prefix works without a mount
namespace. One working layout:

```
~/.local/sysroot/            # dpkg-deb -x of clang-21, libwayland-dev, libxkbcommon-dev,
                             # libxcb1-dev, libxcb-randr0-dev, libxcb-render0-dev,
                             # libfreetype-dev, libharfbuzz-dev, libfontconfig-dev, libdbus-1-dev
~/.local/wgpu-native/        # include/webgpu, lib/libwgpu_native.so from wgpu-native v29
```

`wgpu-cc` wrapper (set `BLOOD_CC` to it):

```sh
#!/bin/sh
sys="$HOME/.local/sysroot"; wg="$HOME/.local/wgpu-native"
exec "$sys/usr/lib/llvm-21/bin/clang" -DUI_LINUX_HAS_WGPU=1 \
  -I"$wg/include" -L"$wg/lib" -Wl,-rpath,"$wg/lib" \
  -I"$sys/usr/include" -I"$sys/usr/include/x86_64-linux-gnu" \
  -I"$sys/usr/include/freetype2" -I"$sys/usr/include/harfbuzz" \
  -I"$sys/usr/include/dbus-1.0" -I"$sys/usr/lib/x86_64-linux-gnu/dbus-1.0/include" \
  -L"$sys/usr/lib/x86_64-linux-gnu" "$@"
```

Then:

```sh
BLOOD_CC="$HOME/.local/bin/wgpu-cc" blood test
BLOOD_CC="$HOME/.local/bin/wgpu-cc" blood build leech.main --release -o leech
LD_LIBRARY_PATH="$HOME/.local/wgpu-native/lib" ./leech "$HOME" --time
```

## Custom materials (the liquid map)

The macOS host registers Metal shaders with `blood_mac_register_material` and draws
`QuadInst.kind == 64 + slot`. The Linux wgpu backend in `vendor/ui/linux/wgpu_linux.c` now has
the same slots (`blood_linux_register_material`, `ui_gpu_register_material`): it appends the
given WGSL fragment entry point to the built-in quad prelude and draws it through `quad_vs`
with premultiplied source-over blending. `liquid.blood` holds `vessel_fs`, `halo_fs` and
`flow_fs` as WGSL; if registration fails the map falls back to flat tiles.

`leech_material.c` is the single entry point (`leech_register_material`): on Linux it forwards
to `blood_linux_register_material`, on macOS to `blood_mac_register_material`, and
`liquid.blood` keeps both shader sources, picking WGSL or MSL with `std.os.linux()`.

## Window frame (client-side decorations)

`ui.Window.server_decor()` asks the host whether the compositor draws the frame (`blood_ui_server_decor`). On Wayland it reports whether `xdg-decoration` negotiated server-side; GNOME advertises no decoration manager, so it returns false and Leech draws its own close/minimize/maximize controls at the window's top-right corner, resizes from the outer 6 pt frame band with a resize cursor, (dark circles, light glyphs; close turns red on hover), which calls `ui.Window.begin_move()` (`blood_ui_begin_move`) to drag the window. `minimize`, `toggle_maximize` and `begin_resize` map to `xdg_toplevel` requests (`set_minimized`, `set_maximized`/`unset_maximized`, `move`, `resize`) using the last pointer-press serial (`vendor/ui/linux/wayland_linux.c`). On X11 the window manager keeps its decorations (`server_decor` true; those operations return 0). The macOS and Windows hosts keep their native frames, where these calls are stubs.

## What differs from the macOS build

| Part | macOS | Linux |
| --- | --- | --- |
| Folder listing | `getattrlistbulk(2)` | `getdents64` + one `statx(2)` per entry |
| Free space | `struct statfs` (BSD layout) | `struct statfs` (Linux layout) |
| Map shaders | MSL via Metal | WGSL via the vendored UI library's material slots |
| Trash | macOS Trash via `/usr/bin/trash` | freedesktop Trash: `gio trash`, then `trash-put` |
| Reveal | Finder via `/usr/bin/open -R` | `org.freedesktop.FileManager1.ShowItems`, then `xdg-open` |
| Window frame | native title bar | CSD controls at the right on GNOME Wayland (`xdg-decoration` absent), WM title bar on X11/KDE/sway |
| Mount points | skipped through `ATTR_DIR_MOUNTSTATUS` | skipped when `st_dev` differs from the folder |
| Hard links | counted once | counted once (same as macOS) |
| APFS clones | counted once through clone ID | not applicable |
| System roots | `/System/Volumes/Data` alias | none |
| Number font | New York (`/System/Library/Fonts/NewYork.ttf`) | DejaVu Serif (`/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf`) |
| Whole-machine label | `This Mac` | `This Computer` |
