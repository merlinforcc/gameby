extends Node2D
class_name ArmyUnit
## 原版《三国霸业》武将/小兵队实体：
## 使用提取自 Emperor3.anm + .act 的 51 套真 8 方向动画（行走/攻击/待机 + 水平镜像 + 势力换色），
## 完整实现原版姿态/撤退/巡逻/俘虏/说服/怒杀技/FLC 武将技与原版音效！

signal unit_destroyed(unit: ArmyUnit)
signal unit_entered_castle(unit: ArmyUnit, castle: CastleEntity)

enum State { IDLE, MOVE, PATROL, CHASE, ATTACK_UNIT, SIEGE_CASTLE, RETURN_CASTLE }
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
var move_speed: float = 78.0
var attack_range: float = 40.0
var attack_interval: float = 1.05
var vision_range: float = 210.0
var archetype: String = "infantry"

var state: int = State.IDLE
var stance: int = Stance.DEFENSIVE
var retreat_policy: int = RetreatPolicy.HEAVY_WOUND

var move_target: Vector2 = Vector2.ZERO
var anchor_pos: Vector2 = Vector2.ZERO
var patrol_a: Vector2 = Vector2.ZERO
var patrol_b: Vector2 = Vector2.ZERO
var _patrol_to_b: bool = true

var attack_target_unit: ArmyUnit = null
var target_castle: CastleEntity = null

var buff_attack_bonus: float = 0.0
var buff_timer: float = 0.0
var confused_timer: float = 0.0

var is_dead: bool = false
var _is_selected: bool = false

# 动画系统：Emperor3.anm 精灵表为 8列 x 11行 (rows 0..4=行走5向, 5..9=攻击5向, 10=待机5向)
var _dir5: int = 0  # 0=S, 1=SW/SE, 2=W/E, 3=NW/NE, 4=N
var _flip_h: bool = false
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _attack_anim_timer: float = 0.0
var _attack_cd: float = 0.0
var _hit_flash: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D

const CLICK_RADIUS := 24.0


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

	var base_atk := float(soldier_data.get("attack", 6))
	var base_def := float(soldier_data.get("defense", 1))
	var base_spd := int(soldier_data.get("speed", 1))
	var r_max := int(soldier_data.get("range_max", 1))
	var atk_int := int(soldier_data.get("attack_interval", 1))

	attack_power = base_atk * 2.2 + float(force) * 0.16 + float(level) * 1.2
	defense_power = base_def * 1.8 + float(leadership) * 0.05
	move_speed = 62.0 + float(base_spd) * 24.0
	if archetype == "catapult":
		move_speed = 46.0
	attack_range = 38.0 if r_max <= 2 else (115.0 + float(r_max) * 16.0)
	attack_interval = clampf(0.80 + float(atk_int) * 0.22, 0.72, 2.6)
	vision_range = 190.0 + float(int(soldier_data.get("vision", 1))) * 40.0

	anchor_pos = position
	move_target = position
	_setup_sprite(sid)


func _ready() -> void:
	z_index = 30
	_setup_sprite(int(general_data.get("soldier_id", 0)))


func _setup_sprite(sid: int) -> void:
	if not is_node_ready():
		return
	var tex := GameData.get_unit_texture(sid)
	if tex != null:
		sprite.texture = tex
	sprite.hframes = 8
	sprite.vframes = 11
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/faction_tint.gdshader")
	mat.set_shader_parameter("faction_color", GameData.get_faction_color(faction_id))
	mat.set_shader_parameter("flash_amount", 0.0)
	sprite.material = mat
	_apply_sprite_frame(false, false)
	queue_redraw()


