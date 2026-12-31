extends Control
class_name Minimap
## AAA 羊皮纸青绿山水战略小地图（含双金边角饰、发光城池势力徽点、实时部队与交战脉冲）

var world_map: WorldMap = null
var show_terrain: bool = true
var _dragging: bool = false
var _bg_tex: Texture2D = null
var _pulse_t: float = 0.0


func _ready() -> void:
	if ResourceLoader.exists("res://assets/hd/terrain/minimap_aaa.png"):
		_bg_tex = load("res://assets/hd/terrain/minimap_aaa.png")
	elif ResourceLoader.exists("res://assets/sgby/minimap_base.png"):
		_bg_tex = load("res://assets/sgby/minimap_base.png")


func _process(delta: float) -> void:
	_pulse_t += delta * 3.5
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed: _jump_from_local(mb.position)
	elif event is InputEventMouseMotion and _dragging:
		_jump_from_local((event as InputEventMouseMotion).position)


func _jump_from_local(local_pos: Vector2) -> void:
	if world_map == null or size.x <= 0.0 or size.y <= 0.0: return
	var rx := clampf(local_pos.x / size.x, 0.0, 1.0)
	var ry := clampf(local_pos.y / size.y, 0.0, 1.0)
	world_map.jump_camera_to(Vector2(rx * GameData.WORLD_WIDTH, ry * GameData.WORLD_HEIGHT))


func _draw() -> void:
	if show_terrain and _bg_tex != null:
		draw_texture_rect(_bg_tex, Rect2(Vector2.ZERO, size), false, Color(1.0, 0.99, 0.95, 1.0))
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.09, 0.08, 1.0))

	var sx := size.x / GameData.WORLD_WIDTH
	var sy := size.y / GameData.WORLD_HEIGHT

	# 城池宝石徽点（受攻城池带红色脉冲警报）
	for c in GameState.castles:
		if not is_instance_valid(c): continue
		var p := Vector2(c.position.x * sx, c.position.y * sy)
		var col := GameData.get_faction_color(c.faction_id)
		if c.castle_hp < c.max_castle_hp * 0.95:
			var pr := 5.0 + fmod(_pulse_t * 4.0, 7.0)
			draw_arc(p, pr, 0.0, TAU, 16, Color(1.0, 0.30, 0.22, 1.0 - (pr - 5.0) / 7.0), 1.4)
		draw_rect(Rect2(p - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.07, 0.05, 0.04, 0.92))
		draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), col.lightened(0.18))
		if c == GameState.selected_castle:
			draw_rect(Rect2(p - Vector2(5.0, 5.0), Vector2(10, 10)), Color(1.0, 0.92, 0.42), false, 1.5)

	# 部队亮点
	for u in GameState.armies:
		if not is_instance_valid(u) or u.is_dead: continue
		var p := Vector2(u.position.x * sx, u.position.y * sy)
		draw_circle(p, 2.2, GameData.get_faction_color(u.faction_id).lightened(0.40))

	# 视口双线金框
	if world_map != null and is_instance_valid(world_map.camera):
		var cam := world_map.camera
		var vp := get_viewport_rect().size
		var view_w := (vp.x - WorldMap.RIGHT_PANEL_WIDTH) / cam.zoom.x
		var view_h := (vp.y - WorldMap.TOP_BAR_HEIGHT) / cam.zoom.x
		var tl := cam.position - Vector2(view_w * 0.5, view_h * 0.5)
		draw_rect(Rect2(tl.x * sx, tl.y * sy, view_w * sx, view_h * sy), Color(0.08, 0.05, 0.03, 0.7), false, 2.6)
		draw_rect(Rect2(tl.x * sx, tl.y * sy, view_w * sx, view_h * sy), Color(1.0, 0.90, 0.46, 0.96), false, 1.4)

	# 雕花青铜双框
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.84, 0.70, 0.36, 0.96), false, 2.0)
	draw_rect(Rect2(Vector2(3, 3), size - Vector2(6, 6)), Color(0.42, 0.34, 0.18, 0.65), false, 1.0)
