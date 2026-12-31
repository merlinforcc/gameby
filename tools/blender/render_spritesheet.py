"""
Blender 3.6 / 4.x 自动化 2.5D 预渲染精灵表生成脚本
==================================================
用途：
  1. 在 Blender 中程序化创建《三国霸业》风格低多边形 3D 资产（城池、步兵、枪兵、骑兵、弓手、军师、投石车），
     同时保存 .blend 源文件到 tools/blender/models/ 供后续手工精修。
  2. 使用统一的正交 2.5D 相机（俯角 40°）与三点光照，按 8 方向 × 4 动画帧 渲染透明底 PNG。
  3. 自动拼合为 Godot 可直接加载的 SpriteSheet (PNG) + 元数据 JSON，
     并保留纯品红色 (#FF00FF) 阵营遮罩区域，供 Godot 的 faction_tint.gdshader 动态换色。

运行方式：
  blender --background --python tools/blender/render_spritesheet.py -- --out game/assets/sprites

仅渲染自定义 .blend 模型：
  blender --background tools/blender/models/unit_cavalry.blend --python tools/blender/render_spritesheet.py -- --custom-name unit_cavalry --out game/assets/sprites
"""

import argparse
import json
import math
import os
import struct
import sys
import zlib
from pathlib import Path

import bpy
from mathutils import Euler, Vector

DIRECTIONS = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]
# 每个方向对应的 Z 轴旋转角（弧度），使角色面向镜头为 S (0°)
DIR_ANGLES = [math.radians(i * 45.0) for i in range(8)]


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    repo_root = Path(__file__).resolve().parent.parent.parent
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(repo_root / "game" / "assets" / "sprites"))
    parser.add_argument("--models-dir", default=str(repo_root / "tools" / "blender" / "models"))
    parser.add_argument("--custom-name", default="")
    parser.add_argument("--unit-size", type=int, default=64)
    parser.add_argument("--castle-w", type=int, default=192)
    parser.add_argument("--castle-h", type=int, default=160)
    return parser.parse_args(argv)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name: str, rgba: tuple, metallic: float = 0.1, roughness: float = 0.65, emission: float = 0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission > 0.0 and "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = rgba
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def get_common_materials():
    # 纯品红色用于 Godot faction_tint.gdshader 实时阵营换色（保持无镜面高光以免色相偏移）
    return {
        "faction": make_material("FactionMask", (1.0, 0.0, 1.0, 1.0), metallic=0.0, roughness=0.95),
        "steel": make_material("Steel", (0.72, 0.75, 0.80, 1.0), metallic=0.75, roughness=0.35),
        "bronze": make_material("Bronze", (0.78, 0.60, 0.25, 1.0), metallic=0.65, roughness=0.40),
        "skin": make_material("Skin", (0.86, 0.68, 0.54, 1.0), metallic=0.0, roughness=0.75),
        "wood": make_material("Wood", (0.42, 0.26, 0.14, 1.0), metallic=0.0, roughness=0.80),
        "dark_wood": make_material("DarkWood", (0.24, 0.15, 0.09, 1.0), metallic=0.0, roughness=0.85),
        "stone": make_material("Stone", (0.58, 0.56, 0.52, 1.0), metallic=0.0, roughness=0.90),
        "stone_dark": make_material("StoneDark", (0.38, 0.37, 0.35, 1.0), metallic=0.0, roughness=0.92),
        "roof": make_material("RoofTile", (0.34, 0.15, 0.12, 1.0), metallic=0.05, roughness=0.65),
        "horse": make_material("HorseBrown", (0.36, 0.20, 0.11, 1.0), metallic=0.0, roughness=0.70),
        "cloth_dark": make_material("ClothDark", (0.20, 0.18, 0.16, 1.0), metallic=0.0, roughness=0.85),
        "white": make_material("WhiteRobe", (0.88, 0.86, 0.80, 1.0), metallic=0.0, roughness=0.75),
    }


