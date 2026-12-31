extends Control
## 原版《三国霸业》主菜单 (mainmenu.png) 与 一统天下选势力界面 (bigmap01.png)

var _page_main: Control
var _page_select: Control
var _selected_faction: int = 1
var _selected_difficulty: int = 1
var _selected_scenario: String = "all_china_38"

var _faction_buttons: Dictionary = {}
var _diff_buttons: Array = []
var _info_label: Label
var _leader_portrait: TextureRect


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if GameData.ui_font != null:
		var th := Theme.new()
		th.default_font = GameData.ui_font
		th.default_font_size = 13
		theme = th
	AudioManager.play_bgm("bgm_menu")
	_build_main_page()
	_build_select_page()
	_page_main.visible = true
	_page_select.visible = false


func _make_transparent_hotspot(rect: Rect2) -> Button:
	var b := Button.new()
	b.position = rect.position
	b.size = rect.size
	var empty := StyleBoxEmpty.new()
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1.0, 0.88, 0.35, 0.16)
	hover.border_color = Color(1.0, 0.88, 0.35, 0.85)
	hover.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", empty)
	return b


func _build_main_page() -> void:
	_page_main = Control.new()
	_page_main.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_page_main)

	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.texture = load("res://assets/sgby/menus/mainmenu.png")
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	_page_main.add_child(bg)

	# 精准对齐原版 mainmenu.bmp 四个菜单按钮区域 (800x600)
	var btn_single := _make_transparent_hotspot(Rect2(271, 174, 258, 44))
	btn_single.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_page_main.visible = false
		_page_select.visible = true
		_refresh_select_info()
	)
	_page_main.add_child(btn_single)

	var btn_load := _make_transparent_hotspot(Rect2(271, 294, 258, 44))
	btn_load.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		if GameState.has_save_file():
			GameState.pending_load_save = true
			get_tree().change_scene_to_file("res://scenes/world/WorldMap.tscn")
	)
	_page_main.add_child(btn_load)

	var btn_about := _make_transparent_hotspot(Rect2(271, 354, 258, 44))
	btn_about.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		# 直接快速进入默认刘备一统天下
		GameState.player_faction_id = 1
		GameState.difficulty = 1
		GameState.current_scenario_id = "all_china_38"
		GameState.pending_load_save = false
		get_tree().change_scene_to_file("res://scenes/world/WorldMap.tscn")
	)
	_page_main.add_child(btn_about)

	var btn_quit := _make_transparent_hotspot(Rect2(271, 414, 258, 44))
	btn_quit.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		get_tree().quit()
	)
	_page_main.add_child(btn_quit)

	var tip := Label.new()
	tip.text = "點擊【單人模式】進入一統天下選勢力（已1:1載入原版地圖、武將頭像、兵種動畫、技能特效與音效）"
	tip.position = Vector2(96, 566)
	tip.add_theme_color_override("font_color", Color(1.0, 0.92, 0.65))
	tip.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	tip.add_theme_constant_override("outline_size", 3)
	_page_main.add_child(tip)


func _build_select_page() -> void:
	_page_select = Control.new()
	_page_select.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_page_select)

	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.texture = load("res://assets/sgby/menus/bigmap01.png")
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	_page_select.add_child(bg)

	# 左侧原版金色卷轴区域 (28, 315, 92x202) 列出可扮演的 7 大势力
	var vbox := VBoxContainer.new()
	vbox.position = Vector2(30, 314)
	vbox.size = Vector2(90, 204)
	vbox.add_theme_constant_override("separation", 3)
	_page_select.add_child(vbox)

	for fid in [1, 2, 3, 4, 5, 6, 7]:
		var b := Button.new()
		b.text = GameData.get_faction_name(fid)
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 12)
		var f_id: int = fid
		b.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_selected_faction = f_id
			_refresh_select_info()
		)
		vbox.add_child(b)
		_faction_buttons[fid] = b

	# 顶部君主头像与势力简介小浮窗
	var info_panel := PanelContainer.new()
	info_panel.position = Vector2(20, 128)
	info_panel.size = Vector2(126, 174)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.10, 0.08, 0.06, 0.88)
	st.border_color = Color(0.86, 0.72, 0.34, 0.95)
	st.set_border_width_all(2)
	st.set_content_margin_all(6)
	info_panel.add_theme_stylebox_override("panel", st)
	_page_select.add_child(info_panel)

	var iv := VBoxContainer.new()
	info_panel.add_child(iv)
	_leader_portrait = TextureRect.new()
	_leader_portrait.custom_minimum_size = Vector2(88, 96)
	_leader_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	iv.add_child(_leader_portrait)

	_info_label = Label.new()
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_info_label.add_theme_font_size_override("font_size", 11)
	_info_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76))
	iv.add_child(_info_label)

	# 精准对齐底部原版 难易度 [易][中][难] (126..288, y=557..584)
	var diff_xs := [128, 182, 236]
	for i in range(3):
		var db := _make_transparent_hotspot(Rect2(diff_xs[i], 556, 52, 28))
		db.toggle_mode = true
		var idx: int = i
		db.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_selected_difficulty = idx
			_refresh_select_info()
		)
		_page_select.add_child(db)
		_diff_buttons.append(db)

	# 精准对齐底部原版 [取消] (440, 548, 108x36) 与 [確定] (552, 548, 108x36)
	var btn_cancel := _make_transparent_hotspot(Rect2(440, 546, 108, 38))
	btn_cancel.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_page_select.visible = false
		_page_main.visible = true
	)
	_page_select.add_child(btn_cancel)

	var btn_ok := _make_transparent_hotspot(Rect2(552, 546, 108, 38))
	btn_ok.pressed.connect(func():
		AudioManager.play_sfx("battle_start")
		GameState.player_faction_id = _selected_faction
		GameState.difficulty = _selected_difficulty
		GameState.current_scenario_id = _selected_scenario
		GameState.pending_load_save = false
		get_tree().change_scene_to_file("res://scenes/world/WorldMap.tscn")
	)
	_page_select.add_child(btn_ok)


func _refresh_select_info() -> void:
	for fid in _faction_buttons.keys():
		(_faction_buttons[fid] as Button).button_pressed = (int(fid) == _selected_faction)
	for i in range(_diff_buttons.size()):
		(_diff_buttons[i] as Button).button_pressed = (i == _selected_difficulty)

	var fac: Dictionary = GameData.factions_by_id.get(_selected_faction, {})
	var leader_id := int(fac.get("leader_id", 1))
	var gen: Dictionary = GameData.generals_by_id.get(leader_id, {})
	var pid := int(gen.get("portrait_id", 1))
	_leader_portrait.texture = GameData.get_head_texture(pid)
	var diff_names := ["易", "中", "難"]
	_info_label.text = "君主：%s\n難度：%s\n全境38城一統天下" % [str(gen.get("name", "")), diff_names[_selected_difficulty]]
