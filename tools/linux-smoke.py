"""Exercise the packaged Linux executable without opening a desktop window."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile


def run(*args, success=True):
    result = subprocess.run([sys.argv[1], *args], capture_output=True, timeout=60)
    if (result.returncode == 0) != success:
        raise RuntimeError(f"exit {result.returncode}: {result.stderr.decode(errors='replace')}")
    return result.stdout


def check(root):
    modules = root / "node_modules"
    modules.mkdir()
    (root / "package.json").write_text("{}")
    # Random content avoids misleading allocation totals on compressed filesystems.
    data = modules / "large file"
    data.write_bytes(os.urandom(2 * 1024**2))
    (modules / "second name").hardlink_to(data)
    (root / "loop").symlink_to(root, target_is_directory=True)
    with (root / "sparse").open("wb") as file:
        file.truncate(1024**3)

    summary = run(root, "--time").decode()
    print(summary, end="")
    if "0 private, 2 MB, 2 MB bloat in 1 items" not in summary or "\t1\tnode_modules" not in summary:
        raise RuntimeError("Expected one cleanup candidate and one allocation")
    run(root / "missing", "--time", success=False)

    # Exactly one BGRA frame; sample the map itself so sidebar text cannot
    # make a blank or unpainted map pass the check.
    pixels = run(root, "--render", "1", "1.03", "100")
    width, height = 2880, 1800
    if len(pixels) != width * height * 4:
        raise RuntimeError(f"Unexpected frame size: {len(pixels)} bytes")
    red = 0
    for y in range(200, 1500, 20):
        for x in range(100, 1800, 20):
            offset = 4 * (y * width + x)
            b, g, r, a = pixels[offset:offset + 4]
            if a > 128 and r > 80 and r > 2 * max(b, g):
                red += 1
    if red < 100:
        raise RuntimeError(f"Missing red cleanup tile: {red} samples")
    print(f"Rendered {width}x{height} with {red} red samples")


with tempfile.TemporaryDirectory(prefix="leech smoke ") as directory:
    check(Path(directory))