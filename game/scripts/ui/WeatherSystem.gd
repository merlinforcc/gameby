extends Control
class_name WeatherSystem
## M4 7 种天灾专属水墨天气特效层（水灾/旱灾/蝗灾/瘟疫/龙卷风/大雪/地震）

var active_weather: String = ""
var _timer: float = 0.0
var _particles: Array = []
var _banner_lbl: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameState.weather_changed.connect(_on_weather_changed)

	_banner_lbl = Label.new()
	_banner_lbl.anchor_left = 0.25
	_banner_lbl.anchor_right = 0.65
	_banner_lbl.anchor_top = 0.08
	_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_lbl.add_theme_font_size_override("font_size", 18)
	_banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48))
	_banner_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03))
	_banner_lbl.add_theme_constant_override("outline_size", 5)
	_banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_lbl.visible = false
	add_child(_banner_lbl)


func _on_weather_changed(w_type: String, label: String) -> void:
	active_weather = w_type
	_timer = 11.0 if w_type != "" else 0.0
	_banner_lbl.text = label
	_banner_lbl.visible = (w_type != "" and label != "")
	_particles.clear()
	var sz := get_viewport_rect().size
	if sz.x < 100.0: sz = Vector2(1280, 720)
	var cnt := 90 if w_type in ["水災", "大雪", "蝗災", "龍捲風"] else 40
	for _i in range(cnt):
		_particles.append({
			"pos": Vector2(randf() * sz.x, randf() * sz.y),
			"spd": randf_range(0.7, 1.4),
			"sz": randf_range(2.0, 5.5),
		})
	if w_type == "地震":
		GameState.camera_shake_requested.emit(12.0, 1.8)
	queue_redraw()


func _process(delta: float) -> void:
	if active_weather == "" or _timer <= 0.0:
		return
	_timer -= delta
	if _timer <= 0.0:
		active_weather = ""
		_banner_lbl.visible = false
		_particles.clear()
		queue_redraw()
		return
	var sz := get_viewport_rect().size
	if sz.x < 100.0: sz = Vector2(1280, 720)
	for pt in _particles:
		var p: Vector2 = pt["pos"]
		var s: float = float(pt["spd"])
		match active_weather:
			"水災":
				p += Vector2(-140.0, 540.0) * s * delta
			"大雪":
				p += Vector2(sin(p.y * 0.02) * 35.0 - 25.0, 95.0) * s * delta
			"蝗災":
				p += Vector2(260.0, sin(p.x * 0.03) * 70.0) * s * delta
			"龍捲風":
				var c := Vector2(sz.x * 0.38, sz.y * 0.5)
				var rel := (p - c).rotated(delta * 2.4 * s)
				p = c + rel * (0.992) + Vector2(sin(_timer * 2.0) * 18.0, 0) * delta
				if rel.length() < 18.0:
					p = Vector2(randf() * sz.x, randf() * sz.y)
			"瘟疫":
				p += Vector2(sin(_timer + p.x * 0.01) * 18.0, -32.0) * s * delta
			_:
				p += Vector2(25.0, 18.0) * s * delta
		if p.x < -20.0: p.x = sz.x + 15.0
		elif p.x > sz.x + 20.0: p.x = -15.0
		if p.y < -20.0: p.y = sz.y + 15.0
		elif p.y > sz.y + 20.0: p.y = -15.0
		pt["pos"] = p
	queue_redraw()


func _draw() -> void:
	if active_weather == "" or _timer <= 0.0:
		return
	var a := clampf(minf(_timer, 11.0 - _timer + 0.5) * 0.5, 0.0, 1.0)
	var sz := get_viewport_rect().size
	match active_weather:
		"水災":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.14, 0.22, 0.22 * a))
			for pt in _particles:
				var p: Vector2 = pt["pos"]
				draw_line(p, p + Vector2(-7, 24), Color(0.76, 0.86, 0.96, 0.65 * a), 1.4)
		"大雪":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.84, 0.90, 0.96, 0.16 * a))
			for pt in _particles:
				draw_circle(pt["pos"], float(pt["sz"]), Color(0.96, 0.98, 1.0, 0.80 * a))
		"蝗災":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.42, 0.34, 0.14, 0.22 * a))
			for pt in _particles:
				var p: Vector2 = pt["pos"]
				draw_line(p - Vector2(5, 0), p + Vector2(5, 1), Color(0.14, 0.12, 0.06, 0.82 * a), 2.4)
		"龍捲風":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.28, 0.24, 0.16, 0.20 * a))
			for pt in _particles:
				var p: Vector2 = pt["pos"]
				draw_line(p, p + Vector2(18, -6), Color(0.78, 0.72, 0.56, 0.60 * a), 2.0)
		"旱災":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.72, 0.44, 0.12, 0.18 * a))
		"瘟疫":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.16, 0.28, 0.18, 0.22 * a))
			for pt in _particles:
				draw_circle(pt["pos"], float(pt["sz"]) * 4.5, Color(0.32, 0.52, 0.34, 0.16 * a))
		"地震":
			draw_rect(Rect2(Vector2.ZERO, sz), Color(0.34, 0.26, 0.18, 0.16 * a))
			for pt in _particles:
				draw_circle(pt["pos"], float(pt["sz"]), Color(0.55, 0.46, 0.36, 0.55 * a))
