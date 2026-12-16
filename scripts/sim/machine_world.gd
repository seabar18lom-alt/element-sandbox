extends Node2D
## 기계·전기 세계 (alpha.4) — 모터 3종 · 기어 트레인 · 전선/전지/스위치 · 전자석.
##
## - 모터: ① 연속 회전(방향·속도·토크) ② 왕복(서보: 일정 각도 왕복) ③ 전원 제어(전선·스위치로 ON/OFF,
##   전선이 없으면 자체 구동)
## - 기어: 소 12T / 중 20T / 대 32T (반지름 = 톱니수 × 0.4). 맞물린 기어는
##   ω2 = -ω1·r1/r2, τ2 = τ1·r2/r1 로 다단 전달된다. 모터와 같은 축(2.6칸 이내)의 기어는 모터가 직접 돌린다.
## - 회전하는 기어 위의 강체(마찰)와 느슨한 입자(운반)가 기어와 상호작용한다.
## - 전기: 전지·닫힌 스위치·전선 끝을 그래프로 이어, 전지에서 닿는 모터·전자석을 통전으로 본다.
##   (왕복 회로 대신 "전지에서 스위치를 지나 닿는가"라는 게임용 단순 모델)
## - 전자석: 코일 감기 수(10~100턴)에 비례한 힘으로 철(IRON) 강체·철 입자만 끌어당긴다.
##   스위치 OFF(통전 OFF)면 힘을 즉시 멈추고 붙잡던 철 물체를 놓는다.
##   기어 바로 아래에 매달린 전자석은 윈치로 로프가 감겨 기어 회전만큼 오르내린다.
##
## 좌표 약속: 화면 좌표(y 아래로)이며, 각도는 Godot 규칙대로 +값이 시계 방향 회전이다.

const RigidWorld = preload("res://scripts/sim/rigid_world.gd")
const Materials = preload("res://scripts/sim/materials.gd")

# ---- 모터 ----
const MOTOR_CONTINUOUS := 0
const MOTOR_SERVO := 1
const MOTOR_POWERED := 2
const MOTOR_MODE_COUNT := 3
const MOTOR_NAMES := ["연속 회전 모터", "왕복(서보) 모터", "전원 제어 모터"]
const MOTOR_RADIUS := 3.4
const MOTOR_MIN_RPM := 10.0
const MOTOR_MAX_RPM := 600.0
const MOTOR_RPM_STEP := 10.0
const MOTOR_DEFAULT_RPM := 120.0
const MOTOR_TORQUE_MIN := 0.2
const MOTOR_TORQUE_MAX := 3.0
const MOTOR_TORQUE_STEP := 0.2
const MOTOR_DEFAULT_TORQUE := 1.0
const SERVO_MIN_RANGE := 15.0
const SERVO_MAX_RANGE := 180.0
const SERVO_RANGE_STEP := 15.0
const SERVO_DEFAULT_RANGE := 60.0
const MOTOR_DEFAULT_SERVO_RPM := 120.0
## 모터와 이 거리(칸) 안에 있는 기어는 모터 축에 직결된 것으로 본다.
const MOTOR_COAXIAL_DIST := 2.6

# ---- 기어 ----
const GEAR_TEETH := [12, 20, 32]
const GEAR_MODULE := 0.4
const GEAR_NAMES := ["기어 소(12T)", "기어 중(20T)", "기어 대(32T)"]
const GEAR_SHORT := ["소 12T", "중 20T", "대 32T"]
## 두 기어 중심 거리가 (r1 + r2) ± 이 값 안이면 맞물린 것으로 본다.
const MESH_TOLERANCE := 1.6

# ---- 전기 ----
const WIRE_SNAP := 4.0
const FREE_JUNCTION_DIST := 2.5
## 전선을 부품에 링크하지 않은 자유 끝점이 부품에 닿은 것으로 보는 최대 거리(칸).
## 부품끼리 가까이 있어도 옆 부품의 끝점을 잘못 물지 않도록 링크된 끝점은 자기 부품만 따른다.
const FREE_SNAP := 2.0
const SWITCH_RADIUS := 3.2
const BATTERY_RADIUS := 4.0
const MAGNET_RADIUS := 3.8
const COIL_MIN := 10
const COIL_MAX := 100
const COIL_STEP := 10
const COIL_DEFAULT := 40
const MAGNET_RANGE := 26.0
const MAGNET_GRAB_DIST := 9.5
## 철 강체 끌림 가속도(칸/s²) = MAGNET_PULL_BASE × 턴수 / 거리². 턴수에 정비례한다.
const MAGNET_PULL_BASE := 1500.0
## 철 입자 한 칸 전진 확률 = (턴수/100) × MAGNET_PARTICLE_PULL / 거리.
const MAGNET_PARTICLE_PULL := 1.6
## 윈치(전자석을 매단 기어)가 한 바퀴 돌 때 감기는 로프 길이 배율.
const WINCH_DRUM_R := 2.4
const WINCH_MIN_GAP := 3.0

var motors: Array = []
var gears: Array = []
var wires: Array = []
var switches: Array = []
var batteries: Array = []
var magnets: Array = []

var rigid: Node = null
var grid: RefCounted = null

var _rng := RandomNumberGenerator.new()
var _gear_bodies: Array = []


func _ready() -> void:
	_rng.seed = 0x4D414348
	set_physics_process(true)


func reset_rng(seed_value: int = 0x4D414348) -> void:
	_rng.seed = seed_value if seed_value != 0 else 1


func set_rigid(rw: Node) -> void:
	rigid = rw


func set_grid(g: RefCounted) -> void:
	grid = g


# ---------------------------------------------------------------- 배치

