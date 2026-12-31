extends CanvasLayer
## 16:9 现代高清国风宣纸雕木卷轴 HUD（彻底告别 800x600 旧图糊字与简笔画）

const AAA_VIGNETTE := preload("res://assets/shaders/aaa_vignette.gdshader")
enum RightTab { CASTLE, BATTLE, DIPLOMACY, SYSTEM }
enum CastleSubTab { POLITIC, MILITARY, PRISON }

var _world_map: WorldMap = null
var _active_tab: int = RightTab.CASTLE
var _castle_sub: int = CastleSubTab.POLITIC
var _selected_castle_gid: int = 0
var _dragging_castle_gid: int = 0
var _selected_prisoner_idx: int = 0
var _binding_group_mode: bool = false
var _overview_win: OverviewWindow = null

# 顶部状态栏
var _faction_badge: ColorRect
var _date_lbl: Label
var _speed_lbl: Label
var _stats_lbl: Label
var _msg_lbl: Label

# 右侧主面板
var _minimap: Minimap
var _tab_btns: Array = []
var _btn_repair: Button
var _tab_castle: Control
var _tab_battle: Control
var _tab_diplomacy: Control
var _tab_system: Control

# 城池控件
var _castle_header_lbl: Label
var _castle_mayor_tex: TextureRect
var _castle_res_lbl: Label
var _castle_sub_btns: Array = []
var _castle_politic_page: Control
var _castle_mil_page: Control
var _castle_prison_page: Control
var _castle_gen_grid: GridContainer
var _castle_slot_imgs: Dictionary = {}
var _castle_slot_lbls: Dictionary = {}
var _castle_sel_gen_lbl: Label
var _mil_sel_lbl: Label
var _prison_portrait: TextureRect
var _prison_info_lbl: Label

# 作战控件
var _battle_gen_grid: GridContainer
var _battle_form_btns: Array = []
var _battle_stance_btns: Array = []
var _battle_retreat_btns: Array = []

# 外交与系统控件
var _dip_vbox: VBoxContainer
var _sys_music_btn: Button
var _sys_sfx_btn: Button
var _sys_speed_lbl: Label
var _save_slots_vbox: VBoxContainer
var _weather_sys: WeatherSystem = null

# 左下悬浮武将技栏
var _skill_bar: PanelContainer
var _skill_portrait: TextureRect
var _skill_hbox: HBoxContainer

# 胜负弹窗
var _gameover_panel: PanelContainer
var _gameover_lbl: Label

# M2 怒杀技名将立绘特写横幅
var _ult_overlay: ColorRect
var _ult_portrait: TextureRect
var _ult_title: Label
var _ult_sub: Label
var _ult_timer: float = 0.0

var _refresh_accum: float = 0.0


func _ready() -> void:
	_world_map = get_parent() as WorldMap
	_build_ui()
	GameState.day_passed.connect(_on_day_passed)
	GameState.speed_changed.connect(_on_speed_changed)
	GameState.log_message.connect(_on_log_message)
	GameState.selection_changed.connect(_on_selection_changed)
	GameState.diplomacy_changed.connect(_refresh_diplomacy)
	GameState.game_over.connect(_on_game_over)
	GameState.ultimate_cutin_requested.connect(_on_ultimate_cutin)
	_switch_tab(RightTab.CASTLE)
	_refresh_all()


func _process(delta: float) -> void:
	if _ult_timer > 0.0:
		_ult_timer = maxf(0.0, _ult_timer - delta)
		if _ult_overlay != null:
			_ult_overlay.modulate.a = clampf(_ult_timer * 2.5, 0.0, 1.0)
			if _ult_timer <= 0.0:
				_ult_overlay.visible = false
	_refresh_accum += delta
	if _refresh_accum >= 0.35:
		_refresh_accum = 0.0
		_refresh_dynamic()


func _on_ultimate_cutin(g_name: String, pid: int, skill_name: String, fcol: Color) -> void:
	if _ult_overlay == null:
		return
	_ult_portrait.texture = GameData.get_head_texture(pid)
	_ult_title.text = "【%s】爆發  %s！" % [g_name, skill_name]
	_ult_sub.text = "天地變色・無雙一擊"
	_ult_title.add_theme_color_override("font_color", fcol.lightened(0.45))
	_ult_overlay.modulate.a = 1.0
	_ult_overlay.visible = true
	_ult_timer = 1.85


func _panel_style(bg: Color = Color(0.11, 0.09, 0.07, 0.94), border: Color = Color(0.76, 0.62, 0.34, 0.92), pad: int = 8) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(2)
	st.set_corner_radius_all(5)
	st.set_content_margin_all(pad)
	st.shadow_color = Color(0, 0, 0, 0.38)
	st.shadow_size = 6
	return st


