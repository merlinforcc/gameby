"""
构建分层陆/水/城墙/城门导航网格 (nav_grid.zlib + nav_meta.json)
=================================================================
完全自包含（仅使用本仓库 game/ 内的资产与 Python 标准库，无任何外部路径或第三方库依赖）：
  - 从 game/assets/sgby/minimap_base.png (336x536) 识别江河海域水域 (CELL_WATER=1) 与渡口浅滩 (CELL_FORD=4)
  - 从 game/data/castles.json 为全部 38 座有效城池生成与 Blender 高清闭合城池
    (render_hd_castles.py) 像素级 100% 严密对齐的闭合菱形城墙环 (CELL_WALL=2)
    与四斜边正中独立城门 (NW/NE/SW/SE, CELL_GATE=3)，城内保持开阔可通行。

运行：
  py -3 tools/build_nav_grid.py
"""

import json
import struct
import zlib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = REPO_ROOT / "game" / "data"
MINIMAP_PNG = REPO_ROOT / "game" / "assets" / "sgby" / "minimap_base.png"
CASTLES_JSON = DATA_DIR / "castles.json"
OUT_GRID = DATA_DIR / "nav_grid.zlib"
OUT_META = DATA_DIR / "nav_meta.json"

CELL_LAND = 0
CELL_WATER = 1
CELL_WALL = 2
CELL_GATE = 3
CELL_FORD = 4

# 与 render_hd_castles.py 及 CastleEntity.gd 严格一致的城池中心偏移与菱形半轴(世界像素)
CASTLE_CENTER_Y_OFF = 55.0
CASTLE_RADIUS_PX = {
    0: 236.0,
    1: 236.0,
    2: 272.0,
    3: 316.0,
    4: 372.0,
}


def decode_png_rgb(path: Path):
    """纯 Python 标准库 PNG RGB/RGBA 解码器（支持非隔行 8-bit RGB/RGBA）。"""
    data = path.read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", f"Not a PNG: {path}"
    pos = 8
    w = h = bit_depth = color_type = 0
    idat_chunks = []
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        ctype = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            w, h, bit_depth, color_type, _, _, _ = struct.unpack(">IIBBBBB", chunk)
        elif ctype == b"IDAT":
            idat_chunks.append(chunk)
        elif ctype == b"IEND":
            break
    assert bit_depth == 8 and color_type in (2, 6), f"Unsupported PNG mode: depth={bit_depth}, type={color_type}"
    bpp = 3 if color_type == 2 else 4
    raw = zlib.decompress(b"".join(idat_chunks))
    stride = w * bpp
    out = bytearray(w * h * bpp)

    def paeth(a, b, c):
        p = a + b - c
        pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
        if pa <= pb and pa <= pc:
            return a
        return b if pb <= pc else c

    src_i = 0
    for y in range(h):
        flt = raw[src_i]
        src_i += 1
        row_off = y * stride
        prev_off = (y - 1) * stride
        for x in range(stride):
            val = raw[src_i]
            src_i += 1
            a = out[row_off + x - bpp] if x >= bpp else 0
            b = out[prev_off + x] if y > 0 else 0
            c = out[prev_off + x - bpp] if (y > 0 and x >= bpp) else 0
            if flt == 0:
                recon = val
            elif flt == 1:
                recon = (val + a) & 0xFF
            elif flt == 2:
                recon = (val + b) & 0xFF
            elif flt == 3:
                recon = (val + ((a + b) >> 1)) & 0xFF
            elif flt == 4:
                recon = (val + paeth(a, b, c)) & 0xFF
            else:
                raise ValueError(f"Unknown PNG filter {flt}")
            out[row_off + x] = recon
    return w, h, bpp, out


