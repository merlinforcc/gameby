"""
Blender 5.x NPR 国风水墨厚涂 2.5D 高清预渲染管线 (render_hd_ink.py)
=================================================================
升级要点（告别几何积木与 256 色锯齿）：
  - 使用 NPR 国风厚涂着色器（Diffuse BSDF -> ShaderToRGB -> 4阶国风宣纸厚涂 ColorRamp + 边缘暗墨菲涅尔描边）
  - 精细化国风建筑（弧形飞檐屋顶、青砖城墙垛口、包铁木门、四角望楼、破损/着火城门 3 态）
  - 高清 128x128 8方向×4帧 角色/兵种/战船精灵（流线战马、盔甲肩甲、披风、长戟、青龙刀、羽扇、楼船战舰）
  - 输出至 game/assets/hd/sprites/，并保留 .blend 文件到 tools/blender/models_hd/

运行：
  blender --background --python tools/blender/render_hd_ink.py
"""

import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
OUT_DIR = REPO_ROOT / "game" / "assets" / "hd" / "sprites"
MODELS_DIR = REPO_ROOT / "tools" / "blender" / "models_hd"

DIRECTIONS = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]
DIR_ANGLES = [math.radians(i * 45.0) for i in range(8)]


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_ink_npr_material(name: str, base_rgb: tuple, dark_rgb: tuple, hi_rgb: tuple,
                          ink_rim: float = 0.55, is_faction_mask: bool = False):
    """构建国风水墨厚涂 NPR 材质：带 3 阶色带明暗 + 暗墨轮廓菲涅尔边。"""
    mat = bpy.data.materials.new(name=name)
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if is_faction_mask:
        # 阵营换色区保持纯净品红明暗色阶，供 Godot faction_tint.gdshader 无失真替换
        bsdf = nt.nodes.new("ShaderNodeBsdfDiffuse")
        bsdf.inputs["Color"].default_value = (1.0, 0.0, 1.0, 1.0)
        s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.18
        ramp.color_ramp.elements[0].color = (0.45, 0.0, 0.45, 1.0)
        e_mid = ramp.color_ramp.elements.new(0.55)
        e_mid.color = (0.82, 0.0, 0.82, 1.0)
        ramp.color_ramp.elements[1].position = 0.85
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

    # 墨线边缘描边 (Layer Weight -> Facing -> 混入深墨色)
    # 注意：Blender 4.x/5.x ShaderNodeMix(data_type='RGBA') 的 RGBA 插口索引为 inputs[6]/inputs[7] 与 outputs[2]
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.34
    rim_ramp = nt.nodes.new("ShaderNodeValToRGB")
    rim_ramp.color_ramp.elements[0].position = 0.64
    rim_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    rim_ramp.color_ramp.elements[1].position = 0.86
    rim_ramp.color_ramp.elements[1].color = (ink_rim, ink_rim, ink_rim, 1.0)

    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.clamp_factor = True
    mix.inputs[7].default_value = (0.06, 0.05, 0.04, 1.0)  # 浓郁徽墨色 (Color B)

    emit = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(bsdf.outputs["BSDF"], s2rgb.inputs["Shader"])
    nt.links.new(s2rgb.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(lw.outputs["Facing"], rim_ramp.inputs["Fac"])
    nt.links.new(rim_ramp.outputs["Color"], mix.inputs[0])  # Factor
    nt.links.new(ramp.outputs["Color"], mix.inputs[6])      # Color A
    nt.links.new(mix.outputs[2], emit.inputs["Color"])      # Color Result
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    return mat


def get_ink_materials():
    return {
        "faction": make_ink_npr_material("FactionMask", (1, 0, 1), (0.4, 0, 0.4), (1, 0, 1), is_faction_mask=True),
        "brick": make_ink_npr_material("QingZhuan", (0.36, 0.35, 0.32), (0.16, 0.16, 0.15), (0.52, 0.50, 0.45)),
        "brick_dark": make_ink_npr_material("QingZhuanDark", (0.24, 0.24, 0.22), (0.10, 0.10, 0.10), (0.36, 0.35, 0.32)),
        "roof": make_ink_npr_material("LiuLiRoof", (0.44, 0.19, 0.13), (0.19, 0.07, 0.05), (0.62, 0.31, 0.21)),
        "roof_jade": make_ink_npr_material("JadeRoof", (0.17, 0.31, 0.27), (0.07, 0.14, 0.13), (0.28, 0.46, 0.40)),
        "gold": make_ink_npr_material("GildedBronze", (0.76, 0.56, 0.20), (0.38, 0.24, 0.07), (0.94, 0.78, 0.38)),
        "steel": make_ink_npr_material("SteelArmor", (0.46, 0.50, 0.55), (0.19, 0.22, 0.27), (0.72, 0.76, 0.82)),
        "wood": make_ink_npr_material("WarmWood", (0.42, 0.24, 0.12), (0.17, 0.09, 0.04), (0.58, 0.37, 0.20)),
        "wood_dark": make_ink_npr_material("DarkTimber", (0.24, 0.13, 0.07), (0.10, 0.05, 0.02), (0.35, 0.21, 0.12)),
        "plaster": make_ink_npr_material("WhitePlaster", (0.68, 0.63, 0.54), (0.38, 0.34, 0.28), (0.82, 0.78, 0.68)),
        "skin": make_ink_npr_material("Skin", (0.80, 0.61, 0.46), (0.48, 0.32, 0.22), (0.92, 0.76, 0.62), ink_rim=0.32),
        "horse": make_ink_npr_material("WarHorse", (0.38, 0.19, 0.10), (0.15, 0.07, 0.03), (0.55, 0.31, 0.18)),
        "sail": make_ink_npr_material("BoatSail", (0.80, 0.73, 0.58), (0.50, 0.43, 0.32), (0.92, 0.86, 0.74)),
        "charred": make_ink_npr_material("Charred", (0.16, 0.13, 0.11), (0.05, 0.04, 0.04), (0.28, 0.19, 0.12)),
        "shadow": make_ink_npr_material("GroundShadow", (0.08, 0.09, 0.08), (0.06, 0.07, 0.06), (0.10, 0.11, 0.10), ink_rim=0.0),
    }


def setup_iso_scene(res_x: int, res_y: int, ortho_scale: float, target_z: float = 0.8):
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

    cam_data = bpy.data.cameras.new("IsoCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam_obj = bpy.data.objects.new("IsoCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    pitch = math.radians(40.0)
    dist = 14.0
    cam_obj.location = (0.0, -dist * math.cos(pitch), target_z + dist * math.sin(pitch))
    cam_obj.rotation_euler = (Vector((0, 0, target_z)) - cam_obj.location).to_track_quat("-Z", "Y").to_euler()

    sun = bpy.data.lights.new("SunKey", type="SUN")
    sun.energy = 1.65
    sun_o = bpy.data.objects.new("SunKey", sun)
    sun_o.rotation_euler = Euler((math.radians(46), math.radians(18), math.radians(-38)), "XYZ")
    scene.collection.objects.link(sun_o)

    fill = bpy.data.lights.new("SunFill", type="SUN")
    fill.energy = 0.45
    fill_o = bpy.data.objects.new("SunFill", fill)
    fill_o.rotation_euler = Euler((math.radians(60), 0, math.radians(140)), "XYZ")
    scene.collection.objects.link(fill_o)

    if scene.world is None:
        scene.world = bpy.data.worlds.new("InkWorld")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.35, 0.34, 0.30, 1.0)
        bg.inputs["Strength"].default_value = 0.20


def add_mesh_box(parent, name, scale, loc, mat, rot=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.data.materials.append(mat)
    o.parent = parent
    if bevel > 0.0:
        mod = o.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
    return o


def add_mesh_cyl(parent, name, r, d, loc, mat, rot=(0, 0, 0), verts=14):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=d, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(mat)
    o.parent = parent
    return o


def add_mesh_sphere(parent, name, r, loc, mat, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=r, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.data.materials.append(mat)
    o.parent = parent
    return o


def add_curved_pagoda_roof(parent, name, width, depth, height, loc, mat, gold_mat):
    """制作带翘角飞檐与屋脊宝顶的中国古典歇山/攒尖顶。"""
    # 下层宽檐
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=width * 0.82, radius2=width * 0.42, depth=height * 0.52,
                                    location=(loc[0], loc[1], loc[2] + height * 0.25), rotation=(0, 0, math.pi / 4))
    o1 = bpy.context.active_object
    o1.name = name + "_Lower"
    o1.scale = (1.0, depth / max(0.1, width), 1.0)
    o1.data.materials.append(mat)
    o1.parent = parent
    # 上层收尖弧面
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=width * 0.46, radius2=0.06, depth=height * 0.62,
                                    location=(loc[0], loc[1], loc[2] + height * 0.72), rotation=(0, 0, math.pi / 4))
    o2 = bpy.context.active_object
    o2.name = name + "_Upper"
    o2.scale = (1.0, depth / max(0.1, width), 1.0)
    o2.data.materials.append(mat)
    o2.parent = parent
    # 鎏金宝顶
    add_mesh_sphere(parent, name + "_Finial", 0.09, (loc[0], loc[1], loc[2] + height * 1.06), gold_mat)


def build_hd_gate(state: str):
    """渲染独立城门 3 态：intact(完好), damaged(破损), ruined(攻破缺口)"""
    mats = get_ink_materials()
    root = bpy.data.objects.new(f"Gate_{state}", None)
    bpy.context.scene.collection.objects.link(root)

    # 左右夯土青砖门墩
    h_pillar = 1.45 if state != "ruined" else 0.72
    add_mesh_box(root, "PillarL", (0.72, 0.72, h_pillar), (-0.95, 0, h_pillar * 0.5), mats["brick"], bevel=0.04)
    add_mesh_box(root, "PillarR", (0.72, 0.72, h_pillar), (0.95, 0, h_pillar * 0.5), mats["brick"], bevel=0.04)

    if state == "intact":
        # 完整拱门门楼 + 包铁木门 + 飞檐瓦顶 + 战旗
        add_mesh_box(root, "ArchTop", (2.6, 0.68, 0.42), (0, 0, 1.38), mats["brick_dark"], bevel=0.03)
        add_mesh_box(root, "DoorL", (0.56, 0.16, 1.15), (-0.30, -0.08, 0.58), mats["wood_dark"])
        add_mesh_box(root, "DoorR", (0.56, 0.16, 1.15), (0.30, -0.08, 0.58), mats["wood_dark"])
        add_mesh_box(root, "DoorStuds", (1.16, 0.20, 0.12), (0, -0.10, 0.85), mats["gold"])
        add_mesh_box(root, "TowerRoom", (1.65, 0.75, 0.62), (0, 0, 1.86), mats["plaster"])
        add_curved_pagoda_roof(root, "GateRoof", 2.0, 1.25, 0.78, (0, 0, 2.15), mats["roof"], mats["gold"])
        add_mesh_cyl(root, "Pole", 0.035, 0.95, (0.85, -0.25, 2.65), mats["wood_dark"])
        add_mesh_box(root, "Flag", (0.58, 0.04, 0.38), (1.15, -0.25, 2.90), mats["faction"])
    elif state == "damaged":
        # 半塌门楼 + 歪斜木门
        add_mesh_box(root, "ArchTop", (2.4, 0.66, 0.36), (0, 0, 1.30), mats["brick_dark"], rot=(0, 0.06, 0))
        add_mesh_box(root, "DoorL", (0.52, 0.16, 1.05), (-0.34, -0.15, 0.52), mats["charred"], rot=(0.12, 0, -0.35))
        add_mesh_box(root, "DoorR", (0.52, 0.16, 1.00), (0.36, -0.18, 0.48), mats["wood_dark"], rot=(-0.10, 0, 0.48))
        add_curved_pagoda_roof(root, "GateRoof", 1.7, 1.1, 0.60, (-0.1, 0, 1.55), mats["charred"], mats["gold"])
    else:
        # 攻破缺口：残垣断壁 + 散落碎砖焦木，中央敞开通行
        add_mesh_box(root, "Rubble1", (0.55, 0.45, 0.25), (-0.75, -0.35, 0.12), mats["brick_dark"], rot=(0.1, 0.2, 0.4))
        add_mesh_box(root, "Rubble2", (0.48, 0.42, 0.22), (0.80, 0.25, 0.11), mats["charred"], rot=(-0.15, 0.1, -0.3))
        add_mesh_box(root, "BrokenDoor", (0.65, 0.20, 0.10), (-0.42, -0.55, 0.06), mats["charred"], rot=(0, 0, 0.7))

    return root


def build_hd_ship():
    """精致中国古代艨艟/楼船战舰（8方向渲染）。"""
    mats = get_ink_materials()
    root = bpy.data.objects.new("Unit_Ship", None)
    bpy.context.scene.collection.objects.link(root)

    # 船体流线底壳 + 甲板
    add_mesh_sphere(root, "Hull", 0.75, (0, 0, 0.34), mats["wood_dark"], scale=(0.75, 1.65, 0.42))
    add_mesh_box(root, "Deck", (0.90, 1.75, 0.12), (0, 0, 0.56), mats["wood"], bevel=0.03)
    # 船首拍杆与雕饰
    add_mesh_box(root, "Prow", (0.28, 0.45, 0.36), (0, -1.05, 0.65), mats["gold"], rot=(math.radians(-22), 0, 0))
    # 船楼（飞檐顶）
    add_mesh_box(root, "Cabin", (0.66, 0.72, 0.55), (0, 0.22, 0.88), mats["plaster"])
    add_curved_pagoda_roof(root, "CabinRoof", 0.82, 0.88, 0.42, (0, 0.22, 1.14), mats["roof_jade"], mats["gold"])
    # 主桅与风帆 + 阵营大旗
    mast = add_mesh_cyl(root, "Mast", 0.045, 1.85, (0, -0.25, 1.42), mats["wood_dark"])
    sail = add_mesh_box(root, "Sail", (0.98, 0.08, 0.92), (0, -0.32, 1.42), mats["sail"], bevel=0.02)
    add_mesh_box(root, "SailStripe", (0.99, 0.10, 0.24), (0, -0.32, 1.42), mats["faction"])
    flag = add_mesh_box(root, "ShipFlag", (0.52, 0.04, 0.32), (0.26, -0.25, 2.22), mats["faction"])
    return root, [("sail", sail), ("flag", flag)]


def build_hd_unit(archetype: str):
    if archetype == "ship":
        return build_hd_ship()

    mats = get_ink_materials()
    root = bpy.data.objects.new(f"Unit_{archetype}", None)
    bpy.context.scene.collection.objects.link(root)
    anim = []

    if archetype == "catapult":
        add_mesh_box(root, "Frame", (1.15, 1.55, 0.22), (0, 0, 0.26), mats["wood"], bevel=0.03)
        for sx in (-0.62, 0.62):
            for sy in (-0.50, 0.50):
                add_mesh_cyl(root, f"W_{sx}_{sy}", 0.26, 0.14, (sx, sy, 0.26), mats["wood_dark"], rot=(0, math.pi / 2, 0))
        add_mesh_box(root, "PostL", (0.14, 0.22, 0.95), (-0.42, 0.1, 0.72), mats["wood"])
        add_mesh_box(root, "PostR", (0.14, 0.22, 0.95), (0.42, 0.1, 0.72), mats["wood"])
        arm = add_mesh_box(root, "Arm", (0.14, 1.65, 0.14), (0, 0, 0.98), mats["wood_dark"], rot=(math.radians(24), 0, 0))
        add_mesh_sphere(arm, "Rock", 0.24, (0, 0.72, 0.18), mats["brick_dark"])
        add_mesh_box(root, "Flag", (0.04, 0.48, 0.36), (0.52, -0.52, 1.10), mats["faction"])
        anim.append(("arm", arm))
        return root, anim

    z0 = 0.0
    if archetype == "cavalry":
        z0 = 0.80
        # 流线型战马（躯干+胸脯+马鞍+马颈+马头+马尾+四肢）
        add_mesh_sphere(root, "HorseBody", 0.44, (0, 0.05, 0.74), mats["horse"], scale=(0.76, 1.55, 0.82))
        add_mesh_box(root, "SaddleCloth", (0.72, 0.58, 0.28), (0, 0.0, 0.92), mats["faction"], bevel=0.04)
        add_mesh_cyl(root, "HorseNeck", 0.17, 0.62, (0, -0.58, 1.08), mats["horse"], rot=(math.radians(-30), 0, 0))
        add_mesh_sphere(root, "HorseHead", 0.18, (0, -0.84, 1.28), mats["horse"], scale=(0.78, 1.45, 0.88))
        add_mesh_box(root, "HorseArmor", (0.20, 0.34, 0.18), (0, -0.86, 1.33), mats["gold"])
        add_mesh_cyl(root, "HorseTail", 0.07, 0.48, (0, 0.76, 0.66), mats["wood_dark"], rot=(math.radians(28), 0, 0))
        for i, (lx, ly) in enumerate([(-0.20, -0.44), (0.20, -0.44), (-0.20, 0.46), (0.20, 0.46)]):
            leg = add_mesh_cyl(root, f"HLeg{i}", 0.075, 0.64, (lx, ly, 0.32), mats["horse"], verts=8)
            anim.append((f"leg_{i % 2}", leg))

    # 精致国风武将/士兵身体（非积木：圆润胸甲、护肩、战裙、长披风、盔帽）
    body_mat = mats["plaster"] if archetype == "strategist" else mats["steel"]
    add_mesh_cyl(root, "Torso", 0.24, 0.62, (0, 0, z0 + 0.80), body_mat, verts=12)
    add_mesh_cyl(root, "Waist", 0.27, 0.14, (0, 0, z0 + 0.54), mats["gold"], verts=12)
    # 阵营护肩与战袍披风
    add_mesh_sphere(root, "PauldronL", 0.15, (-0.28, 0, z0 + 1.00), mats["faction"], scale=(1.0, 1.1, 0.8))
    add_mesh_sphere(root, "PauldronR", 0.15, (0.28, 0, z0 + 1.00), mats["faction"], scale=(1.0, 1.1, 0.8))
    cape = add_mesh_box(root, "Cape", (0.52, 0.08, 0.78), (0, 0.24, z0 + 0.76), mats["faction"], rot=(math.radians(14), 0, 0), bevel=0.02)
    anim.append(("cape", cape))

    # 头部 + 精致盔帽/冠冕
    add_mesh_sphere(root, "Head", 0.20, (0, 0, z0 + 1.32), mats["skin"])
    if archetype == "strategist":
        add_mesh_cyl(root, "GuanHat", 0.15, 0.26, (0, 0, z0 + 1.54), mats["charred"], verts=8)
        add_mesh_box(root, "HatBand", (0.28, 0.28, 0.05), (0, 0, z0 + 1.46), mats["gold"])
    else:
        add_mesh_sphere(root, "HelmetDome", 0.23, (0, 0, z0 + 1.44), mats["steel"], scale=(1.0, 1.05, 0.82))
        add_mesh_cyl(root, "HelmCrown", 0.06, 0.14, (0, 0, z0 + 1.62), mats["gold"], verts=8)
        add_mesh_cyl(root, "HelmPlume", 0.045, 0.36, (0, 0.12, z0 + 1.72), mats["faction"], rot=(math.radians(40), 0, 0))

    if archetype != "cavalry":
        l0 = add_mesh_cyl(root, "LegL", 0.09, 0.50, (-0.13, 0, 0.26), mats["wood_dark"], verts=8)
        l1 = add_mesh_cyl(root, "LegR", 0.09, 0.50, (0.13, 0, 0.26), mats["wood_dark"], verts=8)
        anim.append(("leg_0", l0))
        anim.append(("leg_1", l1))

    # 武器枢轴
    wp = bpy.data.objects.new("WeaponPivot", None)
    wp.location = (0.36, -0.05, z0 + 0.88)
    wp.parent = root
    bpy.context.scene.collection.objects.link(wp)
    anim.append(("weapon", wp))

    if archetype == "infantry":
        add_mesh_box(wp, "DaoBlade", (0.06, 0.15, 0.88), (0, -0.18, 0.32), mats["steel"], rot=(math.radians(-18), 0, 0), bevel=0.01)
        add_mesh_box(root, "Shield", (0.10, 0.52, 0.62), (-0.36, -0.14, z0 + 0.78), mats["gold"], bevel=0.02)
        add_mesh_box(root, "ShieldFace", (0.12, 0.38, 0.46), (-0.37, -0.14, z0 + 0.78), mats["faction"])
    elif archetype == "spearman":
        add_mesh_cyl(wp, "SpearShaft", 0.036, 2.05, (0, -0.24, 0.48), mats["wood"], rot=(math.radians(-26), 0, 0))
        add_mesh_cyl(wp, "SpearTassel", 0.06, 0.16, (0, -0.62, 1.24), mats["faction"], rot=(math.radians(-26), 0, 0))
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.09, radius2=0.01, depth=0.38, location=(0, -0.74, 1.46), rotation=(math.radians(-26), 0, 0))
        tip = bpy.context.active_object
        tip.data.materials.append(mats["steel"])
        tip.parent = wp
    elif archetype == "cavalry":
        # 青龙偃月刀/长戟一体对齐在杆尖
        shaft = add_mesh_cyl(wp, "HalberdShaft", 0.04, 2.15, (0, -0.22, 0.48), mats["wood_dark"], rot=(math.radians(-24), 0, 0))
        add_mesh_box(shaft, "HalberdBlade", (0.05, 0.24, 0.48), (0, -0.06, 1.15), mats["steel"], bevel=0.01)
        add_mesh_box(shaft, "HalberdTassel", (0.07, 0.14, 0.20), (0, 0.08, 0.88), mats["faction"])
    elif archetype == "archer":
        add_mesh_box(wp, "BowUpper", (0.06, 0.10, 0.52), (-0.12, -0.34, 0.22), mats["wood"], rot=(math.radians(-22), 0, 0))
        add_mesh_box(wp, "BowLower", (0.06, 0.10, 0.52), (-0.12, -0.34, -0.22), mats["wood"], rot=(math.radians(22), 0, 0))
        add_mesh_cyl(root, "Quiver", 0.09, 0.48, (0.06, 0.24, z0 + 0.90), mats["wood_dark"], rot=(0, math.radians(15), 0))
    elif archetype == "strategist":
        add_mesh_sphere(wp, "FeatherFan", 0.24, (0, -0.26, 0.12), mats["plaster"], scale=(0.25, 1.0, 1.25))

    return root, anim


