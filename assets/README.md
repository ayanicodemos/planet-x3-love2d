# Game Assets

This repository **does not** include the proprietary graphics, maps, or audio files from the commercial release of *Planet X3*.

## Included (Open-Source / Non-Proprietary)
From [`px3_ose`](https://github.com/planet-x3/px3_ose):
- `maplist.bin` — 512-byte map metadata table for the intro menu
- `mirrors1.dat`, `mirrors2.dat`, `mirrors3.dat` — horizontal/vertical map mirroring LUTs

## Required Proprietary Assets
Copy the following files from your legitimate copy of **Planet X3** into this `assets/` directory (or run `../setup_assets.sh "/path/to/PX3"`):

- **Screens & Font:** `MENU.VGA`, `SCREEN1.VGA`, `FONT.VGA`
- **Tilesets:** `TILE1.VGA`, `TILE2.VGA`, `TILE3.VGA`
- **Tile Metadata:** `TILEDAT1.DAT`, `TILEDAT2.DAT`, `TILEDAT3.DAT`
- **Maps:** `MAP00.MAP` through `MAP12.MAP` (and optionally `6ISLAND/SAVEGAME.DAT` truncated to 32768 bytes as `MAP13.RAW`)
- **Audio (optional):**
  - **AdLib / OPL2 (recommended):** `A_MENU.BIN`, `A_MUS01.BIN`–`A_MUS07.BIN`, `A_WIN.BIN`, `A_LOSE.BIN`
  - **Tandy / PCjr (SN76489):** `T_MENU.BIN`, `T_MUS01.BIN`–`T_MUS07.BIN`, `T_WIN.BIN`, `T_LOSE.BIN`
  - **PC Speaker (SFX + fallback music):** `SOUNDS.BIN`, `S_MENU.BIN`, `S_MUS01.BIN`–`S_MUS07.BIN`, `S_WIN.BIN`, `S_LOSE.BIN`
