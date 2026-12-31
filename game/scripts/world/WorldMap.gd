extends Node2D
class_name WorldMap
## 原版《三国霸业》无缝大地图主控场景 (6720x10720)：
## 流式区块加载、原版38城坐标对齐、框选编组、5阵形、巡逻、插军旗、FLC技能施放与存档恢复

const CASTLE_SCENE := preload("res://scenes/world/CastleEntity.tscn")
const ARMY_SCENE := preload("res://scenes/world/ArmyUnit.tscn")

@onready var terrain: Node2D = $MapTerrain
@onready var entities_root: Node2D = $Entities
@onready var camera: Camera2D = $Camera2D
@onready var ai_controller: FactionAI = $FactionAI
@onready var hud: CanvasLayer = $HUD

var _dragging_box: bool = false
var _box_start_world: Vector2 = Vector2.ZERO
var _box_end_world: Vector2 = Vector2.ZERO
var _panning_mmb: bool = false
var _last_mouse_screen: Vector2 = Vector2.ZERO
var _next_castle_cycle_idx: int = 0
var _spawn_slot_counter: int = 0
var placing_patrol_target: bool = false

const CAM_PAN_SPEED := 680.0
const MIN_ZOOM := 0.55
const MAX_ZOOM := 1.50
const MAP_VIEW_WIDTH := 560.0  # 800x600 经典布局中左侧 560px 为主地图视口


func _ready() -> void:
	# 相机偏移使世界锚点居中在左侧 560x600 视口中央 (280, 300) 而非整个 800x600 的 (400, 300)
	camera.offset = Vector2(120.0, 0.0)
	AudioManager.play_bgm("bgm_main")
	if GameState.pending_load_save and GameState.has_save_file():
		GameState.pending_load_save = false
		load_from_save()
	else:
		load_scenario(GameState.current_scenario_id, GameState.player_faction_id)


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

	GameState.reset_for_scenario(chosen, chosen_player_fid)
	_spawn_slot_counter = 0

	var setup_by_cid: Dictionary = {}
	for item in chosen.get("castle_setups", []):
		setup_by_cid[int(item["castle_id"])] = item

	var include_all := bool(chosen.get("include_all_valid_castles", true))
	var first_player_castle: CastleEntity = null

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

		if owner_fid == GameState.player_faction_id and first_player_castle == null:
			first_player_castle = castle

	if first_player_castle != null:
		camera.position = first_player_castle.position
		camera.zoom = Vector2(1.0, 1.0)
		GameState.rally_point = first_player_castle.position + Vector2(0, 125)
		# 开局自动派 2 名猛将列阵城外（使用原版专属名将模型！）
		var auto_out := 0
		for g in first_player_castle.garrison_generals.duplicate():
			if int(g["id"]) != first_player_castle.mayor_general_id and auto_out < 2:
				if first_player_castle.dispatch_general(int(g["id"])):
					auto_out += 1
		GameState.select_castle(first_player_castle)
	else:
		camera.position = Vector2(2520.0, 4660.0)  # 洛阳附近

	_update_map_chunks()
	GameState.push_log("【%s】一統天下開戰！" % GameData.get_faction_name(GameState.player_faction_id), Color(1.0, 0.90, 0.45))


func load_from_save() -> void:
	var d := GameState.read_save_file()
	if d.is_empty():
		load_scenario("all_china_38", GameState.player_faction_id)
		return
	load_scenario(str(d.get("scenario_id", "all_china_38")), int(d.get("player_faction_id", 1)))
	# 清理开局自动生成的部队，按存档重建
	for u in GameState.armies.duplicate():
		if is_instance_valid(u):
			u.queue_free()
	GameState.armies.clear()

	GameState.year = int(d.get("year", 196))
	GameState.month = int(d.get("month", 1))
	GameState.day = int(d.get("day", 1))
	GameState.total_days = int(d.get("total_days", 0))
	GameState.difficulty = int(d.get("difficulty", 1))
	GameState.diplomacy = d.get("diplomacy", GameState.diplomacy)
	GameState.rally_point = Vector2(float(d.get("rally_x", 0.0)), float(d.get("rally_y", 0.0)))

	var c_map: Dictionary = {}
	for c: CastleEntity in GameState.castles:
		c_map[c.castle_id] = c
	for cs in d.get("castles", []):
		var cid := int(cs.get("castle_id", 0))
		if c_map.has(cid):
			(c_map[cid] as CastleEntity).deserialize(cs)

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

	focus_next_player_castle()
	GameState.push_log("已成功載入存檔進度！", Color(0.65, 1.0, 0.72))


