# 三國霸業・一統天下（國風水墨高清重製版 v1.0）

基於 **Godot 4.8（GDScript）** 與 **手繪厚塗 / Blender 5.x NPR 預渲染管線** 打造的經典策略即時戰略遊戲《三國霸業》**「一統天下」**完整重製版。

> **100% 倉庫自包含・零外部目錄依賴**：任意電腦 `git clone` 後只需安裝 Godot 4.x，雙擊 `play.bat` 即可直接運行或繼續開發。

---

## 快速啟動

- **Windows 一鍵啟動**：雙擊倉庫根目錄 [play.bat](play.bat)
- **命令行啟動**：
  ```powershell
  godot --path game
  ```
- **Godot 編輯器**：導入 [game/project.godot](game/project.godot) 後按 `F5`

---

## 完整功能清單（M1 ～ M5 全部交付）

### M1：16:9 國風水墨高清美術與地理空間基座
- **手繪 4 級高清閉合漢代城池**（[game/assets/hd/castles/](game/assets/hd/castles/)）：38 座城池按規模 1～4 採用高精度手繪厚塗等距城郭（860px ～ 1100px 寬敞大校場），搭配 [castle_ground.gdshader](game/assets/shaders/castle_ground.gdshader) 無縫融地。
- **分層陸/水 A* 尋路與獨立城門**：[build_nav_grid.py](tools/build_nav_grid.py) 與 [NavSystem.gd](game/scripts/autoload/NavSystem.gd) 驅動 336×536 陸/水/渡口/城牆/152 座寬城門尋路；攻城必先破門，入水自動切換 8 方向高清樓船戰艦。
- **16:9 宣紙雕木卷軸 HUD 與水墨大地圖**：[ink_map_grade.gdshader](game/assets/shaders/ink_map_grade.gdshader)、[selection_ring.gdshader](game/assets/shaders/selection_ring.gdshader)、20 位核心君主與名將 256×256 高清國風立繪。

### M2：燃爽戰鬥、兵種相克、俘虜劫囚與全 24 技能水墨 VFX
- **兵種相克與 5 大陣形加成**：槍克騎、騎克弓/步/策、弓克槍/策、投石車攻城重創、水軍水上加成；橫列/錐形/掩月/雙翼/方石陣即時生效。
- **武將不死、俘虜押解與半路劫囚**：小兵隊戰死即亡；敗陣武將若被敵將生擒將轉為灰階俘虜隨敵押解回城，**押解途中擊潰押解敵將即可當場劫囚救回**，押入敵城後關入地牢。
- **全 24 種武將技與怒殺特寫**（[SkillEffect.gd](game/scripts/world/SkillEffect.gd)）：火龍墨焰、隕石焦痕、紫電狂雷、定向直線武技（一氣斬/氣動波/萬箭齊發）、說服/鼓舞/大喝/迷惑/補血、傷害飄字、鏡頭微震、**半血怒殺技名將立繪特寫橫幅**，以及獨立 BGM/SFX 音量滑條。

### M3：經典操作手感、全國資訊總表、商隊運糧與山寨刷寶
- **6 套古典動態游標**（[CursorManager.gd](game/scripts/ui/CursorManager.gd)）：毛筆/寶劍/火炬/木錘/令旗/八卦依目標自動切換。
- **城內拖曳指派與右鍵出城**：支援按住城內武將頭像拖曳至農業/商業/治安/徵兵槽位、右鍵武將卡秒出城，並接入原版懸停提示。
- **全國城池/武將總表與詳情卡**（[OverviewWindow.gd](game/scripts/ui/OverviewWindow.gd)）：支援多維排序、一鍵跳轉城池、查看武將五維與完整技能解鎖樹。
- **動態商隊、城際運輸車/船與野外山寨**（[MerchantUnit.gd](game/scripts/world/MerchantUnit.gd)、[BanditCamp.gd](game/scripts/world/BanditCamp.gd)）：中立商隊自動通商；玩家與 AI 可派運輸車跨城運金糧（入水自動變運船，途中可被敵軍劫掠）；6 座野外山寨剿滅可爆金糧降兵。

### M4：一統天下 4 大歷史時期、216 史實名將、7 種天災與 4 階段 AI
- **4 時期劇本與 5 檔難度**（[scenarios.json](game/data/scenarios.json)、[MainMenu.gd](game/scripts/MainMenu.gd)）：`189年 群雄討董`、`196年 群雄割據`、`200年 官渡赤壁`、`220年 三國鼎立`，支援極易～極難 5 檔難度。
- **216 史實名將按年登場**：讀取 `history.json` 依遊戲年月日陸續出仕本勢力或現身原野等待說服招攬。
- **7 種天災水墨天氣特效與民變**（[WeatherSystem.gd](game/scripts/ui/WeatherSystem.gd)）：水災/旱災/蝗災/瘟疫/龍捲風/大雪/地震全屏粒子特效與低治安百姓暴動。
- **完整外交（含勸降）與 4 階段戰略 AI**（[FactionAI.gd](game/scripts/ai/FactionAI.gd)）：內政修城、跨城運糧、城周巡防、截殺運輸車、編練投石協攻、停戰/結盟/宣戰/勸降弱小勢力。

### M5：6 槽位完整存讀檔與跨機協作
- **6 槽位獨立存讀檔**：完整持久化時期、日期、難度、38 城內政/地牢、152 城門耐久、全軍部隊、商隊運輸車、外交與已觸發史實事件，主選單與局內系統欄均可隨時讀寫。

---

## 倉庫結構

- `game/`：Godot 4.8 主工程（腳本、場景、Shader、數據 JSON/ZLIB、手繪與高清資產）
- `tools/`：自包含資產與導航工具（`build_nav_grid.py`、`art/key_castle_art.ps1`、`blender/render_hd_ink.py`、`blender/render_hd_castles.py`）
- `docs/PLAN_FULL_PARITY.md`：完整開發計畫書與美術規範
