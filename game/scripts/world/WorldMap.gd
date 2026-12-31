extends Node2D
class_name WorldMap
## M1 升级版主世界控制器：
## - 16:9 现代宽屏视口适配（右侧 316px 宣纸卷轴面板，左侧开阔水墨山川大地图）
## - 为全部 38 城生成四周独立可攻破/可修建城门 (GateEntity)
## - 支持“修建模式”点击破损城门或城池修补、A* 陆水寻路与自动入水换船

const CASTLE_SCENE := preload("res://scenes/world/CastleEntity.tscn")
const ARMY_SCENE := preload("res://scenes/world/ArmyUnit.tscn")

@onready var terrain: Node2D = $MapTerrain
@onready var entities_root: Node2D = $Entities
@onready var camera: Camera2D = $Camera2D
@onready var ai_controller: FactionAI = $FactionAI
@onready var hud: CanvasLayer = $HUD

var gates_list: Array = []     # Array[GateEntity]
var convoys: Array = []        # Array[MerchantUnit]
var bandit_camps: Array = []   # Array[BanditCamp]
var _dragging_box: bool = false
var _box_start_world: Vector2 = Vector2.ZERO
var _box_end_world: Vector2 = Vector2.ZERO
var _panning_mmb: bool = false
var _last_mouse_screen: Vector2 = Vector2.ZERO
var _next_castle_cycle_idx: int = 0
var _spawn_slot_counter: int = 0

var placing_patrol_target: bool = false
var repair_mode: bool = false
var _shake_intensity: float = 0.0
var _shake_timer: float = 0.0

const CAM_PAN_SPEED := 760.0
const MIN_ZOOM := 0.42
const MAX_ZOOM := 1.60
const RIGHT_PANEL_WIDTH := 316.0
const TOP_BAR_HEIGHT := 46.0


func _ready() -> void:
	_update_camera_offset()
	CursorManager.set_cursor("default")
	GameState.camera_shake_requested.connect(_on_camera_shake)
	GameState.day_passed.connect(_on_world_day_passed)
	GameState.month_passed.connect(_on_world_month_passed)
	AudioManager.play_bgm("bgm_main")
	if GameState.pending_load_save and GameState.has_save_file(GameState.pending_load_slot):
		GameState.pending_load_save = false
		load_from_save(GameState.pending_load_slot)
	else:
		load_scenario(GameState.current_scenario_id, GameState.player_faction_id)


func _on_camera_shake(intensity: float, duration: float) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_timer = maxf(_shake_timer, duration)


func _update_camera_offset() -> void:
	# 让相机焦点居中在左侧开阔主地图视口，并叠加屏幕震动
	var base := Vector2(RIGHT_PANEL_WIDTH * 0.5, -TOP_BAR_HEIGHT * 0.5)
	if _shake_timer > 0.0:
		camera.offset = base + Vector2(randf_range(-_shake_intensity, _shake_intensity), randf_range(-_shake_intensity, _shake_intensity))
	else:
		camera.offset = base


