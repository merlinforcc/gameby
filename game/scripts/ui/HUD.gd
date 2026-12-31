extends CanvasLayer
## 1:1 复刻原版《三国霸业》800x600 经典主界面 HUD（直接贴合 windows.dat 原版面板与 heads.dat 原版头像）

enum RightTab { CASTLE, BATTLE, DIPLOMACY, SYSTEM }
enum CastleSubTab { POLITIC, MILITARY, PRISON }

var _world_map: WorldMap = null
var _active_tab: int = RightTab.CASTLE
var _castle_sub: int = CastleSubTab.POLITIC
var _selected_castle_gid: int = 0
var _selected_prisoner_idx: int = 0
var _binding_group_mode: bool = false

# 顶部原版装饰条控件
var _msg_label: Label
var _date_label: Label
var _focus_name_label: Label
var _top_portrait: TextureRect

# 右上小地图与4大切换钮
var _minimap: Minimap

# 右下 4 大原版窗口容器 (x=560, y=148, 240x452)
var _tab_castle: Control
var _tab_battle: Control
var _tab_diplomacy: Control
var _tab_system: Control

# 城池窗口内部控件
var _castle_mayor_tex: TextureRect
var _castle_nums_label: Label
var _castle_politic_page: Control
var _castle_mil_page: Control
var _castle_prison_page: Control
var _castle_gen_grid: GridContainer
var _castle_slot_imgs: Dictionary = {}   # "agri"/"comm"/"order"/"recruit" -> TextureRect
var _castle_slot_lbls: Dictionary = {}   # -> Label
var _castle_sel_gen_lbl: Label
var _prison_portrait: TextureRect
var _prison_info_lbl: Label
var _mil_sel_lbl: Label

# 作战窗口内部控件
var _battle_gen_grid: GridContainer
var _battle_form_btns: Array = []
var _battle_stance_btns: Array = []
var _battle_retreat_btns: Array = []

# 外交窗口内部控件
var _dip_rows_vbox: VBoxContainer

# 系统窗口状态文字
var _sys_music_lbl: Label
var _sys_sfx_lbl: Label
var _sys_speed_lbl: Label

# 左下武将技快捷施放条
var _skill_bar: PanelContainer
var _skill_hbox: HBoxContainer

# 胜负结算框
var _gameover_panel: PanelContainer
var _gameover_lbl: Label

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
	_switch_tab(RightTab.CASTLE)
	_refresh_all()


func _process(delta: float) -> void:
	_refresh_accum += delta
	if _refresh_accum >= 0.35:
		_refresh_accum = 0.0
		_refresh_dynamic()


func _make_hotspot(rect: Rect2, toggle: bool = false) -> Button:
	var b := Button.new()
	b.position = rect.position
	b.size = rect.size
	b.toggle_mode = toggle
	var empty := StyleBoxEmpty.new()
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(1.0, 0.90, 0.35, 0.18)
	hov.border_color = Color(1.0, 0.90, 0.35, 0.85)
	hov.set_border_width_all(1)
	var prs := StyleBoxFlat.new()
	prs.bg_color = Color(1.0, 0.82, 0.20, 0.30)
	prs.border_color = Color(1.0, 0.95, 0.45, 1.0)
	prs.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", prs)
	b.add_theme_stylebox_override("focus", empty)
	return b


