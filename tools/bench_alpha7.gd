extends SceneTree
## alpha.7 헤드리스 성능 실측: `godot --headless --path . -s res://tools/bench_alpha7.gd`
##  - 프리셋 6(320×240 철배·나무배)에서 실제 격자 침수 스캔이 얹힌 뒤의 틱 비용
##  - apply_to_grid(강체 solid 마스킹 + 공기실 배수/웻 스캔) 비용 분해
##  - 160×120 손그린 구리 배 한 척 장면 틱 비용

const Materials = preload("res://scripts/sim/materials.gd")
const CAGrid = preload("res://scripts/sim/ca_grid.gd")
const Medium = preload("res://scripts/sim/medium.gd")
const RigidWorld = preload("res://scripts/sim/rigid_world.gd")


func _initialize() -> void:
	_run()


func _boat_cells(left: int, top: int, width: int, height: int, bottom_thick: int, wall_thick: int, mat: int) -> Array:
	var px: Array = []
	for y in range(top + height - bottom_thick, top + height):
		for x in range(left, left + width):
			px.append([x, y, mat])
	for y in range(top, top + height - bottom_thick):
		for x in range(left, left + wall_thick):
			px.append([x, y, mat])
		for x in range(left + width - wall_thick, left + width):
			px.append([x, y, mat])
	return px


func _run() -> void:
	# 1) 프리셋 6 (320×240) — 배 2척 + 쇠덩어리
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.paused = true
	await process_frame
	await process_frame
	main.paused = true
	main.size = Vector2(1280, 720)
	main._apply_layout()
	main._on_preset_selected(6)
	main.paused = true
	await process_frame
	for f in range(40):
		main._simulate_tick()
		await physics_frame
	var t0 := Time.get_ticks_usec()
	var n := 100
	for f in range(n):
		main._simulate_tick()
		await physics_frame
	var tick_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)
	print("BENCH preset6 320: simulate_tick+physics avg = %.2f ms (tick_avg=%.2f ms)" % [tick_ms, main._tick_ms_avg])
	var t1 := Time.get_ticks_usec()
	for i in range(80):
		main.rigid.apply_to_grid(main.grid)
	var apply_ms := float(Time.get_ticks_usec() - t1) / 1000.0 / 80.0
	var t2 := Time.get_ticks_usec()
	for i in range(80):
		main.grid.tick()
	var gtick_ms := float(Time.get_ticks_usec() - t2) / 1000.0 / 80.0
	print("BENCH preset6 320: apply_to_grid = %.3f ms / grid.tick = %.3f ms" % [apply_ms, gtick_ms])
	main.queue_free()
	await process_frame
	await process_frame

	# 2) 160×120 손그린 구리 배 한 척 (수조 + 물)
	var g := CAGrid.new(160, 120)
	g.reset_rng(45)
	var host := Node2D.new()
	root.add_child(host)
	var rw = RigidWorld.new()
	host.add_child(rw)
	rw.set_grid(g)
	rw.set_medium(Medium.Level.NORMAL)
	await physics_frame
	for y in range(30, 116):
		for x in range(4, 8):
			g.set_cell(x, y, Materials.STONE)
		for x in range(152, 156):
			g.set_cell(x, y, Materials.STONE)
	for y in range(60, 115):
		for x in range(8, 152):
			g.set_cell(x, y, Materials.WATER)
	rw.apply_to_grid(g)
	g.tick()
	var boat = rw.spawn_blob_cells(_boat_cells(30, 40, 40, 20, 5, 5, Materials.COPPER))
	for f in range(240):
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame
	var t3 := Time.get_ticks_usec()
	var n2 := 80
	for i in range(n2):
		rw.apply_to_grid(g)
		g.tick()
		rw.interact_with_grid(g)
	var step_ms := float(Time.get_ticks_usec() - t3) / 1000.0 / float(n2)
	var t4 := Time.get_ticks_usec()
	for i in range(n2):
		rw.apply_to_grid(g)
	var apply160 := float(Time.get_ticks_usec() - t4) / 1000.0 / float(n2)
	print("BENCH 160 boat+tank: apply_to_grid+tick avg = %.2f ms (apply_to_grid=%.3f ms) boat_y=%.1f wet=%d" % [step_ms, apply160, boat.position.y, int(boat.get_meta("info").actual_wet_count)])
	host.queue_free()
	await process_frame
	quit(0)
