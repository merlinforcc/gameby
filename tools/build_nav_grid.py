"""
构建分层陆/水/城墙/城门导航网格 (nav_grid.zlib + nav_meta.json)
=================================================================
完全自包含（仅使用本仓库 game/ 内的资产与 Python 标准库）：
  - 从 game/assets/sgby/minimap_base.png (336x536) 识别江河水域 (CELL_WATER=1) 与渡口浅滩 (CELL_FORD=4)
  - 从 game/data/castle_art.json + castles.json 为全部 38 座城池生成与手绘城池原画几何严格一致的：
      * 闭合菱形外墙带 (CELL_WALL=2)
      * 四斜边城门通道 (CELL_GATE=3，攻破前敌军不可通行)
      * 城心宫殿建筑群阻挡区 (CELL_WALL=2)
    城内广场保持开阔可通行（部队可在城内列阵）。

运行：
  py -3 tools/build_nav_grid.py
"""

import json
import math
import struct
import zlib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = REPO_ROOT / "game" / "data"
MINIMAP_PNG = REPO_ROOT / "game" / "assets" / "sgby" / "minimap_base.png"
CASTLES_JSON = DATA_DIR / "castles.json"
ART_JSON = DATA_DIR / "castle_art.json"
OUT_GRID = DATA_DIR / "nav_grid.zlib"
OUT_META = DATA_DIR / "nav_meta.json"

CELL_LAND = 0
CELL_WATER = 1
CELL_WALL = 2
CELL_GATE = 3
CELL_FORD = 4


def decode_png_rgb(path: Path):
    """纯 Python 标准库 PNG 解码器（8-bit RGB/RGBA，非隔行）。"""
    data = path.read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", f"Not a PNG: {path}"
    pos = 8
    w = h = bit_depth = color_type = 0
    idat = []
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        ctype = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            w, h, bit_depth, color_type, _, _, _ = struct.unpack(">IIBBBBB", chunk)
        elif ctype == b"IDAT":
            idat.append(chunk)
        elif ctype == b"IEND":
            break
    assert bit_depth == 8 and color_type in (2, 6)
    bpp = 3 if color_type == 2 else 4
    raw = zlib.decompress(b"".join(idat))
    stride = w * bpp
    out = bytearray(w * h * bpp)

    def paeth(a, b, c):
        p = a + b - c
        pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
        if pa <= pb and pa <= pc:
            return a
        return b if pb <= pc else c

    si = 0
    for y in range(h):
        flt = raw[si]
        si += 1
        ro = y * stride
        po = (y - 1) * stride
        for x in range(stride):
            v = raw[si]
            si += 1
            a = out[ro + x - bpp] if x >= bpp else 0
            b = out[po + x] if y > 0 else 0
            c = out[po + x - bpp] if (y > 0 and x >= bpp) else 0
            if flt == 0:
                r = v
            elif flt == 1:
                r = (v + a) & 0xFF
            elif flt == 2:
                r = (v + b) & 0xFF
            elif flt == 3:
                r = (v + ((a + b) >> 1)) & 0xFF
            else:
                r = (v + paeth(a, b, c)) & 0xFF
            out[ro + x] = r
    return w, h, bpp, out


