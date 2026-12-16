extends Control
## Sandbox Lab — alpha.2 메인 화면.
## 위: 제목·HUD / 왼쪽(가로) 또는 아래(세로): 카테고리 팔레트 / 가운데: 실험 캔버스 / 아래: 재생·배속·매질·프리셋.
##
## alpha.2에서 늘어난 원소·재질을 4개 카테고리 탭(원소 / 금속·고체 / 도구·강체 / 매질)으로 나눠
## 엄지 터치 영역을 유지한다. 세로 화면에서는 팔레트가 캔버스 아래로 내려간다.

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
const VERSION_TEXT := "v0.1.0-alpha.3"
const BRUSH_SIZES := [3.0, 6.0, 11.0]
const BRUSH_NAMES := ["작게", "보통", "크게"]
const BOX_SIZE := Vector2(12.0, 8.0)
const BALL_RADIUS := 5.0

const PRESET_NAMES := [
	"깃털 vs 쇠공",
	"구리 냄비 끓이기",
	"재질 부력 비교",
	"진공에서는 불이 꺼짐",
	"증류 실험(기울어진 냉각관)",
]

# 모델
var grid: CAGrid
var rigid: RigidWorld
var ca_image: Image
var ca_texture: ImageTexture
var _tex_dirty := true

var _font_regular: Font
var _font_bold: Font

var _tool_defs: Dictionary = {}
var _tool_ids_by_tab: Dictionary = {}
var _current_tool := "mat_1"
var _current_material := Materials.SAND
var _tab := "elements"
var _brush_index := 1
var _rigid_material := RigidWorld.WOOD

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
var _is_portrait := false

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
var _tool_scroll: ScrollContainer
var _palette_panel: PanelContainer
var _side_slot: Control
var _bottom_slot: VBoxContainer
var _tab_buttons: Dictionary = {}
var _tool_buttons: Dictionary = {}
var _brush_buttons: Array[Button] = []
var _speed_buttons: Dictionary = {}
var _medium_buttons: Array[Button] = []
var _material_buttons: Array[Button] = []
var _mat_section: VBoxContainer
var _ver_label: Label
var _fit_button: Button
var _compact_hud := false
var _preset_option: OptionButton
var _tool_group: ButtonGroup


func _ready() -> void:
	_font_regular = load("res://assets/fonts/NanumGothic-Regular.ttf")
	_font_bold = load("res://assets/fonts/NanumGothic-Bold.ttf")
	var th := ThemeBuilder.build(_font_regular, _font_bold)
	th.set_stylebox("panel", "PopupMenu", ThemeBuilder.make_box(ThemeBuilder.COL_PANEL, Color(0.28, 0.34, 0.47), 8, 6, 6))
	th.set_color("font_color", "PopupMenu", ThemeBuilder.COL_TEXT)
	th.set_font_size("font_size", "PopupMenu", 17)
	theme = th
	_build_tool_defs()

	grid = CAGrid.new()
	var initial := grid.update_rgb()
	ca_image = Image.create_from_data(CA_W, CA_H, false, Image.FORMAT_RGB8, initial)
	ca_texture = ImageTexture.create_from_image(ca_image)

	rigid = RigidWorld.new()
	rigid.name = "RigidWorld"
	add_child(rigid)
	rigid.set_grid(grid)
	rigid.set_medium(_medium_level)

	_build_ui()
	_rebuild_tool_grid()
	_sync_tool_buttons()
	_select_tool("mat_1")
	_select_medium(Medium.Level.NORMAL, false)
	_apply_layout()
	_show_notice("팔레트 탭에서 원소·금속·강체를 고르고 캔버스를 드래그해 보세요. 두 손가락으로 확대·이동할 수 있어요.")
	set_process(true)


func _exit_tree() -> void:
	if paused:
		PhysicsServer2D.set_active(true)