func add_gear(pos: Vector2, size_idx: int, angle: float = 0.0) -> Dictionary:
	size_idx = clampi(size_idx, 0, 2)
	var teeth: int = int(GEAR_TEETH[size_idx])
	var radius: float = float(teeth) * GEAR_MODULE
	var g := {
		"pos": pos, "size": size_idx, "teeth": teeth, "radius": radius,
		"angle": angle, "omega": 0.0, "torque": 0.0, "ratio": 0.0,
		"driver_motor": -1, "driver_omega": 0.0, "driven": false,
		"label": GEAR_NAMES[size_idx],
	}
	gears.append(g)
	_make_gear_collider(gears.size() - 1)
	return g


func add_motor(pos: Vector2, mode: int) -> Dictionary:
	mode = clampi(mode, 0, MOTOR_MODE_COUNT - 1)
	var m := {
		"pos": pos, "mode": mode, "direction": 1,
		"rpm": MOTOR_DEFAULT_SERVO_RPM if mode == MOTOR_SERVO else MOTOR_DEFAULT_RPM,
		"torque": MOTOR_DEFAULT_TORQUE,
		"angle": 0.0, "omega": 0.0,
		"servo_range": SERVO_DEFAULT_RANGE, "servo_phase": 0.0,
		"powered": false, "connected": false, "running": false, "self_driven": true,
		"label": MOTOR_NAMES[mode],
	}
	motors.append(m)
	return m


func add_battery(pos: Vector2) -> Dictionary:
	var b := {"pos": pos, "label": "전지"}
	batteries.append(b)
	return b


func add_switch(pos: Vector2, closed: bool = false) -> Dictionary:
	var s := {"pos": pos, "closed": closed, "label": "스위치"}
	switches.append(s)
	return s


func add_magnet(pos: Vector2, turns: int = COIL_DEFAULT, winch_gear: int = -2) -> Dictionary:
	var mg := {
		"pos": pos, "turns": clampi(turns, COIL_MIN, COIL_MAX),
		"powered": false, "connected": false,
		"winch_gear": -1, "attached": null, "attach_offset": Vector2.ZERO, "attach_rot": 0.0,
		"label": "전자석",
	}
	if winch_gear == -2:
		mg.winch_gear = _find_winch_gear(pos)
	else:
		mg.winch_gear = winch_gear
	magnets.append(mg)
	return mg


## 전선 추가. 끝점을 전기 부품에 붙이면 kind/index를 넘겨 부품을 따라다니게 한다.
func add_wire(a: Vector2, b: Vector2, a_kind: String = "", a_index: int = -1, b_kind: String = "", b_index: int = -1) -> Dictionary:
	var w := {
		"a": a, "b": b,
		"a_kind": a_kind, "a_index": a_index,
		"b_kind": b_kind, "b_index": b_index,
		"powered": false,
	}
	wires.append(w)
	return w


func clear_all() -> void:
	for b in _gear_bodies:
		if is_instance_valid(b):
			remove_child(b)
			b.queue_free()
	_gear_bodies.clear()
	motors.clear()
	gears.clear()
	wires.clear()
	switches.clear()
	batteries.clear()
	magnets.clear()


func _make_gear_collider(idx: int) -> void:
	if idx < 0 or idx >= gears.size():
		return
	var g: Dictionary = gears[idx]
	var sb := StaticBody2D.new()
	sb.position = g.pos
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = float(g.radius)
	cs.shape = shape
	sb.add_child(cs)
	# 기어 표면의 마찰은 물리 엔진(정지한 원) 대신 _apply_gear_friction_to_bodies가 직접 준다.
	# 콜라이더 마찰이 크면 정지 마찰이 접선 힘을 붙잡아 상자가 안 움직이므로 0으로 둔다.
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	pm.bounce = 0.05
	sb.physics_material_override = pm
	add_child(sb)
	_gear_bodies.append(sb)


func _find_winch_gear(pos: Vector2) -> int:
	var best := -1
	var best_y := -1.0e9
	for i in range(gears.size()):
		var g: Dictionary = gears[i]
		if absf(float(g.pos.x) - pos.x) > 2.5:
			continue
		if float(g.pos.y) + float(g.radius) < pos.y - 1.0 and float(g.pos.y) > best_y:
			best_y = float(g.pos.y)
			best = i
	return best


# ---------------------------------------------------------------- 조회

func has_component(kind: String, idx: int) -> bool:
	if idx < 0:
		return false
	match kind:
		"motor": return idx < motors.size()
		"gear": return idx < gears.size()
		"magnet": return idx < magnets.size()
		"switch": return idx < switches.size()
		"battery": return idx < batteries.size()
	return false


func component_pos(kind: String, idx: int) -> Vector2:
	if not has_component(kind, idx):
		return Vector2.ZERO
	match kind:
		"motor": return motors[idx].pos
		"gear": return gears[idx].pos
		"magnet": return magnets[idx].pos
		"switch": return switches[idx].pos
		"battery": return batteries[idx].pos
	return Vector2.ZERO


func get_machine(sel: Dictionary) -> Dictionary:
	if sel.is_empty():
		return {}
	var kind := String(sel.get("kind", ""))
	var idx := int(sel.get("index", -1))
	if not has_component(kind, idx):
		return {}
	match kind:
		"motor": return motors[idx]
		"gear": return gears[idx]
		"magnet": return magnets[idx]
		"switch": return switches[idx]
		"battery": return batteries[idx]
	return {}


func _hit_radius(kind: String, idx: int) -> float:
	match kind:
		"motor": return MOTOR_RADIUS + 1.2
		"gear": return float(gears[idx].radius) + 0.8
		"magnet": return MAGNET_RADIUS + 1.5
		"switch": return SWITCH_RADIUS + 1.2
		"battery": return BATTERY_RADIUS + 1.0
	return 0.0


