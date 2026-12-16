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


# ---------------------------------------------------------------- 입자 ↔ 강체

## 강체가 차지하는 격자 칸을 solid 마스크로 표시한다 (입자 통과 차단).
func apply_to_grid(g: RefCounted) -> void:
	if g == null:
		return
	g.clear_solid()
	for e in _static_rects:
		if e.kind == "ground" or e.kind == "platform":
			var r: Rect2 = e.rect
			var x0 := maxi(0, int(floor(r.position.x)))
			var x1 := mini(159, int(ceil(r.position.x + r.size.x)) - 1)
			var y0 := maxi(0, int(floor(r.position.y)))
			var y1 := mini(119, int(ceil(r.position.y + r.size.y)) - 1)
			for yy in range(y0, y1 + 1):
				var row := yy * 160
				for xx in range(x0, x1 + 1):
					g.mark_solid(row + xx)
	for b in _dynamic:
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
		if info.shape == "circle":
			var r: float = info.radius
			var cx: int = int(round(b.position.x))
			var cy: int = int(round(b.position.y))
			var ri := int(ceil(r))
			for yy in range(maxi(0, cy - ri), mini(119, cy + ri) + 1):
				var dy := float(yy) - b.position.y
				var row2 := yy * 160
				for xx in range(maxi(0, cx - ri), mini(159, cx + ri) + 1):
					var dx := float(xx) - b.position.x
					if dx * dx + dy * dy <= r * r:
						g.mark_solid(row2 + xx)
		else:
			var half: Vector2 = info.size * 0.5
			var ang := b.rotation
			var ca := cos(-ang)
			var sa := sin(-ang)
			var reach := half.length()
			var cx2: int = int(round(b.position.x))
			var cy2: int = int(round(b.position.y))
			var ri2 := int(ceil(reach))
			for yy in range(maxi(0, cy2 - ri2), mini(119, cy2 + ri2) + 1):
				var dy2 := float(yy) - b.position.y
				var row3 := yy * 160
				for xx in range(maxi(0, cx2 - ri2), mini(159, cx2 + ri2) + 1):
					var dx2 := float(xx) - b.position.x
					var lx := dx2 * ca - dy2 * sa
					var ly := dx2 * sa + dy2 * ca
					if absf(lx) <= half.x and absf(ly) <= half.y:
						g.mark_solid(row3 + xx)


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
		var box := _body_cell_box(b, info)
		var scan := _scan_box(g, box)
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


func _body_cell_box(b: RigidBody2D, info: Dictionary) -> Rect2i:
	var half: float = float(info.radius)
	if info.shape != "circle":
		half = info.size.length() * 0.5
	var cx := int(round(b.position.x))
	var cy := int(round(b.position.y))
	var r := int(ceil(half)) + 1
	return Rect2i(cx - r, cy - r, r * 2 + 1, r * 2 + 1)


## 상자 안을 한 번 훑어 [최고 온도, 산성액 칸 수, 불·용암 칸 수]를 돌려준다.
func _scan_box(g: RefCounted, box: Rect2i) -> Array:
	var best := -999.0
	var acid := 0
	var hot := 0
	var cells: PackedByteArray = g.cells
	var temps: PackedFloat32Array = g.temp
	for yy in range(maxi(0, box.position.y), mini(119, box.position.y + box.size.y - 1) + 1):
		var row := yy * 160
		for xx in range(maxi(0, box.position.x), mini(159, box.position.x + box.size.x - 1) + 1):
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
	while tries > 0 and count > 0:
		tries -= 1
		var xx := box.position.x + (_rng.randi() % maxi(1, box.size.x))
		var yy := box.position.y + (_rng.randi() % maxi(1, box.size.y))
		if g.in_bounds(xx, yy) and int(g.cells[yy * 160 + xx]) == Materials.EMPTY and g.solid[yy * 160 + xx] == 0:
			g.set_cell(xx, yy, material)
			count -= 1


# ---------------------------------------------------------------- 부력

func _physics_process(_delta: float) -> void:
	if grid == null:
		return
	_phys_frame += 1
	var resample: bool = (_phys_frame % 3) == 0
	for b in _dynamic:
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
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
	# 물 밖으로 나간 물체까지 잠기지 않도록 몸체 위 8칸보다 더 위의 물높이는 인정하지 않는다
	return clampf((bottom - float(table)) / h, 0.0, 1.0)


# ---------------------------------------------------------------- 저장 / 불러오기 (alpha.4)

## 강체·플랫폼·바닥 재질을 저장용 딕셔너리로 만든다.
func to_save_dict() -> Dictionary:
	var bodies: Array = []
	for b in _dynamic:
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
		bodies.append({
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
		})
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
