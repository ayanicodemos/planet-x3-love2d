#!/usr/bin/env bash
set -euo pipefail

# Builds a clean planet-x3-love2d.love package containing ONLY open-source engine files
# (zero proprietary Planet X3 assets).

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/planet-x3-love2d.love"

rm -f "$OUT"

python3 - "$ROOT" "$OUT" << 'EOF'
import os, sys, zipfile

root, out = sys.argv[1], sys.argv[2]
files = [
    "conf.lua",
    "main.lua",
    "COPYING",
    "assets/README.md",
    "assets/maplist.bin",
    "assets/mirrors1.dat",
    "assets/mirrors2.dat",
    "assets/mirrors3.dat",
    "src/assets.lua",
    "src/audio.lua",
    "src/crt_shader.lua",
    "src/game.lua",
    "src/i18n.lua",
    "src/icons.lua",
    "src/menu_ui.lua",
    "src/mp.lua",
    "src/mp_spawns.lua",
    "src/net.lua",
    "src/palette.lua",
    "src/pathfind.lua",
    "src/renderer.lua",
    "src/settings.lua",
    "src/zx7.lua",
    "ui/flags/united_states.png",
    "ui/flags/brazil.png",
    "ui/flags/japan.png",
    "ui/flags/israel.png",
    "ui/fonts/NotoSans-Regular.ttf",
    "ui/fonts/NotoSansHebrew-Regular.ttf",
    "ui/fonts/DroidSansFallbackFull.ttf",
    "ui/fonts/PublicPixel.ttf",
    "ui/fonts/x8y12pxDenkiChip.ttf",
]

with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
    for rel in files:
        full = os.path.join(root, rel)
        assert os.path.exists(full), f"Missing file: {full}"
        zf.write(full, rel)

print(f"Built {out} ({os.path.getsize(out)} bytes, {len(files)} files)")
EOF
