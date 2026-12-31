"""
Blender 5.x 封闭式汉代国风高清城池与无缝城门预渲染管线 (render_hd_castles.py)
=============================================================================
彻底修复原版地图城池残缺/切缝/不闭合问题：
  - 按 4 级城池规模 (scale 1..4) 渲染 100% 闭合的汉代菱形青砖城郭：
    * 连续闭合青砖城墙 + 朱红腰线 + 垛口女墙 + 马面敌台
    * 东南西北四角飞檐角楼（琉璃/青瓦重檐 + 鎏金宝顶）
    * 石板御道广场 + 四向城门凹槽（精确与四斜边墙体严丝合缝）
    * 随规模升级的汉代主殿/太守府/皇城宫殿（无任何切缝）
    * 城墙外缘自然夯土石基与柔和投影，完全覆盖原图残缺像素且无拼接硬边
  - 使用完全一致的 45° 等距正交相机、像素比例与斜边倾角渲染 3 态城门
    (gate_intact / gate_damaged / gate_ruined)，确保安装后四面墙门严丝合缝、100% 闭合！

运行：
  blender --background --python tools/blender/render_hd_castles.py
"""

import math
from pathlib import Path

import bpy
from mathutils import Euler, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
OUT_DIR = REPO_ROOT / "game" / "assets" / "hd" / "sprites"
MODELS_DIR = REPO_ROOT / "tools" / "blender" / "models_hd"

# 与 build_nav_grid.py、CastleEntity.gd、GateEntity.gd 严格一致的几何常数
PITCH_DEG = 45.0
PITCH_RAD = math.radians(PITCH_DEG)
SIN_P = math.sin(PITCH_RAD)
# 每 Blender 单位对应的屏幕/游戏世界像素数（城池与城门严格共享，确保 1:1 像素对齐）
PX_PER_UNIT = 24.0

# 4 级城池菱形半轴 R（世界像素），完全覆盖所有 38 座旧城池残影，并留足顶部角楼宝顶余量不裁切
CASTLE_SPECS = {
    1: {"radius_px": 236.0, "img_px": 720},
    2: {"radius_px": 272.0, "img_px": 800},
    3: {"radius_px": 316.0, "img_px": 900},
    4: {"radius_px": 372.0, "img_px": 1040},
}