func _btn(text: String, font_sz: int = 12, toggle: bool = false, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = toggle
	b.add_theme_font_size_override("font_size", font_sz)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.42, 0.15, 0.11, 0.94) if accent else Color(0.18, 0.14, 0.10, 0.94)
	st.border_color = Color(0.86, 0.70, 0.36, 0.95) if accent else Color(0.62, 0.50, 0.28, 0.88)
	st.set_border_width_all(1)
	st.set_corner_radius_all(4)
	st.set_content_margin_all(4)
	var st_h := st.duplicate()
	st_h.bg_color = Color(0.54, 0.20, 0.14, 0.98) if accent else Color(0.28, 0.21, 0.14, 0.98)
	st_h.border_color = Color(0.98, 0.86, 0.48, 1.0)
	var st_p := st_h.duplicate()
	st_p.bg_color = Color(0.48, 0.20, 0.12, 1.0)
	st_p.border_color = Color(1.0, 0.90, 0.46, 1.0)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st_h)
	b.add_theme_stylebox_override("pressed", st_p)
	b.add_theme_color_override("font_color", Color(0.98, 0.94, 0.82))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.74))
	return b


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if GameData.ui_font != null:
		var th := Theme.new()
		th.default_font = GameData.ui_font
		th.default_font_size = 12
		root.theme = th
	add_child(root)

	# 顶部状态栏（极简通透黑漆描金条）
	var _vig := ColorRect.new()
	_vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vmat := ShaderMaterial.new()
	vmat.shader = AAA_VIGNETTE
	_vig.material = vmat
	root.add_child(_vig)

	# ==================== 1. 顶部国风卷轴状态栏 (通栏 h=46) ====================
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.offset_bottom = WorldMap.TOP_BAR_HEIGHT
	top_bar.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.08, 0.06, 0.95), Color(0.78, 0.64, 0.34, 0.95), 6))
	root.add_child(top_bar)

	var thbox := HBoxContainer.new()
	thbox.add_theme_constant_override("separation", 10)
	top_bar.add_child(thbox)

	_faction_badge = ColorRect.new()
	_faction_badge.custom_minimum_size = Vector2(14, 24)
	thbox.add_child(_faction_badge)

	_date_lbl = Label.new()
	_date_lbl.add_theme_font_size_override("font_size", 14)
	_date_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.52))
	thbox.add_child(_date_lbl)

	var b_pause := _btn("暫停", 11)
	b_pause.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		GameState.toggle_pause()
	)
	thbox.add_child(b_pause)

	for spd in [1.0, 2.0, 4.0]:
		var sb := _btn("%dx" % int(spd), 11)
		var s_val: float = spd
		sb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			GameState.set_speed(s_val)
		)
		thbox.add_child(sb)

	_speed_lbl = Label.new()
	_speed_lbl.add_theme_color_override("font_color", Color(0.68, 0.94, 0.72))
	thbox.add_child(_speed_lbl)

	_stats_lbl = Label.new()
	_stats_lbl.add_theme_font_size_override("font_size", 13)
	_stats_lbl.add_theme_color_override("font_color", Color(0.95, 0.91, 0.80))
	thbox.add_child(_stats_lbl)

	var sep := VSeparator.new()
	thbox.add_child(sep)

	var b_ov_c := _btn("全國城池", 11)
	b_ov_c.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		if _overview_win != null: _overview_win.open_mode("castles")
	)
	thbox.add_child(b_ov_c)

	var b_ov_g := _btn("全國武將", 11)
	b_ov_g.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		if _overview_win != null: _overview_win.open_mode("generals")
	)
	thbox.add_child(b_ov_g)

	# 浮动半透明水墨战报横幅（位于顶栏下方左侧，不挤占顶部资源栏！）
	var toast_bg := PanelContainer.new()
	toast_bg.anchor_left = 0.0
	toast_bg.anchor_top = 0.0
	toast_bg.offset_left = 14
	toast_bg.offset_top = WorldMap.TOP_BAR_HEIGHT + 8
	toast_bg.offset_right = 620
	toast_bg.offset_bottom = WorldMap.TOP_BAR_HEIGHT + 36
	toast_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_bg.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.06, 0.05, 0.72), Color(0.76, 0.62, 0.34, 0.55), 4))
	root.add_child(toast_bg)

	_msg_lbl = Label.new()
	_msg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msg_lbl.clip_text = true
	_msg_lbl.add_theme_font_size_override("font_size", 12)
	_msg_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.58))
	_msg_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_bg.add_child(_msg_lbl)

	# ==================== 2. 右侧雕木宣纸侧栏 (w=316, 通高) ====================
	var side_panel := PanelContainer.new()
	side_panel.anchor_left = 1.0
	side_panel.anchor_right = 1.0
	side_panel.anchor_top = 0.0
	side_panel.anchor_bottom = 1.0
	side_panel.offset_left = -WorldMap.RIGHT_PANEL_WIDTH
	side_panel.offset_top = WorldMap.TOP_BAR_HEIGHT
	side_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.11, 0.09, 0.07, 0.96), Color(0.76, 0.62, 0.34, 0.95), 8))
	root.add_child(side_panel)

	var side_v := VBoxContainer.new()
	side_v.add_theme_constant_override("separation", 8)
	side_panel.add_child(side_v)

	# 右上区：卫星水墨小地图 + 右侧 4 大模式切钮 & 次城/军旗/修建
	var mm_row := HBoxContainer.new()
	mm_row.custom_minimum_size = Vector2(0, 196)
	mm_row.add_theme_constant_override("separation", 8)
	side_v.add_child(mm_row)

	_minimap = Minimap.new()
	_minimap.world_map = _world_map
	_minimap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_minimap.custom_minimum_size = Vector2(182, 194)
	mm_row.add_child(_minimap)

	var nav_col := VBoxContainer.new()
	nav_col.custom_minimum_size = Vector2(96, 0)
	nav_col.add_theme_constant_override("separation", 4)
	mm_row.add_child(nav_col)

	var tnames := ["城 池", "作 戰", "外 交", "系 統"]
	for i in range(4):
		var tb := _btn(tnames[i], 13, true)
		tb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var ti: int = i
		tb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_switch_tab(ti)
		)
		nav_col.add_child(tb)
		_tab_btns.append(tb)

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 4)
	side_v.add_child(util_row)

	var b_next := _btn("次城(Tab)", 11)
	b_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_next.pressed.connect(func():
		if _world_map != null: _world_map.focus_next_player_castle()
	)
	util_row.add_child(b_next)

	var b_flag := _btn("插軍旗", 11)
	b_flag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_flag.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		GameState.placing_rally_flag = true
		if _world_map != null: _world_map.repair_mode = false
		GameState.push_log("請在原野按左鍵插下集結軍旗", Color(0.98, 0.88, 0.45))
	)
	util_row.add_child(b_flag)

	_btn_repair = _btn("修建城門", 11, true)
	_btn_repair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_repair.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		if _world_map != null:
			_world_map.repair_mode = _btn_repair.button_pressed
			if _world_map.repair_mode:
				GameState.push_log("【修建模式】左鍵點擊我方受損城門或城池修補（右鍵退出）", Color(0.65, 0.98, 0.72))
	)
	util_row.add_child(_btn_repair)

	var b_terr := _btn("地形", 11, true)
	b_terr.button_pressed = true
	b_terr.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_minimap.show_terrain = b_terr.button_pressed
	)
	util_row.add_child(b_terr)

	# 右下内容容器（自适应剩余高度）
	var body_holder := Control.new()
	body_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_v.add_child(body_holder)

	_build_castle_tab(body_holder)
	_build_battle_tab(body_holder)
	_build_diplomacy_tab(body_holder)
	_build_system_tab(body_holder)

	# ==================== 3. 左下悬浮武将技快捷栏 ====================
	_skill_bar = PanelContainer.new()
	_skill_bar.anchor_left = 0.0
	_skill_bar.anchor_top = 1.0
	_skill_bar.anchor_bottom = 1.0
	_skill_bar.offset_left = 14
	_skill_bar.offset_right = 720
	_skill_bar.offset_top = -82
	_skill_bar.offset_bottom = -12
	_skill_bar.add_theme_stylebox_override("panel", _panel_style(Color(0.11, 0.09, 0.07, 0.92), Color(0.84, 0.68, 0.34, 0.95), 6))
	_skill_bar.visible = false
	root.add_child(_skill_bar)

	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 8)
	_skill_bar.add_child(sh)

	_skill_portrait = TextureRect.new()
	_skill_portrait.custom_minimum_size = Vector2(56, 56)
	_skill_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_skill_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sh.add_child(_skill_portrait)

	_skill_hbox = HBoxContainer.new()
	_skill_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skill_hbox.add_theme_constant_override("separation", 6)
	sh.add_child(_skill_hbox)

	# ==================== 4. 胜负结算弹窗 ====================
	_gameover_panel = PanelContainer.new()
	_gameover_panel.set_anchors_preset(Control.PRESET_CENTER)
	_gameover_panel.offset_left = -220
	_gameover_panel.offset_right = 220
	_gameover_panel.offset_top = -95
	_gameover_panel.offset_bottom = 95
	_gameover_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.08, 0.06, 0.96), Color(0.98, 0.84, 0.40, 1.0), 16))
	_gameover_panel.visible = false
	root.add_child(_gameover_panel)

	var gv := VBoxContainer.new()
	gv.alignment = BoxContainer.ALIGNMENT_CENTER
	gv.add_theme_constant_override("separation", 14)
	_gameover_panel.add_child(gv)
	_gameover_lbl = Label.new()
	_gameover_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gameover_lbl.add_theme_font_size_override("font_size", 20)
	_gameover_lbl.add_theme_color_override("font_color", Color(0.99, 0.90, 0.55))
	gv.add_child(_gameover_lbl)
	var b_re := _btn("返 回 主 選 單", 15, false, true)
	b_re.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/MainMenu.tscn"))
	gv.add_child(b_re)

	# ==================== 5. 怒杀技名将特写暗角横幅 ====================
	_ult_overlay = ColorRect.new()
	_ult_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ult_overlay.color = Color(0.03, 0.02, 0.02, 0.42)
	_ult_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ult_overlay.visible = false
	root.add_child(_ult_overlay)

	var ult_bar := PanelContainer.new()
	ult_bar.anchor_left = 0.10
	ult_bar.anchor_right = 0.72
	ult_bar.anchor_top = 0.36
	ult_bar.anchor_bottom = 0.62
	ult_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ult_bar.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.05, 0.04, 0.94), Color(0.98, 0.80, 0.32, 1.0), 14))
	_ult_overlay.add_child(ult_bar)

	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 18)
	uh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ult_bar.add_child(uh)

	_ult_portrait = TextureRect.new()
	_ult_portrait.custom_minimum_size = Vector2(140, 140)
	_ult_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ult_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ult_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uh.add_child(_ult_portrait)

	var uv := VBoxContainer.new()
	uv.alignment = BoxContainer.ALIGNMENT_CENTER
	uv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uh.add_child(uv)

	_ult_title = Label.new()
	_ult_title.add_theme_font_size_override("font_size", 32)
	_ult_title.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02))
	_ult_title.add_theme_constant_override("outline_size", 6)
	_ult_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uv.add_child(_ult_title)

	_ult_sub = Label.new()
	_ult_sub.add_theme_font_size_override("font_size", 16)
	_ult_sub.add_theme_color_override("font_color", Color(0.96, 0.88, 0.62))
	_ult_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uv.add_child(_ult_sub)

	# ==================== 6. 全国城池/武将资讯总表与详细资料卡 + 天气特效层 ====================
	_weather_sys = WeatherSystem.new()
	root.add_child(_weather_sys)

	_overview_win = OverviewWindow.new()
	_overview_win.focus_world_pos_requested.connect(func(pos: Vector2, c: CastleEntity):
		if _world_map != null:
			_world_map.jump_camera_to(pos)
			if is_instance_valid(c): GameState.select_castle(c)
	)
	root.add_child(_overview_win)


