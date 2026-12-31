extends Node2D
class_name SkillEffect
## M2 升级版国风水墨战斗与技能 VFX 引擎：
## - 全 24 技能定制水墨粒子/光效（火龙墨焰、陨石焦痕、紫电狂雷、定向水墨剑气/旋风波/火箭齐射、战鼓光环、怒杀震撼波）
## - 箭矢拖尾与投石火星落地尘爆
## - 飘字伤害/回血/擒获/劫囚提示 + 马蹄扬尘 + 小兵阵亡烟散

var mode: String = "flc"  # "flc" | "projectile" | "ring" | "line_wave" | "thunder" | "meteor" | "fire_vortex" | "float_text" | "dust"
var target_pos: Vector2 = Vector2.ZERO
var target_node: Node2D = null
var line_dir: Vector2 = Vector2.RIGHT
var line_len: float = 300.0
var line_width: float = 54.0
var radius: float = 80.0
var color: Color = Color(1.0, 0.55, 0.15)
var sub_kind: String = "arrow"
var float_str: String = ""
var float_font_size: int = 15

var _elapsed: float = 0.0
var _duration: float = 0.95
var _damage: float = 0.0
var _proj_speed: float = 420.0
var _hit_applied: bool = false
var _attacker_ref: Node2D = null

var _sprite: Sprite2D = null
var _total_frames: int = 12
var _particles: Array = []  # Array of {pos, vel, size, col, life}
var _bolts: Array = []      # Array of PackedVector2Array


static func spawn_float_text(parent: Node, world_pos: Vector2, text: String, col: Color, font_sz: int = 15) -> void:
	if parent == null:
		return
	var fx := SkillEffect.new()
	parent.add_child(fx)
	fx.setup_float_text(world_pos, text, col, font_sz)


static func spawn_dust(parent: Node, world_pos: Vector2, col: Color = Color(0.76, 0.70, 0.56, 0.55), rad: float = 12.0) -> void:
	if parent == null:
		return
	var fx := SkillEffect.new()
	parent.add_child(fx)
	fx.setup_dust(world_pos, col, rad)


func setup_float_text(pos: Vector2, text: String, col: Color, font_sz: int = 15) -> void:
	mode = "float_text"
	position = pos + Vector2(randf_range(-10.0, 10.0), -24.0)
	float_str = text
	color = col
	float_font_size = font_sz
	_duration = 1.05
	z_index = 90


func setup_dust(pos: Vector2, col: Color, rad: float) -> void:
	mode = "dust"
	position = pos
	color = col
	radius = rad
	_duration = 0.55
	z_index = 18
	for _i in range(4):
		_particles.append({
			"pos": Vector2(randf_range(-rad * 0.4, rad * 0.4), randf_range(-rad * 0.3, rad * 0.3)),
			"vel": Vector2(randf_range(-18.0, 18.0), randf_range(-24.0, -6.0)),
			"size": randf_range(rad * 0.35, rad * 0.72),
			"col": col,
			"life": 1.0,
		})


