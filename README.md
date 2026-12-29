# Planet X3 — LÖVE2D Port

A native cross-platform (Linux/Windows/macOS) port of the **Planet X3 Open Source Edition** (`px3_ose`) MS-DOS 8086 real-time strategy engine to **[LÖVE (Love2D)](https://love2d.org/)**.

> **Important Legal Notice:** This repository contains **only the open-source game engine** (licensed under GNU GPL v2 or later) and non-proprietary metadata tables (`maplist.bin`, `mirrors*.dat`). It **does not** include any proprietary artwork, maps, or music from the commercial *Planet X3* release. You must provide the asset files from your own legitimate copy of *Planet X3*.

---

## Features

- **Direct loading of original Planet X3 assets** — Pure LuaJIT **ZX7 decompressor** reads the original compressed `.VGA`, `.MAP`, `.DAT`, and `.BIN` files directly without pre-conversion.
- **Pixel-perfect 320×200 VGA renderer** — Exact 256-color VGA palette, transparency compositing (palette index 14), original 8×5 pixel font, nearest-neighbor scaling, resizable window, and fullscreen toggle (`F11`).
- **Full 18.2 Hz RTS simulation** — Ported from the original 8086 assembly (`px3_ose`):
  - All 14 maps (including bonus *Six Islands* map), 3 climates (*Grassy*, *Snowy*, *Desert*), and horizontal/vertical map mirroring.
  - All player units (*Builder*, *Tank*, *Heavy Tank*, *Frigate*, *Scout*, *Soldier*) and buildings (*HQ*, *Power Station*, *Solar Panel*, *Smelter*, *Gas Refinery*, *Factory*, *Radar Station*, *Missile Silo*).
  - Full Protoid enemy AI (*Pyramid* base expansion, *Sentry Pods*, *Clone Facility*, *Academy*, *Protoid Factory*, *Clone/Advanced Walkers*, *Protoid Tanks*).
  - All 4 Radar scan modes (*Metallic*, *Hydroscan*, *Thermal*, *Oscillate*).
  - Nuclear missile targeting and launch, Heavy Tank Sentry/Assault conversion, Tank self-destruct, walls and bridges.
- **Native AdLib / OPL2 FM Music Synthesizer** — 6-channel 2-operator YM3812 FM synthesizer in pure LuaJIT that plays `A_*.BIN` directly (with automatic fallback to PC Speaker `S_*.BIN`), plus PC Speaker SFX from `SOUNDS.BIN`.
- **Binary-compatible Save/Load** — Reads and writes `SAVEGAME.DAT` using the original 32768 + 4112 + 5 byte layout.
- **Keyboard + Mouse Controls** — 100% of original MS-DOS keyboard shortcuts plus optional left-click selection/movement in the playfield and menus.

---

## Requirements

- **LÖVE 11.4+** (`love` package)
- A legitimate copy of **Planet X3** (for the proprietary asset files)

### Installing LÖVE on Linux

```bash
# Ubuntu / Debian
sudo apt update && sudo apt install love

# Arch Linux
sudo pacman -S love

# Fedora
sudo dnf install love
```

---

## Setup & Running

1. **Clone this repository:**
   ```bash
   git clone https://github.com/ayanicodemos/planet-x3-love2d.git
   cd planet-x3-love2d
   ```

2. **Copy your Planet X3 assets into `assets/`:**
   ```bash
   chmod +x setup_assets.sh
   ./setup_assets.sh "/path/to/your/Planet X3/PX3"
   ```
   See [`assets/README.md`](assets/README.md) for the exact list of expected files.

3. **Run the game:**
   ```bash
   love .
   ```

---

## Controls

### General & Navigation
| Key | Action |
|---|---|
| **Arrow Keys** | Move selected unit / Move cursor in browse mode |
| **Enter** | Toggle browse mode / Select unit or send unit to tile |
| **Mouse Left Click** | Select unit/building or send unit to clicked tile |
| **Tab** / **`+`** / **`=`** | Cycle units forward |
| **Shift+Tab** / **`-`** | Cycle units backward |
| **PgDn** / **`]`** | Cycle buildings forward |
| **PgUp** / **`[`** | Cycle buildings backward |
| **Shift + `0`–`9`** | Assign hotkey to active unit/building |
| **`0`–`9`** | Jump to hotkeyed unit/building (in Intro Menu: music jukebox) |
| **`ESC`** | Open In-Game Menu / Cancel current action |
| **`F11`** | Toggle fullscreen |

### Unit & Building Commands
| Unit / Building | Keys |
|---|---|
| **Builder** | `B` Build structure (`E` Smelter, `F` Factory, `P` Power Station, `S` Solar Panel, `G` Gas Refinery, `R` Radar, `M` Missile Silo, `H` HQ), `Z` Bulldoze, `P` Pickup, `D` Drop off, `W` Wall, `V` Bridge |
| **Tank** | `Space` Auto-attack, `M` Manual attack, `D` Self-destruct |
| **Heavy Tank** | `Space` Attack, `S` Convert to Sentry Mode, `A` Convert to Assault Mode |
| **Frigate** | `Space` Attack |
| **Scout** | `M` Manual attack |
| **Headquarters** | `I` Train Infantry (Soldier) |
| **Factory** | `B` Builder, `T` Tank, `H` Heavy Tank, `F` Frigate (coastal), `S` Scout |
| **Radar Station** | `M` Metallic, `H` Hydroscan, `T` Thermal, `O` Oscillate |
| **Missile Silo** | `B` Build missile, `L` Launch, `X`/`Shift+X` and `Y`/`Shift+Y` Set target coordinates |
| **Any busy unit** | `A` Abort current task |

---

## Documentation

For a technical breakdown of how the 16-bit MS-DOS 8086 engine was ported to Lua/LÖVE2D, see [`ARCHITECTURE.md`](ARCHITECTURE.md).

---

## Credits & License

- **Original Planet X3 Engine (`px3_ose`):** David Murray (8-Bit Productions LLC), Jim Leonard, Alex Semenov (shiru8bit), Benedikt Freisen, and contributors — [github.com/planet-x3/px3_ose](https://github.com/planet-x3/px3_ose).
- **ZX7 Compression Format:** Einar Saukas.
- **LÖVE2D Port:** Derived from `px3_ose` under the **GNU General Public License v2.0 or later** (see [`COPYING`](COPYING)).
