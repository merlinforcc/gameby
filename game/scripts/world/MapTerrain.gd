extends Node2D
## 国风水墨山川大地图流式区块渲染器：挂载 ink_map_grade.gdshader 实现宣纸青绿水墨与浮云质感

const INK_SHADER := preload("res://assets/shaders/ink_map_grade.gdshader")

var _loaded_chunks: Dictionary = {}  # Vector2i -> Sprite2D
var _chunk_size: int = 512
var _chunks_x: int = 14
var _chunks_y: int = 21
var _last_center_chunk: Vector2i = Vector2i(-999, -999)


func _ready() -> void:
	z_index = -100
	_chunk_size = int(GameData.map_meta.get("chunk_size", 512))
	_chunks_x = int(GameData.map_meta.get("chunks_x", 14))
	_chunks_y = int(GameData.map_meta.get("chunks_y", 21))


func update_visible_chunks(cam_pos: Vector2, cam_zoom: float, viewport_size: Vector2) -> void:
	var half_w := (viewport_size.x / maxf(0.25, cam_zoom)) * 0.68
	var half_h := (viewport_size.y / maxf(0.25, cam_zoom)) * 0.68
	var cx0 := clampi(int(floorf((cam_pos.x - half_w) / float(_chunk_size))), 0, _chunks_x - 1)
	var cx1 := clampi(int(floorf((cam_pos.x + half_w) / float(_chunk_size))), 0, _chunks_x - 1)
	var cy0 := clampi(int(floorf((cam_pos.y - half_h) / float(_chunk_size))), 0, _chunks_y - 1)
	var cy1 := clampi(int(floorf((cam_pos.y + half_h) / float(_chunk_size))), 0, _chunks_y - 1)

	var center_key := Vector2i(int(cam_pos.x) / _chunk_size, int(cam_pos.y) / _chunk_size)
	if center_key == _last_center_chunk and not _loaded_chunks.is_empty():
		return
	_last_center_chunk = center_key

	var needed: Dictionary = {}
	for cy in range(cy0, cy1 + 1):
		for cx in range(cx0, cx1 + 1):
			var k := Vector2i(cx, cy)
			needed[k] = true
			if not _loaded_chunks.has(k):
				_load_chunk(k)

	for k in _loaded_chunks.keys():
		if not needed.has(k):
			var sp: Sprite2D = _loaded_chunks[k]
			if is_instance_valid(sp):
				sp.queue_free()
			_loaded_chunks.erase(k)


func _load_chunk(k: Vector2i) -> void:
	var path := "res://assets/sgby/map_chunks/c_%02d_%02d.png" % [k.x, k.y]
	if not ResourceLoader.exists(path):
		return
	var sp := Sprite2D.new()
	sp.centered = false
	sp.texture = load(path)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.position = Vector2(float(k.x * _chunk_size), float(k.y * _chunk_size))
	var mat := ShaderMaterial.new()
	mat.shader = INK_SHADER
	mat.set_shader_parameter("world_offset", sp.position)
	sp.material = mat
	add_child(sp)
	_loaded_chunks[k] = sp
