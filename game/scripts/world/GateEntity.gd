extends Node2D
class_name GateEntity
## 独立城门实体（手绘城池无缝融合版）：
## - 完整注册宽城门通道内全部 CELL_GATE 导航格，敌军破门前绝不穿门
## - 完好态完全保留手绘城池原画的精美门楼，仅于城门楼顶飘扬阵营小旗
## - 受损态叠加焦痕裂纹与青铜血条；攻破态显现门洞焦黑缺口、碎木瓦砾与余烟

var gate_id: int = 0
var dir_label: String = "SW"
var nav_cell: Vector2i = Vector2i.ZERO
var nav_cells: Array[Vector2i] = []
var owner_castle: CastleEntity = null

var max_hp: float = 180.0
var hp: float = 180.0
var _hit_flash: float = 0.0
var _repair_fx: float = 0.0
var _wave_t: float = 0.0

const INTERACT_RADIUS := 44.0


func setup(meta: Dictionary, castle: CastleEntity) -> void:
	gate_id = int(meta.get("id", 0))
	dir_label = str(meta.get("dir", "SW"))
	nav_cell = Vector2i(int(meta.get("nav_x", 0)), int(meta.get("nav_y", 0)))
	position = Vector2(float(meta.get("world_x", 0.0)), float(meta.get("world_y", 0.0)))
	owner_castle = castle
	max_hp = maxf(160.0, castle.max_gate_hp)
	hp = max_hp
	z_index = 14
	_wave_t = float(gate_id) * 0.7

	nav_cells.clear()
	var raw_cells: Array = meta.get("cells", [])
	for item in raw_cells:
		if item is Array and item.size() >= 2:
			var c := Vector2i(int(item[0]), int(item[1]))
			nav_cells.append(c)
			NavSystem.register_gate(c, self)
	if nav_cells.is_empty():
		nav_cells.append(nav_cell)
		NavSystem.register_gate(nav_cell, self)
	queue_redraw()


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
	queue_redraw()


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
	queue_redraw()
	return true


func _refresh_visual() -> void:
	queue_redraw()


func _dir_cn() -> String:
	match dir_label:
		"NW": return "西北"
		"NE": return "東北"
		"SW": return "西南"
		"SE": return "東南"
		"N": return "北"
		"S": return "南"
		"W": return "西"
		"E": return "東"
	return ""


func _process(delta: float) -> void:
	var need_redraw := false
	_wave_t += delta * 3.2
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 4.5)
		need_redraw = true
	if _repair_fx > 0.0:
		_repair_fx = maxf(0.0, _repair_fx - delta * 2.5)
		need_redraw = true
	if hp < max_hp or need_redraw:
		queue_redraw()


func contains_world_point(wpos: Vector2) -> bool:
	return position.distance_to(wpos) <= INTERACT_RADIUS


func _draw() -> void:
	var fcol := GameData.get_faction_color(get_faction_id())
	var ratio := hp / maxf(1.0, max_hp)

	if ratio <= 0.0:
		# 攻破态：焦黑洞开的门洞缺口 + 散落焦木碎石 + 淡淡余烟
		draw_circle(Vector2(0, -4), 22.0, Color(0.07, 0.05, 0.04, 0.86))
		draw_circle(Vector2(0, -4), 15.0, Color(0.14, 0.09, 0.06, 0.72))
		draw_line(Vector2(-18, 4), Vector2(-6, 12), Color(0.24, 0.14, 0.07, 0.95), 4.0)
		draw_line(Vector2(8, 8), Vector2(20, 2), Color(0.22, 0.13, 0.07, 0.95), 3.5)
		var sm := sin(_wave_t) * 4.0
		draw_circle(Vector2(sm, -22), 9.0, Color(0.18, 0.16, 0.15, 0.30))
		draw_circle(Vector2(-sm * 0.6, -34), 12.0, Color(0.22, 0.20, 0.19, 0.18))
	elif ratio < 0.55:
		# 破损态：焦黑裂纹与火星
		draw_circle(Vector2(0, -6), 18.0, Color(0.12, 0.07, 0.04, 0.52))
		draw_line(Vector2(-10, -16), Vector2(6, 4), Color(0.08, 0.05, 0.03, 0.9), 2.5)
		draw_line(Vector2(8, -14), Vector2(-6, 6), Color(0.95, 0.42, 0.12, 0.65), 1.8)
	else:
		# 完好态：完整露出手绘精美门楼，仅于门楼檐角插一小面势力战旗
		var fy := -76.0 if (dir_label == "NW" or dir_label == "NE") else -70.0
		var fx := 16.0 if (dir_label == "NE" or dir_label == "SE") else -16.0
		var wv := sin(_wave_t) * 1.8
		draw_line(Vector2(fx, fy + 16), Vector2(fx, fy), Color(0.22, 0.14, 0.07), 1.8)
		var pts := PackedVector2Array([
			Vector2(fx + 1, fy),
			Vector2(fx + 16, fy + 2 + wv),
			Vector2(fx + 13, fy + 9 + wv * 0.6),
			Vector2(fx + 1, fy + 10),
		])
		draw_colored_polygon(pts, fcol)
		draw_polyline(pts, Color(0.94, 0.82, 0.45, 0.85), 0.9)

	if _hit_flash > 0.01:
		draw_circle(Vector2(0, -6), 24.0, Color(1.0, 0.45, 0.18, _hit_flash * 0.48))

	# 仅在受损或修建时显示精致青铜血条
	if hp < max_hp:
		var bw := 44.0
		var by := -58.0
		draw_rect(Rect2(-bw * 0.5 - 1, by - 1, bw + 2, 7), Color(0.14, 0.10, 0.06, 0.92))
		draw_rect(Rect2(-bw * 0.5, by, bw * clampf(ratio, 0.0, 1.0), 5), Color(0.92, 0.68, 0.24))
		draw_rect(Rect2(-bw * 0.5 - 1, by - 1, bw + 2, 7), Color(0.76, 0.62, 0.32, 0.92), false, 1.0)
	if _repair_fx > 0.01:
		draw_arc(Vector2.ZERO, 34.0 * (1.2 - _repair_fx * 0.4), 0.0, TAU, 24, Color(0.55, 1.0, 0.68, _repair_fx), 2.8)
