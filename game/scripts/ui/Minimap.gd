extends Control
class_name Minimap
## 16:9 现代高清国风水墨卫星小地图（带青铜框、宣纸水墨调色、势力点与视口金框）

var world_map: WorldMap = null
var show_terrain: bool = true
var _dragging: bool = false
var _bg_tex: Texture2D = null


func _ready() -> void:
	if ResourceLoader.exists("res://assets/sgby/minimap_base.png"):
		_bg_tex = load("res://assets/sgby/minimap_base.png")


func _process(_delta: float) -> void:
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
		draw_texture_rect(_bg_tex, Rect2(Vector2.ZERO, size), false, Color(0.96, 0.94, 0.86, 1.0))
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.09, 0.07, 1.0))

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.76, 0.62, 0.32, 0.95), false, 2.0)

	var sx := size.x / GameData.WORLD_WIDTH
	var sy := size.y / GameData.WORLD_HEIGHT

	for c in GameState.castles:
		if not is_instance_valid(c): continue
		var p := Vector2(c.position.x * sx, c.position.y * sy)
		var col := GameData.get_faction_color(c.faction_id)
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(0.06, 0.05, 0.04, 0.9))
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), col)
		if c == GameState.selected_castle:
			draw_rect(Rect2(p - Vector2(4.5, 4.5), Vector2(9, 9)), Color(1.0, 0.90, 0.38), false, 1.4)

	for u in GameState.armies:
		if not is_instance_valid(u) or u.is_dead: continue
		var p := Vector2(u.position.x * sx, u.position.y * sy)
		draw_circle(p, 2.0, GameData.get_faction_color(u.faction_id).lightened(0.35))

	if world_map != null and is_instance_valid(world_map.camera):
		var cam := world_map.camera
		var vp := get_viewport_rect().size
		var view_w := (vp.x - WorldMap.RIGHT_PANEL_WIDTH) / cam.zoom.x
		var view_h := (vp.y - WorldMap.TOP_BAR_HEIGHT) / cam.zoom.x
		var tl := cam.position - Vector2(view_w * 0.5, view_h * 0.5)
		draw_rect(Rect2(tl.x * sx, tl.y * sy, view_w * sx, view_h * sy), Color(0.98, 0.90, 0.52, 0.95), false, 1.4)