func _on_castle_spawn_army(castle: CastleEntity, general_record: Dictionary, _is_squad: bool) -> void:
	var unit: ArmyUnit = ARMY_SCENE.instantiate()
	entities_root.add_child(unit)
	var slot_angles := [2.15, 1.00, 1.78, 1.36, 2.52, 0.62]
	var ang: float = slot_angles[_spawn_slot_counter % slot_angles.size()]
	var ring: float = 172.0 + float((_spawn_slot_counter / slot_angles.size()) % 2) * 38.0
	_spawn_slot_counter += 1
	unit.position = castle.position + Vector2(cos(ang), sin(ang)) * ring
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
	var move_dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move_dir.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move_dir.x += 1.0
	if move_dir != Vector2.ZERO:
		camera.position += move_dir.normalized() * (CAM_PAN_SPEED / camera.zoom.x) * delta
		_clamp_camera()

	_update_map_chunks()
	if _dragging_box:
		_box_end_world = get_global_mouse_position()
	queue_redraw()


func _update_map_chunks() -> void:
	if terrain != null and terrain.has_method("update_visible_chunks"):
		terrain.update_visible_chunks(camera.position, camera.zoom.x, get_viewport_rect().size)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event as InputEventKey)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# 右侧 240px UI 面板或顶部状态条不穿透到底层地图点击
		if mb.pressed and (mb.position.x >= MAP_VIEW_WIDTH or mb.position.y <= 34.0):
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
				if GameState.placing_rally_flag:
					GameState.rally_point = world_p
					GameState.placing_rally_flag = false
					AudioManager.play_sfx("ui_click")
					GameState.push_log("已插下集結軍旗！", Color(0.65, 1.0, 0.72))
					return
				if placing_patrol_target:
					placing_patrol_target = false
					for u: ArmyUnit in GameState.selected_armies:
						if is_instance_valid(u) and not u.is_dead:
							u.command_patrol(world_p)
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
			if GameState.placing_rally_flag or placing_patrol_target or not GameState.casting_magic.is_empty():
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


func _handle_key(ev: InputEventKey) -> void:
	if ev.keycode == KEY_SPACE:
		GameState.toggle_pause()
	elif ev.keycode == KEY_TAB:
		focus_next_player_castle()
	elif ev.keycode == KEY_ESCAPE:
		GameState.cancel_casting()
		GameState.placing_rally_flag = false
		placing_patrol_target = false
	elif ev.keycode >= KEY_1 and ev.keycode <= KEY_6:
		var slot := int(ev.keycode - KEY_1) + 1
		if ev.ctrl_pressed:
			assign_control_group(slot)
		else:
			recall_control_group(slot)


func assign_control_group(slot: int) -> void:
	if not GameState.selected_armies.is_empty():
		GameState.control_groups[slot] = GameState.selected_armies.duplicate()
		AudioManager.play_sfx("ui_click")
		GameState.push_log("已編成第 %d 兵團（%d 支）" % [slot, GameState.selected_armies.size()], Color(0.65, 1.0, 0.72))


func recall_control_group(slot: int) -> void:
	if not GameState.control_groups.has(slot):
		return
	var alive: Array = []
	for u in GameState.control_groups[slot]:
		if is_instance_valid(u) and not u.is_dead:
			alive.append(u)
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
		if is_instance_valid(c) and c.faction_id == GameState.player_faction_id:
			mine.append(c)
	if mine.is_empty():
		return
	_next_castle_cycle_idx = (_next_castle_cycle_idx + 1) % mine.size()
	var target: CastleEntity = mine[_next_castle_cycle_idx]
	jump_camera_to(target.position)
	GameState.select_castle(target)
	AudioManager.play_sfx("ui_map")


