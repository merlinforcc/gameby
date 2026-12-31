extends Node
class_name FactionAI
## M4 升级版 4 阶段战略与战术 AI：
## - 严格按 5 档难易度（极易/易/中/难/极难）动态调节响应周期与军团上限
## - 阶段1 经济内政：自动指派内政槽、修补受损城门/城防、地牢招降、富裕后方城向贫乏前线城派运输车补给
## - 阶段2 巡逻防御：警戒范围内城池遇袭紧急出兵御敌、拦截视野内敌方运输车
## - 阶段3 通道集结：编练步/骑/投石小兵队协同主力武将
## - 阶段4 集结总攻：多将协同破门攻城、重伤及时撤回休整

var _day_counter: int = 0


func _ready() -> void:
	GameState.day_passed.connect(_on_day_passed)


func _on_day_passed(_y: int, _m: int, _d: int) -> void:
	if GameState.is_game_over:
		return
	var diff_idx := clampi(GameState.difficulty, 0, 4)
	var check_days: int = [22, 16, 12, 8, 5][diff_idx]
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
	var world_map := get_parent() as WorldMap
	var my_armies: Array = []
	for u in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and u.state != ArmyUnit.State.CAPTURED and u.faction_id == fid:
			my_armies.append(u)

	# 阶段 1：后勤运输——富裕城池向贫瘠友城派出运输车
	if world_map != null and my_castles.size() >= 2 and randf() < 0.25:
		var rich_c: CastleEntity = null
		var poor_c: CastleEntity = null
		for c: CastleEntity in my_castles:
			if c.gold >= 3200.0 and c.food >= 6000.0 and (rich_c == null or c.gold > rich_c.gold):
				rich_c = c
			if c.gold < 1500.0 and (poor_c == null or c.gold < poor_c.gold):
				poor_c = c
		if rich_c != null and poor_c != null and rich_c != poor_c:
			world_map.dispatch_transport_convoy(rich_c, poor_c, 450.0, 900.0)

	for castle: CastleEntity in my_castles:
		# 阶段 1：内政自动调配、修城门/城防、招降俘虏
		if castle.mayor_general_id == 0 and not castle.garrison_generals.is_empty():
			castle.auto_assign_domestic_roles()
		if not castle.prisoners.is_empty():
			castle.prison_persuade(0)
		if castle.gold >= 260.0:
			for g in castle.gates:
				if is_instance_valid(g) and g.hp < g.max_hp * 0.85:
					g.repair_manual()
					break
			if castle.castle_hp < castle.max_castle_hp * 0.80:
				castle.repair_manual()

		# 阶段 2：警戒防御（城周 520px 遇敌立即出城迎敌）
		var threat := _find_enemy_near(castle.position, fid, 520.0)
		if threat != null:
			if castle.garrison_generals.size() >= 1:
				castle.dispatch_general(int(castle.garrison_generals[0]["id"]))
			for u: ArmyUnit in my_armies:
				if u.state == ArmyUnit.State.IDLE and u.position.distance_to(castle.position) < 960.0:
					u.command_attack_unit(threat)
			continue

		# 阶段 3 & 4：编练投石车/小兵队并集结多将总攻邻近敌城
		var max_field := 3 + GameState.difficulty * 2
		if castle.garrison_generals.size() >= 3 and my_armies.size() < max_field:
			var target_c := _pick_attack_target_from_pos(castle.position, fid)
			if target_c != null:
				if castle.reserve_soldiers >= 80 and castle.gold >= 320.0:
					castle.spawn_small_squad(24 if randf() < 0.40 else 19)
				var dispatched := 0
				for _i in range(2):
					if castle.garrison_generals.size() <= 1:
						break
					if castle.dispatch_general(int(castle.garrison_generals[0]["id"])):
						dispatched += 1
				if dispatched > 0:
					for u: ArmyUnit in GameState.armies:
						if is_instance_valid(u) and not u.is_dead and u.faction_id == fid and u.state == ArmyUnit.State.IDLE:
							if u.position.distance_to(castle.position) < 420.0:
								u.stance = ArmyUnit.Stance.AGGRESSIVE
								u.command_siege_castle(target_c)

	# 战时微操：残血回城、劫掠附近敌方运输车、持续推进攻城
	for u: ArmyUnit in my_armies:
		if u.state == ArmyUnit.State.IDLE:
			if not u.is_squad and u.hp < u.max_hp * 0.45:
				var home := _find_nearest_castle_of(u.position, fid)
				if home != null:
					u.command_enter_castle(home)
					continue
			# 截杀附近 450px 内敌方运输车
			if world_map != null:
				var prey: MerchantUnit = null
				for cv in world_map.convoys:
					if is_instance_valid(cv) and not cv.is_done and cv.kind == "transport" and GameState.are_hostile(fid, cv.faction_id):
						if u.position.distance_to(cv.position) < 450.0:
							prey = cv; break
				if prey != null:
					u.command_move(prey.position)
					continue
			var target_c := _pick_attack_target_from_pos(u.position, fid)
			if target_c != null and u.position.distance_to(target_c.position) < 1800.0:
				u.command_siege_castle(target_c)


func _find_enemy_near(pos: Vector2, my_fid: int, radius: float) -> ArmyUnit:
	var best: ArmyUnit = null
	var best_d := radius
	for u in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and u.state != ArmyUnit.State.CAPTURED and GameState.are_hostile(my_fid, u.faction_id):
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