func _build_castle_tab(parent: Control) -> void:
	_tab_castle = VBoxContainer.new()
	_tab_castle.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_tab_castle as VBoxContainer).add_theme_constant_override("separation", 6)
	parent.add_child(_tab_castle)

	# 城池标题 + 太守立绘 + 核心资源概览卡
	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", _panel_style(Color(0.15, 0.12, 0.09, 0.94), Color(0.66, 0.54, 0.30, 0.9), 6))
	_tab_castle.add_child(top_card)

	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	top_card.add_child(tv)

	_castle_header_lbl = Label.new()
	_castle_header_lbl.add_theme_font_size_override("font_size", 15)
	_castle_header_lbl.add_theme_color_override("font_color", Color(0.99, 0.88, 0.52))
	tv.add_child(_castle_header_lbl)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	tv.add_child(h)

	_castle_mayor_tex = TextureRect.new()
	_castle_mayor_tex.custom_minimum_size = Vector2(72, 72)
	_castle_mayor_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_castle_mayor_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(_castle_mayor_tex)

	_castle_res_lbl = Label.new()
	_castle_res_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_castle_res_lbl.add_theme_font_size_override("font_size", 11)
	_castle_res_lbl.add_theme_color_override("font_color", Color(0.95, 0.91, 0.80))
	h.add_child(_castle_res_lbl)

	# 子页切换条
	var sub_h := HBoxContainer.new()
	sub_h.add_theme_constant_override("separation", 4)
	_tab_castle.add_child(sub_h)

	for i in range(3):
		var sb := _btn(["內政", "軍政", "地牢"][i], 12, true)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var si: int = i
		sb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_castle_sub = si
			_refresh_castle()
		)
		sub_h.add_child(sb)
		_castle_sub_btns.append(sb)

	var b_buy := _btn("買糧", 11)
	b_buy.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and c.buy_food(500):
			GameState.push_log("【%s】購入糧草 500" % c.castle_name)
			_refresh_castle()
	)
	sub_h.add_child(b_buy)

	var b_sell := _btn("賣糧", 11)
	b_sell.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and c.sell_food(500):
			GameState.push_log("【%s】售出糧草 500" % c.castle_name)
			_refresh_castle()
	)
	sub_h.add_child(b_sell)

	var b_all := _btn("全出", 11, false, true)
	b_all.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
			for g in c.garrison_generals.duplicate(): c.dispatch_general(int(g["id"]))
			_refresh_castle()
	)
	sub_h.add_child(b_all)

	var sub_holder := Control.new()
	sub_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_castle.add_child(sub_holder)

	# --- 子页 0: 內政 ---
	_castle_politic_page = VBoxContainer.new()
	_castle_politic_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_castle_politic_page as VBoxContainer).add_theme_constant_override("separation", 6)
	sub_holder.add_child(_castle_politic_page)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_castle_politic_page.add_child(sc)
	_castle_gen_grid = GridContainer.new()
	_castle_gen_grid.columns = 4
	_castle_gen_grid.add_theme_constant_override("h_separation", 6)
	_castle_gen_grid.add_theme_constant_override("v_separation", 6)
	sc.add_child(_castle_gen_grid)

	# 4 大内政槽位卡（农业 / 商业 / 治安 / 征兵）
	var slot_h := HBoxContainer.new()
	slot_h.add_theme_constant_override("separation", 5)
	_castle_politic_page.add_child(slot_h)

	var roles := [["agri", "農業"], ["comm", "商業"], ["order", "治安"], ["recruit", "徵兵"]]
	for item in roles:
		var rkey: String = item[0]
		var rtitle: String = item[1]
		var card_b := Button.new()
		card_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_b.custom_minimum_size = Vector2(0, 86)
		card_b.add_theme_stylebox_override("normal", _panel_style(Color(0.15, 0.12, 0.09, 0.95), Color(0.66, 0.54, 0.30, 0.88), 3))
		card_b.add_theme_stylebox_override("hover", _panel_style(Color(0.24, 0.18, 0.12, 0.98), Color(0.96, 0.82, 0.42, 1.0), 3))
		card_b.tooltip_text = "點擊或拖曳武將頭像至此派往【%s】" % rtitle
		card_b.mouse_entered.connect(func():
			var tip := str(GameData.help_messages.get(rtitle, ""))
			if tip != "": _msg_lbl.text = "【提示】%s：%s" % [rtitle, tip]
		)
		card_b.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and not ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and _dragging_castle_gid > 0:
				var c := GameState.selected_castle as CastleEntity
				if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
					c.assign_role(rkey, _dragging_castle_gid)
					AudioManager.play_sfx("ui_click")
					_dragging_castle_gid = 0
					_refresh_castle()
		)
		card_b.pressed.connect(func():
			var c := GameState.selected_castle as CastleEntity
			if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
				c.assign_role(rkey, _selected_castle_gid)
				_refresh_castle()
		)
		var cv := VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_theme_constant_override("separation", 1)
		card_b.add_child(cv)

		var t_lbl := Label.new()
		t_lbl.text = rtitle
		t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t_lbl.add_theme_font_size_override("font_size", 11)
		t_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.48))
		t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(t_lbl)

		var img := TextureRect.new()
		img.custom_minimum_size = Vector2(44, 44)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(img)
		_castle_slot_imgs[rkey] = img

		var val_l := Label.new()
		val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val_l.add_theme_font_size_override("font_size", 10)
		val_l.add_theme_color_override("font_color", Color(0.92, 0.90, 0.78))
		val_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(val_l)
		_castle_slot_lbls[rkey] = val_l
		slot_h.add_child(card_b)

	# 选中城内武将操作底行
	var bot_h := HBoxContainer.new()
	bot_h.add_theme_constant_override("separation", 4)
	_castle_politic_page.add_child(bot_h)

	_castle_sel_gen_lbl = Label.new()
	_castle_sel_gen_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_castle_sel_gen_lbl.clip_text = true
	_castle_sel_gen_lbl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.56))
	bot_h.add_child(_castle_sel_gen_lbl)

	var b_mayor := _btn("任太守", 11)
	b_mayor.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
			c.assign_role("mayor", _selected_castle_gid); _refresh_castle()
	)
	bot_h.add_child(b_mayor)

	var b_out := _btn("出城", 11, false, true)
	b_out.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
			if c.dispatch_general(_selected_castle_gid): _selected_castle_gid = 0; _refresh_castle()
	)
	bot_h.add_child(b_out)

	var b_rec := _btn("急募", 11)
	b_rec.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
			var got: int = c.do_recruit(80)
			if got > 0: AudioManager.play_sfx("recruit"); GameState.push_log("【%s】急募新兵 %d 名" % [c.castle_name, got])
			_refresh_castle()
	)
	bot_h.add_child(b_rec)

	var b_tr := _btn("運糧", 11)
	b_tr.tooltip_text = "派運輸車向另一座我方城池運送 400 金 + 800 糧（途中可被劫掠）"
	b_tr.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _world_map != null:
			var dest: CastleEntity = null
			var lowest_res := INF
			for oc: CastleEntity in GameState.castles:
				if is_instance_valid(oc) and oc != c and oc.faction_id == GameState.player_faction_id:
					if oc.gold + oc.food < lowest_res:
						lowest_res = oc.gold + oc.food; dest = oc
			if dest != null:
				_world_map.dispatch_transport_convoy(c, dest, 400.0, 800.0)
				_refresh_castle()
			else:
				GameState.push_log("尚無其他我方城池可接收運輸補給。", Color(0.95, 0.72, 0.45))
	)
	bot_h.add_child(b_tr)

	# --- 子页 1: 軍政 ---
	_castle_mil_page = VBoxContainer.new()
	_castle_mil_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_castle_mil_page as VBoxContainer).add_theme_constant_override("separation", 6)
	sub_holder.add_child(_castle_mil_page)

	_mil_sel_lbl = Label.new()
	_mil_sel_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_mil_sel_lbl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.56))
	_castle_mil_page.add_child(_mil_sel_lbl)

	var mg1 := GridContainer.new()
	mg1.columns = 2
	mg1.add_theme_constant_override("h_separation", 6)
	mg1.add_theme_constant_override("v_separation", 6)
	_castle_mil_page.add_child(mg1)
	for pair in [["補滿士兵", 0], ["解除兵力", 1], ["令牌升級(250金)", 2], ["軍牌轉職(350金)", 3]]:
		var bb := _btn(str(pair[0]), 12)
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var m_op: int = int(pair[1])
		bb.pressed.connect(func():
			var c := GameState.selected_castle as CastleEntity
			if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
				if m_op == 0: c.refill_general_troops(_selected_castle_gid)
				elif m_op == 1: c.dismiss_general_troops(_selected_castle_gid)
				elif m_op == 2: c.token_level_up(_selected_castle_gid)
				else: c.medal_promote_soldier(_selected_castle_gid)
				_refresh_castle()
		)
		mg1.add_child(bb)

	var sql := Label.new()
	sql.text = "【編練小兵隊】（耗待命兵 50 / 金 120）"
	sql.add_theme_color_override("font_color", Color(0.95, 0.84, 0.52))
	_castle_mil_page.add_child(sql)

	var mg2 := GridContainer.new()
	mg2.columns = 2
	mg2.add_theme_constant_override("h_separation", 6)
	mg2.add_theme_constant_override("v_separation", 6)
	_castle_mil_page.add_child(mg2)
	for sq in [["步兵隊", 19], ["槍兵隊", 20], ["騎兵隊", 21], ["弓箭隊", 22], ["水軍隊(樓船強)", 23], ["投石車(300金)", 24]]:
		var sb := _btn(str(sq[0]), 12)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sid: int = int(sq[1])
		sb.pressed.connect(func():
			var c := GameState.selected_castle as CastleEntity
			if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
				if c.spawn_small_squad(sid): GameState.push_log("【%s】成立 %s 出城！" % [c.castle_name, str(sq[0])])
				else: GameState.push_log("待命士兵或金錢不足！", Color(0.95, 0.65, 0.45))
				_refresh_castle()
		)
		mg2.add_child(sb)

	# --- 子页 2: 地牢 ---
	_castle_prison_page = VBoxContainer.new()
	_castle_prison_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_castle_prison_page as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(_castle_prison_page as VBoxContainer).add_theme_constant_override("separation", 8)
	sub_holder.add_child(_castle_prison_page)

	_prison_portrait = TextureRect.new()
	_prison_portrait.custom_minimum_size = Vector2(120, 120)
	_prison_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_prison_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_castle_prison_page.add_child(_prison_portrait)

	_prison_info_lbl = Label.new()
	_prison_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prison_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_castle_prison_page.add_child(_prison_info_lbl)

	var b_np := _btn("切換下一名囚犯", 12)
	b_np.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and not c.prisoners.is_empty():
			_selected_prisoner_idx = (_selected_prisoner_idx + 1) % c.prisoners.size()
			_refresh_castle()
	)
	_castle_prison_page.add_child(b_np)

	var pa := HBoxContainer.new()
	pa.add_theme_constant_override("separation", 6)
	_castle_prison_page.add_child(pa)
	for act_p in [["招降", 0, true], ["釋放", 1, false], ["斬首", 2, false]]:
		var ab := _btn(str(act_p[0]), 13, false, bool(act_p[2]))
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mi: int = int(act_p[1])
		ab.pressed.connect(func():
			var c := GameState.selected_castle as CastleEntity
			if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and not c.prisoners.is_empty():
				var idx := clampi(_selected_prisoner_idx, 0, c.prisoners.size() - 1)
				if mi == 0: c.prison_persuade(idx)
				elif mi == 1: c.prison_release(idx)
				else: c.prison_execute(idx)
				_refresh_castle()
		)
		pa.add_child(ab)


