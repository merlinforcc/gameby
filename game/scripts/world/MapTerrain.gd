extends Node2D
class_name MapTerrain
## AAA 九州水墨厚涂 GPU 地形与自然地物引擎（彻底告别 2000 年低清像素图块）：
## - 单全图 GPU Shader 实时混合 4 大生态手绘无缝贴图 + 官道路网 + 山体坡光 + 流动江河水波 + 飘动云影
## - 空间分块按需渲染 980+ 手绘国风山峰群、古松/翠竹/秋枫/雪松树丛与江边渡口望楼，稳定 60 FPS

const AAA_TERRAIN_SHADER := preload("res://assets/shaders/aaa_terrain.gdshader")
const PROP_BLEND_SHADER := preload("res://assets/shaders/prop_blend.gdshader")
const CELL_SIZE := 1024.0

var _terrain_rect: ColorRect
var _props_root: Node2D
var _prop_mat: ShaderMaterial = null
var _prop_tex: Dictionary = {}
var _prop_buckets: Dictionary = {}  # Vector2i -> Array[Dictionary]
var _loaded_buckets: Dictionary = {}  # Vector2i -> Node2D


func _ready() -> void:
	z_index = 0
	_build_gpu_terrain()
	_load_prop_textures()
	_load_world_props()


func _build_gpu_terrain() -> void:
	_terrain_rect = ColorRect.new()
	_terrain_rect.position = Vector2.ZERO
	_terrain_rect.size = Vector2(GameData.WORLD_WIDTH, GameData.WORLD_HEIGHT)
	_terrain_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = AAA_TERRAIN_SHADER
	mat.set_shader_parameter("world_size", Vector2(GameData.WORLD_WIDTH, GameData.WORLD_HEIGHT))
	if ResourceLoader.exists("res://assets/hd/terrain/world_biome.png"):
		mat.set_shader_parameter("biome_map", load("res://assets/hd/terrain/world_biome.png"))
	if ResourceLoader.exists("res://assets/hd/terrain/world_hydro.png"):
		mat.set_shader_parameter("hydro_map", load("res://assets/hd/terrain/world_hydro.png"))
	if ResourceLoader.exists("res://assets/hd/terrain/tex_plains.png"):
		mat.set_shader_parameter("tex_plains", load("res://assets/hd/terrain/tex_plains.png"))
	if ResourceLoader.exists("res://assets/hd/terrain/tex_loess.png"):
		mat.set_shader_parameter("tex_loess", load("res://assets/hd/terrain/tex_loess.png"))
	if ResourceLoader.exists("res://assets/hd/terrain/tex_snow.png"):
		mat.set_shader_parameter("tex_snow", load("res://assets/hd/terrain/tex_snow.png"))
	if ResourceLoader.exists("res://assets/hd/terrain/tex_jiangnan.png"):
		mat.set_shader_parameter("tex_jiangnan", load("res://assets/hd/terrain/tex_jiangnan.png"))
	_terrain_rect.material = mat
	add_child(_terrain_rect)

	_props_root = Node2D.new()
	_props_root.z_index = 4
	add_child(_props_root)
	_prop_mat = ShaderMaterial.new()
	_prop_mat.shader = PROP_BLEND_SHADER


func _load_prop_textures() -> void:
	var keys := ["mtn_north", "mtn_karst", "mtn_loess", "mtn_snow", "tree_pine", "tree_bamboo", "tree_autumn", "tree_snow", "dock_tower"]
	for k in keys:
		var path := "res://assets/hd/props/%s.png" % k
		if ResourceLoader.exists(path):
			_prop_tex[k] = load(path)


func _load_world_props() -> void:
	var path := "res://data/world_props.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Array):
		return
	for item in parsed:
		var x := float(item.get("x", 0.0))
		var y := float(item.get("y", 0.0))
		var key := Vector2i(int(floor(x / CELL_SIZE)), int(floor(y / CELL_SIZE)))
		if not _prop_buckets.has(key):
			_prop_buckets[key] = []
		(_prop_buckets[key] as Array).append(item)


func update_visible_chunks(cam_pos: Vector2, cam_zoom: float, viewport_size: Vector2) -> void:
	var half := (viewport_size * 0.5) / maxf(0.25, cam_zoom) + Vector2(680.0, 680.0)
	var min_x := int(floor((cam_pos.x - half.x) / CELL_SIZE))
	var max_x := int(floor((cam_pos.x + half.x) / CELL_SIZE))
	var min_y := int(floor((cam_pos.y - half.y) / CELL_SIZE))
	var max_y := int(floor((cam_pos.y + half.y) / CELL_SIZE))

	var needed: Dictionary = {}
	for by in range(min_y, max_y + 1):
		for bx in range(min_x, max_x + 1):
			var bkey := Vector2i(bx, by)
			needed[bkey] = true
			if _prop_buckets.has(bkey) and not _loaded_buckets.has(bkey):
				_spawn_bucket(bkey)

	for bkey in _loaded_buckets.keys().duplicate():
		if not needed.has(bkey):
			var n: Node2D = _loaded_buckets[bkey]
			if is_instance_valid(n):
				n.queue_free()
			_loaded_buckets.erase(bkey)


func _spawn_bucket(bkey: Vector2i) -> void:
	var holder := Node2D.new()
	holder.y_sort_enabled = true
	_props_root.add_child(holder)
	_loaded_buckets[bkey] = holder

	var items: Array = _prop_buckets.get(bkey, [])
	for it in items:
		var v: String = str(it.get("v", "tree_pine"))
		if not _prop_tex.has(v):
			continue
		var tex: Texture2D = _prop_tex[v]
		var sc: float = float(it.get("s", 0.8))
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sp.position = Vector2(float(it["x"]), float(it["y"]))
		var base_s := 0.72 if str(it.get("k", "")) == "mtn" else (0.52 if str(it.get("k", "")) == "dock" else 0.56)
		sp.scale = Vector2(base_s * sc, base_s * sc)
		sp.flip_h = (int(it.get("f", 0)) == 1)
		sp.offset = Vector2(0, -tex.get_height() * 0.28)
		sp.modulate = Color(0.96, 0.95, 0.91, 0.98)
		if str(it.get("k", "")) == "mtn" or str(it.get("k", "")) == "tree":
			sp.material = _prop_mat
		holder.add_child(sp)
