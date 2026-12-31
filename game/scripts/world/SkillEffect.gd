extends Node2D
class_name SkillEffect
## 原版《三国霸业》FLC 武将技动画播放器 + 箭矢/投石飞行物

var mode: String = "flc"  # "flc" | "projectile" | "ring"
var target_pos: Vector2 = Vector2.ZERO
var target_node: Node2D = null
var radius: float = 70.0
var color: Color = Color(1.0, 0.55, 0.15)
var sub_kind: String = "arrow"

var _elapsed: float = 0.0
var _duration: float = 0.95
var _damage: float = 0.0
var _proj_speed: float = 400.0
var _hit_applied: bool = false

var _sprite: Sprite2D = null
var _total_frames: int = 12


func setup_flc_skill(center: Vector2, skill_key: String, scale_mult: float = 1.15) -> void:
	mode = "flc"
	position = center
	z_index = 60
	var info: Dictionary = GameData.skills_index.get(skill_key, {})
	if info.is_empty():
		mode = "ring"
		radius = 75.0
		_duration = 0.65
		return
	var path := str(info.get("path", ""))
	if not ResourceLoader.exists(path):
		mode = "ring"
		return
	_sprite = Sprite2D.new()
	_sprite.texture = load(path)
	_sprite.hframes = int(info.get("cols", 4))
	_sprite.vframes = int(info.get("rows", 3))
	_sprite.frame = 0
	_sprite.scale = Vector2(scale_mult, scale_mult)
	add_child(_sprite)
	_total_frames = int(info.get("frames", 12))
	_duration = float(_total_frames) * 0.075


func setup_projectile(from_p: Vector2, target: Node2D, dmg: float, col: Color, kind: String = "arrow") -> void:
	mode = "projectile"
	position = from_p
	target_node = target
	target_pos = target.position if is_instance_valid(target) else from_p
	_damage = dmg
	color = col
	sub_kind = kind
	_proj_speed = 310.0 if kind == "stone" else 440.0
	z_index = 55


func setup_ring(center: Vector2, rad: float, col: Color, dur: float = 0.55) -> void:
	mode = "ring"
	position = center
	radius = rad
	color = col
	_duration = dur
	z_index = 52


func _process(delta: float) -> void:
	if GameState.paused:
		return
	var dt := delta * GameState.speed_mult
	_elapsed += dt

	if mode == "flc":
		if _elapsed >= _duration:
			queue_free()
			return
		if _sprite != null:
			var fi := clampi(int((_elapsed / _duration) * float(_total_frames)), 0, _total_frames - 1)
			_sprite.frame = fi
		return

	if mode == "projectile":
		if is_instance_valid(target_node) and not target_node.get("is_dead"):
			target_pos = target_node.position
		var diff := target_pos - position
		var dist := diff.length()
		var step := _proj_speed * dt
		if dist <= step + 8.0:
			if not _hit_applied and is_instance_valid(target_node):
				_hit_applied = true
				if target_node.has_method("take_damage"):
					target_node.take_damage(_damage, null)
			queue_free()
			return
		position += diff.normalized() * step
		queue_redraw()
		return

	if _elapsed >= _duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if mode == "flc":
		return
	if mode == "projectile":
		var dir := (target_pos - position).normalized()
		if sub_kind == "stone":
			draw_circle(Vector2.ZERO, 5.5, Color(0.55, 0.50, 0.45))
			draw_circle(Vector2(-1.5, -1.5), 2.0, Color(0.80, 0.76, 0.70))
		else:
			draw_line(-dir * 9.0, dir * 7.0, color, 2.0)
			draw_circle(dir * 7.0, 1.8, Color(1.0, 1.0, 0.9))
		return
	if mode == "ring":
		var t := clampf(_elapsed / maxf(0.01, _duration), 0.0, 1.0)
		var alpha := (1.0 - t) * 0.9
		draw_arc(Vector2.ZERO, radius * (0.3 + 0.75 * t), 0.0, TAU, 28, Color(color.r, color.g, color.b, alpha), 3.0)