func _build_battle_tab(parent: Control) -> void:
	_tab_battle = VBoxContainer.new()
	_tab_battle.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_tab_battle as VBoxContainer).add_theme_constant_override("separation", 6)
	parent.add_child(_tab_battle)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_battle.add_child(sc)
	_battle_gen_grid = GridContainer.new()
	_battle_gen_grid.columns = 4
	_battle_gen_grid.add_theme_constant_override("h_separation", 6)
	_battle_gen_grid.add_theme_constant_override("v_separation", 6)
	sc.add_child(_battle_gen_grid)

	# 编组条
	var gr := HBoxContainer.new()
	gr.add_theme_constant_override("separation", 3)
	_tab_battle.add_child(gr)
	var b_bind := _btn("編", 11, true)
	b_bind.pressed.connect(func(): AudioManager.play_sfx("ui_click"); _binding_group_mode = b_bind.button_pressed)
	gr.add_child(b_bind)
	for i in range(1, 7):
		var slot: int = i
		var gb := _btn(str(slot), 11)
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.pressed.connect(func():
			if _world_map == null: return
			if _binding_group_mode:
				_world_map.assign_control_group(slot); _binding_group_mode = false; b_bind.button_pressed = false
			else: _world_map.recall_control_group(slot)
		)
		gr.add_child(gb)
	var b_unb := _btn("解", 11)
	b_unb.pressed.connect(func(): AudioManager.play_sfx("ui_click"); GameState.control_groups.clear())
	gr.add_child(b_unb)

	# 阵形
	var fl := Label.new()
	fl.text = "【軍團陣形】"
	fl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.52))
	_tab_battle.add_child(fl)
	var fg := GridContainer.new()
	fg.columns = 3
	fg.add_theme_constant_override("h_separation", 4)
	fg.add_theme_constant_override("v_separation", 4)
	_tab_battle.add_child(fg)
	for i in range(6):
		var fb := _btn(["橫列陣", "錐形陣", "掩月陣", "雙翼陣", "方石陣", "解散"][i], 11, true)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx: int = i
		fb.pressed.connect(func(): AudioManager.play_sfx("ui_click"); GameState.active_formation = idx; _refresh_battle())
		fg.add_child(fb)
		_battle_form_btns.append(fb)

	# 姿态与撤退
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 4)
	_tab_battle.add_child(sh)
	for i in range(3):
		var sb := _btn(["攻擊", "防禦", "堅守"][i], 11, true)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx: int = i
		sb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			for u in GameState.selected_armies:
				if is_instance_valid(u): u.stance = idx
			_refresh_battle()
		)
		sh.add_child(sb)
		_battle_stance_btns.append(sb)

	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 4)
	_tab_battle.add_child(rh)
	for i in range(3):
		var rb := _btn(["輕傷退", "重傷退", "死鬥"][i], 11, true)
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx: int = i
		rb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			for u in GameState.selected_armies:
				if is_instance_valid(u): u.retreat_policy = idx
			_refresh_battle()
		)
		rh.add_child(rb)
		_battle_retreat_btns.append(rb)

	# 行动按钮
	var ah := HBoxContainer.new()
	ah.add_theme_constant_override("separation", 4)
	_tab_battle.add_child(ah)
	var b_pat := _btn("巡邏", 11)
	b_pat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_pat.pressed.connect(func():
		if _world_map != null and not GameState.selected_armies.is_empty():
			AudioManager.play_sfx("ui_click"); _world_map.placing_patrol_target = true
			GameState.push_log("請在地圖按左鍵指定巡邏終點", Color(0.65, 0.90, 1.0))
	)
	ah.add_child(b_pat)

	var b_ral := _btn("集結", 11)
	b_ral.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ral.pressed.connect(func():
		if GameState.rally_point != Vector2.ZERO:
			AudioManager.play_sfx("order_yes2")
			for u in GameState.selected_armies:
				if is_instance_valid(u): u.command_move(GameState.rally_point)
	)
	ah.add_child(b_ral)

	var b_hm := _btn("回城", 11)
	b_hm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hm.pressed.connect(func():
		AudioManager.play_sfx("order_yes")
		for u: ArmyUnit in GameState.selected_armies:
			if not is_instance_valid(u) or u.is_dead: continue
			var best: CastleEntity = null; var best_d := INF
			for c in GameState.castles:
				if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
					var d := u.position.distance_to(c.position)
					if d < best_d: best_d = d; best = c
			if best != null: u.command_enter_castle(best)
	)
	ah.add_child(b_hm)

	var b_stp := _btn("停止", 11)
	b_stp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_stp.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		for u in GameState.selected_armies:
			if is_instance_valid(u): u.command_stop()
	)
	ah.add_child(b_stp)


