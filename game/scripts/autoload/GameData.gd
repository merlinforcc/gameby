extends Node
## 游戏数据中心：加载仓库内置 JSON 数据、国风高清厚涂立绘、Blender 128px NPR 高清精灵与传统中国色势力色板

var config: Dictionary = {}
var castles_by_id: Dictionary = {}
var generals_by_id: Dictionary = {}
var soldiers_by_id: Dictionary = {}
var magics_by_id: Dictionary = {}
var magics_by_key: Dictionary = {}
var factions_by_id: Dictionary = {}
var scenarios: Array = []
var history_events: Array = []
var help_messages: Dictionary = {}
var balance_tables: Dictionary = {}

var map_meta: Dictionary = {}
var units_index: Dictionary = {}
var skills_index: Dictionary = {}
var castle_art: Dictionary = {}
var ui_font: Font = null

var _head_cache: Dictionary = {}
var _unit_tex_cache: Dictionary = {}
var _hd_unit_cache: Dictionary = {}
var _castle_tex_cache: Dictionary = {}
var _icon_cache: Dictionary = {}

# 地图世界像素尺寸：与 nav_grid.zlib (336x536 * 20) 和 map_chunks 完全对齐
const WORLD_WIDTH := 6720.0
const WORLD_HEIGHT := 10720.0
const TILE_STEP_X := 20.0
const TILE_STEP_Y := 10.0

# 传统中国色势力主色调（沉稳雅致，无荧光刺眼感）
const FACTION_PALETTE_CN := {
	0: Color(0.54, 0.53, 0.49),  # 中立・淡墨灰
	1: Color(0.18, 0.58, 0.36),  # 劉備・松柏翠
	2: Color(0.18, 0.39, 0.68),  # 曹操・玄青藍
	3: Color(0.76, 0.22, 0.18),  # 孫權・朱砂紅
	4: Color(0.82, 0.62, 0.18),  # 袁紹・鎏金黃
	5: Color(0.54, 0.24, 0.62),  # 呂布・絳紫
	6: Color(0.17, 0.56, 0.52),  # 劉表・竹青
	7: Color(0.80, 0.44, 0.18),  # 馬騰・琥珀橙
	8: Color(0.36, 0.14, 0.18),  # 董卓・玄絳紫黑
}

# 势力帅旗单字徽记
const FACTION_BANNER_CHAR := {
	0: "野", 1: "劉", 2: "曹", 3: "孫", 4: "袁", 5: "呂", 6: "表", 7: "馬", 8: "董",
}

const SKILL_KEY_TO_MAGIC_ID := {
	"fire_1": 0, "fire_2": 1, "fire_3": 2,
	"rock_1": 3, "rock_2": 4, "rock_3": 5,
	"thunder_1": 6, "thunder_2": 7, "thunder_3": 8,
	"slash_1": 9, "slash_2": 10, "slash_3": 11,
	"spear_1": 12, "spear_2": 13, "spear_3": 14,
	"arrow_1": 15, "arrow_2": 16, "arrow_3": 17,
	"persuade": 18, "inspire": 19, "shout": 20, "confuse": 21, "ultimate": 22,
}

const SOLDIER_PROMOTE := {
	0: 1, 1: 2, 3: 4, 4: 5, 6: 7, 7: 8, 9: 10, 10: 11, 12: 13, 13: 14, 15: 16, 16: 17,
	42: 57, 43: 58, 44: 59, 45: 60, 46: 61, 47: 62, 48: 63, 49: 64, 50: 65, 51: 66, 52: 67,
}


func _ready() -> void:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Microsoft JhengHei", "Microsoft YaHei", "KaiTi", "SimHei", "Noto Sans CJK TC"])
	sf.antialiasing = TextServer.FONT_ANTIALIASING_LCD
	ui_font = sf
	load_all()


func _load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func load_all() -> void:
	var ca: Variant = _load_json("res://data/castle_art.json")
	if ca is Dictionary: castle_art = ca

	var cfg: Variant = _load_json("res://data/config.json")
	if cfg is Dictionary: config = cfg

	castles_by_id.clear()
	var c_list: Variant = _load_json("res://data/castles.json")
	if c_list is Array:
		for item in c_list: castles_by_id[int(item["id"])] = item

	soldiers_by_id.clear()
	var s_list: Variant = _load_json("res://data/soldiers.json")
	if s_list is Array:
		for item in s_list: soldiers_by_id[int(item["id"])] = item

	magics_by_id.clear()
	magics_by_key.clear()
	var m_list: Variant = _load_json("res://data/magics.json")
	if m_list is Array:
		for item in m_list: magics_by_id[int(item["id"])] = item
	for key in SKILL_KEY_TO_MAGIC_ID.keys():
		var mid: int = SKILL_KEY_TO_MAGIC_ID[key]
		if magics_by_id.has(mid): magics_by_key[key] = magics_by_id[mid]

	generals_by_id.clear()
	var g_list: Variant = _load_json("res://data/generals.json")
	if g_list is Array:
		for item in g_list: generals_by_id[int(item["id"])] = item

	factions_by_id.clear()
	scenarios.clear()
	var sc_data: Variant = _load_json("res://data/scenarios.json")
	if sc_data is Dictionary:
		for f in sc_data.get("factions", []): factions_by_id[int(f["id"])] = f
		scenarios = sc_data.get("scenarios", [])

	help_messages.clear()
	var h_list: Variant = _load_json("res://data/help_messages.json")
	if h_list is Array:
		for item in h_list: help_messages[str(item.get("key", ""))] = str(item.get("desc", ""))

	var bt: Variant = _load_json("res://data/balance_tables.json")
	if bt is Dictionary: balance_tables = bt

	history_events.clear()
	var hist: Variant = _load_json("res://data/history.json")
	if hist is Array: history_events = hist

	var mm: Variant = _load_json("res://assets/sgby/map_meta.json")
	if mm is Dictionary: map_meta = mm
	var ui: Variant = _load_json("res://assets/sgby/units/units_index.json")
	if ui is Dictionary: units_index = ui
	var si: Variant = _load_json("res://assets/sgby/skills/skills_index.json")
	if si is Dictionary: skills_index = si