func setup_flc_skill(center: Vector2, skill_key: String, scale_mult: float = 1.15) -> void:
	position = center
	z_index = 62
	_attach_flc_if_exists(skill_key, scale_mult)

	if skill_key in ["fire", "fire_big", "fire_dragon"]:
		mode = "fire_vortex"
		radius = 115.0 if skill_key == "fire_dragon" else (90.0 if skill_key == "fire_big" else 68.0)
		_duration = 1.15 if skill_key == "fire_dragon" else 0.90
		color = Color(1.0, 0.42, 0.10)
		var cnt := 38 if skill_key == "fire_dragon" else 22
		for _i in range(cnt):
			var ang := randf() * TAU
			var spd := randf_range(35.0, radius * 1.45)
			_particles.append({
				"pos": Vector2(cos(ang), sin(ang)) * randf_range(6.0, 26.0),
				"vel": Vector2(cos(ang) * spd, sin(ang) * spd - randf_range(25.0, 65.0)),
				"size": randf_range(5.0, 13.0),
				"col": Color(1.0, randf_range(0.32, 0.78), 0.10, 0.92) if randf() < 0.72 else Color(0.14, 0.11, 0.10, 0.65),
				"life": randf_range(0.65, 1.0),
			})
	elif skill_key == "rock":
		mode = "meteor"
		radius = 96.0 * scale_mult
		_duration = 1.05
		color = Color(0.95, 0.56, 0.22)
		for _i in range(26):
			var ang := randf() * TAU
			_particles.append({
				"pos": Vector2(randf_range(-16.0, 16.0), randf_range(-12.0, 12.0)),
				"vel": Vector2(cos(ang), sin(ang)) * randf_range(40.0, 155.0) + Vector2(0, -35.0),
				"size": randf_range(4.0, 11.0),
				"col": Color(0.45, 0.38, 0.32, 0.92) if randf() < 0.65 else Color(1.0, 0.52, 0.15, 0.9),
				"life": 1.0,
			})
	elif skill_key in ["thunder", "ultimate"]:
		mode = "thunder"
		radius = 135.0 if skill_key == "ultimate" else 96.0
		_duration = 1.05 if skill_key == "ultimate" else 0.85
		color = Color(1.0, 0.84, 0.28) if skill_key == "ultimate" else Color(0.72, 0.56, 1.0)
		var bolt_cnt := 6 if skill_key == "ultimate" else 3
		for _b in range(bolt_cnt):
			var bx := randf_range(-radius * 0.55, radius * 0.55)
			var by := randf_range(-radius * 0.35, radius * 0.35)
			var pts := PackedVector2Array()
			var cur := Vector2(bx + randf_range(-24.0, 24.0), by - 220.0)
			pts.append(cur)
			for s in range(1, 9):
				var t := float(s) / 8.0
				var nx := lerpf(cur.x, bx, t) + randf_range(-18.0, 18.0) * (1.0 - t * 0.5)
				var ny := lerpf(by - 220.0, by, t)
				pts.append(Vector2(nx, ny))
			_bolts.append(pts)
	elif skill_key in ["buff", "heal", "debuff"]:
		mode = "ring"
		radius = 105.0 * scale_mult
		_duration = 0.85
		if skill_key == "heal":
			color = Color(0.35, 0.96, 0.58)
		elif skill_key == "buff":
			color = Color(1.0, 0.84, 0.30)
		else:
			color = Color(0.72, 0.38, 0.95)
	else:
		if _sprite == null:
			mode = "ring"
			radius = 85.0
			_duration = 0.70
		else:
			mode = "flc"


func setup_line_skill(origin: Vector2, dir: Vector2, length: float, width: float, kind: String) -> void:
	mode = "line_wave"
	position = origin
	line_dir = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	line_len = length
	line_width = width
	sub_kind = kind  # "slash" | "spear" | "arrow"
	_duration = 0.72 if kind == "arrow" else 0.62
	z_index = 64
	if kind == "slash":
		color = Color(1.0, 0.86, 0.42)
	elif kind == "spear":
		color = Color(0.38, 0.92, 0.82)
	else:
		color = Color(1.0, 0.62, 0.24)
	# 生成沿直线飞驰的颗粒/箭矢
	var perp := Vector2(-line_dir.y, line_dir.x)
	var cnt := 18 if kind == "arrow" else 14
	for i in range(cnt):
		var lat := randf_range(-width * 0.45, width * 0.45)
		var lag := randf_range(0.0, 0.25)
		_particles.append({
			"pos": perp * lat,
			"vel": Vector2(lag, randf_range(0.85, 1.15)),
			"size": randf_range(3.5, 7.5),
			"col": color,
			"life": 1.0,
		})


func _attach_flc_if_exists(skill_key: String, scale_mult: float) -> void:
	var info: Dictionary = GameData.skills_index.get(skill_key, {})
	if info.is_empty():
		return
	var path := str(info.get("path", ""))
	if not ResourceLoader.exists(path):
		return
	_sprite = Sprite2D.new()
	_sprite.texture = load(path)
	_sprite.hframes = int(info.get("cols", 4))
	_sprite.vframes = int(info.get("rows", 3))
	_sprite.frame = 0
	_sprite.scale = Vector2(scale_mult, scale_mult)
	_sprite.modulate = Color(1.0, 1.0, 1.0, 0.88)
	add_child(_sprite)
	_total_frames = int(info.get("frames", 12))
	_duration = maxf(_duration, float(_total_frames) * 0.075)