func _make_compact_btn(text: String, font_sz: int = 11) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_sz)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.24, 0.17, 0.10, 0.95)
	st.border_color = Color(0.75, 0.60, 0.32, 0.95)
	st.set_border_width_all(1)
	st.set_content_margin_all(2)
	var st_h := st.duplicate()
	st_h.bg_color = Color(0.38, 0.26, 0.14, 0.98)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st_h)
	b.add_theme_stylebox_override("pressed", st_h)
	b.add_theme_color_override("font_color", Color(1.0, 0.95, 0.78))
	return b


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if GameData.ui_font != null:
		var th := Theme.new()
		th.default_font = GameData.ui_font
		th.default_font_size = 11
		root.theme = th
	add_child(root)

	# ============ 1. 顶部原版装饰条 (0, 0, 560x126) ============
	var top_tex := TextureRect.new()
	top_tex.position = Vector2(0, 0)
	top_tex.size = Vector2(560, 126)
	top_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_tex.texture = load("res://assets/sgby/ui/top_bar.png")
	root.add_child(top_tex)

	_msg_label = Label.new()
	_msg_label.position = Vector2(56, 8)
	_msg_label.size = Vector2(186, 20)
	_msg_label.clip_text = true
	_msg_label.add_theme_font_size_override("font_size", 11)
	_msg_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
	root.add_child(_msg_label)

	_date_label = Label.new()
	_date_label.position = Vector2(250, 8)
	_date_label.size = Vector2(132, 20)
	_date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_date_label.add_theme_font_size_override("font_size", 12)
	_date_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.50))
	root.add_child(_date_label)

	_focus_name_label = Label.new()
	_focus_name_label.position = Vector2(394, 8)
	_focus_name_label.size = Vector2(88, 20)
	_focus_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_focus_name_label.add_theme_font_size_override("font_size", 12)
	_focus_name_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85))
	root.add_child(_focus_name_label)

	_top_portrait = TextureRect.new()
	_top_portrait.position = Vector2(497, 8)
	_top_portrait.size = Vector2(56, 68)
	_top_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_top_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_top_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top_portrait)

	# 顶部太阳球位置点击可直接暂停/继续
	var btn_sun_pause := _make_hotspot(Rect2(10, 6, 36, 36))
	btn_sun_pause.tooltip_text = "暫停 / 繼續時間 (Space)"
	btn_sun_pause.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		GameState.toggle_pause()
	)
	root.add_child(btn_sun_pause)

	# ============ 2. 右上原版卫星小地图框架 (560, 0, 240x148) ============
	var mm_frame := TextureRect.new()
	mm_frame.position = Vector2(560, 0)
	mm_frame.size = Vector2(240, 148)
	mm_frame.texture = load("res://assets/sgby/ui/minimap_frame.png")
	root.add_child(mm_frame)

	_minimap = Minimap.new()
	_minimap.world_map = _world_map
	_minimap.position = Vector2(571, 6)
	_minimap.size = Vector2(161, 126)
	root.add_child(_minimap)

	# 卫星地图底部“地形开关”小按钮
	var btn_terrain := _make_hotspot(Rect2(692, 134, 40, 12))
	btn_terrain.tooltip_text = "衛星圖地形開關"
	btn_terrain.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_minimap.show_terrain = not _minimap.show_terrain
	)
	root.add_child(btn_terrain)

	# 右侧 4 大模式原版图标按钮：城池 / 作战 / 外交 / 系统
	var tab_ys := [6, 36, 66, 96]
	var tab_tips := ["城池視窗", "作戰視窗", "外交視窗", "系統視窗"]
	for i in range(4):
		var tb := _make_hotspot(Rect2(741, tab_ys[i], 49, 28))
		tb.tooltip_text = tab_tips[i]
		var t_idx: int = i
		tb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_switch_tab(t_idx)
		)
		root.add_child(tb)

	# 右下两个原版按钮：次城 (黄色箭头) 与 军旗
	var btn_next_c := _make_hotspot(Rect2(742, 124, 24, 20))
	btn_next_c.tooltip_text = "次城 (Tab)"
	btn_next_c.pressed.connect(func():
		if _world_map != null:
			_world_map.focus_next_player_castle()
	)
	root.add_child(btn_next_c)

	var btn_flag := _make_hotspot(Rect2(768, 124, 24, 20))
	btn_flag.tooltip_text = "插軍旗（設定部隊集結點）"
	btn_flag.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		GameState.placing_rally_flag = true
		GameState.push_log("請在地圖原野上按左鍵插下軍旗", Color(1.0, 0.90, 0.45))
	)
	root.add_child(btn_flag)

	# ============ 3. 右下 4 大功能窗口 (560, 148, 240x452) ============
	_build_castle_tab(root)
	_build_battle_tab(root)
	_build_diplomacy_tab(root)
	_build_system_tab(root)

	# ============ 4. 左下武将技快捷栏 ============
	_skill_bar = PanelContainer.new()
	_skill_bar.position = Vector2(6, 542)
	_skill_bar.size = Vector2(548, 52)
	var sst := StyleBoxFlat.new()
	sst.bg_color = Color(0.11, 0.08, 0.06, 0.92)
	sst.border_color = Color(0.80, 0.62, 0.28, 0.95)
	sst.set_border_width_all(2)
	sst.set_content_margin_all(4)
	_skill_bar.add_theme_stylebox_override("panel", sst)
	_skill_bar.visible = false
	root.add_child(_skill_bar)

	_skill_hbox = HBoxContainer.new()
	_skill_hbox.add_theme_constant_override("separation", 6)
	_skill_bar.add_child(_skill_hbox)

	# ============ 5. 胜负结算弹窗 ============
	_gameover_panel = PanelContainer.new()
	_gameover_panel.position = Vector2(180, 210)
	_gameover_panel.size = Vector2(360, 150)
	var gst := StyleBoxFlat.new()
	gst.bg_color = Color(0.12, 0.07, 0.05, 0.96)
	gst.border_color = Color(1.0, 0.85, 0.35, 1.0)
	gst.set_border_width_all(3)
	gst.set_content_margin_all(12)
	_gameover_panel.add_theme_stylebox_override("panel", gst)
	_gameover_panel.visible = false
	root.add_child(_gameover_panel)

	var gv := VBoxContainer.new()
	gv.alignment = BoxContainer.ALIGNMENT_CENTER
	_gameover_panel.add_child(gv)
	_gameover_lbl = Label.new()
	_gameover_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gameover_lbl.add_theme_font_size_override("font_size", 16)
	_gameover_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	gv.add_child(_gameover_lbl)
	var b_re := _make_compact_btn("返回主選單", 13)
	b_re.pressed.connect(func():
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)
	gv.add_child(b_re)


