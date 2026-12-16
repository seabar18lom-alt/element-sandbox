extends Node2D
## 강체 세계 (alpha.2 — 재질·입자 충돌·부력).
##
## - 상자·원(공)·바닥 정적 플랫폼·집기
## - 재질 7종(나무/철/구리/알루미늄/돌/고무/얼음): 밀도·색·마찰·부력이 재질을 따른다
## - 입자 ↔ 강체: 강체가 차지한 칸을 격자 solid 마스크로 표시해 입자가 통과하지 못한다
## - 부력: 물/기름/산성액에 잠긴 비율만큼 위로 뜨는 힘(나무·고무·얼음은 뜨고, 철·구리·알루미늄·돌은 가라앉음)
## - 재질 반응: 나무 강체는 불에 타 소멸(불·재 입자), 얼음 강체는 열에 녹아 물, 산성액은 나무·금속을 부식
##
## 좌표 약속: 격자 1칸 = 1 물리 단위 = 1 cm, 중력 980칸/s² (프로젝트 설정).

const Medium = preload("res://scripts/sim/medium.gd")
const EnergyCalc = preload("res://scripts/sim/energy_calc.gd")
const Materials = preload("res://scripts/sim/materials.gd")

const WORLD_W := 160.0
const WORLD_H := 120.0
const GROUND_TOP := 115.0
const GROUND_THICKNESS := 6.0
const REFERENCE_Y := 115.0
const GRAVITY := 980.0
## 부력 기준 유체(물) 밀도. 격자/강체 공통 근사 단위.
const WATER_DENSITY := 1.0
## 손으로 그린 '속이 빈 배' 판정 기준 (alpha.6).
## 공기실이 이보다 작거나 선체에 비해 너무 작은 덩어리는 꽉 찬 덩어리로 보고 그대로 가라앉힌다.
const BOAT_MIN_CAVITY := 16
## 공기실 칸 수 ≥ 선체 칸 수 × 이 비율이어야 배로 인정(그보다 두꺼운 벽은 꽉 찬 덩어리).
const BOAT_CAVITY_RATIO := 0.35
## 공기실이 차지하는 바운딩 박스 비율 하한.
const BOAT_CAVITY_BBOX_RATIO := 0.08
## 배의 흘수(잠긴 비율) 목표. 질량 상한 = 목표 × (선체+공기실) 배수량.
const FLOAT_LOAD_MIN := 0.55
const FLOAT_LOAD_MAX := 0.86
## 침수 판정: 뱃전이 수면보다 이만큼(칸) 더 깊게 잠겨야 '물이 넘친다'로 본다.
const FLOOD_MARGIN_CELLS := 1.0
## 이 시간(초) 이상 연속으로 깊게 잠겨야 침수가 시작된다(출렁임 방어).
const FLOOD_DELAY := 0.5
## 위로 빠르게 솟아오르는 중(px/s)에는 물이 배 밖으로 흘러나가는 것으로 보고 침수 시간을 되돌린다.
## 물에 떨어진 배가 깊이 잠겼다가 튀어오르는 동안 침수되지 않게 한다.
const FLOOD_RISE_SPEED := 25.0
## 공기실이 완전히 차는 데 걸리는 시간(초). 한 번에 차지 않고 서서히 찬다.
const FLOOD_FILL_SECONDS := 1.2
## 실제 격자에서 공기실 안쪽 칸이 이 비율 이상 액체로 차면 '가득 참'으로 보고 쓸어 담은 물까지 침수로 센다(alpha.7).
const FLOOD_ALL_RATIO := 0.65
## '가득 참'으로 보려면 위에서 들어온 물(쓸어 담은 물이 아닌 것)이 공기실 안쪽의 이 비율 이상이어야 한다.
const FLOOD_ALL_MIN_RATIO := 0.20

## 그리기 방식으로 만든 구조물(blob)에 쓸 수 있는 재질 → 강체 재질(대표) 대응.
const BLOB_RIGID_MAP := {
	4: WOOD, 9: IRON, 8: COPPER, 10: ALUMINUM, 3: STONE, 12: ICE, 11: STONE,
}

# 강체 재질
const WOOD := 0
const IRON := 1
const COPPER := 2
const ALUMINUM := 3
const STONE := 4
const RUBBER := 5
const ICE := 6
const MAT_COUNT := 7

const MAT_NAMES := ["나무", "철", "구리", "알루미늄", "돌", "고무", "얼음"]
const MAT_DENSITY := [0.6, 7.8, 8.9, 2.7, 2.5, 0.70, 0.80]
const MAT_COLORS := [
	Color(0.66, 0.46, 0.24), # 나무
	Color(0.46, 0.50, 0.56), # 철
	Color(0.82, 0.46, 0.26), # 구리
	Color(0.76, 0.79, 0.84), # 알루미늄
	Color(0.50, 0.52, 0.58), # 돌
	Color(0.34, 0.36, 0.40), # 고무
	Color(0.62, 0.86, 0.97), # 얼음
]
const MAT_FRICTION := [0.7, 0.5, 0.5, 0.45, 0.8, 0.95, 0.12]
const MAT_BOUNCE := [0.10, 0.25, 0.25, 0.30, 0.05, 0.72, 0.05]
const MAT_FLAMMABLE := [true, false, false, false, false, false, false]
const MAT_CORRODIBLE := [true, true, true, true, false, false, false]

var medium_level: int = Medium.Level.NORMAL
var grid: RefCounted = null
var _dynamic: Array[RigidBody2D] = []
var _platforms: Array[StaticBody2D] = []
var _static_rects: Array = []
var _ground_entry: Dictionary = {}
var _ground: StaticBody2D
var _walls: StaticBody2D
var _mat: PhysicsMaterial
var _phys_frame := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	ensure_world()
	_rng.seed = 0x51A9D3
	set_physics_process(true)


func ensure_world() -> void:
	if _ground != null and is_instance_valid(_ground):
		return
	_mat = PhysicsMaterial.new()
	_mat.friction = 0.6
	_mat.bounce = 0.05

	_ground = StaticBody2D.new()
	_ground.name = "Ground"
	_ground.physics_material_override = _mat
	var g_rect := Rect2(-3.0, GROUND_TOP, WORLD_W + 6.0, GROUND_THICKNESS)
	var g_shape := RectangleShape2D.new()
	g_shape.size = g_rect.size
	var g_col := CollisionShape2D.new()
	g_col.shape = g_shape
	g_col.position = g_rect.position + g_rect.size * 0.5
	_ground.add_child(g_col)
	add_child(_ground)
	_ground_entry = {"rect": g_rect, "color": Color(0.27, 0.30, 0.38), "kind": "ground", "material": STONE}
	_static_rects.append(_ground_entry)

	# 좌우 벽 (물체가 화면 밖으로 굴러 나가지 않게)
	_walls = StaticBody2D.new()
	_walls.name = "Walls"
	_walls.physics_material_override = _mat
	var wall_h := 160.0
	for wx in [-3.0, WORLD_W]:
		var w_shape := RectangleShape2D.new()
		w_shape.size = Vector2(3.0, wall_h)
		var w_col := CollisionShape2D.new()
		w_col.shape = w_shape
		w_col.position = Vector2(wx + 1.5, wall_h * 0.5)
		_walls.add_child(w_col)
	add_child(_walls)


func set_grid(g: RefCounted) -> void:
	grid = g


func set_medium(level: int) -> void:
	medium_level = clampi(level, 0, 3)
	for b in _dynamic:
		if is_instance_valid(b):
			_apply_damp(b, 0.0)


func _apply_damp(b: RigidBody2D, submerged: float) -> void:
	var info: Dictionary = b.get_meta("info")
	var df: float = info.drag_factor
	b.linear_damp = Medium.LINEAR_DAMP[medium_level] * df + submerged * 9.0
	b.angular_damp = Medium.ANGULAR_DAMP[medium_level] * df + submerged * 9.0