func _process(delta: float) -> void:
	if is_dead:
		return

	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 5.0)
		if sprite.material is ShaderMaterial:
			(sprite.material as ShaderMaterial).set_shader_parameter("flash_amount", _hit_flash)

	if GameState.paused or GameState.is_game_over:
		return

	var dt := delta * GameState.speed_mult
	if not is_squad:
		mp = minf(max_mp, mp + dt * 3.6)
	if buff_timer > 0.0:
		buff_timer -= dt
		if buff_timer <= 0.0:
			buff_attack_bonus = 0.0
	if confused_timer > 0.0:
		confused_timer -= dt
		_apply_sprite_frame(false, false)
		queue_redraw()
		return
	if _attack_cd > 0.0:
		_attack_cd -= dt
	if _attack_anim_timer > 0.0:
		_attack_anim_timer -= dt

	if state != State.RETURN_CASTLE and _should_retreat():
		var safe_c := _find_nearest_friendly_castle()
		if safe_c != null:
			command_enter_castle(safe_c)

	var is_moving := false
	var is_attacking := _attack_anim_timer > 0.0

	match state:
		State.IDLE:
			_scan_for_enemies()
		State.MOVE:
			is_moving = true
			if _move_towards(move_target, dt, 10.0):
				anchor_pos = position
				state = State.IDLE
				is_moving = false
			elif stance == Stance.AGGRESSIVE:
				_scan_for_enemies()
		State.PATROL:
			is_moving = true
			var dest := patrol_b if _patrol_to_b else patrol_a
			if _move_towards(dest, dt, 12.0):
				_patrol_to_b = not _patrol_to_b
			_scan_for_enemies()
		State.CHASE:
			if not is_instance_valid(attack_target_unit) or attack_target_unit.is_dead or not GameState.are_hostile(faction_id, attack_target_unit.faction_id):
				attack_target_unit = null
				state = State.MOVE if stance == Stance.DEFENSIVE else State.IDLE
				move_target = anchor_pos
			else:
				var dist := position.distance_to(attack_target_unit.position)
				if stance == Stance.DEFENSIVE and position.distance_to(anchor_pos) > vision_range * 1.4:
					attack_target_unit = null
					state = State.MOVE
					move_target = anchor_pos
				elif dist <= attack_range:
					state = State.ATTACK_UNIT
				else:
					is_moving = true
					_move_towards(attack_target_unit.position, dt, attack_range * 0.85)
		State.ATTACK_UNIT:
			if not is_instance_valid(attack_target_unit) or attack_target_unit.is_dead or not GameState.are_hostile(faction_id, attack_target_unit.faction_id):
				attack_target_unit = null
				state = State.IDLE
			else:
				var dist := position.distance_to(attack_target_unit.position)
				if dist > attack_range + 14.0:
					if stance == Stance.HOLD:
						attack_target_unit = null
						state = State.IDLE
					else:
						state = State.CHASE
				else:
					_update_facing(attack_target_unit.position - position)
					_try_attack_unit(attack_target_unit)
					is_attacking = true
		State.SIEGE_CASTLE:
			if not is_instance_valid(target_castle) or not GameState.are_hostile(faction_id, target_castle.faction_id):
				target_castle = null
				state = State.IDLE
			else:
				var siege_dist := maxf(attack_range, CastleEntity.INTERACT_RADIUS + 14.0)
				if position.distance_to(target_castle.position) > siege_dist:
					is_moving = true
					_move_towards(target_castle.position, dt, siege_dist * 0.9)
				else:
					_update_facing(target_castle.position - position)
					_try_siege_castle(target_castle)
					is_attacking = true
		State.RETURN_CASTLE:
			if not is_instance_valid(target_castle) or target_castle.faction_id != faction_id:
				target_castle = _find_nearest_friendly_castle()
				if target_castle == null:
					state = State.IDLE
					return
			is_moving = true
			if _move_towards(target_castle.position, dt, CastleEntity.INTERACT_RADIUS * 0.85):
				_enter_castle(target_castle)
				return

	_apply_soft_separation(dt)
	_step_animation(dt, is_moving, is_attacking)
	queue_redraw()