func _build_castle_tab(root: Control) -> void:
	_tab_castle = Control.new()
	_tab_castle.position = Vector2(560, 148)
	_tab_castle.size = Vector2(240, 452)
	root.add_child(_tab_castle)

	# 城池上半区：原版 panel_castle_top.png (240x100)
	var ctop := TextureRect.new()
	ctop.position = Vector2(0, 0)
	ctop.size = Vector2(240, 100)
	ctop.texture = load("res://assets/sgby/ui/panel_castle_top.png")
	_tab_castle.add_child(ctop)

	_castle_mayor_tex = TextureRect.new()
	_castle_mayor_tex.position = Vector2(12, 26)
	_castle_mayor_tex.size = Vector2(58, 68)
	_castle_mayor_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_castle_mayor_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tab_castle.add_child(_castle_mayor_tex)

	# 城池上半区中段快捷买卖粮按钮（对齐原版运输/交易槽）
	var b_buy := _make_compact_btn("買糧", 10)
	b_buy.position = Vector2(76, 30)
	b_buy.size = Vector2(44, 24)
	b_buy.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
			if c.buy_food(500):
				GameState.push_log("【%s】購入糧草 500" % c.castle_name)
			_refresh_castle()
	)
	_tab_castle.add_child(b_buy)

	var b_sell := _make_compact_btn("賣糧", 10)
	b_sell.position = Vector2(76, 58)
	b_sell.size = Vector2(44, 24)
	b_sell.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
			if c.sell_food(500):
				GameState.push_log("【%s】售出糧草 500" % c.castle_name)
			_refresh_castle()
	)
	_tab_castle.add_child(b_sell)

	# 右侧黑区显示原版 5 项实时数值：人口/金/糧/將士/待命兵
	_castle_nums_label = Label.new()
	_castle_nums_label.position = Vector2(146, 5)
	_castle_nums_label.size = Vector2(88, 92)
	_castle_nums_label.add_theme_font_size_override("font_size", 10)
	_castle_nums_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.78))
	_tab_castle.add_child(_castle_nums_label)

	# 城池子页切换条 (y=100, h=24)：內政 / 軍政 / 地牢 / 全軍出擊
	var sub_bar := HBoxContainer.new()
	sub_bar.position = Vector2(4, 101)
	sub_bar.size = Vector2(232, 24)
	sub_bar.add_theme_constant_override("separation", 3)
	_tab_castle.add_child(sub_bar)

	var sub_names := ["內政", "軍政", "地牢"]
	for i in range(3):
		var sb := _make_compact_btn(sub_names[i], 11)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var s_idx: int = i
		sb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_castle_sub = s_idx
			_refresh_castle()
		)
		sub_bar.add_child(sb)

	var b_all_out := _make_compact_btn("全出", 11)
	b_all_out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_all_out.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
			for g in c.garrison_generals.duplicate():
				c.dispatch_general(int(g["id"]))
			_refresh_castle()
	)
	sub_bar.add_child(b_all_out)

	# ---- 子页 A: 內政 (原版 panel_castle_politic.png: 240x312) ----
	_castle_politic_page = Control.new()
	_castle_politic_page.position = Vector2(0, 126)
	_castle_politic_page.size = Vector2(240, 326)
	_tab_castle.add_child(_castle_politic_page)

	var pol_bg := TextureRect.new()
	pol_bg.position = Vector2(0, 0)
	pol_bg.size = Vector2(240, 312)
	pol_bg.texture = load("res://assets/sgby/ui/panel_castle_politic.png")
	_castle_politic_page.add_child(pol_bg)

	_castle_gen_grid = GridContainer.new()
	_castle_gen_grid.columns = 4
	_castle_gen_grid.position = Vector2(8, 6)
	_castle_gen_grid.size = Vector2(204, 186)
	_castle_gen_grid.add_theme_constant_override("h_separation", 4)
	_castle_gen_grid.add_theme_constant_override("v_separation", 4)
	_castle_politic_page.add_child(_castle_gen_grid)

	# 底部 4 个原版内政槽（农业/商业/治安/征兵）：点击把当前选中城内武将指派进去！
	var roles := ["agri", "comm", "order", "recruit"]
	var role_xs := [10, 68, 126, 184]
	for i in range(4):
		var role_key: String = roles[i]
		var rx: float = role_xs[i]
		var img := TextureRect.new()
		img.position = Vector2(rx, 212)
		img.size = Vector2(48, 56)
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_castle_politic_page.add_child(img)
		_castle_slot_imgs[role_key] = img

		var lbl := Label.new()
		lbl.position = Vector2(rx - 2, 281)
		lbl.size = Vector2(54, 16)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.65))
		_castle_politic_page.add_child(lbl)
		_castle_slot_lbls[role_key] = lbl

		var hit := _make_hotspot(Rect2(rx, 210, 50, 80))
		hit.tooltip_text = "點擊指派目前選中武將負責此內務"
		hit.pressed.connect(func():
			var c := GameState.selected_castle as CastleEntity
			if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
				c.assign_role(role_key, _selected_castle_gid)
				_refresh_castle()
		)
		_castle_politic_page.add_child(hit)

	# 城内选中武将操作底栏 (y=307, h=19) 加深木色底衬
	var sel_bg := ColorRect.new()
	sel_bg.position = Vector2(0, 306)
	sel_bg.size = Vector2(240, 20)
	sel_bg.color = Color(0.14, 0.10, 0.06, 0.98)
	_castle_politic_page.add_child(sel_bg)

	_castle_sel_gen_lbl = Label.new()
	_castle_sel_gen_lbl.position = Vector2(4, 309)
	_castle_sel_gen_lbl.size = Vector2(126, 16)
	_castle_sel_gen_lbl.add_theme_font_size_override("font_size", 10)
	_castle_sel_gen_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.60))
	_castle_politic_page.add_child(_castle_sel_gen_lbl)

	var b_mayor := _make_compact_btn("太守", 10)
	b_mayor.position = Vector2(132, 308)
	b_mayor.size = Vector2(34, 18)
	b_mayor.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
			c.assign_role("mayor", _selected_castle_gid)
			_refresh_castle()
	)
	_castle_politic_page.add_child(b_mayor)

	var b_out := _make_compact_btn("出城", 10)
	b_out.position = Vector2(168, 308)
	b_out.size = Vector2(34, 18)
	b_out.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
			if c.dispatch_general(_selected_castle_gid):
				_selected_castle_gid = 0
				_refresh_castle()
	)
	_castle_politic_page.add_child(b_out)

	var b_rec := _make_compact_btn("徵兵", 10)
	b_rec.position = Vector2(204, 308)
	b_rec.size = Vector2(34, 18)
	b_rec.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
			var got: int = c.do_recruit(80)
			if got > 0:
				AudioManager.play_sfx("recruit")
				GameState.push_log("【%s】急募 %d 名新兵" % [c.castle_name, got])
			_refresh_castle()
	)
	_castle_politic_page.add_child(b_rec)

	# ---- 子页 B: 軍政（补兵/卸兵、令牌升级、军牌转职、组建6种原版小兵队） ----
	_castle_mil_page = PanelContainer.new()
	_castle_mil_page.position = Vector2(0, 126)
	_castle_mil_page.size = Vector2(240, 326)
	var mst := StyleBoxFlat.new()
	mst.bg_color = Color(0.16, 0.12, 0.08, 0.98)
	mst.border_color = Color(0.75, 0.58, 0.28, 1.0)
	mst.set_border_width_all(2)
	mst.set_content_margin_all(8)
	_castle_mil_page.add_theme_stylebox_override("panel", mst)
	_tab_castle.add_child(_castle_mil_page)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	_castle_mil_page.add_child(mv)

	_mil_sel_lbl = Label.new()
	_mil_sel_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_mil_sel_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.58))
	mv.add_child(_mil_sel_lbl)

	var g_act1 := HBoxContainer.new()
	mv.add_child(g_act1)
	var b_refill := _make_compact_btn("補滿士兵", 11)
	b_refill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_refill.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
			c.refill_general_troops(_selected_castle_gid)
			_refresh_castle()
	)
	g_act1.add_child(b_refill)

	var b_dismiss := _make_compact_btn("解除兵力", 11)
	b_dismiss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_dismiss.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
			c.dismiss_general_troops(_selected_castle_gid)
			_refresh_castle()
	)
	g_act1.add_child(b_dismiss)

	var g_act2 := HBoxContainer.new()
	mv.add_child(g_act2)
	var b_tok := _make_compact_btn("令牌升級(250金)", 11)
	b_tok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_tok.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
			if not c.token_level_up(_selected_castle_gid):
				GameState.push_log("經驗或金錢不足，無法使用令牌", Color(0.95, 0.65, 0.45))
			_refresh_castle()
	)
	g_act2.add_child(b_tok)

	var b_med := _make_compact_btn("軍牌轉職(350金)", 11)
	b_med.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_med.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and _selected_castle_gid > 0:
			if not c.medal_promote_soldier(_selected_castle_gid):
				GameState.push_log("該將已達最高階兵種或金錢不足", Color(0.95, 0.65, 0.45))
			_refresh_castle()
	)
	g_act2.add_child(b_med)

	var sq_lbl := Label.new()
	sq_lbl.text = "【成立小兵隊】（需待命兵50 / 120金）"
	sq_lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	mv.add_child(sq_lbl)

	var sq_grid := GridContainer.new()
	sq_grid.columns = 2
	sq_grid.add_theme_constant_override("h_separation", 6)
	sq_grid.add_theme_constant_override("v_separation", 6)
	mv.add_child(sq_grid)
	var squads := [
		["成立步兵隊", 19], ["成立槍兵隊", 20],
		["成立騎兵隊", 21], ["成立弓箭隊", 22],
		["成立水軍隊", 23], ["成立投石車(300金)", 24],
	]
	for item in squads:
		var sb := _make_compact_btn(str(item[0]), 11)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sid: int = int(item[1])
		sb.pressed.connect(func():
			var c := GameState.selected_castle as CastleEntity
			if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
				if c.spawn_small_squad(sid):
					GameState.push_log("【%s】成立 %s 出城！" % [c.castle_name, str(item[0])])
				else:
					GameState.push_log("待命士兵或金錢不足！", Color(0.95, 0.65, 0.45))
				_refresh_castle()
		)
		sq_grid.add_child(sb)

	# ---- 子页 C: 地牢（招降 / 释放 / 斩首） ----
	_castle_prison_page = PanelContainer.new()
	_castle_prison_page.position = Vector2(0, 126)
	_castle_prison_page.size = Vector2(240, 326)
	_castle_prison_page.add_theme_stylebox_override("panel", mst)
	_tab_castle.add_child(_castle_prison_page)

	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 8)
	_castle_prison_page.add_child(pv)

	var pt := Label.new()
	pt.text = "【城內陰暗地牢】"
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pt.add_theme_color_override("font_color", Color(1.0, 0.80, 0.45))
	pv.add_child(pt)

	_prison_portrait = TextureRect.new()
	_prison_portrait.custom_minimum_size = Vector2(90, 100)
	_prison_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_prison_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pv.add_child(_prison_portrait)

	_prison_info_lbl = Label.new()
	_prison_info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prison_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	pv.add_child(_prison_info_lbl)

	var p_nav := HBoxContainer.new()
	p_nav.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_child(p_nav)
	var b_next_p := _make_compact_btn("下一個囚犯", 11)
	b_next_p.pressed.connect(func():
		var c := GameState.selected_castle as CastleEntity
		if is_instance_valid(c) and not c.prisoners.is_empty():
			_selected_prisoner_idx = (_selected_prisoner_idx + 1) % c.prisoners.size()
			_refresh_castle()
	)
	p_nav.add_child(b_next_p)

	var p_acts := HBoxContainer.new()
	p_acts.add_theme_constant_override("separation", 6)
	pv.add_child(p_acts)
	for act_pair in [["招降", 0], ["釋放", 1], ["斬首", 2]]:
		var ab := _make_compact_btn(str(act_pair[0]), 12)
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mode_i: int = int(act_pair[1])
		ab.pressed.connect(func():
			var c := GameState.selected_castle as CastleEntity
			if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and not c.prisoners.is_empty():
				var idx := clampi(_selected_prisoner_idx, 0, c.prisoners.size() - 1)
				if mode_i == 0: c.prison_persuade(idx)
				elif mode_i == 1: c.prison_release(idx)
				else: c.prison_execute(idx)
				_refresh_castle()
		)
		p_acts.add_child(ab)