func _finish_left_click_or_box(end_world: Vector2) -> void:
	var drag_dist := _box_start_world.distance_to(end_world)
	if drag_dist > 12.0:
		var rect := Rect2(_box_start_world, end_world - _box_start_world).abs()
		var picked: Array = []
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and u.faction_id == GameState.player_faction_id:
				if rect.has_point(u.position):
					picked.append(u)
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
	if GameState.selected_armies.is_empty():
		return

	for u in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and GameState.are_hostile(GameState.player_faction_id, u.faction_id):
			if u.contains_world_point(world_p):
				for my_u: ArmyUnit in GameState.selected_armies:
					if is_instance_valid(my_u) and not my_u.is_dead:
						my_u.command_attack_unit(u)
				AudioManager.play_sfx("order_march")
				_spawn_order_ping(u.position, Color(1.0, 0.35, 0.3))
				return

	for c in GameState.castles:
		if is_instance_valid(c) and c.contains_world_point(world_p):
			for my_u: ArmyUnit in GameState.selected_armies:
				if is_instance_valid(my_u) and not my_u.is_dead:
					if c.faction_id == GameState.player_faction_id:
						my_u.command_enter_castle(c)
					elif GameState.are_hostile(GameState.player_faction_id, c.faction_id):
						my_u.command_siege_castle(c)
			AudioManager.play_sfx("order_yes2" if c.faction_id == GameState.player_faction_id else "order_march")
			var col := Color(0.35, 0.95, 0.55) if c.faction_id == GameState.player_faction_id else Color(1.0, 0.45, 0.25)
			_spawn_order_ping(c.position, col)
			return

	var offsets := _compute_formation_offsets(GameState.selected_armies.size(), GameState.active_formation)
	for i in range(GameState.selected_armies.size()):
		var my_u: ArmyUnit = GameState.selected_armies[i]
		if is_instance_valid(my_u) and not my_u.is_dead:
			my_u.command_move(world_p + offsets[i])
	AudioManager.play_sfx("order_yes2")
	_spawn_order_ping(world_p, Color(0.45, 0.95, 0.55))


func _compute_formation_offsets(count: int, formation: int) -> Array:
	var result: Array = []
	var spacing := 38.0
	for i in range(count):
		var idx := float(i) - float(count - 1) * 0.5
		match formation:
			0: result.append(Vector2(idx * spacing, 0.0))                                  # 橫列
			1: result.append(Vector2(idx * spacing * 0.8, absf(idx) * spacing * 0.65))     # 錐形
			2: result.append(Vector2(idx * spacing, -absf(idx) * spacing * 0.5))           # 掩月
			3:                                                                              # 雙翼
				var side := -1.0 if i % 2 == 0 else 1.0
				var rank := floorf(float(i) / 2.0)
				result.append(Vector2(side * (spacing * 0.7 + rank * spacing * 0.55), rank * spacing * 0.42))
			4:                                                                              # 方石
				var cols := maxi(2, int(ceil(sqrt(float(count)))))
				result.append(Vector2((float(i % cols) - float(cols - 1) * 0.5) * spacing, float(i / cols) * spacing))
			_:
				result.append(Vector2(cos(float(i) * 1.1) * 28.0, sin(float(i) * 1.1) * 22.0))
	return result


func _execute_casting_at(world_p: Vector2) -> void:
	if is_instance_valid(GameState.casting_unit) and not GameState.casting_unit.is_dead:
		GameState.casting_unit.cast_magic(GameState.casting_magic, world_p)
	GameState.cancel_casting()


func _spawn_order_ping(pos: Vector2, col: Color) -> void:
	var fx := SkillEffect.new()
	entities_root.add_child(fx)
	fx.setup_ring(pos, 26.0, col, 0.35)


func _draw() -> void:
	# 绘制己方集结军旗
	if GameState.rally_point != Vector2.ZERO:
		var rp := GameState.rally_point
		draw_line(rp, rp + Vector2(0, -34), Color(0.28, 0.18, 0.08), 2.5)
		var fcol := GameData.get_faction_color(GameState.player_faction_id)
		draw_colored_polygon(PackedVector2Array([rp + Vector2(1, -34), rp + Vector2(22, -28), rp + Vector2(1, -20)]), fcol)
		draw_arc(rp, 10.0, 0.0, TAU, 16, fcol, 1.5)

	if _dragging_box:
		var rect := Rect2(_box_start_world, _box_end_world - _box_start_world).abs()
		draw_rect(rect, Color(0.25, 0.95, 0.45, 0.15))
		draw_rect(rect, Color(0.35, 1.0, 0.50, 0.92), false, 1.5)