def main():
    cols, rows, bpp, rgb = decode_png_rgb(MINIMAP_PNG)
    assert cols == 336 and rows == 536
    cs = 20  # cell size (world px)
    grid = bytearray(cols * rows)

    # 1. 水域
    for y in range(rows):
        for x in range(cols):
            i = (y * cols + x) * bpp
            r, g, b = rgb[i], rgb[i + 1], rgb[i + 2]
            if b >= 95 and (b - r) >= 24 and (b - g) >= 10:
                grid[y * cols + x] = CELL_WATER

    art = json.loads(ART_JSON.read_text(encoding="utf-8"))
    castles = json.loads(CASTLES_JSON.read_text(encoding="utf-8"))
    cy_off = float(art["center_offset_y"])
    hw_src = float(art["half_w_src"])
    hh_src = float(art["half_h_src"])
    band_in, band_out = art["wall_band"]

    gates = []
    gid = 0
    for c in castles:
        if not c.get("has_valid_pos", False):
            continue
        tier = str(max(1, min(4, int(c.get("scale", 1)))))
        t = art["tiers"][tier]
        s = float(t["display_width"]) / (hw_src * 2.0)
        cx = int(c["map_x"]) * 20 + 10
        cy = int(c["map_y"]) * 10 + 5 + cy_off
        hw = hw_src * s
        hh = hh_src * s

        def m_of(wx, wy):
            return abs(wx - cx) / hw + abs(wy - cy) / hh

        # 2. 城内广场 / 外墙带
        x0 = int((cx - hw * band_out) // cs) - 1
        x1 = int((cx + hw * band_out) // cs) + 1
        y0 = int((cy - hh * band_out) // cs) - 1
        y1 = int((cy + hh * band_out) // cs) + 1
        for gy in range(max(0, y0), min(rows, y1 + 1)):
            for gx in range(max(0, x0), min(cols, x1 + 1)):
                m = m_of(gx * cs + cs * 0.5, gy * cs + cs * 0.5)
                if m < band_in:
                    grid[gy * cols + gx] = CELL_LAND
                elif m <= band_out:
                    grid[gy * cols + gx] = CELL_WALL

        # 3. 城心宫殿群阻挡（略内缩，避免卡住广场）
        px0, py0, px1, py1 = t["palace_rel"]
        shrink = 0.10
        ax0 = cx + (px0 + (px1 - px0) * shrink) * s
        ax1 = cx + (px1 - (px1 - px0) * shrink) * s
        ay0 = cy + (py0 + (py1 - py0) * shrink) * s
        ay1 = cy + (py1 - (py1 - py0) * shrink) * s
        for gy in range(max(0, int(ay0 // cs)), min(rows, int(ay1 // cs) + 1)):
            for gx in range(max(0, int(ax0 // cs)), min(cols, int(ax1 // cs) + 1)):
                grid[gy * cols + gx] = CELL_WALL

        # 4. 四斜边城门通道：沿 中心->城门点 射线穿过外墙带，宽 3 格
        for dlabel, (rx, ry) in art["gates_rel"].items():
            gwx = cx + rx * s
            gwy = cy + ry * s
            dx, dy = gwx - cx, gwy - cy
            L = math.hypot(dx, dy)
            ux, uy = dx / L, dy / L
            nx_, ny_ = -uy, ux
            gate_cells = set()
            steps = int(L * 0.40 / (cs * 0.5)) + 1
            for k in range(-steps, steps + 1):
                along = k * cs * 0.5
                for side in (-1.0, -0.5, 0.0, 0.5, 1.0):
                    wx = gwx + ux * along + nx_ * side * cs * 1.05
                    wy = gwy + uy * along + ny_ * side * cs * 1.05
                    gx, gy = int(wx // cs), int(wy // cs)
                    if not (0 <= gx < cols and 0 <= gy < rows):
                        continue
                    m = m_of(gx * cs + cs * 0.5, gy * cs + cs * 0.5)
                    if band_in - 0.03 <= m <= band_out + 0.03:
                        grid[gy * cols + gx] = CELL_GATE
                        gate_cells.add((gx, gy))
                    elif grid[gy * cols + gx] == CELL_WALL and m < band_in:
                        grid[gy * cols + gx] = CELL_LAND
            ccx, ccy = int(gwx // cs), int(gwy // cs)
            gates.append({
                "id": gid,
                "castle_id": int(c["id"]),
                "castle_name": str(c["name"]),
                "dir": dlabel,
                "nav_x": ccx,
                "nav_y": ccy,
                "cells": sorted([list(p) for p in gate_cells]),
                "world_x": int(round(gwx)),
                "world_y": int(round(gwy)),
            })
            gid += 1

    # 5. 渡口浅滩
    wc = bytes(grid)
    for y in range(1, rows - 1):
        for x in range(1, cols - 1):
            if wc[y * cols + x] == CELL_WATER and (
                wc[(y - 1) * cols + x] == CELL_LAND or wc[(y + 1) * cols + x] == CELL_LAND
                or wc[y * cols + x - 1] == CELL_LAND or wc[y * cols + x + 1] == CELL_LAND
            ):
                grid[y * cols + x] = CELL_FORD

    counts = {k: grid.count(v) for k, v in (("land", 0), ("water", 1), ("wall", 2), ("gate", 3), ("ford", 4))}
    OUT_GRID.write_bytes(zlib.compress(bytes(grid), level=9))
    meta = {
        "cols": cols, "rows": rows, "cell_size": cs,
        "world_width": cols * cs, "world_height": rows * cs,
        "counts": counts, "gates": gates,
    }
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"[build_nav_grid] {len(gates)} gates, counts={counts}")


if __name__ == "__main__":
    main()