## 전선을 붙일 수 있는 전기 부품(전지·스위치·모터·전자석) 중 탭한 곳에 가까운 것.
func electrical_component_at(pos: Vector2) -> Dictionary:
	var best := {}
	var best_d := 1.0e9
	for kind in ["magnet", "motor", "switch", "battery"]:
		var arr: Array = []
		match kind:
			"magnet": arr = magnets
			"motor": arr = motors
			"switch": arr = switches
			"battery": arr = batteries
		for i in range(arr.size()):
			var d: float = pos.distance_to(arr[i].pos)
			var lim := _hit_radius(kind, i)
			if d <= lim and d < best_d:
				best_d = d
				best = {"kind": kind, "index": i}
	return best


## 집기 도구로 고를 수 있는 기계 부품(기어 포함).
func machine_at(pos: Vector2) -> Dictionary:
	var best := {}
	var best_score := 1.0e9
	for kind in ["magnet", "motor", "switch", "battery", "gear"]:
		var arr: Array = []
		match kind:
			"magnet": arr = magnets
			"motor": arr = motors
			"switch": arr = switches
			"battery": arr = batteries
			"gear": arr = gears
		for i in range(arr.size()):
			var d: float = pos.distance_to(arr[i].pos)
			var lim := _hit_radius(kind, i)
			if d <= lim:
				# 같은 자리에 모터와 기어(모터 축)가 겹쳐 있으면 모터를 먼저 잡는다.
				var score: float = d - lim + (4.0 if kind == "gear" else 0.0)
				if score < best_score:
					best_score = score
					best = {"kind": kind, "index": i}
	return best


func switch_at(pos: Vector2) -> int:
	var best := -1
	var best_d := SWITCH_RADIUS + 2.0
	for i in range(switches.size()):
		var d: float = pos.distance_to(switches[i].pos)
		if d <= best_d:
			best_d = d
			best = i
	return best


func rpm_of(omega: float) -> float:
	return omega * 60.0 / TAU


# ---------------------------------------------------------------- 전기 회로

func endpoint_pos(w: Dictionary, side: String) -> Vector2:
	var kind := String(w.get(side + "_kind", ""))
	var idx := int(w.get(side + "_index", -1))
	if kind != "" and has_component(kind, idx):
		return component_pos(kind, idx)
	var p = w.get(side, Vector2.ZERO)
	if typeof(p) == TYPE_VECTOR2:
		return p
	if typeof(p) == TYPE_ARRAY and p.size() >= 2:
		return Vector2(float(p[0]), float(p[1]))
	return Vector2.ZERO


func _endpoint_linked(w: Dictionary, side: String) -> bool:
	var kind := String(w.get(side + "_kind", ""))
	var idx := int(w.get(side + "_index", -1))
	return kind != "" and has_component(kind, idx)


func _endpoint_free(w: Dictionary, side: String) -> bool:
	return not _endpoint_linked(w, side)


## 이 부품(종류·번호)에 붙은 전선 끝점 번호 목록.
## 링크된 끝점은 그 부품의 것만, 링크되지 않은 자유 끝점은 아주 가까우면(FREE_SNAP) 포함한다.
func _endpoints_of(kind: String, idx: int, pos: Vector2, ep: Array) -> Array:
	var out: Array = []
	for k in range(ep.size()):
		var w: Dictionary = wires[k / 2]
		var side := "a" if (k & 1) == 0 else "b"
		var lk := String(w.get(side + "_kind", ""))
		var li := int(w.get(side + "_index", -1))
		if lk != "" and has_component(lk, li):
			if lk == kind and li == idx:
				out.append(k)
		elif (ep[k] as Vector2).distance_to(pos) <= FREE_SNAP:
			out.append(k)
	return out


func _link_all(adj: Array, list: Array) -> void:
	for a in range(list.size()):
		for b in range(a + 1, list.size()):
			var i: int = int(list[a])
			var j: int = int(list[b])
			adj[i].append(j)
			adj[j].append(i)


## 전지 → (전선 · 닫힌 스위치 · 전지)를 지나 닿는 끝점을 찾아 모터·전자석의 통전 여부를 갱신한다.
func _update_electrical() -> void:
	var wc := wires.size()
	var ep: Array = []
	ep.resize(wc * 2)
	for i in range(wc):
		ep[i * 2] = endpoint_pos(wires[i], "a")
		ep[i * 2 + 1] = endpoint_pos(wires[i], "b")
	var adj: Array = []
	adj.resize(wc * 2)
	for k in range(wc * 2):
		adj[k] = []
	for i in range(wc):
		adj[i * 2].append(i * 2 + 1)
		adj[i * 2 + 1].append(i * 2)
	# 부품에 붙지 않은 자유 끝점끼리 가까우면 이어지는 접점으로 본다.
	for i in range(wc * 2):
		if not _endpoint_free(wires[i / 2], "a" if (i & 1) == 0 else "b"):
			continue
		for j in range(i + 1, wc * 2):
			if not _endpoint_free(wires[j / 2], "a" if (j & 1) == 0 else "b"):
				continue
			if (ep[i] as Vector2).distance_to(ep[j]) <= FREE_JUNCTION_DIST:
				adj[i].append(j)
				adj[j].append(i)
	# 전지는 늘 통하는 접점 + 전원. 닫힌 스위치는 통하는 접점, 열린 스위치는 끊긴 상태.
	var sources: Array = []
	for bi in range(batteries.size()):
		var near_b := _endpoints_of("battery", bi, batteries[bi].pos, ep)
		_link_all(adj, near_b)
		for k in near_b:
			sources.append(k)
	for si in range(switches.size()):
		if bool(switches[si].closed):
			_link_all(adj, _endpoints_of("switch", si, switches[si].pos, ep))
	var reach := PackedByteArray()
	reach.resize(wc * 2)
	var queue: Array = []
	for k in sources:
		if reach[int(k)] == 0:
			reach[int(k)] = 1
			queue.append(k)
	var qi := 0
	while qi < queue.size():
		var cur: int = int(queue[qi])
		qi += 1
		for nb in adj[cur]:
			var nbi: int = int(nb)
			if reach[nbi] == 0:
				reach[nbi] = 1
				queue.append(nbi)
	for mi in range(motors.size()):
		var m: Dictionary = motors[mi]
		var near_m := _endpoints_of("motor", mi, m.pos, ep)
		var pw := false
		for k in near_m:
			if reach[int(k)] != 0:
				pw = true
				break
		m.connected = near_m.size() > 0
		m.powered = pw
	for gi in range(magnets.size()):
		var mg: Dictionary = magnets[gi]
		var near_g := _endpoints_of("magnet", gi, mg.pos, ep)
		var pw2 := false
		for k in near_g:
			if reach[int(k)] != 0:
				pw2 = true
				break
		mg.connected = near_g.size() > 0
		mg.powered = pw2
	for i in range(wc):
		wires[i]["powered"] = reach[i * 2] != 0


