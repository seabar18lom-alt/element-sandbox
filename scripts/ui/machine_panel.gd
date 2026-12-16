extends PanelContainer
## 기계 계기판 (alpha.4) — 선택한 모터·기어·전자석·스위치·전지의 상태 표시와 조절 버튼.
## main.gd가 machines.describe(sel) 결과를 update_data()로 넘겨준다.

signal close_requested
signal action_requested(action: String)

const LINE_COUNT := 4

var _title: Label
var _lines: Array[Label] = []
var _controls: HFlowContainer
var _note: Label
var _built := false
var _built_sig := ""


func _ready() -> void:
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_STOP

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.068, 0.098, 0.95)
	sb.border_color = Color(0.24, 0.31, 0.45, 0.95)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	vbox.add_child(head)
	_title = Label.new()
	_title.text = "기계 계기판"
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", Color(0.55, 0.82, 1.0))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	head.add_child(_title)
	var close_btn := Button.new()
	close_btn.text = "닫기"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(52, 32)
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	head.add_child(close_btn)

	for i in range(LINE_COUNT):
		var l := Label.new()
		l.text = ""
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(252, 0)
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", Color(0.88, 0.92, 0.97))
		vbox.add_child(l)
		_lines.append(l)

	_controls = HFlowContainer.new()
	_controls.add_theme_constant_override("h_separation", 5)
	_controls.add_theme_constant_override("v_separation", 5)
	_controls.custom_minimum_size = Vector2(252, 0)
	vbox.add_child(_controls)

	_note = Label.new()
	_note.text = ""
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(252, 0)
	_note.add_theme_font_size_override("font_size", 12)
	_note.add_theme_color_override("font_color", Color(0.58, 0.64, 0.75))
	vbox.add_child(_note)


func update_data(data: Dictionary) -> void:
	if not _built:
		_build()
	if data.is_empty():
		return
	_title.text = "기계 계기판 · %s" % String(data.get("title", ""))
	var lines: Array = data.get("lines", [])
	for i in range(_lines.size()):
		if i < lines.size():
			_lines[i].text = String(lines[i])
			_lines[i].visible = true
		else:
			_lines[i].visible = false
	var ctrl: Array = data.get("controls", [])
	var sig := String(data.get("kind", ""))
	for c in ctrl:
		sig += "|" + String(c[0])
	if sig != _built_sig:
		_built_sig = sig
		for ch in _controls.get_children():
			_controls.remove_child(ch)
			ch.queue_free()
		for c in ctrl:
			var b := Button.new()
			b.text = String(c[1])
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(60, 40)
			b.add_theme_font_size_override("font_size", 13)
			var action := String(c[0])
			b.pressed.connect(func() -> void: action_requested.emit(action))
			_controls.add_child(b)
	_note.text = String(data.get("note", ""))
