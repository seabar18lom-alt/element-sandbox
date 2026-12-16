extends Control
## Sandbox Lab — 1단계 실측 빌드의 메인 화면.
## 왼쪽: 탭(원소/기계)·도구·붓 크기 / 가운데: 실험 캔버스 + 계기판 / 아래: 재생·배속·매질·프리셋.

const Materials = preload("res://scripts/sim/materials.gd")
const CAGrid = preload("res://scripts/sim/ca_grid.gd")
const Medium = preload("res://scripts/sim/medium.gd")
const RigidWorld = preload("res://scripts/sim/rigid_world.gd")
const CanvasViewScript = preload("res://scripts/ui/canvas_view.gd")
const EnergyPanelScript = preload("res://scripts/ui/energy_panel.gd")
const ThemeBuilder = preload("res://scripts/ui/theme_builder.gd")

const CA_W := 160
const CA_H := 120
const TICK_HZ := 30.0
const VERSION_TEXT := "v0.1.0-alpha.1"
const BRUSH_SIZES := [3.0, 6.0, 11.0]
const BRUSH_NAMES := ["작게", "보통", "크게"]
const BOX_SIZE := Vector2(12.0, 8.0)
const BALL_RADIUS := 5.0

# 모델
var grid: CAGrid
var rigid: RigidWorld
var ca_image: Image
var ca_texture: ImageTexture
var _tex_dirty := true

var _font_regular: Font
var _font_bold: Font

var _tool_defs: Dictionary = {}
var _tool_ids_by_tab: Dictionary = {"elements": [], "machines": []}
var _current_tool := "mat_sand"
var _current_material := 1
var _tab := "elements"
var _brush_index := 1

var paused := false
var speed := 1.0
var _accum := 0.0
var _tick_ms_avg := 0.0
var _medium_level := Medium.Level.NORMAL

var _selected_body: RigidBody2D = null
var _drag_body: RigidBody2D = null
var _grab_offset := Vector2.ZERO
var _last_stroke_world := Vector2.ZERO
var _floor_start := Vector2.ZERO
var _floor_end := Vector2.ZERO

# UI 참조
var _hud_label: Label
var _canvas: Control
var _canvas_holder: Control
var _energy_panel: PanelContainer
var _pause_button: Button
var _hint_label: Label
var _notice_panel: PanelContainer
var _notice_label: Label
var _notice_timer: Timer
var _tool_grid: GridContainer
var _tab_buttons: Dictionary = {}
var _tool_buttons: Dictionary = {}
var _brush_buttons: Array[Button] = []
var _speed_buttons: Dictionary = {}
var _medium_buttons: Array[Button] = []
var _preset_button: Button
var _tool_group: ButtonGroup


func _ready() -> void:
	_font_regular = load("res://assets/fonts/NanumGothic-Regular.ttf")
	_font_bold = load("res://assets/fonts/NanumGothic-Bold.ttf")
	theme = ThemeBuilder.build(_font_regular, _font_bold)
	_build_tool_defs()

	grid = CAGrid.new()
	var initial := grid.update_rgb()
	ca_image = Image.create_from_data(CA_W, CA_H, false, Image.FORMAT_RGB8, initial)
	ca_texture = ImageTexture.create_from_image(ca_image)

	rigid = RigidWorld.new()
	rigid.name = "RigidWorld"
	add_child(rigid)
	rigid.set_medium(_medium_level)

	_build_ui()
	_rebuild_tool_grid()
	_sync_tool_buttons()
	_select_tool("mat_sand")
	_show_notice("왼쪽에서 도구를 고르고 캔버스를 드래그해 보세요. 두 손가락으로 확대·이동할 수 있어요.")
	set_process(true)


func _exit_tree() -> void:
	if paused:
		PhysicsServer2D.set_active(true)