## 이 부품에 붙은 전선 끝 수(계기판 표시용).
func _count_endpoints_for(kind: String, idx: int, pos: Vector2) -> int:
	var n := 0
	for w in wires:
		for side in ["a", "b"]:
			var lk := String(w.get(side + "_kind", ""))
			var li := int(w.get(side + "_index", -1))
			if lk != "" and has_component(lk, li):
				if lk == kind and li == idx:
					n += 1
			elif endpoint_pos(w, side).distance_to(pos) <= FREE_SNAP:
				n += 1
	return n


# ---------------------------------------------------------------- 시뮬레이션

func step(dt: float) -> void:
	_update_electrical()
	_update_motors(dt)
	_solve_gears()
	for g in gears:
		g.angle = wrapf(float(g.angle) + float(g.omega) * dt, -PI, PI)
	_update_winches(dt)
	_update_attachments()
	_transport_particles_on_gears(dt)
	_pull_iron_particles()


func _update_motors(dt: float) -> void:
	for m in motors:
		var mode := int(m.mode)
		if mode == MOTOR_POWERED:
			# 전선에 연결돼 있으면 회로 전원을 따르고, 전선이 없으면 자체 구동.
			m.self_driven = not bool(m.connected)
			m.running = bool(m.powered) if bool(m.connected) else true
		else:
			m.self_driven = true
			m.running = true
		var dir := 1.0 if int(m.direction) >= 0 else -1.0
		if not bool(m.running):
			m.omega = 0.0
			continue
		var w_target: float = dir * float(m.rpm) * TAU / 60.0
		if mode == MOTOR_SERVO:
			var range_rad: float = deg_to_rad(float(m.servo_range))
			var rate: float = absf(w_target) / maxf(range_rad, 0.001)
			m.servo_phase = float(m.servo_phase) + dir * rate * dt
			m.angle = range_rad * sin(float(m.servo_phase))
			m.omega = range_rad * cos(float(m.servo_phase)) * rate * dir
		else:
			m.omega = w_target
			m.angle = wrapf(float(m.angle) + float(m.omega) * dt, -PI, PI)


func _solve_gears() -> void:
	var n := gears.size()
	for g in gears:
		g.omega = 0.0
		g.torque = 0.0
		g.ratio = 0.0
		g.driven = false
		g.driver_motor = -1
		g.driver_omega = 0.0
	if n == 0:
		return
	var adj: Array = []
	adj.resize(n)
	for i in range(n):
		adj[i] = []
	for i in range(n):
		for j in range(i + 1, n):
			var d: float = (gears[i].pos as Vector2).distance_to(gears[j].pos)
			var rs: float = float(gears[i].radius) + float(gears[j].radius)
			if absf(d - rs) <= MESH_TOLERANCE:
				adj[i].append(j)
				adj[j].append(i)
	# 모터 축에 직결된 기어가 구동원이다(같은 축이면 같은 각속도·토크).
	var queue: Array = []
	for mi in range(motors.size()):
		var m: Dictionary = motors[mi]
		if not bool(m.running):
			continue
		for gi in range(n):
			var g: Dictionary = gears[gi]
			if bool(g.driven):
				continue
			if (g.pos as Vector2).distance_to(m.pos) <= MOTOR_COAXIAL_DIST:
				g.omega = float(m.omega)
				g.torque = float(m.torque)
				g.ratio = 1.0
				g.driven = true
				g.driver_motor = mi
				g.driver_omega = float(m.omega)
				queue.append(gi)
	# 맞물린 기어로 ω2 = -ω1·r1/r2, τ2 = τ1·r2/r1 을 연쇄 전달.
	var qi := 0
	while qi < queue.size():
		var i2: int = int(queue[qi])
		qi += 1
		var gi2: Dictionary = gears[i2]
		for nb in adj[i2]:
			var j2: int = int(nb)
			var gj: Dictionary = gears[j2]
			if bool(gj.driven):
				continue
			gj.omega = -float(gi2.omega) * float(gi2.radius) / float(gj.radius)
			gj.torque = float(gi2.torque) * float(gj.radius) / float(gi2.radius)
			gj.ratio = -float(gi2.ratio) * float(gi2.radius) / float(gj.radius)
			gj.driven = true
			gj.driver_motor = gi2.driver_motor
			gj.driver_omega = gi2.driver_omega
			queue.append(j2)