func _build_diplomacy_tab(parent: Control) -> void:
	_tab_diplomacy = ScrollContainer.new()
	_tab_diplomacy.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_tab_diplomacy)
	_dip_vbox = VBoxContainer.new()
	_dip_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dip_vbox.add_theme_constant_override("separation", 6)
	_tab_diplomacy.add_child(_dip_vbox)


func _build_system_tab(parent: Control) -> void:
	_tab_system = VBoxContainer.new()
	_tab_system.set_anchors_preset(Control.PRESET_FULL_RECT)
	(_tab_system as VBoxContainer).add_theme_constant_override("separation", 6)
	parent.add_child(_tab_system)

	# 6 槽位完整存读档列表
	var sl_hdr := Label.new()
	sl_hdr.text = "── 六 槽 存 讀 檔（本機獨立進度）──"
	sl_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl_hdr.add_theme_font_size_override("font_size", 11)
	sl_hdr.add_theme_color_override("font_color", Color(0.98, 0.86, 0.48))
	_tab_system.add_child(sl_hdr)

	var sl_sc := ScrollContainer.new()
	sl_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_system.add_child(sl_sc)
	_save_slots_vbox = VBoxContainer.new()
	_save_slots_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_slots_vbox.add_theme_constant_override("separation", 4)
	sl_sc.add_child(_save_slots_vbox)

	var ctrl_h := HBoxContainer.new()
	ctrl_h.add_theme_constant_override("separation", 6)
	_tab_system.add_child(ctrl_h)
	for item in [["重開本局", 2], ["主選單", 3], ["退出遊戲", 4]]:
		var b := _btn(str(item[0]), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var op: int = int(item[1])
		b.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			if op == 2 and _world_map != null: _world_map.load_scenario(GameState.current_scenario_id, GameState.player_faction_id)
			elif op == 3: get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
			elif op == 4: get_tree().quit()
		)
		ctrl_h.add_child(b)

	var audio_h := HBoxContainer.new()
	audio_h.add_theme_constant_override("separation", 8)
	_tab_system.add_child(audio_h)
	_sys_music_btn = _btn("音樂：開", 12)
	_sys_music_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sys_music_btn.pressed.connect(func(): AudioManager.set_music_enabled(not AudioManager.music_enabled); _refresh_system())
	audio_h.add_child(_sys_music_btn)

	_sys_sfx_btn = _btn("音效：開", 12)
	_sys_sfx_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sys_sfx_btn.pressed.connect(func(): AudioManager.set_sfx_enabled(not AudioManager.sfx_enabled); _refresh_system())
	audio_h.add_child(_sys_sfx_btn)

	# 独立 BGM / SFX 音量滑条
	var bgm_row := HBoxContainer.new()
	var bgm_l := Label.new()
	bgm_l.text = "音樂音量"
	bgm_l.custom_minimum_size = Vector2(62, 0)
	bgm_l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.76))
	bgm_row.add_child(bgm_l)
	var bgm_s := HSlider.new()
	bgm_s.min_value = 0.0; bgm_s.max_value = 1.0; bgm_s.step = 0.05
	bgm_s.value = AudioManager.music_volume
	bgm_s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bgm_s.value_changed.connect(func(v: float): AudioManager.set_music_volume(v))
	bgm_row.add_child(bgm_s)
	_tab_system.add_child(bgm_row)

	var sfx_row := HBoxContainer.new()
	var sfx_l := Label.new()
	sfx_l.text = "音效音量"
	sfx_l.custom_minimum_size = Vector2(62, 0)
	sfx_l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.76))
	sfx_row.add_child(sfx_l)
	var sfx_s := HSlider.new()
	sfx_s.min_value = 0.0; sfx_s.max_value = 1.0; sfx_s.step = 0.05
	sfx_s.value = AudioManager.sfx_volume
	sfx_s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_s.value_changed.connect(func(v: float): AudioManager.set_sfx_volume(v))
	sfx_row.add_child(sfx_s)
	_tab_system.add_child(sfx_row)

	_sys_speed_lbl = Label.new()
	_sys_speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sys_speed_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.50))
	_tab_system.add_child(_sys_speed_lbl)