func _configure_dynamic(b: RigidBody2D) -> void:
	b.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	b.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	b.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	b.physics_material_override = _mat


func _body_material_override(b: RigidBody2D) -> PhysicsMaterial:
	var info: Dictionary = b.get_meta("info")
	var m := int(info.get("material", WOOD))
	var pm := PhysicsMaterial.new()
	pm.friction = MAT_FRICTION[m]
	pm.bounce = MAT_BOUNCE[m]
	return pm


func spawn_box(pos: Vector2, size: Vector2 = Vector2(12.0, 8.0), material: int = WOOD) -> RigidBody2D:
	ensure_world()
	material = clampi(material, 0, MAT_COUNT - 1)
	var body := RigidBody2D.new()
	body.position = pos
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var area := size.x * size.y
	var mass: float = float(MAT_DENSITY[material]) * 0.001 * area
	var inertia: float = mass * (size.x * size.x + size.y * size.y) / 12.0
	body.mass = mass
	body.inertia = inertia
	_configure_dynamic(body)
	body.physics_material_override = _body_material_override_flat(material)
	body.set_meta("info", {
		"kind": "box", "label": "상자", "shape": "rect", "size": size,
		"radius": maxf(size.x, size.y) * 0.5, "half_height": size.y * 0.5,
		"mass": mass, "inertia_cells": inertia, "drag_factor": 1.0,
		"color": MAT_COLORS[material], "material": material, "variant": "",
		"burn_timer": 0, "corrode_timer": 0, "submerged": 0.0,
	})
	add_child(body)
	_apply_damp(body, 0.0)
	_dynamic.append(body)
	return body


func spawn_ball(pos: Vector2, variant: String = "ball", material: int = -1) -> RigidBody2D:
	ensure_world()
	var radius := 5.0
	var drag := 1.0
	var label := "공"
	var kind := "ball"
	var detail := "ball"
	match variant:
		"feather":
			drag = 8.0
			label = "깃털"
			kind = "feather"
			detail = "feather"
		"iron":
			drag = 0.05
			label = "쇠공"
			kind = "iron"
			detail = "iron"
	if material < 0:
		material = IRON if variant == "iron" else ALUMINUM
	material = clampi(material, 0, MAT_COUNT - 1)
	var color: Color = MAT_COLORS[material]
	if variant == "feather":
		color = Color(0.95, 0.89, 0.74)
	var body := RigidBody2D.new()
	body.position = pos
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = radius
	cs.shape = shape
	body.add_child(cs)
	var area := PI * radius * radius
	var mass: float = float(MAT_DENSITY[material]) * 0.001 * area
	if variant == "feather":
		mass = 0.00012 * area
	var inertia: float = 0.5 * mass * radius * radius
	body.mass = mass
	body.inertia = inertia
	_configure_dynamic(body)
	body.physics_material_override = _body_material_override_flat(material)
	body.set_meta("info", {
		"kind": kind, "label": label, "shape": "circle", "size": Vector2.ZERO,
		"radius": radius, "half_height": radius,
		"mass": mass, "inertia_cells": inertia, "drag_factor": drag,
		"color": color, "material": material, "variant": detail,
		"burn_timer": 0, "corrode_timer": 0, "submerged": 0.0,
	})
	add_child(body)
	_apply_damp(body, 0.0)
	_dynamic.append(body)
	return body


func spawn_floor(a: Vector2, b: Vector2, material: int = STONE) -> StaticBody2D:
	ensure_world()
	material = clampi(material, 0, MAT_COUNT - 1)
	var left := minf(a.x, b.x)
	var right := maxf(a.x, b.x)
	if right - left < 6.0:
		left = a.x - 12.0
		right = a.x + 12.0
	left = clampf(left, 0.0, WORLD_W)
	right = clampf(right, 0.0, WORLD_W)
	var thick := 4.0
	var cy := clampf((a.y + b.y) * 0.5, 10.0, GROUND_TOP - 2.0)
	var rect := Rect2(left, cy - thick * 0.5, right - left, thick)
	var sb := StaticBody2D.new()
	sb.position = Vector2.ZERO
	sb.physics_material_override = _mat
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = rect.size
	cs.shape = sh
	cs.position = rect.position + rect.size * 0.5
	sb.add_child(cs)
	add_child(sb)
	_platforms.append(sb)
	_static_rects.append({"rect": rect, "color": MAT_COLORS[material], "kind": "platform", "node": sb, "material": material})
	return sb


