extends SceneTree
## alpha.6 헤드리스 성능 실측: `godot --headless --path . -s res://tools/bench_alpha6.gd`
##  - 160×120 / 320×240 합성 스트레스 틱 비용
##  - RGB 버퍼 갱신(전체/변경분) + Image.set_data + ImageTexture.update 렌더 경로 실측
##  - 대표 장면(프리셋 6 철배·프리셋 7 모래 침식) 틱 비용
##  - 프레임 예산 방어(_max_steps_for_frame)가 실제로 스텝을 줄이는지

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
		print("BENCH stress tick avg = %.2f ms (active=%d, chunks %d/%d active, heat_chunks=%d, thermal_every=%d, chunk %dx%d)" % [stress_ms, gs.active_count, _active_chunks(gs.chunk_active), gs.chunk_count, gs.heat_chunk_count, gs.thermal_every, gs.cw, gs.ch])
		# 렌더 경로: 전체 다시 그리기 / 바뀐 청크만 + 업로드
		var img := Image.create_from_data(gs.w, gs.h, false, Image.FORMAT_RGB8, gs.update_rgb())
		var tex := ImageTexture.create_from_image(img)
		var t1 := Time.get_ticks_usec()
		gs._rgb_full_dirty = true
		gs.update_rgb()
		var rgb_full := float(Time.get_ticks_usec() - t1) / 1000.0
		var t2 := Time.get_ticks_usec()
		for i in range(10):
			gs.tick()
			var buf := gs.update_rgb()
			if gs.rgb_dirty_count > 0:
				img.set_data(gs.w, gs.h, false, Image.FORMAT_RGB8, buf)
				tex.update(img)
		var render_inc := float(Time.get_ticks_usec() - t2) / 1000.0 / 10.0
		# 바뀐 칸이 없는 프레임(정지 장면)에서 갱신을 건너뛰는 비용
		for i in range(3):
			gs.update_rgb()
		var t3 := Time.get_ticks_usec()
		for i in range(30):
			gs.update_rgb()
		var rgb_idle := float(Time.get_ticks_usec() - t3) / 1000.0 / 30.0
		print("BENCH RGB full = %.2f ms | 틱+변경분+업로드 = %.2f ms | 변경 없음(갱신 생략) = %.3f ms" % [rgb_full, render_inc, rgb_idle])

	# 대표 장면 틱(강체·기계·부력 포함)
	for entry in [["copper_pot_160", 1], ["distillation_160", 4], ["distillation_320", 4], ["boat_preset_320", 6], ["wave_erosion_320", 7]]:
		var label: String = entry[0]
		var preset: int = entry[1]
		var main = load("res://main.tscn").instantiate()
		root.add_child(main)
		main.paused = true
		await process_frame
		main.paused = true
		main.size = Vector2(1280, 720)
		main._apply_layout()
		if preset != 6 and preset != 7:
			main._set_screen_mode(0 if label.ends_with("160") else 1, false, false)
		main._on_preset_selected(preset)
		main.paused = true
		for i in range(10):
			main._simulate_tick()
		var t4 := Time.get_ticks_usec()
		var n_ticks := 100
		for i in range(n_ticks):
			main._simulate_tick()
		var avg := float(Time.get_ticks_usec() - t4) / 1000.0 / float(n_ticks)
		print("BENCH main %s 100틱 = %.2f ms/tick (active=%d, chunks %d/%d, heat=%d, step상한=%d)" % [label, avg, main.grid.active_count, _active_chunks(main.grid.chunk_active), main.grid.chunk_count, main.grid.heat_chunk_count, main._max_steps_for_frame()])
		main.queue_free()
		await process_frame
		await process_frame

	# 320 철배 프리셋: 물리 프레임까지 돌려 안정된 뒤 비용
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
	var t5 := Time.get_ticks_usec()
	for i in range(30):
		main2._simulate_tick()
	var idle_avg := float(Time.get_ticks_usec() - t5) / 1000.0 / 30.0
	print("BENCH main boat_preset_320 settled 30틱 = %.2f ms/tick (chunks %d/%d, step상한=%d)" % [idle_avg, _active_chunks(main2.grid.chunk_active), main2.grid.chunk_count, main2._max_steps_for_frame()])
	# 프레임 예산 방어: 무거운 장면에서 _process가 실제로 1틱만 도는지
	main2._tick_ms_avg = 20.0
	main2._accum = 1.0
	main2.paused = false
	var tf0 := Time.get_ticks_usec()
	main2._process(1.0 / 60.0)
	var frame_ms := float(Time.get_ticks_usec() - tf0) / 1000.0
	print("BENCH frame guard: 목표 30fps(33ms) 예산, 틱 20ms 가정 시 프레임당 스텝=%d, 프레임 비용 %.2f ms, 남은 accum=%.3f" % [main2._last_steps, frame_ms, main2._accum])
	main2.paused = true
	main2.queue_free()
	await process_frame
	quit(0)
