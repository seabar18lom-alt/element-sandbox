extends Control
## Sandbox Lab — alpha.4 메인 화면.
## 위: 제목·HUD / 왼쪽(가로) 또는 아래(세로): 카테고리 팔레트 / 가운데: 실험 캔버스 / 아래: 재생·배속·매질·프리셋·저장.
##
## alpha.4에서 5번째 탭 `기계·전기`(모터 3종·기어 3종·전선·전지·스위치·전자석)와 저장/불러오기 3슬롯을 더했다.
## 기존 4탭 구성은 그대로 두고, 탭 그리드 아래에 `기계·전기` 탭을 전체 너비로 붙인다.

const Materials = preload("res://scripts/sim/materials.gd")
const CAGrid = preload("res://scripts/sim/ca_grid.gd")
const Medium = preload("res://scripts/sim/medium.gd")
const RigidWorld = preload("res://scripts/sim/rigid_world.gd")
const MachineWorld = preload("res://scripts/sim/machine_world.gd")
const SaveSystem = preload("res://scripts/sim/save_system.gd")
const CanvasViewScript = preload("res://scripts/ui/canvas_view.gd")
const EnergyPanelScript = preload("res://scripts/ui/energy_panel.gd")
const MachinePanelScript = preload("res://scripts/ui/machine_panel.gd")
const ThemeBuilder = preload("res://scripts/ui/theme_builder.gd")

const CA_W := 160
const CA_H := 120
const TICK_HZ := 30.0
const VERSION_TEXT := "v0.1.0-alpha.4"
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
	"기어 트레인 & 전자석 크레인",
]

# 모델
var grid: CAGrid
var rigid: RigidWorld
var machines: Node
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
var _selected_machine: Dictionary = {}
var _drag_body: RigidBody2D = null
var _grab_offset := Vector2.ZERO
var _last_stroke_world := Vector2.ZERO
var _floor_start := Vector2.ZERO
var _floor_end := Vector2.ZERO
var _is_portrait := false
var _wire_pending := false
var _wire_start := Vector2.ZERO
var _wire_start_link: Dictionary = {}