func load_scenario(scenario_id: String, chosen_player_fid: int = -1) -> void:
	var chosen: Dictionary = {}
	for sc in GameData.scenarios:
		if str(sc.get("id", "")) == scenario_id:
			chosen = sc
			break
	if chosen.is_empty() and not GameData.scenarios.is_empty():
		chosen = GameData.scenarios[-1]

	for child in entities_root.get_children():
		child.queue_free()
	gates_list.clear()
	convoys.clear()
	bandit_camps.clear()
	NavSystem.clear_gates()

	GameState.reset_for_scenario(chosen, chosen_player_fid)
	_spawn_slot_counter = 0
	repair_mode = false
	placing_patrol_target = false

	var setup_by_cid: Dictionary = {}
	for item in chosen.get("castle_setups", []):
		setup_by_cid[int(item["castle_id"])] = item

	var include_all := bool(chosen.get("include_all_valid_castles", true))
	var first_player_castle: CastleEntity = null
	var castles_by_cid: Dictionary = {}

	for cid in GameData.castles_by_id.keys():
		var c_data: Dictionary = GameData.castles_by_id[cid]
		if not bool(c_data.get("has_valid_pos", false)):
			continue
		if not include_all and not setup_by_cid.has(int(cid)):
			continue

		var owner_fid := 0
		var gen_ids: Array = []
		if setup_by_cid.has(int(cid)):
			owner_fid = int(setup_by_cid[int(cid)].get("faction_id", 0))
			gen_ids = setup_by_cid[int(cid)].get("generals", [])

		var castle: CastleEntity = CASTLE_SCENE.instantiate()
		entities_root.add_child(castle)
		castle.setup_from_data(c_data, owner_fid, gen_ids)
		castle.spawn_army_requested.connect(_on_castle_spawn_army)
		GameState.castles.append(castle)
		castles_by_cid[int(cid)] = castle

		if owner_fid == GameState.player_faction_id and first_player_castle == null:
			first_player_castle = castle

	# 生成全部城池的四向独立城门实体并注册到 NavSystem
	for g_meta in NavSystem.gates_meta:
		var cid := int(g_meta.get("castle_id", 0))
		if castles_by_cid.has(cid):
			var castle: CastleEntity = castles_by_cid[cid]
			var gate := GateEntity.new()
			entities_root.add_child(gate)
			gate.setup(g_meta, castle)
			castle.register_gate(gate)
			gates_list.append(gate)

	if first_player_castle != null:
		camera.position = first_player_castle.position
		camera.zoom = Vector2(0.86, 0.86)
		GameState.rally_point = first_player_castle.position + Vector2(-190, 275)
		var auto_out := 0
		for g in first_player_castle.garrison_generals.duplicate():
			if int(g["id"]) != first_player_castle.mayor_general_id and auto_out < 2:
				if first_player_castle.dispatch_general(int(g["id"])):
					auto_out += 1
		GameState.select_castle(first_player_castle)
	else:
		camera.position = Vector2(2520.0, 4660.0)

	_spawn_world_caravans_and_camps()
	# 预跳过早于当前剧本起始年份的过往历史事件，确保名将按当前时代之后的年份自然逐年登场
	var start_ord := GameState.year * 10000 + GameState.month * 100 + GameState.day
	for ev in GameData.history_events:
		var ev_ord := int(ev.get("year", 999)) * 10000 + int(ev.get("month", 1)) * 100 + int(ev.get("day", 1))
		if ev_ord < start_ord:
			GameState.triggered_history_gids[str(int(ev.get("general_id", 0)))] = true
	_update_map_chunks()
	GameState.push_log("【%s】一統天下開局！已啟用 A* 尋路、四向獨立城門、商隊運糧與山寨刷寶" % GameData.get_faction_name(GameState.player_faction_id), Color(0.98, 0.88, 0.48))


func _spawn_world_caravans_and_camps() -> void:
	# 1. 生成 4 支中立商队在九州各大城之间自由穿梭通商
	if GameState.castles.size() >= 6:
		for i in range(4):
			var c_from: CastleEntity = GameState.castles[(i * 7) % GameState.castles.size()]
			var c_to: CastleEntity = GameState.castles[(i * 7 + 3) % GameState.castles.size()]
			if is_instance_valid(c_from) and is_instance_valid(c_to) and c_from != c_to:
				var m := MerchantUnit.new()
				entities_root.add_child(m)
				m.setup_merchant(c_from, c_to)
				m.convoy_finished.connect(func(u): convoys.erase(u))
				convoys.append(m)

	# 2. 生成 6 座野外盗贼山寨（避开水域与城墙，剿灭可爆金粮降兵）
	var camp_defs := [
		["黑風寨", Vector2(5100, 4600)],
		["黃巾殘部", Vector2(3900, 3850)],
		["太行山寨", Vector2(2880, 2250)],
		["白波匪寨", Vector2(2020, 4150)],
		["江東水寨", Vector2(5150, 7450)],
		["西涼馬賊", Vector2(1420, 2950)],
	]
	for idx in range(camp_defs.size()):
		var cname: String = str(camp_defs[idx][0])
		var raw_p: Vector2 = camp_defs[idx][1]
		var safe_p := _find_open_land_near(raw_p)
		var camp := BanditCamp.new()
		entities_root.add_child(camp)
		camp.setup(idx + 1, cname, safe_p)
		camp.camp_destroyed.connect(func(bc): bandit_camps.erase(bc))
		bandit_camps.append(camp)


func _find_open_land_near(pos: Vector2) -> Vector2:
	var c0 := NavSystem.world_to_cell(pos)
	for r in range(0, 22):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var nx := c0.x + dx
				var ny := c0.y + dy
				if _is_clear_land_patch(nx, ny, 2):
					return NavSystem.cell_to_world(Vector2i(nx, ny))
	return pos


