extends Node2D
class_name CastleEntity
## 国风城池实体：
## - 绑定四周独立城门实体 (GateEntity)，攻城须先破城门
## - 彻底告别简笔画：采用旋转淡金水墨光晕 Shader、雕木卷轴城名匾额、细琢青铜渐变血条与飘扬锦旗
## - 完整保留太守、内政4槽、军政分兵/小兵队/令牌/军牌、地牢招降/释放/斩首与城防修建

signal castle_captured(castle: CastleEntity, old_faction: int, new_faction: int)
signal spawn_army_requested(castle: CastleEntity, general_record: Dictionary, is_squad: bool)

const RING_SHADER := preload("res://assets/shaders/selection_ring.gdshader")
const GROUND_SHADER := preload("res://assets/shaders/castle_ground.gdshader")

var castle_id: int = 0
var castle_name: String = ""
var faction_id: int = 0
var scale_level: int = 1

var population: float = 1200.0
var gold: float = 3000.0
var food: float = 7500.0
var reserve_soldiers: int = 200

var dev: float = 50.0
var commerce: float = 50.0
var order_val: float = 55.0

var dev_max: float = 120.0
var commerce_max: float = 120.0
var order_max: float = 100.0
var pop_max: float = 2000.0
var pop_min: float = 800.0
var reserve_max: int = 500

var max_castle_hp: float = 1000.0
var castle_hp: float = 1000.0
var max_gate_hp: float = 160.0
var gate_hp: float = 160.0

var garrison_generals: Array = []
var prisoners: Array = []
var mayor_general_id: int = 0
var gates: Array = []  # Array[GateEntity]

var slot_agri_gid: int = 0
var slot_comm_gid: int = 0
var slot_order_gid: int = 0
var slot_recruit_gid: int = 0

var last_pop_delta: int = 0
var last_gold_delta: int = 0
var last_food_delta: int = 0

var _is_selected: bool = false
var _arrow_cooldown: float = 0.0
var _repair_day_counter: int = 0
var _flag_wave: float = 0.0
var _hit_flash: float = 0.0
var _next_squad_uid: int = 10000

var _ring_rect: ColorRect = null
var _ground_rect: ColorRect = null
var _fortress_sprite: Sprite2D = null

var art_scale: float = 0.875
var display_width: float = 860.0
var palace_local_pos: Vector2 = Vector2(90.0, -125.0)
var palace_local_size: Vector2 = Vector2(150.0, 110.0)

const INTERACT_RADIUS := 108.0
const ARROW_RANGE := 420.0
const ARROW_INTERVAL := 1.4


func setup_from_data(c_data: Dictionary, owner_faction: int, general_ids: Array) -> void:
	castle_id = int(c_data["id"])
	castle_name = str(c_data["name"])
	faction_id = owner_faction
	scale_level = clampi(int(c_data.get("scale", 1)), 0, 4)

	var scfg := GameData.get_castle_scale_cfg(scale_level)
	max_castle_hp = float(scfg.get("castle_hp", 1000))
	castle_hp = max_castle_hp
	max_gate_hp = float(scfg.get("gate_hp", 160))
	gate_hp = max_gate_hp

	dev_max = float(c_data.get("dev_max", scfg.get("dev_max", 120)))
	commerce_max = float(c_data.get("commerce_max", scfg.get("commerce_max", 120)))
	order_max = float(c_data.get("order_max", scfg.get("order_max", 100)))
	pop_max = float(scfg.get("pop_max", 2000))
	pop_min = float(scfg.get("pop_min", 800))
	reserve_max = int(scfg.get("reserve_max", 500))

	population = float(c_data.get("population", 1200))
	gold = float(c_data.get("gold", 3000))
	food = float(c_data.get("food", 7500))
	reserve_soldiers = 260 if owner_faction != 0 else 60
	dev = float(c_data.get("dev", 50))
	commerce = float(c_data.get("commerce", 50))
	order_val = float(c_data.get("order", 55))

	var cy_off := float(GameData.castle_art.get("center_offset_y", 60.0))
	position = GameData.castle_coords_to_world(int(c_data["map_x"]), int(c_data["map_y"])) + Vector2(0.0, cy_off)

	var t_cfg := GameData.get_castle_tier_cfg(scale_level)
	var hw_src := float(GameData.castle_art.get("half_w_src", 491.5))
	display_width = float(t_cfg.get("display_width", 860.0))
	art_scale = display_width / maxf(1.0, hw_src * 2.0)
	var prel: Array = t_cfg.get("palace_rel", [29, -204, 179, -89])
	if prel.size() >= 4:
		var px0 := float(prel[0]) * art_scale
		var py0 := float(prel[1]) * art_scale
		var px1 := float(prel[2]) * art_scale
		var py1 := float(prel[3]) * art_scale
		palace_local_pos = Vector2((px0 + px1) * 0.5, (py0 + py1) * 0.5)
		palace_local_size = Vector2(absf(px1 - px0), absf(py1 - py0))

	garrison_generals.clear()
	prisoners.clear()
	for gid in general_ids:
		if GameData.generals_by_id.has(int(gid)):
			garrison_generals.append(_create_runtime_general(GameData.generals_by_id[int(gid)]))

	auto_assign_domestic_roles()
	_recalc_monthly_preview()
	_refresh_fortress_sprite()
	queue_redraw()