func _switch_tab(tab: int) -> void:
	_active_tab = tab
	for i in range(_tab_btns.size()):
		(_tab_btns[i] as Button).button_pressed = (i == tab)
	_tab_castle.visible = (tab == RightTab.CASTLE)
	_tab_battle.visible = (tab == RightTab.BATTLE)
	_tab_diplomacy.visible = (tab == RightTab.DIPLOMACY)
	_tab_system.visible = (tab == RightTab.SYSTEM)
	_refresh_all()


func _on_selection_changed() -> void:
	if not GameState.selected_armies.is_empty(): _active_tab = RightTab.BATTLE
	elif is_instance_valid(GameState.selected_castle):
		_active_tab = RightTab.CASTLE; _selected_castle_gid = 0; _selected_prisoner_idx = 0
	_switch_tab(_active_tab)


func _on_day_passed(_y: int, _m: int, _d: int) -> void: _refresh_dynamic()
func _on_speed_changed(_m: float, _p: bool) -> void: _refresh_dynamic(); _refresh_system()
func _on_log_message(text: String, color: Color) -> void:
	_msg_lbl.text = text
	_msg_lbl.add_theme_color_override("font_color", color)
func _on_game_over(_v: bool, msg: String) -> void: _gameover_lbl.text = msg; _gameover_panel.visible = true


func _refresh_all() -> void:
	_refresh_dynamic(); _refresh_castle(); _refresh_battle(); _refresh_diplomacy(); _refresh_system()


func _refresh_dynamic() -> void:
	_faction_badge.color = GameData.get_faction_color(GameState.player_faction_id)
	_date_lbl.text = "%s  %d年%02d月%02d日" % [GameData.get_faction_name(GameState.player_faction_id), GameState.year, GameState.month, GameState.day]
	_speed_lbl.text = "[暫停]" if GameState.paused else "[%dx]" % int(round(GameState.speed_mult))

	var mc := 0; var pop := 0; var gld := 0; var fd := 0
	for c in GameState.castles:
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
			mc += 1; pop += int(c.population); gld += int(c.gold); fd += int(c.food)
	var ma := 0
	for u in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and u.faction_id == GameState.player_faction_id: ma += 1
	_stats_lbl.text = "城池:%d/%d  軍團:%d  人口:%d  金:%d  糧:%d" % [mc, GameState.castles.size(), ma, pop, gld, fd]

	if _world_map != null:
		_btn_repair.button_pressed = _world_map.repair_mode
	if is_instance_valid(GameState.selected_castle):
		_update_castle_nums(GameState.selected_castle as CastleEntity)


func _update_castle_nums(c: CastleEntity) -> void:
	var ps := "+" if c.last_pop_delta >= 0 else ""
	var gs := "+" if c.last_gold_delta >= 0 else ""
	var fs := "+" if c.last_food_delta >= 0 else ""
	_castle_header_lbl.text = "%s  （%s・規模%d）" % [c.castle_name, GameData.get_faction_name(c.faction_id), c.scale_level]
	_castle_res_lbl.text = "城防:%d/%d   待命兵:%d/%d\n人口:%d(%s%d)  治安:%d\n金:%d(%s%d)   糧:%d(%s%d)" % [
		int(c.castle_hp), int(c.max_castle_hp), c.reserve_soldiers, c.reserve_max,
		int(c.population), ps, c.last_pop_delta, int(c.order_val),
		int(c.gold), gs, c.last_gold_delta, int(c.food), fs, c.last_food_delta
	]


