#!/usr/bin/env python3
"""
Analyzes all 14 Planet X3 maps (MAP00..MAP12.MAP + MAP13.RAW) and generates
balanced 2-, 3-, and 4-player spawn coordinates plus nearby mineral & gas
placement hints into src/mp_spawns.lua (pure coordinates, zero proprietary data).
"""

import math
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ASSETS = os.path.join(ROOT, "assets")
OUT_LUA = os.path.join(ROOT, "src", "mp_spawns.lua")

MINERAL_TILES = {0x06, 0x07, 0x0C, 0x0D, 0x0E, 0x0F}
GAS_TILES = {0x24, 0x25, 0x2C, 0x2D}


def zx7_decompress(data: bytes) -> bytes:
    """Exact port of src/zx7.lua (Einar Saukas ZX7)."""
    out = bytearray()
    idx = 0
    bit_mask = 0
    bit_val = 0

    def read_bit():
        nonlocal idx, bit_mask, bit_val
        bit_mask >>= 1
        if bit_mask == 0:
            bit_mask = 128
            bit_val = data[idx] if idx < len(data) else 0
            idx += 1
        return 1 if (bit_val & bit_mask) else 0

    # First byte is always literal
    out.append(data[idx])
    idx += 1

    while idx <= len(data):
        if read_bit() == 0:
            if idx >= len(data):
                break
            out.append(data[idx])
            idx += 1
        else:
            zeros = 0
            while read_bit() == 0:
                zeros += 1
                if zeros >= 16:
                    break
            if zeros >= 16:
                break
            length = 1
            for _ in range(zeros):
                length = (length << 1) | read_bit()
            length += 1
            offset = data[idx] if idx < len(data) else 0
            idx += 1
            if offset & 128:
                offset &= 127
                extra = 0
                for _ in range(4):
                    extra = (extra << 1) | read_bit()
                offset = ((extra << 7) | offset) + 128
            offset += 1
            for _ in range(length):
                out.append(out[-offset])
    return bytes(out)


def load_tiledata_attrib(set_num: int) -> bytes:
    raw = zx7_decompress(open(os.path.join(ASSETS, f"TILEDAT{set_num}.DAT"), "rb").read())
    return raw[3072:3072 + 256]


def load_map(code: str) -> bytes:
    raw_path = os.path.join(ASSETS, f"MAP{code}.RAW")
    if code == "13" and os.path.exists(raw_path):
        return open(raw_path, "rb").read()
    return zx7_decompress(open(os.path.join(ASSETS, f"MAP{code}.MAP"), "rb").read())


def parse_maplist():
    raw = open(os.path.join(ASSETS, "maplist.bin"), "rb").read()
    num = int(raw[504:506].decode("ascii").strip() or "13")
    maps = []
    for i in range(num):
        name = raw[16 + i * 16:32 + i * 16].decode("ascii", "ignore").strip()
        code = raw[344 + i * 2:346 + i * 2].decode("ascii").strip()
        tsA = int(chr(raw[392 + i])) if 49 <= raw[392 + i] <= 51 else 1
        maps.append((code, name, tsA))
    return maps


def is_buildable_patch(m: bytes, attrib: bytes, cx: int, cy: int, half: int = 3) -> bool:
    if cx < 10 or cx > 245 or cy < 10 or cy > 117:
        return False
    walk_ok = 0
    total = 0
    for dy in range(-half, half + 1):
        row = (cy + dy) * 256
        for dx in range(-half, half + 1):
            t = m[row + cx + dx]
            a = attrib[t]
            total += 1
            if (a & 0x02) != 0 and (a & 0x01) != 0:
                walk_ok += 1
    # Require >= 85% open buildable ground in the 7x7 patch and 100% in the core 4x4
    if walk_ok < int(total * 0.85):
        return False
    for dy in range(-1, 3):
        row = (cy + dy) * 256
        for dx in range(-1, 3):
            a = attrib[m[row + cx + dx]]
            if (a & 0x02) == 0:
                return False
    return True


def has_nearby(m: bytes, cx: int, cy: int, tileset: set, radius: int = 20) -> bool:
    y1, y2 = max(0, cy - radius), min(127, cy + radius)
    x1, x2 = max(0, cx - radius), min(255, cx + radius)
    for y in range(y1, y2 + 1):
        row = y * 256
        for x in range(x1, x2 + 1):
            if m[row + x] in tileset:
                return True
    return False


