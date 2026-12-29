# Planet X3 (LÖVE2D Port)

<p align="center">
  <strong>English</strong> | <a href="README.pt-BR.md">Português (BR)</a> | <a href="README.ja.md">日本語</a>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="Planet X3 running on Linux with LÖVE2D" width="760">
</p>

Ever wanted to play **Planet X3** (David Murray's awesome MS-DOS RTS) in a normal window on Linux, Windows, or macOS without messing around with DOSBox configs? That's basically why this exists.

It's a port of the open-source 8086 engine ([`px3_ose`](https://github.com/planet-x3/px3_ose)) rewritten for **[LÖVE](https://love2d.org/)**. It reads your original game files straight off the disk, keeps the chunky 90s VGA pixels crisp, and even emulates the old AdLib, Tandy, and PC Speaker sound chips in software.

> **Quick legal heads-up:** There are **no** commercial Planet X3 graphics, maps, or music in this repo. Just like `px3_ose`, this is only the engine. You'll need to copy the assets from your own copy of the game (takes about 30 seconds). Don't panic, there's a script for that below.

---

## Stuff it does

* **Bigger playfield (Widescreen):** Resize the window or hit `F11` for fullscreen and the map expands to fill the screen (kinda like a TARDIS, bigger on the inside). Scroll the mouse wheel to zoom 1×–4×, or switch back to classic `320×200` in the `ESC` menu if you want the authentic cramped 1990s experience.
* **Actual mouse support:** Left-click selects units or clicks the command buttons, right-click moves/attacks/cancels, and middle-drag pans the camera. Comes with a custom pixel-art pointer and targeting crosshair so your OS cursor doesn't ruin the vibe.
* **9 retro color modes:** Hit `F2` anytime (or check the menus) to flip between VGA 256, EGA 16, CGA Composite, CGA Cyan/Magenta, CGA Red/Green/Yellow, Hercules Green (instant Matrix mode), Amber CRT, CGA B&W, and Grayscale.
* **Switch sound chips live:** Toggle between **Win95 Sound** (stereo Sound Blaster 16 / OPL3-style), **MSX Sound** (MoonSound / OPL4-style stereo with harmonic shimmer & reverb), **AdLib (OPL2)**, **Tandy (SN76489)**, and **PC Speaker** right inside the menus and hear the music change on the spot.
* **All 14 maps & climates:** Includes Grassy, Snowy, Desert, map mirroring, and the bonus *Six Islands* map.
* **DOS-compatible saves:** Uses the exact same `SAVEGAME.DAT` format as the original game.

---

## Getting it running

### 1. Grab LÖVE2D (11.4+)
* **Ubuntu / Debian / Mint:** `sudo apt update && sudo apt install love`
* **Arch / Manjaro:** `sudo pacman -S love`
* **Fedora:** `sudo dnf install love`
* **Windows / macOS:** Grab it from [love2d.org](https://love2d.org/).

### 2. Clone this repo
```bash
git clone https://github.com/ayanicodemos/planet-x3-love2d.git
cd planet-x3-love2d
```

### 3. Copy your Planet X3 files over
Point the helper script at your `PX3` folder:
```bash
chmod +x setup_assets.sh
./setup_assets.sh "/path/to/your/Planet X3/PX3"
```
*(If you'd rather copy files by hand, [`assets/README.md`](assets/README.md) has the exact list.)*

### 4. Play!
```bash
love .
```

---

## Controls

| What | Keys / Mouse |
|---|---|
| Move unit / cursor | Arrow keys |
| Select unit / click command | Left click or `Enter` |
| Move unit / attack enemy / cancel | Right click |
| Pan camera | Middle-click drag |
| Zoom (in dynamic mode) | Mouse wheel |
| Cycle units | `Tab`, `+`, `-` |
| Cycle buildings | `PgDn` (`]`), `PgUp` (`[`) |
| Hotkeys | `Shift + 0–9` to save, `0–9` to jump |
| Fire | `Space` (auto) or `M` (manual) |
| Builder | `B` Build, `Z` Bulldoze, `P` Pickup, `D` Drop, `W` Wall, `V` Bridge |
| Missile Silo | `B` Build, right-click (or `X`/`Y`) to aim, `L` Launch |
| Abort task | `A` |
| Switch color mode | `F2` |
| Pause / Options | `ESC` |
| Fullscreen | `F11` |

*Fun fact: pressing `0`–`9` on the title screen turns it into a jukebox.*

---

## Technical stuff

Curious how 27,000 lines of 8086 DOS assembly ended up in Lua? Check [`ARCHITECTURE.md`](ARCHITECTURE.md).

## Credits & License

* Original game & `px3_ose` engine by David Murray (8-Bit Productions LLC), Jim Leonard, Alex Semenov (shiru8bit), Benedikt Freisen, and contributors: [github.com/planet-x3/px3_ose](https://github.com/planet-x3/px3_ose).
* ZX7 compression by Einar Saukas.
* Licensed under **GPL v2 or later** (see [`COPYING`](COPYING)).