# UI 참조
var _hud_label: Label
var _canvas: Control
var _canvas_holder: Control
var _energy_panel: PanelContainer
var _machine_panel: PanelContainer
var _save_button: Button
var _save_dialog: PanelContainer
var _slot_labels: Array[Label] = []
var _save_dialog_title: Label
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

	machines = MachineWorld.new()
	machines.name = "MachineWorld"
	add_child(machines)
	machines.set_rigid(rigid)
	machines.set_grid(grid)

	_build_ui()
	_rebuild_tool_grid()
	_sync_tool_buttons()
	_select_tool("mat_1")
	_select_medium(Medium.Level.NORMAL, false)
	_apply_layout()
	_show_notice("팔레트 탭에서 원소·금속·강체·기계를 고르고 캔버스를 드래그해 보세요. 두 손가락으로 확대·이동할 수 있어요.")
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
	# 기계·전기 탭 (alpha.4)
	var machine_ids: Array = []
	var machine_tools := [
		["gear_s", "기어 소 12T", "탭한 곳에 작은 기어(12T)를 고정 축으로 놓습니다. 맞물린 기어끼리 기어비로 회전이 전달됩니다."],
		["gear_m", "기어 중 20T", "탭한 곳에 중간 기어(20T)를 놓습니다. 소(12T)→중(20T)은 감속·토크 증가, 반대는 가속입니다."],
		["gear_l", "기어 대 32T", "탭한 곳에 큰 기어(32T)를 놓습니다. 중(20T)→대(32T)는 더 느리고 더 강한 회전이 됩니다."],
		["motor_cont", "모터 연속", "연속 회전 모터를 놓습니다. 집기로 탭해 계기판에서 속도·토크·방향을 바꿉니다. 같은 자리의 기어를 돌립니다."],
		["motor_servo", "모터 왕복", "왕복(서보) 모터를 놓습니다. 계기판에서 정한 각도(±범위) 사이를 오가며 기어를 앞뒤로 돌립니다."],
		["motor_power", "모터 전원", "전원 제어 모터를 놓습니다. 전선이 없으면 자체 구동하고, 전선·스위치로 회로에 넣으면 스위치에 따라 켜지고 꺼집니다."],
		["wire", "전선", "전기 부품을 차례로 두 번 탭해 전선으로 잇습니다. (전지→스위치→모터/전자석)"],
		["battery", "전지", "탭한 곳에 전지(전원)를 놓습니다. 전선으로 이은 회로에 전류를 보냅니다."],
		["switch", "스위치", "탭한 곳에 스위치를 놓습니다(처음엔 열림 OFF). 이미 있는 스위치를 탭하면 ON/OFF를 바꿉니다."],
		["magnet", "전자석", "전자석을 놓습니다. 계기판에서 코일 감기 수(10~100턴)를 바꾸며, 턴수에 비례해 철(IRON)만 끌어당깁니다."],
	]
	for entry in machine_tools:
		_tool_defs[entry[0]] = {"id": entry[0], "label": entry[1], "kind": "machine", "hint": entry[2]}
		machine_ids.append(entry[0])
	_tool_ids_by_tab = {
		"elements": element_ids,
		"metals": metal_ids,
		"rigid": ["box", "ball", "floor", "pick", "erase", "wind"],
		"medium": ["med_0", "med_1", "med_2", "med_3"],
		"machine": machine_ids,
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

	# 5번째 탭: 기계·전기 (탭 그리드 아래 전체 너비)
	var machine_tab := Button.new()
	machine_tab.text = "기계·전기"
	machine_tab.toggle_mode = true
	machine_tab.button_group = tab_group
	machine_tab.focus_mode = Control.FOCUS_NONE
	machine_tab.custom_minimum_size = Vector2(0, 38)
	machine_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	machine_tab.add_theme_font_size_override("font_size", 14)
	machine_tab.pressed.connect(_on_tab_pressed.bind("machine"))
	vbox.add_child(machine_tab)
	_tab_buttons["machine"] = machine_tab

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
	_canvas.machine_world = machines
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

	# 기계 계기판(오른쪽 위 — 에너지 계기판과 같은 자리, 한 번에 하나만 보인다)
	_machine_panel = MachinePanelScript.new()
	_canvas_holder.add_child(_machine_panel)
	_machine_panel.anchor_left = 1.0
	_machine_panel.anchor_right = 1.0
	_machine_panel.anchor_top = 0.0
	_machine_panel.anchor_bottom = 0.0
	_machine_panel.offset_left = -304.0
	_machine_panel.offset_right = -10.0
	_machine_panel.offset_top = 10.0
	_machine_panel.offset_bottom = 10.0
	_machine_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_machine_panel.grow_vertical = Control.GROW_DIRECTION_END
	_machine_panel.visible = false
	_machine_panel.close_requested.connect(_on_machine_close)
	_machine_panel.action_requested.connect(_on_machine_action)

	_build_save_dialog()
	return _canvas_holder


func _build_save_dialog() -> void:
	_save_dialog = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.068, 0.098, 0.97)
	sb.border_color = Color(0.28, 0.38, 0.56)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	_save_dialog.add_theme_stylebox_override("panel", sb)
	_save_dialog.anchor_left = 0.5
	_save_dialog.anchor_right = 0.5
	_save_dialog.anchor_top = 0.5
	_save_dialog.anchor_bottom = 0.5
	_save_dialog.offset_left = -280.0
	_save_dialog.offset_right = 280.0
	_save_dialog.offset_top = 0.0
	_save_dialog.offset_bottom = 0.0
	_save_dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_save_dialog.grow_vertical = Control.GROW_DIRECTION_BOTH
	_save_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	_save_dialog.visible = false
	_canvas_holder.add_child(_save_dialog)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_save_dialog.add_child(vbox)

	_save_dialog_title = Label.new()
	_save_dialog_title.text = "저장 / 불러오기 — 슬롯 3개"
	_save_dialog_title.add_theme_font_size_override("font_size", 18)
	_save_dialog_title.add_theme_color_override("font_color", Color(0.55, 0.82, 1.0))
	vbox.add_child(_save_dialog_title)

	for slot in range(1, SaveSystem.SLOT_COUNT + 1):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		vbox.add_child(row)
		var lbl := Label.new()
		lbl.text = "슬롯 %d — 비어 있음" % slot
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(0, 44)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 14)
		row.add_child(lbl)
		_slot_labels.append(lbl)
		var save_btn := Button.new()
		save_btn.text = "저장"
		save_btn.focus_mode = Control.FOCUS_NONE
		save_btn.custom_minimum_size = Vector2(68, 44)
		save_btn.add_theme_font_size_override("font_size", 14)
		save_btn.pressed.connect(_on_slot_save_pressed.bind(slot))
		row.add_child(save_btn)
		var load_btn := Button.new()
		load_btn.text = "불러오기"
		load_btn.focus_mode = Control.FOCUS_NONE
		load_btn.custom_minimum_size = Vector2(92, 44)
		load_btn.add_theme_font_size_override("font_size", 14)
		load_btn.pressed.connect(_on_slot_load_pressed.bind(slot))
		row.add_child(load_btn)

	var hint := Label.new()
	hint.text = "저장 파일: user://saves/slot_1.json ~ slot_3.json (원소 격자·매질·강체·기계 전체)"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", ThemeBuilder.COL_MUTED)
	vbox.add_child(hint)

	var close_btn := Button.new()
	close_btn.text = "닫기"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(0, 44)
	close_btn.add_theme_font_size_override("font_size", 15)
	close_btn.pressed.connect(_on_save_dialog_close)
	vbox.add_child(close_btn)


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

	_save_button = Button.new()
	_save_button.text = "저장·불러오기"
	_save_button.focus_mode = Control.FOCUS_NONE
	_save_button.custom_minimum_size = Vector2(128, 44)
	_save_button.add_theme_font_size_override("font_size", 14)
	_save_button.pressed.connect(_on_save_dialog_pressed)
	hb.add_child(_save_button)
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
	_cancel_wire_pending()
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
	_clear_selection()
	_cancel_wire_pending()
	if _save_dialog != null:
		_save_dialog.visible = false
	_set_paused(false)
	grid.clear()
	rigid.clear_all()
	machines.clear_all()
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
		5:
			_preset_gear_crane()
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


