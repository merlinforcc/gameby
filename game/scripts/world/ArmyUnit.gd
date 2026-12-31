extends Node2D
class_name ArmyUnit
## 国风高清武将/小兵队实体（M1 升级版）：
## - 分层陆/水 A* 寻路 (NavSystem)，彻底告别穿墙穿河，附淡金水墨行军路径线
## - 独立城门攻防：遇未攻破敌方城门自动先攻城门 (SIEGE_GATE)，破门后杀入城心
## - 自动水陆换船：入水自动切 Blender 128px 高清楼船战舰 + 水面波纹，水军享水上大幅加成
## - 支持 Blender 128px NPR 水墨高清模型 + 旋转淡金水墨选中光晕 Shader

signal unit_destroyed(unit: ArmyUnit)
signal unit_entered_castle(unit: ArmyUnit, castle: CastleEntity)

const RING_SHADER := preload("res://assets/shaders/selection_ring.gdshader")

enum State { IDLE, MOVE, PATROL, CHASE, ATTACK_UNIT, SIEGE_GATE, SIEGE_CASTLE, RETURN_CASTLE, CAPTURED }
enum Stance { AGGRESSIVE, DEFENSIVE, HOLD }
enum RetreatPolicy { LIGHT_WOUND, HEAVY_WOUND, FIGHT_TO_DEATH }

var faction_id: int = 1
var general_data: Dictionary = {}
var soldier_data: Dictionary = {}
var home_castle: CastleEntity = null

var general_id: int = 0
var general_name: String = ""
var portrait_id: int = 1
var is_squad: bool = false
var level: int = 1
var exp: int = 0
var leadership: int = 70
var force: int = 70
var intellect: int = 70
var loyalty: int = 90

var troops: int = 60
var max_troops: int = 60
var hp: float = 200.0
var max_hp: float = 200.0
var mp: float = 100.0
var max_mp: float = 100.0

var attack_power: float = 12.0
var defense_power: float = 3.0
var move_speed: float = 82.0
var attack_range: float = 42.0
var attack_interval: float = 1.05
var vision_range: float = 220.0
var archetype: String = "infantry"
var is_navy_unit: bool = false

var state: int = State.IDLE
var stance: int = Stance.DEFENSIVE
var retreat_policy: int = RetreatPolicy.HEAVY_WOUND

var move_target: Vector2 = Vector2.ZERO
var anchor_pos: Vector2 = Vector2.ZERO
var patrol_a: Vector2 = Vector2.ZERO
var patrol_b: Vector2 = Vector2.ZERO
var _patrol_to_b: bool = true

var _path_points: PackedVector2Array = PackedVector2Array()
var _path_idx: int = 0
var _repath_cd: float = 0.0
var on_water: bool = false

var attack_target_unit: ArmyUnit = null
var target_castle: CastleEntity = null
var target_gate: GateEntity = null

# M2 俘虏押解与半路劫囚系统
var captor_unit: ArmyUnit = null
var escorted_captives: Array = []  # Array[ArmyUnit]

var buff_attack_bonus: float = 0.0
var buff_timer: float = 0.0
var confused_timer: float = 0.0
var _dust_timer: float = 0.0

var is_dead: bool = false
var _is_selected: bool = false

# Blender 128px NPR 8方向×4帧动画系统
var _dir8: int = 0  # 0:S, 1:SW, 2:W, 3:NW, 4:N, 5:NE, 6:E, 7:SE
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _attack_anim_timer: float = 0.0
var _attack_cd: float = 0.0
var _hit_flash: float = 0.0
var _water_ripple: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D
var _ring_rect: ColorRect = null
var _retinue_root: Node2D = null
var _escort_sprites: Array[Sprite2D] = []
var _facing_dir: Vector2 = Vector2(1.0, 0.3)
var _banner_wave: float = 0.0
var _base_lead_scale: float = 0.32
var _base_lead_y: float = -24.0

const CLICK_RADIUS := 32.0


func setup(p_faction: int, g_rec: Dictionary, origin_castle: CastleEntity) -> void:
	faction_id = p_faction
	general_data = g_rec.duplicate(true)
	home_castle = origin_castle

	general_id = int(g_rec["id"])
	general_name = str(g_rec["name"])
	portrait_id = int(g_rec.get("portrait_id", 1))
	is_squad = bool(g_rec.get("is_squad", false))
	level = int(g_rec.get("level", 1))
	exp = int(g_rec.get("exp", 0))
	leadership = int(g_rec.get("leadership", 70))
	force = int(g_rec.get("force", 70))
	intellect = int(g_rec.get("intellect", 70))
	loyalty = int(g_rec.get("loyalty", 90))
	troops = int(g_rec.get("troops", 60))
	max_troops = int(g_rec.get("max_troops", 60))
	hp = float(g_rec.get("hp", 180.0))
	max_hp = float(g_rec.get("max_hp", 180.0))
	mp = float(g_rec.get("mp", 100.0))
	max_mp = float(g_rec.get("max_mp", 100.0))

	var sid := int(g_rec.get("soldier_id", 0))
	soldier_data = GameData.get_soldier(sid)
	archetype = str(soldier_data.get("archetype", "infantry"))
	is_navy_unit = (archetype == "navy")

	var base_atk := float(soldier_data.get("attack", 6))
	var base_def := float(soldier_data.get("defense", 1))
	var base_spd := int(soldier_data.get("speed", 1))
	var r_max := int(soldier_data.get("range_max", 1))
	var atk_int := int(soldier_data.get("attack_interval", 1))

	attack_power = base_atk * 2.2 + float(force) * 0.16 + float(level) * 1.2
	defense_power = base_def * 1.8 + float(leadership) * 0.05
	move_speed = 66.0 + float(base_spd) * 26.0
	if archetype == "catapult": move_speed = 48.0
	attack_range = 42.0 if r_max <= 2 else (120.0 + float(r_max) * 16.0)
	attack_interval = clampf(0.80 + float(atk_int) * 0.22, 0.72, 2.6)
	vision_range = 200.0 + float(int(soldier_data.get("vision", 1))) * 40.0

	anchor_pos = position
	move_target = position
	on_water = NavSystem.is_world_water(position)
	_apply_current_appearance()


