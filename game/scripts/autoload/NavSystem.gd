extends Node
## 分层陆/水 A* 寻路与通行网格引擎（读取仓库内置 game/data/nav_grid.zlib 与 nav_meta.json）
## 单元格含义：0=陆地, 1=深水江河, 2=不可通行山脉/城墙, 3=城门(由动态城门开关控制), 4=渡口/浅滩

const CELL_LAND := 0
const CELL_WATER := 1
const CELL_WALL := 2
const CELL_GATE := 3
const CELL_FORD := 4

var cols: int = 336
var rows: int = 536
var cell_size: float = 20.0
var grid: PackedByteArray = PackedByteArray()
var gates_meta: Array = []

# 动态城门映射：Vector2i(gx, gy) -> GateEntity
var gate_entities_by_cell: Dictionary = {}


func _ready() -> void:
	load_nav_data()


func load_nav_data() -> void:
	var meta_path := "res://data/nav_meta.json"
	var bin_path := "res://data/nav_grid.zlib"
	if not FileAccess.file_exists(meta_path) or not FileAccess.file_exists(bin_path):
		push_error("NavSystem: missing nav_meta.json or nav_grid.zlib")
		return
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if meta is Dictionary:
		cols = int(meta.get("cols", 336))
		rows = int(meta.get("rows", 536))
		cell_size = float(meta.get("cell_size", 20.0))
		gates_meta = meta.get("gates", [])

	var compressed := FileAccess.get_file_as_bytes(bin_path)
	grid = compressed.decompress(cols * rows, FileAccess.COMPRESSION_DEFLATE)
	if grid.size() != cols * rows:
		push_error("NavSystem: decompressed nav grid size mismatch: %d" % grid.size())


func register_gate(cell: Vector2i, gate_node: Node2D) -> void:
	gate_entities_by_cell[cell] = gate_node


func clear_gates() -> void:
	gate_entities_by_cell.clear()


func world_to_cell(wpos: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(wpos.x / cell_size), 0, cols - 1),
		clampi(int(wpos.y / cell_size), 0, rows - 1)
	)


func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(float(cell.x) * cell_size + cell_size * 0.5, float(cell.y) * cell_size + cell_size * 0.5)


func get_cell_type(x: int, y: int) -> int:
	if x < 0 or x >= cols or y < 0 or y >= rows or grid.is_empty():
		return CELL_WALL
	return grid[y * cols + x]


func is_world_water(wpos: Vector2) -> bool:
	var c := world_to_cell(wpos)
	var t := get_cell_type(c.x, c.y)
	return t == CELL_WATER or t == CELL_FORD


func get_blocking_enemy_gate_at(cell: Vector2i, mover_faction: int) -> Node2D:
	if not gate_entities_by_cell.has(cell):
		return null
	var gate: Node2D = gate_entities_by_cell[cell]
	if is_instance_valid(gate) and not gate.is_breached() and GameState.are_hostile(mover_faction, gate.get_faction_id()):
		return gate
	return null


func _cell_cost(x: int, y: int, mover_faction: int, is_navy: bool, allow_enemy_gate_goal: bool) -> float:
	var t := get_cell_type(x, y)
	match t:
		CELL_LAND:
			return 1.0
		CELL_FORD:
			return 1.4 if is_navy else 2.2
		CELL_WATER:
			return 0.85 if is_navy else 2.8  # 陆军需换船渡河，代价略高，优先走陆路或最短渡口
		CELL_WALL:
			return -1.0
		CELL_GATE:
			var g := get_blocking_enemy_gate_at(Vector2i(x, y), mover_faction)
			if g == null:
				return 1.0
			return 18.0 if allow_enemy_gate_goal else -1.0
	return -1.0