def find_resource_spot(m: bytes, attrib: bytes, sx: int, sy: int, min_d: int, max_d: int, avoid=None):
    best = None
    best_score = -1
    for dy in range(-max_d, max_d + 1, 2):
        for dx in range(-max_d, max_d + 1, 2):
            d = math.hypot(dx, dy)
            if d < min_d or d > max_d:
                continue
            x, y = sx + dx, sy + dy
            if x < 6 or x > 248 or y < 6 or y > 120:
                continue
            if avoid and math.hypot(x - avoid[0], y - avoid[1]) < 6:
                continue
            # Check 3x3 buildable open ground
            ok = True
            for oy in range(-1, 2):
                row = (y + oy) * 256
                for ox in range(-1, 2):
                    if (attrib[m[row + x + ox]] & 0x02) == 0:
                        ok = False
                        break
                if not ok:
                    break
            if ok:
                score = 100 - abs(d - (min_d + max_d) / 2)
                if score > best_score:
                    best_score = score
                    best = (x, y)
    return best or (max(6, min(248, sx + min_d)), max(6, min(120, sy)))


def analyze_map(code: str, name: str, ts: int, attribs: dict):
    m = load_map(code)
    attrib = attribs[ts]

    # Locate P1 HQ (0x7C)
    p1 = (60, 48)
    for y in range(128):
        row = y * 256
        for x in range(256):
            if m[row + x] == 0x7C:
                p1 = (x, y)
                break

    # Collect candidate open buildable centers on a 4-tile grid
    cands = []
    for y in range(12, 116, 4):
        for x in range(12, 244, 4):
            if is_buildable_patch(m, attrib, x, y, half=3):
                cands.append((x, y))
    if len(cands) < 4:
        # Relax slightly for tight island maps (like Two Islands)
        for y in range(10, 118, 4):
            for x in range(10, 246, 4):
                if is_buildable_patch(m, attrib, x, y, half=1):
                    cands.append((x, y))

    # Farthest-point greedy selection starting from P1 gives maximally spread 2, 3, and 4 player spawns!
    chosen = [p1]
    for k in range(3):
        best_pt = None
        best_min_d = -1.0
        for pt in cands:
            min_d = min(math.hypot(pt[0] - c[0], pt[1] - c[1]) for c in chosen)
            if min_d > best_min_d:
                best_min_d = min_d
                best_pt = pt
        if best_pt and best_min_d >= 8.0:
            chosen.append(best_pt)
        else:
            fallbacks = [(255 - p1[0], 127 - p1[1]), (255 - p1[0], p1[1]), (p1[0], 127 - p1[1])]
            fx, fy = fallbacks[k]
            chosen.append((max(10, min(244, fx)), max(10, min(116, fy))))

    spawns = []
    for idx, (sx, sy) in enumerate(chosen, 1):
        need_min = not has_nearby(m, sx, sy, MINERAL_TILES, radius=20)
        need_gas = not has_nearby(m, sx, sy, GAS_TILES, radius=24)
        min_pt = find_resource_spot(m, attrib, sx, sy, 6, 12) if need_min else None
        gas_pt = find_resource_spot(m, attrib, sx, sy, 7, 14, avoid=min_pt) if need_gas else None
        spawns.append({
            "x": sx, "y": sy,
            "min": min_pt,
            "gas": gas_pt,
        })
    return spawns


def main():
    attribs = {1: load_tiledata_attrib(1), 2: load_tiledata_attrib(2), 3: load_tiledata_attrib(3)}
    maps = parse_maplist()

    lines = [
        "-- Auto-generated by tools/gen_mp_spawns.py",
        "-- Balanced 2-4 player spawn coordinates + resource hints (pure coordinates, zero proprietary data).",
        "return {",
    ]
    for code, name, ts in maps:
        spawns = analyze_map(code, name, ts, attribs)
        lines.append(f'    ["{code}"] = {{ -- {name}')
        for i, s in enumerate(spawns, 1):
            m_str = f"{{ x = {s['min'][0]}, y = {s['min'][1]} }}" if s["min"] else "nil"
            g_str = f"{{ x = {s['gas'][0]}, y = {s['gas'][1]} }}" if s["gas"] else "nil"
            lines.append(f"        [{i}] = {{ x = {s['x']}, y = {s['y']}, add_min = {m_str}, add_gas = {g_str} }},")
        lines.append("    },")
        print(f"MAP{code} ({name}): " + ", ".join(
            f"P{i}=({s['x']},{s['y']}){'+M' if s['min'] else ''}{'+G' if s['gas'] else ''}"
            for i, s in enumerate(spawns, 1)
        ))
    lines.append("}")
    lines.append("")

    with open(OUT_LUA, "w") as f:
        f.write("\n".join(lines))
    print(f"\nWrote {OUT_LUA} ({len(maps)} maps analyzed).")


if __name__ == "__main__":
    main()