func _build_battle_tab(root: Control) -> void:
	_tab_battle = Control.new()
	_tab_battle.position = Vector2(560, 148)
	_tab_battle.size = Vector2(240, 452)
	root.add_child(_tab_battle)

	var bg := TextureRect.new()
	bg.position = Vector2(0, 0)
	bg.size = Vector2(240, 452)
	bg.texture = load("res://assets/sgby/ui/panel_battle.png")
	_tab_battle.add_child(bg)

	# 4x4 已框选武将头像格
	_battle_gen_grid = GridContainer.new()
	_battle_gen_grid.columns = 4
	_battle_gen_grid.position = Vector2(8, 6)
	_battle_gen_grid.size = Vector2(204, 226)
	_battle_gen_grid.add_theme_constant_override("h_separation", 4)
	_battle_gen_grid.add_theme_constant_override("v_separation", 4)
	_tab_battle.add_child(_battle_gen_grid)

	# 原版 編 / 1..6 / 解 按钮精准热区 (y=246, h=22)
	var b_bind := _make_hotspot(Rect2(10, 246, 26, 22), true)
	b_bind.tooltip_text = "編組：按此鍵後再按 1~6 編成兵團"
	b_bind.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		_binding_group_mode = not _binding_group_mode
	)
	_tab_battle.add_child(b_bind)

	for i in range(6):
		var slot: int = i + 1
		var gb := _make_hotspot(Rect2(40 + i * 28, 246, 26, 22))
		gb.tooltip_text = "兵團 %d" % slot
		gb.pressed.connect(func():
			if _world_map == null: return
			if _binding_group_mode:
				_world_map.assign_control_group(slot)
				_binding_group_mode = false
				b_bind.button_pressed = false
			else:
				_world_map.recall_control_group(slot)
		)
		_tab_battle.add_child(gb)

	var b_unbind := _make_hotspot(Rect2(208, 246, 24, 22))
	b_unbind.tooltip_text = "解散兵團"
	b_unbind.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		GameState.control_groups.clear()
		GameState.push_log("已解散全部兵團編組")
	)
	_tab_battle.add_child(b_unbind)

	# 原版 6 阵形图标热区 (y=276, h=32): 橫列 / 錐形 / 掩月 / 雙翼 / 方石 / 解散
	var f_tips := ["橫列陣", "錐形陣", "掩月陣", "雙翼陣", "方石陣", "解散陣形"]
	for i in range(6):
		var fb := _make_hotspot(Rect2(12 + i * 36, 276, 33, 32), true)
		fb.tooltip_text = f_tips[i]
		var idx: int = i
		fb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			GameState.active_formation = idx
			_refresh_battle()
		)
		_tab_battle.add_child(fb)
		_battle_form_btns.append(fb)

	# 原版 狀態 3 钮 (y=330, h=24): 攻擊 / 防禦 / 堅守
	for i in range(3):
		var sb := _make_hotspot(Rect2(80 + i * 50, 330, 48, 24), true)
		var idx: int = i
		sb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			for u in GameState.selected_armies:
				if is_instance_valid(u): u.stance = idx
			_refresh_battle()
		)
		_tab_battle.add_child(sb)
		_battle_stance_btns.append(sb)

	# 原版 撤退 3 钮 (y=366, h=24): 輕傷 / 重傷 / 死鬥
	for i in range(3):
		var rb := _make_hotspot(Rect2(80 + i * 50, 366, 48, 24), true)
		var idx: int = i
		rb.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			for u in GameState.selected_armies:
				if is_instance_valid(u): u.retreat_policy = idx
			_refresh_battle()
		)
		_tab_battle.add_child(rb)
		_battle_retreat_btns.append(rb)

	# 原版 巡邏 (130, 408) & 停止 (182, 408) + 左侧快捷【集結】【回城】
	var b_patrol := _make_hotspot(Rect2(130, 408, 48, 28))
	b_patrol.tooltip_text = "巡邏：點選後在地圖上按左鍵指定巡邏終點"
	b_patrol.pressed.connect(func():
		if _world_map != null and not GameState.selected_armies.is_empty():
			AudioManager.play_sfx("ui_click")
			_world_map.placing_patrol_target = true
			GameState.push_log("請在原野上按左鍵指定巡邏終點", Color(0.65, 0.90, 1.0))
	)
	_tab_battle.add_child(b_patrol)

	var b_stop := _make_hotspot(Rect2(182, 408, 48, 28))
	b_stop.tooltip_text = "停止行動"
	b_stop.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		for u in GameState.selected_armies:
			if is_instance_valid(u): u.command_stop()
	)
	_tab_battle.add_child(b_stop)

	var b_rally := _make_compact_btn("集結", 10)
	b_rally.position = Vector2(60, 412)
	b_rally.size = Vector2(32, 22)
	b_rally.pressed.connect(func():
		if GameState.rally_point != Vector2.ZERO:
			AudioManager.play_sfx("order_yes2")
			for u in GameState.selected_armies:
				if is_instance_valid(u): u.command_move(GameState.rally_point)
	)
	_tab_battle.add_child(b_rally)

	var b_home := _make_compact_btn("回城", 10)
	b_home.position = Vector2(94, 412)
	b_home.size = Vector2(32, 22)
	b_home.pressed.connect(func():
		AudioManager.play_sfx("order_yes")
		for u: ArmyUnit in GameState.selected_armies:
			if not is_instance_valid(u) or u.is_dead: continue
			var best: CastleEntity = null
			var best_d := INF
			for c in GameState.castles:
				if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
					var d := u.position.distance_to(c.position)
					if d < best_d: best_d = d; best = c
			if best != null: u.command_enter_castle(best)
	)
	_tab_battle.add_child(b_home)