func _update_winches(dt: float) -> void:
	for mg in magnets:
		var wg := int(mg.winch_gear)
		if wg < 0 or wg >= gears.size():
			continue
		var g: Dictionary = gears[wg]
		var min_y: float = float(g.pos.y) + float(g.radius) + WINCH_MIN_GAP
		var max_y := 110.0
		var att = mg.attached
		if att != null and is_instance_valid(att):
			var info: Dictionary = att.get_meta("info")
			var half_h: float = float(info.radius) if info.shape == "circle" else float(info.size.y) * 0.5
			max_y = minf(max_y, RigidWorld.GROUND_TOP - half_h - float((mg.attach_offset as Vector2).y))
		var ny: float = float(mg.pos.y) - float(g.omega) * WINCH_DRUM_R * dt
		ny = clampf(ny, min_y, max_y)
		mg.pos = Vector2(float(g.pos.x), ny)


func _update_attachments() -> void:
	for mg in magnets:
		var att = mg.attached
		if att != null and (not is_instance_valid(att) or att.is_queued_for_deletion()):
			mg.attached = null
			att = null
		if not bool(mg.powered):
			if att != null:
				_release_attached(att)
				mg.attached = null
			continue
		if att != null:
			att.freeze = true
			att.position = (mg.pos as Vector2) + (mg.attach_offset as Vector2)
			att.rotation = float(mg.attach_rot)
			att.linear_velocity = Vector2.ZERO
			att.angular_velocity = 0.0
			continue
		if rigid == null:
			continue
		var best: RigidBody2D = null
		var best_d := MAGNET_GRAB_DIST
		for b in rigid.get_bodies():
			if not is_instance_valid(b) or b.freeze:
				continue
			var info: Dictionary = b.get_meta("info")
			if int(info.material) != RigidWorld.IRON:
				continue
			var d: float = b.position.distance_to(mg.pos as Vector2)
			if d <= best_d:
				best_d = d
				best = b
		if best != null:
			best.freeze = true
			best.linear_velocity = Vector2.ZERO
			best.angular_velocity = 0.0
			mg.attached = best
			mg.attach_offset = best.position - (mg.pos as Vector2)
			mg.attach_rot = best.rotation
			best.position = (mg.pos as Vector2) + (mg.attach_offset as Vector2)


func _release_attached(b: RigidBody2D) -> void:
	if not is_instance_valid(b) or b.is_queued_for_deletion():
		return
	b.freeze = false
	b.sleeping = false
	b.linear_velocity = Vector2.ZERO
	b.angular_velocity = 0.0


# ---------------------------------------------------------------- 입자 상호작용

func _is_loose_particle(m: int) -> bool:
	if m == Materials.IRON:
		return true
	var kd: int = int(Materials.KIND[m])
	return kd == Materials.KIND_POWDER or kd == Materials.KIND_LIQUID


## 회전하는 기어 둘레에 놓인 느슨한 입자를 접선 방향으로 한 칸씩 옮긴다.
## 한 틱에 한 칸만 옮기고(같은 틱에 같은 입자를 다시 옮기지 않음), 이동 확률은 기어 둘레 속도에 비례한다.
## 격자 칸 크기(160×120 → 1.0, 320×240 → 0.5)에 맞춰 월드 좌표를 칸으로 바꾼다.
func _transport_particles_on_gears(dt: float) -> void:
	if grid == null:
		return
	var gcs: float = grid.cell_size
	var gw: int = grid.w
	var gh: int = grid.h
	for g in gears:
		var w: float = float(g.omega)
		if absf(w) < 0.05:
			continue
		var cx: float = float(g.pos.x) / gcs
		var cy: float = float(g.pos.y) / gcs
		var r: float = float(g.radius)
		var move_prob: float = clampf(absf(w) * dt * r / gcs, 0.0, 1.0)
		var r_in: float = (r - 0.6) / gcs
		var r_out: float = (r + 2.4) / gcs
		var ri := int(ceil(r_out))
		var x0 := maxi(0, int(floor(cx)) - ri)
		var x1 := mini(gw - 1, int(ceil(cx)) + ri)
		var y0 := maxi(0, int(floor(cy)) - ri)
		var y1 := mini(gh - 1, int(ceil(cy)) + ri)
		var sign_w: float = 1.0 if w > 0.0 else -1.0
		var touched := {}
		for y in range(y0, y1 + 1):
			var row: int = y * gw
			for x in range(x0, x1 + 1):
				var i: int = row + x
				if grid.solid[i] != 0:
					continue
				if touched.has(i):
					continue
				var m: int = int(grid.cells[i])
				if m == 0 or not _is_loose_particle(m):
					continue
				var dx: float = float(x) - cx
				var dy: float = float(y) - cy
				var d: float = sqrt(dx * dx + dy * dy)
				if d < r_in or d > r_out or d < 0.01:
					continue
				if _rng.randf() > move_prob:
					continue
				var tx: float = -dy * sign_w
				var ty: float = dx * sign_w
				var sx := 0
				var sy := 0
				if absf(tx) >= absf(ty):
					sx = 1 if tx > 0.0 else -1
				else:
					sy = 1 if ty > 0.0 else -1
				var moved_to := -1
				if sx != 0 and sy != 0:
					moved_to = _try_particle_step(x, y, x + sx, y + sy)
				if moved_to < 0 and sx != 0:
					moved_to = _try_particle_step(x, y, x + sx, y)
				if moved_to < 0 and sy != 0:
					moved_to = _try_particle_step(x, y, x, y + sy)
				if moved_to >= 0:
					touched[moved_to] = true


func _try_particle_step(x: int, y: int, nx: int, ny: int) -> int:
	var gw: int = grid.w
	var gh: int = grid.h
	if nx < 0 or nx >= gw or ny < 0 or ny >= gh:
		return -1
	var j: int = ny * gw + nx
	if grid.solid[j] != 0 or int(grid.cells[j]) != 0:
		return -1
	grid._move(y * gw + x, j)
	return j