def add_box(parent, name, size, loc, mat, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def add_cyl(parent, name, radius, depth, loc, mat, rot=(0, 0, 0), verts=10):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def add_cone(parent, name, r1, r2, depth, loc, mat, verts=4, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def add_sphere(parent, name, radius, loc, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def setup_iso_render(res_x: int, res_y: int, ortho_scale: float, cam_target_z: float = 0.7):
    scene = bpy.context.scene
    # 兼容 Blender 4.2+ (BLENDER_EEVEE_NEXT) 与旧版 (BLENDER_EEVEE)
    engines = [e.identifier for e in scene.render.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"

    # 相机：经典 2.5D 40度俯角正交镜头，位于 -Y 方向看向原点
    cam_data = bpy.data.cameras.new("IsoCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam_obj = bpy.data.objects.new("IsoCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    pitch = math.radians(40.0)
    dist = 12.0
    cam_obj.location = (0.0, -dist * math.cos(pitch), cam_target_z + dist * math.sin(pitch))
    direction = Vector((0.0, 0.0, cam_target_z)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    # 主太阳光 + 柔和补光
    sun_data = bpy.data.lights.new("KeySun", type="SUN")
    sun_data.energy = 3.2
    sun_data.color = (1.0, 0.96, 0.88)
    sun_obj = bpy.data.objects.new("KeySun", sun_data)
    sun_obj.rotation_euler = Euler((math.radians(48), math.radians(15), math.radians(-35)), "XYZ")
    scene.collection.objects.link(sun_obj)

    fill_data = bpy.data.lights.new("FillSun", type="SUN")
    fill_data.energy = 1.1
    fill_data.color = (0.76, 0.86, 1.0)
    fill_obj = bpy.data.objects.new("FillSun", fill_data)
    fill_obj.rotation_euler = Euler((math.radians(55), 0.0, math.radians(145)), "XYZ")
    scene.collection.objects.link(fill_obj)

    # 世界微弱环境光
    if not scene.world:
        scene.world = bpy.data.worlds.new("IsoWorld")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.28, 0.30, 0.35, 1.0)
        bg.inputs["Strength"].default_value = 0.6


def build_unit_model(archetype: str):
    mats = get_common_materials()
    root = bpy.data.objects.new(f"Root_{archetype}", None)
    bpy.context.scene.collection.objects.link(root)

    animated_parts = []
    if archetype == "catapult":
        add_box(root, "Base", (1.2, 1.5, 0.22), (0, 0, 0.25), mats["wood"])
        for sx in (-0.65, 0.65):
            for sy in (-0.48, 0.48):
                add_cyl(root, f"Wheel_{sx}_{sy}", 0.25, 0.14, (sx, sy, 0.25), mats["dark_wood"], rot=(0, math.pi / 2, 0))
        add_box(root, "FrameL", (0.14, 0.2, 0.9), (-0.45, 0.1, 0.72), mats["wood"])
        add_box(root, "FrameR", (0.14, 0.2, 0.9), (0.45, 0.1, 0.72), mats["wood"])
        arm = add_box(root, "ThrowArm", (0.14, 1.5, 0.14), (0, 0.0, 0.95), mats["wood"], rot=(math.radians(22), 0, 0))
        add_sphere(arm, "StoneBall", 0.22, (0, 0.65, 0.18), mats["stone"])
        add_box(root, "Banner", (0.04, 0.45, 0.35), (0.52, -0.55, 1.05), mats["faction"])
        animated_parts.append(("arm", arm))
        return root, animated_parts

    # 骑兵战马底座
    z_off = 0.0
    if archetype == "cavalry":
        z_off = 0.72
        add_box(root, "HorseBody", (0.55, 1.25, 0.55), (0, 0, 0.68), mats["horse"])
        add_box(root, "HorseSaddle", (0.60, 0.45, 0.14), (0, -0.05, 0.95), mats["faction"])
        add_box(root, "HorseNeck", (0.28, 0.35, 0.58), (0, -0.58, 1.02), mats["horse"], rot=(math.radians(-28), 0, 0))
        add_box(root, "HorseHead", (0.24, 0.44, 0.24), (0, -0.82, 1.18), mats["horse"], rot=(math.radians(20), 0, 0))
        for idx, (lx, ly) in enumerate([(-0.2, -0.42), (0.2, -0.42), (-0.2, 0.42), (0.2, 0.42)]):
            leg = add_box(root, f"HorseLeg{idx}", (0.13, 0.14, 0.55), (lx, ly, 0.28), mats["dark_wood"])
            animated_parts.append((f"leg_{idx % 2}", leg))

    # 人形武将/士兵躯干
    body_mat = mats["white"] if archetype == "strategist" else mats["faction"]
    add_box(root, "Torso", (0.48, 0.34, 0.58), (0, 0, z_off + 0.78), body_mat)
    add_box(root, "ArmorBelt", (0.52, 0.38, 0.14), (0, 0, z_off + 0.58), mats["bronze"])
    add_sphere(root, "Head", 0.20, (0, 0, z_off + 1.26), mats["skin"])

    if archetype == "strategist":
        add_cyl(root, "Hat", 0.16, 0.24, (0, 0, z_off + 1.48), mats["cloth_dark"], verts=8)
        add_box(root, "Cape", (0.46, 0.10, 0.65), (0, 0.20, z_off + 0.75), mats["faction"])
    else:
        add_cone(root, "Helmet", 0.25, 0.08, 0.26, (0, 0, z_off + 1.44), mats["steel"], verts=8)
        add_cyl(root, "Plume", 0.05, 0.28, (0, 0.06, z_off + 1.62), mats["faction"], rot=(math.radians(25), 0, 0))

    if archetype != "cavalry":
        leg_l = add_box(root, "LegL", (0.16, 0.18, 0.48), (-0.14, 0, 0.25), mats["cloth_dark"])
        leg_r = add_box(root, "LegR", (0.16, 0.18, 0.48), (0.14, 0, 0.25), mats["cloth_dark"])
        animated_parts.append(("leg_0", leg_l))
        animated_parts.append(("leg_1", leg_r))

    # 武器与副手装备
    weapon_pivot = bpy.data.objects.new("WeaponPivot", None)
    weapon_pivot.location = (0.34, -0.05, z_off + 0.85)
    weapon_pivot.parent = root
    bpy.context.scene.collection.objects.link(weapon_pivot)
    animated_parts.append(("weapon", weapon_pivot))

    if archetype == "infantry":
        add_box(weapon_pivot, "Blade", (0.07, 0.14, 0.82), (0, -0.18, 0.28), mats["steel"], rot=(math.radians(-20), 0, 0))
        add_box(root, "Shield", (0.10, 0.48, 0.56), (-0.34, -0.12, z_off + 0.76), mats["bronze"])
    elif archetype == "spearman":
        add_cyl(weapon_pivot, "Shaft", 0.04, 1.85, (0, -0.25, 0.45), mats["wood"], rot=(math.radians(-28), 0, 0))
        add_cone(weapon_pivot, "SpearTip", 0.09, 0.01, 0.34, (0, -0.68, 1.25), mats["steel"], verts=4, rot=(math.radians(-28), 0, 0))
    elif archetype == "cavalry":
        add_cyl(weapon_pivot, "HalberdShaft", 0.04, 2.0, (0, -0.22, 0.45), mats["dark_wood"], rot=(math.radians(-25), 0, 0))
        add_box(weapon_pivot, "HalberdBlade", (0.05, 0.26, 0.38), (0, -0.62, 1.28), mats["steel"])
    elif archetype == "archer":
        add_box(weapon_pivot, "Bow", (0.08, 0.18, 0.88), (-0.15, -0.35, 0.05), mats["wood"])
        add_box(root, "Quiver", (0.14, 0.14, 0.46), (0.0, 0.24, z_off + 0.86), mats["dark_wood"])
    elif archetype == "strategist":
        add_box(weapon_pivot, "Fan", (0.05, 0.34, 0.38), (0, -0.22, 0.10), mats["white"])

    return root, animated_parts


def build_castle_model(scale: int):
    mats = get_common_materials()
    root = bpy.data.objects.new(f"Castle_{scale}", None)
    bpy.context.scene.collection.objects.link(root)

    # 规模 0(山寨) ~ 4(巨城)
    w = 2.2 + scale * 0.42
    h = 0.7 + scale * 0.18
    wall_mat = mats["wood"] if scale == 0 else mats["stone"]
    tower_mat = mats["dark_wood"] if scale == 0 else mats["stone_dark"]

    # 地基台座
    add_box(root, "Base", (w + 0.5, w + 0.5, 0.18), (0, 0, 0.09), mats["stone_dark"])
    # 四面城墙
    t = 0.28
    add_box(root, "WallN", (w, t, h), (0, w / 2, h / 2 + 0.15), wall_mat)
    add_box(root, "WallS_L", (w * 0.36, t, h), (-w * 0.32, -w / 2, h / 2 + 0.15), wall_mat)
    add_box(root, "WallS_R", (w * 0.36, t, h), (w * 0.32, -w / 2, h / 2 + 0.15), wall_mat)
    add_box(root, "WallW", (t, w, h), (-w / 2, 0, h / 2 + 0.15), wall_mat)
    add_box(root, "WallE", (t, w, h), (w / 2, 0, h / 2 + 0.15), wall_mat)
    # 城门
    add_box(root, "Gate", (w * 0.28, t * 0.8, h * 0.75), (0, -w / 2, h * 0.38 + 0.15), mats["dark_wood"])
    # 城楼顶
    add_cone(root, "GateRoof", w * 0.28, 0.06, 0.45, (0, -w / 2, h + 0.35), mats["roof"], verts=4, rot=(0, 0, math.pi / 4))

    # 四角箭楼
    if scale >= 1:
        for sx in (-w / 2, w / 2):
            for sy in (-w / 2, w / 2):
                add_box(root, f"Tower_{sx}_{sy}", (0.55, 0.55, h + 0.38), (sx, sy, (h + 0.38) / 2 + 0.15), tower_mat)
                add_cone(root, f"TRoof_{sx}_{sy}", 0.52, 0.05, 0.42, (sx, sy, h + 0.72), mats["roof"], verts=4, rot=(0, 0, math.pi / 4))

    # 中央主殿（大城/巨城多层飞檐）
    keep_w = w * 0.46
    keep_h = h + 0.45 + scale * 0.16
    add_box(root, "KeepBody", (keep_w, keep_w * 0.85, keep_h), (0, 0.12, keep_h / 2 + 0.15), mats["stone"] if scale >= 2 else mats["wood"])
    add_cone(root, "KeepRoof1", keep_w * 0.88, keep_w * 0.18, 0.55, (0, 0.12, keep_h + 0.35), mats["roof"], verts=4, rot=(0, 0, math.pi / 4))
    if scale >= 3:
        add_box(root, "KeepUpper", (keep_w * 0.62, keep_w * 0.55, 0.55), (0, 0.12, keep_h + 0.55), mats["white"])
        add_cone(root, "KeepRoof2", keep_w * 0.62, 0.06, 0.48, (0, 0.12, keep_h + 1.05), mats["roof"], verts=4, rot=(0, 0, math.pi / 4))

    # 阵营大旗（品红换色遮罩）
    flag_z = keep_h + (1.45 if scale >= 3 else 0.95)
    add_cyl(root, "FlagPole", 0.04, 1.1, (0.35, -0.1, flag_z), mats["dark_wood"])
    add_box(root, "FlagCloth", (0.68, 0.05, 0.46), (0.70, -0.1, flag_z + 0.28), mats["faction"])
    return root


def apply_frame_pose(animated_parts, frame_idx: int):
    phase = (frame_idx / 4.0) * math.tau
    s = math.sin(phase)
    for kind, obj in animated_parts:
        if kind == "leg_0":
            obj.rotation_euler = Euler((s * 0.45, 0.0, 0.0), "XYZ")
        elif kind == "leg_1":
            obj.rotation_euler = Euler((-s * 0.45, 0.0, 0.0), "XYZ")
        elif kind == "weapon":
            obj.rotation_euler = Euler((s * 0.32, 0.0, 0.0), "XYZ")
        elif kind == "arm":
            obj.rotation_euler = Euler((math.radians(22) + s * 0.35, 0.0, 0.0), "XYZ")


def stitch_png_grid(frame_paths: list[Path], cols: int, rows: int, cell_w: int, cell_h: int, out_path: Path):
    """使用 Blender 内置 bpy.data.images 将多张渲染帧拼接成一张标准 RGBA SpriteSheet PNG。"""
    sheet_w = cols * cell_w
    sheet_h = rows * cell_h
    sheet = bpy.data.images.new("SpriteSheet", width=sheet_w, height=sheet_h, alpha=True)
    pixels = [0.0] * (sheet_w * sheet_h * 4)

    for idx, fpath in enumerate(frame_paths):
        r = idx // cols
        c = idx % cols
        # Blender 像素数组原点在左下角，SpriteSheet 第 0 行希望在图像顶部
        dst_y0 = (rows - 1 - r) * cell_h
        dst_x0 = c * cell_w
        img = bpy.data.images.load(str(fpath))
        src = list(img.pixels[:])
        for y in range(cell_h):
            src_row_start = y * cell_w * 4
            dst_row_start = ((dst_y0 + y) * sheet_w + dst_x0) * 4
            pixels[dst_row_start : dst_row_start + cell_w * 4] = src[src_row_start : src_row_start + cell_w * 4]
        bpy.data.images.remove(img)

    sheet.pixels = pixels
    sheet.filepath_raw = str(out_path)
    sheet.file_format = "PNG"
    sheet.save()
    bpy.data.images.remove(sheet)


def render_unit(archetype: str, out_dir: Path, models_dir: Path, size: int):
    clear_scene()
    ortho = 3.2 if archetype in ("cavalry", "catapult") else 2.6
    setup_iso_render(size, size, ortho_scale=ortho, cam_target_z=0.75)
    root, anim_parts = build_unit_model(archetype)

    models_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(models_dir / f"unit_{archetype}.blend"))

    tmp_dir = out_dir / "_tmp_blender"
    tmp_dir.mkdir(parents=True, exist_ok=True)
    frames = []
    for d_idx, angle in enumerate(DIR_ANGLES):
        root.rotation_euler = Euler((0.0, 0.0, angle), "XYZ")
        for f_idx in range(4):
            apply_frame_pose(anim_parts, f_idx)
            fp = tmp_dir / f"{archetype}_d{d_idx}_f{f_idx}.png"
            bpy.context.scene.render.filepath = str(fp)
            bpy.ops.render.render(write_still=True)
            frames.append(fp)

    sheet_path = out_dir / f"unit_{archetype}.png"
    stitch_png_grid(frames, cols=4, rows=8, cell_w=size, cell_h=size, out_path=sheet_path)
    meta = {
        "name": f"unit_{archetype}",
        "frame_width": size,
        "frame_height": size,
        "cols": 4,
        "rows": 8,
        "directions": DIRECTIONS,
        "anchor": [0.5, 0.78],
        "source": "blender_prerender",
    }
    (out_dir / f"unit_{archetype}.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    for fp in frames:
        fp.unlink(missing_ok=True)


def render_castle(scale: int, out_dir: Path, models_dir: Path, w: int, h: int):
    clear_scene()
    setup_iso_render(w, h, ortho_scale=5.2 + scale * 0.45, cam_target_z=0.85)
    root = build_castle_model(scale)
    root.rotation_euler = Euler((0.0, 0.0, math.radians(-30.0)), "XYZ")

    models_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(models_dir / f"castle_scale_{scale}.blend"))

    out_path = out_dir / f"castle_scale_{scale}.png"
    bpy.context.scene.render.filepath = str(out_path)
    bpy.ops.render.render(write_still=True)


def main():
    args = parse_args()
    out_dir = Path(args.out)
    models_dir = Path(args.models_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    for archetype in ("infantry", "spearman", "cavalry", "archer", "strategist", "catapult"):
        render_unit(archetype, out_dir, models_dir, args.unit_size)

    for scale in range(5):
        render_castle(scale, out_dir, models_dir, args.castle_w, args.castle_h)

    tmp_dir = out_dir / "_tmp_blender"
    if tmp_dir.exists():
        try:
            tmp_dir.rmdir()
        except OSError:
            pass
    print(f"[Blender Pipeline] Done! Sprites written to {out_dir}")


if __name__ == "__main__":
    main()