func _create_runtime_general(base: Dictionary) -> Dictionary:
	var lv := maxi(1, int(base.get("level", 1)))
	var max_t := maxi(50, int(base.get("max_troops", 50)) + (lv - 1) * 15)
	return {
		"id": int(base["id"]),
		"name": str(base["name"]),
		"portrait_id": int(base.get("portrait_id", 1)),
		"leadership": int(base.get("leadership", 70)),
		"force": int(base.get("force", 70)),
		"intellect": int(base.get("intellect", 70)),
		"loyalty": int(base.get("loyalty", 90)),
		"soldier_id": int(base.get("soldier_id", 0)),
		"level": lv,
		"exp": int(base.get("exp", 0)),
		"troops": max_t,
		"max_troops": max_t,
		"hp": 110.0 + float(base.get("force", 70)) * 1.4,
		"max_hp": 110.0 + float(base.get("force", 70)) * 1.4,
		"mp": 85.0 + float(base.get("intellect", 70)) * 0.8,
		"max_mp": 85.0 + float(base.get("intellect", 70)) * 0.8,
		"skills": base.get("skills", {}).duplicate(),
		"is_squad": false,
	}


func _ready() -> void:
	z_index = 22
	# 1. 柔和夯土空地底垫（全局 z_index = 6，平滑遮盖旧地图残影并与周边草地自然融合）
	_ground_rect = ColorRect.new()
	_ground_rect.z_as_relative = false
	_ground_rect.z_index = 6
	_ground_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gmat := ShaderMaterial.new()
	gmat.shader = GROUND_SHADER
	gmat.set_shader_parameter("seed", float(castle_id) * 1.37)
	_ground_rect.material = gmat
	add_child(_ground_rect)

	# 2. 手绘国风高清闭合城池原画（全局 z_index = 8，位于部队与城门特效之下）
	_fortress_sprite = Sprite2D.new()
	_fortress_sprite.centered = false
	_fortress_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_fortress_sprite.z_as_relative = false
	_fortress_sprite.z_index = 8
	add_child(_fortress_sprite)

	# 3. 精致旋转淡金水墨光晕选中圈（环绕城心主殿）
	_ring_rect = ColorRect.new()
	_ring_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = RING_SHADER
	mat.set_shader_parameter("ring_color", Color(0.96, 0.84, 0.42, 0.90))
	_ring_rect.material = mat
	_ring_rect.visible = _is_selected
	add_child(_ring_rect)

	_refresh_fortress_sprite()

	GameState.day_passed.connect(_on_day_passed)
	GameState.month_passed.connect(_on_month_passed)


