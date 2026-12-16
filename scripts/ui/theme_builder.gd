extends RefCounted
## 어두운 실험판 테마를 코드로 만든다 (폰터치용 큰 버튼).

const COL_BG := Color(0.055, 0.063, 0.086)
const COL_PANEL := Color(0.070, 0.085, 0.118)
const COL_BTN := Color(0.13, 0.16, 0.23)
const COL_BTN_BORDER := Color(0.24, 0.29, 0.40)
const COL_ACCENT := Color(0.36, 0.66, 0.98)
const COL_TEXT := Color(0.90, 0.93, 0.97)
const COL_MUTED := Color(0.62, 0.68, 0.79)


static func make_box(bg: Color, border: Color, radius: int = 8, margin_h: int = 10, margin_v: int = 6, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


static func build(regular: Font, bold: Font) -> Theme:
	var t := Theme.new()
	t.default_font = regular
	t.default_font_size = 18

	t.set_color("font_color", "Label", COL_TEXT)

	var normal := make_box(COL_BTN, COL_BTN_BORDER, 8, 10, 6)
	var hover := make_box(Color(0.17, 0.21, 0.31), Color(0.35, 0.44, 0.62), 8, 10, 6)
	var pressed := make_box(Color(0.14, 0.33, 0.56), COL_ACCENT, 8, 10, 6)
	var disabled := make_box(Color(0.10, 0.12, 0.16), Color(0.18, 0.21, 0.28), 8, 10, 6)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font("font", "Button", bold)
	t.set_font_size("font_size", "Button", 17)
	t.set_color("font_color", "Button", Color(0.87, 0.90, 0.95))
	t.set_color("font_hover_color", "Button", Color(1, 1, 1))
	t.set_color("font_pressed_color", "Button", Color(1, 1, 1))
	t.set_color("font_hover_pressed_color", "Button", Color(1, 1, 1))
	t.set_color("font_focus_color", "Button", Color(1, 1, 1))
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.53, 0.6))

	var panel := make_box(COL_PANEL, Color(0.16, 0.19, 0.27), 10, 0, 0)
	t.set_stylebox("panel", "PanelContainer", panel)

	t.set_stylebox("background", "ProgressBar", make_box(Color(0.10, 0.12, 0.17), Color(0, 0, 0, 0), 4, 0, 0, 0))
	t.set_stylebox("fill", "ProgressBar", make_box(COL_ACCENT, Color(0, 0, 0, 0), 4, 0, 0, 0))

	return t
