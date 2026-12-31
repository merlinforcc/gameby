# 三国霸业「一统天下」国风水墨高清重制工程 (`gameby`)

基于 **Godot 4.x (GDScript)** 与 **Blender NPR 2.5D 预渲染管线** 开发的经典《三国霸业》「一统天下」1:1 玩法对标 × 国风水墨厚涂 16:9 高清重制项目。
**本仓库 100% 自包含、零外部目录依赖**——所有代码、配置数据、美术精灵、地图区块、头像、UI、技能特效、WAV 音效、Blender `.blend` 源文件及开发计划书均已内置在仓库中，任何电脑 `git clone` 后安装 Godot 4 即可直接运行与并发开发。

---

## 核心文档

- **完整 1:1 对标开发计划书（M1 ~ M5 里程碑）**：[docs/PLAN_FULL_PARITY.md](docs/PLAN_FULL_PARITY.md)
- **初期 MVP 设计参考**：[docs/GDD_MVP.md](docs/GDD_MVP.md)
- **Blender 2.5D 预渲染管线指南**：[tools/blender/README_BLENDER.md](tools/blender/README_BLENDER.md)

---

## 仓库目录结构

```text
gameby/
├── README.md                              # 项目说明与多机并发开发指南
├── play.bat                               # Windows 通用一键启动脚本（自动定位本机 Godot 4）
├── docs/
│   ├── PLAN_FULL_PARITY.md                # 《三国霸业》1:1 完整对标开发计划书（完全自包含版）
│   └── GDD_MVP.md                         # 早期原型设计参考
├── tools/
│   ├── generate_placeholder_sprites.py    # 零依赖 2.5D 占位精灵生成器
│   └── blender/
│       ├── render_spritesheet.py          # Blender 自动化建模 + 8方向 2.5D 预渲染脚本
│       ├── models/                        # 可在 Blender 中直接精修的 .blend 源文件
│       └── README_BLENDER.md
└── game/                                  # Godot 4.x 主工程（100% 自包含）
    ├── project.godot
    ├── data/                              # UTF-8 游戏配置表与地图网格（城池/武将/兵种/技能/历史/通行网格/城门/帮助/平衡表）
    ├── assets/
    │   ├── sgby/                          # 内置游戏美术：6720x10720 大地图分块、413 武将头像、63 套兵种动画、UI、技能特效、WAV 音效
    │   ├── sprites/                       # Blender 3D 预渲染 2.5D 精灵（供后续高清升级替换）
    │   └── shaders/                       # 实时阵营换色着色器 faction_tint.gdshader
    ├── scenes/                            # Godot 场景文件（MainMenu / WorldMap / Castle / ArmyUnit / HUD）
    └── scripts/                           # GDScript 全部逻辑源码
```

---

## 新电脑快速上手（零外部依赖）

### 1. 克隆仓库
```powershell
git clone https://github.com/merlinforcc/gameby.git
cd gameby
```

### 2. 安装 Godot 4（推荐 4.3+ / 4.8）
```powershell
winget install --id GodotEngine.GodotEngine --exact
```

### 3. 启动运行或打开编辑器
- **一键运行游戏**：双击根目录 `play.bat`（或在终端执行 `godot --path game`）。
- **打开编辑器开发**：在 Godot 项目管理器中点击导入，选择 `game/project.godot`。
  > 首次打开时 Godot 会自动在本地生成 `game/.godot/` 导入缓存（已写入 `.gitignore`，不要提交）。

### 4. 多机并发开发规范
- 按 [docs/PLAN_FULL_PARITY.md](docs/PLAN_FULL_PARITY.md) 的 M1 ~ M5 里程碑与模块边界拆分任务，不同电脑在独立功能分支（如 `feat/m1-pathfinding`、`feat/m2-combat-skills`）开发后合并回 `main`。
- 严禁引入任何本机绝对路径或仓库外的资源目录依赖；所有新增配置与资源统一归档于 `game/data/`、`game/assets/` 或 `tools/blender/`。
- 每次提交前建议运行无头脚本检查确保零编译错误：
  ```powershell
  godot_console --headless --path game --quit-after 60
  ```