func _is_clear_land_patch(cx: int, cy: int, rad: int) -> bool:
	for oy in range(-rad, rad + 1):
		for ox in range(-rad, rad + 1):
			if NavSystem.get_cell_type(cx + ox, cy + oy) != NavSystem.CELL_LAND:
				return false
	return true


func dispatch_transport_convoy(from_castle: CastleEntity, to_castle: CastleEntity, gold_amt: float = 400.0, food_amt: float = 800.0) -> bool:
	if not is_instance_valid(from_castle) or not is_instance_valid(to_castle) or from_castle == to_castle:
		return false
	if from_castle.gold < gold_amt or from_castle.food < food_amt:
		if from_castle.faction_id == GameState.player_faction_id:
			GameState.push_log("【%s】金糧不足（需金 %d、糧 %d），無法派出運輸車！" % [from_castle.castle_name, int(gold_amt), int(food_amt)], Color(0.95, 0.65, 0.45))
		return false
	from_castle.gold -= gold_amt
	from_castle.food -= food_amt
	var m := MerchantUnit.new()
	entities_root.add_child(m)
	m.setup_transport(from_castle.faction_id, from_castle, to_castle, gold_amt, food_amt)
	m.convoy_finished.connect(func(u): convoys.erase(u))
	convoys.append(m)
	if from_castle.faction_id == GameState.player_faction_id:
		AudioManager.play_sfx("order_march")
		GameState.push_log("【%s】派出運輸車隊前往【%s】（載金 %d、糧 %d）" % [from_castle.castle_name, to_castle.castle_name, int(gold_amt), int(food_amt)], Color(0.65, 0.98, 0.72))
	return true


func _on_world_day_passed(y: int, m: int, d: int) -> void:
	# M4：216 名历史武将按年月日陆续登场（出仕本势力或现身原野待说服）
	if GameState.is_game_over or GameData.history_events.is_empty():
		return
	var cur_ord := y * 10000 + m * 100 + d
	for ev in GameData.history_events:
		var gid := int(ev.get("general_id", 0))
		if gid <= 0 or GameState.triggered_history_gids.has(str(gid)):
			continue
		var ev_ord := int(ev.get("year", 999)) * 10000 + int(ev.get("month", 1)) * 100 + int(ev.get("day", 1))
		if ev_ord > cur_ord:
			continue
		GameState.triggered_history_gids[str(gid)] = true
		if _is_general_already_present(gid) or not GameData.generals_by_id.has(gid):
			continue
		var base_g: Dictionary = GameData.generals_by_id[gid]
		var target_fid := int(ev.get("faction_id", 0))
		var target_c: CastleEntity = null
		if target_fid > 0:
			for c: CastleEntity in GameState.castles:
				if is_instance_valid(c) and c.faction_id == target_fid:
					target_c = c
					break
		if target_c != null:
			var rec := _make_runtime_general_rec(base_g)
			target_c.garrison_generals.append(rec)
			if target_fid == GameState.player_faction_id:
				AudioManager.play_sfx("level_up")
			GameState.push_log("【史實登場】名將「%s」慕名投效 %s，進駐【%s】！" % [str(base_g["name"]), GameData.get_faction_name(target_fid), target_c.castle_name], Color(1.0, 0.90, 0.42))
		else:
			# 化为野外在野武将，可派带「說服」技之将领招揽！
			var anchor_c: CastleEntity = GameState.castles[randi() % GameState.castles.size()] if not GameState.castles.is_empty() else null
			if anchor_c != null:
				var spawn_p := _find_open_land_near(anchor_c.position + Vector2(randf_range(-420.0, 420.0), randf_range(-420.0, 420.0)))
				var unit: ArmyUnit = ARMY_SCENE.instantiate()
				entities_root.add_child(unit)
				unit.position = spawn_p
				unit.setup(0, _make_runtime_general_rec(base_g), null)
				unit.stance = ArmyUnit.Stance.HOLD
				unit.unit_destroyed.connect(_on_army_removed)
				unit.unit_entered_castle.connect(_on_army_entered_castle)
				GameState.armies.append(unit)
				GameState.push_log("【在野名將】「%s」現身【%s】原野！可派具「說服」技武將招攬！" % [str(base_g["name"]), anchor_c.castle_name], Color(0.62, 0.96, 1.0))


func _is_general_already_present(gid: int) -> bool:
	for c: CastleEntity in GameState.castles:
		if not is_instance_valid(c): continue
		for g in c.garrison_generals:
			if int(g["id"]) == gid: return true
		for p in c.prisoners:
			if int(p["id"]) == gid: return true
	for u: ArmyUnit in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and u.general_id == gid:
			return true
	return false


