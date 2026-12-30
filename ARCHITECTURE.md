# Architecture & Technical Reference

This document describes how the original 16-bit x86 real-mode MS-DOS engine ([`px3_ose`](https://github.com/planet-x3/px3_ose)) is mapped to **LÖVE2D (LuaJIT)**.

---

## Module Overview

| File | Responsibility | Original `px3_ose` Counterpart |
|---|---|---|
| `conf.lua` | LÖVE2D window configuration (960×600, resizable, vsync) | — |
| `main.lua` | LÖVE lifecycle callbacks (`load`, `update`, `draw`, input) | `src/maingame/main.s` |
| `src/zx7.lua` | Pure-Lua ZX7 bitstream decompressor | `src/3rdparty/zx7_8086.s` |
| `src/palette.lua` | 256-color VGA palette, tile transparency mask, radar LUT | `src/video/palsluts.s`, `src/maingame/radar.s` |
| `src/assets.lua` | Loads & caches VGA screens, tilesets, fonts, maps, metadata | `src/system/diskio.s` |
| `src/renderer.lua` | 320×200 virtual canvas, HUD, pixel font, cursors, menus, radar | `src/video/*.s`, `src/maingame/{coords,windows,menus,gameover}.s` |
| `src/game.lua` | 18.2 Hz simulation, SoA entity arrays, AI, controls, save/load | `src/maingame/{game,builder,backgrnd,savegame}.s` |
| `src/audio.lua` | Win95/MSX/AdLib FM, Tandy PSG & PC Speaker synthesizer | `src/audio/{soundsys,soundsup}.s` |
| `src/pathfind.lua` | Bounded binary-heap A\* pathfinder for 256×128 tile grid | — |
| `src/settings.lua` | Persists audio/color/camera/CRT preferences (`px3_settings.txt`) | — |

---

## 1. Asset Pipeline & ZX7 Decompression

In DOS, `px3_ose` loads compressed assets into a 64 KB `SCRATCHSEG` and decompresses them in place with `dzx7_speed`. In LÖVE2D:

- `src/zx7.lua` implements the exact forward ZX7 Elias-gamma bitstream algorithm using LuaJIT's `bit` library.
- **Tilesets (`TILE1..3.VGA`):** Decompress to 65,535 bytes (256 tiles × 16×16 indexed pixels). `src/assets.lua` packs each tileset into two 256×256 `Image` atlases (opaque and transparent where palette index `14` has `alpha = 0` for tiles marked in `TRANSPARENCY`).
- **Screens (`MENU.VGA`, `SCREEN1.VGA`):** Decompress to 64,000 bytes (320×200 indexed pixels) and map through `palette.VGA`.
- **Font (`FONT.VGA`):** Decompresses to 305 bytes (61 glyphs × 5 bytes = 8×5 1bpp bitmaps for ASCII `32..92`), pre-rendered into a 488×5 white glyph atlas tinted at draw time.
- **Tile Metadata (`TILEDAT1..3.DAT`):** Decompresses to 3,840 bytes:
  - `0..3071`: 256 × 12-byte ASCII tile names
  - `3072..3327`: `TILEATTRIB` bitmask (bit 0: passable, bit 1: buildable, bit 2: bulldozable, bit 3: weapon-destructible, bit 4: pickupable, bit 5: unit/building, bit 6/7: 2×2 building right/bottom offset)
  - `3328..3583`: `TILEDESTRUCT` replacement tile ID on destruction
  - `3584..3839`: `TILESTRENGTH` durability

---

## 2. Dynamic Rendering, Color Modes & Pixel-Art Cursor

- **Dynamic & Classic Viewport:** Gameplay renders to a dynamic offscreen `love.graphics.Canvas` sized to `floor(window_w / zoom) × floor(window_h / zoom)` (zoom `1×..4×` via mouse wheel), seamlessly extending `SCREEN1.VGA`'s top (10px) and bottom (46px) HUD bezels while expanding the tile playfield to fill the window. Classic `320×200` mode can be toggled at any time from the `ESC` menu.
- **9 Retro Color Modes (`src/palette.lua`):** All indexed VGA assets (`MENU.VGA`, `SCREEN1.VGA`, `TILE1..3.VGA`) are cached in RAM post-ZX7 decompression and re-mapped live through `palette.ACTIVE` (including `px3_ose`'s exact `VGA_TO_IRGB_LUT` for EGA/Composite, nearest-color perceptual mapping for 4-color CGA CMY/RGY, and luminance ramps for Hercules P1 Green, P3 Amber, CGA B&W, and 16-level Grayscale). HUD elements, radar scans, and the custom VGA pixel-art mouse cursors (arrow & targeting crosshair) also pull directly from `palette.ACTIVE`.

- Playfield viewport: `(8, 10)` displaying `19×9` (standard) or `11×9` (reduced) tiles of 16×16 pixels.
- Exact HUD layout from `coords.s`:
  - Top bar (`y = 2`): Minerals (`x = 40`), Gas (`x = 120`), Energy (`x = 200`), Clock (`x = 248`)
  - Coordinates (`y = 157`): X (`x = 40`), Y (`x = 84`)
  - Message log (`0, 176`, 3 lines × 14 chars)
  - Status window (`120, 164`, `100×36`)
  - Command window (`224, 164`, `96×36`)
- Radar scans render a 256×128 `ImageData` at `(32, 24)` using `palette.RADAR_LUT` bitmasks (`1` hydro, `2` oscillate, `4` thermal, `8` metallic).

---

## 3. Simulation & Entity Model

The DOS engine hooks `INT 08h` at 72.8 Hz and triggers `BACKGROUND_ROUTINE` every 4 ticks (**18.2065 Hz**). `src/game.lua` reproduces this with a fixed-timestep accumulator (`tick_interval = 1 / 18.2065`).

### Structure-of-Arrays (SoA) Unit Partitioning
All 256 unit slots are stored in parallel 0-indexed tables (`unit_type`, `unit_x`, `unit_y`, `unit_dest_x`, `unit_dest_y`, `unit_tile`, `unit_tile_under`, `unit_health`, `unit_working`, `unit_gen_a/b/c`, `unit_timer`, `unit_ai`, `unit_alt_x/y`):

| Slot Range | Ownership / Role |
|---|---|
| `0..19` | Player mobile units (max 20) |
| `20..63` | Player buildings (max 44) |
| `64..127` | Enemy Protoid mobile units |
| `128..195` | Enemy Protoid buildings & sentry pods |
| `196..211` | Projectiles, explosions, nuclear missiles |

Each simulation tick decrements `unit_timer[u]` for active units; when it reaches `0`, `run_unit_ai(u, unit_ai[u])` dispatches the unit's state machine.

---

## 4. Audio Synthesis (Win95 OPL3, MSX MoonSound, AdLib OPL2, Tandy SN76489, PC Speaker)

`src/audio.lua` decodes shiru8bit's compact stream format (`A_*.BIN`, `T_*.BIN`, `S_*.BIN`, and `SOUNDS.BIN` from `src/audio/soundsys.s`) with 5 live-selectable profiles:
- **Win95 (`A_*.BIN`, default):** Stereo Sound Blaster 16 / OPL3-inspired renderer — pans the 6 FM channels across L/R, layers a subtle 4-op style detuned carrier voice, and applies a gentle analog output low-pass filter.
- **MSX (`A_*.BIN`):** Stereo MoonSound / OPL4-inspired renderer — adds sub-octave bass reinforcement, crystalline 2× harmonic shimmer on melodic channels, and a cross-coupled stereo spatial reverb.
- **AdLib / OPL2 (`A_*.BIN`):** Authentic mono 6-channel 2-operator YM3812 FM synthesizer (`fnum * 49716 / 2^(20 - block)` Hz, 4 OPL2 waveforms, 0.75 dB/step attenuation).
- **Tandy / PCjr (`T_*.BIN`):** 4-channel SN76489 PSG synthesizer (3 square-wave tone channels + 15-bit LFSR white/periodic noise channel).
- **PC Speaker (`SOUNDS.BIN` SFX + `S_*.BIN`):** 16-bit PIT square-wave PCM synthesizer.

---

## 5. Binary Savegame Format (`SAVEGAME.DAT`)

Saved in LÖVE's user save directory (`~/.local/share/love/planet_x3_love/SAVEGAME.DAT` on Linux) using the exact DOS binary layout:
- `32,768` bytes: `256×128` map array
- `4,096` bytes: 16 × 256-byte unit arrays
- `16` bytes: `tile_set`, `selected_unit`, `game_diff`, `qty_minerals`, `qty_gas`, `qty_energy`, `hotkeys[0..9]`
- `5` bytes: `clock_ticks` (uint16 LE), `clock_seconds`, `clock_minutes`, `clock_hours`