## 통전 중인 전자석이 범위 안의 철(IRON) 입자만 한 칸씩 끌어당긴다. 코일 턴수에 비례.
func _pull_iron_particles() -> void:
	if grid == null:
		return
	var gcs: float = grid.cell_size
	var gw: int = grid.w
	var gh: int = grid.h
	for mg in magnets:
		if not bool(mg.powered):
			continue
		var turns: int = int(mg.turns)
		var mx: float = float(mg.pos.x) / gcs
		var my: float = float(mg.pos.y) / gcs
		var range_cells: float = MAGNET_RANGE / gcs
		var x0 := maxi(0, int(floor(mx - range_cells)))
		var x1 := mini(gw - 1, int(ceil(mx + range_cells)))
		var y0 := maxi(0, int(floor(my - range_cells)))
		var y1 := mini(gh - 1, int(ceil(my + range_cells)))
		for y in range(y0, y1 + 1):
			var row: int = y * gw
			for x in range(x0, x1 + 1):
				var i: int = row + x
				if int(grid.cells[i]) != Materials.IRON:
					continue
				var dx: float = mx - float(x)
				var dy: float = my - float(y)
				var d: float = sqrt(dx * dx + dy * dy)
				if d > range_cells or d < 1.0:
					continue
				var p: float = clampf(float(turns) / 100.0 * MAGNET_PARTICLE_PULL / maxf(1.0, d), 0.0, 1.0)
				if _rng.randf() > p:
					continue
				var sx := 0
				var sy := 0
				if absf(dx) >= absf(dy):
					sx = 1 if dx > 0.0 else -1
				else:
					sy = 1 if dy > 0.0 else -1
				if sx != 0 and sy != 0:
					if _try_particle_step(x, y, x + sx, y + sy) >= 0:
						continue
				if sx != 0:
					if _try_particle_step(x, y, x + sx, y) >= 0:
						continue
				if sy != 0:
					_try_particle_step(x, y, x, y + sy)


## 기어가 차지하는 원판을 격자 solid 마스크로 표시한다(입자가 기어 위에 올라앉는다).
func apply_to_grid(g: RefCounted) -> void:
	if g == null:
		return
	var gcs: float = g.cell_size
	var gw: int = g.w
	var gh: int = g.h
	for gear in gears:
		var cx: float = float(gear.pos.x) / gcs
		var cy: float = float(gear.pos.y) / gcs
		var r: float = float(gear.radius) / gcs
		var ri := int(ceil(r))
		var cxi := int(round(cx))
		var cyi := int(round(cy))
		for yy in range(maxi(0, cyi - ri), mini(gh - 1, cyi + ri) + 1):
			var dy: float = float(yy) - cy
			var row: int = yy * gw
			for xx in range(maxi(0, cxi - ri), mini(gw - 1, cxi + ri) + 1):
				var dx: float = float(xx) - cx
				if dx * dx + dy * dy <= r * r:
					g.mark_solid(row + xx)


# ---------------------------------------------------------------- 강체 상호작용 (물리 프레임)

func _physics_process(_delta: float) -> void:
	_apply_gear_friction_to_bodies()
	_apply_magnet_forces_to_bodies()


## 회전하는 기어에 닿은 강체에 접선 방향 마찰력을 준다(기어 위 상자 운반·굴림).
func _apply_gear_friction_to_bodies() -> void:
	if rigid == null:
		return
	for g in gears:
		var w: float = float(g.omega)
		if absf(w) < 0.02:
			continue
		var gp: Vector2 = g.pos
		var gr: float = float(g.radius)
		for b in rigid.get_bodies():
			if not is_instance_valid(b) or b.freeze:
				continue
			var info: Dictionary = b.get_meta("info")
			var to: Vector2 = b.position - gp
			var dist: float = to.length()
			if dist < 0.5:
				continue
			var dirv: Vector2 = to / dist
			var support := 0.0
			if info.shape == "circle":
				support = float(info.radius)
			else:
				support = absf(dirv.x) * float(info.size.x) * 0.5 + absf(dirv.y) * float(info.size.y) * 0.5
			var surface_gap: float = dist - support - gr
			if surface_gap > 1.5 or surface_gap < -2.5:
				continue
			# 기어 아래쪽은 바닥·받침과 만나는 자리라 건너뛴다.
			if dirv.y > 0.72:
				continue
			var contact: Vector2 = gp + dirv * gr
			var tangent := Vector2(-dirv.y, dirv.x) * (1.0 if w > 0.0 else -1.0)
			var target_speed: float = absf(w) * gr
			var slip: float = target_speed - b.linear_velocity.dot(tangent)
			var accel: float = clampf(slip * 10.0, -600.0, 600.0)
			var force: Vector2 = tangent * accel * b.mass
			b.sleeping = false
			b.apply_force(force, contact - b.position)


static func magnet_accel(turns: int, d: float) -> float:
	return MAGNET_PULL_BASE * float(turns) / maxf(1.0, d * d)


## 통전 중인 전자석이 범위 안의 철(IRON) 강체만 끌어당긴다. 비자성 재질은 건드리지 않는다.
func _apply_magnet_forces_to_bodies() -> void:
	if rigid == null:
		return
	for mg in magnets:
		if not bool(mg.powered):
			continue
		var turns: int = int(mg.turns)
		for b in rigid.get_bodies():
			if not is_instance_valid(b) or b.freeze:
				continue
			var info: Dictionary = b.get_meta("info")
			if int(info.material) != RigidWorld.IRON:
				continue
			var to: Vector2 = (mg.pos as Vector2) - b.position
			var d: float = to.length()
			if d > MAGNET_RANGE or d < 0.001:
				continue
			var accel: float = magnet_accel(turns, d)
			b.sleeping = false
			b.apply_central_force(to / d * accel * b.mass)