func _step_animation(dt: float, is_moving: bool, is_attacking: bool) -> void:
	if is_attacking or is_moving:
		_anim_timer += dt * (11.0 if is_attacking else 9.0)
		if _anim_timer >= 1.0:
			_anim_timer -= 1.0
			_anim_frame = (_anim_frame + 1) % 8
	else:
		_anim_frame = 0
	_apply_sprite_frame(is_moving, is_attacking)


func _apply_sprite_frame(is_moving: bool, is_attacking: bool) -> void:
	sprite.flip_h = _flip_h
	if is_attacking:
		sprite.frame = (5 + _dir5) * 8 + (_anim_frame % 8)
	elif is_moving:
		sprite.frame = _dir5 * 8 + (_anim_frame % 8)
	else:
		sprite.frame = 10 * 8 + _dir5


func _update_facing(dir: Vector2) -> void:
	if dir.length_squared() < 0.001:
		return
	# 8 方向映射到原版 5 基础方向 (0=S, 1=SW, 2=W, 3=NW, 4=N) + 水平翻转镜像 (SE/E/NE)
	var ang := atan2(dir.x, dir.y)  # S(0,1)=0, E(1,0)=+pi/2, W(-1,0)=-pi/2, N(0,-1)=±pi
	var oct := int(round(ang / (PI / 4.0)))
	# oct: 0=S, -1=SW, -2=W, -3=NW, ±4=N, 1=SE, 2=E, 3=NE
	match oct:
		0: _dir5 = 0; _flip_h = false
		-1: _dir5 = 1; _flip_h = false
		-2: _dir5 = 2; _flip_h = false
		-3: _dir5 = 3; _flip_h = false
		4, -4: _dir5 = 4; _flip_h = false
		1: _dir5 = 1; _flip_h = true
		2: _dir5 = 2; _flip_h = true
		3: _dir5 = 3; _flip_h = true


func _move_towards(dest: Vector2, dt: float, stop_dist: float) -> bool:
	var diff := dest - position
	var dist := diff.length()
	if dist <= stop_dist:
		return true
	var dir := diff / dist
	_update_facing(dir)
	position += dir * minf(move_speed * dt, dist - stop_dist * 0.5)
	position.x = clampf(position.x, 30.0, GameData.WORLD_WIDTH - 30.0)
	position.y = clampf(position.y, 30.0, GameData.WORLD_HEIGHT - 30.0)
	return false


func _apply_soft_separation(dt: float) -> void:
	for other in GameState.armies:
		if other == self or not is_instance_valid(other) or other.is_dead:
			continue
		var diff: Vector2 = position - other.position
		var d := diff.length()
		if d > 0.1 and d < 28.0:
			position += (diff / d) * (28.0 - d) * minf(1.0, dt * 4.0)


func _scan_for_enemies() -> void:
	var search_r := vision_range * (1.45 if stance == Stance.AGGRESSIVE else 1.0)
	if stance == Stance.HOLD:
		search_r = attack_range + 20.0
	var best: ArmyUnit = null
	var best_d := search_r
	for u in GameState.armies:
		if not is_instance_valid(u) or u.is_dead:
			continue
		if not GameState.are_hostile(faction_id, u.faction_id):
			continue
		var d := position.distance_to(u.position)
		if d < best_d:
			best_d = d
			best = u
	if best != null:
		attack_target_unit = best
		state = State.ATTACK_UNIT if best_d <= attack_range else State.CHASE


func _try_attack_unit(target: ArmyUnit) -> void:
	if _attack_cd > 0.0:
		return
	_attack_cd = attack_interval
	_attack_anim_timer = 0.65

	# AI 敌将在法力充足时自动释放原版武将技
	if not is_squad and faction_id != GameState.player_faction_id and mp >= 35.0:
		var magics := GameData.get_general_unlocked_magics(general_data, level)
		for m in magics:
			if int(m["target_side"]) == 1 and str(m.get("skill_key", "")) != "persuade" and mp >= float(m["mp_cost"]):
				cast_magic(m, target.position)
				return

	var eff_atk := (attack_power + buff_attack_bonus) * (0.55 + 0.45 * float(troops) / float(maxi(1, max_troops)))
	var dmg := maxf(4.0, eff_atk - target.defense_power * 0.55)
	if attack_range > 70.0:
		AudioManager.play_sfx("arrow_fly", 160, -8.0)
		var fx := SkillEffect.new()
		get_parent().add_child(fx)
		fx.setup_projectile(position + Vector2(0, -18), target, dmg, Color(1.0, 0.92, 0.65), "stone" if archetype == "catapult" else "arrow")
	else:
		AudioManager.play_sfx("hit_sword", 180, -8.0)
		target.take_damage(dmg, self)