func _refresh_fortress_sprite() -> void:
	if _fortress_sprite == null:
		return
	var tex := GameData.get_castle_texture(scale_level)
	var t_cfg := GameData.get_castle_tier_cfg(scale_level)
	var cc: Array = t_cfg.get("center_crop", [497.5, 439.0])
	var cx := float(cc[0]) if cc.size() >= 2 else 497.5
	var cy := float(cc[1]) if cc.size() >= 2 else 439.0
	if tex != null:
		_fortress_sprite.texture = tex
		_fortress_sprite.scale = Vector2(art_scale, art_scale)
		_fortress_sprite.position = Vector2(-cx * art_scale, -cy * art_scale)
	if _ground_rect != null:
		var gw := display_width * 1.04
		var gh := display_width * 0.74
		_ground_rect.size = Vector2(gw, gh)
		_ground_rect.position = Vector2(-gw * 0.5, -gh * 0.5 + 10.0)
		if _ground_rect.material is ShaderMaterial:
			var gm := _ground_rect.material as ShaderMaterial
			gm.set_shader_parameter("seed", float(castle_id) * 1.37)
			# 依城池所在纬度与地理区自动匹配地面底色（北国雪原 / 西北黄土 / 江南深绿 / 中原暖草）
			if position.y < 2100.0:
				gm.set_shader_parameter("dirt_a", Color(0.76, 0.78, 0.80))
				gm.set_shader_parameter("dirt_b", Color(0.62, 0.65, 0.68))
				gm.set_shader_parameter("grass_tint", Color(0.80, 0.82, 0.84))
			elif position.x < 2800.0 and position.y < 6000.0:
				gm.set_shader_parameter("dirt_a", Color(0.56, 0.45, 0.30))
				gm.set_shader_parameter("dirt_b", Color(0.45, 0.36, 0.24))
				gm.set_shader_parameter("grass_tint", Color(0.54, 0.44, 0.29))
			elif position.y > 6000.0:
				gm.set_shader_parameter("dirt_a", Color(0.42, 0.39, 0.27))
				gm.set_shader_parameter("dirt_b", Color(0.32, 0.32, 0.21))
				gm.set_shader_parameter("grass_tint", Color(0.28, 0.38, 0.22))
			else:
				gm.set_shader_parameter("dirt_a", Color(0.49, 0.43, 0.29))
				gm.set_shader_parameter("dirt_b", Color(0.38, 0.35, 0.23))
				gm.set_shader_parameter("grass_tint", Color(0.41, 0.43, 0.24))
	if _ring_rect != null:
		var rw := maxf(170.0, palace_local_size.x + 56.0)
		var rh := maxf(122.0, palace_local_size.y + 42.0)
		_ring_rect.size = Vector2(rw, rh)
		_ring_rect.position = palace_local_pos - Vector2(rw * 0.5, rh * 0.5)


func register_gate(gate: GateEntity) -> void:
	gates.append(gate)


func get_nearest_intact_gate(from_pos: Vector2) -> GateEntity:
	var best: GateEntity = null
	var best_d := INF
	for g in gates:
		if is_instance_valid(g) and not g.is_breached():
			var d := from_pos.distance_to(g.position)
			if d < best_d:
				best_d = d
				best = g
	return best


func has_any_breached_gate() -> bool:
	if gates.is_empty():
		return true
	for g in gates:
		if is_instance_valid(g) and g.is_breached():
			return true
	return false


func repair_manual() -> bool:
	if castle_hp >= max_castle_hp:
		# 如果城心满血，自动帮修一扇受损城门
		for g in gates:
			if is_instance_valid(g) and g.hp < g.max_hp:
				return g.repair_manual()
		return false
	if gold < 30.0:
		GameState.push_log("【%s】金錢不足，無法修建城防！" % castle_name, Color(0.95, 0.65, 0.45))
		return false
	gold -= 30.0
	castle_hp = minf(max_castle_hp, castle_hp + max_castle_hp * 0.20)
	AudioManager.play_sfx("hit_wood", 120, -5.0)
	GameState.push_log("【%s】城防修繕完畢（%d/%d）" % [castle_name, int(castle_hp), int(max_castle_hp)], Color(0.65, 0.98, 0.72))
	return true


func _process(delta: float) -> void:
	_flag_wave += delta * 4.2
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 4.5)

	if not GameState.paused and not GameState.is_game_over and faction_id != 0:
		if castle_hp >= max_castle_hp * 0.15:
			_arrow_cooldown -= delta * GameState.speed_mult
			if _arrow_cooldown <= 0.0:
				var target := _find_nearest_enemy_army()
				if target != null:
					_arrow_cooldown = ARROW_INTERVAL
					_fire_castle_arrow(target)
	queue_redraw()


func _find_nearest_enemy_army() -> Node2D:
	var best: Node2D = null
	var best_d := maxf(ARROW_RANGE, display_width * 0.56)
	for u in GameState.armies:
		if not is_instance_valid(u) or u.is_dead:
			continue
		if not GameState.are_hostile(faction_id, u.faction_id):
			continue
		var d := position.distance_to(u.position)
		if d < best_d:
			best_d = d
			best = u
	return best


func _fire_castle_arrow(target: Node2D) -> void:
	var dmg := 11.0 + float(scale_level) * 4.0
	AudioManager.play_sfx("arrow_fly", 220, -10.0)
	var fx := SkillEffect.new()
	get_parent().add_child(fx)
	fx.setup_projectile(position + palace_local_pos + Vector2(0, -32), target, dmg, Color(1.0, 0.90, 0.50), "arrow")