func find_path(from_world: Vector2, to_world: Vector2, mover_faction: int, is_navy: bool = false, allow_enemy_gate: bool = true) -> PackedVector2Array:
	var result := PackedVector2Array()
	if grid.is_empty():
		result.append(to_world)
		return result

	var start := world_to_cell(from_world)
	var goal := world_to_cell(to_world)

	# 如果终点正好落在墙上，找最近可通行邻格
	if get_cell_type(goal.x, goal.y) == CELL_WALL:
		goal = _find_nearest_open_cell(goal)

	if start == goal:
		result.append(to_world)
		return result

	# A*（使用轻量二叉堆与字典，单次跨半图搜索在 < 2ms 内完成，限步 3200 防止极端卡顿）
	var open_heap: Array = []  # Array of [f_score, idx]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {}
	var closed: Dictionary = {}

	var s_idx := start.y * cols + start.x
	var g_idx := goal.y * cols + goal.x
	g_score[s_idx] = 0.0
	_heap_push(open_heap, _heuristic(start, goal), s_idx)

	var best_idx := s_idx
	var best_h := _heuristic(start, goal)
	var dirs := [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]
	var dir_costs := [1.0, 1.0, 1.0, 1.0, 1.414, 1.414, 1.414, 1.414]

	var expanded := 0
	const MAX_EXPAND := 3000

	while not open_heap.is_empty() and expanded < MAX_EXPAND:
		var cur_item: Array = _heap_pop(open_heap)
		var cur_idx: int = int(cur_item[1])
		if closed.has(cur_idx):
			continue
		closed[cur_idx] = true
		expanded += 1

		if cur_idx == g_idx:
			best_idx = cur_idx
			break

		var cx := cur_idx % cols
		var cy := cur_idx / cols
		var h_cur := _heuristic(Vector2i(cx, cy), goal)
		if h_cur < best_h:
			best_h = h_cur
			best_idx = cur_idx

		var cur_g: float = float(g_score[cur_idx])

		for i in range(8):
			var d: Vector2i = dirs[i]
			var nx := cx + d.x
			var ny := cy + d.y
			if nx < 0 or nx >= cols or ny < 0 or ny >= rows:
				continue
			var n_idx := ny * cols + nx
			if closed.has(n_idx):
				continue
			var c_mult := _cell_cost(nx, ny, mover_faction, is_navy, allow_enemy_gate)
			if c_mult < 0.0:
				continue
			# 对角线移动防止擦墙角穿过
			if i >= 4:
				if get_cell_type(cx + d.x, cy) == CELL_WALL or get_cell_type(cx, cy + d.y) == CELL_WALL:
					continue
			var tentative_g: float = cur_g + float(dir_costs[i]) * c_mult
			if not g_score.has(n_idx) or tentative_g < float(g_score[n_idx]):
				came_from[n_idx] = cur_idx
				g_score[n_idx] = tentative_g
				var f: float = tentative_g + _heuristic(Vector2i(nx, ny), goal) * 1.15
				_heap_push(open_heap, f, n_idx)

	# 回溯路径并做共线抽稀平滑
	var rev_cells: Array[Vector2i] = []
	var walk := best_idx
	while walk != s_idx and came_from.has(walk):
		rev_cells.append(Vector2i(walk % cols, walk / cols))
		walk = int(came_from[walk])
	rev_cells.reverse()

	if rev_cells.is_empty():
		result.append(to_world)
		return result

	var last_dir := Vector2i.ZERO
	for i in range(rev_cells.size()):
		var c := rev_cells[i]
		if i == rev_cells.size() - 1:
			result.append(to_world if best_idx == g_idx else cell_to_world(c))
		else:
			var next_c := rev_cells[i + 1]
			var step_d := next_c - c
			if step_d != last_dir or get_cell_type(c.x, c.y) == CELL_GATE:
				result.append(cell_to_world(c))
				last_dir = step_d
	return result


func _find_nearest_open_cell(origin: Vector2i) -> Vector2i:
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var nx := origin.x + dx
				var ny := origin.y + dy
				if get_cell_type(nx, ny) != CELL_WALL:
					return Vector2i(nx, ny)
	return origin


func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx := absf(float(a.x - b.x))
	var dy := absf(float(a.y - b.y))
	return maxf(dx, dy) + 0.414 * minf(dx, dy)


func _heap_push(heap: Array, f: float, idx: int) -> void:
	heap.append([f, idx])
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if float(heap[p][0]) <= float(heap[i][0]):
			break
		var tmp = heap[p]
		heap[p] = heap[i]
		heap[i] = tmp
		i = p


func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		var n := heap.size()
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var sm := i
			if l < n and float(heap[l][0]) < float(heap[sm][0]): sm = l
			if r < n and float(heap[r][0]) < float(heap[sm][0]): sm = r
			if sm == i: break
			var tmp = heap[i]
			heap[i] = heap[sm]
			heap[sm] = tmp
			i = sm
	return top
