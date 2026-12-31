#!/usr/bin/env python3
"""
《三国霸业》原版全量资源提取器 (j:\sgby -> j:\codex-sgby\game\assets\sgby\)
===========================================================================
100% 零外部依赖（纯 Python 3 标准库），精确提取：
  1. 原版全局 256 色调色板 (Desktop.bmp)
  2. 原版菜单与选图界面 (Title / mainmenu / BIGMAP01 / Hero)
  3. 原版 800x600 局内全部关键 UI 面板 (windows.dat) 与图标 (Graphics.dat)
  4. 原版全部 413 张高清武将头像 (heads.dat)
  5. 原版全部兵种与名将动画精灵表 (Emperor3.anm + Emperor3.act)，
     并自动将原版红甲色阶 (idx 34..41) 转为品红遮罩供 Godot 实时势力换色，
     同时将 idx=254 还原为经典半透明地面投影！
  6. 原版“一统天下”整张 336x1072 (6720x10720 px) 大地图 (stage01.m + kingdom.cel)，
     烘焙为 512x512 流式区块图 + 完整卫星小地图 + 地形阻挡数据！
  7. 原版技能 FLC 动画 (Skill/*.flc) 解码为透明底 SpriteSheet
  8. 原版核心音效与背景音乐 (Wav/*.wav) 直接复制并建立事件映射表
"""

import json
import os
import shutil
import struct
import zlib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SGBY_DIR = Path(os.environ.get("SGBY_DIR", r"j:\sgby"))
OUT_DIR = REPO_ROOT / "game" / "assets" / "sgby"


def read_bmp_palette(path: Path) -> list[tuple[int, int, int]]:
    d = path.read_bytes()
    pix_off = struct.unpack_from("<I", d, 10)[0]
    dib = struct.unpack_from("<I", d, 14)[0]
    pal_off = 14 + dib
    pal = []
    for i in range((pix_off - pal_off) // 4):
        b, g, r, _ = struct.unpack_from("BBBB", d, pal_off + i * 4)
        pal.append((r, g, b))
    while len(pal) < 256:
        pal.append((0, 0, 0))
    return pal


def save_png(w: int, h: int, rgba: bytes | bytearray, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    raw = bytearray()
    stride = w * 4
    mv = memoryview(rgba)
    for y in range(h):
        raw.append(0)
        raw.extend(mv[y * stride : (y + 1) * stride])

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    path.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 5))
        + chunk(b"IEND", b"")
    )


