#!/usr/bin/env python3
"""
纯标准库 2.5D 等距预渲染初始精灵图生成器（零外部依赖，仅需 Python 3）
===================================================================
在尚未运行 Blender 渲染脚本之前，生成与 Blender 管线完全同规格的 2.5D 精灵图：
  - 6 类兵种：unit_{infantry,spearman,cavalry,archer,strategist,catapult}.png (256x512, 4列帧 x 8行方向)
  - 5 档城池：castle_scale_{0..4}.png (192x160)
  - 保留纯品红色 (#FF00FF 及其明暗变体) 阵营换色区域，供 Godot faction_tint.gdshader 实时着色。
"""

import json
import math
import struct
import zlib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "game" / "assets" / "sprites"
DIRECTIONS = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]


class Canvas:
    def __init__(self, w: int, h: int):
        self.w = w
        self.h = h
        self.buf = bytearray(w * h * 4)

    def blend_pixel(self, x: int, y: int, r: int, g: int, b: int, a: int = 255):
        if x < 0 or x >= self.w or y < 0 or y >= self.h or a <= 0:
            return
        idx = (y * self.w + x) * 4
        if a >= 255 or self.buf[idx + 3] == 0:
            self.buf[idx] = r
            self.buf[idx + 1] = g
            self.buf[idx + 2] = b
            self.buf[idx + 3] = a
            return
        sa = a / 255.0
        da = self.buf[idx + 3] / 255.0
        oa = sa + da * (1.0 - sa)
        if oa <= 0.0:
            return
        self.buf[idx] = int((r * sa + self.buf[idx] * da * (1.0 - sa)) / oa)
        self.buf[idx + 1] = int((g * sa + self.buf[idx + 1] * da * (1.0 - sa)) / oa)
        self.buf[idx + 2] = int((b * sa + self.buf[idx + 2] * da * (1.0 - sa)) / oa)
        self.buf[idx + 3] = int(oa * 255)

    def fill_rect(self, x0: int, y0: int, w: int, h: int, color: tuple):
        r, g, b, a = color
        for y in range(max(0, y0), min(self.h, y0 + h)):
            for x in range(max(0, x0), min(self.w, x0 + w)):
                self.blend_pixel(x, y, r, g, b, a)

    def fill_ellipse(self, cx: float, cy: float, rx: float, ry: float, color: tuple):
        r, g, b, a = color
        x0 = max(0, int(cx - rx - 1))
        x1 = min(self.w - 1, int(cx + rx + 1))
        y0 = max(0, int(cy - ry - 1))
        y1 = min(self.h - 1, int(cy + ry + 1))
        for y in range(y0, y1 + 1):
            dy = (y - cy) / max(ry, 0.01)
            for x in range(x0, x1 + 1):
                dx = (x - cx) / max(rx, 0.01)
                if dx * dx + dy * dy <= 1.0:
                    self.blend_pixel(x, y, r, g, b, a)

    def fill_poly(self, pts: list[tuple[float, float]], color: tuple):
        if len(pts) < 3:
            return
        r, g, b, a = color
        min_y = max(0, int(min(p[1] for p in pts)))
        max_y = min(self.h - 1, int(max(p[1] for p in pts)))
        n = len(pts)
        for y in range(min_y, max_y + 1):
            fy = y + 0.5
            xs = []
            for i in range(n):
                x1, y1 = pts[i]
                x2, y2 = pts[(i + 1) % n]
                if (y1 <= fy < y2) or (y2 <= fy < y1):
                    xs.append(x1 + (fy - y1) * (x2 - x1) / (y2 - y1))
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                sx = max(0, int(math.floor(xs[i])))
                ex = min(self.w - 1, int(math.ceil(xs[i + 1])))
                for x in range(sx, ex + 1):
                    self.blend_pixel(x, y, r, g, b, a)

    def draw_line(self, x0: float, y0: float, x1: float, y1: float, color: tuple, thickness: int = 1):
        steps = max(1, int(max(abs(x1 - x0), abs(y1 - y0)) * 1.5))
        r, g, b, a = color
        for i in range(steps + 1):
            t = i / steps
            px = int(round(x0 + (x1 - x0) * t))
            py = int(round(y0 + (y1 - y0) * t))
            for ox in range(-thickness // 2, thickness // 2 + 1):
                for oy in range(-thickness // 2, thickness // 2 + 1):
                    self.blend_pixel(px + ox, py + oy, r, g, b, a)

    def draw_iso_box(self, ox: float, oy: float, sx: float, sy: float, sz: float,
                     top_c: tuple, left_c: tuple, right_c: tuple):
        """在 2.5D 等距投影上绘制带三面明暗的立方体，(ox, oy) 为底面中心。"""
        hx = sx * 0.5
        hy = sy * 0.28
        # 底面菱形 4 顶点: top, right, bottom, left
        b_t = (ox, oy - hy)
        b_r = (ox + hx, oy)
        b_b = (ox, oy + hy)
        b_l = (ox - hx, oy)
        # 顶面 4 顶点
        t_t = (b_t[0], b_t[1] - sz)
        t_r = (b_r[0], b_r[1] - sz)
        t_b = (b_b[0], b_b[1] - sz)
        t_l = (b_l[0], b_l[1] - sz)
        # 左侧面、右侧面、顶面
        self.fill_poly([b_l, b_b, t_b, t_l], left_c)
        self.fill_poly([b_b, b_r, t_r, t_b], right_c)
        self.fill_poly([t_t, t_r, t_b, t_l], top_c)

    def draw_iso_roof(self, ox: float, oy: float, sx: float, sy: float, peak_h: float,
                      left_c: tuple, right_c: tuple, back_c: tuple):
        hx = sx * 0.56
        hy = sy * 0.32
        p_t = (ox, oy - hy)
        p_r = (ox + hx, oy)
        p_b = (ox, oy + hy)
        p_l = (ox - hx, oy)
        apex = (ox, oy - peak_h)
        self.fill_poly([p_t, p_r, apex], back_c)
        self.fill_poly([p_l, p_t, apex], back_c)
        self.fill_poly([p_l, p_b, apex], left_c)
        self.fill_poly([p_b, p_r, apex], right_c)

    def save_png(self, path: Path):
        raw = bytearray()
        stride = self.w * 4
        for y in range(self.h):
            raw.append(0)  # filter type 0
            raw.extend(self.buf[y * stride : (y + 1) * stride])

        def chunk(tag: bytes, data: bytes) -> bytes:
            return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

        ihdr = struct.pack(">IIBBBBB", self.w, self.h, 8, 6, 0, 0, 0)
        png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
        path.write_bytes(png)


def draw_unit_frame(canvas: Canvas, ox: int, oy: int, archetype: str, dir_idx: int, frame_idx: int):
    # 基准脚底锚点
    cx = ox + 32
    cy = oy + 50
    angle = dir_idx * (math.pi / 4.0)
    fx = math.sin(angle)   # 朝向 X 分量（S=0, W=-1, E=+1）
    fy = math.cos(angle)   # 朝向 Y 分量（S=+1 面向镜头, N=-1 背对镜头）
    bob = int(round(math.sin((frame_idx / 4.0) * math.tau) * 1.8))
    swing = math.sin((frame_idx / 4.0) * math.tau)

    # 地面柔和投影
    rx_s = 15 if archetype in ("cavalry", "catapult") else 10
    canvas.fill_ellipse(cx, cy + 2, rx_s, rx_s * 0.48, (15, 18, 12, 115))

    # 颜色定义（品红色代表阵营着色区，明暗层次在 Godot Shader 中自动保留）
    fac_hi = (245, 0, 245, 255)
    fac_md = (205, 0, 205, 255)
    fac_dk = (150, 0, 150, 255)
    steel_hi = (210, 218, 230, 255)
    steel_dk = (130, 138, 152, 255)
    bronze = (206, 158, 70, 255)
    skin = (232, 186, 148, 255)
    wood = (128, 82, 42, 255)
    dk_wood = (76, 48, 26, 255)
    horse_hi = (128, 76, 44, 255)
    horse_dk = (86, 48, 28, 255)
    cloth = (58, 54, 50, 255)
    white_robe = (232, 226, 212, 255)

    if archetype == "catapult":
        # 2.5D 投石车
        canvas.draw_iso_box(cx, cy - 2, 28, 24, 6, wood, dk_wood, (104, 66, 34, 255))
        for wx in (-11, 11):
            canvas.fill_ellipse(cx + wx, cy + 1, 5, 5, dk_wood)
            canvas.fill_ellipse(cx + wx, cy + 1, 2, 2, bronze)
        # 支架
        canvas.fill_rect(cx - 8, cy - 22, 3, 18, wood)
        canvas.fill_rect(cx + 5, cy - 22, 3, 18, dk_wood)
        # 抛臂随帧摆动
        arm_dx = fx * 14 + swing * 4
        arm_dy = -16 - abs(swing) * 6 + fy * 4
        canvas.draw_line(cx, cy - 16, cx + arm_dx, cy + arm_dy, wood, 3)
        canvas.fill_ellipse(cx + arm_dx, cy + arm_dy, 4, 4, (150, 148, 142, 255))
        # 小阵营旗
        canvas.draw_line(cx - 12, cy - 6, cx - 12, cy - 28, dk_wood, 1)
        canvas.fill_poly([(cx - 12, cy - 28), (cx - 1, cy - 25), (cx - 12, cy - 20)], fac_hi)
        return

    body_y = cy - 10 + bob
    if archetype == "cavalry":
        # 战马身体
        hx = cx + fx * 10
        hy = cy - 11 + fy * 3 + bob * 0.5
        # 四条马腿摆动
        leg_off = int(swing * 3)
        canvas.draw_line(cx - 6, cy - 8, cx - 6 + leg_off, cy + 2, horse_dk, 2)
        canvas.draw_line(cx + 6, cy - 8, cx + 6 - leg_off, cy + 2, horse_dk, 2)
        canvas.draw_line(cx - 2, cy - 7, cx - 2 - leg_off, cy + 3, horse_hi, 2)
        canvas.draw_line(cx + 2, cy - 7, cx + 2 + leg_off, cy + 3, horse_hi, 2)
        # 马躯干与马鞍
        canvas.fill_ellipse(cx, cy - 11 + bob * 0.5, 13, 7, horse_hi)
        canvas.fill_ellipse(cx, cy - 14 + bob * 0.5, 7, 4, fac_md)
        # 马颈与马头
        canvas.draw_line(cx + fx * 6, cy - 13 + bob * 0.5, hx, hy - 7, horse_hi, 4)
        canvas.fill_ellipse(hx + fx * 3, hy - 7, 4.5, 3.2, horse_dk)
        body_y = cy - 20 + bob

    else:
        # 步兵双腿摆动
        leg_off = int(swing * 2.5)
        canvas.draw_line(cx - 3, cy - 9, cx - 4 + leg_off, cy + 1, cloth, 2)
        canvas.draw_line(cx + 3, cy - 9, cx + 4 - leg_off, cy + 1, cloth, 2)

    # 躯干（军师白袍+阵营披风，其余阵营战甲）
    if archetype == "strategist":
        canvas.draw_iso_box(cx, body_y, 13, 10, 12, white_robe, (195, 188, 174, 255), (218, 212, 198, 255))
        # 阵营肩饰/披风
        canvas.fill_rect(cx - 6, body_y - 11, 12, 4, fac_hi)
        canvas.fill_rect(cx - 5, body_y - 7, 10, 4, fac_dk)
    else:
        canvas.draw_iso_box(cx, body_y, 13, 10, 11, fac_hi, fac_dk, fac_md)
        canvas.fill_rect(cx - 6, body_y - 3, 12, 2, bronze)

    # 头部与头盔/纶巾
    head_y = body_y - 15
    canvas.fill_ellipse(cx, head_y, 4.2, 4.2, skin)
    if archetype == "strategist":
        canvas.fill_rect(cx - 4, head_y - 7, 8, 5, (42, 40, 46, 255))
        canvas.fill_rect(cx - 3, head_y - 8, 6, 2, bronze)
    else:
        canvas.fill_ellipse(cx, head_y - 3, 5.0, 3.2, steel_hi)
        # 盔缨（品红阵营色）
        canvas.draw_line(cx, head_y - 6, cx - fx * 4, head_y - 11, fac_hi, 2)

    # 武器与装备随朝向和帧摆动
    wx0 = cx + (fx * 4 + 6)
    wy0 = body_y - 6
    if archetype == "infantry":
        # 盾牌在另一侧
        sx = cx - (fx * 3 + 6)
        canvas.fill_rect(int(sx - 3), int(body_y - 10), 6, 10, bronze)
        canvas.fill_rect(int(sx - 2), int(body_y - 9), 4, 8, fac_md)
        # 环首刀
        canvas.draw_line(wx0, wy0, wx0 + fx * 6 + 3, wy0 - 11 + swing * 3, steel_hi, 2)
    elif archetype == "spearman":
        # 长枪
        tx = wx0 + fx * 13 + 3
        ty = wy0 - 17 + fy * 4 + swing * 3
        canvas.draw_line(wx0 - fx * 5, wy0 + 6, tx, ty, wood, 2)
        canvas.draw_line(tx, ty, tx + fx * 3, ty - 4, steel_hi, 2)
    elif archetype == "cavalry":
        # 长戟+小令旗
        tx = wx0 + fx * 10 + 4
        ty = wy0 - 20 + swing * 3
        canvas.draw_line(wx0 - 2, wy0 + 5, tx, ty, dk_wood, 2)
        canvas.fill_poly([(tx, ty), (tx + 5, ty + 3), (tx, ty + 6)], steel_hi)
        canvas.fill_poly([(tx - 1, ty + 5), (tx - 7, ty + 8), (tx - 1, ty + 10)], fac_hi)
    elif archetype == "archer":
        # 弯弓
        bx = cx + fx * 8 + (4 if abs(fx) < 0.2 else 0)
        by = body_y - 8
        canvas.draw_line(bx, by - 7, bx + fx * 3, by, wood, 2)
        canvas.draw_line(bx + fx * 3, by, bx, by + 7, wood, 2)
        canvas.draw_line(bx, by - 7, bx, by + 7, (220, 215, 200, 200), 1)
    elif archetype == "strategist":
        # 羽扇
        fx_pos = wx0 + fx * 4 + 2
        fy_pos = wy0 - 4 + swing * 3
        canvas.fill_ellipse(fx_pos, fy_pos, 4.5, 5.5, white_robe)
        canvas.draw_line(wx0, wy0 + 2, fx_pos, fy_pos + 2, bronze, 1)


def generate_units():
    archetypes = ["infantry", "spearman", "cavalry", "archer", "strategist", "catapult"]
    for arch in archetypes:
        sheet = Canvas(64 * 4, 64 * 8)
        for d in range(8):
            for f in range(4):
                draw_unit_frame(sheet, f * 64, d * 64, arch, d, f)
        out_png = OUT_DIR / f"unit_{arch}.png"
        sheet.save_png(out_png)
        meta = {
            "name": f"unit_{arch}",
            "frame_width": 64,
            "frame_height": 64,
            "cols": 4,
            "rows": 8,
            "directions": DIRECTIONS,
            "anchor": [0.5, 0.78],
            "source": "python_iso_placeholder",
        }
        (OUT_DIR / f"unit_{arch}.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
        print(f"Generated {out_png}")


def generate_castles():
    for scale in range(5):
        c = Canvas(192, 160)
        cx, cy = 96, 128
        # 地面阴影
        w = 74 + scale * 15
        c.fill_ellipse(cx, cy + 8, w * 0.62, w * 0.28, (18, 22, 15, 115))

        # 颜色
        if scale == 0:
            wall_top = (156, 110, 62, 255)
            wall_l = (118, 80, 42, 255)
            wall_r = (92, 60, 30, 255)
        else:
            wall_top = (182, 176, 164, 255)
            wall_l = (146, 140, 130, 255)
            wall_r = (112, 108, 100, 255)

        roof_l = (138, 52, 42, 255)
        roof_r = (102, 36, 30, 255)
        roof_b = (165, 68, 54, 255)
        gate_c = (72, 42, 22, 255)
        fac_hi = (245, 0, 245, 255)
        fac_dk = (175, 0, 175, 255)

        # 城墙主体
        wall_h = 16 + scale * 4
        c.draw_iso_box(cx, cy, w, w * 0.9, wall_h, wall_top, wall_l, wall_r)

        # 城内庭院地面
        c.draw_iso_box(cx, cy - wall_h + 2, w * 0.80, w * 0.72, 2, (148, 136, 112, 255), wall_l, wall_r)

        # 南城门（位于右下斜面）
        gx = cx + w * 0.16
        gy = cy + w * 0.14
        c.fill_poly([
            (gx - 8, gy - 2), (gx + 8, gy - 8),
            (gx + 8, gy - 20), (gx - 8, gy - 14),
        ], gate_c)
        # 城门楼
        c.draw_iso_box(gx, gy - wall_h - 1, 22, 18, 10, (215, 208, 192, 255), wall_l, wall_r)
        c.draw_iso_roof(gx, gy - wall_h - 11, 26, 22, 10, roof_l, roof_r, roof_b)

        # 四角箭楼（scale >= 1）
        if scale >= 1:
            tw = 16 + scale * 2
            th = wall_h + 10 + scale * 2
            offsets = [
                (cx, cy - w * 0.25),
                (cx - w * 0.45, cy),
                (cx + w * 0.45, cy),
                (cx, cy + w * 0.25),
            ]
            for tx, ty in offsets:
                c.draw_iso_box(tx, ty, tw, tw * 0.9, th, wall_top, wall_l, wall_r)
                c.draw_iso_roof(tx, ty - th, tw + 6, tw + 4, 10, roof_l, roof_r, roof_b)

        # 中央大殿
        kw = 30 + scale * 5
        kh = 16 + scale * 4
        ky = cy - wall_h + 4
        c.draw_iso_box(cx, ky, kw, kw * 0.85, kh, (225, 218, 204, 255), (178, 170, 156, 255), (144, 138, 126, 255))
        c.draw_iso_roof(cx, ky - kh, kw + 10, kw + 8, 15 + scale * 2, roof_l, roof_r, roof_b)

        if scale >= 3:
            # 巨城二层飞檐
            c.draw_iso_box(cx, ky - kh - 10, kw * 0.60, kw * 0.52, 12, (235, 228, 215, 255), wall_l, wall_r)
            c.draw_iso_roof(cx, ky - kh - 22, kw * 0.74, kw * 0.66, 13, roof_l, roof_r, roof_b)

        # 阵营大旗（品红色，实时随城池归属换色）
        flag_base_y = ky - kh - (32 if scale >= 3 else 14)
        c.draw_line(cx + 6, flag_base_y + 8, cx + 6, flag_base_y - 24, (68, 42, 20, 255), 2)
        c.fill_poly([
            (cx + 7, flag_base_y - 24),
            (cx + 30, flag_base_y - 19),
            (cx + 25, flag_base_y - 10),
            (cx + 7, flag_base_y - 9),
        ], fac_hi)
        c.fill_poly([
            (cx + 7, flag_base_y - 14),
            (cx + 27, flag_base_y - 13),
            (cx + 25, flag_base_y - 10),
            (cx + 7, flag_base_y - 9),
        ], fac_dk)

        out_png = OUT_DIR / f"castle_scale_{scale}.png"
        c.save_png(out_png)
        print(f"Generated {out_png}")


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    generate_units()
    generate_castles()


if __name__ == "__main__":
    main()
