"""
构建 AAA 九州大地图 GPU 控制贴图、官道路网、精美羊皮纸水墨小地图与自然地物分布 (build_world_maps.py)
====================================================================================================
完全自包含（仅使用本仓库 game/ 内资产 + Python 标准库，零外部依赖）：
  输出：
  1. game/assets/hd/terrain/world_biome.png (336x536 RGBA):
       R = 关中/西凉黄土权重, G = 江南翠绿丘陵权重, B = 北国幽州雪原权重, A = 中原暖青平原权重
  2. game/assets/hd/terrain/world_hydro.png (336x536 RGBA):
       R = 平滑水体距离场 SDF (0=深水, 128=水岸线, 255=远岸陆地)
       G = 九州城际官道网络 (平滑连接相邻城池城门)
       B = 山脉起伏高程图 (驱动 GPU 方向光照山体阴影)
       A = 渡口浅滩权重
  3. game/assets/hd/terrain/minimap_aaa.png (336x536 RGBA):
       高精度古风羊皮纸青绿山水战略小地图（供大地图小地图与 4 时期势力选择共用）
  4. game/data/world_props.json:
       确定性布置的山峰群、松林/枫林/竹林/雪松树丛与江边望楼坐标（严格避开 38 城、江河与官道）

运行：
  py -3 tools/build_world_maps.py
"""

import heapq
import json
import math
import random
import struct
import zlib
from collections import deque
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = REPO_ROOT / "game" / "data"
TERRAIN_DIR = REPO_ROOT / "game" / "assets" / "hd" / "terrain"
MINIMAP_PNG = REPO_ROOT / "game" / "assets" / "sgby" / "minimap_base.png"
NAV_ZLIB = DATA_DIR / "nav_grid.zlib"
CASTLES_JSON = DATA_DIR / "castles.json"
ART_JSON = DATA_DIR / "castle_art.json"

CELL_LAND = 0
CELL_WATER = 1
CELL_WALL = 2
CELL_GATE = 3
CELL_FORD = 4


def decode_png(path: Path):
    data = path.read_bytes()
    pos = 8
    w = h = bpp = 0
    idat = []
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        ctype = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            w, h, _, ctype_i, _, _, _ = struct.unpack(">IIBBBBB", chunk)
            bpp = 3 if ctype_i == 2 else 4
        elif ctype == b"IDAT":
            idat.append(chunk)
        elif ctype == b"IEND":
            break
    raw = zlib.decompress(b"".join(idat))
    stride = w * bpp
    out = bytearray(w * h * bpp)

    def paeth(a, b, c):
        p = a + b - c
        pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
        return a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)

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
            if flt == 0: r = v
            elif flt == 1: r = (v + a) & 0xFF
            elif flt == 2: r = (v + b) & 0xFF
            elif flt == 3: r = (v + ((a + b) >> 1)) & 0xFF
            else: r = (v + paeth(a, b, c)) & 0xFF
            out[ro + x] = r
    return w, h, bpp, out


def write_png_rgba(path: Path, w: int, h: int, rgba: bytearray):
    def chunk(ctype: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(ctype + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + ctype + payload + struct.pack(">I", crc)

    raw = bytearray()
    stride = w * 4
    for y in range(h):
        raw.append(0)
        raw.extend(rgba[y * stride : (y + 1) * stride])
    png = bytearray(b"\x89PNG\r\n\x1a\n")
    png.extend(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)))
    png.extend(chunk(b"IDAT", zlib.compress(bytes(raw), level=6)))
    png.extend(chunk(b"IEND", b""))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(bytes(png))


def box_blur(buf, w, h, passes=2):
    cur = list(buf)
    for _ in range(passes):
        tmp = [0.0] * (w * h)
        for y in range(h):
            ro = y * w
            for x in range(w):
                s = cur[ro + x]
                c = 1
                if x > 0: s += cur[ro + x - 1]; c += 1
                if x + 1 < w: s += cur[ro + x + 1]; c += 1
                tmp[ro + x] = s / c
        nxt = [0.0] * (w * h)
        for y in range(h):
            ro = y * w
            for x in range(w):
                s = tmp[ro + x]
                c = 1
                if y > 0: s += tmp[ro - w + x]; c += 1
                if y + 1 < h: s += tmp[ro + w + x]; c += 1
                nxt[ro + x] = s / c
        cur = nxt
    return cur