func _on_day_passed(_y: int, _m: int, _d: int) -> void:
	if faction_id == 0:
		return

	for g in garrison_generals:
		g["hp"] = minf(float(g["max_hp"]), float(g["hp"]) + 14.0)
		g["mp"] = minf(float(g["max_mp"]), float(g["mp"]) + 12.0)

	for p in prisoners:
		if GameState.total_days % 30 == 0:
			p["loyalty"] = maxi(10, int(p["loyalty"]) - 2)

	_repair_day_counter += 1
	if _repair_day_counter >= 2 and (castle_hp < max_castle_hp or gate_hp < max_gate_hp):
		_repair_day_counter = 0
		if gold >= 5.0:
			gold -= 5.0
			castle_hp = minf(max_castle_hp, castle_hp + 10.0)
			gate_hp = minf(max_gate_hp, gate_hp + 6.0)

	var g_agri := find_general(slot_agri_gid)
	if not g_agri.is_empty() and dev < dev_max and gold >= 10.0:
		var inc := (float(g_agri["intellect"]) + float(g_agri["leadership"]) * 0.5) / 140.0
		var actual := minf(inc, dev_max - dev)
		dev += actual
		gold = maxf(0.0, gold - actual * 8.0)
		g_agri["exp"] = int(g_agri["exp"]) + 1

	var g_comm := find_general(slot_comm_gid)
	if not g_comm.is_empty() and commerce < commerce_max and gold >= 10.0:
		var inc := (float(g_comm["intellect"]) + float(g_comm["leadership"]) * 0.5) / 140.0
		var actual := minf(inc, commerce_max - commerce)
		commerce += actual
		gold = maxf(0.0, gold - actual * 8.0)
		g_comm["exp"] = int(g_comm["exp"]) + 1

	var g_ord := find_general(slot_order_gid)
	if not g_ord.is_empty() and order_val < order_max:
		order_val = minf(order_max, order_val + (float(g_ord["leadership"]) + float(g_ord["force"]) * 0.4) / 140.0)
		g_ord["exp"] = int(g_ord["exp"]) + 1

	var g_rec := find_general(slot_recruit_gid)
	if not g_rec.is_empty():
		if do_recruit(maxi(4, int(float(g_rec["leadership"]) / 8.0))) > 0:
			g_rec["exp"] = int(g_rec["exp"]) + 1

	var g_mayor := find_general(mayor_general_id)
	if not g_mayor.is_empty():
		if dev < dev_max and gold >= 5.0: dev = minf(dev_max, dev + float(g_mayor["intellect"]) / 420.0)
		if commerce < commerce_max and gold >= 5.0: commerce = minf(commerce_max, commerce + float(g_mayor["intellect"]) / 420.0)
		if order_val < order_max: order_val = minf(order_max, order_val + float(g_mayor["leadership"]) / 480.0)

	_recalc_monthly_preview()


func _recalc_monthly_preview() -> void:
	if faction_id == 0:
		last_pop_delta = 0; last_gold_delta = 0; last_food_delta = 0
		return
	var pop_d := population * (order_val / 3.0 - 8.0) / 550.0
	var g_mayor := find_general(mayor_general_id)
	var m_int := float(g_mayor.get("intellect", 0)) if not g_mayor.is_empty() else 0.0
	last_pop_delta = int(round(pop_d))
	last_gold_delta = int(round(population * commerce / 1000.0 + m_int * 1.4))
	last_food_delta = int(round(population * dev / 100.0 + m_int * 2.2 - float(reserve_soldiers) * 0.35 - float(garrison_generals.size()) * 16.0))


func _on_month_passed(_y: int, _m: int) -> void:
	if faction_id == 0: return
	_recalc_monthly_preview()
	population = clampf(population + float(last_pop_delta), pop_min * 0.5, pop_max)
	gold = maxf(0.0, gold + float(last_gold_delta))
	food = maxf(0.0, food + float(last_food_delta))


func find_general(gid: int) -> Dictionary:
	if gid == 0: return {}
	for g in garrison_generals:
		if int(g["id"]) == gid: return g
	return {}


func is_general_working(gid: int) -> String:
	if gid == 0: return ""
	if gid == mayor_general_id: return "太守"
	if gid == slot_agri_gid: return "農業"
	if gid == slot_comm_gid: return "商業"
	if gid == slot_order_gid: return "治安"
	if gid == slot_recruit_gid: return "徵兵"
	return ""


func assign_role(role: String, gid: int) -> void:
	if role == "mayor":
		mayor_general_id = gid
		AudioManager.play_sfx("ui_click")
		return
	if slot_agri_gid == gid: slot_agri_gid = 0
	if slot_comm_gid == gid: slot_comm_gid = 0
	if slot_order_gid == gid: slot_order_gid = 0
	if slot_recruit_gid == gid: slot_recruit_gid = 0
	match role:
		"agri": slot_agri_gid = gid
		"comm": slot_comm_gid = gid
		"order": slot_order_gid = gid
		"recruit": slot_recruit_gid = gid
	AudioManager.play_sfx("ui_click")