## 그리기 방식(중력 물체)으로 그린 픽셀 덩어리를 동적 강체로 만든다.
## cell_pixels: [[cx, cy, material], ...] 격자 칸 좌표. 서로 연결된 한 덩어리여야 한다.
## 구조물의 모양(행별 좌우 끝 사이)을 배수 단면(선체+공기실)으로 기억해 모양 기반 부력을 계산한다.
func spawn_blob_cells(cell_pixels: Array, cell_size_override: float = -1.0, rot: float = 0.0) -> RigidBody2D:
	ensure_world()
	if cell_pixels.is_empty():
		return null
	var cs: float = cell_size_override
	if cs <= 0.0:
		cs = float(grid.cell_size) if grid != null else 1.0
	var min_cx := 1000000
	var max_cx := -1000000
	var min_cy := 1000000
	var max_cy := -1000000
	for p in cell_pixels:
		var cx0 := int(p[0])
		var cy0 := int(p[1])
		min_cx = mini(min_cx, cx0)
		max_cx = maxi(max_cx, cx0)
		min_cy = mini(min_cy, cy0)
		max_cy = maxi(max_cy, cy0)
	var origin_cell := Vector2i((min_cx + max_cx + 1) / 2, (min_cy + max_cy + 1) / 2)
	var area := cs * cs
	var total_m := 0.0
	var com := Vector2.ZERO
	var pixels: Array = []
	var pixel_set := {}
	var hull_map := {}
	var row_span := {}
	var mat_cells := {}
	for p in cell_pixels:
		var cx := int(p[0])
		var cy := int(p[1])
		var mat := int(p[2])
		if mat < 0 or mat >= Materials.COUNT:
			continue
		var kx := cx - origin_cell.x
		var ky := cy - origin_cell.y
		var m: float = float(Materials.DENSITY[mat]) * 0.001 * area
		if m <= 0.0:
			continue
		var lx := (float(kx) + 0.5) * cs
		var ly := (float(ky) + 0.5) * cs
		total_m += m
		com += Vector2(lx, ly) * m
		pixels.append([kx, ky, mat])
		pixel_set[Vector2i(kx, ky)] = mat
		hull_map[Vector2i(kx, ky)] = mat
		if row_span.has(ky):
			var sp: Array = row_span[ky]
			if kx < sp[0]:
				sp[0] = kx
			if kx > sp[1]:
				sp[1] = kx
		else:
			row_span[ky] = [kx, kx]
		mat_cells[mat] = int(mat_cells.get(mat, 0)) + 1
	if total_m <= 0.0 or pixels.is_empty():
		return null
	com /= total_m
	# 행별 좌우 끝 사이의 빈칸 = 배 안쪽 공기실(캐비티). 물에 잠기면 공기실이 물을 밀어내는 부피가 된다.
	for ky in row_span.keys():
		var sp2: Array = row_span[ky]
		for kx in range(int(sp2[0]), int(sp2[1]) + 1):
			var key := Vector2i(kx, ky)
			if not hull_map.has(key):
				hull_map[key] = -1
	var hull: Array = []
	var cavity_set := {}
	var rim_top_ky := 1000000
	for key in hull_map.keys():
		hull.append([key.x, key.y, int(hull_map[key])])
		if int(hull_map[key]) < 0:
			cavity_set[key] = true
		else:
			rim_top_ky = mini(rim_top_ky, key.y)
	# 실제 격자 침수 스캔에 쓸 공기실 '안쪽' 칸(alpha.7): 선체 픽셀과 8방향으로 맞닿은 경계 한 겹을 뺀다.
	# 얇은 선체가 기울었을 때 계단 모양 solid 가장자리의 물이 공기실 칸으로 오탐되는 것을 막는다.
	var inner_cavity := {}
	for key in cavity_set.keys():
		var on_edge := false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				if pixel_set.has(Vector2i(key.x + dx, key.y + dy)):
					on_edge = true
					break
			if on_edge:
				break
		if not on_edge:
			inner_cavity[key] = true
	var inertia := 0.0
	for p in pixels:
		var lx2 := (float(p[0]) + 0.5) * cs
		var ly2 := (float(p[1]) + 0.5) * cs
		var m2: float = float(Materials.DENSITY[int(p[2])]) * 0.001 * area
		var d := Vector2(lx2, ly2) - com
		inertia += m2 * (d.x * d.x + d.y * d.y + area / 6.0)
	# 속이 빈 배(캐비티 보유) 판정 + 배수량 보정 (alpha.6)
	#  - 보통·큰 붓으로 그린 두꺼운 구리·철 U자도 물에 뜨도록, 배는 '껍데기 유효 질량 상한'을 쓴다.
	#  - 꽉 찬 덩어리(캐비티 없음/극히 작음)는 상한 대상이 아니라 기존처럼 그대로 가라앉는다.
	var hull_n := 0
	for h in hull:
		if int(h[2]) >= 0:
			hull_n += 1
	var cav_n := cavity_set.size()
	var bbox_n := float((max_cx - min_cx + 1) * (max_cy - min_cy + 1))
	var is_boat: bool = cav_n >= BOAT_MIN_CAVITY \
			and float(cav_n) >= BOAT_CAVITY_RATIO * float(hull_n) \
			and float(cav_n) >= BOAT_CAVITY_BBOX_RATIO * bbox_n
	var mass_eff := total_m
	var float_load := 0.0
	var cap_mass := 0.0
	if is_boat:
		# 질량 상한 = 흘수 목표 × (선체+공기실) 최대 배수량.
		# 선체 비율이 큰(벽이 두꺼운) 배는 흘수를 조금 깊게 잡아, 침수되면 확실히 가라앉게 한다.
		var hull_frac := float(hull_n) / float(hull_n + cav_n)
		float_load = clampf(maxf(FLOAT_LOAD_MIN, hull_frac * 1.10), FLOAT_LOAD_MIN, FLOAT_LOAD_MAX)
		cap_mass = float_load * float(hull_n + cav_n) * WATER_DENSITY * 0.001 * area
		mass_eff = minf(total_m, cap_mass)
	var mass_scale: float = mass_eff / total_m if total_m > 0.0 else 1.0
	inertia *= mass_scale
	var dom_mat := Materials.WOOD
	var dom_n := -1
	for mk in mat_cells.keys():
		if int(mat_cells[mk]) > dom_n:
			dom_n = int(mat_cells[mk])
			dom_mat = int(mk)
	var dom_rigid := int(BLOB_RIGID_MAP.get(dom_mat, STONE))
	var runs := _blob_greedy_runs(pixel_set, cs)
	var body := RigidBody2D.new()
	body.position = Vector2(origin_cell.x * cs, origin_cell.y * cs)
	body.rotation = rot
	for run in runs:
		var rr: Rect2 = run[0]
		var cshape := CollisionShape2D.new()
		var shp := RectangleShape2D.new()
		shp.size = rr.size
		cshape.shape = shp
		cshape.position = rr.position + rr.size * 0.5
		body.add_child(cshape)
	body.mass = mass_eff
	body.inertia = maxf(inertia, 0.000001)
	_configure_dynamic(body)
	body.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = com
	body.physics_material_override = _body_material_override_flat(dom_rigid)
	var bw := float(max_cx - min_cx + 1) * cs
	var bh := float(max_cy - min_cy + 1) * cs
	body.set_meta("info", {
		"kind": "blob", "label": "그린 구조물", "shape": "blob",
		"size": Vector2(bw, bh), "radius": Vector2(bw, bh).length() * 0.5,
		"half_height": bh * 0.5,
		"mass": mass_eff, "inertia_cells": body.inertia, "drag_factor": 1.0,
		"mass_actual": total_m, "boat": is_boat, "float_load": float_load, "cap_mass": cap_mass,
		"hull_cells": hull_n, "cavity_cells": cav_n,
		"color": Materials.COLORS[dom_mat], "material": dom_rigid, "variant": "",
		"burn_timer": 0, "corrode_timer": 0, "submerged": 0.0, "flooded": 0,
		"cell_size": cs, "com_local": com, "pixels": pixels, "hull": hull,
		"pixel_set": pixel_set, "runs": runs, "dom_material": dom_mat, "origin_cell": origin_cell,
		"cavity_set": cavity_set, "flood_set": {}, "rim_top_ky": rim_top_ky,
		"flood_timer": 0.0, "wet_map": {}, "actual_wet_count": 0, "cavity_grid_prev": {}, "scoop_cells": {}, "flood_all": false,
		"inner_cavity": inner_cavity, "inner_cavity_count": inner_cavity.size(),
		"rim_cells": _rim_cells_of(hull, rim_top_ky),
		"bounds_local": Rect2(float(min_cx - origin_cell.x) * cs, float(min_cy - origin_cell.y) * cs, bw, bh),
	})
	_dry_cavity_in_grid(cavity_set, origin_cell, cs)
	add_child(body)
	_apply_damp(body, 0.0)
	_dynamic.append(body)
	return body


## 구조물을 물속에 그렸을 때, 공기실 안에 들어 있던 액체를 빼서 마른 상태로 시작한다.
## (수면에 겹쳐 그려도 첫 프레임부터 부력이 작용하고, 그리자마자 침수되지 않는다.)
func _dry_cavity_in_grid(cavity_set: Dictionary, origin_cell: Vector2i, cs: float) -> void:
	if grid == null or cavity_set.is_empty():
		return
	if absf(cs - float(grid.cell_size)) > 0.001:
		return
	if not grid.has_method("set_cell"):
		return
	var gw: int = int(grid.w)
	var gh: int = int(grid.h)
	for key in cavity_set.keys():
		var gx: int = origin_cell.x + int(key.x)
		var gy: int = origin_cell.y + int(key.y)
		if gx < 0 or gx >= gw or gy < 0 or gy >= gh:
			continue
		var i: int = gy * gw + gx
		var m: int = int(grid.cells[i])
		if m != 0 and int(Materials.KIND[m]) == Materials.KIND_LIQUID:
			grid.set_cell(gx, gy, Materials.EMPTY)


## 맨 윗줄(뱃전) 선체 칸 목록. 뱃전이 수면 아래로 잠기는지 빠르게 본다.
func _rim_cells_of(hull: Array, rim_top_ky: int) -> Array:
	var out: Array = []
	for h in hull:
		if int(h[2]) >= 0 and int(h[1]) == rim_top_ky:
			out.append([float(int(h[0]) + 0.5), float(rim_top_ky + 0.5)])
	return out


## 픽셀 집합을 같은 재질이 이어진 직사각형으로 탐욕 병합한다(충돌 셰이프·그리기에 같이 쓴다).
func _blob_greedy_runs(pixel_set: Dictionary, cs: float) -> Array:
	var visited := {}
	var keys: Array = pixel_set.keys()
	keys.sort_custom(func(a, b): return (a.y < b.y) or (a.y == b.y and a.x < b.x))
	var runs: Array = []
	for key in keys:
		if visited.has(key):
			continue
		var kx: int = key.x
		var ky: int = key.y
		var mat := int(pixel_set[key])
		var w_run := 1
		while true:
			var nk := Vector2i(kx + w_run, ky)
			if not pixel_set.has(nk) or visited.has(nk) or int(pixel_set[nk]) != mat:
				break
			w_run += 1
		var h_run := 1
		while true:
			var ok := true
			for dx in range(w_run):
				var nk2 := Vector2i(kx + dx, ky + h_run)
				if not pixel_set.has(nk2) or visited.has(nk2) or int(pixel_set[nk2]) != mat:
					ok = false
					break
			if not ok:
				break
			h_run += 1
		for dy in range(h_run):
			for dx in range(w_run):
				visited[Vector2i(kx + dx, ky + dy)] = true
		runs.append([Rect2(float(kx) * cs, float(ky) * cs, float(w_run) * cs, float(h_run) * cs), mat])
	return runs


