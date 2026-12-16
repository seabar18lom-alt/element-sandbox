extends Control
## 실험 캔버스: 원소 격자 텍스처 + 강체 + 선택 표시 + 붓/바닥 미리보기를 그리고,
## 터치(한 손가락=도구, 두 손가락=확대·이동)와 마우스 휠 확대를 처리한다.

signal pointer_pressed(world_pos: Vector2)
signal pointer_dragged(world_pos: Vector2, delta_world: Vector2)
signal pointer_released(world_pos: Vector2)
signal pointer_cancelled()

const WORLD_SIZE := Vector2(160.0, 120.0)
const MIN_ZOOM := 0.75
const MAX_ZOOM := 5.0

var ca_texture: Texture2D = null
var rigid_world: Node = null
var selected_body: RigidBody2D = null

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


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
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

	# 정적 바닥·플랫폼 + 강체
	if rigid_world != null:
		for e in rigid_world.get_static_rects():
			draw_rect(e.rect, e.color)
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

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 월드 테두리
	draw_rect(Rect2(origin, WORLD_SIZE * s), Color(1, 1, 1, 0.10), false, 1.0)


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
	else:
		draw_set_transform(origin + b.position * s, b.rotation, Vector2(s, s))
		var sz: Vector2 = info.size + Vector2(2.4, 2.4)
		draw_rect(Rect2(-sz * 0.5, sz), c, false, 0.8)
		draw_set_transform(origin, 0.0, Vector2(s, s))
