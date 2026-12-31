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


func reset_for_scenario(scenario: Dictionary, chosen_player_fid: int = -1) -> void:
	year = int(scenario.get("start_year", 196))
	month = int(scenario.get("start_month", 1))
	day = int(scenario.get("start_day", 1))
	total_days = 0
	player_faction_id = chosen_player_fid if chosen_player_fid > 0 else int(scenario.get("player_faction_id", 1))
	current_scenario_id = str(scenario.get("id", "all_china_38"))
	paused = false
	speed_mult = 1.0
	_day_accum = 0.0
	castles.clear()
	armies.clear()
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


func save_game_to_disk() -> bool:
	var data := {
		"year": year, "month": month, "day": day, "total_days": total_days,
		"player_faction_id": player_faction_id, "difficulty": difficulty,
		"scenario_id": current_scenario_id, "diplomacy": diplomacy,
		"rally_x": rally_point.x, "rally_y": rally_point.y,
		"castles": [], "armies": [],
	}
	for c in castles:
		if is_instance_valid(c):
			data["castles"].append(c.serialize())
	for u in armies:
		if is_instance_valid(u) and not u.is_dead:
			data["armies"].append(u.serialize())
	var f := FileAccess.open("user://sgby_save.json", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	push_log("遊戲進度已儲存至本機存檔！", Color(0.65, 1.0, 0.72))
	AudioManager.play_sfx("ui_click")
	return true


func has_save_file() -> bool:
	return FileAccess.file_exists("user://sgby_save.json")


func read_save_file() -> Dictionary:
	if not has_save_file():
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://sgby_save.json"))
	return parsed if parsed is Dictionary else {}