## 모양 기반 부력(아르키메데스): 물에 잠긴 선체 칸 + 물에 잠긴 '마른 공기실' 칸이 물을 밀어낸다.
## 공기실은 행별 좌우 끝 사이의 빈칸(배 안쪽)이다. 배가 기울어 뱃전(맨 윗줄)이 수면보다
## 충분히 깊게(FLOOD_MARGIN_CELLS) FLOOD_DELAY 초 넘게 잠기면 물이 넘쳐 들어와 공기실이
## 아래에서부터 서서히(틱당 몇 칸씩) 차고, 찬 칸은 부력을 잃고 물 무게만큼 가라앉는다.
## 잠깐 출렁이며 뱃전이 물을 스치는 정도로는 침수되지 않는다.
## 칸마다 힘을 COM(무게중심) 기준 토크와 함께 더해 기울기·전복이 자연스럽게 나온다.
## 실제 격자(ca_grid)에서 공기실 칸에 액체가 들어차 있는지 훑어 wet_map을 갱신한다(alpha.7).
## apply_to_grid 와 같은 자세에서 3틱마다 한 번(캐시 wet_map) 스캔하고, _apply_blob_buoyancy 는 그 캐시를 쓴다.
## - blob 공기실 '안쪽' 칸의 현재 회전·위치 기준 월드 좌표 → ca_grid 셀을 조회해 액체(물·기름·용암·산성액)가 있으면 wet_map에 담는다.
## - 회전하거나 반 칸 어긋난 구조물은 바로 인접한 1칸까지 본다. 단, 그 인접 칸의 중심을 구조물 로컬 좌표로
##   되돌렸을 때 '이 공기실 칸'이 될 때만 센다 — 배 바깥 물이 얇은 선체 너머로 오탐되지 않게.
## - 배가 물에 잠기며 쓸어 담은 바깥 물(scoop_cells)은 배수 공기 자리로 보고 세지 않는다.
## - 다만 공기실 안쪽 액체가 들어차면(FLOOD_ALL_RATIO 이상) 공기실이 이미 물로 가득 찬 것으로 보고
##   쓸어 담은 물까지 전부 침수로 센다 — 가득 차면 부력을 잃고 가라앉는다.
## - 결과는 info.wet_map / info.actual_wet_count 에 캐시하고, 물이 빠지거나 증발하면 다음 스캔에서 빠진다.
func _scan_blob_wet(b: RigidBody2D, info: Dictionary) -> void:
	var wet_map: Dictionary = info.wet_map
	wet_map.clear()
	var cavity: Dictionary = info.get("inner_cavity", {})
	if cavity.is_empty():
		cavity = info.cavity_set
	if cavity.is_empty() or grid == null:
		info.actual_wet_count = 0
		return
	var scoop: Dictionary = info.get("scoop_cells", {})
	var gw: int = int(grid.w)
	var gh: int = int(grid.h)
	var gcs: float = float(grid.cell_size)
	var cells: PackedByteArray = grid.cells
	var cs: float = float(info.get("cell_size", 1.0))
	var rot: float = b.rotation
	var cr := cos(rot)
	var sr := sin(rot)
	var bx: float = b.position.x
	var by: float = b.position.y
	var rotated: bool = absf(rot) > 0.015
	var n_cav: int = cavity.size()
	var liquid_any: int = 0
	# 1) 공기실 안쪽 칸을 훑는다: 액체가 있는 칸 수(쓸어 담은 물 포함)와 '진짜 들어온 물' 칸을 따로 센다.
	for key in cavity.keys():
		var kx: int = key.x
		var ky: int = key.y
		var lx: float = (float(kx) + 0.5) * cs
		var ly: float = (float(ky) + 0.5) * cs
		var wx: float = bx + lx * cr - ly * sr
		var wy: float = by + lx * sr + ly * cr
		var gx := int(floor(wx / gcs))
		var gy := int(floor(wy / gcs))
		var m := _liquid_cell_at(cells, gw, gh, gx, gy)
		if m >= 0:
			liquid_any += 1
			if not scoop.has(gy * gw + gx):
				wet_map[key] = m
			continue
		if not rotated:
			continue
		# 인접 1칸 보정(회전 구조물): 그 칸 중심을 구조물 로컬로 되돌렸을 때 '이 공기실 칸'이 되는 액체만 이 칸의 물로 본다.
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var nx: int = gx + int(d[0])
			var ny: int = gy + int(d[1])
			var nm := _liquid_cell_at(cells, gw, gh, nx, ny)
			if nm < 0 or scoop.has(ny * gw + nx):
				continue
			var nwx: float = (float(nx) + 0.5) * gcs - bx
			var nwy: float = (float(ny) + 0.5) * gcs - by
			var nlx: float = nwx * cr + nwy * sr
			var nly: float = -nwx * sr + nwy * cr
			if Vector2i(int(floor(nlx / cs)), int(floor(nly / cs))) == key:
				wet_map[key] = nm
				liquid_any += 1
				break
	# 2) 공기실 안쪽이 액체로 거의 가득 차고, 위에서 들어온 물(쓸어 담은 물이 아닌 것)도 꽤 차 있으면
	#    공기실이 물로 가득 찬 것으로 보고 쓸어 담은 물까지 전부 침수로 센다.
	#    (경계의 작은 누수 몇 칸만으로는 발동하지 않게 '들어온 물'도 일정 비율 이상일 때만.)
	var wet_n: int = wet_map.size()
	var was_flood_all: bool = bool(info.get("flood_all", false))
	var flood_all: bool = false
	if wet_n > 0 and wet_n < n_cav \
			and float(wet_n) >= FLOOD_ALL_MIN_RATIO * float(n_cav) \
			and float(liquid_any) >= FLOOD_ALL_RATIO * float(n_cav):
		flood_all = true
	elif was_flood_all and wet_n > 0:
		# 히스테리시스: 한 번 물이 가득 들어찬(침수 중인) 배는 물이 남아 있는 한 계속 침수로 센다.
		flood_all = true
	if flood_all:
		for key in cavity.keys():
			if wet_map.has(key):
				continue
			var kx2: int = key.x
			var ky2: int = key.y
			var lx2: float = (float(kx2) + 0.5) * cs
			var ly2: float = (float(ky2) + 0.5) * cs
			var gx2 := int(floor((bx + lx2 * cr - ly2 * sr) / gcs))
			var gy2 := int(floor((by + lx2 * sr + ly2 * cr) / gcs))
			var m2 := _liquid_cell_at(cells, gw, gh, gx2, gy2)
			if m2 >= 0:
				wet_map[key] = m2
	info["flood_all"] = flood_all
	info.actual_wet_count = wet_map.size()


## 격자 칸 (gx, gy)가 액체면 그 물질 번호, 아니면 -1.
func _liquid_cell_at(cells: PackedByteArray, gw: int, gh: int, gx: int, gy: int) -> int:
	if gx < 0 or gx >= gw or gy < 0 or gy >= gh:
		return -1
	var m: int = int(cells[gy * gw + gx])
	if m > 0 and m < Materials.COUNT and int(Materials.KIND[m]) == Materials.KIND_LIQUID:
		return m
	return -1


