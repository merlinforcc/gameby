extends Node
class_name CursorManager
## M3 古典动态鼠标光标管理器：启动时程序绘制 6 套清晰 32x32 国风图标光标，零外部资产依赖
## 支持：default(狼毫毛笔) / attack(金柄宝剑) / siege(攻城火炬) / repair(修建木锤) / flag(集结令旗) / cast(八卦施法)

static var _textures: Dictionary = {}
static var _hotspots: Dictionary = {}
static var _current: String = ""
static var _initialized: bool = false


static func ensure_init() -> void:
	if _initialized:
		return
	_initialized = true
	_textures["default"] = _make_brush_cursor()
	_hotspots["default"] = Vector2(3, 3)
	_textures["attack"] = _make_sword_cursor()
	_hotspots["attack"] = Vector2(3, 3)
	_textures["siege"] = _make_torch_cursor()
	_hotspots["siege"] = Vector2(10, 6)
	_textures["repair"] = _make_hammer_cursor()
	_hotspots["repair"] = Vector2(8, 8)
	_textures["flag"] = _make_flag_cursor()
	_hotspots["flag"] = Vector2(6, 26)
	_textures["cast"] = _make_bagua_cursor()
	_hotspots["cast"] = Vector2(16, 16)


static func set_cursor(kind: String) -> void:
	ensure_init()
	if not _textures.has(kind):
		kind = "default"
	if _current == kind:
		return
	_current = kind
	if DisplayServer.get_name() == "headless":
		return
	Input.set_custom_mouse_cursor(_textures[kind], Input.CURSOR_ARROW, _hotspots[kind])


static func _new_img() -> Image:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


static func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and x < 32 and y >= 0 and y < 32:
		img.set_pixel(x, y, col)


static func _disc(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r:
				_px(img, cx + dx, cy + dy, col)


static func _line(img: Image, x0: int, y0: int, x1: int, y1: int, col: Color, thick: int = 1) -> void:
	var steps := maxi(absi(x1 - x0), absi(y1 - y0))
	if steps == 0:
		_disc(img, x0, y0, thick, col)
		return
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var x := int(round(lerpf(float(x0), float(x1), t)))
		var y := int(round(lerpf(float(y0), float(y1), t)))
		_disc(img, x, y, thick, col)


static func _make_brush_cursor() -> ImageTexture:
	var img := _new_img()
	# 狼毫毛笔（左上笔锋，右下竹管+金箍）
	_line(img, 3, 3, 10, 10, Color(0.08, 0.06, 0.05), 2)
	_line(img, 3, 3, 8, 8, Color(0.92, 0.88, 0.78), 1)
	_line(img, 10, 10, 13, 13, Color(0.92, 0.74, 0.28), 2)
	_line(img, 13, 13, 27, 27, Color(0.28, 0.16, 0.08), 2)
	_line(img, 14, 13, 26, 25, Color(0.55, 0.34, 0.16), 1)
	return ImageTexture.create_from_image(img)


static func _make_sword_cursor() -> ImageTexture:
	var img := _new_img()
	# 金柄汉剑（红光刃锋）
	_line(img, 3, 3, 21, 21, Color(0.10, 0.06, 0.06), 3)
	_line(img, 4, 4, 20, 20, Color(0.92, 0.95, 0.98), 1)
	_line(img, 3, 3, 9, 9, Color(1.0, 0.36, 0.22), 1)
	_line(img, 15, 23, 23, 15, Color(0.96, 0.78, 0.26), 2)
	_line(img, 21, 21, 28, 28, Color(0.52, 0.18, 0.12), 2)
	_disc(img, 28, 28, 2, Color(0.98, 0.82, 0.32))
	return ImageTexture.create_from_image(img)


static func _make_torch_cursor() -> ImageTexture:
	var img := _new_img()
	# 攻城火炬
	_line(img, 11, 13, 24, 28, Color(0.32, 0.18, 0.09), 2)
	_disc(img, 10, 10, 6, Color(0.95, 0.34, 0.08))
	_disc(img, 10, 9, 4, Color(1.0, 0.72, 0.16))
	_disc(img, 10, 8, 2, Color(1.0, 0.96, 0.72))
	return ImageTexture.create_from_image(img)


static func _make_hammer_cursor() -> ImageTexture:
	var img := _new_img()
	# 工匠修建木锤
	_line(img, 12, 12, 27, 27, Color(0.42, 0.24, 0.10), 2)
	_line(img, 5, 13, 15, 5, Color(0.16, 0.14, 0.12), 4)
	_line(img, 6, 12, 14, 6, Color(0.76, 0.74, 0.70), 2)
	_line(img, 9, 9, 13, 13, Color(0.92, 0.76, 0.32), 1)
	return ImageTexture.create_from_image(img)


static func _make_flag_cursor() -> ImageTexture:
	var img := _new_img()
	# 朱砂令旗
	_line(img, 7, 5, 7, 28, Color(0.30, 0.18, 0.08), 1)
	_disc(img, 7, 4, 2, Color(0.96, 0.80, 0.28))
	for y in range(6, 18):
		var w := 17 - int((y - 6) * 0.4)
		for x in range(8, 8 + w):
			_px(img, x, y, Color(0.86, 0.20, 0.16) if (y > 7 and y < 16) else Color(0.96, 0.80, 0.32))
	return ImageTexture.create_from_image(img)


static func _make_bagua_cursor() -> ImageTexture:
	var img := _new_img()
	# 金墨八卦施法阵
	for a in range(0, 360, 6):
		var rad := deg_to_rad(float(a))
		var x := int(round(16.0 + cos(rad) * 12.0))
		var y := int(round(16.0 + sin(rad) * 12.0))
		_disc(img, x, y, 1, Color(0.98, 0.82, 0.30))
	_disc(img, 16, 16, 4, Color(0.14, 0.10, 0.08))
	_disc(img, 16, 16, 2, Color(1.0, 0.90, 0.45))
	_line(img, 16, 2, 16, 8, Color(0.98, 0.82, 0.30), 1)
	_line(img, 16, 24, 16, 30, Color(0.98, 0.82, 0.30), 1)
	_line(img, 2, 16, 8, 16, Color(0.98, 0.82, 0.30), 1)
	_line(img, 24, 16, 30, 16, Color(0.98, 0.82, 0.30), 1)
	return ImageTexture.create_from_image(img)
