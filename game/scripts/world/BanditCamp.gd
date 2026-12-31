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
var _sprite: Sprite2D = null

const INTERACT_RADIUS := 54.0


func _ready() -> void:
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if ResourceLoader.exists("res://assets/hd/props/bandit_fort.png"):
		_sprite.texture = load("res://assets/hd/props/bandit_fort.png")
		_sprite.scale = Vector2(0.56, 0.56)
		_sprite.position = Vector2(0, -14)
	add_child(_sprite)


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
	# 柔和接地椭圆影 + 摇曳篝火余光
	draw_set_transform(Vector2(0, 14), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 66.0, Color(0.05, 0.04, 0.03, 0.34))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var fl := 0.5 + 0.5 * sin(_wave * 2.4)
	draw_circle(Vector2(0, -6), 14.0 + fl * 5.0, Color(1.0, 0.52, 0.14, 0.16 + fl * 0.08))

	if _hit_flash > 0.02:
		draw_circle(Vector2.ZERO, 44.0, Color(1.0, 0.45, 0.18, _hit_flash * 0.42))

	if hp < max_hp:
		var bw := 64.0
		draw_rect(Rect2(-bw * 0.5 - 1, -76, bw + 2, 7), Color(0.10, 0.08, 0.06, 0.9))
		draw_rect(Rect2(-bw * 0.5, -75, bw * (hp / maxf(1.0, max_hp)), 5), Color(0.88, 0.30, 0.22))
	var font: Font = GameData.ui_font if GameData.ui_font != null else ThemeDB.fallback_font
	var tsz := font.get_string_size(camp_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	draw_rect(Rect2(-tsz.x * 0.5 - 7, 36, tsz.x + 14, 18), Color(0.14, 0.08, 0.07, 0.88))
	draw_rect(Rect2(-tsz.x * 0.5 - 7, 36, tsz.x + 14, 18), Color(0.80, 0.36, 0.24), false, 1.2)
	draw_string(font, Vector2(-tsz.x * 0.5, 49), camp_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.99, 0.86, 0.64))