func _build_tool_defs() -> void:
	_tool_defs = {
		"mat_sand": {"id": "mat_sand", "label": "모래", "material": Materials.SAND, "hint": "드래그하면 모래가 쏟아져 쌓입니다."},
		"mat_water": {"id": "mat_water", "label": "물", "material": Materials.WATER, "hint": "물은 아래로 흐르고 옆으로 퍼집니다. 불 옆에 닿으면 불을 끄고 함께 사라집니다."},
		"mat_stone": {"id": "mat_stone", "label": "돌", "material": Materials.STONE, "hint": "움직이지 않는 벽입니다. 칠해 두면 입자가 막힙니다."},
		"mat_wood": {"id": "mat_wood", "label": "나무", "material": Materials.WOOD, "hint": "불이 닿으면 옮겨붙어 연기와 재를 남깁니다."},
		"mat_fire": {"id": "mat_fire", "label": "불", "material": Materials.FIRE, "hint": "나무를 태우고 잠시 뒤 연기나 재가 됩니다."},
		"mat_smoke": {"id": "mat_smoke", "label": "연기", "material": Materials.SMOKE, "hint": "위로 떠오르며 바람에 밀립니다."},
		"mat_ash": {"id": "mat_ash", "label": "재", "material": Materials.ASH, "hint": "가볍게 떨어지고 바람에 날립니다."},
		"wind": {"id": "wind", "label": "바람", "hint": "드래그한 방향으로 연기·재·불을 밀어냅니다."},
		"erase": {"id": "erase", "label": "지우개", "hint": "드래그한 부분의 입자를 지웁니다."},
		"box": {"id": "box", "label": "상자", "hint": "탭한 곳에 상자를 놓습니다. 집기 도구로 끌어 옮길 수 있습니다."},
		"ball": {"id": "ball", "label": "공", "hint": "탭한 곳에 공(원)을 놓습니다. 굴러가고 튈 수 있습니다."},
		"floor": {"id": "floor", "label": "바닥", "hint": "가로로 드래그해 움직이지 않는 발판을 만듭니다."},
		"pick": {"id": "pick", "label": "집기·선택", "hint": "물체를 탭하면 계기판이 뜨고, 끌면 옮길 수 있습니다."},
	}
	_tool_ids_by_tab = {
		"elements": ["mat_sand", "mat_water", "mat_stone", "mat_wood", "mat_fire", "mat_smoke", "mat_ash", "wind", "erase"],
		"machines": ["box", "ball", "floor", "pick"],
	}


# ---------------------------------------------------------------- UI 구성

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = ThemeBuilder.COL_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 0)
	add_child(root_vbox)

	root_vbox.add_child(_build_top_bar())

	var center := HBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 0)
	root_vbox.add_child(center)
	center.add_child(_build_left_panel())
	center.add_child(_build_canvas_holder())

	root_vbox.add_child(_build_bottom_bar())


func _build_top_bar() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 54)
	var sb := ThemeBuilder.make_box(ThemeBuilder.COL_PANEL, Color(0.15, 0.18, 0.26), 0, 14, 4)
	sb.border_width_top = 0
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 1
	panel.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	panel.add_child(hb)

	var title := Label.new()
	title.text = "Sandbox Lab"
	title.add_theme_font_override("font", _font_bold)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.55, 0.80, 1.0))
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(title)

	var ver := Label.new()
	ver.text = VERSION_TEXT
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color(0.55, 0.60, 0.70))
	ver.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(ver)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)

	_hud_label = Label.new()
	_hud_label.text = "FPS --  |  CA 틱 -- ms  |  입자 0  |  매질 보통"
	_hud_label.add_theme_font_size_override("font_size", 16)
	_hud_label.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
	_hud_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(_hud_label)

	var fit_btn := Button.new()
	fit_btn.text = "화면 맞춤"
	fit_btn.focus_mode = Control.FOCUS_NONE
	fit_btn.custom_minimum_size = Vector2(92, 40)
	fit_btn.add_theme_font_size_override("font_size", 15)
	fit_btn.pressed.connect(_on_fit_view_pressed)
	hb.add_child(fit_btn)
	return panel


