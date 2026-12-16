extends Control
## 실험 캔버스: 원소 격자 텍스처 + 강체 + 선택 표시 + 붓/바닥 미리보기를 그리고,
## 터치(한 손가락=도구, 두 손가락=확대·이동)와 마우스 휠 확대를 처리한다.

signal pointer_pressed(world_pos: Vector2)
signal pointer_dragged(world_pos: Vector2, delta_world: Vector2)
signal pointer_released(world_pos: Vector2)
signal pointer_cancelled()

const Materials = preload("res://scripts/sim/materials.gd")

const WORLD_SIZE := Vector2(160.0, 120.0)
const MIN_ZOOM := 0.75
const MAX_ZOOM := 5.0

var ca_texture: Texture2D = null
var rigid_world: Node = null
var machine_world: Node = null
var selected_body: RigidBody2D = null
var selected_machine: Dictionary = {}

var wire_preview_active := false
var wire_preview_from := Vector2.ZERO
var wire_preview_to := Vector2.ZERO

var fit_scale := 1.0
var fit_offset := Vector2.ZERO
var zoom := 1.0
var pan := Vector2.ZERO

var brush_visible := false
var brush_world := Vector2.ZERO
var brush_radius := 6.0

var floor_preview_active := false
var floor_preview_from := Vector2.ZERO
var floor_preview_to := Vector2.ZERO

var _mouse_down := false
var _last_world := Vector2.ZERO
var _touches: Dictionary = {}
## 서랍·대화상자 등 UI가 덮은 화면 영역(뷰포트 좌표). 여기서 시작한 터치는 캔버스가 받지 않는다.
var blocked_rects: Array = []
var _gesture_active := false
var _gesture_start_dist := 1.0
var _gesture_start_zoom := 1.0
var _gesture_world_mid := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(_on_resized)
	_on_resized()
	set_process(true)


func _process(_delta: float) -> void:
	queue_redraw()


func _on_resized() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	fit_scale = minf(size.x / WORLD_SIZE.x, size.y / WORLD_SIZE.y)
	fit_offset = (size - WORLD_SIZE * fit_scale) * 0.5
	_clamp_pan()
	queue_redraw()


func get_view_scale() -> float:
	return fit_scale * zoom


func get_view_origin() -> Vector2:
	return fit_offset + pan


func screen_to_world(local_pos: Vector2) -> Vector2:
	return (local_pos - get_view_origin()) / maxf(get_view_scale(), 0.0001)


func world_to_screen(world_pos: Vector2) -> Vector2:
	return get_view_origin() + world_pos * get_view_scale()


func reset_view() -> void:
	zoom = 1.0
	pan = Vector2.ZERO
	_clamp_pan()
	queue_redraw()


func _clamp_pan() -> void:
	var s := fit_scale * zoom
	var ww := WORLD_SIZE.x * s
	var wh := WORLD_SIZE.y * s
	if ww <= size.x + 0.01:
		pan.x = 0.0
	else:
		pan.x = clampf(pan.x, (size.x - ww) - fit_offset.x, -fit_offset.x)
	if wh <= size.y + 0.01:
		pan.y = 0.0
	else:
		pan.y = clampf(pan.y, (size.y - wh) - fit_offset.y, -fit_offset.y)


# ---------------------------------------------------------------- 입력