func auto_assign_domestic_roles() -> void:
	mayor_general_id = 0; slot_agri_gid = 0; slot_comm_gid = 0; slot_order_gid = 0; slot_recruit_gid = 0
	if garrison_generals.is_empty(): return
	var sorted := garrison_generals.duplicate()
	sorted.sort_custom(func(a, b): return (int(a["intellect"]) + int(a["leadership"])) > (int(b["intellect"]) + int(b["leadership"])))
	mayor_general_id = int(sorted[0]["id"])
	if sorted.size() >= 2: slot_agri_gid = int(sorted[1]["id"])
	if sorted.size() >= 3: slot_comm_gid = int(sorted[2]["id"])
	if sorted.size() >= 4: slot_order_gid = int(sorted[3]["id"])
	if sorted.size() >= 5: slot_recruit_gid = int(sorted[4]["id"])


func _clear_general_from_slots(gid: int) -> void:
	if mayor_general_id == gid: mayor_general_id = 0
	if slot_agri_gid == gid: slot_agri_gid = 0
	if slot_comm_gid == gid: slot_comm_gid = 0
	if slot_order_gid == gid: slot_order_gid = 0
	if slot_recruit_gid == gid: slot_recruit_gid = 0


func do_recruit(amount: int) -> int:
	if amount <= 0 or reserve_soldiers >= reserve_max: return 0
	var avail_pop := int(maxf(0.0, population - pop_min * 0.6))
	var actual := mini(amount, mini(avail_pop, reserve_max - reserve_soldiers))
	if actual <= 0 or gold < float(actual) * 1.1: return 0
	population -= float(actual)
	gold -= float(actual) * 1.1
	reserve_soldiers += actual
	order_val = maxf(25.0, order_val - float(actual) / 120.0)
	return actual


func buy_food(amount_food: int) -> bool:
	var cost := float(amount_food) * 0.1
	if gold < cost: return false
	gold -= cost; food += float(amount_food)
	AudioManager.play_sfx("ui_click")
	return true


func sell_food(amount_food: int) -> bool:
	if food < float(amount_food): return false
	food -= float(amount_food); gold += float(amount_food) * 0.09
	AudioManager.play_sfx("ui_click")
	return true


func refill_general_troops(gid: int) -> int:
	var g := find_general(gid)
	if g.is_empty(): return 0
	var give := mini(int(g["max_troops"]) - int(g["troops"]), reserve_soldiers)
	if give > 0:
		g["troops"] = int(g["troops"]) + give
		reserve_soldiers -= give
		AudioManager.play_sfx("recruit")
	return give


func dismiss_general_troops(gid: int) -> int:
	var g := find_general(gid)
	if g.is_empty(): return 0
	var ret := mini(int(g["troops"]), reserve_max - reserve_soldiers)
	if ret > 0:
		g["troops"] = int(g["troops"]) - ret
		reserve_soldiers += ret
	return ret


func can_level_up_general(g: Dictionary) -> bool:
	var lv := int(g["level"])
	var tbl: Array = GameData.config.get("general_level_exp", [])
	return lv < tbl.size() and int(g["exp"]) >= int(tbl[lv])


func token_level_up(gid: int) -> bool:
	var g := find_general(gid)
	if g.is_empty(): return false
	if not can_level_up_general(g) and gold < 250.0: return false
	if not can_level_up_general(g): gold -= 250.0
	g["level"] = int(g["level"]) + 1
	g["max_troops"] = int(g["max_troops"]) + 15
	g["max_hp"] = float(g["max_hp"]) + 18.0
	g["hp"] = float(g["max_hp"])
	AudioManager.play_sfx("level_up")
	GameState.push_log("【%s】獲頒令牌，晉升至 Lv.%d！" % [str(g["name"]), int(g["level"])], Color(0.98, 0.86, 0.40))
	return true


func medal_promote_soldier(gid: int) -> bool:
	var g := find_general(gid)
	if g.is_empty(): return false
	var cur_sid := int(g["soldier_id"])
	if not GameData.SOLDIER_PROMOTE.has(cur_sid) or gold < 350.0: return false
	gold -= 350.0
	var next_sid := int(GameData.SOLDIER_PROMOTE[cur_sid])
	g["soldier_id"] = next_sid
	AudioManager.play_sfx("level_up")
	GameState.push_log("【%s】獲頒軍牌，轉升【%s】！" % [str(g["name"]), str(GameData.get_soldier(next_sid).get("name", ""))], Color(0.98, 0.86, 0.40))
	return true


