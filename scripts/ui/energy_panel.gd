extends PanelContainer
## 에너지 계기판 (선택한 강체의 높이·속도·위치E·운동E·합계를 실시간 표시).

signal close_requested

var _title: Label
var _h_label: Label
var _v_label: Label
var _w_label: Label
var _ep_val: Label
var _ek_val: Label
var _total_val: Label
var _note: Label
var _ep_bar: ProgressBar
var _ek_bar: ProgressBar
var _built := false


func _ready() -> void:
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_STOP

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.068, 0.098, 0.94)
	sb.border_color = Color(0.24, 0.31, 0.45, 0.95)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	add_child(vbox)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	vbox.add_child(head)
	_title = Label.new()
	_title.text = "계기판"
	_title.add_theme_font_size_override("font_size", 17)
	_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var close_btn := Button.new()
	close_btn.text = "닫기"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(52, 32)
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	head.add_child(close_btn)

	_h_label = _make_label("높이 h   0.0 cm")
	vbox.add_child(_h_label)
	_v_label = _make_label("속도 v   0.00 m/s")
	vbox.add_child(_v_label)
	_w_label = _make_label("각속도 ω   0.00 rad/s")
	vbox.add_child(_w_label)

	_ep_val = _add_row(vbox, "위치E", Color(0.55, 0.75, 1.0))
	_ep_bar = _make_bar(Color(0.30, 0.56, 0.95))
	vbox.add_child(_ep_bar)

	_ek_val = _add_row(vbox, "운동E", Color(1.0, 0.68, 0.36))
	_ek_bar = _make_bar(Color(0.96, 0.55, 0.22))
	vbox.add_child(_ek_bar)

	_total_val = _add_row(vbox, "합계", Color(0.92, 0.95, 0.99))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 2)
	vbox.add_child(gap)

	_note = Label.new()
	_note.text = ""
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override("font_size", 12)
	_note.add_theme_color_override("font_color", Color(0.58, 0.64, 0.75))
	_note.custom_minimum_size = Vector2(250, 0)
	vbox.add_child(_note)


func _make_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	return l


func _add_row(vbox: VBoxContainer, name_text: String, color: Color) -> Label:
	var row := HBoxContainer.new()
	var n := Label.new()
	n.text = name_text
	n.add_theme_font_size_override("font_size", 15)
	n.add_theme_color_override("font_color", color)
	row.add_child(n)
	var val := Label.new()
	val.text = "0.000 J"
	val.add_theme_font_size_override("font_size", 15)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(val)
	vbox.add_child(row)
	return val


func _make_bar(color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 9)
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 0.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.11, 0.13, 0.18)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func update_data(data: Dictionary) -> void:
	if not _built:
		_build()
	_title.text = "계기판 · %s" % String(data.get("label", ""))
	_h_label.text = "높이 h   %.1f cm" % (float(data.height_m) * 100.0)
	_v_label.text = "속도 v   %.2f m/s" % float(data.speed_mps)
	_w_label.text = "각속도 ω   %.2f rad/s" % float(data.omega)
	_ep_val.text = "%.3f J" % float(data.ep_j)
	_ek_val.text = "%.3f J" % float(data.ek_j)
	_total_val.text = "%.3f J" % float(data.total_j)
	var mx := maxf(float(data.total_j), 0.000001)
	_ep_bar.max_value = mx
	_ep_bar.value = float(data.ep_j)
	_ek_bar.max_value = mx
	_ek_bar.value = float(data.ek_j)
	_note.text = "질량 %.1f g · 근사치(충돌·마찰에서 에너지가 조금씩 손실)" % (float(data.mass_kg) * 1000.0)