func _to_local_from_viewport(v: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * v


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(event.position, 1.12)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(event.position, 1.0 / 1.12)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if _gesture_active or _mouse_down:
				accept_event()
				return
			_mouse_down = true
			_last_world = screen_to_world(event.position)
			pointer_pressed.emit(_last_world)
			accept_event()


func _is_blocked(vp_pos: Vector2) -> bool:
	for r in blocked_rects:
		if (r as Rect2).has_point(vp_pos):
			return true
	return false


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _is_blocked(event.position):
			return
		var p := _to_local_from_viewport(event.position)
		if event.pressed:
			if Rect2(Vector2.ZERO, size).has_point(p):
				_touches[event.index] = p
				if _touches.size() >= 2 and not _gesture_active:
					_begin_gesture()
		else:
			_touches.erase(event.index)
			if _gesture_active and _touches.size() < 2:
				_gesture_active = false
	elif event is InputEventScreenDrag:
		if _touches.has(event.index):
			_touches[event.index] = _to_local_from_viewport(event.position)
			if _gesture_active:
				_update_gesture()
	elif _mouse_down and not _gesture_active:
		if event is InputEventMouseMotion:
			var local := _to_local_from_viewport(event.position)
			var w := screen_to_world(local)
			var dw := w - _last_world
			_last_world = w
			pointer_dragged.emit(w, dw)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_mouse_down = false
			var w2 := screen_to_world(_to_local_from_viewport(event.position))
			pointer_released.emit(w2)


func _touch_points() -> Array:
	var pts: Array = []
	for k in _touches.keys():
		pts.append(_touches[k])
	return pts


func _begin_gesture() -> void:
	_gesture_active = true
	if _mouse_down:
		_mouse_down = false
		pointer_cancelled.emit()
	var pts := _touch_points()
	if pts.size() < 2:
		return
	_gesture_start_dist = maxf(pts[0].distance_to(pts[1]), 1.0)
	_gesture_start_zoom = zoom
	var mid: Vector2 = (pts[0] + pts[1]) * 0.5
	_gesture_world_mid = screen_to_world(mid)


func _update_gesture() -> void:
	var pts := _touch_points()
	if pts.size() < 2:
		return
	var dist := maxf(pts[0].distance_to(pts[1]), 1.0)
	var mid: Vector2 = (pts[0] + pts[1]) * 0.5
	zoom = clampf(_gesture_start_zoom * dist / _gesture_start_dist, MIN_ZOOM, MAX_ZOOM)
	var s := fit_scale * zoom
	pan = mid - fit_offset - _gesture_world_mid * s
	_clamp_pan()
	queue_redraw()


func _zoom_at(local_pos: Vector2, factor: float) -> void:
	var old_zoom := zoom
	var new_zoom := clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(old_zoom, new_zoom):
		return
	var w := screen_to_world(local_pos)
	zoom = new_zoom
	var s := fit_scale * zoom
	pan = local_pos - fit_offset - w * s
	_clamp_pan()
	queue_redraw()


# ---------------------------------------------------------------- 그리기

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.042, 0.060))
	var s := get_view_scale()
	var origin := get_view_origin()
	if s <= 0.0:
		return
	draw_set_transform(origin, 0.0, Vector2(s, s))

	# 실험판 + 원소 격자
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color(0.075, 0.086, 0.118))
	if ca_texture != null:
		draw_texture_rect(ca_texture, Rect2(Vector2.ZERO, WORLD_SIZE), false)

	# 정적 바닥·플랫폼 → 기계·전기 → 강체
	if rigid_world != null:
		for e in rigid_world.get_static_rects():
			draw_rect(e.rect, e.color)
	if machine_world != null:
		_draw_machines()
	if rigid_world != null:
		for b in rigid_world.get_bodies():
			_draw_body(b)

	# 선택 강조
	if selected_body != null and is_instance_valid(selected_body) and selected_body.is_inside_tree():
		_draw_selection(selected_body, origin, s)

	# 바닥 미리보기
	if floor_preview_active:
		var lx := minf(floor_preview_from.x, floor_preview_to.x)
		var rx := maxf(floor_preview_from.x, floor_preview_to.x)
		if rx - lx < 6.0:
			lx = floor_preview_from.x - 12.0
			rx = floor_preview_from.x + 12.0
		var cy := clampf((floor_preview_from.y + floor_preview_to.y) * 0.5, 10.0, 113.0)
		draw_rect(Rect2(lx, cy - 2.0, rx - lx, 4.0), Color(0.55, 0.72, 0.95, 0.55))

	# 붓 미리보기
	if brush_visible:
		draw_arc(brush_world, brush_radius, 0.0, TAU, 40, Color(1, 1, 1, 0.7), 0.5)

	# 전선 미리보기(첫 번째 탭 ~ 현재 위치)
	if wire_preview_active:
		draw_line(wire_preview_from, wire_preview_to, Color(1.0, 0.82, 0.42, 0.95), 0.7)
		draw_arc(wire_preview_from, 1.4, 0.0, TAU, 14, Color(1.0, 0.82, 0.42, 0.95), 0.7)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 월드 테두리
	draw_rect(Rect2(origin, WORLD_SIZE * s), Color(1, 1, 1, 0.10), false, 1.0)