## 기어 트레인 & 전자석 크레인 (alpha.4)
## 전원 제어 모터 + 소→중→대 기어 트레인 + 스위치 + 윈치 전자석 + 철 상자.
func _preset_gear_crane() -> void:
	_select_medium(Medium.Level.NORMAL, false)
	rigid.set_floor_material(RigidWorld.STONE)
	# 1) 모터(전원 제어) — 소기어와 같은 축(40,40)
	var motor: Dictionary = machines.add_motor(Vector2(40.0, 40.0), MachineWorld.MOTOR_POWERED)
	motor.rpm = 40.0
	motor.torque = 1.0
	motor.direction = 1
	# 2) 소 12T(r4.8) → 중 20T(r8.0) → 대 32T(r12.8) 수평 기어 트레인
	machines.add_gear(Vector2(40.0, 40.0), 0)
	machines.add_gear(Vector2(52.8, 40.0), 1)
	machines.add_gear(Vector2(73.6, 40.0), 2)
	# 3) 전원 회로: 전지 → 스위치 → 모터 · 전자석
	var bat: Dictionary = machines.add_battery(Vector2(16.0, 52.0))
	var sw: Dictionary = machines.add_switch(Vector2(28.0, 52.0), true)
	machines.add_wire(bat.pos, sw.pos, "battery", 0, "switch", 0)
	machines.add_wire(sw.pos, motor.pos, "switch", 0, "motor", 0)
	# 4) 윈치 전자석(대기어 바로 아래에 매달림) + 바닥의 철 상자
	var mag: Dictionary = machines.add_magnet(Vector2(73.6, 103.2), 60)
	machines.add_wire(sw.pos, mag.pos, "switch", 0, "magnet", 0)
	rigid.spawn_box(Vector2(73.6, 111.0), Vector2(12.0, 8.0), RigidWorld.IRON)
	_show_notice("기어 트레인 & 전자석 크레인 — 스위치가 닫혀 있어 모터가 기어비(0.375×, 토크 2.67×)로 감속한 윈치를 돌리고, 전자석이 철 상자를 붙잡아 들어올립니다. 집기로 모터·기어·전자석·스위치를 눌러 값을 바꾸고, 스위치를 열면 전원이 끊겨 상자가 떨어집니다.")


func _on_energy_close() -> void:
	_selected_body = null
	_drag_body = null
	if _canvas != null:
		_canvas.selected_body = null
	if _energy_panel != null:
		_energy_panel.visible = false


func _on_machine_close() -> void:
	_selected_machine = {}
	if _canvas != null:
		_canvas.selected_machine = {}
	if _machine_panel != null:
		_machine_panel.visible = false


