"""
构建分层陆/水/城墙/城门导航网格 (nav_grid.zlib + nav_meta.json)
=================================================================
完全自包含（仅使用本仓库 game/ 内的资产与 Python 标准库，无任何外部路径或第三方库依赖）：
  - 从 game/assets/sgby/minimap_base.png (336x536) 识别江河海域水域 (CELL_WATER=1) 与渡口浅滩 (CELL_FORD=4)
  - 从 game/data/world_walkability.zlib (336x1072) 采样真实城墙轮廓 (CELL_WALL=2)
  - 从 game/data/castles.json 为全部 38 座有效城池在菱形城墙四斜边中点 (NW/NE/SW/SE)
    精确布置独立城门 (CELL_GATE=3)，并打通城门内外通道与城心区域。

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
WALK_ZLIB = DATA_DIR / "world_walkability.zlib"
CASTLES_JSON = DATA_DIR / "castles.json"
OUT_GRID = DATA_DIR / "nav_grid.zlib"
OUT_META = DATA_DIR / "nav_meta.json"

CELL_LAND = 0
CELL_WATER = 1
CELL_WALL = 2
CELL_GATE = 3
CELL_FORD = 4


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

    # 2. 融合原版真实城墙数据 (world_walkability.zlib 336x1072 -> 336x536)
    walk_raw = zlib.decompress(WALK_ZLIB.read_bytes())
    assert len(walk_raw) == cols * (rows * 2)
    for y in range(rows):
        y0 = y * 2
        y1 = min(rows * 2 - 1, y0 + 1)
        for x in range(cols):
            if walk_raw[y0 * cols + x] == 2 or walk_raw[y1 * cols + x] == 2:
                grid[y * cols + x] = CELL_WALL

    # 3. 为全部 38 座有效城池在菱形城墙四斜边中点 (NW/NE/SW/SE) 精确布置独立城门
    castles = json.loads(CASTLES_JSON.read_text(encoding="utf-8"))
    gates = []
    gid = 0

    for c in castles:
        if not c.get("has_valid_pos", False):
            continue
        cid = int(c["id"])
        cname = str(c["name"])
        scale = int(c.get("scale", 1))
        cx = int(c["map_x"])
        cy_raw = int(c["map_y"])
        # 城池菱形墙中心在原图上位于 map_y + 6（20px 导航网格为 (map_y + 6) // 2）
        cy = (cy_raw + 6) // 2

        # 依城池规模确定菱形城墙半轴（与 world_walkability.zlib 实测完全一致）
        if scale >= 4:
            gx_off, gy_off = 8, 8
            rx, ry = 16, 16
        elif scale >= 2:
            gx_off, gy_off = 6, 6
            rx, ry = 12, 12
        else:
            gx_off, gy_off = 5, 5
            rx, ry = 10, 10

        # 清理城心广场内部少量主殿占位墙，保证城内集结与穿过不卡死
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                nx, ny = cx + dx, (cy_raw // 2) + dy
                if 0 <= nx < cols and 0 <= ny < rows:
                    if grid[ny * cols + nx] == CELL_WALL:
                        grid[ny * cols + nx] = CELL_LAND

        # 补齐菱形外墙闭合环（防止非城门处出现漏缝穿墙）
        for dy in range(-ry, ry + 1):
            rem = rx - int(round(abs(dy) * (rx / float(ry))))
            for sx in (-rem, rem):
                nx, ny = cx + sx, cy + dy
                if 0 <= nx < cols and 0 <= ny < rows:
                    if grid[ny * cols + nx] != CELL_WATER:
                        grid[ny * cols + nx] = CELL_WALL

        # 布置四斜向城门：NW / NE / SW / SE
        gate_defs = [
            ("NW", cx - gx_off, cy - gy_off, -1, -1),
            ("NE", cx + gx_off, cy - gy_off, 1, -1),
            ("SW", cx - gx_off, cy + gy_off, -1, 1),
            ("SE", cx + gx_off, cy + gy_off, 1, 1),
        ]
        for dlabel, gx, gy, ox, oy in gate_defs:
            gx = max(1, min(cols - 2, gx))
            gy = max(1, min(rows - 2, gy))
            # 清理城门内外斜向引道（半径 2 格），确保破门/友军可流畅出入
            for step in (-2, -1, 0, 1, 2):
                for perp in (-1, 0, 1):
                    px = gx + ox * step + (-oy) * perp
                    py = gy + oy * step + (ox) * perp
                    if 0 <= px < cols and 0 <= py < rows:
                        if grid[py * cols + px] == CELL_WALL:
                            grid[py * cols + px] = CELL_LAND
            grid[gy * cols + gx] = CELL_GATE
            gates.append({
                "id": gid,
                "castle_id": cid,
                "castle_name": cname,
                "dir": dlabel,
                "nav_x": gx,
                "nav_y": gy,
                "world_x": gx * cell_size + cell_size // 2,
                "world_y": gy * cell_size + cell_size // 2,
            })
            gid += 1

    # 4. 标记岸边浅滩渡口 (CELL_FORD=4)：紧邻陆地的水域格，便于上下船过渡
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
    print(f"[build_nav_grid] Wrote {OUT_GRID.name} ({OUT_GRID.stat().st_size} bytes) & {len(gates)} diagonal gates: {counts}")


if __name__ == "__main__":
    main()