# ---------------------------------------------------------------- 계기판 설명

func _coaxial_gear_text(m: Dictionary) -> String:
	var best := ""
	for g in gears:
		if (g.pos as Vector2).distance_to(m.pos) <= MOTOR_COAXIAL_DIST:
			best = String(GEAR_SHORT[int(g.size)])
			break
	return best if best != "" else "없음"


func _mesh_count(idx: int) -> int:
	var n := 0
	var g: Dictionary = gears[idx]
	for j in range(gears.size()):
		if j == idx:
			continue
		var o: Dictionary = gears[j]
		var d: float = (g.pos as Vector2).distance_to(o.pos)
		if absf(d - (float(g.radius) + float(o.radius))) <= MESH_TOLERANCE:
			n += 1
	return n


## 선택한 기계 부품의 상태 줄과 조절 버튼 목록을 만든다.
func describe(sel: Dictionary) -> Dictionary:
	if sel.is_empty():
		return {}
	var kind := String(sel.get("kind", ""))
	var idx := int(sel.get("index", -1))
	if not has_component(kind, idx):
		return {}
	match kind:
		"motor":
			var m: Dictionary = motors[idx]
			var mode := int(m.mode)
			var dir_txt := "시계 방향" if int(m.direction) > 0 else "반시계 방향"
			var lines: Array = []
			var controls: Array = []
			if mode == MOTOR_SERVO:
				lines.append("현재 각도: %+.1f°  (왕복 한계 ±%.0f°)" % [rad_to_deg(float(m.angle)), float(m.servo_range)])
				lines.append("속도 설정: %.0f RPM · 왕복 범위 ±%.0f°" % [float(m.rpm), float(m.servo_range)])
				lines.append("방향: %s" % dir_txt)
				lines.append("상태: %s" % ("왕복 구동 중 (자체 구동)" if bool(m.running) else "정지"))
				controls = [["speed_dec", "속도 −"], ["speed_inc", "속도 +"], ["range_dec", "범위 −"], ["range_inc", "범위 +"], ["dir_toggle", "방향 전환"]]
			else:
				var rpm_now: float = rpm_of(float(m.omega))
				lines.append("현재 회전수: %+.1f RPM (%s)" % [rpm_now, dir_txt])
				lines.append("설정 속도: %.0f RPM · 출력 토크: ×%.1f" % [float(m.rpm), float(m.torque)])
				var state_txt := ""
				if mode == MOTOR_POWERED:
					if bool(m.self_driven):
						state_txt = "자체 구동 — 전선 미연결"
					elif bool(m.powered):
						state_txt = "통전 ON — 회로 전원으로 회전"
					else:
						state_txt = "통전 OFF — 스위치 열림/전원 없음 (정지)"
				else:
					state_txt = "자체 구동 — 항상 회전"
				lines.append("상태: %s" % state_txt)
				lines.append("동축 기어: %s" % _coaxial_gear_text(m))
				controls = [["speed_dec", "속도 −"], ["speed_inc", "속도 +"], ["torque_dec", "토크 −"], ["torque_inc", "토크 +"], ["dir_toggle", "방향 전환"]]
			return {"kind": "motor", "index": idx, "title": String(MOTOR_NAMES[mode]), "lines": lines, "controls": controls, "note": "속도·토크·방향을 바꾸면 바로 반영됩니다."}
		"gear":
			var g2: Dictionary = gears[idx]
			var lines2: Array = []
			var rpm_now2: float = rpm_of(float(g2.omega))
			lines2.append("톱니 %d개 · 반지름 %.1f칸 · 맞물린 기어 %d개" % [int(g2.teeth), float(g2.radius), _mesh_count(idx)])
			lines2.append("회전수: %+.1f RPM" % rpm_now2)
			if bool(g2.driven):
				var rev_txt := "방향 반전" if float(g2.ratio) < 0.0 else "같은 방향"
				lines2.append("기어비(출력/구동): %+.3f : 1  (%s)" % [float(g2.ratio), rev_txt])
				var dm: int = int(g2.driver_motor)
				var mname: String = MOTOR_NAMES[int(motors[dm].mode)] if dm >= 0 and dm < motors.size() else "모터"
				lines2.append("출력 토크: ×%.2f  (구동: %s)" % [float(g2.torque), mname])
			else:
				lines2.append("구동 모터 없음 — 정지 (모터를 기어 중심에 붙이세요)")
				lines2.append("기어비: —")
			return {"kind": "gear", "index": idx, "title": String(g2.label), "lines": lines2, "controls": [], "note": "ω₂ = -ω₁·r₁/r₂, τ₂ = τ₁·r₂/r₁ 로 맞물린 기어에 전달됩니다."}
		"magnet":
			var mg: Dictionary = magnets[idx]
			var lines3: Array = []
			lines3.append("코일 감기: %d턴 (10~100턴, 턴수에 비례해 자기력 증가)" % int(mg.turns))
			lines3.append("자기력(상대): %d%% · 끌어당기는 범위 %.0f칸" % [int(mg.turns), MAGNET_RANGE])
			var pwr := "ON — 전류가 흐릅니다"
			if not bool(mg.powered):
				pwr = "OFF — 전선은 연결됨, 스위치 열림/전원 없음" if bool(mg.connected) else "OFF — 전선 미연결"
			lines3.append("통전: %s" % pwr)
			var hold_txt := "붙잡은 철 물체: 있음" if (mg.attached != null and is_instance_valid(mg.attached)) else "붙잡은 철 물체: 없음"
			var wg := int(mg.winch_gear)
			if wg >= 0 and wg < gears.size():
				hold_txt += " · 윈치: %s" % String(GEAR_SHORT[int(gears[wg].size)])
			lines3.append(hold_txt)
			return {"kind": "magnet", "index": idx, "title": "전자석", "lines": lines3, "controls": [["coil_dec", "턴 −10"], ["coil_inc", "턴 +10"], ["coil_min", "10턴"], ["coil_max", "100턴"]], "note": "철(IRON) 강체·철 입자만 끌어당깁니다. 구리·알루미늄·나무·돌·고무는 끌리지 않습니다."}
		"switch":
			var sw: Dictionary = switches[idx]
			var lines4: Array = []
			lines4.append("상태: %s" % ("닫힘(ON) — 전류가 흐릅니다" if bool(sw.closed) else "열림(OFF) — 전류를 막습니다"))
			lines4.append("닿은 전선 끝: %d개" % _count_endpoints_for("switch", idx, sw.pos))
			return {"kind": "switch", "index": idx, "title": "스위치", "lines": lines4, "controls": [["switch_toggle", "스위치 ON/OFF 전환"]], "note": "스위치 도구로 기존 스위치를 탭해도 켜고 끌 수 있습니다."}
		"battery":
			var lines5: Array = []
			lines5.append("전원 공급 중 — 연결된 전선은 통전 상태가 됩니다")
			lines5.append("닿은 전선 끝: %d개" % _count_endpoints_for("battery", idx, batteries[idx].pos))
			return {"kind": "battery", "index": idx, "title": "전지", "lines": lines5, "controls": [], "note": "스위치를 닫으면 전지에서 닿는 모터·전자석이 켜집니다."}
	return {}


