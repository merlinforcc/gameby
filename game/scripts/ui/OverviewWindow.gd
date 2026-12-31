extends PanelContainer
class_name OverviewWindow
## M3 高清「全国城池总表」「全国武将总表」与「武将详细资料卡」弹窗（支持排序与一键定位跳转）

signal focus_world_pos_requested(pos: Vector2, castle: CastleEntity)

var _mode: String = "castles"  # "castles" | "generals"
var _sort_key: String = "force"
var _title_lbl: Label
var _list_vbox: VBoxContainer
var _sort_hbox: HBoxContainer
var _detail_panel: PanelContainer
var _detail_portrait: TextureRect
var _detail_name: Label
var _detail_body: RichTextLabel


func _ready() -> void:
	anchor_left = 0.06
	anchor_right = 0.74
	anchor_top = 0.10
	anchor_bottom = 0.88
	visible = false
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.10, 0.08, 0.06, 0.96)
	st.border_color = Color(0.84, 0.68, 0.36, 0.96)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(12)
	add_theme_stylebox_override("panel", st)
	_build()


func _btn(txt: String, fsz: int = 12) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", fsz)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.20, 0.15, 0.10, 0.94)
	st.border_color = Color(0.70, 0.56, 0.30, 0.9)
	st.set_border_width_all(1)
	st.set_corner_radius_all(4)
	st.set_content_margin_all(5)
	b.add_theme_stylebox_override("normal", st)
	var st_h := st.duplicate()
	st_h.bg_color = Color(0.32, 0.22, 0.14, 0.98)
	st_h.border_color = Color(0.98, 0.84, 0.44, 1.0)
	b.add_theme_stylebox_override("hover", st_h)
	b.add_theme_color_override("font_color", Color(0.98, 0.94, 0.82))
	return b


func _build() -> void:
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	add_child(root_v)

	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 10)
	root_v.add_child(top_h)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 18)
	_title_lbl.add_theme_color_override("font_color", Color(0.99, 0.88, 0.52))
	top_h.add_child(_title_lbl)

	var b_castles := _btn("全國城池", 13)
	b_castles.pressed.connect(func(): open_mode("castles"))
	top_h.add_child(b_castles)

	var b_gens := _btn("全國武將", 13)
	b_gens.pressed.connect(func(): open_mode("generals"))
	top_h.add_child(b_gens)

	var b_close := _btn("關 閉", 13)
	b_close.pressed.connect(func(): visible = false)
	top_h.add_child(b_close)

	_sort_hbox = HBoxContainer.new()
	_sort_hbox.add_theme_constant_override("separation", 6)
	root_v.add_child(_sort_hbox)

	var body_h := HBoxContainer.new()
	body_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_theme_constant_override("separation", 10)
	root_v.add_child(body_h)

	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_h.add_child(sc)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 4)
	sc.add_child(_list_vbox)

	# 右侧：武将详细资料卡
	_detail_panel = PanelContainer.new()
	_detail_panel.custom_minimum_size = Vector2(255, 0)
	var dst := StyleBoxFlat.new()
	dst.bg_color = Color(0.14, 0.11, 0.08, 0.96)
	dst.border_color = Color(0.74, 0.60, 0.32, 0.9)
	dst.set_border_width_all(1)
	dst.set_corner_radius_all(5)
	dst.set_content_margin_all(10)
	_detail_panel.add_theme_stylebox_override("panel", dst)
	body_h.add_child(_detail_panel)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	_detail_panel.add_child(dv)

	_detail_portrait = TextureRect.new()
	_detail_portrait.custom_minimum_size = Vector2(180, 180)
	_detail_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dv.add_child(_detail_portrait)

	_detail_name = Label.new()
	_detail_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_name.add_theme_font_size_override("font_size", 18)
	_detail_name.add_theme_color_override("font_color", Color(0.99, 0.88, 0.50))
	dv.add_child(_detail_name)

	_detail_body = RichTextLabel.new()
	_detail_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_body.bbcode_enabled = true
	_detail_body.fit_content = false
	_detail_body.add_theme_font_size_override("normal_font_size", 12)
	_detail_body.add_theme_color_override("default_color", Color(0.95, 0.91, 0.80))
	dv.add_child(_detail_body)


func open_mode(mode: String) -> void:
	_mode = mode
	visible = true
	if _mode == "castles":
		_sort_key = "faction"
	else:
		_sort_key = "force"
	_rebuild_sort_bar()
	refresh()


func _rebuild_sort_bar() -> void:
	for ch in _sort_hbox.get_children():
		ch.queue_free()
	var lbl := Label.new()
	lbl.text = "排序："
	lbl.add_theme_color_override("font_color", Color(0.92, 0.84, 0.62))
	_sort_hbox.add_child(lbl)
	var keys: Array = (
		[["faction", "按勢力"], ["pop", "按人口"], ["gold", "按金錢"], ["food", "按糧草"], ["gens", "按將領數"]]
		if _mode == "castles" else
		[["force", "按武力"], ["intellect", "按智力"], ["leadership", "按統御"], ["level", "按等級"], ["faction", "按勢力"]]
	)
	for item in keys:
		var k: String = str(item[0])
		var b := _btn(str(item[1]), 11)
		b.pressed.connect(func():
			AudioManager.play_sfx("ui_click")
			_sort_key = k
			refresh()
		)
		_sort_hbox.add_child(b)


