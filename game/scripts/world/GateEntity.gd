extends Node2D
class_name GateEntity
## 独立城门实体：绑定城池四向防御，具备完好/破损/焚毁 3 态国风模型、独立 HP 与锤子手动修建

var gate_id: int = 0
var dir_label: String = "S"
var nav_cell: Vector2i = Vector2i.ZERO
var owner_castle: CastleEntity = null

var max_hp: float = 180.0
var hp: float = 180.0
var _hit_flash: float = 0.0
var _repair_fx: float = 0.0

var _sprite: Sprite2D
var _tex_intact: Texture2D
var _tex_damaged: Texture2D
var _tex_ruined: Texture2D
var _current_state: String = ""

const INTERACT_RADIUS := 30.0


func setup(meta: Dictionary, castle: CastleEntity) -> void:
	gate_id = int(meta.get("id", 0))
	dir_label = str(meta.get("dir", "S"))
	nav_cell = Vector2i(int(meta.get("nav_x", 0)), int(meta.get("nav_y", 0)))
	position = Vector2(float(meta.get("world_x", 0.0)), float(meta.get("world_y", 0.0)))
	owner_castle = castle
	max_hp = maxf(140.0, castle.max_gate_hp)
	hp = max_hp
	z_index = 14
	NavSystem.register_gate(nav_cell, self)
	_load_textures()
	_refresh_visual()


func _ready() -> void:
	_sprite = Sprite2D.new()
	# 与 hd_castle_s1..4.png 共享严格 1:1 像素比例与 45° 相机，直接零偏移零缩放无缝嵌合！
	_sprite.scale = Vector2(1.0, 1.0)
	_sprite.position = Vector2.ZERO
	_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
	add_child(_sprite)
	_load_textures()
	_refresh_visual()


func _load_textures() -> void:
	if _tex_intact == null and ResourceLoader.exists("res://assets/hd/sprites/gate_intact.png"):
		_tex_intact = load("res://assets/hd/sprites/gate_intact.png")
	if _tex_damaged == null and ResourceLoader.exists("res://assets/hd/sprites/gate_damaged.png"):
		_tex_damaged = load("res://assets/hd/sprites/gate_damaged.png")
	if _tex_ruined == null and ResourceLoader.exists("res://assets/hd/sprites/gate_ruined.png"):
		_tex_ruined = load("res://assets/hd/sprites/gate_ruined.png")


func get_faction_id() -> int:
	return owner_castle.faction_id if is_instance_valid(owner_castle) else 0


func is_breached() -> bool:
	return hp <= 0.0


func take_damage(amount: float, attacker_faction: int) -> void:
	if is_breached() or not GameState.are_hostile(get_faction_id(), attacker_faction):
		return
	hp = maxf(0.0, hp - amount)
	_hit_flash = 1.0
	AudioManager.play_sfx("hit_wood", 220, -7.0)
	if is_instance_valid(owner_castle):
		owner_castle.gate_hp = maxf(0.0, hp)
	if hp <= 0.0 and is_instance_valid(owner_castle):
		AudioManager.play_sfx("dead_catapult", 150, -4.0)
		GameState.push_log("【%s】%s城門已被攻破！" % [owner_castle.castle_name, _dir_cn()], Color(1.0, 0.48, 0.30))
	_refresh_visual()


func repair_manual() -> bool:
	if not is_instance_valid(owner_castle) or hp >= max_hp:
		return false
	if owner_castle.gold < 25.0:
		GameState.push_log("【%s】金錢不足，無法修建城門！" % owner_castle.castle_name, Color(0.95, 0.65, 0.45))
		return false
	owner_castle.gold -= 25.0
	hp = minf(max_hp, hp + max_hp * 0.32)
	owner_castle.gate_hp = minf(owner_castle.max_gate_hp, hp)
	_repair_fx = 1.0
	AudioManager.play_sfx("hit_wood", 120, -5.0)
	GameState.push_log("【%s】%s城門修建完成（耐久 %d/%d）" % [owner_castle.castle_name, _dir_cn(), int(hp), int(max_hp)], Color(0.65, 0.98, 0.72))
	_refresh_visual()
	return true


func _dir_cn() -> String:
	match dir_label:
		"N": return "北"
		"S": return "南"
		"W": return "西"
		"E": return "東"
		"NW": return "西北"
		"NE": return "東北"
		"SW": return "西南"
		"SE": return "東南"
	return ""


func _refresh_visual() -> void:
	if _sprite == null:
		return
	_sprite.flip_h = (dir_label == "NE" or dir_label == "SW")
	var ratio := hp / maxf(1.0, max_hp)
	var st := "intact"
	if ratio <= 0.0: st = "ruined"
	elif ratio < 0.55: st = "damaged"
	if st != _current_state:
		_current_state = st
		if st == "intact" and _tex_intact != null: _sprite.texture = _tex_intact
		elif st == "damaged" and _tex_damaged != null: _sprite.texture = _tex_damaged
		elif st == "ruined" and _tex_ruined != null: _sprite.texture = _tex_ruined
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/faction_tint.gdshader")
	mat.set_shader_parameter("faction_color", GameData.get_faction_color(get_faction_id()))
	mat.set_shader_parameter("flash_amount", _hit_flash)
	_sprite.material = mat
	queue_redraw()


func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 4.5)
		if _sprite != null and _sprite.material is ShaderMaterial:
			(_sprite.material as ShaderMaterial).set_shader_parameter("flash_amount", _hit_flash)
	if _repair_fx > 0.0:
		_repair_fx = maxf(0.0, _repair_fx - delta * 2.5)
		queue_redraw()


func contains_world_point(wpos: Vector2) -> bool:
	return position.distance_to(wpos) <= INTERACT_RADIUS


func _draw() -> void:
	# 仅在城门受损或正在修建时绘制精致青铜微血条，保持平常画面清爽
	if hp < max_hp:
		var bw := 36.0
		var by := -34.0
		draw_rect(Rect2(-bw * 0.5 - 1, by - 1, bw + 2, 6), Color(0.14, 0.10, 0.06, 0.90))
		draw_rect(Rect2(-bw * 0.5, by, bw * clampf(hp / maxf(1.0, max_hp), 0.0, 1.0), 4), Color(0.92, 0.68, 0.24))
		draw_rect(Rect2(-bw * 0.5 - 1, by - 1, bw + 2, 6), Color(0.76, 0.62, 0.32, 0.9), false, 1.0)
	if _repair_fx > 0.01:
		draw_arc(Vector2.ZERO, 26.0 * (1.2 - _repair_fx * 0.4), 0.0, TAU, 24, Color(0.55, 1.0, 0.68, _repair_fx), 2.5)
