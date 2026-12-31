# Blender 2.5D 预渲染精灵管线指南

本项目采用 **Blender 建模 + 正交多角度批量渲染 -> 2D SpriteSheet** 的经典 2.5D RTS 美术管线，与《三国霸业》《帝国时代2》等作品的画面质感保持一致。

## 一键生成全部 2.5D 预渲染精灵

安装 Blender 3.6 或 4.x 后，在 `j:\codex-sgby` 目录运行：

```powershell
blender --background --python tools\blender\render_spritesheet.py -- --out game\assets\sprites
```

如果 `blender` 不在系统 PATH 中，可以直接指定可执行文件路径，例如：
```powershell
"C:\Program Files\Blender Foundation\Blender 4.2\blender.exe" --background --python tools\blender\render_spritesheet.py -- --out game\assets\sprites
```

## 生成物说明

1. **精灵图输出目录**（`game\assets\sprites\`）：
   - `unit_infantry.png` / `unit_spearman.png` / `unit_cavalry.png` / `unit_archer.png` / `unit_strategist.png` / `unit_catapult.png`
     - 规格：`256 × 512`（8 行方向 × 4 列动画帧，每帧 `64 × 64`）
     - 行顺序：`S, SW, W, NW, N, NE, E, SE`
   - `castle_scale_0.png` ~ `castle_scale_4.png`
     - 规格：`192 × 160`，覆盖山寨到巨城 5 档规模
2. **可编辑 `.blend` 源文件**（`tools\blender\models\`）：
   - 每次自动生成都会同时保存对应的 `.blend` 文件，你可以直接在 Blender 界面打开精修盔甲、屋檐、贴图、骨骼动画，再渲染覆盖到 `game\assets\sprites\`。

## 阵营动态换色规范（Faction Mask）

- 所有需要随势力变色的部位（旗帜、披风、战袍、马鞍），在 Blender 中统一赋给纯品红色材质 `FactionMask (#FF00FF)`（低高光、无色相污染）。
- Godot 中的 `game\assets\shaders\faction_tint.gdshader` 会在运行时识别品红像素，并根据明暗度保留 3D 光影质感，实时替换为魏/蜀/吴/袁/吕/马等势力主色！