func _build_left_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(238, 0)
	var sb := ThemeBuilder.make_box(ThemeBuilder.COL_PANEL, Color(0.15, 0.18, 0.26), 0, 0, 0)
	sb.border_width_top = 0
	sb.border_width_left = 0
	sb.border_width_bottom = 0
	sb.border_width_right = 1
	panel.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# 탭
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	vbox.add_child(tab_row)
	var tab_group := ButtonGroup.new()
	for entry in [["elements", "원소"], ["machines", "기계"]]:
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.button_group = tab_group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_tab_pressed.bind(entry[0]))
		tab_row.add_child(b)
		_tab_buttons[entry[0]] = b
	_tab_buttons["elements"].button_pressed = true

	# 도구 그리드
	_tool_grid = GridContainer.new()
	_tool_grid.columns = 2
	_tool_grid.add_theme_constant_override("h_separation", 6)
	_tool_grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(_tool_grid)
	_tool_group = ButtonGroup.new()

	# 붓 크기
	var brush_label := Label.new()
	brush_label.text = "붓 크기"
	brush_label.add_theme_font_size_override("font_size", 14)
	brush_label.add_theme_color_override("font_color", ThemeBuilder.COL_MUTED)
	vbox.add_child(brush_label)

	var brush_row := HBoxContainer.new()
	brush_row.add_theme_constant_override("separation", 6)
	vbox.add_child(brush_row)
	var brush_group := ButtonGroup.new()
	for i in range(BRUSH_SIZES.size()):
		var bb := Button.new()
		bb.text = BRUSH_NAMES[i]
		bb.toggle_mode = true
		bb.button_group = brush_group
		bb.focus_mode = Control.FOCUS_NONE
		bb.custom_minimum_size = Vector2(0, 40)
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bb.add_theme_font_size_override("font_size", 14)
		bb.pressed.connect(_on_brush_size_pressed.bind(i))
		brush_row.add_child(bb)
		_brush_buttons.append(bb)
	_brush_buttons[_brush_index].button_pressed = true

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	_hint_label = Label.new()
	_hint_label.text = ""
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 14)
	_hint_label.add_theme_color_override("font_color", ThemeBuilder.COL_MUTED)
	_hint_label.custom_minimum_size = Vector2(0, 64)
	vbox.add_child(_hint_label)
	return panel


func _build_canvas_holder() -> Control:
	_canvas_holder = Control.new()
	_canvas_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_holder.clip_contents = true
	_canvas_holder.custom_minimum_size = Vector2(360, 300)

	_canvas = CanvasViewScript.new()
	_canvas.rigid_world = rigid
	_canvas.ca_texture = ca_texture
	_canvas.brush_radius = BRUSH_SIZES[_brush_index]
	_canvas_holder.add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.pointer_pressed.connect(_on_pointer_pressed)
	_canvas.pointer_dragged.connect(_on_pointer_dragged)
	_canvas.pointer_released.connect(_on_pointer_released)
	_canvas.pointer_cancelled.connect(_on_pointer_cancelled)

	# 안내 문구(토스트)
	_notice_panel = PanelContainer.new()
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.08, 0.10, 0.145, 0.93)
	nsb.border_color = Color(0.24, 0.32, 0.48)
	nsb.set_border_width_all(1)
	nsb.set_corner_radius_all(9)
	nsb.content_margin_left = 14
	nsb.content_margin_right = 14
	nsb.content_margin_top = 8
	nsb.content_margin_bottom = 8
	_notice_panel.add_theme_stylebox_override("panel", nsb)
	_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_panel.anchor_left = 0.5
	_notice_panel.anchor_right = 0.5
	_notice_panel.anchor_top = 1.0
	_notice_panel.anchor_bottom = 1.0
	_notice_panel.offset_left = -320.0
	_notice_panel.offset_right = 320.0
	_notice_panel.offset_top = -60.0
	_notice_panel.offset_bottom = -12.0
	_notice_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notice_panel.visible = false
	_canvas_holder.add_child(_notice_panel)
	_notice_label = Label.new()
	_notice_label.text = ""
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_label.add_theme_font_size_override("font_size", 15)
	_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_panel.add_child(_notice_label)

	_notice_timer = Timer.new()
	_notice_timer.one_shot = true
	_notice_timer.wait_time = 4.5
	_notice_timer.timeout.connect(_on_notice_timeout)
	add_child(_notice_timer)

	# 에너지 계기판 (오른쪽 위)
	_energy_panel = EnergyPanelScript.new()
	_canvas_holder.add_child(_energy_panel)
	_energy_panel.anchor_left = 1.0
	_energy_panel.anchor_right = 1.0
	_energy_panel.anchor_top = 0.0
	_energy_panel.anchor_bottom = 0.0
	_energy_panel.offset_left = -304.0
	_energy_panel.offset_right = -10.0
	_energy_panel.offset_top = 10.0
	_energy_panel.offset_bottom = 258.0
	_energy_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_energy_panel.visible = false
	_energy_panel.close_requested.connect(_on_energy_close)
	return _canvas_holder