func _apply_blob_buoyancy(b: RigidBody2D, info: Dictionary, resample: bool, water_y: float, delta: float) -> void:
	if water_y > 9000.0:
		if resample:
			info.submerged = 0.0
			if not (info.wet_map as Dictionary).is_empty():
				(info.wet_map as Dictionary).clear()
				info.actual_wet_count = 0
			_apply_damp(b, 0.0)
		return
	if b.position.y + float(info.radius) < water_y - 0.5:
		if resample:
			info.submerged = 0.0
			if not (info.wet_map as Dictionary).is_empty():
				(info.wet_map as Dictionary).clear()
				info.actual_wet_count = 0
			_apply_damp(b, 0.0)
		return
	var cs: float = float(info.get("cell_size", 1.0))
	var area: float = cs * cs
	var rot: float = b.rotation
	var cr := cos(rot)
	var sr := sin(rot)
	var com_local: Vector2 = info.com_local
	var bx: float = b.position.x
	var by: float = b.position.y
	var hull: Array = info.hull
	var flood_set: Dictionary = info.flood_set
	var cavity: Dictionary = info.cavity_set
	# 1) 뱃전(맨 윗줄 선체)에서 가장 낮은 점이 수면 아래로 내려왔는지 매 프레임 본다.
	var rim_cells: Array = info.get("rim_cells", [])
	var rim_low := -1.0e9
	for rc in rim_cells:
		var wx0: float = float(rc[0]) * cs
		var wy0: float = float(rc[1]) * cs
		var ry0: float = by + wx0 * sr + wy0 * cr
		if ry0 > rim_low:
			rim_low = ry0
	# 2) 뱃전이 '깊게' 잠긴 시간을 재고, 충분히 오래 잠겨 있을 때만 공기실이 서서히 찬다.
	if flood_set.size() < cavity.size():
		var margin: float = maxf(cs, 0.5) * FLOOD_MARGIN_CELLS
		var ft: float = float(info.get("flood_timer", 0.0))
		var rising: bool = b.linear_velocity.y < -FLOOD_RISE_SPEED
		if rim_low > water_y + margin and not rising:
			ft = minf(ft + delta, 5.0)
		else:
			# 출렁임으로 뱃전이 잠깐 스치거나 튀어오르는 중이면 빨리 원상복구된다.
			ft = maxf(ft - delta * 2.5, 0.0)
		info.flood_timer = ft
		if ft >= FLOOD_DELAY:
			var total: int = cavity.size()
			var per_sec: float = maxf(8.0, float(total) / FLOOD_FILL_SECONDS)
			var quota: int = maxi(1, int(ceil(per_sec * delta)))
			# 수면 아래에 있으면서 아직 안 찬 공기실 칸을 모아 '깊은 칸부터' 채운다.
			# (배가 뒤집혀도 수면을 기준으로 고르므로 항상 아래에서부터 찬다.)
			var cand: Array = []
			for h in hull:
				if int(h[2]) >= 0:
					continue
				var key := Vector2i(int(h[0]), int(h[1]))
				if flood_set.has(key):
					continue
				var lx1: float = (float(int(h[0])) + 0.5) * cs
				var ly1: float = (float(int(h[1])) + 0.5) * cs
				var wy1: float = by + lx1 * sr + ly1 * cr
				if wy1 <= water_y:
					continue
				cand.append([wy1, key])
			if not cand.is_empty():
				cand.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
				var k := 0
				while k < cand.size() and quota > 0:
					flood_set[cand[k][1]] = true
					k += 1
					quota -= 1
	info.flooded = flood_set.size()
	# wet_map 은 apply_to_grid 에서 3틱마다 갱신된 캐시를 그대로 쓴다(alpha.7).
	var wet_map: Dictionary = info.wet_map
	var buoy_f_cell: float = WATER_DENSITY * 0.001 * GRAVITY * area
	var flood_f_cell: float = WATER_DENSITY * 0.001 * GRAVITY * area
	var fy := 0.0
	var torque := 0.0
	var sub_count := 0
	for h in hull:
		var hx: int = int(h[0])
		var hy: int = int(h[1])
		var lx: float = (float(hx) + 0.5) * cs
		var ly: float = (float(hy) + 0.5) * cs
		var wy: float = by + lx * sr + ly * cr
		var rx: float = lx - com_local.x
		var ry: float = ly - com_local.y
		var rwx: float = rx * cr - ry * sr
		if int(h[2]) < 0:
			var key := Vector2i(hx, hy)
			# 실제 격자에 액체가 들어찬 공기실 칸: 마른 부력 제외 + 액체 무게만큼 아래로.
			if wet_map.has(key):
				var wm: int = int(wet_map[key])
				var wf: float = flood_f_cell * float(Materials.DENSITY[wm])
				fy += wf
				torque += rwx * wf
				if wy > water_y:
					sub_count += 1
				continue
		if wy <= water_y:
			continue
		sub_count += 1
		if int(h[2]) < 0 and flood_set.has(Vector2i(hx, hy)):
			fy += flood_f_cell
			torque += rwx * flood_f_cell
			continue
		fy -= buoy_f_cell
		torque += rwx * (-buoy_f_cell)
	if fy != 0.0:
		b.apply_central_force(Vector2(0.0, fy))
	if torque != 0.0:
		b.apply_torque(torque)
	if absf(fy) > 0.0000001 or absf(torque) > 0.0000001:
		b.sleeping = false
	if resample:
		info.submerged = clampf(float(sub_count) / float(maxi(1, hull.size())), 0.0, 1.0)
		_apply_damp(b, float(info.submerged))


func _body_material_override_flat(material: int) -> PhysicsMaterial:
	var pm := PhysicsMaterial.new()
	pm.friction = MAT_FRICTION[material]
	pm.bounce = MAT_BOUNCE[material]
	return pm


## 이미 있는 강체의 재질을 바꾼다(질량·색·마찰 갱신).
func set_body_material(b: RigidBody2D, material: int) -> void:
	if b == null or not is_instance_valid(b):
		return
	material = clampi(material, 0, MAT_COUNT - 1)
	var info: Dictionary = b.get_meta("info")
	if String(info.get("shape", "")) == "blob":
		return
	var area := 0.0
	if info.shape == "circle":
		area = PI * float(info.radius) * float(info.radius)
	else:
		area = float(info.size.x) * float(info.size.y)
	var mass: float = float(MAT_DENSITY[material]) * 0.001 * area
	if info.variant == "feather":
		mass = 0.00012 * area
	info.mass = mass
	info.material = material
	info.color = MAT_COLORS[material]
	if info.shape == "circle":
		info.inertia_cells = 0.5 * mass * float(info.radius) * float(info.radius)
	else:
		info.inertia_cells = mass * (float(info.size.x) * float(info.size.x) + float(info.size.y) * float(info.size.y)) / 12.0
	info.burn_timer = 0
	info.corrode_timer = 0
	b.set_meta("info", info)
	b.mass = mass
	b.inertia = float(info.inertia_cells)
	b.physics_material_override = _body_material_override_flat(material)
	b.sleeping = false


## 바닥(플랫폼) 전체 재질 변경. 콜라이더는 그대로 두므로 위에 놓인 물체는 빠지지 않는다.
func set_floor_material(material: int) -> int:
	material = clampi(material, 0, MAT_COUNT - 1)
	var n := 0
	for e in _static_rects:
		if e.kind == "ground" or e.kind == "platform":
			e.material = material
			e.color = MAT_COLORS[material]
			n += 1
	return n


func get_floor_material() -> int:
	for e in _static_rects:
		if e.kind == "platform":
			return int(e.material)
	return int(_ground_entry.get("material", STONE))


func clear_all() -> void:
	for b in _dynamic:
		if is_instance_valid(b):
			remove_child(b)
			b.queue_free()
	_dynamic.clear()
	for p in _platforms:
		if is_instance_valid(p):
			remove_child(p)
			p.queue_free()
	_platforms.clear()
	var kept: Array = []
	for e in _static_rects:
		if e.kind == "ground":
			kept.append(e)
	_static_rects = kept


