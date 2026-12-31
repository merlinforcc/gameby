extends Control
## 16:9 国风水墨厚涂高清主菜单 +「一统天下」4 大历史时期 / 5 档难易度势力选择 + 6 槽读档弹窗

var _page_main: Control
var _page_select: Control
var _load_modal: PanelContainer
var _load_vbox: VBoxContainer

var _selected_era_idx: int = 1  # 默认 196年 群雄割据
var _selected_faction: int = 1
var _selected_difficulty: int = 2  # 0极易 1易 2中 3难 4极难

var _era_buttons: Array = []
var _fac_v: VBoxContainer
var _faction_buttons: Dictionary = {}
var _diff_buttons: Array = []
var _era_map_canvas: Control
var _era_map_bg: Texture2D = null
var _era_desc_lbl: Label
var _leader_portrait: TextureRect
var _leader_name_lbl: Label
var _leader_desc_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	CursorManager.set_cursor("default")
	if GameData.ui_font != null:
		var th := Theme.new()
		th.default_font = GameData.ui_font
		th.default_font_size = 15
		theme = th
	AudioManager.play_bgm("bgm_menu")
	if ResourceLoader.exists("res://assets/hd/terrain/minimap_aaa.png"):
		_era_map_bg = load("res://assets/hd/terrain/minimap_aaa.png")
	_build_background()
	_build_main_page()
	_build_select_page()
	_build_load_modal()
	_page_main.visible = true
	_page_select.visible = false
	_load_modal.visible = false


func _make_scroll_panel(bg: Color = Color(0.11, 0.09, 0.07, 0.90), border: Color = Color(0.78, 0.63, 0.34, 0.92)) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(12)
	st.shadow_color = Color(0, 0, 0, 0.48)
	st.shadow_size = 10
	return st


func _make_ink_button(text: String, font_sz: int = 16, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_sz)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.42, 0.14, 0.11, 0.92) if accent else Color(0.15, 0.12, 0.09, 0.88)
	st.border_color = Color(0.92, 0.76, 0.38, 0.95) if accent else Color(0.72, 0.58, 0.32, 0.90)
	st.set_border_width_all(2)
	st.set_corner_radius_all(4)
	st.set_content_margin_all(8)
	var st_h := st.duplicate()
	st_h.bg_color = Color(0.56, 0.19, 0.14, 0.96) if accent else Color(0.26, 0.20, 0.14, 0.95)
	st_h.border_color = Color(1.0, 0.88, 0.48, 1.0)
	var st_p := st_h.duplicate()
	st_p.bg_color = Color(0.46, 0.18, 0.12, 1.0)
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
	sub.text = "一 統 天 下  ・  國 風 水 墨 完 整 重 製 版"
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color(0.88, 0.78, 0.56))
	sub.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03, 0.9))
	sub.add_theme_constant_override("outline_size", 4)
	left_col.add_child(sub)

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 24)
	left_col.add_child(sp)

	var btn_start := _make_ink_button("一 統 天 下（四時期・擇主出征）", 19, true)
	btn_start.custom_minimum_size = Vector2(320, 54)
	btn_start.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_page_main.visible = false
		_page_select.visible = true
		_refresh_select()
	)
	left_col.add_child(btn_start)

	var btn_quick := _make_ink_button("快速開局（196群雄割據・劉備）", 16)
	btn_quick.custom_minimum_size = Vector2(320, 46)
	btn_quick.pressed.connect(func():
		AudioManager.play_sfx("battle_start")
		GameState.player_faction_id = 1
		GameState.difficulty = 2
		GameState.current_scenario_id = "all_china_38"
		GameState.pending_load_save = false
		get_tree().change_scene_to_file("res://scenes/world/WorldMap.tscn")
	)
	left_col.add_child(btn_quick)

	var btn_load := _make_ink_button("載 入 存 檔（六槽進度）", 16)
	btn_load.custom_minimum_size = Vector2(320, 46)
	btn_load.disabled = not GameState.has_save_file()
	btn_load.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_open_load_modal()
	)
	left_col.add_child(btn_load)

	var btn_quit := _make_ink_button("退 出 遊 戲", 16)
	btn_quit.custom_minimum_size = Vector2(320, 46)
	btn_quit.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		get_tree().quit()
	)
	left_col.add_child(btn_quit)

	var ver := Label.new()
	ver.text = "v1.0 完整版（M1-M5）：手繪4級高清古城 ・ A*陸水尋路與樓船 ・ 24武將技水墨特效 ・ 俘虜劫囚 ・ 4時期216史實名將 ・ 7種天災與6槽存讀檔"
	ver.anchor_left = 0.04
	ver.anchor_top = 0.93
	ver.add_theme_font_size_override("font_size", 12)
	ver.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66, 0.88))
	_page_main.add_child(ver)


