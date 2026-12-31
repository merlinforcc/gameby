extends Control
## 16:9 国风水墨厚涂高清主菜单与「一统天下」势力选择界面

var _page_main: Control
var _page_select: Control
var _selected_faction: int = 1
var _selected_difficulty: int = 1

var _faction_buttons: Dictionary = {}
var _diff_buttons: Array = []
var _leader_portrait: TextureRect
var _leader_name_lbl: Label
var _leader_desc_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if GameData.ui_font != null:
		var th := Theme.new()
		th.default_font = GameData.ui_font
		th.default_font_size = 15
		theme = th
	AudioManager.play_bgm("bgm_menu")
	_build_background()
	_build_main_page()
	_build_select_page()
	_page_main.visible = true
	_page_select.visible = false


func _make_scroll_panel(bg: Color = Color(0.11, 0.09, 0.07, 0.88), border: Color = Color(0.78, 0.63, 0.34, 0.92)) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(14)
	st.shadow_color = Color(0, 0, 0, 0.48)
	st.shadow_size = 10
	return st


func _make_ink_button(text: String, font_sz: int = 18, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_sz)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.42, 0.14, 0.11, 0.92) if accent else Color(0.15, 0.12, 0.09, 0.88)
	st.border_color = Color(0.92, 0.76, 0.38, 0.95) if accent else Color(0.72, 0.58, 0.32, 0.90)
	st.set_border_width_all(2)
	st.set_corner_radius_all(4)
	st.set_content_margin_all(10)
	var st_h := st.duplicate()
	st_h.bg_color = Color(0.56, 0.19, 0.14, 0.96) if accent else Color(0.26, 0.20, 0.14, 0.95)
	st_h.border_color = Color(1.0, 0.88, 0.48, 1.0)
	var st_p := st_h.duplicate()
	st_p.bg_color = Color(0.36, 0.25, 0.14, 0.98)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st_h)
	b.add_theme_stylebox_override("pressed", st_p)
	b.add_theme_color_override("font_color", Color(0.99, 0.95, 0.84))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.72))
	return b


func _build_background() -> void:
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var hd_path := "res://assets/hd/menus/main_menu_hd.png"
	bg.texture = load(hd_path) if ResourceLoader.exists(hd_path) else load("res://assets/sgby/menus/mainmenu.png")
	add_child(bg)

	# 左侧柔和泼墨渐变遮罩，让标题与菜单项如浮于宣纸墨雾之上
	var grad_tex := GradientTexture2D.new()
	grad_tex.width = 256
	grad_tex.height = 64
	grad_tex.fill_from = Vector2(0, 0.5)
	grad_tex.fill_to = Vector2(1, 0.5)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.06, 0.05, 0.04, 0.78), Color(0.06, 0.05, 0.04, 0.36), Color(0.06, 0.05, 0.04, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.45, 0.85])
	grad_tex.gradient = g
	var shade := TextureRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.texture = grad_tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)


func _build_main_page() -> void:
	_page_main = Control.new()
	_page_main.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_page_main)

	var left_col := VBoxContainer.new()
	left_col.anchor_left = 0.06
	left_col.anchor_top = 0.14
	left_col.anchor_right = 0.38
	left_col.anchor_bottom = 0.86
	left_col.add_theme_constant_override("separation", 16)
	_page_main.add_child(left_col)

	var title := Label.new()
	title.text = "三 國 霸 業"
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color(0.98, 0.91, 0.66))
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.03, 0.95))
	title.add_theme_constant_override("outline_size", 8)
	left_col.add_child(title)

	var sub := Label.new()
	sub.text = "一 統 天 下  ・  國 風 水 墨 重 製 版"
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color(0.88, 0.78, 0.56))
	sub.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03, 0.9))
	sub.add_theme_constant_override("outline_size", 4)
	left_col.add_child(sub)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 26)
	left_col.add_child(sp)

	var btn_start := _make_ink_button("一 統 天 下（選擇勢力）", 20, true)
	btn_start.custom_minimum_size = Vector2(300, 54)
	btn_start.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_page_main.visible = false
		_page_select.visible = true
		_refresh_select()
	)
	left_col.add_child(btn_start)

	var btn_quick := _make_ink_button("快速開局（劉備・全境38城）", 17)
	btn_quick.custom_minimum_size = Vector2(300, 48)
	btn_quick.pressed.connect(func():
		AudioManager.play_sfx("battle_start")
		GameState.player_faction_id = 1
		GameState.difficulty = 1
		GameState.current_scenario_id = "all_china_38"
		GameState.pending_load_save = false
		get_tree().change_scene_to_file("res://scenes/world/WorldMap.tscn")
	)
	left_col.add_child(btn_quick)

	var btn_load := _make_ink_button("載 入 進 度", 17)
	btn_load.custom_minimum_size = Vector2(300, 48)
	btn_load.disabled = not GameState.has_save_file()
	btn_load.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		GameState.pending_load_save = true
		get_tree().change_scene_to_file("res://scenes/world/WorldMap.tscn")
	)
	left_col.add_child(btn_load)

	var btn_quit := _make_ink_button("退 出 遊 戲", 17)
	btn_quit.custom_minimum_size = Vector2(300, 48)
	btn_quit.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		get_tree().quit()
	)
	left_col.add_child(btn_quit)

	var ver := Label.new()
	ver.text = "M1 里程碑：16:9 國風水墨卷軸介面 ・ 分層陸水 A* 尋路 ・ 獨立城門與修建 ・ 自動入水換樓船"
	ver.anchor_left = 0.04
	ver.anchor_top = 0.93
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66, 0.88))
	_page_main.add_child(ver)


