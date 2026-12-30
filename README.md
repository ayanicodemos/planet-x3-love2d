# Planet X3 (LÖVE2D Port)

<p align="center">
  <strong>English</strong> | <a href="README.pt-BR.md">Português (BR)</a> | <a href="README.ja.md">日本語</a> | <a href="README.he.md">עברית</a>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="Planet X3 title screen on Linux with LÖVE2D" width="100%">
</p>

<p align="center">
  <img src="docs/gameplay.png" alt="Planet X3 widescreen gameplay with Fog of War and pixel-art action icons on Linux with LÖVE2D" width="100%">
</p>

Ever wanted to play **Planet X3** (David Murray's awesome MS-DOS RTS) in a normal window on Linux, Windows, or macOS without messing around with DOSBox configs? That's basically why this exists.

It's a port of the open-source 8086 engine ([`px3_ose`](https://github.com/planet-x3/px3_ose)) rewritten for **[LÖVE](https://love2d.org/)**. It reads your original game files straight off the disk, keeps the chunky 90s VGA pixels crisp, and even emulates the old AdLib, Tandy, and PC Speaker sound chips in software.

> **Quick legal heads-up:** There are **no** commercial Planet X3 graphics, maps, or music in this repo. Just like `px3_ose`, this is only the engine. You'll need to copy the assets from your own copy of the game (takes about 30 seconds). Don't panic, there's a script for that below.

---

## Stuff it does

<p align="center">
  <img src="docs/gameplay-snow.png" alt="Planet X3 snowy map with Fog of War, Fighter Jet, and Modern 4x2 pixel-art icon bar" width="100%">
</p>

* **Bigger playfield & free RTS camera:** Resize the window or hit `F11` for fullscreen and the map expands to fill the screen (kinda like a TARDIS, bigger on the inside). Scroll with the **screen edges**, **middle-click drag**, or by clicking/dragging the **live minimap** (`N` to toggle, `C` to center on your selected unit). Mouse wheel zooms 1×–4×, or switch back to classic `320×200` in the `ESC` menu.
* **Modern RTS mouse controls, icon bar & A\* pathfinding:** Left-click selects a unit or **drag a box** to command a whole squad; right-click moves, **chases & auto-attacks enemies**, sends a **Builder to auto-harvest minerals to your Smelter** (waiting patiently when full!), or sets a **Factory/HQ Rally Point**. In Modern mode, the command panel switches to a **4×2 pixel-art icon grid** (real unit/building sprites + custom action icons, queue badges & hover cost tooltips). Press `J` (or click the info box) to jump straight to off-screen attack alerts.
* **9 retro color modes + customizable CRT shader:** Hit `F2` anytime for VGA 256, EGA 16, CGA Composite, CGA CMY/RGY, Hercules Green (instant Matrix mode), Amber CRT, CGA B&W, or Grayscale — plus `F3` for a full **Balatro-inspired CRT post-processing shader** (barrel curvature, scanlines, RGB shadow mask, chromatic aberration, phosphor bloom, vignette & 60Hz flicker), with individual sliders/toggles for every effect in the **CRT Shader** tab of Settings.
* **5 live sound chip modes & independent volumes:** Switch between **Win95 Sound** (stereo Sound Blaster 16 / OPL3-style), **MSX Sound** (MoonSound / OPL4-style stereo with harmonic shimmer & reverb), **AdLib (OPL2)**, **Tandy (SN76489)**, and **PC Speaker** right in the menus, with separate Music/SFX volume controls and automatic settings persistence.
* **4 languages (EN / PT-BR / JA / HE) + Illustrated Field Manual:** Switch languages anytime via the top-right flags on the Main Menu or in Settings — with full **Hebrew RTL layout**, crisp pixel fonts for Japanese & Hebrew in-game HUDs, an illustrated **How to Play** manual using live game sprites, and a native-HD in-game `ESC` menu.
* **2–4 Player Multiplayer (LAN + Internet) & Playable Protoids:** Play **PvP FFA**, **PvP 2v2**, or **Co-op** as **Humans or Protoids**, with automatic LAN discovery, Direct IP, and **6-digit Room IDs** over a free Cloudflare Workers WebSocket Relay ([`relay/`](relay/README.md)) that works straight through CGNAT. Includes balanced 2–4P map spawns with equal mineral fields & Gas Vents, team color badges, independent Fog of War, lobby chat, and Host-locked match settings.
* **Dynamic Native-HD Menus & Visual Map Selector:** Modern mode upgrades the menus to native window resolution with crisp fonts, a **2-column Map Selector with live tactical map previews** rendered straight from the `.MAP` files, and a full 4-player Lobby (optional `assets/menu_hd.png` background supported; Classic mode keeps the authentic `320×200` DOS menus).
* **Fog of War, Fighter Jets & Build Queues:** Optional 3-state **Fog of War** (makes Scouts and Radar shine!), playable **Fighter Jets** from inland Factories (fly over water/mountains!), **unit production queues** on Factories & HQ, on-map progress bars, and **1×/1.5×/2× game speed** (`F4`).
* **All 14 maps & climates:** Includes Grassy, Snowy, Desert, map mirroring, and the bonus *Six Islands* map.
* **DOS-compatible saves:** Uses the exact same `SAVEGAME.DAT` format as the original game.

---

## Getting it running

### 1. Grab LÖVE2D (11.4+)
* **Ubuntu / Debian / Mint:** `sudo apt update && sudo apt install love`
* **Arch / Manjaro:** `sudo pacman -S love`
* **Fedora:** `sudo dnf install love`
* **Windows / macOS:** Grab it from [love2d.org](https://love2d.org/).

### 2. Download the `.love` package (or clone the repo)
* **Easiest way:** Grab `planet-x3-love2d.love` from the [Releases page](https://github.com/ayanicodemos/planet-x3-love2d/releases) and run `love planet-x3-love2d.love` — on first launch it will create the `assets/` folder for you and let you press `O` to open it!
* **Or from source:**
  ```bash
  git clone https://github.com/ayanicodemos/planet-x3-love2d.git
  cd planet-x3-love2d
  ```
  *(You can also build the `.love` file yourself anytime with `./build_love.sh`.)*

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
| Pan camera (Modern) / Move unit (Classic) | Arrow keys (or edge scroll / middle-drag / minimap in Modern) |
| Toggle Modern / Classic controls | `CTRL` in `GAME SETTINGS...` or `ESC` menu |
| Select unit / box-select squad / click command | Left click or drag (or `Enter`) |
| Move squad / attack enemy / cancel | Right click |
| Pan camera | Edge scroll, middle-click drag, or click minimap |
| Center camera / toggle minimap | `C` / `N` |
| Zoom (in dynamic mode) | Mouse wheel |
| Cycle units | `Tab`, `+`, `-` |
| Cycle buildings | `PgDn` (`]`), `PgUp` (`[`) |
| Hotkeys | `Shift + 0–9` to save, `0–9` to jump |
| Fire | `Space` (auto) or `M` (manual) |
| Builder | `B` Build, `Z` Bulldoze, `P` Pickup, `D` Drop, `W` Wall, `V` Bridge |
| Missile Silo | `B` Build, right-click (or `X`/`Y`) to aim, `L` Launch |
| Abort task | `A` |
| Switch color mode / CRT scanlines | `F2` / `F3` |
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