func _on_machine_action(action: String) -> void:
	if _selected_machine.is_empty():
		return
	var data: Dictionary = machines.get_machine(_selected_machine)
	if data.is_empty():
		return
	var kind := String(_selected_machine.get("kind", ""))
	if kind == "motor":
		match action:
			"speed_dec":
				data.rpm = clampf(float(data.rpm) - MachineWorld.MOTOR_RPM_STEP, MachineWorld.MOTOR_MIN_RPM, MachineWorld.MOTOR_MAX_RPM)
			"speed_inc":
				data.rpm = clampf(float(data.rpm) + MachineWorld.MOTOR_RPM_STEP, MachineWorld.MOTOR_MIN_RPM, MachineWorld.MOTOR_MAX_RPM)
			"torque_dec":
				data.torque = clampf(snappedf(float(data.torque) - MachineWorld.MOTOR_TORQUE_STEP, 0.1), MachineWorld.MOTOR_TORQUE_MIN, MachineWorld.MOTOR_TORQUE_MAX)
			"torque_inc":
				data.torque = clampf(snappedf(float(data.torque) + MachineWorld.MOTOR_TORQUE_STEP, 0.1), MachineWorld.MOTOR_TORQUE_MIN, MachineWorld.MOTOR_TORQUE_MAX)
			"range_dec":
				data.servo_range = clampf(float(data.servo_range) - MachineWorld.SERVO_RANGE_STEP, MachineWorld.SERVO_MIN_RANGE, MachineWorld.SERVO_MAX_RANGE)
			"range_inc":
				data.servo_range = clampf(float(data.servo_range) + MachineWorld.SERVO_RANGE_STEP, MachineWorld.SERVO_MIN_RANGE, MachineWorld.SERVO_MAX_RANGE)
			"dir_toggle":
				data.direction = -int(data.direction)
	elif kind == "magnet":
		match action:
			"coil_dec":
				data.turns = clampi(int(data.turns) - MachineWorld.COIL_STEP, MachineWorld.COIL_MIN, MachineWorld.COIL_MAX)
			"coil_inc":
				data.turns = clampi(int(data.turns) + MachineWorld.COIL_STEP, MachineWorld.COIL_MIN, MachineWorld.COIL_MAX)
			"coil_min":
				data.turns = MachineWorld.COIL_MIN
			"coil_max":
				data.turns = MachineWorld.COIL_MAX
	elif kind == "switch":
		if action == "switch_toggle":
			data.closed = not bool(data.closed)
	if _machine_panel != null:
		_machine_panel.update_data(machines.describe(_selected_machine))


# ---------------------------------------------------------------- 저장 / 불러오기 3슬롯 (alpha.4)

func _on_save_dialog_pressed() -> void:
	if _save_dialog == null:
		return
	_save_dialog.visible = not _save_dialog.visible
	if _save_dialog.visible:
		_refresh_slot_labels()


func _on_save_dialog_close() -> void:
	if _save_dialog != null:
		_save_dialog.visible = false


func _refresh_slot_labels() -> void:
	for slot in range(1, SaveSystem.SLOT_COUNT + 1):
		if slot - 1 >= _slot_labels.size():
			break
		var info: Dictionary = SaveSystem.slot_info(slot)
		var lbl: Label = _slot_labels[slot - 1]
		if bool(info.exists):
			var t := str(info.saved_at)
			lbl.text = "슬롯 %d — %s\n%s (%d 글자)" % [slot, t if t != "" else "저장됨", str(info.summary), int(info.bytes)]
		else:
			lbl.text = "슬롯 %d — 비어 있음" % slot


func _on_slot_save_pressed(slot: int) -> void:
	var res := _save_slot(slot)
	_refresh_slot_labels()
	_show_notice(String(res.get("message", "")))


func _on_slot_load_pressed(slot: int) -> void:
	var res := _load_slot(slot)
	if bool(res.get("ok", false)) and _save_dialog != null:
		_save_dialog.visible = false
	_refresh_slot_labels()
	_show_notice(String(res.get("message", "")))