func _ready() -> void:
	z_index = 30
	_banner_wave = randf() * TAU
	_ring_rect = ColorRect.new()
	_ring_rect.size = Vector2(82, 54)
	_ring_rect.position = Vector2(-41, -18)
	_ring_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rmat := ShaderMaterial.new()
	rmat.shader = RING_SHADER
	rmat.set_shader_parameter("ring_color", Color(0.96, 0.84, 0.42, 0.90))
	_ring_rect.material = rmat
	_ring_rect.visible = _is_selected
	add_child(_ring_rect)

	_retinue_root = Node2D.new()
	_retinue_root.z_index = -1
	add_child(_retinue_root)
	for _i in range(4):
		var es := Sprite2D.new()
		es.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_retinue_root.add_child(es)
		_escort_sprites.append(es)

	_apply_current_appearance()


func _apply_current_appearance() -> void:
	if not is_node_ready():
		return
	var tex: Texture2D = GameData.get_hd_unit_texture("warship" if on_water else archetype)
	if tex != null:
		sprite.texture = tex
		sprite.hframes = 1
		sprite.vframes = 1
		sprite.frame = 0
		sprite.material = null
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if on_water:
			_base_lead_scale = 0.36
			_base_lead_y = -24.0
		elif archetype == "cavalry":
			_base_lead_scale = 0.33
			_base_lead_y = -28.0
		elif archetype == "catapult":
			_base_lead_scale = 0.32
			_base_lead_y = -24.0
		else:
			_base_lead_scale = 0.28
			_base_lead_y = -24.0
		sprite.scale = Vector2(_base_lead_scale, _base_lead_scale)
		sprite.position = Vector2(0, _base_lead_y)
		sprite.modulate = Color(0.56, 0.57, 0.60, 0.90) if state == State.CAPTURED else Color(1.0, 1.0, 1.0, 1.0)

	# 随军亲卫小队贴图（非楼船、非投石车、非俘虏时展示多人军阵！）
	var escort_arch := archetype
	if escort_arch == "strategist": escort_arch = "infantry"
	var escort_tex: Texture2D = GameData.get_hd_unit_texture(escort_arch)
	var show_escorts := (not on_water) and (archetype != "catapult") and (state != State.CAPTURED) and (escort_tex != null)
	var esc_scale := _base_lead_scale * 0.74
	for es in _escort_sprites:
		es.texture = escort_tex
		es.scale = Vector2(esc_scale, esc_scale)
		es.visible = show_escorts
	_update_retinue_layout(0.0)
	queue_redraw()


func _update_retinue_layout(stride_phase: float) -> void:
	if _escort_sprites.is_empty():
		return
	var show_escorts := (not on_water) and (archetype != "catapult") and (state != State.CAPTURED)
	var vis_cnt := clampi(int(ceil(4.0 * float(troops) / float(maxi(1, max_troops)))), 0, 4) if show_escorts else 0
	var form := GameState.active_formation if faction_id == GameState.player_faction_id else 0
	var offsets: Array[Vector2] = []
	match form:
		1:  # 锥形突击阵
			offsets = [Vector2(-19, -9), Vector2(19, -9), Vector2(-30, 4), Vector2(30, 4)]
		2:  # 掩月弧阵
			offsets = [Vector2(-21, -10), Vector2(21, -10), Vector2(-28, 9), Vector2(28, 9)]
		3:  # 双翼突阵
			offsets = [Vector2(-25, -7), Vector2(25, -7), Vector2(-27, 10), Vector2(27, 10)]
		4:  # 方石铁壁阵
			offsets = [Vector2(-18, -11), Vector2(18, -11), Vector2(-18, 9), Vector2(18, 9)]
		_:  # 横列稳阵
			offsets = [Vector2(-21, -5), Vector2(21, -5), Vector2(-33, 6), Vector2(33, 6)]
	var flip_x := _facing_dir.x < -0.05
	for i in range(_escort_sprites.size()):
		var es := _escort_sprites[i]
		es.visible = (i < vis_cnt)
		if es.visible:
			var hop := absf(sin(stride_phase + float(i) * 1.15)) * 3.2
			es.position = offsets[i] + Vector2(0, _base_lead_y * 0.72 - hop)
			es.flip_h = flip_x
			es.modulate = Color(0.92, 0.91, 0.88, 0.96)