func _make_runtime_general_rec(base: Dictionary) -> Dictionary:
	var lv := maxi(1, int(base.get("level", 1)))
	var max_t := maxi(50, int(base.get("max_troops", 50)) + (lv - 1) * 15)
	return {
		"id": int(base["id"]), "name": str(base["name"]), "portrait_id": int(base.get("portrait_id", 1)),
		"soldier_id": int(base.get("soldier_id", 0)), "level": lv, "exp": 0,
		"leadership": int(base.get("leadership", 70)), "force": int(base.get("force", 70)),
		"intellect": int(base.get("intellect", 70)), "loyalty": int(base.get("loyalty", 85)),
		"troops": max_t, "max_troops": max_t,
		"hp": 140.0 + float(base.get("force", 70)) * 1.4, "max_hp": 140.0 + float(base.get("force", 70)) * 1.4,
		"mp": 85.0 + float(base.get("intellect", 70)) * 0.8, "max_mp": 85.0 + float(base.get("intellect", 70)) * 0.8,
		"skills": base.get("skills", {}).duplicate(), "is_squad": false,
	}


func _on_world_month_passed(_y: int, m: int) -> void:
	if GameState.is_game_over or GameState.castles.is_empty():
		return
	# 1. 7 种天灾（严格按 balance_tables.json）
	if randf() < 0.24:
		var dtypes: Array = GameData.balance_tables.get("disaster_types", ["水災", "旱災", "蝗災", "瘟疫", "龍捲風", "大雪", "地震"])
		var ddeduct: Array = GameData.balance_tables.get("disaster_deduct", [5, 5, 5, 5, 3, 3, 4])
		var idx := randi() % dtypes.size()
		# 冬季偏大雪，夏季偏水旱蝗
		if m in [11, 12, 1] and randf() < 0.55: idx = mini(5, dtypes.size() - 1)
		elif m in [6, 7, 8] and randf() < 0.50: idx = randi() % mini(3, dtypes.size())
		var dtype: String = str(dtypes[idx])
		var ded: float = float(ddeduct[idx]) if idx < ddeduct.size() else 4.0
		var victim: CastleEntity = GameState.castles[randi() % GameState.castles.size()]
		if is_instance_valid(victim):
			victim.population = maxf(victim.pop_min, victim.population * (1.0 - ded * 0.02))
			victim.dev = maxf(10.0, victim.dev - ded)
			victim.order_val = maxf(10.0, victim.order_val - ded)
			var msg := "【天災警報】%s 降臨【%s】！農商治安受損！" % [dtype, victim.castle_name]
			GameState.weather_changed.emit(dtype, msg)
			GameState.push_log(msg, Color(1.0, 0.55, 0.32))
			AudioManager.play_sfx("alarm_danger", 1000, -5.0)

	# 2. 低治安百姓暴动
	for c: CastleEntity in GameState.castles:
		if is_instance_valid(c) and c.faction_id != 0 and c.order_val < 25.0 and randf() < 0.35:
			c.castle_hp = maxf(100.0, c.castle_hp - 120.0)
			c.population = maxf(c.pop_min, c.population * 0.90)
			c.order_val = minf(c.order_max, c.order_val + 10.0)
			GameState.push_log("【百姓暴動】【%s】治安低落爆發民變，城防與人口受損！" % c.castle_name, Color(1.0, 0.42, 0.28))


func save_to_slot(slot: int) -> bool:
	return GameState.save_game_to_disk(slot, gates_list, convoys, bandit_camps)