func spawn_small_squad(soldier_id: int) -> bool:
	var cost_soldiers := 50 if soldier_id != 24 else 60
	var cost_gold := 120.0 if soldier_id != 24 else 300.0
	if reserve_soldiers < cost_soldiers or gold < cost_gold: return false
	reserve_soldiers -= cost_soldiers
	gold -= cost_gold
	var sdata := GameData.get_soldier(soldier_id)
	_next_squad_uid += 1
	var squad_rec := {
		"id": castle_id * 10000 + _next_squad_uid,
		"name": str(sdata.get("name", "小兵隊")),
		"portrait_id": 0, "leadership": 55, "force": 60, "intellect": 30, "loyalty": 100,
		"soldier_id": soldier_id, "level": 1, "exp": 0,
		"troops": cost_soldiers, "max_troops": cost_soldiers,
		"hp": 115.0 if soldier_id != 24 else 145.0,
		"max_hp": 115.0 if soldier_id != 24 else 145.0,
		"mp": 0.0, "max_mp": 0.0, "skills": {}, "is_squad": true,
	}
	AudioManager.play_sfx("recruit")
	spawn_army_requested.emit(self, squad_rec, true)
	return true


func dispatch_general(gid: int) -> bool:
	for i in range(garrison_generals.size()):
		if int(garrison_generals[i]["id"]) == gid:
			refill_general_troops(gid)
			var g: Dictionary = garrison_generals[i]
			if int(g["troops"]) <= 0: return false
			garrison_generals.remove_at(i)
			_clear_general_from_slots(gid)
			if mayor_general_id == 0 and not garrison_generals.is_empty():
				mayor_general_id = int(garrison_generals[0]["id"])
			if faction_id == GameState.player_faction_id:
				AudioManager.play_sfx("order_march")
			spawn_army_requested.emit(self, g, false)
			return true
	return false


func accept_returning_general(general_record: Dictionary) -> void:
	if bool(general_record.get("is_squad", false)):
		reserve_soldiers = mini(reserve_max, reserve_soldiers + int(general_record.get("troops", 0)))
		return
	garrison_generals.append(general_record)
	if mayor_general_id == 0: mayor_general_id = int(general_record["id"])


func imprison_general(general_record: Dictionary) -> void:
	general_record["hp"] = float(general_record["max_hp"]) * 0.5
	general_record["troops"] = 0
	prisoners.append(general_record)
	GameState.push_log("【%s】被押入【%s】地牢！" % [str(general_record["name"]), castle_name], Color(0.95, 0.72, 0.35))


func prison_persuade(prisoner_idx: int) -> bool:
	if prisoner_idx < 0 or prisoner_idx >= prisoners.size(): return false
	var p: Dictionary = prisoners[prisoner_idx]
	if randf() <= clampf(1.05 - float(p.get("loyalty", 80)) / 105.0, 0.18, 0.85):
		prisoners.remove_at(prisoner_idx)
		p["loyalty"] = 78
		p["troops"] = mini(int(p["max_troops"]), reserve_soldiers)
		reserve_soldiers -= int(p["troops"])
		garrison_generals.append(p)
		AudioManager.play_sfx("level_up")
		GameState.push_log("招降成功！【%s】歸順我軍！" % str(p["name"]), Color(0.55, 1.0, 0.65))
		return true
	p["loyalty"] = maxi(10, int(p["loyalty"]) - 8)
	AudioManager.play_sfx("ui_click")
	GameState.push_log("【%s】寧死不屈，招降未果。" % str(p["name"]), Color(0.95, 0.65, 0.50))
	return false


func prison_release(prisoner_idx: int) -> void:
	if prisoner_idx < 0 or prisoner_idx >= prisoners.size(): return
	var p: Dictionary = prisoners[prisoner_idx]
	prisoners.remove_at(prisoner_idx)
	AudioManager.play_sfx("ui_click")
	GameState.push_log("釋放俘虜【%s】，治安微升。" % str(p["name"]), Color(0.75, 0.90, 1.0))
	order_val = minf(order_max, order_val + 4.0)


func prison_execute(prisoner_idx: int) -> void:
	if prisoner_idx < 0 or prisoner_idx >= prisoners.size(): return
	var p: Dictionary = prisoners[prisoner_idx]
	prisoners.remove_at(prisoner_idx)
	AudioManager.play_sfx("dead_1")
	GameState.push_log("俘虜【%s】已被斬首！" % str(p["name"]), Color(1.0, 0.40, 0.35))


func take_siege_damage(amount: float, attacker_faction: int) -> void:
	if not GameState.are_hostile(faction_id, attacker_faction): return
	_hit_flash = 1.0
	AudioManager.play_sfx("hit_wood", 250, -8.0)
	if faction_id == GameState.player_faction_id:
		AudioManager.play_sfx("alarm_danger", 4000, -6.0)
	castle_hp = maxf(0.0, castle_hp - amount)
	if castle_hp <= 0.0:
		_on_captured(attacker_faction)