func _build_diplomacy_tab(root: Control) -> void:
	_tab_diplomacy = Control.new()
	_tab_diplomacy.position = Vector2(560, 148)
	_tab_diplomacy.size = Vector2(240, 452)
	root.add_child(_tab_diplomacy)

	var bg := TextureRect.new()
	bg.position = Vector2(0, 0)
	bg.size = Vector2(240, 452)
	bg.texture = load("res://assets/sgby/ui/panel_diplomacy.png")
	_tab_diplomacy.add_child(bg)

	_dip_rows_vbox = VBoxContainer.new()
	_dip_rows_vbox.position = Vector2(10, 48)
	_dip_rows_vbox.size = Vector2(220, 396)
	_dip_rows_vbox.add_theme_constant_override("separation", 6)
	_tab_diplomacy.add_child(_dip_rows_vbox)


func _build_system_tab(root: Control) -> void:
	_tab_system = Control.new()
	_tab_system.position = Vector2(560, 148)
	_tab_system.size = Vector2(240, 452)
	root.add_child(_tab_system)

	var bg := TextureRect.new()
	bg.position = Vector2(0, 0)
	bg.size = Vector2(240, 452)
	bg.texture = load("res://assets/sgby/ui/panel_system.png")
	_tab_system.add_child(bg)

	# 精准对齐原版 6 个大按钮 (x=46, w=148, h=30)
	var b_save := _make_hotspot(Rect2(46, 62, 148, 30))
	b_save.pressed.connect(func(): GameState.save_game_to_disk())
	_tab_system.add_child(b_save)

	var b_load := _make_hotspot(Rect2(46, 98, 148, 30))
	b_load.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		if _world_map != null and GameState.has_save_file():
			_world_map.load_from_save()
		else:
			GameState.push_log("尚無本機存檔", Color(0.95, 0.72, 0.45))
	)
	_tab_system.add_child(b_load)

	var b_hint := _make_hotspot(Rect2(46, 134, 148, 30))
	b_hint.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		GameState.push_log("任務目標：發展內政與軍團，攻克全國所有敵方城池！", Color(1.0, 0.90, 0.45))
	)
	_tab_system.add_child(b_hint)

	var b_restart := _make_hotspot(Rect2(46, 170, 148, 30))
	b_restart.pressed.connect(func():
		AudioManager.play_sfx("battle_start")
		if _world_map != null:
			_world_map.load_scenario(GameState.current_scenario_id, GameState.player_faction_id)
	)
	_tab_system.add_child(b_restart)

	var b_menu := _make_hotspot(Rect2(46, 206, 148, 30))
	b_menu.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
	)
	_tab_system.add_child(b_menu)

	var b_quit := _make_hotspot(Rect2(46, 242, 148, 30))
	b_quit.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		get_tree().quit()
	)
	_tab_system.add_child(b_quit)

	# 原版音乐/音效开关复选框 (y=302)
	var b_music := _make_hotspot(Rect2(44, 302, 70, 28))
	b_music.pressed.connect(func():
		AudioManager.set_music_enabled(not AudioManager.music_enabled)
		_refresh_system_labels()
	)
	_tab_system.add_child(b_music)

	_sys_music_lbl = Label.new()
	_sys_music_lbl.position = Vector2(50, 308)
	_sys_music_lbl.add_theme_color_override("font_color", Color(0.45, 1.0, 0.55))
	_tab_system.add_child(_sys_music_lbl)

	var b_sfx := _make_hotspot(Rect2(128, 302, 70, 28))
	b_sfx.pressed.connect(func():
		AudioManager.set_sfx_enabled(not AudioManager.sfx_enabled)
		_refresh_system_labels()
	)
	_tab_system.add_child(b_sfx)

	_sys_sfx_lbl = Label.new()
	_sys_sfx_lbl.position = Vector2(134, 308)
	_sys_sfx_lbl.add_theme_color_override("font_color", Color(0.45, 1.0, 0.55))
	_tab_system.add_child(_sys_sfx_lbl)

	# 原版时间流速 - / + 按钮 (y=402)
	var b_slow := _make_hotspot(Rect2(80, 400, 20, 24))
	b_slow.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		GameState.set_speed(maxf(0.5, GameState.speed_mult * 0.5))
		_refresh_system_labels()
	)
	_tab_system.add_child(b_slow)

	var b_fast := _make_hotspot(Rect2(198, 400, 20, 24))
	b_fast.pressed.connect(func():
		AudioManager.play_sfx("ui_click")
		GameState.set_speed(minf(4.0, GameState.speed_mult * 2.0))
		_refresh_system_labels()
	)
	_tab_system.add_child(b_fast)

	_sys_speed_lbl = Label.new()
	_sys_speed_lbl.position = Vector2(104, 404)
	_sys_speed_lbl.size = Vector2(92, 18)
	_sys_speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sys_speed_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	_tab_system.add_child(_sys_speed_lbl)