func _try_siege_castle(castle: CastleEntity) -> void:
	if _attack_cd > 0.0:
		return
	_attack_cd = attack_interval
	_attack_anim_timer = 0.65
	var siege_mult := 2.6 if archetype == "catapult" else 1.0
	var dmg := (attack_power + buff_attack_bonus) * 0.85 * siege_mult
	if attack_range > 70.0:
		AudioManager.play_sfx("arrow_fly", 220, -8.0)
		var fx := SkillEffect.new()
		get_parent().add_child(fx)
		fx.setup_ring(castle.position, 34.0, Color(0.95, 0.72, 0.35), 0.3)
	castle.take_siege_damage(dmg, faction_id)
	if not is_squad:
		gain_exp(4)


func take_damage(amount: float, attacker: ArmyUnit) -> void:
	if is_dead:
		return
	_hit_flash = 1.0
	hp -= amount
	troops = maxi(1, int(ceil(float(max_troops) * maxf(0.0, hp / maxf(1.0, max_hp)))))

	if attacker != null and state == State.IDLE and stance != Stance.HOLD:
		attack_target_unit = attacker
		state = State.CHASE

	if hp <= 0.0:
		hp = 0.0
		troops = 0
		is_dead = true
		if attacker != null and is_instance_valid(attacker) and not attacker.is_squad:
			attacker.gain_exp(28)

		if is_squad:
			AudioManager.play_sfx("dead_catapult" if archetype == "catapult" else "dead_1")
			GameState.push_log("%s全軍覆沒！" % general_name, Color(0.90, 0.55, 0.45))
		else:
			AudioManager.play_sfx("dead_horse" if archetype == "cavalry" else "dead_2")
			_handle_general_defeat(attacker)

		unit_destroyed.emit(self)
		queue_free()


func _handle_general_defeat(attacker: ArmyUnit) -> void:
	# 严格还原原版 Talk00.txt 规则：武将体力归零不死，45%被敌俘入地牢，否则重伤退回己城！
	_sync_back_to_dict()
	var attacker_fid := attacker.faction_id if (attacker != null and is_instance_valid(attacker)) else 0
	if attacker_fid != 0 and randf() < 0.45:
		var enemy_castle := _find_nearest_castle_of(attacker_fid)
		if enemy_castle != null:
			enemy_castle.imprison_general(general_data)
			return
	var my_castle := _find_nearest_friendly_castle()
	if my_castle != null:
		general_data["hp"] = max_hp * 0.25
		general_data["troops"] = 0
		my_castle.accept_returning_general(general_data)
		GameState.push_log("【%s】負傷撤回【%s】休整！" % [general_name, my_castle.castle_name], Color(0.95, 0.78, 0.48))


func gain_exp(amount: int) -> void:
	exp += amount
	var tbl: Array = GameData.config.get("general_level_exp", [])
	while level < tbl.size() and exp >= int(tbl[level]):
		level += 1
		max_troops += 15
		max_hp += 18.0
		hp = minf(max_hp, hp + 24.0)
		attack_power += 1.5
		if faction_id == GameState.player_faction_id:
			AudioManager.play_sfx("level_up")
			GameState.push_log("武將【%s】升至 Lv.%d！" % [general_name, level], Color(1.0, 0.90, 0.35))