func _on_captured(new_faction: int) -> void:
	var old_faction := faction_id
	faction_id = new_faction
	castle_hp = max_castle_hp * 0.50
	gate_hp = max_gate_hp * 0.50
	order_val = maxf(35.0, order_val - 15.0)
	for g in gates:
		if is_instance_valid(g):
			g.hp = g.max_hp * 0.55
			g._refresh_visual()

	for p in prisoners: garrison_generals.append(p)
	prisoners.clear()

	var displaced := garrison_generals.duplicate()
	garrison_generals.clear()
	mayor_general_id = 0; slot_agri_gid = 0; slot_comm_gid = 0; slot_order_gid = 0; slot_recruit_gid = 0
	if old_faction != 0 and not displaced.is_empty():
		var fallback := _find_friendly_castle(old_faction)
		for g in displaced:
			if fallback != null and randf() < 0.65: fallback.accept_returning_general(g)
			else: imprison_general(g)
	auto_assign_domestic_roles()
	AudioManager.play_sfx("capture_win")
	GameState.push_log("【%s】攻克了【%s】！" % [GameData.get_faction_name(new_faction), castle_name], GameData.get_faction_color(new_faction).lightened(0.3))
	castle_captured.emit(self, old_faction, new_faction)
	GameState.check_victory_state()


func _find_friendly_castle(fid: int) -> CastleEntity:
	var best: CastleEntity = null
	var best_d := INF
	for c in GameState.castles:
		if c != self and is_instance_valid(c) and c.faction_id == fid:
			var d := position.distance_to(c.position)
			if d < best_d: best_d = d; best = c
	return best


func set_selected(sel: bool) -> void:
	_is_selected = sel
	if _ring_rect != null:
		_ring_rect.visible = sel


func contains_world_point(world_pos: Vector2) -> bool:
	if (position + palace_local_pos).distance_to(world_pos) <= maxf(INTERACT_RADIUS, palace_local_size.x * 0.55):
		return true
	return position.distance_to(world_pos) <= 78.0


func serialize() -> Dictionary:
	return {
		"castle_id": castle_id, "faction_id": faction_id,
		"population": population, "gold": gold, "food": food, "reserve_soldiers": reserve_soldiers,
		"dev": dev, "commerce": commerce, "order_val": order_val,
		"castle_hp": castle_hp, "gate_hp": gate_hp,
		"mayor_general_id": mayor_general_id,
		"slot_agri_gid": slot_agri_gid, "slot_comm_gid": slot_comm_gid,
		"slot_order_gid": slot_order_gid, "slot_recruit_gid": slot_recruit_gid,
		"garrison_generals": garrison_generals, "prisoners": prisoners,
	}


func deserialize(d: Dictionary) -> void:
	faction_id = int(d.get("faction_id", faction_id))
	population = float(d.get("population", population))
	gold = float(d.get("gold", gold))
	food = float(d.get("food", food))
	reserve_soldiers = int(d.get("reserve_soldiers", reserve_soldiers))
	dev = float(d.get("dev", dev))
	commerce = float(d.get("commerce", commerce))
	order_val = float(d.get("order_val", order_val))
	castle_hp = float(d.get("castle_hp", castle_hp))
	gate_hp = float(d.get("gate_hp", gate_hp))
	mayor_general_id = int(d.get("mayor_general_id", 0))
	slot_agri_gid = int(d.get("slot_agri_gid", 0))
	slot_comm_gid = int(d.get("slot_comm_gid", 0))
	slot_order_gid = int(d.get("slot_order_gid", 0))
	slot_recruit_gid = int(d.get("slot_recruit_gid", 0))
	garrison_generals = d.get("garrison_generals", [])
	prisoners = d.get("prisoners", [])