func _build_save_data() -> Dictionary:
	var n_bodies := rigid.get_dynamic_count()
	var n_machines: int = int(machines.motors.size()) + int(machines.gears.size()) + int(machines.wires.size()) + int(machines.switches.size()) + int(machines.batteries.size()) + int(machines.magnets.size())
	return {
		"save_version": SaveSystem.SAVE_VERSION,
		"app_version": VERSION_TEXT,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"summary": "입자 %d · 강체 %d · 기계 %d · 매질 %s" % [grid.active_count, n_bodies, n_machines, Medium.NAMES[_medium_level]],
		"medium": _medium_level,
		"grid": grid.to_save_dict(),
		"rigid": rigid.to_save_dict(),
		"machines": machines.to_save_dict(),
	}


func _save_slot(slot: int) -> Dictionary:
	return SaveSystem.save_slot(slot, _build_save_data())


func _load_slot(slot: int) -> Dictionary:
	var res: Dictionary = SaveSystem.load_slot(slot)
	if not bool(res.get("ok", false)):
		return res
	var data: Dictionary = res.data
	_apply_save_data(data)
	res["message"] = "슬롯 %d를 불러왔습니다 (%s)." % [slot, str(data.get("summary", ""))]
	return res


func _apply_save_data(data: Dictionary) -> void:
	_clear_selection()
	_cancel_wire_pending()
	var grid_ok: bool = grid.load_save_dict(data.get("grid", {}))
	var rigid_ok: bool = rigid.from_save_dict(data.get("rigid", {}))
	var machine_ok: bool = machines.from_save_dict(data.get("machines", {}))
	_select_medium(clampi(int(data.get("medium", Medium.Level.NORMAL)), 0, 3), false)
	if grid_ok:
		grid.clear_solid()
		rigid.apply_to_grid(grid)
		machines.apply_to_grid(grid)
	_tex_dirty = true
	if not (grid_ok and rigid_ok and machine_ok):
		_show_notice("저장 파일 일부를 읽지 못해 가능한 부분만 복원했습니다.")


func _clear_selection() -> void:
	_selected_body = null
	_selected_machine = {}
	_drag_body = null
	if _canvas != null:
		_canvas.selected_body = null
		_canvas.selected_machine = {}
	if _energy_panel != null:
		_energy_panel.visible = false
	if _machine_panel != null:
		_machine_panel.visible = false


func _cancel_wire_pending() -> void:
	_wire_pending = false
	_wire_start_link = {}
	if _canvas != null:
		_canvas.wire_preview_active = false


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

	var def: Dictionary = _tool_defs.get(_current_tool, {})
	if String(def.get("kind", "")) == "machine":
		_handle_machine_tool(pos)
		_canvas.queue_redraw()
		return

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
	if _wire_pending:
		_canvas.wire_preview_to = pos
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
	var mhit: Dictionary = machines.machine_at(w)
	if not mhit.is_empty():
		_selected_machine = mhit
		_selected_body = null
		_drag_body = null
		_canvas.selected_body = null
		_canvas.selected_machine = mhit
		_energy_panel.visible = false
		_machine_panel.visible = true
		_machine_panel.update_data(machines.describe(mhit))
		var hkind := String(mhit.get("kind", ""))
		if hkind == "gear":
			_show_notice("기계 계기판이 열렸습니다. 기어를 누르면 RPM·기어비·출력 토크를 볼 수 있어요. 기어 자체는 고정 축이고, 모터로 구동됩니다.")
		else:
			_show_notice("기계 계기판이 열렸습니다. 아래 버튼으로 값을 바꾸면 바로 반영됩니다.")
		return
	if not _selected_machine.is_empty():
		_selected_machine = {}
		_canvas.selected_machine = {}
		_machine_panel.visible = false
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


# ---------------------------------------------------------------- 기계·전기 도구 (alpha.4)