func load_from_save(slot: int = 1) -> void:
	var d := GameState.read_save_file(slot)
	if d.is_empty():
		load_scenario("all_china_38", GameState.player_faction_id)
		return
	load_scenario(str(d.get("scenario_id", "all_china_38")), int(d.get("player_faction_id", 1)))
	for u in GameState.armies.duplicate():
		if is_instance_valid(u): u.queue_free()
	GameState.armies.clear()
	for cv in convoys.duplicate():
		if is_instance_valid(cv): cv.queue_free()
	convoys.clear()

	GameState.year = int(d.get("year", 196))
	GameState.month = int(d.get("month", 1))
	GameState.day = int(d.get("day", 1))
	GameState.total_days = int(d.get("total_days", 0))
	GameState.difficulty = int(d.get("difficulty", 2))
	GameState.diplomacy = d.get("diplomacy", GameState.diplomacy)
	GameState.triggered_history_gids = d.get("triggered_history_gids", {})
	GameState.rally_point = Vector2(float(d.get("rally_x", 0.0)), float(d.get("rally_y", 0.0)))

	var c_map: Dictionary = {}
	for c: CastleEntity in GameState.castles: c_map[c.castle_id] = c
	for cs in d.get("castles", []):
		var cid := int(cs.get("castle_id", 0))
		if c_map.has(cid): (c_map[cid] as CastleEntity).deserialize(cs)

	var g_map: Dictionary = {}
	for g: GateEntity in gates_list: g_map[g.gate_id] = g
	for gs in d.get("gates", []):
		var gid := int(gs.get("id", -1))
		if g_map.has(gid):
			var gt: GateEntity = g_map[gid]
			gt.hp = float(gs.get("hp", gt.max_hp))
			gt.queue_redraw()

	for a_rec in d.get("armies", []):
		var unit: ArmyUnit = ARMY_SCENE.instantiate()
		entities_root.add_child(unit)
		unit.position = Vector2(float(a_rec.get("x", 2000.0)), float(a_rec.get("y", 4000.0)))
		unit.setup(int(a_rec.get("faction_id", 1)), a_rec.get("general_data", {}), null)
		unit.stance = int(a_rec.get("stance", 1))
		unit.retreat_policy = int(a_rec.get("retreat_policy", 1))
		unit.unit_destroyed.connect(_on_army_removed)
		unit.unit_entered_castle.connect(_on_army_entered_castle)
		GameState.armies.append(unit)

	for cv_rec in d.get("convoys", []):
		var tc_id := int(cv_rec.get("target_cid", 0))
		if c_map.has(tc_id):
			var m := MerchantUnit.new()
			entities_root.add_child(m)
			m.position = Vector2(float(cv_rec.get("x", 2000.0)), float(cv_rec.get("y", 4000.0)))
			m.kind = str(cv_rec.get("kind", "merchant"))
			m.faction_id = int(cv_rec.get("faction_id", 0))
			m.target_castle = c_map[tc_id]
			m.cargo_gold = float(cv_rec.get("cargo_gold", 200.0))
			m.cargo_food = float(cv_rec.get("cargo_food", 300.0))
			m._request_path(m.target_castle.position)
			m.convoy_finished.connect(func(u): convoys.erase(u))
			convoys.append(m)

	focus_next_player_castle()
	GameState.push_log("已從【存檔 %d】載入進度！" % clampi(slot, 1, 6), Color(0.65, 1.0, 0.72))


func _on_castle_spawn_army(castle: CastleEntity, general_record: Dictionary, _is_squad: bool) -> void:
	var unit: ArmyUnit = ARMY_SCENE.instantiate()
	entities_root.add_child(unit)
	# 在城内开阔石板大校场（左侧及南侧宽阔空地）按 5 人军阵宽间距整齐列队，绝不重叠卡墙！
	var s := castle.art_scale
	var parade_slots: Array[Vector2] = [
		Vector2(-195, 16), Vector2(-58, 92), Vector2(72, 152), Vector2(-258, -42),
		Vector2(-150, 124), Vector2(138, 86), Vector2(-110, -28), Vector2(205, 22),
		Vector2(-272, 62), Vector2(-10, 186), Vector2(-180, -90), Vector2(68, 42),
	]
	var chosen_p := castle.position + Vector2(-195.0 * s, 16.0 * s)
	for tries in range(parade_slots.size()):
		var idx := (_spawn_slot_counter + tries) % parade_slots.size()
		var cand := castle.position + parade_slots[idx] * s
		var cc := NavSystem.world_to_cell(cand)
		if NavSystem.get_cell_type(cc.x, cc.y) == NavSystem.CELL_WALL:
			continue
		var occupied := false
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and u.position.distance_to(cand) < 76.0:
				occupied = true
				break
		if not occupied:
			chosen_p = cand
			break
	_spawn_slot_counter += 1
	unit.position = chosen_p
	unit.setup(castle.faction_id, general_record, castle)
	unit.unit_destroyed.connect(_on_army_removed)
	unit.unit_entered_castle.connect(_on_army_entered_castle)
	GameState.armies.append(unit)


func _on_army_removed(unit: ArmyUnit) -> void:
	GameState.armies.erase(unit)
	GameState.selected_armies.erase(unit)
	GameState.selection_changed.emit()


func _on_army_entered_castle(unit: ArmyUnit, _castle: CastleEntity) -> void:
	GameState.armies.erase(unit)
	GameState.selected_armies.erase(unit)
	GameState.selection_changed.emit()