func _process(delta: float) -> void:
	if is_dead:
		return

	_banner_wave += delta * 3.8
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 5.0)
		var base_c := Color(0.56, 0.57, 0.60, 0.90) if state == State.CAPTURED else Color(1.0, 1.0, 1.0, 1.0)
		sprite.modulate = base_c.lerp(Color(1.4, 0.72, 0.62, 1.0), _hit_flash)

	if GameState.paused or GameState.is_game_over:
		return

	var dt := delta * GameState.speed_mult
	if not is_squad:
		mp = minf(max_mp, mp + dt * 3.6)
	if buff_timer > 0.0:
		buff_timer -= dt
		if buff_timer <= 0.0: buff_attack_bonus = 0.0
	if confused_timer > 0.0:
		confused_timer -= dt
		queue_redraw()
		return
	if _attack_cd > 0.0: _attack_cd -= dt
	if _attack_anim_timer > 0.0: _attack_anim_timer -= dt
	if _repath_cd > 0.0: _repath_cd -= dt

	# 自动水陆换船检测（江河渡水变楼船，登岸复陆军！）
	var now_water := NavSystem.is_world_water(position)
	if now_water != on_water:
		on_water = now_water
		_apply_current_appearance()
	if on_water:
		_water_ripple += dt * 3.5

	# M2 俘虏押解状态：紧随押解敌将前进；若押解者倒下则当场获救！
	if state == State.CAPTURED:
		if not is_instance_valid(captor_unit) or captor_unit.is_dead or captor_unit.state == State.CAPTURED:
			rescue_from_captor()
			return
		var follow_pos := captor_unit.position - Vector2(cos(float(captor_unit._dir8) * PI * 0.25), sin(float(captor_unit._dir8) * PI * 0.25)) * 28.0
		var diff := follow_pos - position
		if diff.length() > 8.0:
			_update_facing(diff.normalized())
			position += diff.normalized() * minf(captor_unit.move_speed * 1.1 * dt, diff.length())
			_step_animation(dt, true)
		else:
			_step_animation(dt, false)
		queue_redraw()
		return

	if state != State.RETURN_CASTLE and _should_retreat():
		var safe_c := _find_nearest_friendly_castle()
		if safe_c != null:
			command_enter_castle(safe_c)

	var is_moving := false
	match state:
		State.IDLE:
			_scan_for_enemies()
		State.MOVE:
			is_moving = true
			if _follow_path(dt):
				anchor_pos = position
				state = State.IDLE
				is_moving = false
			elif stance == Stance.AGGRESSIVE:
				_scan_for_enemies()
		State.PATROL:
			is_moving = true
			if _follow_path(dt):
				_patrol_to_b = not _patrol_to_b
				_request_path(patrol_b if _patrol_to_b else patrol_a)
			_scan_for_enemies()
		State.CHASE:
			if not is_instance_valid(attack_target_unit) or attack_target_unit.is_dead or not GameState.are_hostile(faction_id, attack_target_unit.faction_id):
				attack_target_unit = null
				state = State.IDLE
			else:
				var dist := position.distance_to(attack_target_unit.position)
				if stance == Stance.DEFENSIVE and position.distance_to(anchor_pos) > vision_range * 1.45:
					attack_target_unit = null
					command_move(anchor_pos)
				elif dist <= attack_range:
					state = State.ATTACK_UNIT
				else:
					is_moving = true
					if _repath_cd <= 0.0:
						_repath_cd = 0.75
						_request_path(attack_target_unit.position)
					_follow_path(dt)
		State.ATTACK_UNIT:
			if not is_instance_valid(attack_target_unit) or attack_target_unit.is_dead or not GameState.are_hostile(faction_id, attack_target_unit.faction_id):
				attack_target_unit = null
				state = State.IDLE
			else:
				if position.distance_to(attack_target_unit.position) > attack_range + 16.0:
					if stance == Stance.HOLD:
						attack_target_unit = null; state = State.IDLE
					else:
						state = State.CHASE
				else:
					_update_facing(attack_target_unit.position - position)
					_try_attack_unit(attack_target_unit)
		State.SIEGE_GATE:
			if not is_instance_valid(target_gate) or target_gate.is_breached() or not GameState.are_hostile(faction_id, target_gate.get_faction_id()):
				var next_castle := target_castle
				target_gate = null
				if is_instance_valid(next_castle) and GameState.are_hostile(faction_id, next_castle.faction_id):
					command_siege_castle(next_castle)
				else:
					state = State.IDLE
			else:
				var gdist := maxf(attack_range, 44.0)
				if position.distance_to(target_gate.position) > gdist:
					is_moving = true
					_follow_path(dt)
				else:
					_update_facing(target_gate.position - position)
					_try_siege_gate(target_gate)
		State.SIEGE_CASTLE:
			if not is_instance_valid(target_castle) or not GameState.are_hostile(faction_id, target_castle.faction_id):
				target_castle = null; state = State.IDLE
			else:
				# 若所有城门完好且非超远程投石车，优先攻破最近一扇城门！
				if attack_range < 140.0 and not target_castle.has_any_breached_gate():
					var gate := target_castle.get_nearest_intact_gate(position)
					if gate != null:
						target_gate = gate
						state = State.SIEGE_GATE
						_request_path(gate.position)
						return
				var siege_d := maxf(attack_range, CastleEntity.INTERACT_RADIUS + 14.0)
				if position.distance_to(target_castle.position) > siege_d:
					is_moving = true
					_follow_path(dt)
				else:
					_update_facing(target_castle.position - position)
					_try_siege_castle(target_castle)
		State.RETURN_CASTLE:
			if not is_instance_valid(target_castle) or target_castle.faction_id != faction_id:
				target_castle = _find_nearest_friendly_castle()
				if target_castle == null: state = State.IDLE; return
				_request_path(target_castle.position)
			is_moving = true
			if position.distance_to(target_castle.position) <= CastleEntity.INTERACT_RADIUS * 0.9 or _follow_path(dt):
				if position.distance_to(target_castle.position) <= CastleEntity.INTERACT_RADIUS * 1.15:
					_enter_castle(target_castle)
					return

	_apply_soft_separation(dt)
	_step_animation(dt, is_moving or _attack_anim_timer > 0.0)
	queue_redraw()


func _request_path(dest: Vector2) -> void:
	move_target = dest
	_path_points = NavSystem.find_path(position, dest, faction_id, is_navy_unit, true)
	_path_idx = 0


func _follow_path(dt: float) -> bool:
	if _path_idx >= _path_points.size():
		return true
	var wp: Vector2 = _path_points[_path_idx]
	# 检查前方格子是否是未攻破的敌方城门：自动切换为攻门！
	var next_cell := NavSystem.world_to_cell(position.move_toward(wp, 22.0))
	var blocking_gate := NavSystem.get_blocking_enemy_gate_at(next_cell, faction_id) as GateEntity
	if blocking_gate != null and state != State.SIEGE_GATE:
		target_gate = blocking_gate
		if target_castle == null:
			target_castle = blocking_gate.owner_castle
		state = State.SIEGE_GATE
		return false

	var eff_speed := move_speed * _get_formation_speed_mult()
	if on_water:
		eff_speed *= (1.40 if is_navy_unit else 0.58)

	var diff := wp - position
	var dist := diff.length()
	if dist <= 12.0:
		_path_idx += 1
		return _path_idx >= _path_points.size()
	var dir := diff / dist
	_update_facing(dir)
	position += dir * minf(eff_speed * dt, dist)
	position.x = clampf(position.x, 30.0, GameData.WORLD_WIDTH - 30.0)
	position.y = clampf(position.y, 30.0, GameData.WORLD_HEIGHT - 30.0)
	if not on_water:
		_dust_timer += dt
		var dust_iv := 0.28 if archetype == "cavalry" else 0.52
		if _dust_timer >= dust_iv:
			_dust_timer = 0.0
			SkillEffect.spawn_dust(get_parent(), position + Vector2(0, 6), Color(0.76, 0.70, 0.56, 0.42), 11.0 if archetype == "cavalry" else 7.5)
	return false


