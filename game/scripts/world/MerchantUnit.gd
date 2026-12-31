extends Node2D
class_name MerchantUnit
## M3 动态商车与城际运输车/运输船实体：
## - kind == "merchant"：中立商队在各城间沿 A* 路线穿梭，进城为该城带来商贸收入与粮价繁荣
## - kind == "transport"：势力城际运输车，运载金/粮往返友城，入水自动变运输船，途中可被敌军拦截劫掠！

signal convoy_finished(unit: MerchantUnit)

var kind: String = "merchant"  # "merchant" | "transport"
var faction_id: int = 0
var source_castle: CastleEntity = null
var target_castle: CastleEntity = null
var cargo_gold: float = 0.0
var cargo_food: float = 0.0
var move_speed: float = 74.0
var on_water: bool = false
var is_done: bool = false

var _path_points: PackedVector2Array = PackedVector2Array()
var _path_idx: int = 0
var _bob_t: float = 0.0
var _sprite: Sprite2D = null
var _facing_left: bool = false


func _ready() -> void:
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_sprite)
	_refresh_sprite()


func _refresh_sprite() -> void:
	if _sprite == null:
		return
	var path := "res://assets/hd/units/unit_barge.png" if on_water else (
		"res://assets/hd/props/merchant_cart.png" if kind == "merchant" else "res://assets/hd/props/supply_wagon.png"
	)
	if ResourceLoader.exists(path):
		_sprite.texture = load(path)
		var sc := 0.28 if on_water else 0.24
		_sprite.scale = Vector2(sc, sc)
		_sprite.position = Vector2(0, -14)
		_sprite.flip_h = _facing_left


func setup_merchant(from_c: CastleEntity, to_c: CastleEntity) -> void:
	kind = "merchant"
	faction_id = 0
	source_castle = from_c
	target_castle = to_c
	cargo_gold = 180.0
	cargo_food = 300.0
	position = from_c.position + Vector2(0, 40)
	z_index = 26
	_request_path(to_c.position)


func setup_transport(fid: int, from_c: CastleEntity, to_c: CastleEntity, gold_amt: float, food_amt: float) -> void:
	kind = "transport"
	faction_id = fid
	source_castle = from_c
	target_castle = to_c
	cargo_gold = gold_amt
	cargo_food = food_amt
	position = from_c.position + Vector2(0, 40)
	z_index = 26
	_request_path(to_c.position)


func _request_path(dest: Vector2) -> void:
	_path_points = NavSystem.find_path(position, dest, faction_id, false, true)
	_path_idx = 0


func _process(delta: float) -> void:
	if is_done or GameState.paused or GameState.is_game_over:
		return
	var dt := delta * GameState.speed_mult
	_bob_t += dt * 5.0

	if not is_instance_valid(target_castle):
		_finish()
		return

	var now_water := NavSystem.is_world_water(position)
	if now_water != on_water:
		on_water = now_water
		_refresh_sprite()
	else:
		on_water = now_water

	# 运输车途中检查是否遭遇敌军拦截劫掠！
	if kind == "transport":
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and u.state != ArmyUnit.State.CAPTURED and GameState.are_hostile(faction_id, u.faction_id):
				if position.distance_to(u.position) <= 58.0:
					_on_plundered(u)
					return

	if _path_idx < _path_points.size():
		var wp: Vector2 = _path_points[_path_idx]
		var diff := wp - position
		var d := diff.length()
		var spd := move_speed * (0.78 if on_water else 1.0)
		if d <= 16.0:
			_path_idx += 1
		else:
			if absf(diff.x) > 4.0:
				_facing_left = (diff.x < 0.0)
				if _sprite != null: _sprite.flip_h = _facing_left
			position += (diff / d) * minf(spd * dt, d)
	if _sprite != null:
		_sprite.position.y = -14.0 + sin(_bob_t) * 1.6

	if position.distance_to(target_castle.position) <= 92.0 or _path_idx >= _path_points.size():
		_on_arrive()
	queue_redraw()