func _process(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		_shake_intensity = lerpf(_shake_intensity, 0.0, minf(1.0, delta * 5.0))
		_update_camera_offset()
	var move_dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move_dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move_dir.x += 1.0
	if move_dir != Vector2.ZERO:
		camera.position += move_dir.normalized() * (CAM_PAN_SPEED / camera.zoom.x) * delta
		_clamp_camera()

	_update_map_chunks()
	_update_dynamic_cursor()
	if _dragging_box:
		_box_end_world = get_global_mouse_position()
	queue_redraw()


func _update_dynamic_cursor() -> void:
	if not GameState.casting_magic.is_empty():
		CursorManager.set_cursor("cast")
		return
	if GameState.placing_rally_flag or placing_patrol_target:
		CursorManager.set_cursor("flag")
		return
	if repair_mode:
		CursorManager.set_cursor("repair")
		return
	var mp := get_viewport().get_mouse_position()
	var vp := get_viewport_rect().size
	if mp.x >= vp.x - RIGHT_PANEL_WIDTH or mp.y <= TOP_BAR_HEIGHT:
		CursorManager.set_cursor("default")
		return
	if not GameState.selected_armies.is_empty():
		var wp := get_global_mouse_position()
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and GameState.are_hostile(GameState.player_faction_id, u.faction_id) and u.contains_world_point(wp):
				CursorManager.set_cursor("attack")
				return
		for bc in bandit_camps:
			if is_instance_valid(bc) and bc.contains_world_point(wp):
				CursorManager.set_cursor("attack")
				return
		for g: GateEntity in gates_list:
			if is_instance_valid(g) and not g.is_breached() and GameState.are_hostile(GameState.player_faction_id, g.get_faction_id()) and g.contains_world_point(wp):
				CursorManager.set_cursor("siege")
				return
		for c in GameState.castles:
			if is_instance_valid(c) and GameState.are_hostile(GameState.player_faction_id, c.faction_id) and c.contains_world_point(wp):
				CursorManager.set_cursor("siege")
				return
	CursorManager.set_cursor("default")


func _update_map_chunks() -> void:
	if terrain != null and terrain.has_method("update_visible_chunks"):
		terrain.update_visible_chunks(camera.position, camera.zoom.x, get_viewport_rect().size)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event as InputEventKey)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var vp_sz := get_viewport_rect().size
		if mb.pressed and (mb.position.x >= vp_sz.x - RIGHT_PANEL_WIDTH or mb.position.y <= TOP_BAR_HEIGHT):
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_camera(1.12)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_camera(1.0 / 1.12)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning_mmb = mb.pressed
			_last_mouse_screen = mb.position
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			var world_p := get_global_mouse_position()
			if mb.pressed:
				if repair_mode:
					_try_repair_at(world_p)
					return
				if GameState.placing_rally_flag:
					GameState.rally_point = world_p
					GameState.placing_rally_flag = false
					AudioManager.play_sfx("ui_click")
					GameState.push_log("已插下集結軍旗！", Color(0.65, 1.0, 0.72))
					return
				if placing_patrol_target:
					placing_patrol_target = false
					for u: ArmyUnit in GameState.selected_armies:
						if is_instance_valid(u) and not u.is_dead: u.command_patrol(world_p)
					AudioManager.play_sfx("order_yes")
					_spawn_order_ping(world_p, Color(0.55, 0.85, 1.0))
					return
				if not GameState.casting_magic.is_empty():
					_execute_casting_at(world_p)
					return
				_dragging_box = true
				_box_start_world = world_p
				_box_end_world = world_p
			else:
				if _dragging_box:
					_dragging_box = false
					_finish_left_click_or_box(world_p)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if repair_mode or GameState.placing_rally_flag or placing_patrol_target or not GameState.casting_magic.is_empty():
				repair_mode = false
				GameState.placing_rally_flag = false
				placing_patrol_target = false
				GameState.cancel_casting()
				return
			_handle_right_click(get_global_mouse_position())

	elif event is InputEventMouseMotion:
		if _panning_mmb:
			var mm := event as InputEventMouseMotion
			var delta_s := mm.position - _last_mouse_screen
			_last_mouse_screen = mm.position
			camera.position -= delta_s / camera.zoom.x
			_clamp_camera()