func _build_tool_defs() -> void:
	_tool_defs = {}
	var element_ids: Array = []
	for m in Materials.palette_list("element"):
		var id := "mat_%d" % m
		_tool_defs[id] = {
			"id": id, "label": Materials.NAMES[m], "kind": "material",
			"material": m, "hint": "%s — %s" % [Materials.NAMES[m], Materials.SHORT_DESC[m]],
		}
		element_ids.append(id)
	var metal_ids: Array = []
	for m in Materials.palette_list("metal"):
		var id2 := "mat_%d" % m
		_tool_defs[id2] = {
			"id": id2, "label": Materials.NAMES[m], "kind": "material",
			"material": m, "hint": "%s — %s" % [Materials.NAMES[m], Materials.SHORT_DESC[m]],
		}
		metal_ids.append(id2)
	_tool_defs["box"] = {"id": "box", "label": "상자", "kind": "tool", "hint": "탭한 곳에 상자를 놓습니다. 아래 재질 버튼으로 나무·철·구리 등을 고릅니다."}
	_tool_defs["ball"] = {"id": "ball", "label": "공", "kind": "tool", "hint": "탭한 곳에 공을 놓습니다. 물에 뜨는지 재질별로 비교해 보세요."}
	_tool_defs["floor"] = {"id": "floor", "label": "바닥", "kind": "tool", "hint": "가로로 드래그해 움직이지 않는 발판을 만듭니다. 재질은 아래에서 고릅니다."}
	_tool_defs["pick"] = {"id": "pick", "label": "집기·선택", "kind": "tool", "hint": "물체를 탭하면 계기판이 뜨고, 끌면 옮길 수 있습니다. 재질 버튼으로 재질도 바꿉니다."}
	_tool_defs["erase"] = {"id": "erase", "label": "지우개", "kind": "tool", "hint": "드래그한 부분의 입자를 지웁니다."}
	_tool_defs["wind"] = {"id": "wind", "label": "바람", "kind": "tool", "hint": "드래그한 방향으로 연기·재·불·증기를 밀어냅니다. 진공에서는 작동하지 않습니다."}
	for i in range(4):
		var mid := "med_%d" % i
		_tool_defs[mid] = {
			"id": mid, "label": Medium.SHORT_NAMES[i], "kind": "medium", "medium": i,
			"hint": "%s — %s" % [Medium.NAMES[i], Medium.DESCRIPTIONS[i]],
		}
	_tool_ids_by_tab = {
		"elements": element_ids,
		"metals": metal_ids,
		"rigid": ["box", "ball", "floor", "pick", "erase", "wind"],
		"medium": ["med_0", "med_1", "med_2", "med_3"],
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

	_side_slot = VBoxContainer.new()
	_side_slot.custom_minimum_size = Vector2(268, 0)
	_side_slot.add_theme_constant_override("separation", 0)
	center.add_child(_side_slot)

	var center_col := VBoxContainer.new()
	center_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_col.add_theme_constant_override("separation", 0)
	center.add_child(center_col)
	center_col.add_child(_build_canvas_holder())

	_bottom_slot = VBoxContainer.new()
	_bottom_slot.custom_minimum_size = Vector2(0, 0)
	_bottom_slot.add_theme_constant_override("separation", 0)
	center_col.add_child(_bottom_slot)

	_palette_panel = _build_palette_panel()
	_palette_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side_slot.add_child(_palette_panel)

	root_vbox.add_child(_build_bottom_bar())
	resized.connect(_apply_layout)


func _build_top_bar() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 50)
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

	_ver_label = Label.new()
	_ver_label.text = VERSION_TEXT
	_ver_label.add_theme_font_size_override("font_size", 13)
	_ver_label.add_theme_color_override("font_color", Color(0.55, 0.60, 0.70))
	_ver_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(_ver_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)

	_hud_label = Label.new()
	_hud_label.text = "FPS --  |  CA 틱 -- ms  |  입자 0  |  매질 보통  |  최고 20°C"
	_hud_label.add_theme_font_size_override("font_size", 15)
	_hud_label.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
	_hud_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(_hud_label)

	var fit_btn := Button.new()
	_fit_button = fit_btn
	fit_btn.text = "화면 맞춤"
	fit_btn.focus_mode = Control.FOCUS_NONE
	fit_btn.custom_minimum_size = Vector2(92, 40)
	fit_btn.add_theme_font_size_override("font_size", 15)
	fit_btn.pressed.connect(_on_fit_view_pressed)
	hb.add_child(fit_btn)
	return panel


