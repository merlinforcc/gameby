extends Node
## 全局状态：实时日期流逝、外交关系、军旗集结点、难度、存档读档与信号总线

signal day_passed(year: int, month: int, day: int)
signal month_passed(year: int, month: int)
signal speed_changed(speed_mult: float, paused: bool)
signal log_message(text: String, color: Color)
signal selection_changed()
signal diplomacy_changed()
signal game_over(victory: bool, message: String)
signal camera_shake_requested(intensity: float, duration: float)
signal ultimate_cutin_requested(general_name: String, portrait_id: int, skill_name: String, faction_color: Color)
signal weather_changed(weather_type: String, label: String)

enum DipStatus { WAR, TRUCE, ALLY }

var year: int = 196
var month: int = 1
var day: int = 1
var total_days: int = 0

var player_faction_id: int = 1
var difficulty: int = 2  # 0极易 1容易 2普通 3困难 4修罗
var current_scenario_id: String = "all_china_38"
var pending_load_save: bool = false
var pending_load_slot: int = 1

var paused: bool = false
var speed_mult: float = 1.0
var _day_accum: float = 0.0
const SECONDS_PER_DAY := 1.25

var castles: Array = []
var armies: Array = []
var selected_castle: Node2D = null
var selected_armies: Array = []
var control_groups: Dictionary = {}  # 1..6 -> Array

var active_formation: int = 0  # 0横列 1锥形 2掩月 3双翼 4方石 5解散
var rally_point: Vector2 = Vector2.ZERO
var placing_rally_flag: bool = false

var casting_magic: Dictionary = {}
var casting_unit: Node2D = null
var is_game_over: bool = false

# 外交关系表：key = "min_id:max_id" -> {"status": DipStatus, "relation": int (0..100)}
var diplomacy: Dictionary = {}
# M4 已触发的历史武将登场 ID 记录
var triggered_history_gids: Dictionary = {}
var current_scenario_name: String = "196年・群雄割據"


func reset_for_scenario(scenario: Dictionary, chosen_player_fid: int = -1) -> void:
	year = int(scenario.get("start_year", 196))
	month = int(scenario.get("start_month", 1))
	day = int(scenario.get("start_day", 1))
	total_days = 0
	player_faction_id = chosen_player_fid if chosen_player_fid > 0 else int(scenario.get("player_faction_id", 1))
	current_scenario_id = str(scenario.get("id", "all_china_38"))
	current_scenario_name = str(scenario.get("name", "196年・群雄割據"))
	paused = false
	speed_mult = 1.0
	_day_accum = 0.0
	castles.clear()
	armies.clear()
	triggered_history_gids.clear()
	selected_castle = null
	selected_armies.clear()
	control_groups.clear()
	casting_magic = {}
	casting_unit = null
	rally_point = Vector2.ZERO
	placing_rally_flag = false
	is_game_over = false
	_init_diplomacy()
	speed_changed.emit(speed_mult, paused)


func _init_diplomacy() -> void:
	diplomacy.clear()
	var fids := GameData.factions_by_id.keys()
	for i in range(fids.size()):
		for j in range(i + 1, fids.size()):
			var a := int(fids[i])
			var b := int(fids[j])
			if a == 0 or b == 0:
				continue
			diplomacy[_dip_key(a, b)] = {"status": DipStatus.WAR, "relation": 45}


func _dip_key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


func get_dip_status(a: int, b: int) -> int:
	if a == b:
		return DipStatus.ALLY
	if a == 0 or b == 0:
		return DipStatus.WAR
	var rec: Dictionary = diplomacy.get(_dip_key(a, b), {"status": DipStatus.WAR, "relation": 45})
	return int(rec["status"])


func get_dip_relation(a: int, b: int) -> int:
	var rec: Dictionary = diplomacy.get(_dip_key(a, b), {"status": DipStatus.WAR, "relation": 45})
	return int(rec["relation"])


func are_hostile(a: int, b: int) -> bool:
	if a == b:
		return false
	if a == 0 or b == 0:
		return true
	return get_dip_status(a, b) == DipStatus.WAR


func set_dip_status(a: int, b: int, status: int, rel_delta: int = 0) -> void:
	if a == b or a == 0 or b == 0:
		return
	var k := _dip_key(a, b)
	var rec: Dictionary = diplomacy.get(k, {"status": DipStatus.WAR, "relation": 45})
	rec["status"] = status
	rec["relation"] = clampi(int(rec["relation"]) + rel_delta, 0, 100)
	diplomacy[k] = rec
	diplomacy_changed.emit()


func _process(delta: float) -> void:
	if paused or is_game_over or castles.is_empty():
		return
	_day_accum += delta * speed_mult
	while _day_accum >= SECONDS_PER_DAY:
		_day_accum -= SECONDS_PER_DAY
		_advance_day()


func _advance_day() -> void:
	day += 1
	total_days += 1
	if day > 30:
		day = 1
		month += 1
		if month > 12:
			month = 1
			year += 1
		month_passed.emit(year, month)
	day_passed.emit(year, month, day)


func set_speed(mult: float) -> void:
	speed_mult = clampf(mult, 0.5, 4.0)
	paused = false
	speed_changed.emit(speed_mult, paused)


func toggle_pause() -> void:
	paused = not paused
	speed_changed.emit(speed_mult, paused)


