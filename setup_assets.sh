#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "Usage: $0 <path-to-planet-x3-folder>"
    echo "Example: $0 \"../Planet X3.ver.1.1.English/PX3\""
    exit 1
fi

SRC_DIR="$1"
DEST_DIR="$(cd "$(dirname "$0")" && pwd)/assets"

if [ ! -d "$SRC_DIR" ]; then
    echo "Error: directory not found: $SRC_DIR"
    exit 1
fi

mkdir -p "$DEST_DIR"

echo "Copying Planet X3 assets from: $SRC_DIR"
shopt -s nullglob nocaseglob

copied=0
for pattern in "*.vga" "*.map" "tiledat*.dat" "sounds.bin" "a_*.bin" "t_*.bin" "s_*.bin"; do
    for f in "$SRC_DIR"/$pattern; do
        base="$(basename "$f")"
        cp "$f" "$DEST_DIR/${base^^}"
        copied=$((copied + 1))
    done
done

# Optional bonus map "Six Islands" (MAP13)
if [ -f "$SRC_DIR/6ISLAND/SAVEGAME.DAT" ]; then
    cp "$SRC_DIR/6ISLAND/SAVEGAME.DAT" "$DEST_DIR/MAP13.RAW"
    truncate -c -s 32768 "$DEST_DIR/MAP13.RAW"
    echo "Extracted bonus map: MAP13.RAW (Six Islands)"
fi

echo "Done! Copied $copied asset files into $DEST_DIR"