func _switch_tab(tab: int) -> void:
	_active_tab = tab
	_tab_castle.visible = (tab == RightTab.CASTLE)
	_tab_battle.visible = (tab == RightTab.BATTLE)
	_tab_diplomacy.visible = (tab == RightTab.DIPLOMACY)
	_tab_system.visible = (tab == RightTab.SYSTEM)
	_refresh_all()


func _on_selection_changed() -> void:
	if not GameState.selected_armies.is_empty():
		_active_tab = RightTab.BATTLE
	elif is_instance_valid(GameState.selected_castle):
		_active_tab = RightTab.CASTLE
		_selected_castle_gid = 0
		_selected_prisoner_idx = 0
	_switch_tab(_active_tab)


func _on_day_passed(_y: int, _m: int, _d: int) -> void:
	_refresh_dynamic()


func _on_speed_changed(_mult: float, _paused: bool) -> void:
	_refresh_dynamic()
	_refresh_system_labels()


func _on_log_message(text: String, color: Color) -> void:
	_msg_label.text = text
	_msg_label.add_theme_color_override("font_color", color)


func _on_game_over(_victory: bool, message: String) -> void:
	_gameover_lbl.text = message
	_gameover_panel.visible = true


func _refresh_all() -> void:
	_refresh_dynamic()
	_refresh_castle()
	_refresh_battle()
	_refresh_diplomacy()
	_refresh_system_labels()