func _build_select_page() -> void:
	_page_select = Control.new()
	_page_select.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_page_select)

	var card := PanelContainer.new()
	card.anchor_left = 0.08
	card.anchor_right = 0.92
	card.anchor_top = 0.09
	card.anchor_bottom = 0.91
	card.add_theme_stylebox_override("panel", _make_scroll_panel(Color(0.11, 0.09, 0.07, 0.92)))
	_page_select.add_child(card)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 14)
	card.add_child(main_v)

	var hdr := Label.new()
	hdr.text = "一 統 天 下  —  群 雄 割 據  擇 主 出 征"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 26)
	hdr.add_theme_color_override("font_color", Color(0.98, 0.88, 0.56))
	main_v.add_child(hdr)

	var mid_h := HBoxContainer.new()
	mid_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_h.add_theme_constant_override("separation", 18)
	main_v.add_child(mid_h)

	# 左列：7 大势力选择按钮
	var fac_v := VBoxContainer.new()
	fac_v.custom_minimum_size = Vector2(210, 0)
	fac_v.add_theme_constant_override("separation", 8)
	mid_h.add_child(fac_v)

	for fid in [1, 2, 3, 4, 5, 6, 7]:
		var b := _make_ink_button(GameData.get_faction_name(fid), 16)
		b.toggle_mode = true
		var f_id: int = fid
		b.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_selected_faction = f_id
			_refresh_select()
		)
		fac_v.add_child(b)
		_faction_buttons[fid] = b

	# 中间：高清九州地理形势预览图
	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.add_theme_stylebox_override("panel", _make_scroll_panel(Color(0.08, 0.07, 0.05, 0.9), Color(0.68, 0.55, 0.30)))
	mid_h.add_child(map_frame)

	var map_tex := TextureRect.new()
	map_tex.texture = load("res://assets/sgby/menus/bigmap01.png")
	map_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	map_frame.add_child(map_tex)

	# 右列：高清国风厚涂君主立绘与势力详情
	var right_p := PanelContainer.new()
	right_p.custom_minimum_size = Vector2(265, 0)
	right_p.add_theme_stylebox_override("panel", _make_scroll_panel(Color(0.14, 0.11, 0.08, 0.94)))
	mid_h.add_child(right_p)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right_p.add_child(rv)

	_leader_portrait = TextureRect.new()
	_leader_portrait.custom_minimum_size = Vector2(220, 220)
	_leader_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_leader_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rv.add_child(_leader_portrait)

	_leader_name_lbl = Label.new()
	_leader_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leader_name_lbl.add_theme_font_size_override("font_size", 22)
	_leader_name_lbl.add_theme_color_override("font_color", Color(0.99, 0.90, 0.58))
	rv.add_child(_leader_name_lbl)

	_leader_desc_lbl = Label.new()
	_leader_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_leader_desc_lbl.add_theme_font_size_override("font_size", 13)
	_leader_desc_lbl.add_theme_color_override("font_color", Color(0.90, 0.86, 0.76))
	rv.add_child(_leader_desc_lbl)

	# 底栏：难易度 + 返回 / 确定出征
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	main_v.add_child(foot)

	var dl := Label.new()
	dl.text = "難 易 度："
	dl.add_theme_font_size_override("font_size", 16)
	dl.add_theme_color_override("font_color", Color(0.95, 0.86, 0.60))
	foot.add_child(dl)

	var dnames := ["易", "中", "難"]
	for i in range(3):
		var db := _make_ink_button(dnames[i], 15)
		db.custom_minimum_size = Vector2(72, 40)
		db.toggle_mode = true
		var di: int = i
		db.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_selected_difficulty = di
			_refresh_select()
		)
		foot.add_child(db)
		_diff_buttons.append(db)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)

	var b_back := _make_ink_button("返 回", 16)
	b_back.custom_minimum_size = Vector2(120, 44)
	b_back.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_page_select.visible = false
		_page_main.visible = true
	)
	foot.add_child(b_back)

	var b_go := _make_ink_button("確 定 出 征", 18, true)
	b_go.custom_minimum_size = Vector2(170, 44)
	b_go.pressed.connect(func():
		AudioManager.play_sfx("battle_start")
		GameState.player_faction_id = _selected_faction
		GameState.difficulty = _selected_difficulty
		GameState.current_scenario_id = "all_china_38"
		GameState.pending_load_save = false
		get_tree().change_scene_to_file("res://scenes/world/WorldMap.tscn")
	)
	foot.add_child(b_go)


func _refresh_select() -> void:
	for fid in _faction_buttons.keys():
		(_faction_buttons[fid] as Button).button_pressed = (int(fid) == _selected_faction)
	for i in range(_diff_buttons.size()):
		(_diff_buttons[i] as Button).button_pressed = (i == _selected_difficulty)

	var fac: Dictionary = GameData.factions_by_id.get(_selected_faction, {})
	var lid := int(fac.get("leader_id", 1))
	var gen: Dictionary = GameData.generals_by_id.get(lid, {})
	_leader_portrait.texture = GameData.get_head_texture(int(gen.get("portrait_id", 1)))
	_leader_name_lbl.text = "%s（%s）" % [str(gen.get("name", "")), GameData.get_faction_name(_selected_faction)]
	var dnames := ["易", "中", "難"]
	_leader_desc_lbl.text = "武力：%d   智力：%d   統御：%d\n難度：%s\n劇本：一統天下・全境 38 城\n\n含四向獨立城門攻防、A* 陸水尋路、自動入水換樓船與國風內政軍政全系統。" % [
		int(gen.get("force", 75)), int(gen.get("intellect", 75)), int(gen.get("leadership", 80)),
		dnames[_selected_difficulty]
	]