def apply_pose(anim, fidx: int):
    phase = (fidx / 4.0) * math.tau
    s = math.sin(phase)
    for kind, obj in anim:
        if kind == "leg_0":
            obj.rotation_euler = Euler((s * 0.42, 0, 0), "XYZ")
        elif kind == "leg_1":
            obj.rotation_euler = Euler((-s * 0.42, 0, 0), "XYZ")
        elif kind == "weapon":
            obj.rotation_euler = Euler((s * 0.30, 0, 0), "XYZ")
        elif kind == "cape":
            obj.rotation_euler = Euler((math.radians(14) + abs(s) * 0.14, 0, 0), "XYZ")
        elif kind == "arm":
            obj.rotation_euler = Euler((math.radians(24) + s * 0.35, 0, 0), "XYZ")
        elif kind == "sail":
            obj.scale = (0.98, 0.08 + abs(s) * 0.04, 0.92)
        elif kind == "flag":
            obj.rotation_euler = Euler((0, 0, s * 0.18), "XYZ")


def stitch_grid(frame_paths, cols, rows, cw, ch, out_path: Path):
    sw, sh = cols * cw, rows * ch
    sheet = bpy.data.images.new("HDSheet", width=sw, height=sh, alpha=True)
    pixels = [0.0] * (sw * sh * 4)
    for idx, fp in enumerate(frame_paths):
        r, c = idx // cols, idx % cols
        dy0 = (rows - 1 - r) * ch
        dx0 = c * cw
        img = bpy.data.images.load(str(fp))
        src = list(img.pixels[:])
        for y in range(ch):
            sr = y * cw * 4
            dr = ((dy0 + y) * sw + dx0) * 4
            pixels[dr : dr + cw * 4] = src[sr : sr + cw * 4]
        bpy.data.images.remove(img)
    sheet.pixels = pixels
    sheet.filepath_raw = str(out_path)
    sheet.file_format = "PNG"
    sheet.save()
    bpy.data.images.remove(sheet)


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    MODELS_DIR.mkdir(parents=True, exist_ok=True)
    tmp = OUT_DIR / "_tmp"
    tmp.mkdir(parents=True, exist_ok=True)

    # 1. 渲染独立城门 3 态 (160x140 高清)
    for st in ("intact", "damaged", "ruined"):
        clear_scene()
        setup_iso_scene(160, 140, ortho_scale=3.9, target_z=1.05)
        root = build_hd_gate(st)
        root.rotation_euler = Euler((0, 0, math.radians(-28)), "XYZ")
        bpy.ops.wm.save_as_mainfile(filepath=str(MODELS_DIR / f"gate_{st}.blend"))
        bpy.context.scene.render.filepath = str(OUT_DIR / f"gate_{st}.png")
        bpy.ops.render.render(write_still=True)

    # 2. 渲染高清 128x128 8方向战船 (用于入水自动换船！) + 6大精雕兵种
    for arch in ("ship", "cavalry", "infantry", "spearman", "archer", "strategist", "catapult"):
        clear_scene()
        sz = 128
        ortho = 3.5 if arch in ("cavalry", "catapult", "ship") else 2.8
        setup_iso_scene(sz, sz, ortho_scale=ortho, target_z=0.95)
        root, anim = build_hd_unit(arch)
        bpy.ops.wm.save_as_mainfile(filepath=str(MODELS_DIR / f"hd_unit_{arch}.blend"))
        frames = []
        for d_idx, ang in enumerate(DIR_ANGLES):
            root.rotation_euler = Euler((0, 0, ang), "XYZ")
            for f_idx in range(4):
                apply_pose(anim, f_idx)
                fp = tmp / f"{arch}_{d_idx}_{f_idx}.png"
                bpy.context.scene.render.filepath = str(fp)
                bpy.ops.render.render(write_still=True)
                frames.append(fp)
        stitch_grid(frames, 4, 8, sz, sz, OUT_DIR / f"hd_unit_{arch}.png")
        for fp in frames:
            fp.unlink(missing_ok=True)

    try:
        tmp.rmdir()
    except OSError:
        pass
    print("[Blender HD Ink NPR] Completed all gates & HD 128px units/ships!")


if __name__ == "__main__":
    main()