func _build_bottom_bar() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 62)
	var sb := ThemeBuilder.make_box(ThemeBuilder.COL_PANEL, Color(0.15, 0.18, 0.26), 0, 12, 6)
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.border_width_top = 1
	panel.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	panel.add_child(hb)

	_pause_button = Button.new()
	_pause_button.text = "일시정지"
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.custom_minimum_size = Vector2(100, 46)
	_pause_button.pressed.connect(_on_pause_pressed)
	hb.add_child(_pause_button)

	var step_btn := Button.new()
	step_btn.text = "한 틱"
	step_btn.focus_mode = Control.FOCUS_NONE
	step_btn.custom_minimum_size = Vector2(76, 46)
	step_btn.pressed.connect(_on_step_pressed)
	hb.add_child(step_btn)

	hb.add_child(VSeparator.new())

	var speed_group := ButtonGroup.new()
	for entry in [[0.25, "0.25×"], [0.5, "0.5×"], [1.0, "1×"], [2.0, "2×"]]:
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.button_group = speed_group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(58, 44)
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(_on_speed_pressed.bind(entry[0]))
		hb.add_child(b)
		_speed_buttons[entry[0]] = b
	_speed_buttons[1.0].button_pressed = true

	hb.add_child(VSeparator.new())

	var ml := Label.new()
	ml.text = "매질"
	ml.add_theme_font_size_override("font_size", 15)
	ml.add_theme_color_override("font_color", ThemeBuilder.COL_MUTED)
	ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(ml)

	var med_group := ButtonGroup.new()
	var widths := [58.0, 86.0, 62.0, 86.0]
	for i in range(4):
		var b := Button.new()
		b.text = Medium.NAMES[i]
		b.toggle_mode = true
		b.button_group = med_group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(widths[i], 44)
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(_on_medium_pressed.bind(i))
		hb.add_child(b)
		_medium_buttons.append(b)
	_medium_buttons[_medium_level].button_pressed = true

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)

	_preset_button = Button.new()
	_preset_button.text = "깃털 vs 쇠공"
	_preset_button.focus_mode = Control.FOCUS_NONE
	_preset_button.custom_minimum_size = Vector2(150, 46)
	_preset_button.pressed.connect(_on_preset_pressed)
	hb.add_child(_preset_button)
	return panel


func _make_swatch(c: Color) -> ImageTexture:
	var n := 18
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	img.fill(c)
	for i in range(n):
		img.set_pixel(i, 0, c.lightened(0.35))
		img.set_pixel(i, n - 1, c.lightened(0.35))
		img.set_pixel(0, i, c.lightened(0.35))
		img.set_pixel(n - 1, i, c.lightened(0.35))
	return ImageTexture.create_from_image(img)


