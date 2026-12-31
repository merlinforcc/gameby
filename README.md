# 三国霸业 1:1 对标重制与魔改工程 (`gameby`)

基于 **Godot 4.x (GDScript)** 与 **Blender 2.5D 预渲染管线** 开发的经典《三国霸业》1:1 对标重制项目。
本项目仓库已完整收纳游戏工程、结构化配置数据、已提取的原版资产、Blender 3D 预渲染脚本及完整开发计划书，支持多台电脑 `git clone` 后开箱即用与并发开发。

---

## 核心文档

- **完整 1:1 对标开发计划书（M1 ~ M6 里程碑）**：[docs/PLAN_FULL_PARITY.md](docs/PLAN_FULL_PARITY.md)
- **初期 MVP 设计参考**：[docs/GDD_MVP.md](docs/GDD_MVP.md)
- **Blender 2.5D 预渲染管线指南**：[tools/blender/README_BLENDER.md](tools/blender/README_BLENDER.md)

---

## 仓库目录结构

```text
gameby/
├── README.md                              # 项目说明与多机开发指南
├── play.bat                               # Windows 一键启动脚本（自动定位本机 Godot 4）
├── docs/
│   ├── PLAN_FULL_PARITY.md                # 《三国霸业》1:1 完整对标开发计划书（10大模块 + M1~M6）
│   └── GDD_MVP.md                         # 早期原型设计文档
├── tools/
│   ├── extract_sgby_data.py               # 原版 Big5 数据表解析工具 -> game/data/*.json
│   ├── extract_sgby_assets.py             # 原版二进制资产全量提取器（地图/人物/头像/UI/FLC/WAV）
│   ├── generate_placeholder_sprites.py    # 零依赖 2.5D 占位精灵生成器
│   └── blender/
│       ├── render_spritesheet.py          # Blender 自动化建模 + 8方向 2.5D 预渲染脚本
│       ├── models/                        # 可在 Blender 中直接精修的 .blend 源文件
│       └── README_BLENDER.md
└── game/                                  # Godot 4.x 主工程（可直接导入打开）
    ├── project.godot
    ├── data/                              # UTF-8 结构化游戏数据（城池/武将/兵种/技能/历史/剧本/公式）
    ├── assets/
    │   ├── sgby/                          # 已提取的原版美术、6720x10720 大地图分块、头像、FLC、WAV
    │   ├── sprites/                       # Blender 3D 预渲染 2.5D 精灵（供后续高清升级替换）
    │   └── shaders/                       # 实时阵营换色着色器 faction_tint.gdshader
    ├── scenes/                            # Godot 场景文件（MainMenu / WorldMap / Castle / ArmyUnit / HUD）
    └── scripts/                           # GDScript 全部逻辑源码
```

---

## 新电脑快速上手（多机协作）

### 1. 克隆仓库
```powershell
git clone https://github.com/merlinforcc/gameby.git
cd gameby
```

### 2. 安装 Godot 4（推荐 4.3+ / 4.8）
```powershell
winget install --id GodotEngine.GodotEngine --exact
```

### 3. 一键启动试玩或编辑器开发
- **直接启动游戏**：双击根目录 `play.bat`（或在终端运行 `godot --path game`）。
- **在 Godot 编辑器打开**：打开 Godot 项目管理器 → 导入 `game/project.godot`。
  > 首次打开时 Godot 会自动在本地生成 `game/.godot/` 导入缓存（已写入 `.gitignore`，不要提交）。

### 4. 如需重新从原版目录提取数据或资产（可选）
若本机拥有原版《三国霸业》目录，可通过环境变量 `SGBY_DIR` 指定路径后重跑提取脚本：
```powershell
$env:SGBY_DIR="j:\sgby"
py -3 tools/extract_sgby_data.py
py -3 tools/extract_sgby_assets.py
```

### 5. 多机并发开发建议
- 严格遵循 `docs/PLAN_FULL_PARITY.md` 中的里程碑与模块边界拆分任务，不同电脑尽量在不同功能分支（如 `feat/m1-pathfinding`、`feat/m2-skills-audio`）上并行开发，避免同时修改同一 `.tscn` 场景文件。
- 每次提交前先 `git pull --rebase`，并运行无头检查确保零脚本解析错误：
  ```powershell
  godot_console --headless --path game --quit-after 60
  ```