func _build_palette_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(268, 0)
	var sb := ThemeBuilder.make_box(ThemeBuilder.COL_PANEL, Color(0.15, 0.18, 0.26), 0, 0, 0)
	sb.border_width_top = 0
	sb.border_width_left = 0
	sb.border_width_bottom = 0
	sb.border_width_right = 1
	panel.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	# 카테고리 탭 (2×2)
	var tab_grid := GridContainer.new()
	tab_grid.columns = 2
	tab_grid.add_theme_constant_override("h_separation", 5)
	tab_grid.add_theme_constant_override("v_separation", 5)
	vbox.add_child(tab_grid)
	var tab_group := ButtonGroup.new()
	for entry in [
		["elements", "원소"], ["metals", "금속"],
		["rigid", "강체·도구"], ["medium", "매질"],
	]:
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.button_group = tab_group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(_on_tab_pressed.bind(entry[0]))
		tab_grid.add_child(b)
		_tab_buttons[entry[0]] = b
	_tab_buttons["elements"].button_pressed = true

	# 도구 그리드 (스크롤)
	_tool_scroll = ScrollContainer.new()
	_tool_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tool_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tool_scroll.custom_minimum_size = Vector2(0, 120)
	vbox.add_child(_tool_scroll)

	_tool_grid = GridContainer.new()
	_tool_grid.columns = 2
	_tool_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tool_grid.add_theme_constant_override("h_separation", 5)
	_tool_grid.add_theme_constant_override("v_separation", 5)
	_tool_scroll.add_child(_tool_grid)
	_tool_group = ButtonGroup.new()

	# 붓 크기
	var brush_label := Label.new()
	brush_label.text = "붓 크기"
	brush_label.add_theme_font_size_override("font_size", 13)
	brush_label.add_theme_color_override("font_color", ThemeBuilder.COL_MUTED)
	vbox.add_child(brush_label)

	var brush_row := HBoxContainer.new()
	brush_row.add_theme_constant_override("separation", 5)
	vbox.add_child(brush_row)
	var brush_group := ButtonGroup.new()
	for i in range(BRUSH_SIZES.size()):
		var bb := Button.new()
		bb.text = BRUSH_NAMES[i]
		bb.toggle_mode = true
		bb.button_group = brush_group
		bb.focus_mode = Control.FOCUS_NONE
		bb.custom_minimum_size = Vector2(0, 38)
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bb.add_theme_font_size_override("font_size", 13)
		bb.pressed.connect(_on_brush_size_pressed.bind(i))
		brush_row.add_child(bb)
		_brush_buttons.append(bb)
	_brush_buttons[_brush_index].button_pressed = true

	# 강체 재질
	_mat_section = VBoxContainer.new()
	_mat_section.add_theme_constant_override("separation", 4)
	_mat_section.visible = false
	vbox.add_child(_mat_section)
	var mat_label := Label.new()
	mat_label.text = "강체 재질"
	mat_label.add_theme_font_size_override("font_size", 13)
	mat_label.add_theme_color_override("font_color", ThemeBuilder.COL_MUTED)
	_mat_section.add_child(mat_label)

	var mat_grid := GridContainer.new()
	mat_grid.columns = 4
	mat_grid.add_theme_constant_override("h_separation", 4)
	mat_grid.add_theme_constant_override("v_separation", 4)
	_mat_section.add_child(mat_grid)
	var mat_group := ButtonGroup.new()
	for m in range(RigidWorld.MAT_COUNT):
		var mb := Button.new()
		mb.text = RigidWorld.MAT_NAMES[m]
		mb.toggle_mode = true
		mb.button_group = mat_group
		mb.focus_mode = Control.FOCUS_NONE
		mb.custom_minimum_size = Vector2(0, 38)
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.add_theme_font_size_override("font_size", 13)
		mb.icon = _make_swatch(RigidWorld.MAT_COLORS[m])
		mb.add_theme_constant_override("icon_max_width", 14)
		mb.pressed.connect(_on_rigid_material_pressed.bind(m))
		mat_grid.add_child(mb)
		_material_buttons.append(mb)
	_material_buttons[_rigid_material].button_pressed = true

	var floor_btn := Button.new()
	floor_btn.text = "바닥 전체 재질 바꾸기"
	floor_btn.focus_mode = Control.FOCUS_NONE
	floor_btn.custom_minimum_size = Vector2(0, 36)
	floor_btn.add_theme_font_size_override("font_size", 13)
	floor_btn.pressed.connect(_on_floor_material_pressed)
	_mat_section.add_child(floor_btn)

	_hint_label = Label.new()
	_hint_label.text = ""
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", ThemeBuilder.COL_MUTED)
	_hint_label.custom_minimum_size = Vector2(0, 52)
	vbox.add_child(_hint_label)
	return panel


