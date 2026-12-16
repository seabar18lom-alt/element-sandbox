extends Node2D
## 강체 세계 (1단계 맛보기).
## - 상자·원(공)·바닥 정적 플랫폼·집기
## - 전역 매질(진공/옅음/보통/짙음)을 모든 강체의 linear_damp / angular_damp에 적용
## - 개체별로 "깃털"(가벼움+저항 큼), "쇠공"(무거움+저항 작음) 속성
## - 계기판용 에너지 계산은 energy_calc.gd(순수 함수)에 위임
##
## 좌표 약속: 격자 1칸 = 1 물리 단위 = 1 cm, 중력 980칸/s² (프로젝트 설정).
## (입자 격자와 강체는 아직 서로 충돌하지 않는다 — 2단계에서 결합 예정)

const Medium = preload("res://scripts/sim/medium.gd")
const EnergyCalc = preload("res://scripts/sim/energy_calc.gd")

const WORLD_W := 160.0
const WORLD_H := 120.0
const GROUND_TOP := 115.0
const GROUND_THICKNESS := 6.0
const REFERENCE_Y := 115.0

var medium_level: int = Medium.Level.NORMAL
var _dynamic: Array[RigidBody2D] = []
var _platforms: Array[StaticBody2D] = []
var _static_rects: Array = []
var _ground_entry: Dictionary = {}
var _ground: StaticBody2D
var _walls: StaticBody2D
var _mat: PhysicsMaterial


func _ready() -> void:
	ensure_world()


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
	_ground_entry = {"rect": g_rect, "color": Color(0.27, 0.30, 0.38), "kind": "ground"}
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


func set_medium(level: int) -> void:
	medium_level = clampi(level, 0, 3)
	for b in _dynamic:
		if is_instance_valid(b):
			_apply_damp(b)


func _apply_damp(b: RigidBody2D) -> void:
	var info: Dictionary = b.get_meta("info")
	var df: float = info.drag_factor
	b.linear_damp = Medium.LINEAR_DAMP[medium_level] * df
	b.angular_damp = Medium.ANGULAR_DAMP[medium_level] * df


func _configure_dynamic(b: RigidBody2D) -> void:
	b.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	b.angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	b.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	b.physics_material_override = _mat


func spawn_box(pos: Vector2, size: Vector2 = Vector2(12.0, 8.0)) -> RigidBody2D:
	ensure_world()
	var body := RigidBody2D.new()
	body.position = pos
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var area := size.x * size.y
	var density := 0.0008
	var mass := density * area
	var inertia := mass * (size.x * size.x + size.y * size.y) / 12.0
	body.mass = mass
	body.inertia = inertia
	_configure_dynamic(body)
	body.set_meta("info", {
		"kind": "box", "label": "상자", "shape": "rect", "size": size,
		"radius": maxf(size.x, size.y) * 0.5, "half_height": size.y * 0.5,
		"mass": mass, "inertia_cells": inertia, "drag_factor": 1.0,
		"color": Color(0.82, 0.57, 0.30),
	})
	add_child(body)
	_apply_damp(body)
	_dynamic.append(body)
	return body


func spawn_ball(pos: Vector2, variant: String = "ball") -> RigidBody2D:
	ensure_world()
	var radius := 5.0
	var density := 0.0012
	var drag := 1.0
	var label := "공"
	var color := Color(0.36, 0.72, 0.95)
	var kind := "ball"
	var detail := ""
	match variant:
		"feather":
			density = 0.00012
			drag = 8.0
			label = "깃털"
			color = Color(0.95, 0.89, 0.74)
			kind = "feather"
			detail = "feather"
		"iron":
			density = 0.006
			drag = 0.05
			label = "쇠공"
			color = Color(0.38, 0.42, 0.50)
			kind = "iron"
			detail = "iron"
		_:
			detail = "ball"
	var body := RigidBody2D.new()
	body.position = pos
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = radius
	cs.shape = shape
	body.add_child(cs)
	var mass := density * PI * radius * radius
	var inertia := 0.5 * mass * radius * radius
	body.mass = mass
	body.inertia = inertia
	_configure_dynamic(body)
	body.set_meta("info", {
		"kind": kind, "label": label, "shape": "circle", "size": Vector2.ZERO,
		"radius": radius, "half_height": radius,
		"mass": mass, "inertia_cells": inertia, "drag_factor": drag,
		"color": color, "variant": detail,
	})
	add_child(body)
	_apply_damp(body)
	_dynamic.append(body)
	return body


func spawn_floor(a: Vector2, b: Vector2) -> StaticBody2D:
	ensure_world()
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
	_static_rects.append({"rect": rect, "color": Color(0.40, 0.44, 0.54), "kind": "platform", "node": sb})
	return sb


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


## 깃털 vs 쇠공 낙하 비교 프리셋: 같은 모양(반지름 5)·같은 높이에서 출발.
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


## 새 물체를 놓을 자리가 비어 있는지(겹침 방지, 대략 원으로 판정).
func can_place(pos: Vector2, approx_radius: float) -> bool:
	for b in _dynamic:
		if not is_instance_valid(b):
			continue
		var info: Dictionary = b.get_meta("info")
		var other_r: float = float(info.radius) if info.shape == "circle" else maxf(info.size.x, info.size.y) * 0.5
		if pos.distance_to(b.position) < approx_radius + other_r + 1.0:
			return false
	return true


## 계기판용 에너지 데이터. 기준 높이는 영구 바닥 윗면(GROUND_TOP)이고,
## 높이는 물체의 아랫면까지의 높이(바닥에 놓이면 0).
func get_energy(body: RigidBody2D) -> Dictionary:
	if body == null or not is_instance_valid(body):
		return {}
	var info: Dictionary = body.get_meta("info")
	var h_cells: float = REFERENCE_Y - (body.position.y + float(info.half_height))
	if h_cells < 0.0:
		h_cells = 0.0
	var speed_cells := body.linear_velocity.length()
	var d := EnergyCalc.compute(float(info.mass), float(info.inertia_cells), h_cells, speed_cells, body.angular_velocity)
	d["label"] = info.label
	d["kind"] = info.kind
	return d