# ---------------------------------------------------------------- 저장 / 불러오기

func to_save_dict() -> Dictionary:
	var m_list: Array = []
	for m in motors:
		m_list.append({
			"pos": [float(m.pos.x), float(m.pos.y)], "mode": int(m.mode), "direction": int(m.direction),
			"rpm": float(m.rpm), "torque": float(m.torque), "angle": float(m.angle),
			"servo_range": float(m.servo_range), "servo_phase": float(m.servo_phase),
		})
	var g_list: Array = []
	for g in gears:
		g_list.append({"pos": [float(g.pos.x), float(g.pos.y)], "size": int(g.size), "angle": float(g.angle)})
	var w_list: Array = []
	for w in wires:
		w_list.append({
			"a": [float(endpoint_pos(w, "a").x), float(endpoint_pos(w, "a").y)],
			"b": [float(endpoint_pos(w, "b").x), float(endpoint_pos(w, "b").y)],
			"a_kind": String(w.get("a_kind", "")), "a_index": int(w.get("a_index", -1)),
			"b_kind": String(w.get("b_kind", "")), "b_index": int(w.get("b_index", -1)),
		})
	var s_list: Array = []
	for s in switches:
		s_list.append({"pos": [float(s.pos.x), float(s.pos.y)], "closed": bool(s.closed)})
	var b_list: Array = []
	for b in batteries:
		b_list.append({"pos": [float(b.pos.x), float(b.pos.y)]})
	var mg_list: Array = []
	for mg in magnets:
		mg_list.append({
			"pos": [float(mg.pos.x), float(mg.pos.y)], "turns": int(mg.turns),
			"winch_gear": int(mg.winch_gear),
		})
	return {"motors": m_list, "gears": g_list, "wires": w_list, "switches": s_list, "batteries": b_list, "magnets": mg_list}


func _v2(a, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if typeof(a) == TYPE_ARRAY and a.size() >= 2:
		return Vector2(float(a[0]), float(a[1]))
	if typeof(a) == TYPE_VECTOR2:
		return a
	return fallback


func from_save_dict(d: Dictionary) -> bool:
	if typeof(d) != TYPE_DICTIONARY:
		return false
	clear_all()
	for bd in d.get("batteries", []):
		add_battery(_v2(bd.get("pos", [])))
	for sd in d.get("switches", []):
		var sw := add_switch(_v2(sd.get("pos", [])), bool(sd.get("closed", false)))
		sw.closed = bool(sd.get("closed", false))
	for gd in d.get("gears", []):
		add_gear(_v2(gd.get("pos", [])), int(gd.get("size", 1)), float(gd.get("angle", 0.0)))
	for md in d.get("motors", []):
		var m := add_motor(_v2(md.get("pos", [])), int(md.get("mode", 0)))
		m.direction = int(md.get("direction", 1))
		m.rpm = clampf(float(md.get("rpm", MOTOR_DEFAULT_RPM)), MOTOR_MIN_RPM, MOTOR_MAX_RPM)
		m.torque = clampf(float(md.get("torque", MOTOR_DEFAULT_TORQUE)), MOTOR_TORQUE_MIN, MOTOR_TORQUE_MAX)
		m.angle = float(md.get("angle", 0.0))
		m.servo_range = clampf(float(md.get("servo_range", SERVO_DEFAULT_RANGE)), SERVO_MIN_RANGE, SERVO_MAX_RANGE)
		m.servo_phase = float(md.get("servo_phase", 0.0))
	for mgd in d.get("magnets", []):
		var mg := add_magnet(_v2(mgd.get("pos", [])), int(mgd.get("turns", COIL_DEFAULT)), int(mgd.get("winch_gear", -1)))
		mg.winch_gear = int(mgd.get("winch_gear", -1))
	for wd in d.get("wires", []):
		var a := _v2(wd.get("a", []))
		var b := _v2(wd.get("b", []))
		add_wire(a, b, String(wd.get("a_kind", "")), int(wd.get("a_index", -1)), String(wd.get("b_kind", "")), int(wd.get("b_index", -1)))
	return true
