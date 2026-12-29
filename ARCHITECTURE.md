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
| `src/audio.lua` | PC Speaker stream decoder & square-wave PCM synthesizer | `src/audio/{soundsys,soundsup}.s` |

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

## 2. Rendering (320×200 Virtual Canvas)

All rendering targets an offscreen 320×200 `love.graphics.Canvas` with `"nearest"` filtering, then blits centered into the window with aspect-ratio-preserving letterboxing.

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

## 4. Audio Synthesis

`src/audio.lua` decodes shiru8bit's compact stream format (`SOUNDS.BIN` and `S_*.BIN` from `src/audio/soundsys.s`):
- Reads per-channel opcodes (`0x01..0xBF` wait frames, `0xC0..0xCF` volume, `0xD0..0xD2` PIT period, `0xD3`/`0xD7`/`0xFC`/`0xFD` back-references).
- Converts 16-bit PIT divisors to frequencies via `1193182 / period` Hz and synthesizes 22,050 Hz 16-bit PCM square waves into `love.sound.newSoundData` sources.

---

## 5. Binary Savegame Format (`SAVEGAME.DAT`)

Saved in LÖVE's user save directory (`~/.local/share/love/planet_x3_love/SAVEGAME.DAT` on Linux) using the exact DOS binary layout:
- `32,768` bytes: `256×128` map array
- `4,096` bytes: 16 × 256-byte unit arrays
- `16` bytes: `tile_set`, `selected_unit`, `game_diff`, `qty_minerals`, `qty_gas`, `qty_energy`, `hotkeys[0..9]`
- `5` bytes: `clock_ticks` (uint16 LE), `clock_seconds`, `clock_minutes`, `clock_hours`