func _build_select_page() -> void:
	_page_select = Control.new()
	_page_select.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_page_select)

	var card := PanelContainer.new()
	card.anchor_left = 0.06
	card.anchor_right = 0.94
	card.anchor_top = 0.06
	card.anchor_bottom = 0.94
	card.add_theme_stylebox_override("panel", _make_scroll_panel(Color(0.11, 0.09, 0.07, 0.94)))
	_page_select.add_child(card)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 10)
	card.add_child(main_v)

	# 顶部：4 大历史时期选择栏
	var era_h := HBoxContainer.new()
	era_h.add_theme_constant_override("separation", 8)
	main_v.add_child(era_h)
	for i in range(GameData.scenarios.size()):
		var sc: Dictionary = GameData.scenarios[i]
		var eb := _make_ink_button(str(sc.get("name", "時期 %d" % (i + 1))), 15)
		eb.toggle_mode = true
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ei: int = i
		eb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_selected_era_idx = ei
			_refresh_select()
		)
		era_h.add_child(eb)
		_era_buttons.append(eb)

	_era_desc_lbl = Label.new()
	_era_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_era_desc_lbl.add_theme_font_size_override("font_size", 13)
	_era_desc_lbl.add_theme_color_override("font_color", Color(0.95, 0.86, 0.62))
	main_v.add_child(_era_desc_lbl)

	var mid_h := HBoxContainer.new()
	mid_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_h.add_theme_constant_override("separation", 14)
	main_v.add_child(mid_h)

	# 左列：当前时期可选势力
	_fac_v = VBoxContainer.new()
	_fac_v.custom_minimum_size = Vector2(200, 0)
	_fac_v.add_theme_constant_override("separation", 7)
	mid_h.add_child(_fac_v)

	# 中间：AAA 高清九州战略沙盘（实绘羊皮纸青绿山水 + 当前时期全部38城实时势力徽点与脉冲高亮）
	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.add_theme_stylebox_override("panel", _make_scroll_panel(Color(0.08, 0.07, 0.05, 0.94), Color(0.76, 0.62, 0.32)))
	mid_h.add_child(map_frame)

	_era_map_canvas = Control.new()
	_era_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_era_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_era_map_canvas.draw.connect(_draw_era_strategic_map)
	map_frame.add_child(_era_map_canvas)

	# 右列：高清君主立绘与势力详情
	var right_p := PanelContainer.new()
	right_p.custom_minimum_size = Vector2(265, 0)
	right_p.add_theme_stylebox_override("panel", _make_scroll_panel(Color(0.14, 0.11, 0.08, 0.94)))
	mid_h.add_child(right_p)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right_p.add_child(rv)

	_leader_portrait = TextureRect.new()
	_leader_portrait.custom_minimum_size = Vector2(210, 210)
	_leader_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_leader_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rv.add_child(_leader_portrait)

	_leader_name_lbl = Label.new()
	_leader_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leader_name_lbl.add_theme_font_size_override("font_size", 22)
	_leader_name_lbl.add_theme_color_override("font_color", Color(0.99, 0.89, 0.54))
	rv.add_child(_leader_name_lbl)

	_leader_desc_lbl = Label.new()
	_leader_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_leader_desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_leader_desc_lbl.add_theme_font_size_override("font_size", 13)
	_leader_desc_lbl.add_theme_color_override("font_color", Color(0.92, 0.89, 0.78))
	rv.add_child(_leader_desc_lbl)

	# 底部：5 档难易度 + 返回/出征按钮
	var bot_h := HBoxContainer.new()
	bot_h.add_theme_constant_override("separation", 8)
	main_v.add_child(bot_h)

	var dl := Label.new()
	dl.text = "難度："
	dl.add_theme_color_override("font_color", Color(0.96, 0.86, 0.56))
	bot_h.add_child(dl)

	var diff_names := ["極易", "易", "中", "難", "極難"]
	for i in range(5):
		var db := _make_ink_button(diff_names[i], 13)
		db.toggle_mode = true
		var di: int = i
		db.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_selected_difficulty = di
			_refresh_select()
		)
		bot_h.add_child(db)
		_diff_buttons.append(db)

	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_h.add_child(sp2)

	var b_back := _make_ink_button("返 回", 16)
	b_back.custom_minimum_size = Vector2(110, 42)
	b_back.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_page_select.visible = false
		_page_main.visible = true
	)
	bot_h.add_child(b_back)

	var b_go := _make_ink_button("點 將 出 征 ！", 18, true)
	b_go.custom_minimum_size = Vector2(180, 42)
	b_go.pressed.connect(func():
		AudioManager.play_sfx("battle_start")
		var sc: Dictionary = _get_current_scenario()
		GameState.player_faction_id = _selected_faction
		GameState.difficulty = _selected_difficulty
		GameState.current_scenario_id = str(sc.get("id", "all_china_38"))
		GameState.pending_load_save = false
		get_tree().change_scene_to_file("res://scenes/world/WorldMap.tscn")
	)
	bot_h.add_child(b_go)


