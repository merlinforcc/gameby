extends Node2D
class_name BanditCamp
## M3 野外盗贼山寨刷宝系统：分布于中原/江南/西凉原野，攻破后爆出金、粮与待命降兵

signal camp_destroyed(camp: BanditCamp)

var camp_id: int = 0
var camp_name: String = "黑風寨"
var hp: float = 280.0
var max_hp: float = 280.0
var loot_gold: int = 600
var loot_food: int = 1100
var loot_soldiers: int = 110
var is_destroyed: bool = false
var _hit_flash: float = 0.0
var _wave: float = 0.0

const INTERACT_RADIUS := 42.0


func setup(cid: int, cname: String, pos: Vector2) -> void:
	camp_id = cid
	camp_name = cname
	position = pos
	max_hp = 260.0 + float(cid % 3) * 60.0
	hp = max_hp
	loot_gold = 520 + (cid % 4) * 140
	loot_food = 900 + (cid % 3) * 320
	loot_soldiers = 90 + (cid % 3) * 30
	z_index = 16


func contains_world_point(wpos: Vector2) -> bool:
	return not is_destroyed and position.distance_to(wpos) <= INTERACT_RADIUS


func take_damage(amount: float, attacker: ArmyUnit) -> void:
	if is_destroyed:
		return
	hp = maxf(0.0, hp - amount)
	_hit_flash = 1.0
	AudioManager.play_sfx("hit_wood", 180, -6.0)
	SkillEffect.spawn_float_text(get_parent(), position, "-%d" % int(round(amount)), Color(1.0, 0.72, 0.35), 14)
	if hp <= 0.0:
		is_destroyed = true
		AudioManager.play_sfx("capture_win")
		SkillEffect.spawn_dust(get_parent(), position, Color(0.32, 0.25, 0.18, 0.85), 32.0)
		if attacker != null and is_instance_valid(attacker):
			if not attacker.is_squad:
				attacker.gain_exp(45)
			var c := attacker._find_nearest_friendly_castle()
			if c != null:
				c.gold += float(loot_gold)
				c.food += float(loot_food)
				c.reserve_soldiers = mini(c.reserve_max, c.reserve_soldiers + loot_soldiers)
			SkillEffect.spawn_float_text(get_parent(), position, "剿匪 +%d金 +%d糧 +%d兵!" % [loot_gold, loot_food, loot_soldiers], Color(1.0, 0.90, 0.34), 16)
			GameState.push_log("【%s】剿滅野外山寨【%s】！繳獲金 %d、糧 %d、降兵 %d！" % [attacker.general_name, camp_name, loot_gold, loot_food, loot_soldiers], Color(1.0, 0.88, 0.36))
		camp_destroyed.emit(self)
		queue_free()
	queue_redraw()


func _process(delta: float) -> void:
	if is_destroyed or GameState.paused:
		return
	_wave += delta * 3.0
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 4.5)
	# 任何靠近山寨 64px 内的部队会自动交火攻寨
	for u in GameState.armies:
		if is_instance_valid(u) and not u.is_dead and u.state != ArmyUnit.State.CAPTURED and u.faction_id != 0:
			if position.distance_to(u.position) <= 68.0 and u._attack_cd <= 0.0:
				u._attack_cd = u.attack_interval
				u._attack_anim_timer = 0.45
				take_damage((u.attack_power + u.buff_attack_bonus) * 1.1, u)
				return
	queue_redraw()


func serialize() -> Dictionary:
	return {"id": camp_id, "name": camp_name, "x": position.x, "y": position.y, "hp": hp}


func _draw() -> void:
	if is_destroyed:
		return
	# 夯土底座 + 圆形木栅栏山寨 + 茅草望楼 + 黑风寨旗
	draw_circle(Vector2(0, 6), 34.0, Color(0.28, 0.23, 0.16, 0.55))
	for i in range(12):
		var a := float(i) * TAU / 12.0
		var p := Vector2(cos(a) * 28.0, sin(a) * 19.0)
		draw_line(p + Vector2(0, 4), p + Vector2(0, -10), Color(0.36, 0.22, 0.11), 4.0)
		draw_line(p + Vector2(0, -10), p + Vector2(0, -13), Color(0.62, 0.44, 0.24), 2.0)
	# 寨内木屋 + 茅草顶
	draw_rect(Rect2(-14, -14, 28, 16), Color(0.42, 0.26, 0.14))
	var roof := PackedVector2Array([Vector2(-20, -12), Vector2(0, -28), Vector2(20, -12)])
	draw_colored_polygon(roof, Color(0.62, 0.48, 0.24))
	draw_polyline(roof, Color(0.26, 0.18, 0.09), 1.6)
	# 山寨黑底红边旗
	var wv := sin(_wave) * 2.5
	draw_line(Vector2(14, -12), Vector2(14, -40), Color(0.22, 0.14, 0.08), 2.0)
	var fp := PackedVector2Array([Vector2(15, -40), Vector2(34, -37 + wv), Vector2(30, -28 + wv * 0.6), Vector2(15, -27)])
	draw_colored_polygon(fp, Color(0.22, 0.10, 0.10))
	draw_polyline(fp, Color(0.88, 0.30, 0.22), 1.2)

	if _hit_flash > 0.02:
		draw_circle(Vector2.ZERO, 28.0, Color(1.0, 0.45, 0.18, _hit_flash * 0.42))

	# 血条与山寨名牌
	if hp < max_hp:
		var bw := 48.0
		draw_rect(Rect2(-bw * 0.5 - 1, -48, bw + 2, 7), Color(0.10, 0.08, 0.06, 0.9))
		draw_rect(Rect2(-bw * 0.5, -47, bw * (hp / maxf(1.0, max_hp)), 5), Color(0.88, 0.30, 0.22))
	var font: Font = GameData.ui_font if GameData.ui_font != null else ThemeDB.fallback_font
	var tsz := font.get_string_size(camp_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	draw_rect(Rect2(-tsz.x * 0.5 - 5, 19, tsz.x + 10, 16), Color(0.14, 0.08, 0.07, 0.86))
	draw_rect(Rect2(-tsz.x * 0.5 - 5, 19, tsz.x + 10, 16), Color(0.76, 0.34, 0.24), false, 1.0)
	draw_string(font, Vector2(-tsz.x * 0.5, 31), camp_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.98, 0.84, 0.62))
