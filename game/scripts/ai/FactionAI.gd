extends Node
class_name FactionAI
## 原版《三国霸业》实时战略 AI：按难易度周期检查内政、小兵队编练、地牢招降、外交敌我与集结攻伐

var _day_counter: int = 0


func _ready() -> void:
	GameState.day_passed.connect(_on_day_passed)


func _on_day_passed(_y: int, _m: int, _d: int) -> void:
	if GameState.is_game_over:
		return
	var check_days: int = [18, 12, 7][clampi(GameState.difficulty, 0, 2)]
	_day_counter += 1
	if _day_counter < check_days:
		return
	_day_counter = 0
	_run_ai_tick()


func _run_ai_tick() -> void:
	var by_faction: Dictionary = {}
	for c in GameState.castles:
		if not is_instance_valid(c):
			continue
		if c.faction_id == 0 or c.faction_id == GameState.player_faction_id:
			continue
		if not by_faction.has(c.faction_id):
			by_faction[c.faction_id] = []
		by_faction[c.faction_id].append(c)

	for fid in by_faction.keys():
		_update_faction(int(fid), by_faction[fid])


func _update_faction(fid: int, my_castles: Array) -> void:
	var my_armies: Array = []
	for u in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and u.faction_id == fid:
			my_armies.append(u)

	for castle: CastleEntity in my_castles:
		# 1. 自动填充内政工作槽与尝试招降俘虏
		if castle.mayor_general_id == 0 and not castle.garrison_generals.is_empty():
			castle.auto_assign_domestic_roles()
		if not castle.prisoners.is_empty():
			castle.prison_persuade(0)

		# 2. 城防受威胁时紧急出兵迎敌
		var threat := _find_enemy_near(castle.position, fid, 340.0)
		if threat != null:
			if castle.garrison_generals.size() >= 1:
				castle.dispatch_general(int(castle.garrison_generals[0]["id"]))
			for u: ArmyUnit in my_armies:
				if u.state == ArmyUnit.State.IDLE and u.position.distance_to(castle.position) < 900.0:
					u.command_attack_unit(threat)
			continue

		# 3. 集结出征：武将 + 协同小兵队攻打邻近敌城/空城
		var max_field := 4 + GameState.difficulty * 2
		if castle.garrison_generals.size() >= 3 and my_armies.size() < max_field:
			var target_c := _pick_attack_target_from_pos(castle.position, fid)
			if target_c != null:
				# 额外组建 1 支步兵或投石小兵队助阵
				if castle.reserve_soldiers >= 80 and castle.gold >= 300.0:
					castle.spawn_small_squad(24 if randf() < 0.35 else 19)
				var dispatched := 0
				for _i in range(2):
					if castle.garrison_generals.size() <= 1:
						break
					if castle.dispatch_general(int(castle.garrison_generals[0]["id"])):
						dispatched += 1
				if dispatched > 0:
					for u: ArmyUnit in GameState.armies:
						if is_instance_valid(u) and not u.is_dead and u.faction_id == fid and u.state == ArmyUnit.State.IDLE:
							if u.position.distance_to(castle.position) < 260.0:
								u.stance = ArmyUnit.Stance.AGGRESSIVE
								u.command_siege_castle(target_c)

	for u: ArmyUnit in my_armies:
		if u.state == ArmyUnit.State.IDLE:
			if not u.is_squad and u.hp < u.max_hp * 0.45:
				var home := _find_nearest_castle_of(u.position, fid)
				if home != null:
					u.command_enter_castle(home)
			else:
				var target_c := _pick_attack_target_from_pos(u.position, fid)
				if target_c != null and u.position.distance_to(target_c.position) < 1500.0:
					u.command_siege_castle(target_c)


func _find_enemy_near(pos: Vector2, my_fid: int, radius: float) -> ArmyUnit:
	var best: ArmyUnit = null
	var best_d := radius
	for u in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and GameState.are_hostile(my_fid, u.faction_id):
			var d := pos.distance_to(u.position)
			if d < best_d:
				best_d = d
				best = u
	return best


func _pick_attack_target_from_pos(pos: Vector2, my_fid: int) -> CastleEntity:
	var best: CastleEntity = null
	var best_score := INF
	for c: CastleEntity in GameState.castles:
		if not is_instance_valid(c) or not GameState.are_hostile(my_fid, c.faction_id):
			continue
		var dist := pos.distance_to(c.position)
		var weight := dist + float(c.garrison_generals.size()) * 240.0
		if c.faction_id == 0:
			weight *= 0.72
		if weight < best_score:
			best_score = weight
			best = c
	return best


func _find_nearest_castle_of(pos: Vector2, fid: int) -> CastleEntity:
	var best: CastleEntity = null
	var best_d := INF
	for c: CastleEntity in GameState.castles:
		if is_instance_valid(c) and c.faction_id == fid:
			var d := pos.distance_to(c.position)
			if d < best_d:
				best_d = d
				best = c
	return best