func _try_repair_at(world_p: Vector2) -> void:
	for g: GateEntity in gates_list:
		if is_instance_valid(g) and g.get_faction_id() == GameState.player_faction_id and g.contains_world_point(world_p):
			g.repair_manual()
			return
	for c: CastleEntity in GameState.castles:
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id and c.contains_world_point(world_p):
			c.repair_manual()
			return
	GameState.push_log("請左鍵點擊我方受損城門或城池修建（右鍵退出修建模式）", Color(0.95, 0.82, 0.50))


func _handle_key(ev: InputEventKey) -> void:
	if ev.keycode == KEY_SPACE:
		GameState.toggle_pause()
	elif ev.keycode == KEY_TAB:
		focus_next_player_castle()
	elif ev.keycode == KEY_ESCAPE:
		repair_mode = false
		GameState.cancel_casting()
		GameState.placing_rally_flag = false
		placing_patrol_target = false
	elif ev.keycode >= KEY_1 and ev.keycode <= KEY_6:
		var slot := int(ev.keycode - KEY_1) + 1
		if ev.ctrl_pressed: assign_control_group(slot)
		else: recall_control_group(slot)


func assign_control_group(slot: int) -> void:
	if not GameState.selected_armies.is_empty():
		GameState.control_groups[slot] = GameState.selected_armies.duplicate()
		AudioManager.play_sfx("ui_click")
		GameState.push_log("已編成第 %d 兵團（%d 支）" % [slot, GameState.selected_armies.size()], Color(0.65, 1.0, 0.72))


func recall_control_group(slot: int) -> void:
	if not GameState.control_groups.has(slot): return
	var alive: Array = []
	for u in GameState.control_groups[slot]:
		if is_instance_valid(u) and not u.is_dead: alive.append(u)
	if not alive.is_empty():
		GameState.select_armies(alive)
		jump_camera_to(alive[0].position)
		AudioManager.play_sfx("order_yes")