func _handle_machine_tool(pos: Vector2) -> void:
	match _current_tool:
		"gear_s":
			machines.add_gear(pos, 0)
			_show_notice("기어 소(12T)를 놓았습니다. 두 기어 중심 거리가 반지름의 합(오차 ±1.6칸)이면 맞물립니다.")
		"gear_m":
			machines.add_gear(pos, 1)
			_show_notice("기어 중(20T)을 놓았습니다.")
		"gear_l":
			machines.add_gear(pos, 2)
			_show_notice("기어 대(32T)를 놓았습니다.")
		"motor_cont":
			machines.add_motor(pos, MachineWorld.MOTOR_CONTINUOUS)
			_show_notice("연속 회전 모터를 놓았습니다. 집기로 탭해 계기판에서 속도·토크·방향을 바꾸세요. 같은 자리에 기어를 놓으면 기어를 돌립니다.")
		"motor_servo":
			machines.add_motor(pos, MachineWorld.MOTOR_SERVO)
			_show_notice("왕복(서보) 모터를 놓았습니다. 계기판에서 왕복 범위와 속도를 바꿉니다.")
		"motor_power":
			machines.add_motor(pos, MachineWorld.MOTOR_POWERED)
			_show_notice("전원 제어 모터를 놓았습니다. 전선이 없으면 자체 구동하고, 전선·스위치로 이으면 스위치가 전원을 켜고 끕니다.")
		"battery":
			machines.add_battery(pos)
			_show_notice("전지를 놓았습니다. 전선 도구로 스위치·모터·전자석에 이어 보세요.")
		"switch":
			var si: int = machines.switch_at(pos)
			if si >= 0:
				var sw: Dictionary = machines.switches[si]
				sw.closed = not bool(sw.closed)
				_show_notice("스위치 %d: %s" % [si + 1, "닫힘(ON) — 전류가 흐릅니다" if bool(sw.closed) else "열림(OFF) — 전류를 막습니다"])
				if not _selected_machine.is_empty() and String(_selected_machine.get("kind", "")) == "switch" and int(_selected_machine.get("index", -1)) == si:
					_machine_panel.update_data(machines.describe(_selected_machine))
			else:
				machines.add_switch(pos, false)
				_show_notice("스위치를 놓았습니다(처음엔 열림 OFF). 다시 탭하거나 집기로 계기판에서 ON/OFF를 바꾸세요.")
		"magnet":
			machines.add_magnet(pos)
			_show_notice("전자석을 놓았습니다. 집기로 탭해 코일 감기 수(10~100턴)를 바꾸세요. 통전되면 철(IRON)만 끌어당깁니다.")
		"wire":
			_handle_wire_tap(pos)


func _handle_wire_tap(pos: Vector2) -> void:
	if not _wire_pending:
		var hit: Dictionary = machines.electrical_component_at(pos)
		if not hit.is_empty():
			_wire_start = machines.component_pos(String(hit.kind), int(hit.index))
			_wire_start_link = hit
		else:
			_wire_start = pos
			_wire_start_link = {}
		_wire_pending = true
		_canvas.wire_preview_active = true
		_canvas.wire_preview_from = _wire_start
		_canvas.wire_preview_to = pos
		_show_notice("전선: 시작점을 잡았습니다. 이을 곳을 탭하세요(같은 곳을 다시 탭하면 취소).")
		return
	var hit2: Dictionary = machines.electrical_component_at(pos)
	var end_pos: Vector2 = pos
	if not hit2.is_empty():
		end_pos = machines.component_pos(String(hit2.kind), int(hit2.index))
	var same := false
	if not hit2.is_empty() or not _wire_start_link.is_empty():
		same = (String(hit2.get("kind", "")) == String(_wire_start_link.get("kind", "")) and int(hit2.get("index", -1)) == int(_wire_start_link.get("index", -1)))
	else:
		same = end_pos.distance_to(_wire_start) < 2.0
	if same:
		_cancel_wire_pending()
		_show_notice("전선 연결을 취소했습니다.")
		return
	var a_kind := String(_wire_start_link.get("kind", ""))
	var a_idx := int(_wire_start_link.get("index", -1))
	var b_kind := String(hit2.get("kind", ""))
	var b_idx := int(hit2.get("index", -1))
	machines.add_wire(_wire_start, end_pos, a_kind, a_idx, b_kind, b_idx)
	_wire_pending = false
	_canvas.wire_preview_active = false
	_show_notice("전선을 이었습니다. 스위치를 닫고 집기로 부품을 누르면 통전 상태를 볼 수 있습니다.")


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
	_update_machine_panel()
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
	if machines != null:
		machines.apply_to_grid(grid)
		machines.step(1.0 / TICK_HZ)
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


func _update_machine_panel() -> void:
	if _machine_panel == null:
		return
	if _selected_machine.is_empty():
		if _machine_panel.visible:
			_machine_panel.visible = false
		return
	var data: Dictionary = machines.describe(_selected_machine)
	if data.is_empty():
		_selected_machine = {}
		if _canvas != null:
			_canvas.selected_machine = {}
		_machine_panel.visible = false
		return
	_machine_panel.visible = true
	_machine_panel.update_data(data)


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