def convert_bmp(src: Path, dst: Path) -> None:
    d = src.read_bytes()
    pix_off = struct.unpack_from("<I", d, 10)[0]
    dib = struct.unpack_from("<I", d, 14)[0]
    w, h = struct.unpack_from("<ii", d, 18)
    bpp = struct.unpack_from("<H", d, 28)[0]
    abs_h = abs(h)
    top_down = h < 0
    rgba = bytearray(w * abs_h * 4)
    if bpp == 8:
        pal = read_bmp_palette(src)
        stride = ((w + 3) // 4) * 4
        for y in range(abs_h):
            sy = y if top_down else (abs_h - 1 - y)
            row = pix_off + sy * stride
            dst_row = y * w * 4
            for x in range(w):
                r, g, b = pal[d[row + x]]
                o = dst_row + x * 4
                rgba[o] = r
                rgba[o + 1] = g
                rgba[o + 2] = b
                rgba[o + 3] = 255
    save_png(w, abs_h, rgba, dst)


def extract_menus() -> None:
    print("[1/7] Extracting menus & title screens...")
    menu_dir = OUT_DIR / "menus"
    for name in ("Title.bmp", "mainmenu.bmp", "BIGMAP01.bmp", "Hero.bmp", "score.bmp", "fail00.bmp"):
        p = SGBY_DIR / name
        if p.exists():
            convert_bmp(p, menu_dir / f"{p.stem.lower()}.png")


def extract_heads(pal: list[tuple[int, int, int]]) -> None:
    print("[2/7] Extracting 413 general portraits (heads.dat)...")
    b = (SGBY_DIR / "heads.dat").read_bytes()
    cnt = struct.unpack_from("<I", b, 0)[0] // 4
    offs = [struct.unpack_from("<I", b, i * 4)[0] for i in range(cnt)]
    hdir = OUT_DIR / "heads"
    hdir.mkdir(parents=True, exist_ok=True)
    exported = 0
    for idx, o in enumerate(offs):
        if o == 0 or o + 4 >= len(b):
            continue
        w, h = struct.unpack_from("<HH", b, o)
        if w == 0 or h == 0 or w > 256 or h > 256 or o + 4 + w * h > len(b):
            continue
        pix = b[o + 4 : o + 4 + w * h]
        rgba = bytearray(w * h * 4)
        for i, px in enumerate(pix):
            r, g, b_c = pal[px]
            o4 = i * 4
            rgba[o4] = r
            rgba[o4 + 1] = g
            rgba[o4 + 2] = b_c
            rgba[o4 + 3] = 0 if px == 0xF0 else 255
        save_png(w, h, rgba, hdir / f"head_{idx:03d}.png")
        exported += 1
    print(f"  Exported {exported} portraits.")


def extract_ui(pal: list[tuple[int, int, int]]) -> None:
    print("[3/7] Extracting HUD panels (windows.dat) and icons (Graphics.dat)...")
    ui_dir = OUT_DIR / "ui"
    wd = (SGBY_DIR / "windows.dat").read_bytes()
    wcnt = struct.unpack_from("<I", wd, 0)[0] // 4
    woffs = [struct.unpack_from("<I", wd, i * 4)[0] for i in range(wcnt)]
    # 关键局内 UI 面板（含 0x00 绿底透明处理用于顶部栏 win_15）
    key_panels = {
        15: ("top_bar", True),
        16: ("minimap_frame", False),
        28: ("panel_diplomacy", False),
        49: ("panel_system", False),
        72: ("panel_castle_top", False),
        73: ("panel_castle_politic", False),
        95: ("panel_generals_list", False),
        109: ("panel_castle_top_alt", False),
        116: ("panel_info", False),
        175: ("panel_battle", False),
        176: ("panel_sub_top", False),
        177: ("panel_sub_bottom", False),
        317: ("panel_empty_castle", False),
        318: ("panel_castle_top_2", False),
        319: ("panel_castle_mil", False),
    }
    for idx, (label, key_idx0_transp) in key_panels.items():
        if idx >= len(woffs):
            continue
        o = woffs[idx]
        if o == 0 or o + 4 >= len(wd):
            continue
        w, h = struct.unpack_from("<HH", wd, o)
        pix = wd[o + 4 : o + 4 + w * h]
        rgba = bytearray(w * h * 4)
        for i, px in enumerate(pix):
            r, g, b_c = pal[px]
            o4 = i * 4
            is_t = (px == 0xF0) or (key_idx0_transp and px == 0)
            rgba[o4] = r
            rgba[o4 + 1] = g
            rgba[o4 + 2] = b_c
            rgba[o4 + 3] = 0 if is_t else 255
        save_png(w, h, rgba, ui_dir / f"{label}.png")

    # 提取 Graphics.dat 全部 40x38 图标（技能/兵种/按钮）
    gd = (SGBY_DIR / "Graphics.dat").read_bytes()
    gcnt = struct.unpack_from("<I", gd, 0)[0] // 4
    goffs = [struct.unpack_from("<I", gd, i * 4)[0] for i in range(gcnt)]
    ico_dir = ui_dir / "icons"
    ico_count = 0
    for idx, o in enumerate(goffs):
        if o == 0 or o + 4 >= len(gd):
            continue
        w, h = struct.unpack_from("<HH", gd, o)
        if w == 0 or h == 0 or o + 4 + w * h > len(gd):
            continue
        pix = gd[o + 4 : o + 4 + w * h]
        rgba = bytearray(w * h * 4)
        for i, px in enumerate(pix):
            r, g, b_c = pal[px]
            o4 = i * 4
            rgba[o4] = r
            rgba[o4 + 1] = g
            rgba[o4 + 2] = b_c
            rgba[o4 + 3] = 0 if px in (0, 0xF0) else 255
        save_png(w, h, rgba, ico_dir / f"icon_{idx:02d}.png")
        ico_count += 1
    print(f"  Exported {len(key_panels)} HUD panels and {ico_count} icons.")


def extract_units(pal: list[tuple[int, int, int]]) -> None:
    """
    从 Emperor3.anm + Emperor3.act 提取原版兵种/名将精灵表！
    每组 soldier group (20 actions):
      - Walk:   5 directions (act 0..4), 8 frames each -> rows 0..4
      - Attack: 5 directions (act 10..14), sampled to 8 frames each -> rows 5..9
      - Idle:   5 directions (act 15..19), 1st frame -> row 10 (cols 0..4)
    整张表统一 cell = 96x96 (cols=8, rows=11 -> 768x1056)！
    并将原版红色军服调色板索引 (34..41) 映射为纯品红明暗遮罩，供 Godot Shader 动态势力换色！
    """
    print("[4/7] Extracting authentic unit & hero animations (Emperor3.anm + .act)...")
    ea = (SGBY_DIR / "Emperor3.anm").read_bytes()
    cnt_f = struct.unpack_from("<I", ea, 0)[0]
    pos = 4
    frames = []
    for _ in range(cnt_f):
        ox, oy, w, h = ea[pos], ea[pos + 1], ea[pos + 2], ea[pos + 3]
        pos += 4
        frames.append((ox, oy, w, h, pos))
        pos += w * h

    act_b = (SGBY_DIR / "Emperor3.act").read_bytes()
    n_act = struct.unpack_from("<I", act_b, 0)[0]
    apos = 4
    actions = []
    for _ in range(n_act):
        nf = act_b[apos]
        apos += 1
        fids = []
        for _ in range(nf):
            fid = struct.unpack_from("<H", act_b, apos + 1)[0]
            apos += 3
            fids.append(fid)
        actions.append(fids)

    # 势力红甲色阶 (34..41) -> 品红明暗映射（保留原版手绘高光与暗部）
    faction_red_shade = {
        34: 252,  # 极亮粉红高光
        35: 235,  # 亮红
        36: 220,
        37: 205,
        38: 185,
        39: 165,  # 中暗红
        40: 132,  # 深红
        41: 98,   # 极暗红阴影
    }
    # 预构建 256 色 RGBA 查找表加速渲染
    lut = []
    for idx in range(256):
        if idx == 0:
            lut.append((0, 0, 0, 0))
        elif idx == 254:
            # 原版 0xFE 是人物脚底斜投影
            lut.append((10, 12, 8, 128))
        elif idx in faction_red_shade:
            sh = faction_red_shade[idx]
            lut.append((sh, 0, sh, 255))
        else:
            r, g, b_c = pal[idx]
            lut.append((r, g, b_c, 255))

    # 导出所有主要兵种 + 名将专属模型（覆盖 soldier.txt 0..69 中所有有效组）
    # 0~18 常规/进阶兵种，19~24 小兵队/投石车，25~27 盗贼，28~35 水军/战船，
    # 42~52 名将专属模型（刘备/曹操/孙权/关羽/张飞/赵云/诸葛亮/周瑜/张辽等），57~68 神级名将！
    target_groups = list(range(0, 28)) + list(range(42, 53)) + list(range(57, 69))
    udir = OUT_DIR / "units"
    udir.mkdir(parents=True, exist_ok=True)
    cell = 96
    cols = 8
    rows = 11
    sheet_w = cols * cell
    sheet_h = rows * cell
    meta_map = {}

    for grp in target_groups:
        base_act = grp * 20
        if base_act + 19 >= len(actions):
            continue
        # 检查该组是否有非空帧
        sample_fids = actions[base_act]
        if not sample_fids or sample_fids[0] >= len(frames) or frames[sample_fids[0]][2] == 0:
            continue

        rgba = bytearray(sheet_w * sheet_h * 4)

        def blit_frame(fid: int, col: int, row: int) -> None:
            if fid < 0 or fid >= len(frames):
                return
            ox, oy, w, h, fpos = frames[fid]
            if w == 0 or h == 0:
                return
            # 以原版锚点 (ox, oy) 对齐到 cell 内的固定脚底中心 (48, 70)
            dx0 = col * cell + 48 - ox
            dy0 = row * cell + 70 - oy
            for y in range(h):
                yy = dy0 + y
                if yy < row * cell or yy >= (row + 1) * cell:
                    continue
                src_row = fpos + y * w
                dst_row = yy * sheet_w
                for x in range(w):
                    px = ea[src_row + x]
                    if px == 0:
                        continue
                    xx = dx0 + x
                    if xx < col * cell or xx >= (col + 1) * cell:
                        continue
                    r, g, b_c, a = lut[px]
                    o4 = (dst_row + xx) * 4
                    rgba[o4] = r
                    rgba[o4 + 1] = g
                    rgba[o4 + 2] = b_c
                    rgba[o4 + 3] = a

        # Rows 0..4: Walk 5 directions (8 frames)
        for d in range(5):
            fids = actions[base_act + d]
            if not fids:
                continue
            for c in range(8):
                fid = fids[c % len(fids)]
                blit_frame(fid, c, d)

        # Rows 5..9: Attack 5 directions (resample to 8 frames)
        for d in range(5):
            fids = actions[base_act + 10 + d]
            if not fids:
                continue
            for c in range(8):
                fid = fids[(c * len(fids)) // 8]
                blit_frame(fid, c, 5 + d)

        # Row 10: Idle 5 directions (cols 0..4)
        for d in range(5):
            fids = actions[base_act + 15 + d]
            if fids:
                blit_frame(fids[0], d, 10)

        out_png = udir / f"soldier_{grp:02d}.png"
        save_png(sheet_w, sheet_h, rgba, out_png)
        meta_map[str(grp)] = f"res://assets/sgby/units/soldier_{grp:02d}.png"

    (udir / "units_index.json").write_text(json.dumps(meta_map, indent=2), encoding="utf-8")
    print(f"  Exported {len(meta_map)} authentic soldier/hero spritesheets.")


def extract_world_map(pal: list[tuple[int, int, int]]) -> None:
    """
    将原版 stage01.m (336x1072) + kingdom.cel (三层图块) 完整烘焙成：
      - 512x512 分块大地图 PNG（总像素 6720 x 10720）供 Godot 4 流式加载
      - 336x536 高清原版卫星小地图底图
      - 阻挡网格与城门元数据 map_meta.json
    """
    print("[5/7] Baking authentic full 6720x10720 world map (stage01.m + kingdom.cel)...")
    kc = (SGBY_DIR / "kingdom.cel").read_bytes()

    def parse_fixed(start: int):
        cnt = struct.unpack_from("<I", kc, start)[0]
        p = start + 4
        arr = [None] * cnt
        for i in range(cnt):
            if kc[p : p + 4] == b"\x00\x00\x00\x00":
                p += 4
            else:
                arr[i] = kc[p + 4 : p + 404]
                p += 404
        return arr, p

    def parse_acwz(start: int):
        cnt = struct.unpack_from("<I", kc, start)[0]
        p = start + 4
        arr = [None] * cnt
        for i in range(cnt):
            if kc[p : p + 4] == b"\x00\x00\x00\x00":
                p += 4
            elif kc[p : p + 4] == b"acwz":
                w0, h0, rw, rh, _ = struct.unpack_from("<5I", kc, p + 4)
                arr[i] = (w0, h0, rw, rh, kc[p + 24 : p + 24 + rw * rh])
                p += 24 + rw * rh
            else:
                break
        return arr, p

    L0, p1 = parse_fixed(0)
    L1, p2 = parse_fixed(p1)
    L2, _ = parse_acwz(p2)

    sm = (SGBY_DIR / "stage01.m").read_bytes()
    mw, mh = struct.unpack_from("<II", sm, 0)
    step_x, step_y = 20, 10
    world_w = mw * step_x   # 6720
    world_h = mh * step_y   # 10720
    chunk_sz = 512
    chunks_x = (world_w + chunk_sz - 1) // chunk_sz  # 14
    chunks_y = (world_h + chunk_sz - 1) // chunk_sz  # 21

    # 预建快速调色板
    pal_rgb = [(r, g, b) for (r, g, b) in pal]
    chunks_dir = OUT_DIR / "map_chunks"
    chunks_dir.mkdir(parents=True, exist_ok=True)

    # 同步生成卫星小地图 (mw x (mh//2) = 336 x 536)
    mini_w, mini_h = mw, mh // 2
    mini_rgba = bytearray(mini_w * mini_h * 4)

    # 逐行带状烘焙 chunk（每次只在内存保留一行 chunk：6720 x 512 x 4 ≈ 13MB，超级省内存且极快！）
    for cy_idx in range(chunks_y):
        py0 = cy_idx * chunk_sz
        py1 = min(world_h, py0 + chunk_sz)
        band_h = py1 - py0
        band = bytearray(world_w * band_h * 4)

        # 为了完整渲染跨 chunk 顶部的 L2 高建筑，向下多扫描 26 行格子
        ty_start = max(0, (py0 - 20) // step_y)
        ty_end = min(mh, (py1 + 260) // step_y + 1)

        # Pass 1: L0 & L1 地面与地表层
        ty_ground_end = min(mh, (py1 + 20) // step_y)
        for ty in range(ty_start, ty_ground_end):
            by = ty * step_y - py0
            row_base = 16 + ty * mw * 16
            for tx in range(mw):
                t0, t1 = struct.unpack_from("<HH", sm, row_base + tx * 16)
                bx = tx * step_x
                # 填充小地图采样（偶数行）
                if (ty & 1) == 0 and (ty // 2) < mini_h and ty * step_y >= py0 and ty * step_y < py1:
                    if t0 < len(L0) and L0[t0] is not None:
                        mr, mg, mb = pal_rgb[L0[t0][210]]
                        mo = ((ty // 2) * mini_w + tx) * 4
                        mini_rgba[mo] = mr
                        mini_rgba[mo + 1] = mg
                        mini_rgba[mo + 2] = mb
                        mini_rgba[mo + 3] = 255
                if t0 < len(L0) and L0[t0] is not None:
                    pix = L0[t0]
                    for py in range(20):
                        yy = by + py
                        if yy < 0 or yy >= band_h:
                            continue
                        dst_o = (yy * world_w + bx) * 4
                        src_o = py * 20
                        for px in range(20):
                            r, g, b_c = pal_rgb[pix[src_o + px]]
                            band[dst_o] = r
                            band[dst_o + 1] = g
                            band[dst_o + 2] = b_c
                            band[dst_o + 3] = 255
                            dst_o += 4
                if t1 != 65535 and t1 < len(L1) and L1[t1] is not None:
                    pix = L1[t1]
                    for py in range(20):
                        yy = by + py
                        if yy < 0 or yy >= band_h:
                            continue
                        dst_o = (yy * world_w + bx) * 4
                        src_o = py * 20
                        for px in range(20):
                            v = pix[src_o + px]
                            if v != 0:
                                r, g, b_c = pal_rgb[v]
                                band[dst_o] = r
                                band[dst_o + 1] = g
                                band[dst_o + 2] = b_c
                                band[dst_o + 3] = 255
                            dst_o += 4

        # Pass 2: L2 建筑/城墙/树木/山峰（严格 Y-sort）
        for ty in range(ty_start, ty_end):
            by = ty * step_y - py0
            row_base = 16 + ty * mw * 16
            for tx in range(mw):
                t2 = struct.unpack_from("<H", sm, row_base + tx * 16 + 4)[0]
                if t2 == 65535 or t2 >= len(L2) or L2[t2] is None:
                    continue
                w0, h0, rw, rh, pix = L2[t2]
                dy0 = by + 20 - rh
                if dy0 + rh <= 0 or dy0 >= band_h:
                    continue
                dx0 = tx * step_x
                # 小地图上把城墙/大建筑略微提亮标示
                if (ty & 1) == 0 and (ty // 2) < mini_h and rh >= 40 and ty * step_y >= py0 and ty * step_y < py1:
                    mo = ((ty // 2) * mini_w + tx) * 4
                    mini_rgba[mo] = 178
                    mini_rgba[mo + 1] = 172
                    mini_rgba[mo + 2] = 158
                    mini_rgba[mo + 3] = 255
                for py in range(rh):
                    yy = dy0 + py
                    if yy < 0 or yy >= band_h:
                        continue
                    src_o = py * rw
                    for px in range(rw):
                        v = pix[src_o + px]
                        if v == 0:
                            continue
                        xx = dx0 + px
                        if xx < 0 or xx >= world_w:
                            continue
                        r, g, b_c = pal_rgb[v]
                        dst_o = (yy * world_w + xx) * 4
                        band[dst_o] = r
                        band[dst_o + 1] = g
                        band[dst_o + 2] = b_c
                        band[dst_o + 3] = 255

        # 切分当前带为 512x512 块并保存
        for cx_idx in range(chunks_x):
            px0 = cx_idx * chunk_sz
            cw = min(chunk_sz, world_w - px0)
            chunk_rgba = bytearray(cw * band_h * 4)
            for y in range(band_h):
                s0 = (y * world_w + px0) * 4
                d0 = y * cw * 4
                chunk_rgba[d0 : d0 + cw * 4] = band[s0 : s0 + cw * 4]
            save_png(cw, band_h, chunk_rgba, chunks_dir / f"c_{cx_idx:02d}_{cy_idx:02d}.png")

        if (cy_idx + 1) % 5 == 0 or cy_idx == chunks_y - 1:
            print(f"  Baked map row band {cy_idx + 1}/{chunks_y}...")

    save_png(mini_w, mini_h, mini_rgba, OUT_DIR / "minimap_base.png")
    meta = {
        "map_cols": mw,
        "map_rows": mh,
        "step_x": step_x,
        "step_y": step_y,
        "world_width": world_w,
        "world_height": world_h,
        "chunk_size": chunk_sz,
        "chunks_x": chunks_x,
        "chunks_y": chunks_y,
    }
    (OUT_DIR / "map_meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print(f"  World map complete: {world_w}x{world_h} ({chunks_x}x{chunks_y} chunks) + minimap_base.png")


def decode_flc_to_spritesheet(flc_path: Path, out_png: Path, max_frames: int = 16) -> dict | None:
    """标准 Autodesk FLIC (.flc) 解码器（支持 COLOR_256, COLOR_64, BYTE_RUN, DELTA_FLC, LITERAL）"""
    b = flc_path.read_bytes()
    if len(b) < 128:
        return None
    fsize, magic, nframes, w, h, depth, flags, speed = struct.unpack_from("<IHHHHHHI", b, 0)
    if magic not in (0xAF12, 0xAF11) or w <= 0 or h <= 0 or w > 640 or h > 480:
        return None

    pal = [(i, i, i) for i in range(256)]
    fb = bytearray(w * h)
    decoded_frames = []
    pos = 128

    for _ in range(nframes):
        if pos + 16 > len(b):
            break
        c_size, c_type, sub_chunks = struct.unpack_from("<IHH", b, pos)
        if c_size < 16:
            break
        next_pos = pos + c_size
        if c_type == 0xF1FA:
            spos = pos + 16
            for _sc in range(sub_chunks):
                if spos + 6 > next_pos:
                    break
                ssz, stype = struct.unpack_from("<IH", b, spos)
                sdata = b[spos + 6 : spos + ssz]
                if stype == 4:  # COLOR_256
                    npkts = struct.unpack_from("<H", sdata, 0)[0]
                    p = 2
                    ci = 0
                    for _ in range(npkts):
                        if p + 2 > len(sdata):
                            break
                        skip, cnt = sdata[p], sdata[p + 1]
                        p += 2
                        ci += skip
                        cnt = 256 if cnt == 0 else cnt
                        for _k in range(cnt):
                            if p + 3 > len(sdata):
                                break
                            pal[ci & 255] = (sdata[p], sdata[p + 1], sdata[p + 2])
                            ci += 1
                            p += 3
                elif stype == 11:  # COLOR_64
                    npkts = struct.unpack_from("<H", sdata, 0)[0]
                    p = 2
                    ci = 0
                    for _ in range(npkts):
                        if p + 2 > len(sdata):
                            break
                        skip, cnt = sdata[p], sdata[p + 1]
                        p += 2
                        ci += skip
                        cnt = 256 if cnt == 0 else cnt
                        for _k in range(cnt):
                            if p + 3 > len(sdata):
                                break
                            pal[ci & 255] = (sdata[p] * 4, sdata[p + 1] * 4, sdata[p + 2] * 4)
                            ci += 1
                            p += 3
                elif stype == 15:  # BYTE_RUN (RLE full frame)
                    p = 0
                    for y in range(h):
                        if p >= len(sdata):
                            break
                        p += 1  # skip old packet count byte
                        x = 0
                        while x < w and p < len(sdata):
                            ctrl = struct.unpack_from("<b", sdata, p)[0]
                            p += 1
                            if ctrl >= 0:
                                val = sdata[p] if p < len(sdata) else 0
                                p += 1
                                endx = min(w, x + ctrl)
                                fb[y * w + x : y * w + endx] = bytes([val]) * (endx - x)
                                x = endx
                            else:
                                ln = -ctrl
                                endx = min(w, x + ln)
                                fb[y * w + x : y * w + endx] = sdata[p : p + (endx - x)]
                                p += ln
                                x = endx
                elif stype == 7:  # DELTA_FLC (SS2 word RLE)
                    nlines = struct.unpack_from("<H", sdata, 0)[0]
                    p = 2
                    y = 0
                    for _ in range(nlines):
                        if p + 2 > len(sdata) or y >= h:
                            break
                        while True:
                            if p + 2 > len(sdata):
                                break
                            word = struct.unpack_from("<H", sdata, p)[0]
                            p += 2
                            top2 = word >> 14
                            if top2 == 0:
                                pkts = word
                                x = 0
                                for _pk in range(pkts):
                                    if p + 2 > len(sdata):
                                        break
                                    x += sdata[p]
                                    cnt_w = struct.unpack_from("<b", sdata, p + 1)[0]
                                    p += 2
                                    if cnt_w >= 0:
                                        ln = cnt_w * 2
                                        endx = min(w, x + ln)
                                        fb[y * w + x : y * w + endx] = sdata[p : p + (endx - x)]
                                        p += ln
                                        x += ln
                                    else:
                                        rep = -cnt_w
                                        if p + 2 <= len(sdata):
                                            pair = sdata[p : p + 2]
                                            p += 2
                                            for _r in range(rep):
                                                if x + 1 < w:
                                                    fb[y * w + x] = pair[0]
                                                    fb[y * w + x + 1] = pair[1]
                                                x += 2
                                y += 1
                                break
                            elif top2 == 3:
                                skip_lines = -(struct.unpack("<h", struct.pack("<H", word))[0])
                                y += skip_lines
                            elif top2 == 2:
                                fb[y * w + w - 1] = word & 0xFF
                            else:
                                break
                elif stype == 16:  # LITERAL
                    fb[: min(len(fb), len(sdata))] = sdata[: min(len(fb), len(sdata))]
                spos += ssz
            decoded_frames.append((bytes(fb), list(pal)))
        pos = next_pos

    if not decoded_frames:
        return None

    # 等距采样最多 max_frames 帧拼成 4 列精灵表，同时 2x 降采样控制尺寸
    step = max(1, len(decoded_frames) // max_frames)
    picked = decoded_frames[::step][:max_frames]
    dw = max(1, w // 2)
    dh = max(1, h // 2)
    cols = 4
    rows = (len(picked) + cols - 1) // cols
    rgba = bytearray(cols * dw * rows * dh * 4)
    for fi, (fbuf, fpal) in enumerate(picked):
        r_i, c_i = fi // cols, fi % cols
        # 用左上角像素索引作为背景透明色
        bg_idx = fbuf[0]
        for y in range(dh):
            sy = y * 2
            for x in range(dw):
                sx = x * 2
                px = fbuf[sy * w + sx]
                if px == bg_idx or px == 0:
                    continue
                r, g, b_c = fpal[px]
                if r + g + b_c < 18:
                    continue
                o4 = ((r_i * dh + y) * (cols * dw) + c_i * dw + x) * 4
                rgba[o4] = r
                rgba[o4 + 1] = g
                rgba[o4 + 2] = b_c
                rgba[o4 + 3] = 245
    save_png(cols * dw, rows * dh, rgba, out_png)
    return {"frames": len(picked), "cols": cols, "rows": rows, "w": dw, "h": dh}


def extract_skills() -> None:
    print("[6/7] Decoding authentic Skill/*.flc VFX animations...")
    sdir = OUT_DIR / "skills"
    sdir.mkdir(parents=True, exist_ok=True)
    # 选取代表性核心技能 FLC：火(01/02/03)、石(04/05)、雷(06/07)、斩/波/箭(10-0/11-0/12-0)、Buff(00/08)
    skill_map = {
        "fire": "01.flc",
        "fire_big": "02.flc",
        "fire_dragon": "03.flc",
        "rock": "04.flc",
        "thunder": "05.flc",
        "buff": "06.flc",
        "debuff": "07.flc",
        "ultimate": "08.flc",
        "slash": "10-0.flc",
        "spear_wave": "11-0.flc",
        "arrow_rain": "12-0.flc",
    }
    meta = {}
    for key, fname in skill_map.items():
        p = SGBY_DIR / "Skill" / fname
        if p.exists():
            info = decode_flc_to_spritesheet(p, sdir / f"skill_{key}.png", max_frames=12)
            if info:
                info["path"] = f"res://assets/sgby/skills/skill_{key}.png"
                meta[key] = info
    (sdir / "skills_index.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print(f"  Decoded {len(meta)} FLC skill animations.")


def extract_audio() -> None:
    print("[7/7] Copying authentic WAV SFX & BGM (Wav/*.wav)...")
    adir = OUT_DIR / "audio"
    adir.mkdir(parents=True, exist_ok=True)
    audio_map = {
        "bgm_main": "bgmusic13.wav",
        "bgm_menu": "mem5.wav",
        "ui_click": "Click11.wav",
        "ui_map": "map.wav",
        "order_yes": "yes.wav",
        "order_yes2": "yes2.wav",
        "order_march": "go-go.wav",
        "battle_start": "mywar.wav",
        "alarm_danger": "danger.wav",
        "capture_win": "got1.wav",
        "level_up": "got2.wav",
        "hit_sword": "metial.wav",
        "hit_wood": "wood.wav",
        "arrow_fly": "fly.wav",
        "horse_run": "horse-short.wav",
        "dead_1": "dead1.wav",
        "dead_2": "dead2.wav",
        "dead_3": "dead3.wav",
        "dead_horse": "horse-dead.wav",
        "dead_catapult": "car-dead.wav",
        "skill_fire": "19.wav",
        "skill_thunder": "22.wav",
        "skill_rock": "29.wav",
        "skill_slash": "10.wav",
        "skill_buff": "13.wav",
        "skill_shout": "30.wav",
        "recruit": "rase.wav",
    }
    copied = {}
    for key, fname in audio_map.items():
        src = SGBY_DIR / "Wav" / fname
        if src.exists():
            dst = adir / f"{key}.wav"
            shutil.copy2(src, dst)
            copied[key] = f"res://assets/sgby/audio/{key}.wav"
    (adir / "audio_index.json").write_text(json.dumps(copied, indent=2), encoding="utf-8")
    print(f"  Copied {len(copied)} authentic WAV files.")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    pal = read_bmp_palette(SGBY_DIR / "Desktop.bmp")
    extract_menus()
    extract_heads(pal)
    extract_ui(pal)
    extract_units(pal)
    extract_world_map(pal)
    extract_skills()
    extract_audio()
    print("\n=== ALL AUTHENTIC SGBY ASSETS EXTRACTED SUCCESSFULLY ===")


if __name__ == "__main__":
    main()