func _on_arrive() -> void:
	if is_done:
		return
	if is_instance_valid(target_castle):
		if kind == "merchant":
			target_castle.gold += cargo_gold
			target_castle.commerce = minf(target_castle.commerce_max, target_castle.commerce + 2.0)
			if target_castle.faction_id == GameState.player_faction_id:
				SkillEffect.spawn_float_text(get_parent(), target_castle.position, "商隊入城 +%d金" % int(cargo_gold), Color(1.0, 0.88, 0.36), 14)
				GameState.push_log("中立商隊抵達【%s】通商，帶來稅金 %d 與糧貿繁榮！" % [target_castle.castle_name, int(cargo_gold)], Color(0.95, 0.88, 0.50))
			# 商队继续挑下一座城巡游，永不枯竭
			var next_c := _pick_next_merchant_dest(target_castle)
			if next_c != null:
				source_castle = target_castle
				target_castle = next_c
				_request_path(next_c.position)
				return
		else:
			if target_castle.faction_id == faction_id:
				target_castle.gold += cargo_gold
				target_castle.food += cargo_food
				if faction_id == GameState.player_faction_id:
					AudioManager.play_sfx("ui_click")
					SkillEffect.spawn_float_text(get_parent(), target_castle.position, "補給到達 +%d金 +%d糧" % [int(cargo_gold), int(cargo_food)], Color(0.55, 1.0, 0.68), 14)
					GameState.push_log("運輸車隊順利抵達【%s】，入庫金 %d、糧 %d！" % [target_castle.castle_name, int(cargo_gold), int(cargo_food)], Color(0.58, 0.98, 0.70))
	_finish()


func _on_plundered(raider: ArmyUnit) -> void:
	if is_done:
		return
	var loot_c := raider._find_nearest_friendly_castle()
	if loot_c != null:
		loot_c.gold += cargo_gold
		loot_c.food += cargo_food
	AudioManager.play_sfx("capture_win")
	SkillEffect.spawn_float_text(get_parent(), position, "劫糧成功 +%d金 +%d糧!" % [int(cargo_gold), int(cargo_food)], Color(1.0, 0.78, 0.25), 16)
	GameState.push_log("【%s】半路截殺運輸車，劫獲金 %d、糧 %d！" % [raider.general_name, int(cargo_gold), int(cargo_food)], Color(1.0, 0.72, 0.30))
	_finish()


func _pick_next_merchant_dest(cur: CastleEntity) -> CastleEntity:
	var cands: Array = []
	for c in GameState.castles:
		if is_instance_valid(c) and c != cur and c.position.distance_to(cur.position) < 2800.0:
			cands.append(c)
	if cands.is_empty():
		return null
	return cands[randi() % cands.size()] as CastleEntity


func _finish() -> void:
	is_done = true
	convoy_finished.emit(self)
	queue_free()


func serialize() -> Dictionary:
	return {
		"kind": kind, "faction_id": faction_id,
		"x": position.x, "y": position.y,
		"target_cid": target_castle.castle_id if is_instance_valid(target_castle) else 0,
		"cargo_gold": cargo_gold, "cargo_food": cargo_food,
	}


func _draw() -> void:
	var bob := sin(_bob_t) * 1.5
	var fcol := Color(0.88, 0.72, 0.28) if kind == "merchant" else GameData.get_faction_color(faction_id)
	# 柔和接地椭圆影或水面波纹
	if on_water:
		draw_arc(Vector2(0, 6), 24.0 + absf(bob) * 2.5, 0.0, TAU, 24, Color(0.86, 0.94, 0.98, 0.55), 1.6)
	else:
		draw_set_transform(Vector2(0, 8), 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 24.0, Color(0.05, 0.05, 0.04, 0.34))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var font: Font = GameData.ui_font if GameData.ui_font != null else ThemeDB.fallback_font
	var tag := "商隊" if kind == "merchant" else ("運船" if on_water else "運車")
	var tsz := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
	draw_rect(Rect2(-tsz.x * 0.5 - 5, 13, tsz.x + 10, 14), Color(0.10, 0.08, 0.05, 0.84))
	draw_rect(Rect2(-tsz.x * 0.5 - 5, 13, tsz.x + 10, 14), fcol, false, 1.0)
	draw_string(font, Vector2(-tsz.x * 0.5, 23), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.93, 0.68))