func castle_coords_to_world(map_x: int, map_y: int) -> Vector2:
	return Vector2(float(map_x) * TILE_STEP_X + 10.0, float(map_y) * TILE_STEP_Y + 5.0)


func get_castle_scale_cfg(scale: int) -> Dictionary:
	var scales: Array = config.get("castle_scales", [])
	var clamped := clampi(scale, 0, max(0, scales.size() - 1))
	if scales.is_empty():
		return {"castle_hp": 1000, "gate_hp": 160, "dev_max": 120, "commerce_max": 120, "order_max": 100, "pop_max": 2000, "pop_min": 1000, "reserve_max": 500}
	return scales[clamped]


func get_faction_color(faction_id: int) -> Color:
	if FACTION_PALETTE_CN.has(faction_id):
		return FACTION_PALETTE_CN[faction_id]
	var f: Dictionary = factions_by_id.get(faction_id, {})
	return Color.from_string(str(f.get("color", "#8E939B")), Color(0.55, 0.58, 0.61))


func get_faction_name(faction_id: int) -> String:
	var f: Dictionary = factions_by_id.get(faction_id, {})
	return str(f.get("name", "在野"))


func get_faction_banner_char(faction_id: int) -> String:
	return str(FACTION_BANNER_CHAR.get(faction_id, "漢"))


func get_soldier(soldier_id: int) -> Dictionary:
	if soldiers_by_id.has(soldier_id):
		return soldiers_by_id[soldier_id]
	return soldiers_by_id.get(0, {
		"id": 0, "name": "輕步兵", "archetype": "infantry",
		"attack": 6, "defense": 1, "speed": 1, "range_max": 1, "attack_interval": 1, "vision": 1
	})


func get_head_texture(portrait_id: int) -> Texture2D:
	if _head_cache.has(portrait_id):
		return _head_cache[portrait_id]
	# 优先加载国风厚涂高清立绘 (game/assets/hd/portraits/head_XXX.png)
	var hd_path := "res://assets/hd/portraits/head_%03d.png" % portrait_id
	var tex: Texture2D = null
	if ResourceLoader.exists(hd_path):
		tex = load(hd_path)
	else:
		var path := "res://assets/sgby/heads/head_%03d.png" % clampi(portrait_id, 0, 412)
		if not ResourceLoader.exists(path):
			path = "res://assets/sgby/heads/head_001.png"
		tex = load(path) if ResourceLoader.exists(path) else null
	_head_cache[portrait_id] = tex
	return tex


func get_castle_tier_cfg(scale_level: int) -> Dictionary:
	var tiers: Dictionary = castle_art.get("tiers", {})
	var key := str(clampi(scale_level, 1, 4))
	if tiers.has(key):
		return tiers[key]
	return {}


func get_castle_texture(scale_level: int) -> Texture2D:
	var tier := clampi(scale_level, 1, 4)
	if _castle_tex_cache.has(tier):
		return _castle_tex_cache[tier]
	var cfg := get_castle_tier_cfg(tier)
	var path := str(cfg.get("texture", "res://assets/hd/castles/castle_tier%d.png" % tier))
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_castle_tex_cache[tier] = tex
	return tex


func get_hd_unit_texture(archetype: String) -> Texture2D:
	var key := archetype
	if key == "ship": key = "warship"
	elif key == "navy": key = "spearman"
	if key not in ["warship", "barge", "cavalry", "infantry", "spearman", "archer", "strategist", "catapult"]:
		key = "infantry"
	if _hd_unit_cache.has(key):
		return _hd_unit_cache[key]
	var path := "res://assets/hd/units/unit_%s.png" % key
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_hd_unit_cache[key] = tex
	return tex


func get_unit_texture(soldier_id: int) -> Texture2D:
	var key := str(soldier_id)
	var path := str(units_index.get(key, ""))
	if path == "" or not ResourceLoader.exists(path):
		path = "res://assets/sgby/units/soldier_00.png"
	if _unit_tex_cache.has(path):
		return _unit_tex_cache[path]
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_unit_tex_cache[path] = tex
	return tex


func get_icon_texture(icon_id: int) -> Texture2D:
	if _icon_cache.has(icon_id):
		return _icon_cache[icon_id]
	var path := "res://assets/sgby/ui/icons/icon_%02d.png" % clampi(icon_id, 0, 81)
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_icon_cache[icon_id] = tex
	return tex


func get_general_unlocked_magics(general_data: Dictionary, level: int) -> Array:
	var result: Array = []
	var skills: Dictionary = general_data.get("skills", {})
	for key in skills.keys():
		var unlock_lv: int = int(skills[key])
		if unlock_lv > 0 and unlock_lv <= level and magics_by_key.has(key):
			var m_copy: Dictionary = magics_by_key[key].duplicate()
			m_copy["skill_key"] = key
			result.append(m_copy)
	result.sort_custom(func(a, b): return int(a["damage"]) > int(b["damage"]))
	if result.size() > 6:
		result.resize(6)
	return result