func _zoom_camera(factor: float) -> void:
	var new_z := clampf(camera.zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	camera.zoom = Vector2(new_z, new_z)
	_clamp_camera()


func _clamp_camera() -> void:
	camera.position.x = clampf(camera.position.x, 120.0, GameData.WORLD_WIDTH - 120.0)
	camera.position.y = clampf(camera.position.y, 120.0, GameData.WORLD_HEIGHT - 120.0)


func jump_camera_to(world_pos: Vector2) -> void:
	camera.position = world_pos
	_clamp_camera()
	_update_map_chunks()


func focus_next_player_castle() -> void:
	var mine: Array = []
	for c in GameState.castles:
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id: mine.append(c)
	if mine.is_empty(): return
	_next_castle_cycle_idx = (_next_castle_cycle_idx + 1) % mine.size()
	var target: CastleEntity = mine[_next_castle_cycle_idx]
	jump_camera_to(target.position)
	GameState.select_castle(target)
	AudioManager.play_sfx("ui_map")


func _finish_left_click_or_box(end_world: Vector2) -> void:
	if _box_start_world.distance_to(end_world) > 12.0:
		var rect := Rect2(_box_start_world, end_world - _box_start_world).abs()
		var picked: Array = []
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and u.faction_id == GameState.player_faction_id:
				if rect.has_point(u.position): picked.append(u)
		if not picked.is_empty():
			GameState.select_armies(picked)
			AudioManager.play_sfx("order_yes")
		return

	for u in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and u.contains_world_point(end_world):
			if u.faction_id == GameState.player_faction_id:
				GameState.select_armies([u])
				AudioManager.play_sfx("order_yes")
			return

	for c in GameState.castles:
		if is_instance_valid(c) and c.contains_world_point(end_world):
			GameState.select_castle(c)
			AudioManager.play_sfx("ui_click")
			return


func _handle_right_click(world_p: Vector2) -> void:
	if GameState.selected_armies.is_empty(): return

	for u in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and GameState.are_hostile(GameState.player_faction_id, u.faction_id):
			if u.contains_world_point(world_p):
				for my_u: ArmyUnit in GameState.selected_armies:
					if is_instance_valid(my_u) and not my_u.is_dead: my_u.command_attack_unit(u)
				AudioManager.play_sfx("order_march")
				_spawn_order_ping(u.position, Color(0.95, 0.32, 0.24))
				return

	# 右键野外山寨 -> 挥师剿匪刷宝
	for bc in bandit_camps:
		if is_instance_valid(bc) and bc.contains_world_point(world_p):
			for my_u: ArmyUnit in GameState.selected_armies:
				if is_instance_valid(my_u) and not my_u.is_dead: my_u.command_move(bc.position)
			AudioManager.play_sfx("order_march")
			_spawn_order_ping(bc.position, Color(0.98, 0.56, 0.22))
			return

	# 右键敌方独立城门 -> 集火攻城门
	for g: GateEntity in gates_list:
		if is_instance_valid(g) and not g.is_breached() and GameState.are_hostile(GameState.player_faction_id, g.get_faction_id()):
			if g.contains_world_point(world_p):
				for my_u: ArmyUnit in GameState.selected_armies:
					if is_instance_valid(my_u) and not my_u.is_dead: my_u.command_siege_gate(g)
				AudioManager.play_sfx("order_march")
				_spawn_order_ping(g.position, Color(0.98, 0.50, 0.22))
				return

	for c in GameState.castles:
		if is_instance_valid(c) and c.contains_world_point(world_p):
			for my_u: ArmyUnit in GameState.selected_armies:
				if is_instance_valid(my_u) and not my_u.is_dead:
					if c.faction_id == GameState.player_faction_id: my_u.command_enter_castle(c)
					elif GameState.are_hostile(GameState.player_faction_id, c.faction_id): my_u.command_siege_castle(c)
			AudioManager.play_sfx("order_yes2" if c.faction_id == GameState.player_faction_id else "order_march")
			_spawn_order_ping(c.position, Color(0.35, 0.92, 0.55) if c.faction_id == GameState.player_faction_id else Color(0.98, 0.45, 0.22))
			return

	var offsets := _compute_formation_offsets(GameState.selected_armies.size(), GameState.active_formation)
	for i in range(GameState.selected_armies.size()):
		var my_u: ArmyUnit = GameState.selected_armies[i]
		if is_instance_valid(my_u) and not my_u.is_dead: my_u.command_move(world_p + offsets[i])
	AudioManager.play_sfx("order_yes2")
	_spawn_order_ping(world_p, Color(0.88, 0.80, 0.42))


func _compute_formation_offsets(count: int, formation: int) -> Array:
	var result: Array = []
	var spacing := 42.0
	for i in range(count):
		var idx := float(i) - float(count - 1) * 0.5
		match formation:
			0: result.append(Vector2(idx * spacing, 0.0))
			1: result.append(Vector2(idx * spacing * 0.8, absf(idx) * spacing * 0.65))
			2: result.append(Vector2(idx * spacing, -absf(idx) * spacing * 0.5))
			3:
				var side := -1.0 if i % 2 == 0 else 1.0
				var rank := floorf(float(i) / 2.0)
				result.append(Vector2(side * (spacing * 0.7 + rank * spacing * 0.55), rank * spacing * 0.42))
			4:
				var cols := maxi(2, int(ceil(sqrt(float(count)))))
				result.append(Vector2((float(i % cols) - float(cols - 1) * 0.5) * spacing, float(i / cols) * spacing))
			_:
				result.append(Vector2(cos(float(i) * 1.1) * 30.0, sin(float(i) * 1.1) * 24.0))
	return result


func _execute_casting_at(world_p: Vector2) -> void:
	if is_instance_valid(GameState.casting_unit) and not GameState.casting_unit.is_dead:
		GameState.casting_unit.cast_magic(GameState.casting_magic, world_p)
	GameState.cancel_casting()


func _spawn_order_ping(pos: Vector2, col: Color) -> void:
	var fx := SkillEffect.new()
	entities_root.add_child(fx)
	fx.setup_ring(pos, 28.0, col, 0.42)


func _draw() -> void:
	if GameState.rally_point != Vector2.ZERO:
		var rp := GameState.rally_point
		draw_line(rp, rp + Vector2(0, -36), Color(0.24, 0.15, 0.08), 2.5)
		var fcol := GameData.get_faction_color(GameState.player_faction_id)
		draw_colored_polygon(PackedVector2Array([rp + Vector2(1, -36), rp + Vector2(24, -30), rp + Vector2(1, -21)]), fcol)
		draw_polyline(PackedVector2Array([rp + Vector2(1, -36), rp + Vector2(24, -30), rp + Vector2(1, -21), rp + Vector2(1, -36)]), Color(0.95, 0.84, 0.45), 1.0)

	if _dragging_box:
		var rect := Rect2(_box_start_world, _box_end_world - _box_start_world).abs()
		draw_rect(rect, Color(0.92, 0.82, 0.42, 0.14))
		draw_rect(rect, Color(0.96, 0.86, 0.48, 0.92), false, 1.8)