def main():
    w, h, bpp, rgb = decode_png(MINIMAP_PNG)
    assert w == 336 and h == 536
    nav = zlib.decompress(NAV_ZLIB.read_bytes())
    castles = [c for c in json.loads(CASTLES_JSON.read_text(encoding="utf-8")) if c.get("has_valid_pos")]
    art = json.loads(ART_JSON.read_text(encoding="utf-8"))

    # 1. 水域二值掩码 + 双向距离场 SDF（实现丝滑平滑水岸与深浅水过渡）
    is_water = [nav[i] in (CELL_WATER, CELL_FORD) for i in range(w * h)]
    dist_land = [99] * (w * h)  # 陆地到最近水域距离
    dist_water = [99] * (w * h)  # 水域到最近陆地距离
    q_l = deque()
    q_w = deque()
    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if is_water[idx]:
                dist_land[idx] = 0
                q_l.append((x, y))
            else:
                dist_water[idx] = 0
                q_w.append((x, y))

    for q, dist in ((q_l, dist_land), (q_w, dist_water)):
        while q:
            cx, cy = q.popleft()
            cd = dist[cy * w + cx]
            if cd >= 12:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = cx + dx, cy + dy
                if 0 <= nx < w and 0 <= ny < h:
                    ni = ny * w + nx
                    if dist[ni] > cd + 1:
                        dist[ni] = cd + 1
                        q.append((nx, ny))

    sdf = [0.0] * (w * h)
    for i in range(w * h):
        if is_water[i]:
            sdf[i] = max(0.0, 0.5 - min(10, dist_water[i]) * 0.055)
        else:
            sdf[i] = min(1.0, 0.5 + min(10, dist_land[i]) * 0.055)
    sdf = box_blur(sdf, w, h, passes=2)

    # 2. 生态区权重（雪原 / 黄土 / 江南 / 中原）与山脉高程提取
    loess = [0.0] * (w * h)
    jiangnan = [0.0] * (w * h)
    snow = [0.0] * (w * h)
    elev = [0.0] * (w * h)
    tree_density = [0.0] * (w * h)

    for y in range(h):
        for x in range(w):
            i = y * w + x
            r, g, b = rgb[i * bpp], rgb[i * bpp + 1], rgb[i * bpp + 2]
            # 原图北国雪原呈亮白/浅灰
            if not is_water[i] and y < 120 and r > 155 and g > 155 and b > 150:
                snow[i] = 1.0
            elif y < 80:
                snow[i] = max(0.0, (80.0 - y) / 80.0) * 0.78

            # 西北关中/西凉黄土高原
            nw_lat = max(0.0, min(1.0, (150.0 - x) / 90.0)) * max(0.0, min(1.0, (310.0 - y) / 140.0))
            if r > g + 14 and g > b + 15 and not is_water[i]:
                loess[i] = min(1.0, nw_lat * 0.85 + 0.35)
            else:
                loess[i] = nw_lat * 0.72

            # 江南与巴蜀翠绿丘陵
            if y > 285:
                jiangnan[i] = min(1.0, (y - 285.0) / 110.0)

            # 山脉与林地采样（高对比棕褐/暗绿区）
            if not is_water[i]:
                if r > 105 and g > 85 and b < 72 and abs(r - g) < 32:
                    elev[i] = 0.85
                elif g > r + 10 and g < 115 and b < 85:
                    tree_density[i] = 0.90
                elif r < 95 and g < 95 and b < 80:
                    elev[i] = 0.55

    # 用平滑过程噪声丰富全图柔和起伏与区域过渡
    loess = box_blur(loess, w, h, passes=5)
    jiangnan = box_blur(jiangnan, w, h, passes=5)
    snow = box_blur(snow, w, h, passes=4)
    elev = box_blur(elev, w, h, passes=3)

    # 3. 九州城际官道网络：用 A* 连接每座城与其最近的 2~3 座邻城，形成贯通九州的古代驿道网
    road = [0.0] * (w * h)
    c_nodes = []
    cy_off = float(art["center_offset_y"])
    for c in castles:
        cx = int(round((c["map_x"] * 20 + 10) / 20.0))
        cy = int(round((c["map_y"] * 10 + 5 + cy_off) / 20.0))
        c_nodes.append((c["id"], cx, cy, int(c.get("scale", 1))))

    edges = set()
    for i, (id1, x1, y1, _) in enumerate(c_nodes):
        dists = []
        for j, (id2, x2, y2, _) in enumerate(c_nodes):
            if i == j: continue
            d = math.hypot(x2 - x1, y2 - y1)
            dists.append((d, j))
        dists.sort()
        for _, j in dists[:3]:
            a, b = min(i, j), max(i, j)
            if math.hypot(c_nodes[a][1] - c_nodes[b][1], c_nodes[a][2] - c_nodes[b][2]) < 115:
                edges.add((a, b))

    def trace_road(sx, sy, gx, gy):
        pq = [(abs(gx - sx) + abs(gy - sy), 0.0, sx, sy)]
        came = {}
        best_g = {(sx, sy): 0.0}
        while pq:
            _, cg, x, y = heapq.heappop(pq)
            if (x, y) == (gx, gy):
                cur = (x, y)
                while cur in came:
                    rx, ry = cur
                    if not is_water[ry * w + rx]:
                        road[ry * w + rx] = 1.0
                    cur = came[cur]
                return
            if cg > best_g.get((x, y), 1e9):
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, 1), (1, -1), (-1, -1)):
                nx, ny = x + dx, y + dy
                if not (1 <= nx < w - 1 and 1 <= ny < h - 1):
                    continue
                step = 1.414 if (dx and dy) else 1.0
                mult = 1.0
                if is_water[ny * w + nx]:
                    mult = 5.5
                elif elev[ny * w + nx] > 0.35:
                    mult = 2.6
                ng = cg + step * mult
                if ng < best_g.get((nx, ny), 1e9):
                    best_g[(nx, ny)] = ng
                    came[(nx, ny)] = (x, y)
                    heapq.heappush(pq, (ng + math.hypot(gx - nx, gy - ny) * 1.1, ng, nx, ny))

    for a, b in sorted(edges):
        trace_road(c_nodes[a][1], c_nodes[a][2], c_nodes[b][1], c_nodes[b][2])

    road = box_blur(road, w, h, passes=2)

    # 4. 写出 world_biome.png, world_hydro.png 与古风羊皮纸 minimap_aaa.png
    biome_rgba = bytearray(w * h * 4)
    hydro_rgba = bytearray(w * h * 4)
    mini_rgba = bytearray(w * h * 4)

    for y in range(h):
        for x in range(w):
            i = y * w + x
            lw = loess[i]
            jw = jiangnan[i] * (1.0 - snow[i])
            sw = snow[i]
            s_tot = lw + jw + sw
            if s_tot > 1.0:
                lw /= s_tot; jw /= s_tot; sw /= s_tot
                pw = 0.0
            else:
                pw = 1.0 - s_tot
            biome_rgba[i * 4 + 0] = int(min(255, max(0, lw * 255)))
            biome_rgba[i * 4 + 1] = int(min(255, max(0, jw * 255)))
            biome_rgba[i * 4 + 2] = int(min(255, max(0, sw * 255)))
            biome_rgba[i * 4 + 3] = int(min(255, max(0, pw * 255)))

            r_val = min(1.0, road[i] * 2.2)
            ford_val = 1.0 if nav[i] == CELL_FORD else 0.0
            hydro_rgba[i * 4 + 0] = int(min(255, max(0, sdf[i] * 255)))
            hydro_rgba[i * 4 + 1] = int(min(255, max(0, r_val * 255)))
            hydro_rgba[i * 4 + 2] = int(min(255, max(0, elev[i] * 255)))
            hydro_rgba[i * 4 + 3] = int(min(255, max(0, ford_val * 255)))

            # 精美古风羊皮纸山水战略小地图配色
            if sdf[i] < 0.49:
                depth = max(0.0, (0.49 - sdf[i]) / 0.49)
                mr = int(46 - depth * 18)
                mg = int(96 - depth * 28)
                mb = int(116 - depth * 20)
            else:
                # 宣纸青绿基色 + 生态色 + 山脊阴影 + 官道细金线
                mr = 132 * pw + 168 * lw + 102 * jw + 204 * sw
                mg = 148 * pw + 138 * lw + 138 * jw + 208 * sw
                mb = 98 * pw + 94 * lw + 94 * jw + 204 * sw
                if elev[i] > 0.18:
                    sh = min(0.45, (elev[i] - 0.18) * 0.85)
                    mr = mr * (1.0 - sh) + 74 * sh
                    mg = mg * (1.0 - sh) + 64 * sh
                    mb = mb * (1.0 - sh) + 52 * sh
                if r_val > 0.25:
                    mr = mr * 0.72 + 196 * 0.28
                    mg = mg * 0.72 + 174 * 0.28
                    mb = mb * 0.72 + 126 * 0.28
                mr, mg, mb = int(min(255, mr)), int(min(255, mg)), int(min(255, mb))
            mini_rgba[i * 4 + 0] = mr
            mini_rgba[i * 4 + 1] = mg
            mini_rgba[i * 4 + 2] = mb
            mini_rgba[i * 4 + 3] = 255

    write_png_rgba(TERRAIN_DIR / "world_biome.png", w, h, biome_rgba)
    write_png_rgba(TERRAIN_DIR / "world_hydro.png", w, h, hydro_rgba)
    write_png_rgba(TERRAIN_DIR / "minimap_aaa.png", w, h, mini_rgba)

    # 5. 确定性布置 1,050+ 手绘国风山峰、树林与江边望楼（严格避开 38 城外廓、江河与官道）
    rng = random.Random(20270101)
    castle_excl = []
    hw_src = float(art["half_w_src"])
    hh_src = float(art["half_h_src"])
    for c in castles:
        tier = str(max(1, min(4, int(c.get("scale", 1)))))
        sc = float(art["tiers"][tier]["display_width"]) / (hw_src * 2.0)
        cx_w = c["map_x"] * 20 + 10
        cy_w = c["map_y"] * 10 + 5 + cy_off
        castle_excl.append((cx_w, cy_w, hw_src * sc * 1.18, hh_src * sc * 1.24))

    def near_castle(wx, wy, extra=1.18):
        for cx_w, cy_w, rx, ry in castle_excl:
            if abs(wx - cx_w) / (rx * extra) + abs(wy - cy_w) / (ry * extra) < 1.0:
                return True
        return False

    props = []
    occupied_pts = []

    def try_add(kind, variant, gx, gy, scale, min_dist, c_extra=1.18):
        if not (4 <= gx < w - 4 and 4 <= gy < h - 4):
            return False
        idx = gy * w + gx
        if sdf[idx] < 0.65 or road[idx] > 0.14 or nav[idx] != CELL_LAND:
            return False
        wx = gx * 20.0 + rng.uniform(-7.0, 7.0)
        wy = gy * 20.0 + rng.uniform(-7.0, 7.0)
        if near_castle(wx, wy, c_extra):
            return False
        for ox, oy, od in occupied_pts:
            if abs(wx - ox) < min_dist and abs(wy - oy) < min_dist:
                if math.hypot(wx - ox, wy - oy) < max(min_dist, od):
                    return False
        occupied_pts.append((wx, wy, min_dist * 0.7))
        props.append({
            "k": kind, "v": variant,
            "x": round(wx, 1), "y": round(wy, 1),
            "s": round(scale, 2), "f": 1 if rng.random() < 0.5 else 0,
        })
        return True

    # A) 山脉群（留足城池周边开阔战场，不遮挡城外攻防阵地）
    for gy in range(8, h - 8, 8):
        for gx in range(8, w - 8, 8):
            i = gy * w + gx
            if elev[i] > 0.28 or (rng.random() < 0.035 and sdf[i] > 0.80):
                if snow[i] > 0.45: v = "mtn_snow"
                elif loess[i] > 0.45: v = "mtn_loess"
                elif jiangnan[i] > 0.45: v = "mtn_karst"
                else: v = "mtn_north"
                try_add("mtn", v, gx + rng.randint(-2, 2), gy + rng.randint(-2, 2), rng.uniform(0.68, 1.12), 185.0, 1.44)

    # B) 树林群（按真实林区与生态自动搭配古松/翠竹/秋枫/雪松）
    for gy in range(6, h - 6, 5):
        for gx in range(6, w - 6, 5):
            i = gy * w + gx
            prob = 0.42 if tree_density[i] > 0.5 else 0.14
            if rng.random() < prob:
                if snow[i] > 0.40: v = "tree_snow"
                elif jiangnan[i] > 0.42: v = "tree_bamboo" if rng.random() < 0.7 else "tree_pine"
                elif loess[i] > 0.45: v = "tree_autumn" if rng.random() < 0.65 else "tree_pine"
                else: v = "tree_pine" if rng.random() < 0.68 else "tree_autumn"
                try_add("tree", v, gx + rng.randint(-2, 2), gy + rng.randint(-2, 2), rng.uniform(0.55, 0.96), 88.0)

    # C) 江河渡口望楼码头（在官道过河岸边布置古风石质渡口望楼）
    for gy in range(10, h - 10, 8):
        for gx in range(10, w - 10, 8):
            i = gy * w + gx
            if 0.52 <= sdf[i] <= 0.68 and road[i] > 0.22:
                try_add("dock", "dock_tower", gx, gy, rng.uniform(0.45, 0.58), 260.0)

    (DATA_DIR / "world_props.json").write_text(json.dumps(props, separators=(",", ":")), encoding="utf-8")
    print(f"[build_world_maps] Wrote world_biome.png, world_hydro.png, minimap_aaa.png & {len(props)} AAA world props!")


if __name__ == "__main__":
    main()
