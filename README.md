# Planet X3 — LÖVE2D Port

<p align="center">
  <strong>English</strong> | <a href="README.pt-BR.md">Português (BR)</a> | <a href="README.ja.md">日本語</a>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="Planet X3 running natively on Linux with LÖVE2D" width="760">
</p>

Play **Planet X3** — the classic retro MS-DOS real-time strategy game created by David Murray (*The 8-Bit Guy*) — right in a modern window on **Linux, Windows, or macOS**, without needing DOSBox!

This project is a fan-made port of the open-source engine ([`px3_ose`](https://github.com/planet-x3/px3_ose)) rewritten for **[LÖVE (Love2D)](https://love2d.org/)**. It reads your original game files directly, keeps the crisp 1990s VGA pixel art intact, and even synthesizes the classic **AdLib (OPL2)** soundtrack on the fly.

> **Note about game files:** Just like the original open-source engine, this repository only contains the **game engine itself** — it does **not** include the artwork, maps, or music from the commercial release of *Planet X3*. You'll need to copy those files from your own copy of the game (it takes less than a minute — see below!).

---

## What's Inside?

- **Dynamic widescreen playfield** — Resize the window or press `F11` for fullscreen to see much more of the map at once! Use the **mouse wheel** to zoom (1×–4×) or toggle between **Dynamic** and **Classic 320×200** in the `ESC` menu.
- **Full RTS mouse support + custom pixel-art cursor** — Left-click to select units or click command buttons, right-click to move/attack/cancel, and middle-drag to pan the camera — all with a retro VGA pixel-art arrow & targeting reticle.
- **9 Retro Color Modes** — Switch live at any time (`F2` or via menus) between **VGA 256**, **EGA 16**, **CGA Composite**, **CGA Cyan/Magenta**, **CGA Red/Green/Yellow**, **Hercules Green CRT**, **Amber CRT**, **CGA Monochrome**, and **Grayscale**.
- **Live audio chip selector** — Switch between **AdLib (OPL2 FM)**, **Tandy (SN76489 PSG)**, and **PC Speaker** right inside the menus, plus the original sound effects.
- **All maps & climates** — Supports all 14 maps (including the bonus *Six Islands* map), Grassy / Snowy / Desert themes, and horizontal/vertical map mirroring.
- **Full gameplay** — Build your base, gather minerals, gas, and energy, train units, scan with radar, launch nuclear missiles, and battle the Protoids.
- **Keyboard + Mouse support** — Every classic MS-DOS shortcut works, plus you can simply click on the map or menus with your mouse.
- **Compatible saves** — Saves and loads using the same `SAVEGAME.DAT` format as the original DOS version.

---

## How to Play (Step by Step)

### 1. Install LÖVE2D
You only need [LÖVE](https://love2d.org/) (version 11.4 or newer):

- **Ubuntu / Debian / Linux Mint:**
  ```bash
  sudo apt update && sudo apt install love
  ```
- **Arch Linux / Manjaro:**
  ```bash
  sudo pacman -S love
  ```
- **Fedora:**
  ```bash
  sudo dnf install love
  ```
- **Windows / macOS:** Download the installer from [love2d.org](https://love2d.org/).

### 2. Download this project
```bash
git clone https://github.com/ayanicodemos/planet-x3-love2d.git
cd planet-x3-love2d
```

### 3. Add your Planet X3 game files
Run the helper script pointing to the folder where your copy of *Planet X3* is located:
```bash
chmod +x setup_assets.sh
./setup_assets.sh "/path/to/your/Planet X3/PX3"
```
*(Prefer doing it manually? Check [`assets/README.md`](assets/README.md) for the list of files to copy into `assets/`.)*

### 4. Launch the game!
```bash
love .
```

---

## Quick Controls Guide

| Action | How to do it |
|---|---|
| **Move unit / Move cursor** | Arrow keys (or click on the map!) |
| **Select unit or send unit somewhere** | `Enter` (or left-click) |
| **Switch between your units** | `Tab`, `+`, or `-` |
| **Switch between your buildings** | `PgDn` / `]` or `PgUp` / `[` |
| **Save / jump to quick hotkeys** | `Shift + 0–9` to save, `0–9` to jump |
| **Attack** | `Space` (auto/attack) or `M` (manual aim) |
| **Builder actions** | `B` Build, `Z` Bulldoze, `P` Pick up, `D` Drop off, `W` Wall, `V` Bridge |
| **Factory / HQ production** | Select building and press the letter shown on the bottom-right panel |
| **Radar scans** | Select Radar Station and press `M`, `H`, `T`, or `O` |
| **Missile Silo** | `B` Build missile, `X`/`Y` (+ `Shift`) aim coordinates, `L` Launch |
| **Abort current task** | `A` |
| **Pause / Save / Options Menu** | `ESC` |
| **Cycle retro color modes** | `F2` (or `COLOR` in menus) |
| **Fullscreen** | `F11` |

*Tip: On the title screen, pressing `0`–`9` works as a music jukebox!*

---

## Want to Peek Under the Hood?

If you're curious about how an 8086 MS-DOS assembly game was translated into Lua and LÖVE2D, check out [`ARCHITECTURE.md`](ARCHITECTURE.md).

---

## Credits & License

- **Original Game & Open-Source Engine (`px3_ose`):** David Murray (8-Bit Productions LLC), Jim Leonard, Alex Semenov (shiru8bit), Benedikt Freisen, and contributors — [github.com/planet-x3/px3_ose](https://github.com/planet-x3/px3_ose).
- **ZX7 Compression:** Einar Saukas.
- **License:** GNU General Public License v2.0 or later ([`COPYING`](COPYING)).