func _build_canvas_holder() -> Control:
	_canvas_holder = Control.new()
	_canvas_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_holder.clip_contents = true
	_canvas_holder.custom_minimum_size = Vector2(320, 260)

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
	_energy_panel.offset_bottom = 268.0
	_energy_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_energy_panel.visible = false
	_energy_panel.close_requested.connect(_on_energy_close)
	return _canvas_holder


func _build_bottom_bar() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 56)
	var sb := ThemeBuilder.make_box(ThemeBuilder.COL_PANEL, Color(0.15, 0.18, 0.26), 0, 10, 5)
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.border_width_top = 1
	panel.add_theme_stylebox_override("panel", sb)
	var hb := HFlowContainer.new()
	hb.add_theme_constant_override("h_separation", 6)
	hb.add_theme_constant_override("v_separation", 4)
	panel.add_child(hb)

	_pause_button = Button.new()
	_pause_button.text = "일시정지"
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.custom_minimum_size = Vector2(86, 44)
	_pause_button.add_theme_font_size_override("font_size", 15)
	_pause_button.pressed.connect(_on_pause_pressed)
	hb.add_child(_pause_button)

	var step_btn := Button.new()
	step_btn.text = "한 틱"
	step_btn.focus_mode = Control.FOCUS_NONE
	step_btn.custom_minimum_size = Vector2(62, 44)
	step_btn.add_theme_font_size_override("font_size", 15)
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
		b.custom_minimum_size = Vector2(48, 42)
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(_on_speed_pressed.bind(entry[0]))
		hb.add_child(b)
		_speed_buttons[entry[0]] = b
	_speed_buttons[1.0].button_pressed = true

	hb.add_child(VSeparator.new())

	var ml := Label.new()
	ml.text = "매질"
	ml.add_theme_font_size_override("font_size", 14)
	ml.add_theme_color_override("font_color", ThemeBuilder.COL_MUTED)
	ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(ml)

	var med_group := ButtonGroup.new()
	var widths := [48.0, 66.0, 50.0, 66.0]
	for i in range(4):
		var b2 := Button.new()
		b2.text = Medium.SHORT_NAMES[i]
		b2.toggle_mode = true
		b2.button_group = med_group
		b2.focus_mode = Control.FOCUS_NONE
		b2.custom_minimum_size = Vector2(widths[i], 42)
		b2.add_theme_font_size_override("font_size", 13)
		b2.pressed.connect(_on_medium_pressed.bind(i))
		hb.add_child(b2)
		_medium_buttons.append(b2)
	_medium_buttons[_medium_level].button_pressed = true

	var pl := Label.new()
	pl.text = "프리셋"
	pl.add_theme_font_size_override("font_size", 14)
	pl.add_theme_color_override("font_color", ThemeBuilder.COL_MUTED)
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(pl)

	_preset_option = OptionButton.new()
	_preset_option.focus_mode = Control.FOCUS_NONE
	_preset_option.custom_minimum_size = Vector2(172, 44)
	_preset_option.add_theme_font_size_override("font_size", 14)
	for n in PRESET_NAMES:
		_preset_option.add_item(n)
	_preset_option.item_selected.connect(_on_preset_selected)
	hb.add_child(_preset_option)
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
		b.custom_minimum_size = Vector2(0, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		if def.kind == "material":
			b.icon = _make_swatch(Materials.COLORS[int(def.material)])
			b.add_theme_constant_override("icon_max_width", 16)
		elif id == "erase":
			b.icon = _make_swatch(Color(0.30, 0.33, 0.40))
			b.add_theme_constant_override("icon_max_width", 16)
		elif id == "wind":
			b.icon = _make_swatch(Color(0.62, 0.80, 0.96))
			b.add_theme_constant_override("icon_max_width", 16)
		elif def.kind == "medium":
			b.icon = _make_swatch(Color(0.55, 0.72, 0.95).darkened(0.25 * float(int(def.medium))))
			b.add_theme_constant_override("icon_max_width", 16)
		b.pressed.connect(_select_tool.bind(id))
		_tool_grid.add_child(b)
		_tool_buttons[id] = b


func _sync_tool_buttons() -> void:
	for id in _tool_buttons.keys():
		var b: Button = _tool_buttons[id]
		b.button_pressed = (id == _current_tool)


# ---------------------------------------------------------------- 레이아웃

func _apply_layout() -> void:
	if size.x <= 0.0 or _palette_panel == null:
		return
	var portrait: bool = size.x < size.y * 1.05
	var want: Node = _bottom_slot if portrait else _side_slot
	if _palette_panel.get_parent() != want:
		_palette_panel.reparent(want, false)
	_is_portrait = portrait
	_compact_hud = portrait
	if _ver_label != null:
		_ver_label.visible = not portrait
	if portrait:
		_palette_panel.custom_minimum_size = Vector2(0, 296)
		_side_slot.custom_minimum_size = Vector2(0, 0)
		_side_slot.visible = false
		_tool_grid.columns = 4
		_tool_scroll.custom_minimum_size = Vector2(0, 148)
	else:
		_palette_panel.custom_minimum_size = Vector2(268, 0)
		_side_slot.custom_minimum_size = Vector2(268, 0)
		_side_slot.visible = true
		_tool_grid.columns = 2
		_tool_scroll.custom_minimum_size = Vector2(0, 120)
	if _canvas != null:
		_canvas.queue_redraw()


# ---------------------------------------------------------------- UI 동작

func _on_tab_pressed(tab: String) -> void:
	_tab = tab
	if _mat_section != null:
		_mat_section.visible = (tab == "rigid")
	_rebuild_tool_grid()
	if _tab_buttons.has(tab):
		_tab_buttons[tab].button_pressed = true
	if not _tool_ids_by_tab[tab].has(_current_tool):
		_select_tool(_tool_ids_by_tab[tab][0])
	else:
		_sync_tool_buttons()


func _select_tool(id: String) -> void:
	if not _tool_defs.has(id):
		return
	var def: Dictionary = _tool_defs[id]
	_current_tool = id
	if def.kind == "material":
		_current_material = int(def.material)
	elif def.kind == "medium":
		_select_medium(int(def.medium), true)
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
	if grid != null:
		grid.set_vacuum(_medium_level == Medium.Level.VACUUM)
	for i in range(_medium_buttons.size()):
		_medium_buttons[i].button_pressed = (i == _medium_level)
	var mid := "med_%d" % _medium_level
	if _tool_buttons.has(mid):
		_tool_buttons[mid].button_pressed = true
	if announce:
		_show_notice("매질: %s — %s" % [Medium.NAMES[_medium_level], Medium.DESCRIPTIONS[_medium_level]])


func _on_rigid_material_pressed(m: int) -> void:
	_rigid_material = m
	for i in range(_material_buttons.size()):
		_material_buttons[i].button_pressed = (i == m)
	if _selected_body != null and is_instance_valid(_selected_body):
		rigid.set_body_material(_selected_body, m)
		_show_notice("선택한 물체를 %s 재질로 바꿨습니다." % RigidWorld.MAT_NAMES[m])
	else:
		_show_notice("새 상자·공·바닥에 %s 재질을 씁니다." % RigidWorld.MAT_NAMES[m])


func _on_floor_material_pressed() -> void:
	var n := rigid.set_floor_material(_rigid_material)
	_show_notice("바닥 %d개를 %s 재질로 바꿨습니다. 위에 있던 물체는 그대로 놓여 있습니다." % [n, RigidWorld.MAT_NAMES[_rigid_material]])


func _on_preset_selected(index: int) -> void:
	_apply_preset(index)


func _on_preset_pressed() -> void:
	_apply_preset(_preset_option.selected)


func _apply_preset(index: int) -> void:
	_selected_body = null
	_drag_body = null
	if _canvas != null:
		_canvas.selected_body = null
	if _energy_panel != null:
		_energy_panel.visible = false
	_set_paused(false)
	grid.clear()
	rigid.clear_all()
	rigid.set_floor_material(RigidWorld.STONE)
	match index:
		1:
			_preset_copper_pot()
		2:
			_preset_buoyancy()
		3:
			_preset_vacuum_fire()
		4:
			_preset_distillation()
		_:
			rigid.preset_feather_iron()
			_show_notice("깃털과 쇠공을 같은 높이에 놓았습니다. 매질을 바꾼 뒤 프리셋을 다시 골라 비교해 보세요.")
			_tex_dirty = true
			return
	_tex_dirty = true


## 구리 냄비 끓이기: 구리 냄비 + 물 + 아래 히터.
func _preset_copper_pot() -> void:
	_select_medium(Medium.Level.NORMAL, false)
	for y in range(93, 95):
		for x in range(63, 98):
			grid.set_cell(x, y, Materials.COPPER)
	for y in range(64, 93):
		for x in range(63, 65):
			grid.set_cell(x, y, Materials.COPPER)
		for x in range(96, 98):
			grid.set_cell(x, y, Materials.COPPER)
	for y in range(79, 93):
		for x in range(65, 96):
			grid.set_cell(x, y, Materials.WATER)
	for y in range(95, 97):
		for x in range(66, 95):
			grid.set_cell(x, y, Materials.HEATER)
	_show_notice("구리 냄비에 물을 채우고 아래에 히터를 놓았습니다. 잠시 기다리면 물이 100°C에서 끓어 증기가 올라옵니다.")


## 재질 부력 비교: 물을 채운 수조에 나무·철·얼음·고무 물체를 떨어뜨린다.
func _preset_buoyancy() -> void:
	_select_medium(Medium.Level.NORMAL, false)
	for y in range(70, 115):
		for x in range(26, 30):
			grid.set_cell(x, y, Materials.STONE)
		for x in range(130, 134):
			grid.set_cell(x, y, Materials.STONE)
	for y in range(98, 115):
		for x in range(31, 130):
			grid.set_cell(x, y, Materials.WATER)
	rigid.spawn_box(Vector2(45.0, 74.0), Vector2(12.0, 8.0), RigidWorld.WOOD)
	rigid.spawn_box(Vector2(75.0, 74.0), Vector2(12.0, 8.0), RigidWorld.IRON)
	rigid.spawn_ball(Vector2(105.0, 74.0), "ball", RigidWorld.ICE)
	rigid.spawn_ball(Vector2(120.0, 74.0), "ball", RigidWorld.RUBBER)
	_show_notice("나무·얼음·고무는 물에 뜨고 철은 가라앉습니다. 집기로 물체를 골라 계기판과 재질을 확인해 보세요.")


## 진공 실험: 진공으로 바꾸고 나무와 불을 놓는다.
func _preset_vacuum_fire() -> void:
	_select_medium(Medium.Level.VACUUM, false)
	for y in range(100, 110):
		for x in range(60, 76):
			grid.set_cell(x, y, Materials.WOOD)
	for y in range(92, 96):
		for x in range(64, 72):
			grid.set_cell(x, y, Materials.FIRE)
	_show_notice("진공에서는 산소가 없어 불이 바로 꺼지고 나무로 옮겨붙지 않습니다. 매질을 '보통'으로 바꾸면 다시 타오릅니다.")


## 점에서 꺾은선(관 중심선)까지의 최단 거리(칸 단위).
func _dist_to_polyline(px: float, py: float, pts: Array) -> float:
	var best := 1.0e9
	var p := Vector2(px, py)
	for k in range(pts.size() - 1):
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := 0.0
		if l2 > 0.0001:
			t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
	return best


## 꺾은선을 따라 속이 빈 유리관을 만든다.
## 속은 거리장으로 파내고, 벽은 "속 칸의 8방향 이웃"으로 두른다.
## 이렇게 하면 관이 완만하게 기울어져도 벽이 끊기지 않는다(거리 고리만 쓰면 얕은 구간에 틈이 생긴다).
func _carve_tube(pts: Array, inner: float, wall_mat: int) -> void:
	var inside := {}
	for y in range(CA_H):
		for x in range(CA_W):
			if _dist_to_polyline(float(x), float(y), pts) <= inner:
				inside[y * CA_W + x] = true
	for i in inside.keys():
		grid.set_cell(int(i) % CA_W, int(i) / CA_W, Materials.EMPTY)
	for i in inside.keys():
		var x: int = int(i) % CA_W
		var y: int = int(i) / CA_W
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var nx := x + dx
				var ny := y + dy
				if nx < 0 or nx >= CA_W or ny < 0 or ny >= CA_H:
					continue
				var j := ny * CA_W + nx
				if inside.has(j):
					continue
				if grid.get_cell(nx, ny) != Materials.EMPTY:
					continue
				grid.set_cell(nx, ny, wall_mat)


## 관 둘레에 냉각재(얼음) 재킷을 두른다. 이미 물질이 있는 칸은 건드리지 않는다.
func _jacket_ring(pts: Array, inner: float, outer: float, mat: int, x0: int, x1: int, y0: int, y1: int) -> void:
	for y in range(maxi(0, y0), mini(CA_H - 1, y1) + 1):
		for x in range(maxi(0, x0), mini(CA_W - 1, x1) + 1):
			if grid.get_cell(x, y) != Materials.EMPTY:
				continue
			var d := _dist_to_polyline(float(x), float(y), pts)
			if d > inner and d <= outer:
				grid.set_cell(x, y, mat)


## 증류 실험: 구리 냄비에서 끓어오른 증기가 유리 상승관 → 위쪽 관 → 아래로 기울어진
## 냉각관(얼음 재킷)을 타고 반대편 비커로 흘러가 물방울로 응결되는지 본다.
## 냄비 → 상승관 → 옆 관 → 기울어진 냉각관 → 비커 순서로 화면을 가로질러 놓는다.
func _preset_distillation() -> void:
	_select_medium(Medium.Level.NORMAL, false)
	rigid.set_floor_material(RigidWorld.STONE)
	# 1) 구리 냄비(벽·바닥·뚜껑) + 물 + 아래 히터
	for y in range(92, 108):
		grid.set_cell(22, y, Materials.COPPER)
		grid.set_cell(23, y, Materials.COPPER)
		grid.set_cell(53, y, Materials.COPPER)
		grid.set_cell(54, y, Materials.COPPER)
	for y in range(108, 110):
		for x in range(22, 55):
			grid.set_cell(x, y, Materials.COPPER)
	for x in range(22, 55):
		grid.set_cell(x, 91, Materials.COPPER)  # 뚜껑 — 관 입구만 뚫린다
	for y in range(98, 108):
		for x in range(24, 53):
			grid.set_cell(x, y, Materials.WATER)
	for y in range(110, 112):
		for x in range(26, 51):
			grid.set_cell(x, y, Materials.HEATER)
	# 2) 받는 비커(유리) — 오른쪽, 입구는 위로 열려 있다
	for y in range(102, 113):
		grid.set_cell(98, y, Materials.GLASS)
		grid.set_cell(99, y, Materials.GLASS)
		grid.set_cell(125, y, Materials.GLASS)
		grid.set_cell(126, y, Materials.GLASS)
	for y in range(113, 115):
		for x in range(98, 127):
			grid.set_cell(x, y, Materials.GLASS)
	# 3) 유리관: 뚜껑 위 → 위로 → 옆으로 → 아래로 기울어진 냉각관 → 비커 위
	var tube := [
		Vector2(38.0, 90.0),
		Vector2(38.0, 72.0),
		Vector2(52.0, 72.0),
		Vector2(104.0, 95.0),
		Vector2(106.0, 96.5),
	]
	_carve_tube(tube, 1.6, Materials.GLASS)
	# 4) 냉각관 아래쪽 절반에 얼음 재킷
	_jacket_ring(tube, 2.8, 4.8, Materials.ICE, 84, 110, 82, 99)
	# 5) 관 양 끝을 연다 — 냄비 뚜껑 쪽 입구, 비커 위 출구
	grid.paint_circle(Vector2(38.0, 91.8), Materials.EMPTY, 1.7)
	grid.paint_circle(Vector2(106.0, 97.6), Materials.EMPTY, 3.0)
	_show_notice("구리 냄비의 증기가 유리관을 타고 올라가 기울어진 냉각관에서 식어 물방울이 되어 오른쪽 비커로 떨어집니다. 관을 따라 증기가 흐르는지 보세요.")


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
			elif grid.in_vacuum:
				_show_notice("진공에는 공기가 없어 바람이 불지 않습니다.")
	elif _current_tool == "floor":
		_floor_end = pos
		_canvas.floor_preview_from = _floor_start
		_canvas.floor_preview_to = _floor_end
	elif _current_tool == "pick":
		if _drag_body != null and is_instance_valid(_drag_body) and not _drag_body.is_queued_for_deletion():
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
		rigid.spawn_floor(_floor_start, _floor_end, _rigid_material)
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
	rigid.spawn_box(p, size, _rigid_material)


func _place_ball(pos: Vector2) -> void:
	var p := Vector2(
		clampf(pos.x, BALL_RADIUS + 1.0, 160.0 - BALL_RADIUS - 1.0),
		clampf(pos.y, BALL_RADIUS + 1.0, 112.0)
	)
	if not rigid.can_place(p, BALL_RADIUS):
		_show_notice("다른 물체와 겹쳐서 공을 놓을 수 없어요. 빈 곳을 눌러 주세요.")
		return
	rigid.spawn_ball(p, "ball", _rigid_material)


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
		var info: Dictionary = b.get_meta("info")
		_rigid_material = int(info.material)
		for i in range(_material_buttons.size()):
			_material_buttons[i].button_pressed = (i == _rigid_material)
	else:
		_selected_body = null
		_drag_body = null
		_canvas.selected_body = null
		_energy_panel.visible = false


func _release_drag_body() -> void:
	if _drag_body != null and is_instance_valid(_drag_body) and not _drag_body.is_queued_for_deletion():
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
	_guard_destroyed_grab()
	_update_energy_panel()
	_update_hud()


## 집기 중이던 강체가 불타거나 녹아 사라지면 드래그 상태를 안전하게 푼다.
func _guard_destroyed_grab() -> void:
	if _drag_body != null and (not is_instance_valid(_drag_body) or _drag_body.is_queued_for_deletion()):
		_drag_body = null
		_selected_body = null
		if _canvas != null:
			_canvas.selected_body = null
		if _energy_panel != null:
			_energy_panel.visible = false
		_show_notice("잡고 있던 물체가 사라져서 집기를 풀었습니다.")


func _simulate_tick() -> void:
	var t0 := Time.get_ticks_usec()
	rigid.apply_to_grid(grid)
	grid.tick()
	rigid.interact_with_grid(grid)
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
	if _compact_hud:
		_hud_label.text = "FPS %d | %.1fms | %d개 | %s | %.0f°C" % [
			fps, _tick_ms_avg, grid.active_count, Medium.SHORT_NAMES[_medium_level], grid.max_temp
		]
	else:
		_hud_label.text = "FPS %d  |  CA 틱 %.2f ms  |  입자 %d  |  매질 %s  |  최고 %.0f°C" % [
			fps, _tick_ms_avg, grid.active_count, Medium.NAMES[_medium_level], grid.max_temp
		]