func _refresh_dynamic() -> void:
	var spd_str := "暫停" if GameState.paused else ("%dx" % int(round(GameState.speed_mult)) if GameState.speed_mult >= 1.0 else "0.5x")
	_date_label.text = "%d年%02d月%02d日 [%s]" % [GameState.year, GameState.month, GameState.day, spd_str]

	if not GameState.selected_armies.is_empty() and is_instance_valid(GameState.selected_armies[0]):
		var u: ArmyUnit = GameState.selected_armies[0]
		_focus_name_label.text = "%s Lv%d" % [u.general_name, u.level]
		_top_portrait.texture = GameData.get_head_texture(u.portrait_id) if not u.is_squad else GameData.get_icon_texture(1)
	elif is_instance_valid(GameState.selected_castle):
		var c := GameState.selected_castle as CastleEntity
		_focus_name_label.text = c.castle_name
		var mg := c.find_general(c.mayor_general_id)
		_top_portrait.texture = GameData.get_head_texture(int(mg.get("portrait_id", 1))) if not mg.is_empty() else null
		_update_castle_nums(c)


func _update_castle_nums(c: CastleEntity) -> void:
	var ps := "+" if c.last_pop_delta >= 0 else ""
	var gs := "+" if c.last_gold_delta >= 0 else ""
	var fs := "+" if c.last_food_delta >= 0 else ""
	_castle_nums_label.text = "%d/%s%d\n%d/%s%d\n%d/%s%d\n%d將 / 城防%d\n%d / %d" % [
		int(c.population), ps, c.last_pop_delta,
		int(c.gold), gs, c.last_gold_delta,
		int(c.food), fs, c.last_food_delta,
		c.garrison_generals.size(), int(c.castle_hp),
		c.reserve_soldiers, c.reserve_max
	]


func _refresh_castle() -> void:
	var c := GameState.selected_castle as CastleEntity
	if c == null or not is_instance_valid(c):
		return
	_update_castle_nums(c)
	var mg := c.find_general(c.mayor_general_id)
	_castle_mayor_tex.texture = GameData.get_head_texture(int(mg.get("portrait_id", 0))) if not mg.is_empty() else null

	_castle_politic_page.visible = (_castle_sub == CastleSubTab.POLITIC)
	_castle_mil_page.visible = (_castle_sub == CastleSubTab.MILITARY)
	_castle_prison_page.visible = (_castle_sub == CastleSubTab.PRISON)

	# 刷新 4x3 城内武将原版头像格
	for ch in _castle_gen_grid.get_children():
		ch.queue_free()

	if _selected_castle_gid == 0 and not c.garrison_generals.is_empty():
		_selected_castle_gid = int(c.garrison_generals[0]["id"])

	for g in c.garrison_generals:
		var gid := int(g["id"])
		var card := _make_portrait_card(
			int(g.get("portrait_id", 1)),
			str(g["name"]),
			c.is_general_working(gid),
			gid == _selected_castle_gid,
			float(g["hp"]) / maxf(1.0, float(g["max_hp"]))
		)
		card.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_selected_castle_gid = gid
			_refresh_castle()
		)
		_castle_gen_grid.add_child(card)

	# 刷新 4 个内政槽头像与实时进度
	var slot_gids := {
		"agri": c.slot_agri_gid, "comm": c.slot_comm_gid,
		"order": c.slot_order_gid, "recruit": c.slot_recruit_gid,
	}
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
		_mil_sel_lbl.text = "選中：%s (Lv.%d %s)\n武:%d 智:%d 統:%d 兵:%d/%d 經驗:%d" % [
			str(sel_g["name"]), int(sel_g["level"]), sname,
			int(sel_g["force"]), int(sel_g["intellect"]), int(sel_g["leadership"]),
			int(sel_g["troops"]), int(sel_g["max_troops"]), int(sel_g["exp"])
		]
	else:
		_castle_sel_gen_lbl.text = "城內無駐守將領"
		_mil_sel_lbl.text = "（城內無選中武將，仍可直接成立小兵隊）"

	# 地牢页刷新
	if c.prisoners.is_empty():
		_prison_portrait.texture = null
		_prison_info_lbl.text = "目前地牢空無一人。\n戰場上擊敗敵將有高機率將其生擒押入地牢！"
	else:
		var pi := clampi(_selected_prisoner_idx, 0, c.prisoners.size() - 1)
		var p: Dictionary = c.prisoners[pi]
		_prison_portrait.texture = GameData.get_head_texture(int(p.get("portrait_id", 1)))
		_prison_info_lbl.text = "囚犯 %d/%d：%s\n武:%d 智:%d 統:%d 忠誠:%d" % [
			pi + 1, c.prisoners.size(), str(p["name"]),
			int(p["force"]), int(p["intellect"]), int(p["leadership"]), int(p["loyalty"])
		]


func _refresh_battle() -> void:
	for ch in _battle_gen_grid.get_children():
		ch.queue_free()
	for ch in _skill_hbox.get_children():
		ch.queue_free()

	var valid: Array = []
	for u in GameState.selected_armies:
		if is_instance_valid(u) and not u.is_dead:
			valid.append(u)

	_skill_bar.visible = not valid.is_empty()
	for i in range(_battle_form_btns.size()):
		(_battle_form_btns[i] as Button).button_pressed = (GameState.active_formation == i)

	if valid.is_empty():
		return

	var lead: ArmyUnit = valid[0]
	for i in range(_battle_stance_btns.size()):
		(_battle_stance_btns[i] as Button).button_pressed = (lead.stance == i)
	for i in range(_battle_retreat_btns.size()):
		(_battle_retreat_btns[i] as Button).button_pressed = (lead.retreat_policy == i)

	for u: ArmyUnit in valid.slice(0, 16):
		var card := _make_portrait_card(
			u.portrait_id,
			u.general_name,
			"%d兵" % u.troops,
			u == lead,
			u.hp / maxf(1.0, u.max_hp)
		)
		card.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			GameState.select_armies([u])
			if _world_map != null:
				_world_map.jump_camera_to(u.position)
		)
		_battle_gen_grid.add_child(card)

	# 左下角原版武将技栏
	var info := Label.new()
	info.text = "%s\n法:%d/%d" % [lead.general_name, int(lead.mp), int(lead.max_mp)]
	info.add_theme_font_size_override("font_size", 11)
	info.add_theme_color_override("font_color", Color(0.65, 0.90, 1.0))
	_skill_hbox.add_child(info)

	var unlocked := GameData.get_general_unlocked_magics(lead.general_data, lead.level)
	if unlocked.is_empty():
		var nl := Label.new()
		nl.text = "（此部隊無武將技，可用小兵隊協同主將衝陣）"
		_skill_hbox.add_child(nl)
	else:
		for m in unlocked:
			var mb := _make_compact_btn("%s\n法%d" % [str(m["name"]), int(m["mp_cost"])], 10)
			var m_copy: Dictionary = m
			mb.pressed.connect(func():
				AudioManager.play_sfx("ui_click")
				if not is_instance_valid(lead) or lead.is_dead: return
				var skey := str(m_copy.get("skill_key", ""))
				if int(m_copy["target_side"]) == 2 or skey == "ultimate":
					lead.cast_magic(m_copy, lead.position)
				else:
					GameState.start_casting(lead, m_copy)
			)
			_skill_hbox.add_child(mb)