func _draw() -> void:
	var fcol := GameData.get_faction_color(faction_id)
	var p := palace_local_pos
	var font: Font = GameData.ui_font if GameData.ui_font != null else ThemeDB.fallback_font
	if _hit_flash > 0.05:
		draw_circle(p, 56.0, Color(0.95, 0.32, 0.12, _hit_flash * 0.32))

	# 攻城战火与滚滚烽烟（城防受损低于 75% 时主殿升起黑烟与火光）
	if castle_hp < max_castle_hp * 0.75:
		var dmg_r := 1.0 - (castle_hp / maxf(1.0, max_castle_hp))
		for k in range(3):
			var ph := fmod(_flag_wave * 0.45 + float(k) * 0.33, 1.0)
			var sp_pos := p + Vector2(sin(_flag_wave + float(k) * 2.1) * 16.0 - 10.0 + float(k) * 12.0, -16.0 - ph * 76.0)
			draw_circle(sp_pos, 9.0 + ph * 14.0, Color(0.14, 0.12, 0.10, (1.0 - ph) * 0.45 * dmg_r))
		draw_circle(p + Vector2(-6, -12), 7.0 + sin(_flag_wave * 3.0) * 2.5, Color(1.0, 0.46, 0.12, 0.55 * dmg_r))

	# 丝绸质感飘扬帅旗（多段正弦绸布波纹 + 鎏金穗边 + 烫金姓氏帅字！）
	var px := p.x + 14.0
	var pbot := p.y - 16.0
	var ptop := p.y - 84.0
	draw_line(Vector2(px + 2, pbot), Vector2(px + 2, ptop + 2), Color(0.05, 0.04, 0.03, 0.45), 3.0)
	draw_line(Vector2(px, pbot), Vector2(px, ptop), Color(0.28, 0.18, 0.09), 2.8)
	draw_circle(Vector2(px, ptop - 3), 3.2, Color(0.96, 0.80, 0.32))
	var b_pts := PackedVector2Array()
	var segs := 6
	var fw := 38.0
	var fh := 24.0
	for i in range(segs + 1):
		var u := float(i) / float(segs)
		var wy := sin(_flag_wave * 1.4 - u * 3.2) * (4.5 * u)
		b_pts.append(Vector2(px + 1.0 + u * fw, ptop + wy))
	for i in range(segs, -1, -1):
		var u := float(i) / float(segs)
		var wy := sin(_flag_wave * 1.4 - u * 3.2) * (4.5 * u)
		b_pts.append(Vector2(px + 1.0 + u * fw, ptop + fh + wy * 0.9))
	draw_colored_polygon(b_pts, fcol)
	draw_polyline(b_pts, Color(0.96, 0.83, 0.42, 0.95), 1.4, true)
	# 旗面烫金帅字（劉/曹/孫/袁/呂/表/馬/董）
	var ch := GameData.get_faction_banner_char(faction_id)
	var mid_wy := sin(_flag_wave * 1.4 - 1.2) * 1.6
	draw_string_outline(font, Vector2(px + 11, ptop + 17 + mid_wy), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, Color(0.08, 0.05, 0.03, 0.9))
	draw_string(font, Vector2(px + 11, ptop + 17 + mid_wy), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.94, 0.66))

	# 细琢青铜边框城防条（仅在受损或被选中时显示）
	if _is_selected or castle_hp < max_castle_hp:
		var bw := 90.0
		var by := p.y - 98.0
		draw_rect(Rect2(p.x - bw * 0.5 - 2, by - 2, bw + 4, 9), Color(0.09, 0.07, 0.05, 0.90))
		draw_rect(Rect2(p.x - bw * 0.5, by, bw * clampf(castle_hp / maxf(1.0, max_castle_hp), 0.0, 1.0), 5), fcol.lightened(0.24))
		draw_rect(Rect2(p.x - bw * 0.5 - 2, by - 2, bw + 4, 9), Color(0.86, 0.72, 0.38, 0.95), false, 1.2)

	# 雕木鎏金古卷轴城名匾额
	var title := "%s  %d將" % [castle_name, garrison_generals.size()]
	var tsz := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	var pad_l := 26.0
	var pad_r := 12.0
	var rw := tsz.x + pad_l + pad_r
	var rh := 25.0
	var rx := p.x - rw * 0.5
	var ry := p.y + maxf(46.0, palace_local_size.y * 0.46)
	draw_rect(Rect2(rx + 2, ry + 3, rw, rh), Color(0.03, 0.02, 0.02, 0.58))
	draw_rect(Rect2(rx - 4, ry - 2, 4, rh + 4), Color(0.82, 0.66, 0.32))
	draw_rect(Rect2(rx + rw, ry - 2, 4, rh + 4), Color(0.82, 0.66, 0.32))
	draw_rect(Rect2(rx, ry, rw, rh), Color(0.11, 0.09, 0.07, 0.93))
	draw_rect(Rect2(rx, ry, rw, rh), Color(0.84, 0.70, 0.38, 0.95), false, 1.4)
	draw_rect(Rect2(rx + 5, ry + 4.5, 16, 16), fcol)
	draw_rect(Rect2(rx + 5, ry + 4.5, 16, 16), Color(0.96, 0.86, 0.52, 0.9), false, 1.0)
	draw_string(font, Vector2(rx + 7.5, ry + 16.5), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.95, 0.76))
	draw_string(font, Vector2(rx + pad_l, ry + 17.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.99, 0.95, 0.84))