func _rebuild_tool_grid() -> void:
	for c in _tool_grid.get_children():
		_tool_grid.remove_child(c)
		c.queue_free()
	_tool_buttons.clear()
	for id in _tool_ids_by_tab[_tab]:
		var def: Dictionary = _tool_defs[id]
		var b := Button.new()
		b.text = String(def.label)
		b.toggle_mode = true
		b.button_group = _tool_group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		if def.has("material") and int(def.material) != 0:
			b.icon = _make_swatch(Materials.COLORS[int(def.material)])
			b.add_theme_constant_override("icon_max_width", 18)
		elif id == "erase":
			b.icon = _make_swatch(Color(0.30, 0.33, 0.40))
			b.add_theme_constant_override("icon_max_width", 18)
		elif id == "wind":
			b.icon = _make_swatch(Color(0.62, 0.80, 0.96))
			b.add_theme_constant_override("icon_max_width", 18)
		b.pressed.connect(_select_tool.bind(id))
		_tool_grid.add_child(b)
		_tool_buttons[id] = b


func _sync_tool_buttons() -> void:
	for id in _tool_buttons.keys():
		var b: Button = _tool_buttons[id]
		b.button_pressed = (id == _current_tool)


# ---------------------------------------------------------------- UI 동작

func _on_tab_pressed(tab: String) -> void:
	_tab = tab
	_rebuild_tool_grid()
	if not _tool_ids_by_tab[tab].has(_current_tool):
		_select_tool(_tool_ids_by_tab[tab][0])
	else:
		_sync_tool_buttons()


func _select_tool(id: String) -> void:
	if not _tool_defs.has(id):
		return
	var def: Dictionary = _tool_defs[id]
	_current_tool = id
	_current_material = int(def.get("material", 0))
	_sync_tool_buttons()
	_hint_label.text = String(def.hint)
	if _canvas != null:
		_canvas.brush_visible = false
		_canvas.floor_preview_active = false
		_canvas.brush_radius = BRUSH_SIZES[_brush_index]
		_canvas.queue_redraw()


func _on_brush_size_pressed(i: int) -> void:
	_brush_index = i
	if _canvas != null:
		_canvas.brush_radius = BRUSH_SIZES[_brush_index]
		_canvas.queue_redraw()


func _on_speed_pressed(value: float) -> void:
	speed = value


func _on_pause_pressed() -> void:
	_set_paused(not paused)


func _set_paused(value: bool) -> void:
	paused = value
	if _pause_button != null:
		_pause_button.text = "재생" if paused else "일시정지"
	PhysicsServer2D.set_active(not paused)


func _on_step_pressed() -> void:
	_simulate_tick()
	_accum = 0.0


func _on_medium_pressed(level: int) -> void:
	_select_medium(level, true)


func _select_medium(level: int, announce: bool) -> void:
	_medium_level = clampi(level, 0, 3)
	if rigid != null:
		rigid.set_medium(_medium_level)
	for i in range(_medium_buttons.size()):
		_medium_buttons[i].button_pressed = (i == _medium_level)
	if announce:
		_show_notice("매질: %s — %s" % [Medium.NAMES[_medium_level], Medium.DESCRIPTIONS[_medium_level]])


func _on_preset_pressed() -> void:
	_selected_body = null
	_drag_body = null
	if _canvas != null:
		_canvas.selected_body = null
	if _energy_panel != null:
		_energy_panel.visible = false
	_set_paused(false)
	rigid.preset_feather_iron()
	_show_notice("물체를 초기화하고 깃털과 쇠공을 같은 높이에 놓았습니다. 매질을 바꾼 뒤 다시 눌러 비교해 보세요.")


func _on_fit_view_pressed() -> void:
	if _canvas != null:
		_canvas.reset_view()