func _apply_soft_separation(dt: float) -> void:
	for other in GameState.armies:
		if other == self or not is_instance_valid(other) or other.is_dead: continue
		var diff: Vector2 = position - other.position
		var d := diff.length()
		if d > 0.1 and d < 66.0:
			var push := (diff / d) * (66.0 - d) * minf(1.0, dt * 3.8)
			var cand := position + push
			if NavSystem.get_cell_type(NavSystem.world_to_cell(cand).x, NavSystem.world_to_cell(cand).y) != NavSystem.CELL_WALL:
				position = cand


func _update_facing(dir: Vector2) -> void:
	if dir.length_squared() < 0.001: return
	_facing_dir = dir.normalized()
	var ang := atan2(-dir.x, dir.y)
	if ang < 0.0: ang += TAU
	_dir8 = int(round(ang / (TAU / 8.0))) % 8
	if sprite != null:
		sprite.flip_h = (_facing_dir.x < -0.05)


func _step_animation(dt: float, active: bool) -> void:
	if active:
		_anim_timer += dt * 7.2
	else:
		_anim_timer = lerpf(_anim_timer, round(_anim_timer / PI) * PI, minf(1.0, dt * 8.0))
	if sprite != null:
		var stride_hop := absf(sin(_anim_timer)) * (4.2 if active and not on_water else (2.2 if on_water else 0.0))
		var lunge := Vector2.ZERO
		if _attack_anim_timer > 0.0:
			var lp := sin((_attack_anim_timer / 0.55) * PI)
			lunge = _facing_dir * (10.0 * lp)
			sprite.rotation = (0.14 if _facing_dir.x >= 0.0 else -0.14) * lp
		else:
			sprite.rotation = sin(_anim_timer) * (0.045 if active else 0.0)
		sprite.position = Vector2(lunge.x, _base_lead_y - stride_hop + lunge.y * 0.5)
	_update_retinue_layout(_anim_timer if active else 0.0)


func _scan_for_enemies() -> void:
	var search_r := vision_range * (1.45 if stance == Stance.AGGRESSIVE else 1.0)
	if stance == Stance.HOLD: search_r = attack_range + 20.0
	var best: ArmyUnit = null
	var best_d := search_r
	for u in GameState.armies:
		if not is_instance_valid(u) or u.is_dead or u.state == State.CAPTURED or not GameState.are_hostile(faction_id, u.faction_id): continue
		var d := position.distance_to(u.position)
		if d < best_d: best_d = d; best = u
	if best != null:
		attack_target_unit = best
		state = State.ATTACK_UNIT if best_d <= attack_range else State.CHASE


func _get_counter_mult(target: ArmyUnit) -> float:
	var ta := target.archetype
	if archetype == "spearman" and ta == "cavalry": return 1.38
	if archetype == "cavalry" and (ta == "archer" or ta == "strategist" or ta == "infantry"): return 1.28
	if archetype == "archer" and (ta == "spearman" or ta == "strategist"): return 1.22
	if archetype == "infantry" and ta == "spearman": return 1.16
	if archetype == "strategist" and ta == "infantry": return 1.18
	if archetype == "cavalry" and ta == "spearman": return 0.78
	return 1.0


func _get_formation_atk_mult() -> float:
	if faction_id != GameState.player_faction_id: return 1.0
	match GameState.active_formation:
		1: return 1.20  # 锥形强攻
		2: return 1.12  # 掩月均衡
		3: return 1.08  # 双翼突击
		4: return 0.94  # 方石守阵
	return 1.0


func _get_formation_def_mult() -> float:
	if faction_id != GameState.player_faction_id: return 1.0
	match GameState.active_formation:
		0: return 1.16  # 横列稳守
		1: return 0.90  # 锥形
		2: return 1.12  # 掩月
		4: return 1.32  # 方石铁壁
	return 1.0


func _get_formation_speed_mult() -> float:
	if faction_id != GameState.player_faction_id: return 1.0
	match GameState.active_formation:
		1: return 1.10
		3: return 1.18
		4: return 0.85
	return 1.0


func _try_attack_unit(target: ArmyUnit) -> void:
	if _attack_cd > 0.0: return
	if target.state == State.CAPTURED:
		attack_target_unit = null
		state = State.IDLE
		return
	_attack_cd = attack_interval
	_attack_anim_timer = 0.55

	if not is_squad and faction_id != GameState.player_faction_id and mp >= 30.0:
		for m in GameData.get_general_unlocked_magics(general_data, level):
			var sk := str(m.get("skill_key", ""))
			if int(m["target_side"]) == 1 and sk != "persuade" and mp >= float(m["mp_cost"]):
				if sk == "ultimate" and hp > max_hp * 0.5:
					continue
				cast_magic(m, target.position)
				return

	var water_mult := 1.38 if (on_water and is_navy_unit) else (0.72 if on_water else 1.0)
	var counter_mult := _get_counter_mult(target)
	var eff_atk := (attack_power + buff_attack_bonus) * water_mult * counter_mult * _get_formation_atk_mult() * (0.55 + 0.45 * float(troops) / float(maxi(1, max_troops)))
	var eff_def := target.defense_power * target._get_formation_def_mult() * (1.30 if (target.on_water and target.is_navy_unit) else 1.0)
	var dmg := maxf(4.0, eff_atk - eff_def * 0.52)
	if attack_range > 70.0:
		AudioManager.play_sfx("arrow_fly", 160, -8.0)
		var fx := SkillEffect.new()
		get_parent().add_child(fx)
		fx.setup_projectile(position + Vector2(0, -18), target, dmg, Color(1.0, 0.92, 0.65), "stone" if archetype == "catapult" else "arrow", self)
	else:
		AudioManager.play_sfx("hit_sword", 180, -8.0)
		target.take_damage(dmg, self)


