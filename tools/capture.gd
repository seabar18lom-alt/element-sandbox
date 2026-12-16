extends SceneTree
## 실제 화면 캡처 (Xvfb + OpenGL). godot --path . -s res://tools/capture.gd

const Materials = preload("res://scripts/sim/materials.gd")
const SaveSystem = preload("res://scripts/sim/save_system.gd")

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
	print("SHOT ", PathsName(path), " ", img.get_width(), "x", img.get_height())
	shot_index += 1


func PathsName(p: String) -> String:
	return ProjectSettings.globalize_path(p)


## 캔버스를 지정 배율로 확대하고 world_pos를 화면 가운데에 둔다(두 손가락 확대와 같은 효과).
func _zoom_to(main_ref: Node, factor: float, center: Vector2) -> void:
	var cv = main_ref._canvas
	cv.zoom = clampf(factor, 0.75, 5.0)
	var sc: float = cv.fit_scale * cv.zoom
	cv.pan = cv.size * 0.5 - center * sc - cv.fit_offset
	cv._clamp_pan()


func _wait(seconds: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(seconds * 1000.0):
		await process_frame


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	await process_frame
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.size = Vector2(1280, 720)
	main._apply_layout()
	await _wait(0.4)

	# 1. 기본 화면 (원소 탭)
	main._on_tab_pressed("elements")
	main._select_tool("mat_%d" % Materials.WATER)
	await _wait(0.2)
	main._on_pointer_pressed(Vector2(40, 20))
	for i in range(20):
		main._on_pointer_dragged(Vector2(40 + i * 3, 20), Vector2(3, 0))
	main._on_pointer_released(Vector2(100, 20))
	main._select_tool("mat_%d" % Materials.SAND)
	main._on_pointer_pressed(Vector2(70, 30))
	for i in range(20):
		main._on_pointer_dragged(Vector2(70, 30 + i * 2), Vector2(0, 2))
	main._on_pointer_released(Vector2(70, 70))
	for i in range(60):
		main._simulate_tick()
	await _shot("01_ui_elements")

	# 2. 구리 냄비 끓이기
	main._on_preset_selected(1)
	main._preset_option.selected = 1
	for i in range(260):
		main._simulate_tick()
	await _shot("02_copper_pot_boiling")

	# 3. 재질 부력 비교
	main._on_preset_selected(2)
	main._preset_option.selected = 2
	await _wait(3.0)
	await _shot("03_buoyancy")

	# 4. 강체 재질 + 계기판
	main._on_preset_selected(2)
	main._preset_option.selected = 2
	await _wait(2.0)
	main._on_tab_pressed("rigid")
	main._select_tool("pick")
	var bodies: Array = main.rigid.get_bodies()
	if bodies.size() > 0:
		main._on_pointer_pressed(bodies[0].position)
		main._on_pointer_released(bodies[0].position)
	await _wait(0.4)
	await _shot("04_rigid_material_panel")

	# 5. 진공에서 불이 꺼짐
	main._on_preset_selected(3)
	main._preset_option.selected = 3
	for i in range(12):
		main._simulate_tick()
	await _shot("05_vacuum_fire")

	# 6. 금속 탭 + 열전도 (히터 위 구리 막대)
	main._on_preset_selected(0)
	main._preset_option.selected = 0
	main._select_medium(2, false)
	main.grid.clear()
	main.rigid.clear_all()
	main._on_tab_pressed("metals")
	main._select_tool("mat_%d" % Materials.COPPER)
	main._on_pointer_pressed(Vector2(60, 90))
	for i in range(10):
		main._on_pointer_dragged(Vector2(60 + i * 4, 90), Vector2(4, 0))
	main._on_pointer_released(Vector2(100, 90))
	main._select_tool("mat_%d" % Materials.HEATER)
	main._on_pointer_pressed(Vector2(58, 91))
	main._on_pointer_released(Vector2(58, 91))
	for i in range(120):
		main._simulate_tick()
	await _shot("06_heat_conduction")

	# 7. 증류 실험: 기울어진 유리관 냉각관을 타고 증기가 흐르는 장면
	main._on_preset_selected(4)
	main._preset_option.selected = 4
	main._canvas.reset_view()
	for i in range(430):
		main._simulate_tick()
	_zoom_to(main, 1.6, Vector2(74.0, 98.0))
	await _wait(0.3)
	await _shot("08_distillation_flow")

	# 8. 증류 실험: 비커에 물이 모인 장면 + 냉각관 확대
	for i in range(380):
		main._simulate_tick()
	await _wait(0.2)
	await _shot("09_distillation_beaker")
	_zoom_to(main, 2.2, Vector2(92.0, 90.0))
	await _wait(0.3)
	await _shot("10_distillation_closeup")
	main._canvas.reset_view()

	# 9. 세로 화면
	root.size = Vector2i(720, 1280)
	main.size = Vector2(720, 1280)
	main._apply_layout()
	main._on_preset_selected(1)
	main._preset_option.selected = 1
	for i in range(200):
		main._simulate_tick()
	await _wait(0.5)
	await _shot("07_portrait_pot")

	# 10. alpha.4 — 기어 트레인 & 전자석 크레인 (가로)
	root.size = Vector2i(1280, 720)
	main.size = Vector2(1280, 720)
	main._apply_layout()
	main._canvas.reset_view()
	main._on_tab_pressed("machine")
	main._on_preset_selected(5)
	main._preset_option.selected = 5
	for i in range(130):
		main._simulate_tick()
	main._canvas.reset_view()
	_zoom_to(main, 1.35, Vector2(58.0, 76.0))
	await _wait(0.4)
	await _shot("11_gear_crane")

	# 11. 상자를 위까지 들어올린 뒤 전자석 계기판
	for i in range(430):
		main._simulate_tick()
	main._on_tab_pressed("rigid")
	main._select_tool("pick")
	var magp: Vector2 = main.machines.magnets[0].pos
	main._on_pointer_pressed(magp)
	main._on_pointer_released(magp)
	main._canvas.reset_view()
	_zoom_to(main, 1.15, Vector2(62.0, 62.0))
	await _wait(0.5)
	await _shot("12_crane_lifted_magnet_panel")

	# 12. 모터 계기판 + 기어 트레인 확대
	main._on_pointer_pressed(Vector2(40.0, 40.0))
	main._on_pointer_released(Vector2(40.0, 40.0))
	_zoom_to(main, 2.0, Vector2(54.0, 52.0))
	await _wait(0.5)
	await _shot("13_motor_panel_gear_train")

	# 13. 기어 계기판(기어비·토크)
	main._on_pointer_pressed(Vector2(52.8, 40.0))
	main._on_pointer_released(Vector2(52.8, 40.0))
	await _wait(0.4)
	await _shot("14_gear_panel_ratio")

	# 14. 저장·불러오기 3슬롯 대화상자
	main._canvas.reset_view()
	main._on_machine_close()
	main._save_slot(1)
	main._on_preset_selected(1)
	for i in range(30):
		main._simulate_tick()
	main._save_slot(2)
	main._load_slot(1)
	main._on_save_dialog_pressed()
	await _wait(0.4)
	await _shot("15_save_slots")
	main._on_save_dialog_close()
	SaveSystem.delete_slot(1)
	SaveSystem.delete_slot(2)

	# 15. 세로 화면 — 기계·전기 탭 + 크레인
	root.size = Vector2i(720, 1280)
	main.size = Vector2(720, 1280)
	main._apply_layout()
	main._on_tab_pressed("machine")
	main._on_preset_selected(5)
	main._preset_option.selected = 5
	for i in range(280):
		main._simulate_tick()
	main._canvas.reset_view()
	await _wait(0.5)
	await _shot("16_portrait_machine_crane")

	print("DONE shots=", shot_index)
	quit(0)