func cast_magic(magic: Dictionary, target_world: Vector2) -> bool:
	var skey := str(magic.get("skill_key", ""))
	# 原版规则：怒杀技需体力低于一半时消耗全部技力施展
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
	_attack_anim_timer = 0.7
	var m_name := str(magic["name"])
	var dmg_base := float(magic.get("damage", 20))
	var aoe_px := maxf(72.0, float(magic.get("aoe_radius", 3)) * 26.0)
	var target_side := int(magic.get("target_side", 1))
	var power := dmg_base * (1.25 + float(intellect if int(magic["magic_type"]) == 1 else force) / 80.0)
	if skey == "ultimate":
		power *= 2.2

	# 决定对应的原版 FLC 动画与原版 WAV 音效
	var flc_key := "fire"
	var sfx_key := "skill_fire"
	if "火龍" in m_name: flc_key = "fire_dragon"; sfx_key = "skill_fire"
	elif "火炎" in m_name: flc_key = "fire_big"; sfx_key = "skill_fire"
	elif "石" in m_name: flc_key = "rock"; sfx_key = "skill_rock"
	elif "雷" in m_name: flc_key = "thunder"; sfx_key = "skill_thunder"
	elif "斬" in m_name: flc_key = "slash"; sfx_key = "skill_slash"
	elif "波" in m_name: flc_key = "spear_wave"; sfx_key = "skill_slash"
	elif "箭" in m_name: flc_key = "arrow_rain"; sfx_key = "arrow_fly"
	elif "鼓舞" in m_name or "補血" in m_name: flc_key = "buff"; sfx_key = "skill_buff"
	elif "大喝" in m_name or "迷惑" in m_name or "說服" in m_name: flc_key = "debuff"; sfx_key = "skill_shout"
	elif "怒殺" in m_name: flc_key = "ultimate"; sfx_key = "skill_thunder"

	AudioManager.play_sfx(sfx_key, 100, -2.0)
	var fx := SkillEffect.new()
	get_parent().add_child(fx)
	var fx_pos := position if (target_side == 2 or skey == "ultimate") else target_world
	fx.setup_flc_skill(fx_pos, flc_key, 1.35 if skey == "ultimate" else 1.1)

	if skey == "persuade":
		# 原版说服技：对附近敌将尝试策反！
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and not u.is_squad and GameState.are_hostile(faction_id, u.faction_id):
				if u.position.distance_to(target_world) <= 95.0:
					var chance := clampf(0.55 + float(intellect - u.loyalty) / 140.0, 0.12, 0.72)
					if randf() <= chance:
						u.faction_id = faction_id
						u.loyalty = 80
						u._setup_sprite(int(u.general_data.get("soldier_id", 0)))
						u.command_stop()
						AudioManager.play_sfx("capture_win")
						GameState.push_log("說服成功！敵將【%s】倒戈歸降！" % u.general_name, Color(0.45, 1.0, 0.65))
					else:
						GameState.push_log("對【%s】施展說服技未果。" % u.general_name, Color(0.9, 0.75, 0.55))
					return true
		return true

	if target_side == 2:
		for u in GameState.armies:
			if is_instance_valid(u) and not u.is_dead and u.faction_id == faction_id and u.position.distance_to(position) <= aoe_px:
				if int(magic.get("ally_buff", 0)) > 0:
					u.buff_attack_bonus = float(magic["ally_buff"]) * 3.5
					u.buff_timer = 15.0
				else:
					u.hp = minf(u.max_hp, u.hp + 50.0)
					u.troops = mini(u.max_troops, u.troops + 15)
	else:
		for u in GameState.armies:
			if not is_instance_valid(u) or u.is_dead or not GameState.are_hostile(faction_id, u.faction_id):
				continue
			if u.position.distance_to(fx_pos) <= aoe_px:
				if skey == "confuse":
					u.confused_timer = 7.0
				if int(magic.get("enemy_debuff", 0)) > 0:
					u.buff_attack_bonus = -float(magic["enemy_debuff"]) * 3.0
					u.buff_timer = 12.0
				if power > 1.0:
					u.take_damage(power, self)
		for c in GameState.castles:
			if is_instance_valid(c) and GameState.are_hostile(faction_id, c.faction_id) and c.position.distance_to(fx_pos) <= aoe_px + 48.0:
				if power > 1.0:
					c.take_siege_damage(power * 0.6, faction_id)

	GameState.push_log("【%s】施展武將技【%s】！" % [general_name, m_name], Color(1.0, 0.88, 0.35))
	return true