# 城门缺口在菱形斜边上的物理宽度（Blender 单位），画布留足门楼飞檐与战旗高度
GATE_OPENING_HALF = 1.45
GATE_IMG_W = 220
GATE_IMG_H = 220


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_ink_npr_material(name: str, base_rgb: tuple, dark_rgb: tuple, hi_rgb: tuple,
                          ink_rim: float = 0.48, is_faction_mask: bool = False):
    """国风水墨厚涂 NPR 材质（修复 Blender 5.x ShaderNodeMix RGBA 插口索引 6/7/2）。"""
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")

    if is_faction_mask:
        bsdf = nt.nodes.new("ShaderNodeBsdfDiffuse")
        bsdf.inputs["Color"].default_value = (1.0, 0.0, 1.0, 1.0)
        s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.16
        ramp.color_ramp.elements[0].color = (0.42, 0.0, 0.42, 1.0)
        e_mid = ramp.color_ramp.elements.new(0.50)
        e_mid.color = (0.80, 0.0, 0.80, 1.0)
        ramp.color_ramp.elements[1].position = 0.86
        ramp.color_ramp.elements[1].color = (1.0, 0.0, 1.0, 1.0)
        emit = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(bsdf.outputs["BSDF"], s2rgb.inputs["Shader"])
        nt.links.new(s2rgb.outputs["Color"], ramp.inputs["Fac"])
        nt.links.new(ramp.outputs["Color"], emit.inputs["Color"])
        nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
        return mat

    bsdf = nt.nodes.new("ShaderNodeBsdfDiffuse")
    bsdf.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "LINEAR"
    ramp.color_ramp.elements[0].position = 0.14
    ramp.color_ramp.elements[0].color = (*dark_rgb, 1.0)
    e1 = ramp.color_ramp.elements.new(0.46)
    e1.color = (*base_rgb, 1.0)
    ramp.color_ramp.elements[1].position = 0.84
    ramp.color_ramp.elements[1].color = (*hi_rgb, 1.0)

    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.34
    rim_ramp = nt.nodes.new("ShaderNodeValToRGB")
    rim_ramp.color_ramp.elements[0].position = 0.64
    rim_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    rim_ramp.color_ramp.elements[1].position = 0.88
    rim_ramp.color_ramp.elements[1].color = (ink_rim, ink_rim, ink_rim, 1.0)

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.clamp_factor = True
    mix.inputs[7].default_value = (0.06, 0.05, 0.04, 1.0)

    emit = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(bsdf.outputs["BSDF"], s2rgb.inputs["Shader"])
    nt.links.new(s2rgb.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(lw.outputs["Facing"], rim_ramp.inputs["Fac"])
    nt.links.new(rim_ramp.outputs["Color"], mix.inputs[0])
    nt.links.new(ramp.outputs["Color"], mix.inputs[6])
    nt.links.new(mix.outputs[2], emit.inputs["Color"])
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    return mat


def get_castle_materials():
    return {
        "faction": make_ink_npr_material("FactionMask", (1, 0, 1), (0.4, 0, 0.4), (1, 0, 1), is_faction_mask=True),
        "wall": make_ink_npr_material("CastleStone", (0.29, 0.29, 0.27), (0.12, 0.12, 0.12), (0.43, 0.42, 0.38)),
        "wall_dark": make_ink_npr_material("CastleStoneDark", (0.18, 0.18, 0.17), (0.08, 0.08, 0.08), (0.29, 0.28, 0.26)),
        "wall_light": make_ink_npr_material("CastleStoneLight", (0.39, 0.38, 0.35), (0.19, 0.19, 0.17), (0.53, 0.51, 0.46)),
        "crimson": make_ink_npr_material("HanCrimson", (0.52, 0.13, 0.10), (0.24, 0.05, 0.04), (0.70, 0.22, 0.16)),
        "roof_terra": make_ink_npr_material("RoofTerracotta", (0.42, 0.19, 0.12), (0.18, 0.07, 0.05), (0.58, 0.30, 0.19)),
        "roof_gold": make_ink_npr_material("RoofImperialGold", (0.70, 0.49, 0.15), (0.34, 0.21, 0.05), (0.90, 0.70, 0.29)),
        "roof_slate": make_ink_npr_material("RoofDarkSlate", (0.18, 0.22, 0.24), (0.08, 0.10, 0.11), (0.30, 0.35, 0.37)),
        "gold": make_ink_npr_material("GildedBronze", (0.78, 0.58, 0.20), (0.38, 0.24, 0.06), (0.94, 0.78, 0.38)),
        "wood": make_ink_npr_material("WarmWood", (0.38, 0.22, 0.11), (0.16, 0.08, 0.04), (0.54, 0.33, 0.18)),
        "wood_dark": make_ink_npr_material("DarkTimber", (0.21, 0.11, 0.06), (0.09, 0.04, 0.02), (0.32, 0.18, 0.10)),
        "plaster": make_ink_npr_material("WarmPlaster", (0.66, 0.61, 0.50), (0.38, 0.34, 0.27), (0.80, 0.75, 0.64)),
        "courtyard": make_ink_npr_material("StonePlaza", (0.37, 0.34, 0.28), (0.22, 0.20, 0.16), (0.48, 0.44, 0.37), ink_rim=0.14),
        "road": make_ink_npr_material("ImperialRoad", (0.46, 0.41, 0.32), (0.28, 0.24, 0.18), (0.58, 0.52, 0.42), ink_rim=0.12),
        "earth": make_ink_npr_material("BermEarth", (0.25, 0.22, 0.16), (0.13, 0.11, 0.08), (0.35, 0.31, 0.23), ink_rim=0.20),
        "pine": make_ink_npr_material("CourtyardPine", (0.16, 0.30, 0.15), (0.07, 0.15, 0.07), (0.27, 0.44, 0.22), ink_rim=0.35),
        "charred": make_ink_npr_material("Charred", (0.16, 0.13, 0.11), (0.05, 0.04, 0.04), (0.28, 0.19, 0.12)),
    }


def setup_ortho_camera(res_x: int, res_y: int):
    scene = bpy.context.scene
    engines = [e.identifier for e in scene.render.bl_rna.properties["engine"].enum_items]
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"

    cam_data = bpy.data.cameras.new("CastleCam")
    cam_data.type = "ORTHO"
    # 保证 res_x 像素严格对应 res_x / PX_PER_UNIT 个 Blender 单位
    cam_data.ortho_scale = max(res_x, res_y) / PX_PER_UNIT
    cam_obj = bpy.data.objects.new("CastleCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    dist = 42.0
    cam_obj.location = (0.0, -dist * math.cos(PITCH_RAD), dist * SIN_P)
    cam_obj.rotation_euler = (Vector((0, 0, 0)) - cam_obj.location).to_track_quat("-Z", "Y").to_euler()

    sun = bpy.data.lights.new("SunKey", type="SUN")
    sun.energy = 1.65
    sun_o = bpy.data.objects.new("SunKey", sun)
    sun_o.rotation_euler = Euler((math.radians(48), math.radians(16), math.radians(-36)), "XYZ")
    scene.collection.objects.link(sun_o)

    fill = bpy.data.lights.new("SunFill", type="SUN")
    fill.energy = 0.48
    fill_o = bpy.data.objects.new("SunFill", fill)
    fill_o.rotation_euler = Euler((math.radians(62), 0, math.radians(142)), "XYZ")
    scene.collection.objects.link(fill_o)

    if scene.world is None:
        scene.world = bpy.data.worlds.new("CastleWorld")
    if scene.world.node_tree:
        bg = scene.world.node_tree.nodes.get("Background")
        if bg:
            bg.inputs["Color"].default_value = (0.36, 0.35, 0.31, 1.0)
            bg.inputs["Strength"].default_value = 0.22


def add_box(parent, name, scale, loc, mat, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.data.materials.append(mat)
    o.parent = parent
    if bevel > 0.0:
        m = o.modifiers.new("Bevel", "BEVEL")
        m.width = bevel
        m.segments = 2
    return o


def add_cyl(parent, name, r, d, loc, mat, rot=(0, 0, 0), verts=10):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=d, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(mat)
    o.parent = parent
    return o


def add_sphere(parent, name, r, loc, mat, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=r, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.data.materials.append(mat)
    o.parent = parent
    return o


def add_diamond_slab(parent, name, dx, dy, z_bot, height, mat):
    """创建精确四角在 (+-dx, 0) 与 (0, +-dy) 的菱形石台/广场底座。"""
    mesh = bpy.data.meshes.new(name)
    verts = [
        (0.0, dy, z_bot),
        (dx, 0.0, z_bot),
        (0.0, -dy, z_bot),
        (-dx, 0.0, z_bot),
        (0.0, dy, z_bot + height),
        (dx, 0.0, z_bot + height),
        (0.0, -dy, z_bot + height),
        (-dx, 0.0, z_bot + height),
    ]
    faces = [
        (0, 3, 2, 1),
        (4, 5, 6, 7),
        (0, 1, 5, 4),
        (1, 2, 6, 5),
        (2, 3, 7, 6),
        (3, 0, 4, 7),
    ]
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    obj.parent = parent
    bpy.context.scene.collection.objects.link(obj)
    return obj


def add_pagoda_roof(parent, name, w, d, h, loc, roof_mat, gold_mat, rot_z=0.0):
    """中国古典歇山/攒尖飞檐瓦顶 + 鎏金宝顶。"""
    r_root = bpy.data.objects.new(name, None)
    r_root.location = loc
    r_root.rotation_euler = Euler((0, 0, rot_z), "XYZ")
    r_root.parent = parent
    bpy.context.scene.collection.objects.link(r_root)

    bpy.ops.mesh.primitive_cone_add(
        vertices=4, radius1=w * 0.80, radius2=w * 0.40, depth=h * 0.48,
        location=(0, 0, h * 0.24), rotation=(0, 0, math.pi / 4)
    )
    o1 = bpy.context.active_object
    o1.scale = (1.0, d / max(0.1, w), 1.0)
    o1.data.materials.append(roof_mat)
    o1.parent = r_root

    bpy.ops.mesh.primitive_cone_add(
        vertices=4, radius1=w * 0.44, radius2=0.07, depth=h * 0.60,
        location=(0, 0, h * 0.70), rotation=(0, 0, math.pi / 4)
    )
    o2 = bpy.context.active_object
    o2.scale = (1.0, d / max(0.1, w), 1.0)
    o2.data.materials.append(roof_mat)
    o2.parent = r_root

    add_sphere(r_root, name + "_Finial", max(0.11, w * 0.055), (0, 0, h * 1.03), gold_mat)
    return r_root


def add_wall_segment(parent, name, p0: Vector, p1: Vector, wall_h: float, wall_t: float, mats):
    """沿 p0 -> p1 构建一段带夯土底座、青砖墙体、朱红腰线与连续女墙垛口的城墙。"""
    vec = p1 - p0
    length = vec.length
    if length < 0.15:
        return
    mid = (p0 + p1) * 0.5
    ang = math.atan2(vec.y, vec.x)

    seg = bpy.data.objects.new(name, None)
    seg.location = (mid.x, mid.y, 0.0)
    seg.rotation_euler = Euler((0, 0, ang), "XYZ")
    seg.parent = parent
    bpy.context.scene.collection.objects.link(seg)

    # 夯土护坡基座
    add_box(seg, "Plinth", (length + 0.15, wall_t * 1.32, 0.34), (0, 0, 0.17), mats["wall_dark"])
    # 青砖主墙体
    add_box(seg, "Body", (length + 0.08, wall_t, wall_h), (0, 0, wall_h * 0.5 + 0.12), mats["wall"])
    # 汉代朱红腰带饰条
    add_box(seg, "CrimsonBand", (length + 0.10, wall_t * 1.06, 0.22), (0, 0, wall_h * 0.72), mats["crimson"])
    # 墙顶走道石板
    add_box(seg, "Walkway", (length + 0.08, wall_t * 1.08, 0.16), (0, 0, wall_h + 0.12), mats["wall_light"])

    # 连续垛口（女墙）
    merlon_step = 0.85
    count = max(2, int(length / merlon_step))
    for i in range(count):
        tx = -length * 0.5 + (i + 0.5) * (length / count)
        add_box(seg, f"MOut_{i}", (0.44, 0.22, 0.34), (tx, wall_t * 0.42, wall_h + 0.34), mats["wall_light"])
        add_box(seg, f"MIn_{i}", (0.44, 0.22, 0.28), (tx, -wall_t * 0.42, wall_h + 0.31), mats["wall_dark"])


def add_corner_tower(parent, name, pos, scale_level: int, mats):
    """四角高耸汉代角楼（封死菱形四顶点，绝不留缝）。"""
    tw = 2.05 + scale_level * 0.18
    th = 2.15 + scale_level * 0.24
    t_root = bpy.data.objects.new(name, None)
    t_root.location = (pos[0], pos[1], 0.0)
    t_root.parent = parent
    bpy.context.scene.collection.objects.link(t_root)

    # 宽厚台基 + 塔身 + 朱红围栏
    add_box(t_root, "Base", (tw * 1.16, tw * 1.16, 0.55), (0, 0, 0.275), mats["wall_dark"], rot=(0, 0, math.pi / 4))
    add_box(t_root, "Tower", (tw, tw, th), (0, 0, th * 0.5 + 0.2), mats["wall"], rot=(0, 0, math.pi / 4))
    add_box(t_root, "Band", (tw * 1.05, tw * 1.05, 0.22), (0, 0, th * 0.72), mats["crimson"], rot=(0, 0, math.pi / 4))
    add_box(t_root, "Deck", (tw * 1.12, tw * 1.12, 0.18), (0, 0, th + 0.22), mats["wall_light"], rot=(0, 0, math.pi / 4))
    # 望楼木构箭阁 + 飞檐瓦顶
    add_box(t_root, "Cabin", (tw * 0.72, tw * 0.72, 0.85), (0, 0, th + 0.68), mats["plaster"], rot=(0, 0, math.pi / 4))
    roof_mat = mats["roof_gold"] if scale_level >= 4 else mats["roof_terra"]
    add_pagoda_roof(t_root, "Roof", tw * 1.12, tw * 1.12, 1.05, (0, 0, th + 1.08), roof_mat, mats["gold"])


def add_pine_tree(parent, name, loc, size, mats):
    """城内点缀青松。"""
    add_cyl(parent, name + "_T", 0.12 * size, 0.7 * size, (loc[0], loc[1], 0.35 * size), mats["wood_dark"], verts=6)
    add_sphere(parent, name + "_C1", 0.58 * size, (loc[0], loc[1], 0.85 * size), mats["pine"], scale=(1.0, 1.0, 0.75))
    add_sphere(parent, name + "_C2", 0.42 * size, (loc[0], loc[1], 1.25 * size), mats["pine"], scale=(1.0, 1.0, 0.82))


def build_central_palace(parent, scale_level: int, mats):
    """城心汉代主殿/太守府/皇宫（按 scale 1..4 逐级宏伟，无任何原图切缝）。"""
    p_root = bpy.data.objects.new("CentralPalace", None)
    p_root.location = (0.0, 0.4, 0.18)
    p_root.parent = parent
    bpy.context.scene.collection.objects.link(p_root)

    w = 3.2 + scale_level * 0.65
    d = 2.6 + scale_level * 0.55
    roof_main = mats["roof_gold"] if scale_level >= 3 else mats["roof_terra"]

    # 多级白石高台基 + 御阶
    add_box(p_root, "Terrace1", (w * 1.38, d * 1.42, 0.55), (0, 0, 0.275), mats["wall_light"], bevel=0.05)
    add_box(p_root, "Stairs", (w * 0.45, d * 0.55, 0.42), (0, -d * 0.78, 0.21), mats["road"])
    add_box(p_root, "Terrace2", (w * 1.15, d * 1.16, 0.48), (0, 0, 0.76), mats["wall"], bevel=0.04)

    # 一层主殿（朱红柱廊 + 粉墙）
    add_box(p_root, "Hall1", (w, d, 1.45), (0, 0, 1.72), mats["plaster"])
    add_box(p_root, "Hall1Trim", (w * 1.04, d * 1.04, 0.28), (0, 0, 1.15), mats["crimson"])
    for sx in (-w * 0.42, 0.0, w * 0.42):
        add_cyl(p_root, f"Col_{sx:.1f}", 0.11, 1.45, (sx, -d * 0.52, 1.72), mats["crimson"], verts=8)
    add_box(p_root, "DoorMain", (w * 0.30, 0.16, 1.10), (0, -d * 0.51, 1.55), mats["wood_dark"])

    # 一层飞檐大顶
    add_pagoda_roof(p_root, "Roof1", w * 1.18, d * 1.24, 1.35, (0, 0, 2.42), roof_main, mats["gold"])

    # scale >= 2 加建重檐二层宫阁
    if scale_level >= 2:
        add_box(p_root, "Hall2", (w * 0.64, d * 0.64, 1.05), (0, 0, 3.25), mats["crimson"])
        add_pagoda_roof(p_root, "Roof2", w * 0.86, d * 0.88, 1.15, (0, 0, 3.76), roof_main, mats["gold"])

    # scale >= 3 加建左右配殿阙楼
    if scale_level >= 3:
        for side, sx in (("L", -w * 0.88), ("R", w * 0.88)):
            add_box(p_root, f"WingBase_{side}", (1.5, 1.5, 0.65), (sx, -0.35, 0.325), mats["wall"])
            add_box(p_root, f"Wing_{side}", (1.25, 1.25, 1.15), (sx, -0.35, 1.20), mats["plaster"])
            add_pagoda_roof(p_root, f"WingRoof_{side}", 1.65, 1.65, 0.95, (sx, -0.35, 1.76), mats["roof_terra"], mats["gold"])

    # scale >= 4 皇城加建三层太极顶与四隅鼓楼
    if scale_level >= 4:
        add_box(p_root, "Hall3", (w * 0.38, d * 0.38, 0.85), (0, 0, 4.70), mats["plaster"])
        add_pagoda_roof(p_root, "Roof3", w * 0.56, d * 0.58, 0.95, (0, 0, 5.10), mats["roof_gold"], mats["gold"])


def build_closed_castle(scale_level: int):
    """构建完整 100% 闭合的汉代菱形城郭，仅在四斜边正中留出精准城门卡槽。"""
    mats = get_castle_materials()
    spec = CASTLE_SPECS[scale_level]
    R_px = spec["radius_px"]
    dx = R_px / PX_PER_UNIT
    dy = dx / SIN_P

    root = bpy.data.objects.new(f"HD_Castle_Scale{scale_level}", None)
    bpy.context.scene.collection.objects.link(root)

    # 1. 外缘夯土护坡基座（略大于城墙 1.07x，完全遮盖旧地图残缺城影）
    add_diamond_slab(root, "OuterBerm", dx * 1.07, dy * 1.07, -0.14, 0.16, mats["earth"])
    # 2. 城内青石板广场
    add_diamond_slab(root, "InnerCourtyard", dx * 0.96, dy * 0.96, 0.02, 0.16, mats["courtyard"])

    # 3. 贯穿四向城门的十字御道
    slope_ang = math.atan2(dy, dx)
    road_len = math.hypot(dx, dy) * 0.94
    road_w = 2.0 + scale_level * 0.18
    add_box(root, "Road_NW_SE", (road_len, road_w, 0.06), (0, 0, 0.20), mats["road"], rot=(0, 0, -slope_ang))
    add_box(root, "Road_NE_SW", (road_len, road_w, 0.06), (0, 0, 0.20), mats["road"], rot=(0, 0, slope_ang))

    # 4. 四条连续闭合斜边城墙（每条边从角楼连到城门卡槽左右两端，严丝合缝）
    vN = Vector((0.0, dy, 0.0))
    vE = Vector((dx, 0.0, 0.0))
    vS = Vector((0.0, -dy, 0.0))
    vW = Vector((-dx, 0.0, 0.0))

    wall_h = 1.65 + scale_level * 0.15
    wall_t = 0.92 + scale_level * 0.06

    edges = [
        ("NW", vW, vN),
        ("NE", vN, vE),
        ("SE", vE, vS),
        ("SW", vS, vW),
    ]
    for ename, pA, pB in edges:
        mid = (pA + pB) * 0.5
        u = (pB - pA).normalized()
        # 墙段精确延伸到城门卡槽边界（留出 +-GATE_OPENING_HALF 给 GateEntity 严密嵌入）
        gA = mid - u * GATE_OPENING_HALF
        gB = mid + u * GATE_OPENING_HALF
        add_wall_segment(root, f"Wall_{ename}_A", pA, gA, wall_h, wall_t, mats)
        add_wall_segment(root, f"Wall_{ename}_B", gB, pB, wall_h, wall_t, mats)

        # 大城(scale>=3)在每段半墙中点增加凸出青砖马面敌台
        if scale_level >= 3:
            for tag, q in (("1", (pA + gA) * 0.5), ("2", (gB + pB) * 0.5)):
                add_box(root, f"Bastion_{ename}_{tag}", (1.35, 1.35, wall_h + 0.35), (q.x, q.y, (wall_h + 0.35) * 0.5),
                        mats["wall_dark"], rot=(0, 0, math.atan2(u.y, u.x)))

    # 5. 四角高耸角楼（完全封闭 N/E/S/W 四个菱形顶点）
    for cname, pt in (("N", vN), ("E", vE), ("S", vS), ("W", vW)):
        add_corner_tower(root, f"Corner_{cname}", (pt.x, pt.y), scale_level, mats)

    # 6. 城心汉代主殿 + 庭院青松
    build_central_palace(root, scale_level, mats)
    pine_r = dx * 0.42
    for idx, (px, py) in enumerate([(-pine_r, 0.3), (pine_r, 0.3), (0.0, dy * 0.46), (-pine_r * 0.55, -dy * 0.34), (pine_r * 0.55, -dy * 0.34)]):
        add_pine_tree(root, f"Pine_{idx}", (px, py), 0.95 + scale_level * 0.08, mats)

    return root


def build_aligned_gate(state: str):
    """渲染与城墙完全同角度、同像素比例、严密卡入城墙缺口的 3 态独立城门。"""
    mats = get_castle_materials()
    # 默认渲染 NW/SE 斜边朝向（切线方向 (+1, +1/SIN_P) -> 角度 atan2(1/SIN_P, 1)），
    # NE/SW 在 Godot 中直接 flip_h = true 即可完全镜像贴合！
    slope_ang = math.atan2(1.0 / SIN_P, 1.0)

    root = bpy.data.objects.new(f"Gate_{state}", None)
    bpy.context.scene.collection.objects.link(root)

    # 门楼主体沿局部 X 轴展开（宽度 +-GATE_OPENING_HALF 略加 0.25 重叠，确保与城墙零缝隙）
    g_frame = bpy.data.objects.new("GateAligned", None)
    g_frame.rotation_euler = Euler((0, 0, slope_ang), "XYZ")
    g_frame.parent = root
    bpy.context.scene.collection.objects.link(g_frame)

    pier_x = GATE_OPENING_HALF - 0.10
    pier_w = 0.96
    pier_t = 1.24
    pier_h = 2.05 if state != "ruined" else 0.92

    # 左右厚重青砖门墩（紧咬两侧城墙端面）
    add_box(g_frame, "PierL", (pier_w, pier_t, pier_h), (-pier_x, 0, pier_h * 0.5), mats["wall"], bevel=0.04)
    add_box(g_frame, "PierR", (pier_w, pier_t, pier_h), (pier_x, 0, pier_h * 0.5), mats["wall"], bevel=0.04)
    add_box(g_frame, "PierBandL", (pier_w * 1.04, pier_t * 1.05, 0.22), (-pier_x, 0, pier_h * 0.70), mats["crimson"])
    add_box(g_frame, "PierBandR", (pier_w * 1.04, pier_t * 1.05, 0.22), (pier_x, 0, pier_h * 0.70), mats["crimson"])

    if state == "intact":
        # 完整拱门过梁 + 厚重包铁双开木门 + 箭楼飞檐瓦顶 + 阵营战旗
        add_box(g_frame, "Arch", (GATE_OPENING_HALF * 2.25, pier_t * 0.96, 0.52), (0, 0, 1.92), mats["wall_dark"])
        add_box(g_frame, "ArchTrim", (GATE_OPENING_HALF * 2.30, pier_t * 1.02, 0.18), (0, 0, 2.22), mats["wall_light"])
        add_box(g_frame, "DoorL", (0.96, 0.26, 1.66), (-0.49, 0.0, 0.83), mats["wood_dark"])
        add_box(g_frame, "DoorR", (0.96, 0.26, 1.66), (0.49, 0.0, 0.83), mats["wood_dark"])
        add_box(g_frame, "Studs", (1.92, 0.34, 0.18), (0, 0.0, 1.15), mats["gold"])
        add_box(g_frame, "Studs2", (1.92, 0.34, 0.15), (0, 0.0, 0.52), mats["gold"])
        add_box(g_frame, "GateHouse", (2.35, 1.12, 0.84), (0, 0, 2.68), mats["plaster"])
        add_pagoda_roof(g_frame, "GateRoof", 2.95, 1.75, 1.05, (0, 0, 3.08), mats["roof_terra"], mats["gold"])
        add_cyl(g_frame, "Pole", 0.055, 1.35, (1.10, -0.35, 3.75), mats["wood_dark"], verts=8)
        add_box(g_frame, "Flag", (0.82, 0.06, 0.50), (1.50, -0.35, 4.10), mats["faction"])
    elif state == "damaged":
        # 半塌城楼 + 歪斜劈裂木门
        add_box(g_frame, "Arch", (GATE_OPENING_HALF * 2.15, pier_t * 0.92, 0.44), (0, 0, 1.82), mats["wall_dark"], rot=(0, 0.07, 0))
        add_box(g_frame, "DoorL", (0.90, 0.24, 1.52), (-0.54, -0.18, 0.76), mats["charred"], rot=(0.14, 0, -0.38))
        add_box(g_frame, "DoorR", (0.90, 0.24, 1.48), (0.56, -0.22, 0.72), mats["wood_dark"], rot=(-0.12, 0, 0.46))
        add_pagoda_roof(g_frame, "GateRoof", 2.45, 1.50, 0.82, (-0.12, 0, 2.15), mats["charred"], mats["gold"])
    else:
        # 攻破缺口：残墩焦木 + 中央敞开可通行通道
        add_box(g_frame, "Rubble1", (0.70, 0.55, 0.30), (-1.10, -0.38, 0.15), mats["wall_dark"], rot=(0.1, 0.2, 0.4))
        add_box(g_frame, "Rubble2", (0.62, 0.50, 0.26), (1.12, 0.30, 0.13), mats["charred"], rot=(-0.15, 0.1, -0.3))
        add_box(g_frame, "BrokenDoor", (0.85, 0.28, 0.14), (-0.48, -0.62, 0.07), mats["charred"], rot=(0, 0, 0.65))

    return root


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    MODELS_DIR.mkdir(parents=True, exist_ok=True)

    # 1. 渲染 4 级完整闭合汉代城池 (1:1 像素对齐)
    for sc, spec in CASTLE_SPECS.items():
        clear_scene()
        img_px = spec["img_px"]
        setup_ortho_camera(img_px, img_px)
        build_closed_castle(sc)
        bpy.ops.wm.save_as_mainfile(filepath=str(MODELS_DIR / f"hd_castle_s{sc}.blend"))
        bpy.context.scene.render.filepath = str(OUT_DIR / f"hd_castle_s{sc}.png")
        bpy.ops.render.render(write_still=True)

    # 2. 渲染与城墙严密吻合的 3 态独立城门 (同 PX_PER_UNIT=24.0, 同 45° 相机, 同斜边倾角)
    for st in ("intact", "damaged", "ruined"):
        clear_scene()
        setup_ortho_camera(GATE_IMG_W, GATE_IMG_H)
        build_aligned_gate(st)
        bpy.ops.wm.save_as_mainfile(filepath=str(MODELS_DIR / f"gate_{st}.blend"))
        bpy.context.scene.render.filepath = str(OUT_DIR / f"gate_{st}.png")
        bpy.ops.render.render(write_still=True)

    print("[Blender HD Closed Castles] Rendered all 4 castle scales + 3 aligned gate states!")


if __name__ == "__main__":
    main()