func _try_siege_gate(gate: GateEntity) -> void:
	if _attack_cd > 0.0: return
	_attack_cd = attack_interval
	_attack_anim_timer = 0.55
	var siege_mult := 2.6 if archetype == "catapult" else 1.15
	var dmg := (attack_power + buff_attack_bonus) * 0.95 * siege_mult
	gate.take_damage(dmg, faction_id)
	SkillEffect.spawn_dust(get_parent(), gate.position, Color(0.55, 0.46, 0.35, 0.62), 16.0)
	SkillEffect.spawn_float_text(get_parent(), gate.position, "-%d" % int(round(dmg)), Color(1.0, 0.72, 0.35), 13)
	if not is_squad: gain_exp(3)


func _try_siege_castle(castle: CastleEntity) -> void:
	if _attack_cd > 0.0: return
	_attack_cd = attack_interval
	_attack_anim_timer = 0.55
	var siege_mult := 2.6 if archetype == "catapult" else 1.0
	var dmg := (attack_power + buff_attack_bonus) * 0.85 * siege_mult
	if attack_range > 70.0:
		AudioManager.play_sfx("arrow_fly", 220, -8.0)
		var fx := SkillEffect.new()
		get_parent().add_child(fx)
		fx.setup_ring(castle.position + castle.palace_local_pos, 38.0, Color(0.95, 0.72, 0.35), 0.32)
	castle.take_siege_damage(dmg, faction_id)
	SkillEffect.spawn_dust(get_parent(), castle.position + castle.palace_local_pos, Color(0.52, 0.42, 0.34, 0.58), 18.0)
	if not is_squad: gain_exp(4)


func take_damage(amount: float, attacker: ArmyUnit) -> void:
	if is_dead or state == State.CAPTURED: return
	_hit_flash = 1.0
	hp -= amount
	troops = maxi(1, int(ceil(float(max_troops) * maxf(0.0, hp / maxf(1.0, max_hp)))))
	var is_big := amount >= 38.0
	SkillEffect.spawn_float_text(get_parent(), position, "-%d" % int(round(amount)), Color(1.0, 0.42, 0.24) if is_big else Color(1.0, 0.90, 0.72), 16 if is_big else 13)
	if attacker != null and state == State.IDLE and stance != Stance.HOLD:
		attack_target_unit = attacker; state = State.CHASE
	if hp <= 0.0:
		hp = 0.0; troops = 0
		_release_all_captives()
		if attacker != null and is_instance_valid(attacker) and not attacker.is_squad:
			attacker.gain_exp(30)
		if is_squad:
			is_dead = true
			AudioManager.play_sfx("dead_catapult" if archetype == "catapult" else "dead_1")
			SkillEffect.spawn_dust(get_parent(), position, Color(0.28, 0.24, 0.20, 0.78), 24.0)
			GameState.push_log("%s全軍覆沒！" % general_name, Color(0.90, 0.55, 0.45))
			unit_destroyed.emit(self)
			queue_free()
		else:
			AudioManager.play_sfx("dead_horse" if archetype == "cavalry" else "dead_2")
			_handle_general_defeat(attacker)


func _handle_general_defeat(attacker: ArmyUnit) -> void:
	_sync_back_to_dict()
	# M2 核心：武将不死！若被敌方活体武将击溃，高概率现场被生擒押解（灰阶跟随敌将，半路可劫囚！）
	if attacker != null and is_instance_valid(attacker) and not attacker.is_dead and not attacker.is_squad and attacker.state != State.CAPTURED and randf() < 0.65:
		_capture_by(attacker)
		return
	var my_castle := _find_nearest_friendly_castle()
	is_dead = true
	if my_castle != null:
		general_data["hp"] = max_hp * 0.25
		general_data["troops"] = 0
		my_castle.accept_returning_general(general_data)
		GameState.push_log("【%s】負傷突圍，撤回【%s】休整！" % [general_name, my_castle.castle_name], Color(0.95, 0.78, 0.48))
	else:
		# 无己方城池可退：流亡至原野或被押入敌城
		var enemy_fid := attacker.faction_id if (attacker != null and is_instance_valid(attacker)) else 0
		var ec := _find_nearest_castle_of(enemy_fid) if enemy_fid != 0 else null
		if ec != null:
			ec.imprison_general(general_data)
	unit_destroyed.emit(self)
	queue_free()


func _capture_by(captor: ArmyUnit) -> void:
	state = State.CAPTURED
	captor_unit = captor
	captor.escorted_captives.append(self)
	hp = 1.0
	troops = 0
	set_selected(false)
	GameState.selected_armies.erase(self)
	GameState.selection_changed.emit()
	sprite.modulate = Color(0.55, 0.56, 0.60, 0.90)
	SkillEffect.spawn_float_text(get_parent(), position, "擒獲！", Color(1.0, 0.78, 0.28), 16)
	GameState.push_log("【%s】生擒敵將【%s】正押解回城！（中途擊潰押解者即可劫囚！）" % [captor.general_name, general_name], Color(1.0, 0.80, 0.36))
	# 若押解者为 AI，则优先回最近己城入牢
	if captor.faction_id != GameState.player_faction_id:
		var home := captor._find_nearest_friendly_castle()
		if home != null:
			captor.command_enter_castle(home)


func rescue_from_captor() -> void:
	if state != State.CAPTURED:
		return
	captor_unit = null
	sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
	hp = max_hp * 0.38
	troops = maxi(12, int(max_troops * 0.35))
	state = State.IDLE
	AudioManager.play_sfx("capture_win")
	SkillEffect.spawn_float_text(get_parent(), position, "劫囚獲救！", Color(0.45, 1.0, 0.65), 16)
	GameState.push_log("半路劫囚成功！【%s】脫險歸隊，正撤回己城休整！" % general_name, Color(0.45, 1.0, 0.68))
	var safe_c := _find_nearest_friendly_castle()
	if safe_c != null:
		command_enter_castle(safe_c)