func _build_load_modal() -> void:
	_load_modal = PanelContainer.new()
	_load_modal.anchor_left = 0.24
	_load_modal.anchor_right = 0.76
	_load_modal.anchor_top = 0.18
	_load_modal.anchor_bottom = 0.82
	_load_modal.add_theme_stylebox_override("panel", _make_scroll_panel(Color(0.10, 0.08, 0.06, 0.96), Color(0.92, 0.76, 0.38, 1.0)))
	add_child(_load_modal)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 10)
	_load_modal.add_child(mv)

	var h := Label.new()
	h.text = "載 入 存 檔 進 度（六 槽 位）"
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 22)
	h.add_theme_color_override("font_color", Color(0.99, 0.88, 0.52))
	mv.add_child(h)

	_load_vbox = VBoxContainer.new()
	_load_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_load_vbox.add_theme_constant_override("separation", 8)
	mv.add_child(_load_vbox)

	var b_close := _make_ink_button("關 閉", 15)
	b_close.pressed.connect(func(): _load_modal.visible = false)
	mv.add_child(b_close)


func _open_load_modal() -> void:
	for ch in _load_vbox.get_children(): ch.queue_free()
	for s in range(1, 7):
		var sum := GameState.get_slot_summary(s)
		var slot_idx: int = s
		var txt := "存檔 %d ：（空）" % s
		if bool(sum.get("exists", false)):
			txt = "存檔 %d ：【%s】%s  %s  （%d城・%s）" % [
				s, str(sum["scenario_name"]), str(sum["faction_name"]),
				str(sum["date_str"]), int(sum["castle_count"]), str(sum["saved_at"])
			]
		var b := _make_ink_button(txt, 14, bool(sum.get("exists", false)))
		b.disabled = not bool(sum.get("exists", false))
		b.pressed.connect(func():
			AudioManager.play_sfx("battle_start")
			GameState.pending_load_save = true
			GameState.pending_load_slot = slot_idx
			get_tree().change_scene_to_file("res://scenes/world/WorldMap.tscn")
		)
		_load_vbox.add_child(b)
	_load_modal.visible = true


func _get_current_scenario() -> Dictionary:
	if GameData.scenarios.is_empty():
		return {}
	return GameData.scenarios[clampi(_selected_era_idx, 0, GameData.scenarios.size() - 1)]