func remove_body(b: RigidBody2D) -> void:
	if b == null or not is_instance_valid(b):
		return
	var idx := _dynamic.find(b)
	if idx >= 0:
		_dynamic.remove_at(idx)
	remove_child(b)
	b.queue_free()


## 깃털 vs 쇠공 낙하 비교 프리셋.
func preset_feather_iron() -> void:
	ensure_world()
	clear_all()
	spawn_floor(Vector2(30.0, 108.0), Vector2(130.0, 108.0))
	spawn_ball(Vector2(55.0, 22.0), "feather")
	spawn_ball(Vector2(105.0, 22.0), "iron")


func get_bodies() -> Array[RigidBody2D]:
	return _dynamic


func get_static_rects() -> Array:
	return _static_rects


func get_dynamic_count() -> int:
	var n := 0
	for b in _dynamic:
		if is_instance_valid(b):
			n += 1
	return n


## 화면 좌표(월드)에 있는 강체를 찾는다. 위에 그려진(나중에 추가된) 것부터.
func body_at(world_pos: Vector2) -> RigidBody2D:
	for k in range(_dynamic.size() - 1, -1, -1):
		var b := _dynamic[k]
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
		var local := (world_pos - b.position).rotated(-b.rotation)
		if String(info.shape) == "blob":
			var bcs: float = float(info.cell_size)
			var kx := int(floor(local.x / bcs))
			var ky := int(floor(local.y / bcs))
			if (info.pixel_set as Dictionary).has(Vector2i(kx, ky)):
				return b
			continue
		if info.shape == "circle":
			if local.length() <= float(info.radius) + 1.5:
				return b
		else:
			var half: Vector2 = info.size * 0.5
			if absf(local.x) <= half.x + 1.0 and absf(local.y) <= half.y + 1.0:
				return b
	return null


func can_place(pos: Vector2, approx_radius: float) -> bool:
	for b in _dynamic:
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
		var other_r: float = float(info.radius) if info.shape == "circle" else maxf(info.size.x, info.size.y) * 0.5
		if pos.distance_to(b.position) < approx_radius + other_r + 1.0:
			return false
	return true


## 그리기 방식(중력 물체)으로 구조물을 그릴 수 있는 재질인가.
static func is_blob_material(m: int) -> bool:
	return BLOB_RIGID_MAP.has(m)


# ---------------------------------------------------------------- 입자 ↔ 강체

## 강체가 차지하는 격자 칸을 solid 마스크로 표시한다 (입자 통과 차단).
## 격자 칸 크기(cell_size: 160×120 → 1.0, 320×240 → 0.5)에 맞춰 월드 좌표를 칸으로 바꾼다.
func apply_to_grid(g: RefCounted) -> void:
	if g == null:
		return
	g.clear_solid()
	var gw: int = g.w
	var gh: int = g.h
	var cs: float = g.cell_size
	for e in _static_rects:
		if e.kind == "ground" or e.kind == "platform":
			var r: Rect2 = e.rect
			var x0 := maxi(0, int(floor(r.position.x / cs)))
			var x1 := mini(gw - 1, int(ceil((r.position.x + r.size.x) / cs)) - 1)
			var y0 := maxi(0, int(floor(r.position.y / cs)))
			var y1 := mini(gh - 1, int(ceil((r.position.y + r.size.y) / cs)) - 1)
			for yy in range(y0, y1 + 1):
				var row := yy * gw
				for xx in range(x0, x1 + 1):
					g.mark_solid(row + xx)
	for b in _dynamic:
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
		var shape := String(info.shape)
		if shape == "blob":
			var bcs: float = float(info.get("cell_size", cs))
			var rot := b.rotation
			var cr := cos(rot)
			var sr := sin(rot)
			var bx: float = b.position.x
			var by: float = b.position.y
			var tilted: bool = absf(rot) > 0.004
			var cavity: Dictionary = info.get("cavity_set", {})
			var push_block = null
			var scoop: Dictionary = info.get("scoop_cells", {})
			if not cavity.is_empty():
				# 공기실 칸 매핑·배수(scoop) 표시는 구조물이 반 칸 이상 움직였거나 기울기가 바뀔 때만 다시 한다(alpha.7 성능).
				var pose: Array = info.get("cav_book_pose", [])
				var moved: bool = pose.is_empty() \
						or absf(bx - float(pose[0])) > cs * 0.5 \
						or absf(by - float(pose[1])) > cs * 0.5 \
						or absf(rot - float(pose[2])) > 0.01
				if moved:
					var cav_prev: Dictionary = info.get("cavity_grid_prev", {})
					# 두 딕셔너리를 번갈아 재사용(이전 칸 집합과 비교하기 위해) — 깊은 복사 없이 스왑.
					push_block = info.get("cavity_grid_spare", {})
					push_block.clear()
					for ckey in cavity.keys():
						var clx: float = (float(ckey.x) + 0.5) * bcs
						var cly: float = (float(ckey.y) + 0.5) * bcs
						var cgx := int(floor((bx + clx * cr - cly * sr) / cs))
						var cgy := int(floor((by + clx * sr + cly * cr) / cs))
						if cgx >= 0 and cgx < gw and cgy >= 0 and cgy < gh:
							push_block[cgy * gw + cgx] = true
					# 배가 새로 차지한 공기실 칸에 원래 있던 바깥 물(배가 물에 잠기며 쓸어 담은 물)은
					# '배 바깥 물'로 표시해 둔다(alpha.7). 격자에는 그대로 남지만 부은 물·넘친 물이 아니라
					# 배가 밀어낸 공기 자리(배수)이므로 침수로 세지 않는다.
					# 이미 물이 들어찬(침수 중인) 배는 새로 차지한 칸의 물도 배 안의 물로 센다.
					var is_dry: bool = not bool(info.get("flood_all", false))
					for cidx in push_block.keys():
						if cav_prev.has(cidx):
							continue
						var ci: int = int(cidx)
						if is_dry and _is_liquid_material(int(g.cells[ci])):
							scoop[ci] = true
					info["cavity_grid_prev"] = push_block
					info["cavity_grid_spare"] = cav_prev
					info["cav_book_pose"] = [bx, by, rot]
				else:
					push_block = info.get("cavity_grid_prev", {})
			for px in info.pixels:
				var lx: float = (float(px[0]) + 0.5) * bcs
				var ly: float = (float(px[1]) + 0.5) * bcs
				var wx: float = bx + lx * cr - ly * sr
				var wy: float = by + lx * sr + ly * cr
				var gx := int(floor(wx / cs))
				var gy := int(floor(wy / cs))
				if gx >= 0 and gx < gw and gy >= 0 and gy < gh:
					var pi := gy * gw + gx
					var st: int = g.mark_solid(pi, push_block)
					if st == 1 and push_block != null:
						scoop[pi] = true
				if tilted:
					# 회전한 얇은 벽의 대각선 틈으로 물이 새지 않게 오른쪽·아래 칸도 막는다.
					if gx + 1 >= 0 and gx + 1 < gw and gy >= 0 and gy < gh:
						var pj := gy * gw + gx + 1
						var stj: int = g.mark_solid(pj, push_block)
						if stj == 1 and push_block != null:
							scoop[pj] = true
					if gx >= 0 and gx < gw and gy + 1 >= 0 and gy + 1 < gh:
						var pk := (gy + 1) * gw + gx
						var stk: int = g.mark_solid(pk, push_block)
						if stk == 1 and push_block != null:
							scoop[pk] = true
			# 실제 격자 액체 침수 스캔(alpha.7): apply_to_grid 와 같은 자세로 동기화해 두고
			# 성능을 위해 3틱마다 한 번만 훑는다(캐시 wet_map).
			# 배수 표시 정리: 물이 빠진 칸, 또는 공기실도 선체 칸도 아닌 곳(지나갔던 바깥 물)의 표시는 지운다.
			# 선체 칸에 잠깐 갇힌 바깥 물(mark_solid 결과 1)은 물이 남아 있는 동안 표시를 유지해
			# 나중에 공기실로 나와도 침수로 세지 않는다. (물이 빠진 칸은 매 틱 정리해야 그 칸에 나중에
			# 부은 물을 배수로 오인하지 않는다.)
			if not scoop.is_empty():
				for skey in scoop.keys():
					var si: int = int(skey)
					if not _is_liquid_material(int(g.cells[si])):
						scoop.erase(skey)
					elif push_block != null and not push_block.has(si) and int(g.solid[si]) == 0:
						scoop.erase(skey)
			info["scoop_cells"] = scoop
			var scan_i: int = int(info.get("wet_scan_i", 0)) + 1
			if scan_i >= 3:
				info["wet_scan_i"] = 0
				_scan_blob_wet(b, info)
			else:
				info["wet_scan_i"] = scan_i
			continue
		if shape == "circle":
			var r2: float = float(info.radius) / cs
			var cxw: float = b.position.x / cs
			var cyw: float = b.position.y / cs
			var cx: int = int(round(cxw))
			var cy: int = int(round(cyw))
			var ri := int(ceil(r2))
			for yy in range(maxi(0, cy - ri), mini(gh - 1, cy + ri) + 1):
				var dy := float(yy) - cyw
				var row2 := yy * gw
				for xx in range(maxi(0, cx - ri), mini(gw - 1, cx + ri) + 1):
					var dx := float(xx) - cxw
					if dx * dx + dy * dy <= r2 * r2:
						g.mark_solid(row2 + xx)
		else:
			var half: Vector2 = info.size * 0.5 / cs
			var ang := b.rotation
			var ca := cos(-ang)
			var sa := sin(-ang)
			var reach := half.length()
			var cxw2: float = b.position.x / cs
			var cyw2: float = b.position.y / cs
			var cx2: int = int(round(cxw2))
			var cy2: int = int(round(cyw2))
			var ri2 := int(ceil(reach))
			for yy in range(maxi(0, cy2 - ri2), mini(gh - 1, cy2 + ri2) + 1):
				var dy2 := float(yy) - cyw2
				var row3 := yy * gw
				for xx in range(maxi(0, cx2 - ri2), mini(gw - 1, cx2 + ri2) + 1):
					var dx2 := float(xx) - cxw2
					var lx2 := dx2 * ca - dy2 * sa
					var ly2 := dx2 * sa + dy2 * ca
					if absf(lx2) <= half.x and absf(ly2) <= half.y:
						g.mark_solid(row3 + xx)