# ---------------------------------------------------------------- 기계·전기 그리기

func _draw_machines() -> void:
	var mw = machine_world
	# 1) 전선
	for i in range(mw.wires.size()):
		var w: Dictionary = mw.wires[i]
		var a: Vector2 = mw.endpoint_pos(w, "a")
		var b: Vector2 = mw.endpoint_pos(w, "b")
		var col: Color = Color(1.0, 0.74, 0.28, 0.95) if bool(w.get("powered", false)) else Color(0.52, 0.40, 0.26, 0.88)
		draw_line(a, b, col, 1.1)
		draw_circle(a, 0.75, col)
		draw_circle(b, 0.75, col)
	# 2) 전지
	for bat in mw.batteries:
		var p: Vector2 = bat.pos
		draw_rect(Rect2(p - Vector2(3.4, 2.3), Vector2(6.8, 4.6)), Color(0.85, 0.74, 0.24))
		draw_rect(Rect2(p - Vector2(3.4, 2.3), Vector2(6.8, 4.6)), Color(1.0, 0.93, 0.62), false, 0.5)
		draw_line(p + Vector2(-1.8, 0.0), p + Vector2(1.8, 0.0), Color(0.12, 0.10, 0.05), 0.7)
		draw_line(p + Vector2(0.0, -1.3), p + Vector2(0.0, 1.3), Color(0.12, 0.10, 0.05), 0.7)
		draw_rect(Rect2(p + Vector2(2.2, -1.0), Vector2(1.2, 2.0)), Color(0.95, 0.86, 0.45))
	# 3) 스위치
	for sw in mw.switches:
		var p2: Vector2 = sw.pos
		draw_circle(p2, 3.2, Color(0.13, 0.16, 0.23))
		draw_arc(p2, 3.2, 0.0, TAU, 22, Color(0.60, 0.66, 0.78), 0.5)
		draw_circle(p2 + Vector2(-2.3, 0.8), 0.8, Color(0.85, 0.88, 0.94))
		draw_circle(p2 + Vector2(2.3, 0.8), 0.8, Color(0.85, 0.88, 0.94))
		if bool(sw.closed):
			draw_line(p2 + Vector2(-2.3, 0.8), p2 + Vector2(2.3, 0.8), Color(0.45, 0.95, 0.50), 1.0)
		else:
			draw_line(p2 + Vector2(-2.3, 0.8), p2 + Vector2(1.9, -2.4), Color(1.0, 0.50, 0.40), 1.0)
	# 4) 기어
	for g in mw.gears:
		_draw_gear(g)
	# 5) 모터
	for m in mw.motors:
		_draw_motor(m)
	# 6) 전자석 (로프 포함)
	for mg in mw.magnets:
		_draw_magnet(mg, mw)
	# 7) 선택 강조
	if not selected_machine.is_empty():
		var sel := selected_machine
		var sp: Vector2 = mw.component_pos(String(sel.get("kind", "")), int(sel.get("index", -1)))
		var sr := 5.0
		if String(sel.get("kind", "")) == "gear":
			var gm = mw.get_machine(sel)
			if not gm.is_empty():
				sr = float(gm.radius) + 1.2
		draw_arc(sp, sr, 0.0, TAU, 32, Color(1.0, 0.86, 0.25), 0.8)