func _release_all_captives() -> void:
	for cap in escorted_captives.duplicate():
		if is_instance_valid(cap) and not cap.is_dead and cap.state == State.CAPTURED:
			cap.rescue_from_captor()
	escorted_captives.clear()


func gain_exp(amount: int) -> void:
	exp += amount
	var tbl: Array = GameData.config.get("general_level_exp", [])
	while level < tbl.size() and exp >= int(tbl[level]):
		level += 1
		max_troops += 15; max_hp += 18.0; hp = minf(max_hp, hp + 24.0); attack_power += 1.5
		if faction_id == GameState.player_faction_id:
			AudioManager.play_sfx("level_up")
			SkillEffect.spawn_float_text(get_parent(), position, "升至 Lv.%d！" % level, Color(1.0, 0.92, 0.35), 16)
			GameState.push_log("武將【%s】升至 Lv.%d！" % [general_name, level], Color(1.0, 0.90, 0.35))


func cast_magic(magic: Dictionary, target_world: Vector2) -> bool:
	if state == State.CAPTURED:
		return false
	var skey := str(magic.get("skill_key", ""))
	if skey == "ultimate":
		if hp > max_hp * 0.55:
			if faction_id == GameState.player_faction_id:
				GameState.push_log("【怒殺技】須在體力低於一半時方可爆發！", Color(1.0, 0.65, 0.45))
			return false
		mp = 0.0
	else:
		var cost := float(magic.get("mp_cost", 20))
		if mp < cost:
			if faction_id == GameState.player_faction_id:
				GameState.push_log("【%s】技力不足！" % general_name, Color(0.95, 0.65, 0.45))
			return false
		mp -= cost

	_hit_flash = 0.9
	_attack_anim_timer = 0.75
	var m_name := str(magic["name"])
	var dmg_base := float(magic.get("damage", 20))
	var aoe_px := maxf(84.0, float(magic.get("aoe_radius", 3)) * 30.0)
	var target_side := int(magic.get("target_side", 1))
	var is_line := bool(magic.get("is_line", false)) or ("斬" in m_name) or ("波" in m_name) or ("箭" in m_name)
	var power := dmg_base * (1.25 + float(intellect if int(magic.get("magic_type", 1)) == 1 else force) / 80.0)
	if skey == "ultimate": power *= 2.35

	var flc_key := "fire"; var sfx_key := "skill_fire"
	if "火龍" in m_name: flc_key = "fire_dragon"
	elif "火炎" in m_name: flc_key = "fire_big"
	elif "石" in m_name: flc_key = "rock"; sfx_key = "skill_rock"
	elif "雷" in m_name: flc_key = "thunder"; sfx_key = "skill_thunder"
	elif "斬" in m_name: flc_key = "slash"; sfx_key = "skill_slash"
	elif "波" in m_name: flc_key = "spear_wave"; sfx_key = "skill_slash"
	elif "箭" in m_name: flc_key = "arrow_rain"; sfx_key = "arrow_fly"
	elif "補血" in m_name: flc_key = "heal"; sfx_key = "skill_buff"
	elif "鼓舞" in m_name: flc_key = "buff"; sfx_key = "skill_buff"
	elif "大喝" in m_name or "迷惑" in m_name or "說服" in m_name: flc_key = "debuff"; sfx_key = "skill_shout"
	elif "怒殺" in m_name: flc_key = "ultimate"; sfx_key = "skill_thunder"

	AudioManager.play_sfx(sfx_key, 90, -1.5)
	if skey == "ultimate":
		GameState.ultimate_cutin_requested.emit(general_name, portrait_id, m_name, GameData.get_faction_color(faction_id))
		GameState.camera_shake_requested.emit(14.0, 0.55)
	elif flc_key in ["fire_dragon", "rock", "thunder"]:
		GameState.camera_shake_requested.emit(7.0, 0.30)

	# 1. 定向直线武技（一气斩/月气斩/爆发斩、气动波/炫风波/爆烈波、穿心箭/乱矢箭/万箭齐发）
	if is_line:
		var dir := (target_world - position).normalized()
		if dir.length_squared() < 0.001:
			dir = Vector2(cos(float(_dir8) * PI * 0.25), sin(float(_dir8) * PI * 0.25))
		_update_facing(dir)
		var l_len := 280.0 + dmg_base * 6.0
		var l_w := 56.0 + dmg_base * 0.8
		var l_kind := "slash" if ("斬" in m_name) else ("spear" if ("波" in m_name) else "arrow")
		var fx := SkillEffect.new()
		get_parent().add_child(fx)
		fx.setup_line_skill(position, dir, l_len, l_w, l_kind)
		for u in GameState.armies:
			if not is_instance_valid(u) or u.is_dead or u.state == State.CAPTURED or not GameState.are_hostile(faction_id, u.faction_id):
				continue
			var rel: Vector2 = u.position - position
			var proj := rel.dot(dir)
			if proj >= -10.0 and proj <= l_len + 20.0:
				var perp_d := absf(rel.cross(dir))
				if perp_d <= l_w * 0.65:
					u.take_damage(power, self)
		for c in GameState.castles:
			if is_instance_valid(c) and GameState.are_hostile(faction_id, c.faction_id):
				for g in c.gates:
					if is_instance_valid(g) and not g.is_breached():
						var grel: Vector2 = g.position - position
						if grel.dot(dir) >= 0.0 and grel.dot(dir) <= l_len + 25.0 and absf(grel.cross(dir)) <= l_w * 0.65:
							g.take_damage(power * 0.75, faction_id)
		GameState.push_log("【%s】施展定向武技【%s】！" % [general_name, m_name], Color(1.0, 0.88, 0.35))
		return true

	# 2. 说服技（招揽敌将或野外在野名将）
	if skey == "persuade":
		var fx_p := SkillEffect.new()
		get_parent().add_child(fx_p)
		fx_p.setup_flc_skill(target_world, "debuff", 1.1)
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and not u.is_squad and u.state != State.CAPTURED and (u.faction_id == 0 or GameState.are_hostile(faction_id, u.faction_id)):
				if u.position.distance_to(target_world) <= 120.0:
					var bonus := 0.32 if u.faction_id == 0 else 0.0
					if randf() <= clampf(0.50 + bonus + float(intellect - u.loyalty) / 135.0, 0.14, 0.90):
						u.faction_id = faction_id; u.loyalty = 85; u._apply_current_appearance(); u.command_stop()
						AudioManager.play_sfx("capture_win")
						SkillEffect.spawn_float_text(get_parent(), u.position, "歸順！", Color(0.45, 1.0, 0.65), 16)
						GameState.push_log("說服成功！【%s】率部歸順 %s！" % [u.general_name, GameData.get_faction_name(faction_id)], Color(0.45, 1.0, 0.65))
					else:
						SkillEffect.spawn_float_text(get_parent(), u.position, "說服未果", Color(0.95, 0.72, 0.45), 13)
						GameState.push_log("對【%s】施展說服技未果。" % u.general_name, Color(0.9, 0.75, 0.55))
					return true
		return true

	# 3. 范围技（火/石/雷/怒杀/鼓舞/大喝/迷惑/补血）
	var fx := SkillEffect.new()
	get_parent().add_child(fx)
	var fx_pos := position if (target_side == 2 or skey == "ultimate") else target_world
	fx.setup_flc_skill(fx_pos, flc_key, 1.45 if skey == "ultimate" else 1.15)

	if target_side == 2 or flc_key == "heal":
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and u.state != State.CAPTURED and u.faction_id == faction_id and u.position.distance_to(position) <= aoe_px + 30.0:
				if int(magic.get("ally_buff", 0)) > 0:
					u.buff_attack_bonus = float(magic["ally_buff"]) * 3.8; u.buff_timer = 16.0
					SkillEffect.spawn_float_text(get_parent(), u.position, "士氣大振！", Color(1.0, 0.90, 0.35), 14)
				else:
					var heal_amt := 55.0 + float(intellect) * 0.45
					u.hp = minf(u.max_hp, u.hp + heal_amt); u.troops = mini(u.max_troops, u.troops + 18)
					SkillEffect.spawn_float_text(get_parent(), u.position, "+%d" % int(heal_amt), Color(0.38, 0.98, 0.58), 15)
	else:
		for u in GameState.armies:
			if not is_instance_valid(u) or u.is_dead or u.state == State.CAPTURED or not GameState.are_hostile(faction_id, u.faction_id): continue
			if u.position.distance_to(fx_pos) <= aoe_px:
				if skey == "confuse":
					u.confused_timer = 7.5
					SkillEffect.spawn_float_text(get_parent(), u.position, "迷惑！", Color(0.84, 0.48, 1.0), 15)
				if int(magic.get("enemy_debuff", 0)) > 0:
					u.buff_attack_bonus = -float(magic["enemy_debuff"]) * 3.2; u.buff_timer = 12.0
					SkillEffect.spawn_float_text(get_parent(), u.position, "士氣受挫", Color(0.88, 0.52, 0.96), 13)
				if power > 1.0:
					u.take_damage(power, self)
		for c in GameState.castles:
			if is_instance_valid(c) and GameState.are_hostile(faction_id, c.faction_id):
				if c.position.distance_to(fx_pos) <= aoe_px + 85.0 and power > 1.0:
					c.take_siege_damage(power * 0.6, faction_id)
				for g in c.gates:
					if is_instance_valid(g) and not g.is_breached() and g.position.distance_to(fx_pos) <= aoe_px + 30.0 and power > 1.0:
						g.take_damage(power * 0.65, faction_id)

	GameState.push_log("【%s】施展武將技【%s】！" % [general_name, m_name], Color(1.0, 0.88, 0.35))
	return true