func setup_projectile(from_p: Vector2, target: Node2D, dmg: float, col: Color, kind: String = "arrow", attacker: Node2D = null) -> void:
	mode = "projectile"
	position = from_p
	target_node = target
	target_pos = target.position if is_instance_valid(target) else from_p
	_damage = dmg
	color = col
	sub_kind = kind
	_attacker_ref = attacker
	_proj_speed = 320.0 if kind == "stone" else 470.0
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

	if _sprite != null:
		var fi := clampi(int((_elapsed / maxf(0.05, _duration)) * float(_total_frames)), 0, _total_frames - 1)
		_sprite.frame = fi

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
					target_node.take_damage(_damage, _attacker_ref)
				if sub_kind == "stone" and get_parent() != null:
					SkillEffect.spawn_dust(get_parent(), target_pos, Color(0.56, 0.48, 0.38, 0.78), 22.0)
			queue_free()
			return
		position += diff.normalized() * step
		queue_redraw()
		return

	if mode == "float_text":
		position.y -= 34.0 * dt
		if _elapsed >= _duration:
			queue_free()
			return
		queue_redraw()
		return

	if mode in ["fire_vortex", "meteor", "dust"]:
		for pt in _particles:
			pt["pos"] = (pt["pos"] as Vector2) + (pt["vel"] as Vector2) * dt
			if mode == "meteor":
				pt["vel"] = (pt["vel"] as Vector2) + Vector2(0, 140.0 * dt)
			elif mode == "fire_vortex":
				var p: Vector2 = pt["pos"]
				pt["pos"] = p.rotated(dt * 2.2)

	if _elapsed >= _duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_elapsed / maxf(0.01, _duration), 0.0, 1.0)
	var fade := 1.0 - t

	match mode:
		"flc":
			return
		"float_text":
			var font: Font = GameData.ui_font if GameData.ui_font != null else ThemeDB.fallback_font
			var a := clampf(fade * 1.4, 0.0, 1.0)
			draw_string_outline(font, Vector2(-24, 0), float_str, HORIZONTAL_ALIGNMENT_CENTER, 68, float_font_size, 4, Color(0.06, 0.04, 0.02, a))
			draw_string(font, Vector2(-24, 0), float_str, HORIZONTAL_ALIGNMENT_CENTER, 68, float_font_size, Color(color.r, color.g, color.b, a))
		"dust":
			for pt in _particles:
				var c: Color = pt["col"]
				draw_circle(pt["pos"], float(pt["size"]) * (0.7 + t * 0.7), Color(c.r, c.g, c.b, c.a * fade))
		"projectile":
			var dir := (target_pos - position).normalized()
			if sub_kind == "stone":
				draw_line(-dir * 16.0, Vector2.ZERO, Color(0.92, 0.50, 0.16, 0.65), 4.0)
				draw_circle(Vector2.ZERO, 6.0, Color(0.42, 0.36, 0.31))
				draw_circle(Vector2(-1.5, -1.5), 2.2, Color(0.84, 0.72, 0.58))
			else:
				draw_line(-dir * 16.0, dir * 7.0, Color(color.r, color.g, color.b, 0.45), 1.6)
				draw_line(-dir * 9.0, dir * 8.0, color, 2.2)
				draw_circle(dir * 8.0, 2.0, Color(1.0, 0.98, 0.85))
		"ring":
			var r_now := radius * (0.25 + 0.80 * t)
			draw_circle(Vector2.ZERO, r_now * 0.65, Color(color.r, color.g, color.b, fade * 0.18))
			draw_arc(Vector2.ZERO, r_now, 0.0, TAU, 36, Color(color.r, color.g, color.b, fade * 0.92), 4.0)
			draw_arc(Vector2.ZERO, r_now * 0.72, 0.0, TAU, 28, Color(1.0, 0.96, 0.82, fade * 0.65), 2.0)
		"fire_vortex":
			draw_circle(Vector2.ZERO, radius * (0.62 + 0.30 * t), Color(0.10, 0.05, 0.03, fade * 0.28))
			draw_circle(Vector2.ZERO, radius * (0.38 + 0.22 * t), Color(1.0, 0.44, 0.10, fade * 0.20))
			draw_arc(Vector2.ZERO, radius * (0.28 + 0.78 * t), 0.0, TAU, 36, Color(1.0, 0.62, 0.18, fade * 0.75), 3.0)
			for pt in _particles:
				var p: Vector2 = pt["pos"]
				var v: Vector2 = pt["vel"]
				var sz := float(pt["size"]) * (0.5 + 0.55 * fade)
				var c: Color = pt["col"]
				if c.r > 0.5:
					# 柔和多层焰光 + 拖尾火丝（彻底告别生硬橙色圆点）
					draw_line(p - v.normalized() * (sz * 2.2), p, Color(1.0, 0.42, 0.08, fade * 0.58), sz * 0.65)
					draw_circle(p, sz * 1.45, Color(1.0, 0.38, 0.06, fade * 0.22))
					draw_circle(p, sz * 0.65, Color(1.0, 0.88, 0.48, fade * 0.78))
				else:
					draw_circle(p, sz * 1.35, Color(0.14, 0.11, 0.10, fade * 0.32))
		"meteor":
			if t < 0.35:
				var fall := t / 0.35
				var mpos := Vector2(lerpf(-120.0, 0.0, fall), lerpf(-260.0, 0.0, fall))
				draw_line(mpos - Vector2(36, 78), mpos, Color(1.0, 0.45, 0.12, 0.85), 14.0)
				draw_circle(mpos, 18.0, Color(0.32, 0.24, 0.20))
				draw_circle(mpos, 12.0, Color(1.0, 0.62, 0.18, 0.75))
			else:
				var imp := (t - 0.35) / 0.65
				draw_circle(Vector2.ZERO, radius * 0.55, Color(0.12, 0.09, 0.07, (1.0 - imp) * 0.55))
				draw_arc(Vector2.ZERO, radius * (0.25 + 0.85 * imp), 0.0, TAU, 32, Color(0.96, 0.62, 0.24, (1.0 - imp) * 0.9), 4.5)
				for pt in _particles:
					var c: Color = pt["col"]
					draw_circle(pt["pos"], float(pt["size"]), Color(c.r, c.g, c.b, c.a * (1.0 - imp)))
		"thunder":
			draw_circle(Vector2.ZERO, radius * 0.75, Color(color.r, color.g, color.b, fade * 0.22))
			draw_arc(Vector2.ZERO, radius * (0.25 + 0.80 * t), 0.0, TAU, 36, Color(color.r, color.g, color.b, fade * 0.92), 4.2)
			if t < 0.75:
				for pts in _bolts:
					draw_polyline(pts, Color(color.r, color.g, color.b, fade * 0.95), 5.0)
					draw_polyline(pts, Color(1.0, 0.98, 0.92, fade), 2.0)
		"line_wave":
			var perp := Vector2(-line_dir.y, line_dir.x)
			var head_dist := line_len * clampf(t * 1.15, 0.0, 1.0)
			var head := line_dir * head_dist
			if sub_kind == "slash":
				# 水墨弧光斩波
				var arc_pts := PackedVector2Array()
				for k in range(-6, 7):
					var f := float(k) / 6.0
					var p := head + perp * (f * line_width * 0.65) - line_dir * (absf(f) * absf(f) * 26.0)
					arc_pts.append(p)
				draw_polyline(arc_pts, Color(0.08, 0.06, 0.04, fade * 0.85), 11.0)
				draw_polyline(arc_pts, Color(1.0, 0.88, 0.42, fade), 6.0)
				draw_polyline(arc_pts, Color(1.0, 0.98, 0.88, fade), 2.2)
			elif sub_kind == "spear":
				# 旋转青风枪波
				for k in range(3):
					var d := maxf(0.0, head_dist - float(k) * 34.0)
					var cpos := line_dir * d
					draw_arc(cpos, line_width * (0.45 - float(k) * 0.08), 0.0, TAU, 24, Color(0.32, 0.92, 0.82, fade * 0.88), 3.6)
					draw_arc(cpos, line_width * 0.25, 0.0, TAU, 16, Color(0.92, 1.0, 0.98, fade * 0.7), 2.0)
			else:
				# 漫天火箭齐射
				for pt in _particles:
					var lag: float = (pt["vel"] as Vector2).x
					var spd_m: float = (pt["vel"] as Vector2).y
					var lt := clampf((t - lag) * 1.35 * spd_m, 0.0, 1.0)
					if lt <= 0.01:
						continue
					var apos: Vector2 = (pt["pos"] as Vector2) + line_dir * (lt * line_len)
					draw_line(apos - line_dir * 22.0, apos, Color(1.0, 0.48, 0.14, fade * 0.88), 2.4)
					draw_circle(apos, 2.5, Color(1.0, 0.95, 0.65, fade))