func _draw_gear(g: Dictionary) -> void:
	var c: Vector2 = g.pos
	var r: float = float(g.radius)
	var ang: float = float(g.angle)
	var teeth: int = int(g.teeth)
	var cols := [Color(0.45, 0.66, 0.90), Color(0.64, 0.58, 0.90), Color(0.90, 0.62, 0.32)]
	var body_col: Color = cols[int(g.size)]
	var dark := body_col.darkened(0.45)
	var i := 0
	while i < teeth:
		var a: float = ang + TAU * float(i) / float(teeth)
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * (r - 0.15), c + dir * (r + 0.75), body_col.lightened(0.12), 0.9)
		i += 1
	draw_circle(c, r, Color(0.12, 0.15, 0.21))
	draw_arc(c, r, 0.0, TAU, 40, body_col, 1.2)
	draw_arc(c, maxf(r - 1.3, 1.0), 0.0, TAU, 36, dark, 0.7)
	var spoke_dir := Vector2(cos(ang), sin(ang))
	var perp := Vector2(-sin(ang), cos(ang))
	draw_line(c, c + spoke_dir * (r - 1.6), body_col.lightened(0.30), 0.9)
	draw_line(c, c + perp * (r - 1.6), dark.lightened(0.20), 0.7)
	draw_circle(c, 1.4, body_col)
	if absf(float(g.omega)) > 0.001:
		# 회전 방향 화살표(작은 호)
		var sgn: float = 1.0 if float(g.omega) > 0.0 else -1.0
		var ar := maxf(r - 2.4, 1.2)
		var a0: float = ang + 0.5
		var a1: float = ang + 0.5 + 0.9 * sgn
		draw_arc(c, ar, a0, a1, 10, Color(1, 1, 1, 0.55), 0.6)
		var tip := c + Vector2(cos(a1), sin(a1)) * ar
		var tdir := Vector2(-sin(a1), cos(a1)) * sgn
		var nrm := Vector2(cos(a1), sin(a1))
		draw_line(tip, tip - tdir * 1.2 + nrm * 0.7, Color(1, 1, 1, 0.55), 0.6)
		draw_line(tip, tip - tdir * 1.2 - nrm * 0.7, Color(1, 1, 1, 0.55), 0.6)


func _draw_motor(m: Dictionary) -> void:
	var c: Vector2 = m.pos
	var mode: int = int(m.mode)
	var cols := [Color(0.36, 0.70, 1.0), Color(0.80, 0.54, 1.0), Color(0.30, 0.88, 0.74)]
	var col: Color = cols[clampi(mode, 0, 2)]
	var running: bool = bool(m.running)
	if not running:
		col = col.darkened(0.50)
	if mode == 1:
		var rr: float = deg_to_rad(float(m.servo_range))
		draw_arc(c, 4.6, -rr, rr, 24, Color(0.80, 0.54, 1.0, 0.55), 0.6)
	draw_circle(c, 3.3, Color(0.09, 0.11, 0.16))
	draw_arc(c, 3.3, 0.0, TAU, 24, col, 1.2)
	var needle := Vector2(cos(float(m.angle)), sin(float(m.angle)))
	draw_line(c, c + needle * 2.7, col.lightened(0.35) if running else col, 0.9)
	draw_circle(c, 0.95, col)


