extends SceneTree
## alpha.7 실제 화면 캡처 (Xvfb + OpenGL): godot --path . -s res://tools/capture_alpha7.gd
##  09: 중력 물체로 구리 배를 그리고 터치를 뗀 뒤 공중에 잔해가 남지 않은 장면
##  10: 마른 구리 U자 배가 물 위에 뜬 장면(공기실 마름)
##  11: 뱃전 위로 물을 부어 배 안 공기실이 차고 가라앉는 장면

const Materials = preload("res://scripts/sim/materials.gd")
const Medium = preload("res://scripts/sim/medium.gd")
const RigidWorld = preload("res://scripts/sim/rigid_world.gd")

var main: Node = null
var shot_index := 0
const OUT_DIR := "res://screenshots"


func _initialize() -> void:
	_run()


func _thick_boat(left: int, top: int, w: int, h: int, thick: int, mat: int) -> Array:
	var px: Array = []
	for y in range(top + h - thick, top + h):
		for x in range(left, left + w):
			px.append([x, y, mat])
	for y in range(top, top + h - thick):
		for x in range(left, left + thick):
			px.append([x, y, mat])
		for x in range(left + w - thick, left + w):
			px.append([x, y, mat])
	return px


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

	# 09. alpha.7 — 중력 물체로 그린 구리 획이 떨어지고 공중 잔해 0 (160×120)
	main._apply_preset(0)
	main.paused = true
	main._on_tab_pressed("metals")
	main._select_tool("mat_%d" % Materials.COPPER)
	main._on_draw_mode_pressed(1)
	main._on_brush_size_pressed(1)
	main._perform_clear_all()
	main._on_draw_mode_pressed(1)
	main._select_tool("mat_%d" % Materials.COPPER)
	main._on_tab_pressed("metals")
	# 소수점 좌표 + 빠른 스윕으로 U자 모양을 그린다(예전 alpha.6 에서 잔해가 남던 패턴)
	main._on_pointer_pressed(Vector2(34.4, 16.3))
	for i in range(1, 18):
		main._on_pointer_dragged(Vector2(34.4 + i * 1.9, 16.3), Vector2(1.9, 0))
	for i in range(1, 11):
		main._on_pointer_dragged(Vector2(66.7, 16.3 + i * 1.8), Vector2(0, 1.8))
	for i in range(1, 18):
		main._on_pointer_dragged(Vector2(66.7 - i * 1.9, 34.3), Vector2(-1.9, 0))
	for i in range(1, 10):
		main._on_pointer_dragged(Vector2(33.0, 34.3 - i * 1.8), Vector2(0, -1.8))
	main._on_pointer_released(Vector2(33.0, 16.5))
	main._select_tool("mat_%d" % Materials.COPPER)
	main._on_tab_pressed("metals")
	main._on_draw_mode_pressed(1)
	main._set_tools_open(false, false)
	main._set_settings_open(false, false)
	main._canvas.reset_view()
	await _phys(36)
	main._canvas.reset_view()
	await process_frame
	await _shot("09_gravity_draw_no_residue_160x120")

	# 10·11. alpha.7 — 구리 U자 배가 마른 채로 뜨고, 위에서 물을 부으면 가라앉는다 (160×120)
	main._perform_clear_all()
	main._set_screen_mode(0, false, false)
	main._select_medium(Medium.Level.NORMAL, false)
	main._on_draw_mode_pressed(0)
	main._p_rect(4, 8, 30, 115, Materials.STONE)
	main._p_rect(152, 156, 30, 115, Materials.STONE)
	main._p_rect(8, 152, 60, 115, Materials.WATER)
	var boat = main.rigid.spawn_blob_cells(_thick_boat(40, 40, 40, 20, 5, Materials.COPPER), -1.0, 0.0)
	main._dry_blob_footprint(boat)
	main._prime_scene_after_build()
	main._select_tool("mat_%d" % Materials.WATER)
	main._on_tab_pressed("elements")
	main._set_tools_open(false, false)
	main._set_settings_open(false, false)
	main._canvas.reset_view()
	await _phys(360)
	main._canvas.reset_view()
	await process_frame
	await _shot("10_boat_floating_dry_160x120")
	# 뱃전 위로 물을 붓는다
	var rim_top := int(floor(boat.position.y - 10.0))
	for k in range(28):
		for x in range(52, 65):
			main.grid.set_cell(x, rim_top - 2, Materials.WATER)
		main._simulate_tick()
		await physics_frame
		await physics_frame
		if k % 8 == 0:
			var infd: Dictionary = boat.get_meta("info")
			print("POUR k=", k, " y=", snappedf(boat.position.y, 0.1), " wet=", infd.actual_wet_count, " scoop=", infd.scoop_cells.size(), " flall=", infd.flood_all, " surf=", main.grid.surface_y)
		if k == 18:
			# 물이 반쯤 차서 배가 기울며 가라앉기 시작하는 순간
			main._canvas.reset_view()
			await process_frame
			await _shot("11_boat_cavity_flood_sinking_160x120")
	await _phys(120)
	var inf_dbg: Dictionary = boat.get_meta("info")
	print("DBG after pour: y=", boat.position.y, " wet=", inf_dbg.actual_wet_count, " fl=", inf_dbg.flooded, " flood_all=", inf_dbg.flood_all, " scoop=", inf_dbg.scoop_cells.size(), " surface=", main.grid.surface_y)

	print("DONE shots=", shot_index, " boat_y=", boat.position.y)
	quit(0)