func push_log(text: String, color: Color = Color(0.98, 0.94, 0.80)) -> void:
	log_message.emit(text, color)


func select_castle(castle: Node2D) -> void:
	selected_castle = castle
	for c in castles:
		if is_instance_valid(c) and c.has_method("set_selected"):
			c.set_selected(c == castle)
	for u in selected_armies:
		if is_instance_valid(u):
			u.set_selected(false)
	selected_armies.clear()
	cancel_casting()
	selection_changed.emit()


func select_armies(units: Array) -> void:
	for u in selected_armies:
		if is_instance_valid(u):
			u.set_selected(false)
	selected_armies.clear()
	for u in units:
		if is_instance_valid(u) and not u.is_dead:
			selected_armies.append(u)
			u.set_selected(true)
	if not selected_armies.is_empty():
		selected_castle = null
		for c in castles:
			if is_instance_valid(c) and c.has_method("set_selected"):
				c.set_selected(false)
	cancel_casting()
	selection_changed.emit()


func start_casting(unit: Node2D, magic_data: Dictionary) -> void:
	casting_unit = unit
	casting_magic = magic_data
	placing_rally_flag = false
	push_log("準備施展【%s】：左鍵點選目標，右鍵取消" % str(magic_data.get("name", "")), Color(1.0, 0.86, 0.35))


func cancel_casting() -> void:
	casting_unit = null
	casting_magic = {}


func check_victory_state() -> void:
	if is_game_over or castles.is_empty():
		return
	var player_castles := 0
	var enemy_castles := 0
	for c in castles:
		if not is_instance_valid(c):
			continue
		if c.faction_id == player_faction_id:
			player_castles += 1
		elif c.faction_id != 0:
			enemy_castles += 1
	if player_castles == 0:
		is_game_over = true
		AudioManager.play_sfx("alarm_danger")
		game_over.emit(false, "我方城池盡失，霸業功虧一簣……")
	elif enemy_castles == 0:
		is_game_over = true
		AudioManager.play_sfx("capture_win")
		game_over.emit(true, "四海歸心！%s 終成一統天下大業！" % GameData.get_faction_name(player_faction_id))


func _slot_path(slot: int) -> String:
	var s := clampi(slot, 1, 6)
	return "user://saves/slot_%d.json" % s


func save_game_to_disk(slot: int = 1, gates_arr: Array = [], convoys_arr: Array = [], camps_arr: Array = []) -> bool:
	DirAccess.make_dir_recursive_absolute("user://saves")
	var data := {
		"slot": clampi(slot, 1, 6),
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"scenario_id": current_scenario_id,
		"scenario_name": current_scenario_name,
		"year": year, "month": month, "day": day, "total_days": total_days,
		"player_faction_id": player_faction_id, "difficulty": difficulty,
		"diplomacy": diplomacy,
		"triggered_history_gids": triggered_history_gids,
		"rally_x": rally_point.x, "rally_y": rally_point.y,
		"castles": [], "armies": [], "gates": [], "convoys": [], "bandit_camps": [],
	}
	var pc := 0
	for c in castles:
		if is_instance_valid(c):
			if c.faction_id == player_faction_id: pc += 1
			data["castles"].append(c.serialize())
	data["player_castle_count"] = pc
	for u in armies:
		if is_instance_valid(u) and not u.is_dead:
			data["armies"].append(u.serialize())
	for g in gates_arr:
		if is_instance_valid(g):
			data["gates"].append({"id": g.gate_id, "hp": g.hp})
	for cv in convoys_arr:
		if is_instance_valid(cv) and not cv.is_done:
			data["convoys"].append(cv.serialize())
	for bc in camps_arr:
		if is_instance_valid(bc) and not bc.is_destroyed:
			data["bandit_camps"].append(bc.serialize())

	var f := FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	push_log("遊戲進度已儲存至【存檔 %d】！" % clampi(slot, 1, 6), Color(0.65, 1.0, 0.72))
	AudioManager.play_sfx("ui_click")
	return true


func has_save_file(slot: int = -1) -> bool:
	if slot > 0:
		return FileAccess.file_exists(_slot_path(slot))
	for s in range(1, 7):
		if FileAccess.file_exists(_slot_path(s)):
			return true
	return FileAccess.file_exists("user://sgby_save.json")


func get_slot_summary(slot: int) -> Dictionary:
	var p := _slot_path(slot)
	if not FileAccess.file_exists(p):
		return {"exists": false, "slot": slot}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (parsed is Dictionary):
		return {"exists": false, "slot": slot}
	var d: Dictionary = parsed
	return {
		"exists": true,
		"slot": slot,
		"scenario_name": str(d.get("scenario_name", "一統天下")),
		"faction_name": GameData.get_faction_name(int(d.get("player_faction_id", 1))),
		"date_str": "%d年%02d月%02d日" % [int(d.get("year", 196)), int(d.get("month", 1)), int(d.get("day", 1))],
		"castle_count": int(d.get("player_castle_count", 0)),
		"saved_at": str(d.get("saved_at", "")),
	}


func read_save_file(slot: int = 1) -> Dictionary:
	var p := _slot_path(slot)
	if not FileAccess.file_exists(p):
		if FileAccess.file_exists("user://sgby_save.json"):
			p = "user://sgby_save.json"
		else:
			return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return parsed if parsed is Dictionary else {}
