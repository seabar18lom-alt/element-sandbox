extends SceneTree
## alpha.5 헤드리스 성능 실측: `godot --headless --path . -s res://tools/bench_alpha5.gd`
## 160×120 과 320×240 모드에서 틱 평균(ms), RGB 변환 비용, 활성 청크 수를 출력한다.

const Materials = preload("res://scripts/sim/materials.gd")
const CAGrid = preload("res://scripts/sim/ca_grid.gd")


func _initialize() -> void:
	_run()


func _tick_avg(g, n: int) -> float:
	var t0 := Time.get_ticks_usec()
	for i in range(n):
		g.tick()
	return float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)


func _active_chunks(a) -> int:
	var n := 0
	for v in a:
		if v != 0:
			n += 1
	return n


func _stress_grid(w: int, h: int) -> CAGrid:
	var g = CAGrid.new(w, h)
	g.reset_rng(7)
	var sx := float(w) / 160.0
	var sy := float(h) / 120.0
	for y in range(int(60 * sy), int(115 * sy)):
		for x in range(w):
			var r := (x * 7 + y * 13) % 10
			if y > int(100 * sy) and x > int(30 * sx) and x < int(130 * sx):
				g.set_cell(x, y, Materials.SAND)
			elif r < 4:
				g.set_cell(x, y, Materials.WATER)
			elif r < 7:
				g.set_cell(x, y, Materials.SAND)
	for y in range(int(10 * sy), int(40 * sy)):
		for x in range(0, w, 3):
			g.set_cell(x, y, Materials.STEAM, 200)
	for x in range(0, w, int(10 * sx)):
		for y in range(int(40 * sy), int(60 * sy)):
			g.set_cell(x, y, Materials.COPPER)
	for x in range(0, w, int(17 * sx)):
		g.set_cell(x, int(59 * sy), Materials.HEATER)
	return g


func _run() -> void:
	for dims in [[160, 120], [320, 240]]:
		var w: int = dims[0]
		var h: int = dims[1]
		print("=== %d×%d ===" % [w, h])
		var g = CAGrid.new(w, h)
		print("BENCH empty tick avg = %.3f ms" % _tick_avg(g, 60))

		var gs = _stress_grid(w, h)
		for i in range(5):
			gs.tick()
		var t0 := Time.get_ticks_usec()
		for i in range(30):
			gs.tick()
		var stress_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 30.0
		var tc0 := Time.get_ticks_usec()
		gs.update_rgb()
		var rgb_full := float(Time.get_ticks_usec() - tc0) / 1000.0
		var tc1 := Time.get_ticks_usec()
		for i in range(10):
			gs.tick()
			gs.update_rgb()
		var rgb_inc := float(Time.get_ticks_usec() - tc1) / 1000.0 / 10.0 - stress_ms
		print("BENCH stress tick avg = %.2f ms (active=%d, chunks %d/%d active, heat_chunks=%d, thermal_every=%d, chunk %dx%d)" % [stress_ms, gs.active_count, _active_chunks(gs.chunk_active), gs.chunk_count, gs.heat_chunk_count, gs.thermal_every, gs.cw, gs.ch])
		print("BENCH RGB full = %.2f ms, RGB incremental(틱당, 변경 청크만) ≈ %.2f ms" % [rgb_full, maxf(rgb_inc, 0.0)])

	# main 씬 프리셋 틱(강체·기계·부력 포함)
	for entry in [["copper_pot_160", 1, 0], ["distillation_160", 4, 0], ["distillation_320", 4, 1], ["boat_preset_320", 6, 1]]:
		var label: String = entry[0]
		var preset: int = entry[1]
		var mode: int = entry[2]
		var main = load("res://main.tscn").instantiate()
		root.add_child(main)
		main.paused = true
		await process_frame
		main.paused = true
		main.size = Vector2(1280, 720)
		main._apply_layout()
		if mode == 1 and preset != 6:
			main._set_screen_mode(1, false, false)
		main._on_preset_selected(preset)
		main.paused = true
		var warm := 10
		for i in range(warm):
			main._simulate_tick()
		var t1 := Time.get_ticks_usec()
		var n_ticks := 100
		for i in range(n_ticks):
			main._simulate_tick()
		var avg := float(Time.get_ticks_usec() - t1) / 1000.0 / float(n_ticks)
		print("BENCH main %s first %d ticks after preset = %.2f ms/tick (active=%d, chunks %d/%d, heat=%d)" % [label, n_ticks, avg, main.grid.active_count, _active_chunks(main.grid.chunk_active), main.grid.chunk_count, main.grid.heat_chunk_count])
		main.queue_free()
		await process_frame
		await process_frame

	# 320×240 철배 프리셋: 물리 프레임까지 돌려 가라앉은 뒤(안정 상태) 틱 비용
	var main2 = load("res://main.tscn").instantiate()
	root.add_child(main2)
	main2.paused = true
	await process_frame
	main2.paused = true
	main2.size = Vector2(1280, 720)
	main2._apply_layout()
	main2._on_preset_selected(6)
	main2.paused = true
	for f in range(600):
		if f % 2 == 0:
			main2._simulate_tick()
		await physics_frame
	# 정지 상태 30틱
	var t2 := Time.get_ticks_usec()
	for i in range(30):
		main2._simulate_tick()
	var idle_avg := float(Time.get_ticks_usec() - t2) / 1000.0 / 30.0
	print("BENCH main boat_preset_320 settled (600프레임 뒤) 30틱 = %.2f ms/tick (chunks %d/%d, heat=%d)" % [idle_avg, _active_chunks(main2.grid.chunk_active), main2.grid.chunk_count, main2.grid.heat_chunk_count])
	# 배가 흔들려 물이 움직이는 동안(프리셋 직후 60틱) 비용 재측정
	main2._perform_clear_all()
	main2._on_preset_selected(6)
	main2.paused = true
	var t3 := Time.get_ticks_usec()
	for i in range(60):
		main2._simulate_tick()
	print("BENCH main boat_preset_320 right after preset 60틱 = %.2f ms/tick (chunks %d/%d)" % [float(Time.get_ticks_usec() - t3) / 1000.0 / 60.0, _active_chunks(main2.grid.chunk_active), main2.grid.chunk_count])
	main2.queue_free()
	await process_frame
	quit(0)