func _refresh_castle() -> void:
	var c := GameState.selected_castle as CastleEntity
	if c == null or not is_instance_valid(c): return
	_update_castle_nums(c)
	var mg := c.find_general(c.mayor_general_id)
	_castle_mayor_tex.texture = GameData.get_head_texture(int(mg.get("portrait_id", 1))) if not mg.is_empty() else null

	for i in range(_castle_sub_btns.size()):
		(_castle_sub_btns[i] as Button).button_pressed = (_castle_sub == i)
	_castle_politic_page.visible = (_castle_sub == CastleSubTab.POLITIC)
	_castle_mil_page.visible = (_castle_sub == CastleSubTab.MILITARY)
	_castle_prison_page.visible = (_castle_sub == CastleSubTab.PRISON)

	for ch in _castle_gen_grid.get_children(): ch.queue_free()
	if _selected_castle_gid == 0 and not c.garrison_generals.is_empty():
		_selected_castle_gid = int(c.garrison_generals[0]["id"])

	for g in c.garrison_generals:
		var gid := int(g["id"])
		var card := _make_portrait_card(int(g.get("portrait_id", 1)), str(g["name"]), c.is_general_working(gid), gid == _selected_castle_gid, float(g["hp"]) / maxf(1.0, float(g["max_hp"])))
		card.tooltip_text = "%s（左鍵選中 / 拖至內政槽指派 / 右鍵直接出城）" % str(g["name"])
		card.button_down.connect(func(): _dragging_castle_gid = gid)
		card.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
				if c.faction_id == GameState.player_faction_id:
					if c.dispatch_general(gid):
						_selected_castle_gid = 0; _dragging_castle_gid = 0; _refresh_castle()
		)
		card.pressed.connect(func(): AudioManager.play_sfx("ui_click"); _selected_castle_gid = gid; _dragging_castle_gid = 0; _refresh_castle())
		_castle_gen_grid.add_child(card)

	var slot_gids := {"agri": c.slot_agri_gid, "comm": c.slot_comm_gid, "order": c.slot_order_gid, "recruit": c.slot_recruit_gid}
	var slot_vals := {
		"agri": "%d/%d" % [int(c.dev), int(c.dev_max)],
		"comm": "%d/%d" % [int(c.commerce), int(c.commerce_max)],
		"order": "%d/%d" % [int(c.order_val), int(c.order_max)],
		"recruit": "%d%%" % int(round(100.0 * float(c.reserve_soldiers) / maxf(1.0, float(c.reserve_max)))),
	}
	for k in slot_gids.keys():
		var gg := c.find_general(int(slot_gids[k]))
		(_castle_slot_imgs[k] as TextureRect).texture = GameData.get_head_texture(int(gg.get("portrait_id", 1))) if not gg.is_empty() else null
		(_castle_slot_lbls[k] as Label).text = str(slot_vals[k])

	var sel_g := c.find_general(_selected_castle_gid)
	if not sel_g.is_empty():
		var sname := str(GameData.get_soldier(int(sel_g["soldier_id"])).get("name", ""))
		_castle_sel_gen_lbl.text = "%s Lv%d 兵%d/%d" % [str(sel_g["name"]), int(sel_g["level"]), int(sel_g["troops"]), int(sel_g["max_troops"])]
		_mil_sel_lbl.text = "選中：%s（Lv.%d %s）\n武:%d  智:%d  統:%d  兵:%d/%d  經驗:%d" % [
			str(sel_g["name"]), int(sel_g["level"]), sname, int(sel_g["force"]), int(sel_g["intellect"]), int(sel_g["leadership"]),
			int(sel_g["troops"]), int(sel_g["max_troops"]), int(sel_g["exp"])
		]
	else:
		_castle_sel_gen_lbl.text = "城內無駐守將領"
		_mil_sel_lbl.text = "城內無選中將領（可直接編練小兵隊）"

	if c.prisoners.is_empty():
		_prison_portrait.texture = null
		_prison_info_lbl.text = "地牢空無一人。\n戰場擊敗敵將有高機率將其押入地牢！"
	else:
		var pi := clampi(_selected_prisoner_idx, 0, c.prisoners.size() - 1)
		var p: Dictionary = c.prisoners[pi]
		_prison_portrait.texture = GameData.get_head_texture(int(p.get("portrait_id", 1)))
		_prison_info_lbl.text = "囚犯 %d/%d：%s\n武:%d  智:%d  統:%d  忠誠:%d" % [pi + 1, c.prisoners.size(), str(p["name"]), int(p["force"]), int(p["intellect"]), int(p["leadership"]), int(p["loyalty"])]


func _refresh_battle() -> void:
	for ch in _battle_gen_grid.get_children(): ch.queue_free()
	for ch in _skill_hbox.get_children(): ch.queue_free()

	var valid: Array = []
	for u in GameState.selected_armies:
		if is_instance_valid(u) and not u.is_dead: valid.append(u)

	_skill_bar.visible = not valid.is_empty()
	for i in range(_battle_form_btns.size()): (_battle_form_btns[i] as Button).button_pressed = (GameState.active_formation == i)
	if valid.is_empty(): return

	var lead: ArmyUnit = valid[0]
	for i in range(_battle_stance_btns.size()): (_battle_stance_btns[i] as Button).button_pressed = (lead.stance == i)
	for i in range(_battle_retreat_btns.size()): (_battle_retreat_btns[i] as Button).button_pressed = (lead.retreat_policy == i)

	for u: ArmyUnit in valid.slice(0, 16):
		var card := _make_portrait_card(u.portrait_id, u.general_name, "%d兵" % u.troops, u == lead, u.hp / maxf(1.0, u.max_hp))
		card.pressed.connect(func():
			AudioManager.play_sfx("ui_click"); GameState.select_armies([u])
			if _world_map != null: _world_map.jump_camera_to(u.position)
		)
		_battle_gen_grid.add_child(card)

	_skill_portrait.texture = GameData.get_head_texture(lead.portrait_id) if not lead.is_squad else GameData.get_icon_texture(1)
	var info := Label.new()
	info.text = "%s\n體:%d/%d\n法:%d/%d" % [lead.general_name, int(lead.hp), int(lead.max_hp), int(lead.mp), int(lead.max_mp)]
	info.add_theme_font_size_override("font_size", 11)
	info.add_theme_color_override("font_color", Color(0.95, 0.90, 0.72))
	_skill_hbox.add_child(info)

	var unlocked := GameData.get_general_unlocked_magics(lead.general_data, lead.level)
	for m in unlocked:
		var mb := _btn("%s\n技力 %d" % [str(m["name"]), int(m["mp_cost"])], 11, false, true)
		var m_copy: Dictionary = m
		mb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			if not is_instance_valid(lead) or lead.is_dead: return
			if int(m_copy["target_side"]) == 2 or str(m_copy.get("skill_key", "")) == "ultimate":
				lead.cast_magic(m_copy, lead.position)
			else: GameState.start_casting(lead, m_copy)
		)
		_skill_hbox.add_child(mb)