## 액체 물질 번호인가.
func _is_liquid_material(m: int) -> bool:
	return m > 0 and m < Materials.COUNT and int(Materials.KIND[m]) == Materials.KIND_LIQUID


## 강체와 입자의 상호작용(연소·용해·부식). 격자 틱마다 호출.
func interact_with_grid(g: RefCounted) -> void:
	if g == null:
		return
	var vacuum: bool = g.in_vacuum
	var dead: Array = []
	for b in _dynamic:
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
		var mat := int(info.material)
		var box := _body_cell_box(b, info, g)
		var scan: Array
		if String(info.shape) == "blob":
			# 그린 구조물은 픽셀 칸만 훑는다(큰 빈 상자를 통째로 스캔하지 않아 비용이 작다).
			scan = _scan_blob(g, b, info, mat)
		else:
			scan = _scan_box(g, box)
		var contact: float = scan[0]
		var acid_touch: int = scan[1]
		var fire_touch: int = scan[2]

		if MAT_FLAMMABLE[mat] and not vacuum:
			if contact > 260.0 or fire_touch > 0:
				info.burn_timer = int(info.burn_timer) + 1
				if (int(info.burn_timer) % 6) == 0:
					_spawn_cells_in_box(g, box, Materials.FIRE, 2)
				if int(info.burn_timer) > 45:
					_spawn_cells_in_box(g, box, Materials.FIRE, 6)
					_spawn_cells_in_box(g, box, Materials.ASH, 3)
					dead.append(b)
					continue
			elif int(info.burn_timer) > 0:
				info.burn_timer = 0
			b.set_meta("info", info)

		if mat == ICE and (contact > 60.0 or fire_touch > 0):
			_spawn_cells_in_box(g, box, Materials.WATER, 8)
			dead.append(b)
			continue

		if MAT_CORRODIBLE[mat] and acid_touch > 0:
			info.corrode_timer = int(info.corrode_timer) + 1
			if int(info.corrode_timer) > 90:
				_spawn_cells_in_box(g, box, Materials.SMOKE, 2)
				dead.append(b)
				continue
			b.set_meta("info", info)

	for b in dead:
		remove_body(b)


func _body_cell_box(b: RigidBody2D, info: Dictionary, g: RefCounted) -> Rect2i:
	var gw: int = g.w
	var gh: int = g.h
	var cs: float = g.cell_size
	var half: float = float(info.radius)
	if info.shape != "circle":
		half = info.size.length() * 0.5
	var cx := int(round(b.position.x / cs))
	var cy := int(round(b.position.y / cs))
	var r := int(ceil(half / cs)) + 1
	return Rect2i(maxi(0, cx - r), maxi(0, cy - r), mini(gw, cx + r + 1) - maxi(0, cx - r), mini(gh, cy + r + 1) - maxi(0, cy - r))


## 그린 구조물(blob)용 반응 스캔: 선체 픽셀 칸의 온도·불·산성액만 확인한다.
func _scan_blob(g: RefCounted, b: RigidBody2D, info: Dictionary, mat: int) -> Array:
	var best := 20.0
	var acid := 0
	var hot := 0
	var needs_burn: bool = MAT_FLAMMABLE[mat] and not g.in_vacuum
	var needs_melt: bool = mat == ICE
	var needs_acid: bool = MAT_CORRODIBLE[mat]
	if not (needs_burn or needs_melt or needs_acid):
		return [best, 0, 0]
	var gw: int = g.w
	var gh: int = g.h
	var gcs: float = g.cell_size
	var bcs: float = float(info.get("cell_size", gcs))
	var rot: float = b.rotation
	var cr := cos(rot)
	var sr := sin(rot)
	var bx: float = b.position.x
	var by: float = b.position.y
	var cells: PackedByteArray = g.cells
	var temps: PackedFloat32Array = g.temp
	for px in info.pixels:
		var lx: float = (float(px[0]) + 0.5) * bcs
		var ly: float = (float(px[1]) + 0.5) * bcs
		var gx := int(floor((bx + lx * cr - ly * sr) / gcs))
		var gy := int(floor((by + lx * sr + ly * cr) / gcs))
		if gx < 0 or gx >= gw or gy < 0 or gy >= gh:
			continue
		var i := gy * gw + gx
		var t := temps[i]
		if t > best:
			best = t
		if needs_burn or needs_melt:
			var mm := int(cells[i])
			if mm == Materials.FIRE or mm == Materials.LAVA:
				hot += 1
		if needs_acid:
			for d in [-1, 1, -gw, gw]:
				var j: int = i + d
				if d == -1 and gx == 0:
					continue
				if d == 1 and gx == gw - 1:
					continue
				if j >= 0 and j < gw * gh and int(cells[j]) == Materials.ACID:
					acid += 1
	return [best, acid, hot]