func command_move(dest: Vector2) -> void:
	anchor_pos = dest
	attack_target_unit = null
	target_castle = null
	target_gate = null
	state = State.MOVE
	_request_path(dest)


func command_patrol(dest: Vector2) -> void:
	patrol_a = position; patrol_b = dest; _patrol_to_b = true
	attack_target_unit = null; target_castle = null; target_gate = null
	state = State.PATROL
	_request_path(dest)


func command_attack_unit(target: ArmyUnit) -> void:
	attack_target_unit = target; target_castle = null; target_gate = null
	state = State.CHASE
	_request_path(target.position)


func command_siege_gate(gate: GateEntity) -> void:
	target_gate = gate
	target_castle = gate.owner_castle
	attack_target_unit = null
	state = State.SIEGE_GATE
	_request_path(gate.position)


func command_siege_castle(castle: CastleEntity) -> void:
	target_castle = castle
	attack_target_unit = null
	if attack_range < 140.0 and not castle.has_any_breached_gate():
		var g := castle.get_nearest_intact_gate(position)
		if g != null:
			target_gate = g
			state = State.SIEGE_GATE
			_request_path(g.position)
			return
	target_gate = null
	state = State.SIEGE_CASTLE
	_request_path(castle.position)


func command_enter_castle(castle: CastleEntity) -> void:
	target_castle = castle; attack_target_unit = null; target_gate = null
	state = State.RETURN_CASTLE
	_request_path(castle.position)


func command_stop() -> void:
	attack_target_unit = null; target_castle = null; target_gate = null
	_path_points = PackedVector2Array(); _path_idx = 0
	anchor_pos = position; state = State.IDLE


func _should_retreat() -> bool:
	var ratio := hp / maxf(1.0, max_hp)
	match retreat_policy:
		RetreatPolicy.LIGHT_WOUND: return ratio < 0.66
		RetreatPolicy.HEAVY_WOUND: return ratio < 0.25
		_: return false


func _find_nearest_friendly_castle() -> CastleEntity:
	return _find_nearest_castle_of(faction_id)


func _find_nearest_castle_of(fid: int) -> CastleEntity:
	var best: CastleEntity = null
	var best_d := INF
	for c in GameState.castles:
		if is_instance_valid(c) and c.faction_id == fid:
			var d := position.distance_to(c.position)
			if d < best_d: best_d = d; best = c
	return best