func refresh() -> void:
	if not visible:
		return
	for ch in _list_vbox.get_children():
		ch.queue_free()

	if _mode == "castles":
		_title_lbl.text = "全 國 城 池 總 表（共 %d 城・點擊定位）" % GameState.castles.size()
		_detail_panel.visible = false
		var arr: Array = []
		for c in GameState.castles:
			if is_instance_valid(c):
				arr.append(c)
		arr.sort_custom(func(a: CastleEntity, b: CastleEntity):
			match _sort_key:
				"pop": return a.population > b.population
				"gold": return a.gold > b.gold
				"food": return a.food > b.food
				"gens": return a.garrison_generals.size() > b.garrison_generals.size()
				_: return a.faction_id < b.faction_id
		)
		for c: CastleEntity in arr:
			var row := _btn("【%s】%s (規模%d)  |  城防:%d  人口:%d  金:%d  糧:%d  將:%d" % [
				GameData.get_faction_name(c.faction_id), c.castle_name, c.scale_level,
				int(c.castle_hp), int(c.population), int(c.gold), int(c.food), c.garrison_generals.size()
			], 12)
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.add_theme_color_override("font_color", GameData.get_faction_color(c.faction_id).lightened(0.45))
			var target_c := c
			row.pressed.connect(func():
				AudioManager.play_sfx("ui_click")
				focus_world_pos_requested.emit(target_c.position, target_c)
				visible = false
			)
			_list_vbox.add_child(row)
	else:
		_detail_panel.visible = true
		var rows: Array = []
		for c in GameState.castles:
			if not is_instance_valid(c): continue
			for g in c.garrison_generals:
				rows.append({"g": g, "fid": c.faction_id, "loc": c.castle_name, "pos": c.position, "castle": c})
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and not u.is_squad:
				u._sync_back_to_dict()
				rows.append({"g": u.general_data, "fid": u.faction_id, "loc": "原野出征", "pos": u.position, "castle": null})
		_title_lbl.text = "全 國 武 將 總 表（共 %d 將・點擊查閱詳情）" % rows.size()
		rows.sort_custom(func(a: Dictionary, b: Dictionary):
			var ga: Dictionary = a["g"]
			var gb: Dictionary = b["g"]
			match _sort_key:
				"intellect": return int(gb.get("intellect", 0)) < int(ga.get("intellect", 0))
				"leadership": return int(gb.get("leadership", 0)) < int(ga.get("leadership", 0))
				"level": return int(gb.get("level", 1)) < int(ga.get("level", 1))
				"faction": return int(a["fid"]) < int(b["fid"])
				_: return int(gb.get("force", 0)) < int(ga.get("force", 0))
		)
		if not rows.is_empty():
			_show_general_detail(rows[0])
		for rec in rows:
			var g: Dictionary = rec["g"]
			var fid: int = int(rec["fid"])
			var row := _btn("【%s】%s  Lv.%d  武:%d  智:%d  統:%d  兵:%d  (%s)" % [
				GameData.get_faction_name(fid), str(g["name"]), int(g.get("level", 1)),
				int(g.get("force", 60)), int(g.get("intellect", 60)), int(g.get("leadership", 60)),
				int(g.get("troops", 50)), str(rec["loc"])
			], 12)
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.add_theme_color_override("font_color", GameData.get_faction_color(fid).lightened(0.45))
			var captured_rec: Dictionary = rec
			row.pressed.connect(func():
				AudioManager.play_sfx("ui_click")
				_show_general_detail(captured_rec)
			)
			_list_vbox.add_child(row)


func _show_general_detail(rec: Dictionary) -> void:
	var g: Dictionary = rec["g"]
	var fid: int = int(rec["fid"])
	_detail_portrait.texture = GameData.get_head_texture(int(g.get("portrait_id", 1)))
	_detail_name.text = "%s（%s）" % [str(g["name"]), GameData.get_faction_name(fid)]
	var sname := str(GameData.get_soldier(int(g.get("soldier_id", 0))).get("name", "步兵"))
	var lines := PackedStringArray([
		"[color=#F5DF8A]所在：[/color]%s   [color=#F5DF8A]兵種：[/color]%s" % [str(rec["loc"]), sname],
		"[color=#F5DF8A]等級：[/color]Lv.%d   [color=#F5DF8A]經驗：[/color]%d" % [int(g.get("level", 1)), int(g.get("exp", 0))],
		"[color=#F5DF8A]武力：[/color]%d   [color=#F5DF8A]智力：[/color]%d   [color=#F5DF8A]統御：[/color]%d" % [int(g.get("force", 60)), int(g.get("intellect", 60)), int(g.get("leadership", 60))],
		"[color=#F5DF8A]忠誠：[/color]%d   [color=#F5DF8A]兵力：[/color]%d/%d" % [int(g.get("loyalty", 85)), int(g.get("troops", 50)), int(g.get("max_troops", 50))],
		"",
		"[color=#F5DF8A]武將技解鎖樹：[/color]",
	])
	var skills: Dictionary = g.get("skills", {})
	var lv := int(g.get("level", 1))
	for sk in skills.keys():
		var req := int(skills[sk])
		if req > 0 and GameData.magics_by_key.has(sk):
			var mn := str(GameData.magics_by_key[sk]["name"])
			if lv >= req:
				lines.append("  [color=#7BF29A]✔ %s (Lv.%d 已習得)[/color]" % [mn, req])
			else:
				lines.append("  [color=#8A8272]○ %s (Lv.%d 解鎖)[/color]" % [mn, req])
	_detail_body.text = "\n".join(lines)