func _refresh_diplomacy() -> void:
	for ch in _dip_vbox.get_children(): ch.queue_free()
	var my_castles := 0
	for c in GameState.castles:
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id: my_castles += 1

	var peace_rates: Array = GameData.balance_tables.get("diplomacy_rates", {}).get("peace_ref", [50, 60, 70, 80, 90])
	var ally_rates: Array = GameData.balance_tables.get("diplomacy_rates", {}).get("contract_ref", [60, 70, 80, 90, 95])
	var d_idx := clampi(GameState.difficulty, 0, 4)

	for fid in [1, 2, 3, 4, 5, 6, 7, 8]:
		if fid == GameState.player_faction_id: continue
		var cnt := 0
		for c in GameState.castles:
			if is_instance_valid(c) and c.faction_id == fid: cnt += 1
		if cnt == 0: continue

		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _panel_style(Color(0.15, 0.12, 0.09, 0.94), Color(0.58, 0.46, 0.26, 0.85), 5))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		p.add_child(row)

		var fac: Dictionary = GameData.factions_by_id.get(fid, {})
		var lg: Dictionary = GameData.generals_by_id.get(int(fac.get("leader_id", 1)), {})
		var head := TextureRect.new()
		head.custom_minimum_size = Vector2(40, 40)
		head.texture = GameData.get_head_texture(int(lg.get("portrait_id", 1)))
		head.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		head.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(head)

		var st := GameState.get_dip_status(GameState.player_faction_id, fid)
		var st_txt: String = ["交戰", "停戰", "同盟"][st]
		var rel := GameState.get_dip_relation(GameState.player_faction_id, fid)
		var lbl := Label.new()
		lbl.text = "%s(%d城)\n%s・友%d" % [GameData.get_faction_name(fid), cnt, st_txt, rel]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		row.add_child(lbl)

		var f_id: int = fid
		if st == GameState.DipStatus.WAR:
			var bt := _btn("停戰", 10)
			bt.pressed.connect(func():
				var req: int = int(peace_rates[d_idx]) if d_idx < peace_rates.size() else 65
				if randi() % 100 < clampi(100 - req + rel, 25, 92):
					AudioManager.play_sfx("ui_click")
					GameState.set_dip_status(GameState.player_faction_id, f_id, GameState.DipStatus.TRUCE, 18)
					GameState.push_log("外交成功！與【%s】達成停戰協議！" % GameData.get_faction_name(f_id), Color(0.65, 1.0, 0.72))
				else:
					AudioManager.play_sfx("alarm_danger")
					GameState.push_log("【%s】拒絕了我方的停戰請求！" % GameData.get_faction_name(f_id), Color(0.95, 0.65, 0.45))
			)
			row.add_child(bt)
		elif st == GameState.DipStatus.TRUCE:
			var ba := _btn("結盟", 10, false, true)
			ba.pressed.connect(func():
				var req: int = int(ally_rates[d_idx]) if d_idx < ally_rates.size() else 70
				if randi() % 100 < clampi(100 - req + rel, 25, 92):
					AudioManager.play_sfx("level_up")
					GameState.set_dip_status(GameState.player_faction_id, f_id, GameState.DipStatus.ALLY, 25)
					GameState.push_log("締結同盟！與【%s】共圖大業！" % GameData.get_faction_name(f_id), Color(0.65, 1.0, 0.72))
				else:
					GameState.push_log("【%s】暫不願結盟，請先提升友好度。" % GameData.get_faction_name(f_id), Color(0.95, 0.72, 0.45))
			)
			row.add_child(ba)
		if st != GameState.DipStatus.WAR:
			var bw := _btn("宣戰", 10)
			bw.pressed.connect(func(): AudioManager.play_sfx("battle_start"); GameState.set_dip_status(GameState.player_faction_id, f_id, GameState.DipStatus.WAR, -35))
			row.add_child(bw)
		# 劝降弱小势力（我方城池 >= 对方 2.5 倍且对方 <= 2 城）
		if cnt <= 2 and my_castles >= maxi(3, int(ceil(float(cnt) * 2.5))):
			var bs := _btn("勸降", 10, false, true)
			bs.pressed.connect(func():
				if randf() < 0.58:
					AudioManager.play_sfx("capture_win")
					for oc: CastleEntity in GameState.castles:
						if is_instance_valid(oc) and oc.faction_id == f_id:
							oc.faction_id = GameState.player_faction_id
							oc.queue_redraw()
					for u: ArmyUnit in GameState.armies:
						if is_instance_valid(u) and not u.is_dead and u.faction_id == f_id:
							u.faction_id = GameState.player_faction_id; u._apply_current_appearance()
					GameState.push_log("威震四海！【%s】舉國歸降，全境城將併入我方！" % GameData.get_faction_name(f_id), Color(1.0, 0.90, 0.36))
					_refresh_diplomacy(); GameState.check_victory_state()
				else:
					GameState.push_log("【%s】寧死不屈，拒絕勸降！" % GameData.get_faction_name(f_id), Color(0.95, 0.55, 0.42))
			)
			row.add_child(bs)
		_dip_vbox.add_child(p)


func _refresh_system() -> void:
	_sys_music_btn.text = "音樂：開" if AudioManager.music_enabled else "音樂：關"
	_sys_sfx_btn.text = "音效：開" if AudioManager.sfx_enabled else "音效：關"
	_sys_speed_lbl.text = "目前時間流速：%.1fx" % GameState.speed_mult
	if _save_slots_vbox == null: return
	for ch in _save_slots_vbox.get_children(): ch.queue_free()
	for s in range(1, 7):
		var sum := GameState.get_slot_summary(s)
		var slot_idx: int = s
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.clip_text = true
		info.add_theme_font_size_override("font_size", 10)
		if bool(sum.get("exists", false)):
			info.text = "槽%d:%s %s(%d城)" % [s, str(sum["faction_name"]), str(sum["date_str"]), int(sum["castle_count"])]
			info.add_theme_color_override("font_color", Color(0.96, 0.92, 0.78))
		else:
			info.text = "槽%d: （空存檔）" % s
			info.add_theme_color_override("font_color", Color(0.58, 0.54, 0.48))
		row.add_child(info)
		var b_sv := _btn("存", 10, false, true)
		b_sv.pressed.connect(func():
			if _world_map != null: _world_map.save_to_slot(slot_idx); _refresh_system()
		)
		row.add_child(b_sv)
		var b_ld := _btn("讀", 10)
		b_ld.disabled = not bool(sum.get("exists", false))
		b_ld.pressed.connect(func():
			if _world_map != null: _world_map.load_from_save(slot_idx); _refresh_all()
		)
		row.add_child(b_ld)
		_save_slots_vbox.add_child(row)


func _make_portrait_card(pid: int, title: String, badge: String, selected: bool, hp_ratio: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(66, 78)
	var st := _panel_style(Color(0.13, 0.10, 0.08, 0.96), Color(0.98, 0.86, 0.40, 1.0) if selected else Color(0.54, 0.44, 0.25, 0.88), 2)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st)
	b.add_theme_stylebox_override("pressed", st)

	var tex := TextureRect.new()
	tex.position = Vector2(4, 3)
	tex.size = Vector2(58, 54)
	tex.texture = GameData.get_head_texture(pid)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tex)

	var hp_bg := ColorRect.new()
	hp_bg.position = Vector2(4, 58)
	hp_bg.size = Vector2(58, 3)
	hp_bg.color = Color(0.18, 0.06, 0.06)
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hp_bg)

	var hp_fg := ColorRect.new()
	hp_fg.position = Vector2(4, 58)
	hp_fg.size = Vector2(58.0 * clampf(hp_ratio, 0.0, 1.0), 3)
	hp_fg.color = Color(0.28, 0.86, 0.44)
	hp_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hp_fg)

	var nl := Label.new()
	nl.text = title
	nl.position = Vector2(2, 62)
	nl.size = Vector2(62, 15)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nl.add_theme_font_size_override("font_size", 11)
	nl.add_theme_color_override("font_color", Color(0.99, 0.95, 0.84))
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(nl)

	if badge != "":
		var pill := PanelContainer.new()
		pill.position = Vector2(3, 2)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pst := StyleBoxFlat.new()
		pst.bg_color = Color(0.08, 0.06, 0.04, 0.82)
		pst.border_color = Color(0.86, 0.70, 0.34, 0.85)
		pst.set_border_width_all(1)
		pst.set_corner_radius_all(2)
		pst.content_margin_left = 3
		pst.content_margin_right = 3
		pst.content_margin_top = 0
		pst.content_margin_bottom = 0
		pill.add_theme_stylebox_override("panel", pst)
		var bl := Label.new()
		bl.text = badge
		bl.add_theme_font_size_override("font_size", 9)
		bl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42))
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(bl)
		b.add_child(pill)
	return b