func command_move(dest: Vector2) -> void:
	move_target = dest
	anchor_pos = dest
	attack_target_unit = null
	target_castle = null
	state = State.MOVE


func command_patrol(dest: Vector2) -> void:
	patrol_a = position
	patrol_b = dest
	_patrol_to_b = true
	attack_target_unit = null
	target_castle = null
	state = State.PATROL


func command_attack_unit(target: ArmyUnit) -> void:
	attack_target_unit = target
	target_castle = null
	state = State.CHASE


func command_siege_castle(castle: CastleEntity) -> void:
	target_castle = castle
	attack_target_unit = null
	state = State.SIEGE_CASTLE


func command_enter_castle(castle: CastleEntity) -> void:
	target_castle = castle
	attack_target_unit = null
	state = State.RETURN_CASTLE


func command_stop() -> void:
	attack_target_unit = null
	target_castle = null
	anchor_pos = position
	state = State.IDLE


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
			if d < best_d:
				best_d = d
				best = c
	return best


func _sync_back_to_dict() -> void:
	general_data["level"] = level
	general_data["exp"] = exp
	general_data["troops"] = troops
	general_data["max_troops"] = max_troops
	general_data["hp"] = hp
	general_data["max_hp"] = max_hp
	general_data["mp"] = mp
	general_data["loyalty"] = loyalty


func _enter_castle(castle: CastleEntity) -> void:
	if is_dead:
		return
	is_dead = true
	_sync_back_to_dict()
	castle.accept_returning_general(general_data)
	unit_entered_castle.emit(self, castle)
	queue_free()


func set_selected(sel: bool) -> void:
	_is_selected = sel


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
	if _is_selected:
		draw_arc(Vector2(0, 4), 20.0, 0.0, TAU, 24, Color(0.35, 1.0, 0.45, 0.95), 2.0)
	if confused_timer > 0.0:
		draw_arc(Vector2(0, -28), 10.0, 0.0, TAU, 16, Color(0.85, 0.35, 1.0, 0.9), 2.0)
	elif buff_timer > 0.0:
		var bc := Color(1.0, 0.85, 0.25, 0.7) if buff_attack_bonus >= 0.0 else Color(0.75, 0.35, 0.95, 0.7)
		draw_arc(Vector2(0, 4), 23.0, 0.0, TAU, 20, bc, 1.5)

	# 经典紧凑血条与技力条
	var bw := 34.0
	var by := -38.0
	draw_rect(Rect2(-bw * 0.5 - 1, by - 1, bw + 2, 7), Color(0.05, 0.05, 0.05, 0.85))
	draw_rect(Rect2(-bw * 0.5, by, bw * clampf(hp / maxf(1.0, max_hp), 0.0, 1.0), 3), fcol.lightened(0.2))
	if not is_squad:
		draw_rect(Rect2(-bw * 0.5, by + 3, bw * clampf(mp / maxf(1.0, max_mp), 0.0, 1.0), 2), Color(0.30, 0.72, 1.0))

	# 武将名与兵数
	var font: Font = GameData.ui_font if GameData.ui_font != null else ThemeDB.fallback_font
	var text := "%s %d" % [general_name, troops]
	var tsz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
	draw_string(font, Vector2(-tsz.x * 0.5 + 1, 20), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.05, 0.05, 0.05, 0.95))
	draw_string(font, Vector2(-tsz.x * 0.5, 19), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.97, 0.86))