func _sync_back_to_dict() -> void:
	general_data["level"] = level; general_data["exp"] = exp
	general_data["troops"] = troops; general_data["max_troops"] = max_troops
	general_data["hp"] = hp; general_data["max_hp"] = max_hp
	general_data["mp"] = mp; general_data["loyalty"] = loyalty


func _enter_castle(castle: CastleEntity) -> void:
	if is_dead: return
	is_dead = true
	# 将押解途中的敌方俘虏一并关入该城地牢！
	for cap in escorted_captives:
		if is_instance_valid(cap) and not cap.is_dead and cap.state == State.CAPTURED:
			cap._sync_back_to_dict()
			castle.imprison_general(cap.general_data)
			cap.is_dead = true
			cap.unit_destroyed.emit(cap)
			cap.queue_free()
	escorted_captives.clear()
	_sync_back_to_dict()
	castle.accept_returning_general(general_data)
	unit_entered_castle.emit(self, castle)
	queue_free()


func set_selected(sel: bool) -> void:
	_is_selected = sel
	if _ring_rect != null:
		_ring_rect.visible = sel


func contains_world_point(world_pos: Vector2) -> bool:
	return position.distance_to(world_pos) <= CLICK_RADIUS


func serialize() -> Dictionary:
	_sync_back_to_dict()
	return {
		"faction_id": faction_id, "x": position.x, "y": position.y,
		"stance": stance, "retreat_policy": retreat_policy,
		"general_data": general_data,
	}


func _draw() -> void:
	var fcol := GameData.get_faction_color(faction_id)
	var font: Font = GameData.ui_font if GameData.ui_font != null else ThemeDB.fallback_font

	# 选中部队时绘制淡金水墨 A* 行军路线引导线
	if _is_selected and _path_idx < _path_points.size():
		var prev := Vector2.ZERO
		for i in range(_path_idx, _path_points.size()):
			var rel := _path_points[i] - position
			draw_line(prev, rel, Color(0.96, 0.86, 0.44, 0.62), 2.0, true)
			prev = rel
		draw_circle(prev, 4.5, Color(0.96, 0.86, 0.44, 0.85))

	# 柔和落地椭圆墨影 或 战船破浪白沫航迹
	if on_water:
		var r1 := 24.0 + fmod(_water_ripple * 9.0, 18.0)
		var a1 := 1.0 - (r1 - 24.0) / 18.0
		draw_set_transform(Vector2(0, 8), 0.0, Vector2(1.15, 0.52))
		draw_arc(Vector2.ZERO, r1, 0.0, TAU, 28, Color(0.88, 0.96, 0.99, a1 * 0.68), 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_set_transform(Vector2(0, 7), 0.0, Vector2(1.0, 0.44))
		draw_circle(Vector2.ZERO, 34.0 if archetype != "catapult" else 30.0, Color(0.04, 0.05, 0.03, 0.30))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if confused_timer > 0.0:
		draw_arc(Vector2(0, -56), 11.0, 0.0, TAU, 16, Color(0.85, 0.35, 1.0, 0.9), 2.0)

	# 军阵飘扬丝绸小帅旗（无失真辨识敌我势力，保留精绘原画盔甲质感！）
	if state != State.CAPTURED:
		var fx := 18.0 if _facing_dir.x >= 0.0 else -20.0
		var ftop := -68.0
		var wv := sin(_banner_wave) * 2.2
		draw_line(Vector2(fx, -28), Vector2(fx, ftop), Color(0.24, 0.16, 0.09), 1.8)
		draw_circle(Vector2(fx, ftop - 1.5), 2.0, Color(0.96, 0.80, 0.32))
		var bpts := PackedVector2Array([
			Vector2(fx + 1, ftop),
			Vector2(fx + 20, ftop + 2 + wv),
			Vector2(fx + 17, ftop + 13 + wv * 0.7),
			Vector2(fx + 1, ftop + 14),
		])
		draw_colored_polygon(bpts, fcol)
		draw_polyline(bpts, Color(0.96, 0.84, 0.44, 0.9), 1.0)
		draw_string(font, Vector2(fx + 4.5, ftop + 11.5 + wv * 0.3), GameData.get_faction_banner_char(faction_id), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.96, 0.76))

	# 极简黑漆描金名牌 + 一体化纤细血条/技力条（告别丑陋悬空方块血条！）
	var text := ""
	if state == State.CAPTURED:
		text = "[俘] %s" % general_name
	elif on_water:
		text = "%s[樓船] %d" % [general_name, troops]
	else:
		text = "%s  %d" % [general_name, troops]
	var tsz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	var pw := maxf(54.0, tsz.x + 14.0)
	var px0 := -pw * 0.5
	var py0 := 14.0
	draw_rect(Rect2(px0 + 1, py0 + 2, pw, 20), Color(0.03, 0.02, 0.02, 0.45))
	draw_rect(Rect2(px0, py0, pw, 20), Color(0.10, 0.08, 0.06, 0.84))
	draw_rect(Rect2(px0, py0, pw, 20), Color(0.60, 0.60, 0.64) if state == State.CAPTURED else Color(0.80, 0.66, 0.36, 0.88), false, 1.0)
	draw_string(font, Vector2(-tsz.x * 0.5, py0 + 12.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.76, 0.76, 0.80) if state == State.CAPTURED else Color(0.99, 0.95, 0.84))
	# 底部纤细一体血条与蓝条
	var bar_w := pw - 6.0
	draw_rect(Rect2(px0 + 3, py0 + 15, bar_w, 3), Color(0.18, 0.08, 0.06))
	draw_rect(Rect2(px0 + 3, py0 + 15, bar_w * clampf(hp / maxf(1.0, max_hp), 0.0, 1.0), 3), fcol.lightened(0.28))
	if not is_squad:
		draw_rect(Rect2(px0 + 3, py0 + 18, bar_w * clampf(mp / maxf(1.0, max_mp), 0.0, 1.0), 1.5), Color(0.36, 0.76, 0.98))
