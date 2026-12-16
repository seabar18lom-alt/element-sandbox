extends SceneTree
## alpha.5 실제 화면 캡처 (Xvfb + OpenGL). godot --path . -s res://tools/capture.gd

const Materials = preload("res://scripts/sim/materials.gd")

var main: Node = null
var shot_index := 0
const OUT_DIR := "res://screenshots"


func _initialize() -> void:
	_run()


func _shot(name: String) -> void:
	main._notice_panel.visible = false
	await process_frame
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	var path := "%s/%s.png" % [OUT_DIR, name]
	img.save_png(path)
	print("SHOT ", ProjectSettings.globalize_path(path), " ", img.get_width(), "x", img.get_height())
	shot_index += 1


func _ticks(n: int) -> void:
	for i in range(n):
		main._simulate_tick()


func _phys(count: int, tick_every: int = 2) -> void:
	for f in range(count):
		if f % tick_every == 0:
			main._simulate_tick()
		await physics_frame


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	await process_frame
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.size = Vector2(1280, 720)
	main._apply_layout()
	main.paused = true
	await process_frame
	await process_frame

	# 01. 서랍 접힌 넓은 캔버스 — 증류 실험(기울어진 냉각관)
	main._on_preset_selected(4)
	main.paused = true
	_ticks(560)
	main._select_tool("mat_%d" % Materials.WATER)
	main._set_settings_open(false, false)
	main._set_tools_open(false, false)
	main._canvas.reset_view()
	await process_frame
	await _shot("01_canvas_drawers_closed")

	# 02. 왼쪽 설정 서랍 열림
	main._set_settings_open(true, false)
	await process_frame
	await _shot("02_settings_drawer_open")

	# 03. 오른쪽 도구 서랍 열림 — 금속 탭 + 고정 벽/중력 물체 토글
	main._set_settings_open(false, false)
	main._on_preset_selected(2)
	main.paused = true
	await _phys(180, 2)
	main._on_tab_pressed("metals")
	main._select_tool("mat_%d" % Materials.IRON)
	main._set_tools_open(true, false)
	main._canvas.reset_view()
	await process_frame
	await _shot("03_tools_drawer_open")

	# 04. 세로 화면 (720×1280) — 도구 서랍 열림 & 접힌 화면
	main._set_tools_open(false, false)
	main._canvas.reset_view()
	root.size = Vector2i(720, 1280)
	main.size = Vector2(720, 1280)
	main._apply_layout()
	await process_frame
	await process_frame
	main._on_preset_selected(2)
	main.paused = true
	main._on_tab_pressed("metals")
	main._select_tool("mat_%d" % Materials.IRON)
	await _phys(120, 2)
	main._canvas.reset_view()
	await process_frame
	await _shot("04_portrait_720x1280_closed")
	main._on_tab_pressed("machine")
	main._set_tools_open(true, false)
	await process_frame
	await _shot("04b_portrait_720x1280_tools_open")
	main._set_tools_open(false, false)

	# 05. 320×240 철배 vs 쇠덩어리 부력 실험 (가로)
	root.size = Vector2i(1280, 720)
	main.size = Vector2(1280, 720)
	main._apply_layout()
	await process_frame
	await process_frame
	main._on_preset_selected(6)
	main.paused = true
	main._on_tab_pressed("elements")
	main._select_tool("mat_%d" % Materials.WATER)
	main._canvas.reset_view()
	await _phys(150, 2)
	main._canvas.reset_view()
	await process_frame
	await _shot("05_boat_buoyancy_320x240")

	# 06. 전체 지우기 확인 대화상자
	main._on_clear_all_pressed()
	await process_frame
	await _shot("06_clear_all_dialog")
	main._on_clear_cancel()
	await process_frame

	print("DONE shots=", shot_index)
	quit(0)