def main():
    cols, rows, bpp, rgb = decode_png_rgb(MINIMAP_PNG)
    assert cols == 336 and rows == 536, f"Unexpected minimap size: {cols}x{rows}"
    cell_size = 20

    grid = bytearray(cols * rows)

    # 1. 水域识别（从 minimap_base.png 检测黄河/长江/湖泊蓝青色像素）
    for y in range(rows):
        for x in range(cols):
            idx = (y * cols + x) * bpp
            r, g, b = rgb[idx], rgb[idx + 1], rgb[idx + 2]
            if b >= 95 and (b - r) >= 24 and (b - g) >= 10:
                grid[y * cols + x] = CELL_WATER

    # 2. 为全部 38 座有效城池生成与 Blender 闭合城池严格对齐的菱形封闭城墙与四斜向城门
    castles = json.loads(CASTLES_JSON.read_text(encoding="utf-8"))
    gates = []
    gid = 0

    for c in castles:
        if not c.get("has_valid_pos", False):
            continue
        cid = int(c["id"])
        cname = str(c["name"])
        scale = max(1, min(4, int(c.get("scale", 1))))
        wx = int(c["map_x"]) * 20 + 10
        wy = int(c["map_y"]) * 10 + 5 + CASTLE_CENTER_Y_OFF
        r_px = CASTLE_RADIUS_PX[scale]

        # 精确菱形中心与半轴（导航网格单位：20px/格）
        cx = int(round(wx / cell_size))
        cy = int(round(wy / cell_size))
        r_cells = int(round(r_px / cell_size))

        # 城内广场全部设为平地（确保城池内部畅通无阻）
        for dy in range(-r_cells - 1, r_cells + 2):
            for dx in range(-r_cells - 1, r_cells + 2):
                nx, ny = cx + dx, cy + dy
                if 0 <= nx < cols and 0 <= ny < rows:
                    manh = abs(dx) + abs(dy)
                    if manh < r_cells - 1:
                        grid[ny * cols + nx] = CELL_LAND
                    elif r_cells - 1 <= manh <= r_cells:
                        # 连续 2 格厚 100% 闭合菱形城墙环（彻底杜绝对角穿墙）
                        grid[ny * cols + nx] = CELL_WALL

        # 精确四斜边正中城门（严格对应 Blender 菱形四边中点 (+-0.5*R, +-0.5*R)）
        half_r = r_px * 0.5
        gate_defs = [
            ("NW", wx - half_r, wy - half_r, -1, -1),
            ("NE", wx + half_r, wy - half_r, 1, -1),
            ("SW", wx - half_r, wy + half_r, -1, 1),
            ("SE", wx + half_r, wy + half_r, 1, 1),
        ]
        for dlabel, gwx, gwy, ox, oy in gate_defs:
            gx = max(1, min(cols - 2, int(round((gwx - cell_size * 0.5) / cell_size))))
            gy = max(1, min(rows - 2, int(round((gwy - cell_size * 0.5) / cell_size))))
            # 打通城门内外引道（只清理城门正中狭口，其余城墙保持 100% 封闭）
            for step in (-2, -1, 0, 1, 2):
                px = gx + ox * step
                py = gy + oy * step
                if 0 <= px < cols and 0 <= py < rows and grid[py * cols + px] == CELL_WALL:
                    grid[py * cols + px] = CELL_LAND
                # 同时清理横向/纵向相邻的 1 格对角转角墙，防止 8 向寻路防擦墙规则卡住城门
                for adj_x, adj_y in ((px + ox, py), (px, py + oy)):
                    if abs(adj_x - gx) <= 1 and abs(adj_y - gy) <= 1:
                        if 0 <= adj_x < cols and 0 <= adj_y < rows and grid[adj_y * cols + adj_x] == CELL_WALL:
                            grid[adj_y * cols + adj_x] = CELL_LAND

            grid[gy * cols + gx] = CELL_GATE
            gates.append({
                "id": gid,
                "castle_id": cid,
                "castle_name": cname,
                "dir": dlabel,
                "nav_x": gx,
                "nav_y": gy,
                "world_x": int(round(gwx)),
                "world_y": int(round(gwy)),
            })
            gid += 1

    # 3. 标记岸边浅滩渡口 (CELL_FORD=4)
    water_copy = bytes(grid)
    for y in range(1, rows - 1):
        for x in range(1, cols - 1):
            if water_copy[y * cols + x] == CELL_WATER:
                if (
                    water_copy[(y - 1) * cols + x] == CELL_LAND
                    or water_copy[(y + 1) * cols + x] == CELL_LAND
                    or water_copy[y * cols + (x - 1)] == CELL_LAND
                    or water_copy[y * cols + (x + 1)] == CELL_LAND
                ):
                    grid[y * cols + x] = CELL_FORD

    counts = {
        "land": grid.count(CELL_LAND),
        "water": grid.count(CELL_WATER),
        "wall": grid.count(CELL_WALL),
        "gate": grid.count(CELL_GATE),
        "ford": grid.count(CELL_FORD),
    }

    OUT_GRID.write_bytes(zlib.compress(bytes(grid), level=9))
    meta = {
        "cols": cols,
        "rows": rows,
        "cell_size": cell_size,
        "world_width": cols * cell_size,
        "world_height": rows * cell_size,
        "counts": counts,
        "gates": gates,
    }
    OUT_META.write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"[build_nav_grid] Wrote {OUT_GRID.name} ({OUT_GRID.stat().st_size} bytes) & {len(gates)} flush diagonal gates: {counts}")


if __name__ == "__main__":
    main()