func _on_energy_close() -> void:
	_selected_body = null
	_drag_body = null
	if _canvas != null:
		_canvas.selected_body = null
	if _energy_panel != null:
		_energy_panel.visible = false


func _on_notice_timeout() -> void:
	if _notice_panel != null:
		_notice_panel.visible = false


func _show_notice(text: String) -> void:
	if _notice_label == null:
		return
	_notice_label.text = text
	_notice_panel.visible = true
	_notice_timer.start(4.5)


# ---------------------------------------------------------------- 캔버스 입력

func _is_paint_tool() -> bool:
	return _current_tool == "erase" or _current_tool.begins_with("mat_")


func _current_brush_radius() -> float:
	return BRUSH_SIZES[_brush_index]


func _clamp_world(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, 0.0, 159.0), clampf(p.y, 0.0, 119.0))


func _on_pointer_pressed(w: Vector2) -> void:
	var pos := _clamp_world(w)
	_last_stroke_world = pos
	_canvas.brush_world = pos
	_canvas.brush_visible = false
	_canvas.floor_preview_active = false
	_canvas.brush_radius = _current_brush_radius()

	if _is_paint_tool():
		_canvas.brush_visible = true
		_paint_stamp(pos)
	elif _current_tool == "wind":
		_canvas.brush_visible = true
	elif _current_tool == "box":
		_place_box(pos)
	elif _current_tool == "ball":
		_place_ball(pos)
	elif _current_tool == "floor":
		_floor_start = pos
		_floor_end = pos
		_canvas.floor_preview_active = true
		_canvas.floor_preview_from = _floor_start
		_canvas.floor_preview_to = _floor_end
	elif _current_tool == "pick":
		_pick_at(w)
	_canvas.queue_redraw()


func _on_pointer_dragged(w: Vector2, dw: Vector2) -> void:
	var pos := _clamp_world(w)
	_canvas.brush_world = pos
	if _is_paint_tool():
		_paint_stroke_to(pos)
	elif _current_tool == "wind":
		if dw.length() > 0.03:
			var strength := clampf(dw.length() * 1.5, 0.5, 2.8)
			var affected := grid.apply_wind_brush(pos, _current_brush_radius(), dw, strength)
			if affected > 0:
				_tex_dirty = true
	elif _current_tool == "floor":
		_floor_end = pos
		_canvas.floor_preview_from = _floor_start
		_canvas.floor_preview_to = _floor_end
	elif _current_tool == "pick":
		if _drag_body != null and is_instance_valid(_drag_body):
			var target := w + _grab_offset
			target.x = clampf(target.x, 4.0, 156.0)
			target.y = clampf(target.y, 4.0, 112.0)
			_drag_body.position = target
			_drag_body.linear_velocity = Vector2.ZERO
			_drag_body.angular_velocity = 0.0
	_last_stroke_world = pos
	_canvas.queue_redraw()


func _on_pointer_released(w: Vector2) -> void:
	if _current_tool == "floor":
		rigid.spawn_floor(_floor_start, _floor_end)
		_canvas.floor_preview_active = false
	elif _current_tool == "pick":
		_release_drag_body()
	_canvas.brush_visible = false
	_canvas.queue_redraw()


func _on_pointer_cancelled() -> void:
	_canvas.brush_visible = false
	_canvas.floor_preview_active = false
	_release_drag_body()
	_canvas.queue_redraw()


func _paint_stroke_to(pos: Vector2) -> void:
	var radius := _current_brush_radius()
	var spacing := maxf(1.0, radius * 0.45)
	var from := _last_stroke_world
	var dist := from.distance_to(pos)
	if dist < 0.001:
		return
	var steps := clampi(int(ceil(dist / spacing)), 1, 48)
	for s in range(1, steps + 1):
		var p := from.lerp(pos, float(s) / float(steps))
		_paint_stamp(p)
	_last_stroke_world = pos