func _refresh_select() -> void:
	var sc := _get_current_scenario()
	for i in range(_era_buttons.size()):
		(_era_buttons[i] as Button).button_pressed = (i == _selected_era_idx)
	_era_desc_lbl.text = str(sc.get("desc", ""))
	if _era_map_canvas != null:
		_era_map_canvas.queue_redraw()

	var playable: Array = sc.get("playable_factions", [1, 2, 3, 4, 5, 6, 7])
	if _selected_faction not in playable and not playable.is_empty():
		_selected_faction = int(playable[0])

	for ch in _fac_v.get_children(): ch.queue_free()
	_faction_buttons.clear()
	for fid_v in playable:
		var fid: int = int(fid_v)
		var b := _make_ink_button(GameData.get_faction_name(fid), 15, fid == _selected_faction)
		b.toggle_mode = true
		b.button_pressed = (fid == _selected_faction)
		b.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_selected_faction = fid
			_refresh_select()
		)
		_fac_v.add_child(b)
		_faction_buttons[fid] = b

	for i in range(_diff_buttons.size()):
		(_diff_buttons[i] as Button).button_pressed = (i == _selected_difficulty)

	var fac: Dictionary = GameData.factions_by_id.get(_selected_faction, {})
	var leader_id := int(fac.get("leader_id", 1))
	var g: Dictionary = GameData.generals_by_id.get(leader_id, {})
	_leader_portrait.texture = GameData.get_head_texture(int(g.get("portrait_id", 1)))
	_leader_name_lbl.text = "%s（%s）" % [GameData.get_faction_name(_selected_faction), str(g.get("name", ""))]

	var c_names: Array = []
	var g_cnt := 0
	for item in sc.get("castle_setups", []):
		if int(item.get("faction_id", 0)) == _selected_faction:
			var cid := int(item["castle_id"])
			if GameData.castles_by_id.has(cid):
				c_names.append(str(GameData.castles_by_id[cid]["name"]))
			g_cnt += (item.get("generals", []) as Array).size()

	_leader_desc_lbl.text = "開局時期：%s\n開局城池（%d座）：%s\n麾下名將：%d 位\n\n武力：%d   智力：%d   統御：%d" % [
		str(sc.get("name", "")), c_names.size(), "、".join(c_names), g_cnt,
		int(g.get("force", 80)), int(g.get("intellect", 80)), int(g.get("leadership", 85))
	]


func _draw_era_strategic_map() -> void:
	if _era_map_canvas == null:
		return
	var sz := _era_map_canvas.size
	if sz.x < 40.0 or sz.y < 40.0:
		return
	var aspect := GameData.WORLD_WIDTH / GameData.WORLD_HEIGHT
	var draw_h := sz.y
	var draw_w := draw_h * aspect
	if draw_w > sz.x:
		draw_w = sz.x
		draw_h = draw_w / aspect
	var rect := Rect2((sz.x - draw_w) * 0.5, (sz.y - draw_h) * 0.5, draw_w, draw_h)
	if _era_map_bg != null:
		_era_map_canvas.draw_texture_rect(_era_map_bg, rect, false)
	_era_map_canvas.draw_rect(rect, Color(0.84, 0.70, 0.36, 0.92), false, 2.0)

	var sc := _get_current_scenario()
	var owners: Dictionary = {}
	for item in sc.get("castle_setups", []):
		owners[int(item.get("castle_id", 0))] = int(item.get("faction_id", 0))

	var font: Font = GameData.ui_font if GameData.ui_font != null else ThemeDB.fallback_font
	for cid in GameData.castles_by_id.keys():
		var c: Dictionary = GameData.castles_by_id[cid]
		if not bool(c.get("has_valid_pos", false)): continue
		var wpos := GameData.castle_coords_to_world(int(c["map_x"]), int(c["map_y"]))
		var px := rect.position.x + (wpos.x / GameData.WORLD_WIDTH) * rect.size.x
		var py := rect.position.y + (wpos.y / GameData.WORLD_HEIGHT) * rect.size.y
		var fid: int = int(owners.get(int(cid), 0))
		var col := GameData.get_faction_color(fid)
		var is_sel := (fid == _selected_faction)
		var r := 6.5 if is_sel else (4.8 if fid > 0 else 3.2)
		if is_sel:
			_era_map_canvas.draw_circle(Vector2(px, py), 13.0, Color(col.r, col.g, col.b, 0.35))
			_era_map_canvas.draw_arc(Vector2(px, py), 11.0, 0.0, TAU, 20, Color(1.0, 0.90, 0.44, 0.95), 1.8)
		_era_map_canvas.draw_circle(Vector2(px, py), r + 1.5, Color(0.06, 0.04, 0.03, 0.92))
		_era_map_canvas.draw_circle(Vector2(px, py), r, col.lightened(0.22 if is_sel else 0.10))
		if is_sel or int(c.get("scale", 1)) >= 4:
			var cname := str(c["name"])
			_era_map_canvas.draw_string_outline(font, Vector2(px + 8, py + 4), cname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0.05, 0.04, 0.03, 0.95))
			_era_map_canvas.draw_string(font, Vector2(px + 8, py + 4), cname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.94, 0.62) if is_sel else Color(0.90, 0.86, 0.76))