func _draw_magnet(mg: Dictionary, mw) -> void:
	var c: Vector2 = mg.pos
	var wg: int = int(mg.winch_gear)
	if wg >= 0 and wg < mw.gears.size():
		var gc: Vector2 = mw.gears[wg].pos
		draw_line(gc, c, Color(0.74, 0.64, 0.46, 0.95), 0.6)
	var pw: bool = bool(mg.powered)
	if pw:
		draw_arc(c, 26.0, 0.0, TAU, 48, Color(1.0, 0.72, 0.30, 0.20), 0.5)
		draw_circle(c, 7.5, Color(1.0, 0.62, 0.22, 0.14))
	var col := Color(1.0, 0.66, 0.30) if pw else Color(0.56, 0.40, 0.28)
	var half := Vector2(2.7, 3.2)
	draw_rect(Rect2(c - half, half * 2.0), Color(0.11, 0.12, 0.17))
	draw_rect(Rect2(c - half, half * 2.0), col, false, 0.7)
	var turns: int = int(mg.turns)
	var marks: int = clampi(turns / 10, 1, 10)
	for k in range(marks):
		var yy: float = c.y - 2.3 + 4.6 * ((float(k) + 0.5) / float(marks))
		draw_line(Vector2(c.x - 2.1, yy), Vector2(c.x + 2.1, yy), col, 0.55)
	if pw:
		draw_circle(c + Vector2(0.0, 3.6), 0.8, Color(1.0, 0.93, 0.60))


func _draw_body(b: RigidBody2D) -> void:
	if not is_instance_valid(b):
		return
	var info: Dictionary = b.get_meta("info")
	var color: Color = info.color
	if info.shape == "circle":
		var pos: Vector2 = b.position
		var r: float = info.radius
		draw_circle(pos, r, color)
		draw_arc(pos, r, 0.0, TAU, 28, color.lightened(0.45), 0.5)
		var dir := Vector2.from_angle(b.rotation)
		draw_line(pos, pos + dir * r * 0.78, color.darkened(0.45), 0.8)
		if info.kind == "iron":
			draw_circle(pos, r * 0.42, color.lightened(0.20))
		elif info.kind == "feather":
			var perp := dir.orthogonal()
			draw_line(pos - dir * r * 0.5 + perp * r * 0.15, pos + dir * r * 0.55 - perp * r * 0.10, color.darkened(0.30), 0.5)
			draw_line(pos - dir * r * 0.45 - perp * r * 0.20, pos + dir * r * 0.40 + perp * r * 0.25, color.darkened(0.30), 0.5)
	elif String(info.shape) == "blob":
		var origin2 := get_view_origin()
		var s2 := get_view_scale()
		draw_set_transform(origin2 + b.position * s2, b.rotation, Vector2(s2, s2))
		for run in info.runs:
			var rr: Rect2 = run[0]
			var mc: Color = Materials.COLORS[int(run[1])]
			draw_rect(rr, mc)
			draw_rect(rr, mc.lightened(0.32), false, 0.25)
		draw_set_transform(origin2, 0.0, Vector2(s2, s2))
	else:
		var origin := get_view_origin()
		var s := get_view_scale()
		draw_set_transform(origin + b.position * s, b.rotation, Vector2(s, s))
		var sz: Vector2 = info.size
		var rect := Rect2(-sz * 0.5, sz)
		draw_rect(rect, color)
		draw_rect(rect, color.lightened(0.40), false, 0.5)
		draw_line(Vector2(-sz.x * 0.5, 0.0), Vector2(sz.x * 0.5, 0.0), color.darkened(0.30), 0.4)
		draw_set_transform(origin, 0.0, Vector2(s, s))


func _draw_selection(b: RigidBody2D, origin: Vector2, s: float) -> void:
	var info: Dictionary = b.get_meta("info")
	var c := Color(1.0, 0.86, 0.25)
	if info.shape == "circle":
		draw_arc(b.position, float(info.radius) + 1.3, 0.0, TAU, 32, c, 0.8)
	elif String(info.shape) == "blob":
		draw_set_transform(origin + b.position * s, b.rotation, Vector2(s, s))
		var bnd: Rect2 = info.bounds_local
		draw_rect(bnd.grow(0.8), c, false, 0.8)
		draw_set_transform(origin, 0.0, Vector2(s, s))
	else:
		draw_set_transform(origin + b.position * s, b.rotation, Vector2(s, s))
		var sz: Vector2 = info.size + Vector2(2.4, 2.4)
		draw_rect(Rect2(-sz * 0.5, sz), c, false, 0.8)
		draw_set_transform(origin, 0.0, Vector2(s, s))