func _paint_stamp(pos: Vector2) -> void:
	var material: int = Materials.EMPTY if _current_tool == "erase" else _current_material
	var changed := grid.paint_circle(pos, material, _current_brush_radius())
	if changed > 0:
		_tex_dirty = true


func _place_box(pos: Vector2) -> void:
	var size := BOX_SIZE
	var p := Vector2(
		clampf(pos.x, size.x * 0.5 + 1.0, 160.0 - size.x * 0.5 - 1.0),
		clampf(pos.y, size.y * 0.5 + 1.0, 112.0)
	)
	if not rigid.can_place(p, maxf(size.x, size.y) * 0.5):
		_show_notice("다른 물체와 겹쳐서 상자를 놓을 수 없어요. 빈 곳을 눌러 주세요.")
		return
	rigid.spawn_box(p, size)


func _place_ball(pos: Vector2) -> void:
	var p := Vector2(
		clampf(pos.x, BALL_RADIUS + 1.0, 160.0 - BALL_RADIUS - 1.0),
		clampf(pos.y, BALL_RADIUS + 1.0, 112.0)
	)
	if not rigid.can_place(p, BALL_RADIUS):
		_show_notice("다른 물체와 겹쳐서 공을 놓을 수 없어요. 빈 곳을 눌러 주세요.")
		return
	rigid.spawn_ball(p, "ball")


func _pick_at(w: Vector2) -> void:
	var b := rigid.body_at(w)
	if b != null:
		_selected_body = b
		_drag_body = b
		_grab_offset = b.position - w
		b.freeze = true
		b.linear_velocity = Vector2.ZERO
		b.angular_velocity = 0.0
		_canvas.selected_body = b
		_energy_panel.visible = true
	else:
		_selected_body = null
		_drag_body = null
		_canvas.selected_body = null
		_energy_panel.visible = false


func _release_drag_body() -> void:
	if _drag_body != null and is_instance_valid(_drag_body):
		_drag_body.linear_velocity = Vector2.ZERO
		_drag_body.angular_velocity = 0.0
		_drag_body.freeze = false
		_drag_body.sleeping = false
	_drag_body = null


# ---------------------------------------------------------------- 매 프레임

func _process(delta: float) -> void:
	if not paused:
		_accum += delta * speed
		var step := 1.0 / TICK_HZ
		var steps := 0
		while _accum >= step and steps < 4:
			_simulate_tick()
			_accum -= step
			steps += 1
		if _accum > step * 4.0:
			_accum = 0.0
	if _tex_dirty:
		_refresh_ca_texture()
	_update_energy_panel()
	_update_hud()


func _simulate_tick() -> void:
	var t0 := Time.get_ticks_usec()
	grid.tick()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	if _tick_ms_avg <= 0.0:
		_tick_ms_avg = ms
	else:
		_tick_ms_avg = lerpf(_tick_ms_avg, ms, 0.12)
	_tex_dirty = true


func _refresh_ca_texture() -> void:
	if ca_image == null or ca_texture == null:
		return
	ca_image.set_data(CA_W, CA_H, false, Image.FORMAT_RGB8, grid.update_rgb())
	ca_texture.update(ca_image)
	_tex_dirty = false


func _update_energy_panel() -> void:
	if _energy_panel == null:
		return
	if _selected_body != null and is_instance_valid(_selected_body) and _selected_body.is_inside_tree():
		var data := rigid.get_energy(_selected_body)
		if not data.is_empty():
			_energy_panel.update_data(data)
	else:
		if _selected_body != null:
			_selected_body = null
			_canvas.selected_body = null
			_drag_body = null
		_energy_panel.visible = false


func _update_hud() -> void:
	if _hud_label == null:
		return
	var fps := int(round(Engine.get_frames_per_second()))
	_hud_label.text = "FPS %d  |  CA 틱 %.2f ms  |  입자 %d  |  매질 %s" % [
		fps, _tick_ms_avg, grid.active_count, Medium.NAMES[_medium_level]
	]