func _refresh_diplomacy() -> void:
	for ch in _dip_rows_vbox.get_children():
		ch.queue_free()

	for fid in [1, 2, 3, 4, 5, 6, 7]:
		if fid == GameState.player_faction_id:
			continue
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(216, 48)
		row.add_theme_constant_override("separation", 4)

		var fac: Dictionary = GameData.factions_by_id.get(fid, {})
		var lid := int(fac.get("leader_id", 1))
		var lg: Dictionary = GameData.generals_by_id.get(lid, {})
		var head := TextureRect.new()
		head.custom_minimum_size = Vector2(36, 42)
		head.texture = GameData.get_head_texture(int(lg.get("portrait_id", 1)))
		head.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		head.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(head)

		var cnt := 0
		for c in GameState.castles:
			if is_instance_valid(c) and c.faction_id == fid: cnt += 1
		var st := GameState.get_dip_status(GameState.player_faction_id, fid)
		var st_txt: String = ["交戰", "停戰", "同盟"][st]
		var lbl := Label.new()
		lbl.text = "%s(%d城)\n%s 友好:%d" % [GameData.get_faction_name(fid), cnt, st_txt, GameState.get_dip_relation(GameState.player_faction_id, fid)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78))
		row.add_child(lbl)

		var f_id: int = fid
		if st == GameState.DipStatus.WAR:
			var bt := _make_compact_btn("停戰", 10)
			bt.pressed.connect(func():
				AudioManager.play_sfx("ui_click")
				GameState.set_dip_status(GameState.player_faction_id, f_id, GameState.DipStatus.TRUCE, 15)
				GameState.push_log("與【%s】達成停戰協議！" % GameData.get_faction_name(f_id), Color(0.65, 1.0, 0.72))
			)
			row.add_child(bt)
		elif st == GameState.DipStatus.TRUCE:
			var ba := _make_compact_btn("結盟", 10)
			ba.pressed.connect(func():
				AudioManager.play_sfx("level_up")
				GameState.set_dip_status(GameState.player_faction_id, f_id, GameState.DipStatus.ALLY, 25)
				GameState.push_log("與【%s】正式結為同盟！" % GameData.get_faction_name(f_id), Color(0.55, 0.92, 1.0))
			)
			row.add_child(ba)
		if st != GameState.DipStatus.WAR:
			var bw := _make_compact_btn("宣戰", 10)
			bw.pressed.connect(func():
				AudioManager.play_sfx("battle_start")
				GameState.set_dip_status(GameState.player_faction_id, f_id, GameState.DipStatus.WAR, -30)
				GameState.push_log("向【%s】正式宣戰！" % GameData.get_faction_name(f_id), Color(1.0, 0.45, 0.40))
			)
			row.add_child(bw)

		_dip_rows_vbox.add_child(row)


func _refresh_system_labels() -> void:
	_sys_music_lbl.text = "開" if AudioManager.music_enabled else "關"
	_sys_sfx_lbl.text = "開" if AudioManager.sfx_enabled else "關"
	_sys_speed_lbl.text = "流速 %.1fx" % GameState.speed_mult


func _make_portrait_card(pid: int, title: String, badge: String, selected: bool, hp_ratio: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(46, 54)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.06, 0.05, 0.95)
	st.border_color = Color(1.0, 0.90, 0.30, 1.0) if selected else Color(0.55, 0.42, 0.22, 0.9)
	st.set_border_width_all(2 if selected else 1)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st)
	b.add_theme_stylebox_override("pressed", st)

	var tex := TextureRect.new()
	tex.position = Vector2(2, 2)
	tex.size = Vector2(42, 38)
	tex.texture = GameData.get_head_texture(pid)
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tex)

	var hp_bg := ColorRect.new()
	hp_bg.position = Vector2(2, 41)
	hp_bg.size = Vector2(42, 3)
	hp_bg.color = Color(0.15, 0.05, 0.05)
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hp_bg)

	var hp_fg := ColorRect.new()
	hp_fg.position = Vector2(2, 41)
	hp_fg.size = Vector2(42.0 * clampf(hp_ratio, 0.0, 1.0), 3)
	hp_fg.color = Color(0.30, 0.95, 0.42)
	hp_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hp_fg)

	var nl := Label.new()
	nl.text = title
	nl.position = Vector2(1, 43)
	nl.size = Vector2(44, 12)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nl.add_theme_font_size_override("font_size", 9)
	nl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(nl)

	if badge != "":
		var bl := Label.new()
		bl.text = badge
		bl.position = Vector2(2, 1)
		bl.add_theme_font_size_override("font_size", 8)
		bl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.25))
		bl.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		bl.add_theme_constant_override("outline_size", 2)
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bl)
	return b