## 상자 안을 한 번 훑어 [최고 온도, 산성액 칸 수, 불·용암 칸 수]를 돌려준다.
func _scan_box(g: RefCounted, box: Rect2i) -> Array:
	var best := -999.0
	var acid := 0
	var hot := 0
	var cells: PackedByteArray = g.cells
	var temps: PackedFloat32Array = g.temp
	var gw: int = g.w
	var gh: int = g.h
	for yy in range(maxi(0, box.position.y), mini(gh - 1, box.position.y + box.size.y - 1) + 1):
		var row := yy * gw
		for xx in range(maxi(0, box.position.x), mini(gw - 1, box.position.x + box.size.x - 1) + 1):
			var i := row + xx
			var t := temps[i]
			if t > best:
				best = t
			var m := cells[i]
			if m == Materials.ACID:
				acid += 1
			elif m == Materials.FIRE or m == Materials.LAVA:
				hot += 1
	return [best, acid, hot]


func _spawn_cells_in_box(g: RefCounted, box: Rect2i, material: int, count: int) -> void:
	if count <= 0:
		return
	var tries := count * 4
	var gw: int = g.w
	var gh: int = g.h
	while tries > 0 and count > 0:
		tries -= 1
		var xx := box.position.x + (_rng.randi() % maxi(1, box.size.x))
		var yy := box.position.y + (_rng.randi() % maxi(1, box.size.y))
		if xx >= 0 and xx < gw and yy >= 0 and yy < gh:
			var i := yy * gw + xx
			if int(g.cells[i]) == Materials.EMPTY and g.solid[i] == 0:
				g.set_cell(xx, yy, material)
				count -= 1


# ---------------------------------------------------------------- 부력

func _physics_process(_delta: float) -> void:
	if grid == null:
		return
	_phys_frame += 1
	var resample: bool = (_phys_frame % 3) == 0
	var water_y := 9999.0
	if int(grid.surface_y) < 999:
		water_y = float(grid.surface_y) * float(grid.cell_size)
	for b in _dynamic:
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
		if String(info.shape) == "blob":
			_apply_blob_buoyancy(b, info, resample, water_y, _delta)
			continue
		var frac: float = float(info.get("submerged", 0.0))
		if resample:
			frac = _liquid_fraction(info, b.position, b.rotation)
			info.submerged = frac
			b.set_meta("info", info)
			_apply_damp(b, frac)
		# 부력은 매 물리 프레임 적용해야 무게와 균형이 맞는다.
		if frac > 0.02:
			var area := 0.0
			if info.shape == "circle":
				area = PI * float(info.radius) * float(info.radius)
			else:
				area = float(info.size.x) * float(info.size.y)
			var push := frac * area * 0.001 * GRAVITY
			b.sleeping = false
			b.apply_central_force(Vector2(0.0, -push))


## 물에 잠긴 비율 0~1. 격자가 계산한 장면 물높이(surface_y)와 몸체 바닥의 차이로 잠긴 깊이를 구한다.
func _liquid_fraction(info: Dictionary, pos: Vector2, _rot: float) -> float:
	var half: Vector2
	if info.shape == "circle":
		half = Vector2(float(info.radius), float(info.radius))
	else:
		half = info.size * 0.5
	var h := maxf(1.0, half.y * 2.0)
	var bottom := pos.y + half.y
	var table: int = grid.surface_y
	if table >= 999:
		return 0.0
	return clampf((bottom - float(table) * float(grid.cell_size)) / h, 0.0, 1.0)


# ---------------------------------------------------------------- 저장 / 불러오기 (alpha.4)

## 강체·플랫폼·바닥 재질을 저장용 딕셔너리로 만든다.
func to_save_dict() -> Dictionary:
	var bodies: Array = []
	for b in _dynamic:
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
		var entry := {
			"shape": String(info.shape),
			"kind": String(info.kind),
			"variant": String(info.variant),
			"size": [float(info.size.x), float(info.size.y)],
			"radius": float(info.radius),
			"material": int(info.material),
			"label": String(info.label),
			"pos": [b.position.x, b.position.y],
			"rot": b.rotation,
			"lin": [b.linear_velocity.x, b.linear_velocity.y],
			"ang": b.angular_velocity,
		}
		if String(info.shape) == "blob":
			var saved_px: Array = []
			var oc: Vector2i = info.origin_cell
			for px in info.pixels:
				saved_px.append([int(px[0]) + oc.x, int(px[1]) + oc.y, int(px[2])])
			entry["blob_pixels"] = saved_px
			entry["blob_cell_size"] = float(info.cell_size)
		bodies.append(entry)
	var platforms: Array = []
	for e in _static_rects:
		if e.kind == "platform":
			var r: Rect2 = e.rect
			platforms.append({
				"rect": [r.position.x, r.position.y, r.size.x, r.size.y],
				"material": int(e.material),
			})
	return {
		"bodies": bodies,
		"platforms": platforms,
		"ground_material": int(_ground_entry.get("material", STONE)),
	}


func _arr_vec2(a, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if typeof(a) == TYPE_ARRAY and a.size() >= 2:
		return Vector2(float(a[0]), float(a[1]))
	return fallback


## 저장 딕셔너리로부터 강체·플랫폼을 복원한다.
func from_save_dict(d: Dictionary) -> bool:
	if not d.has("bodies"):
		return false
	ensure_world()
	clear_all()
	var platforms: Array = d.get("platforms", [])
	for pf in platforms:
		var rr = pf.get("rect", [0.0, 0.0, 0.0, 0.0])
		if typeof(rr) != TYPE_ARRAY or rr.size() < 4:
			continue
		var left := float(rr[0])
		var top := float(rr[1])
		var cy := top + float(rr[3]) * 0.5
		spawn_floor(Vector2(left, cy), Vector2(left + float(rr[2]), cy), int(pf.get("material", STONE)))
	for bd in d.get("bodies", []):
		if typeof(bd) != TYPE_DICTIONARY:
			continue
		var pos := _arr_vec2(bd.get("pos", [0.0, 0.0]))
		var mat := int(bd.get("material", WOOD))
		var shape := String(bd.get("shape", "rect"))
		var body: RigidBody2D = null
		if shape == "blob":
			var px_list: Array = bd.get("blob_pixels", [])
			var bcs: float = float(bd.get("blob_cell_size", 1.0))
			var cell_pixels: Array = []
			for px in px_list:
				if typeof(px) == TYPE_ARRAY and px.size() >= 3:
					cell_pixels.append([int(px[0]), int(px[1]), int(px[2])])
			body = spawn_blob_cells(cell_pixels, bcs, 0.0)
			if body != null:
				body.position = pos
				body.rotation = float(bd.get("rot", 0.0))
				body.linear_velocity = _arr_vec2(bd.get("lin", [0.0, 0.0]))
				body.angular_velocity = float(bd.get("ang", 0.0))
				body.sleeping = false
			continue
		if shape == "circle":
			body = spawn_ball(pos, String(bd.get("variant", "ball")), mat)
		else:
			var sz := _arr_vec2(bd.get("size", [12.0, 8.0]), Vector2(12.0, 8.0))
			body = spawn_box(pos, sz, mat)
		if body == null:
			continue
		body.position = pos
		body.rotation = float(bd.get("rot", 0.0))
		var lin := _arr_vec2(bd.get("lin", [0.0, 0.0]))
		body.linear_velocity = lin
		body.angular_velocity = float(bd.get("ang", 0.0))
		body.sleeping = false
	set_floor_material(int(d.get("ground_material", STONE)))
	return true


# ---------------------------------------------------------------- 계기판

func get_energy(body: RigidBody2D) -> Dictionary:
	if body == null or not is_instance_valid(body):
		return {}
	var info: Dictionary = body.get_meta("info")
	var h_cells: float = REFERENCE_Y - (body.position.y + float(info.half_height))
	if h_cells < 0.0:
		h_cells = 0.0
	var speed_cells := body.linear_velocity.length()
	var d := EnergyCalc.compute(float(info.mass), float(info.inertia_cells), h_cells, speed_cells, body.angular_velocity)
	d["label"] = String(info.label) + " · " + String(MAT_NAMES[int(info.material)])
	d["kind"] = info.kind
	d["material"] = int(info.material)
	d["material_name"] = MAT_NAMES[int(info.material)]
	return d
