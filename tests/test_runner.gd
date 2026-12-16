extends SceneTree
## 헤드리스 자동 검증: `godot --headless --path . -s res://tests/test_runner.gd`
## 통과/실패를 출력하고, 실패가 있으면 종료 코드 1.

const Materials = preload("res://scripts/sim/materials.gd")
const CAGrid = preload("res://scripts/sim/ca_grid.gd")
const Medium = preload("res://scripts/sim/medium.gd")
const EnergyCalc = preload("res://scripts/sim/energy_calc.gd")
const RigidWorldScript = preload("res://scripts/sim/rigid_world.gd")

var passed := 0
var failed := 0
var _fail_lines: Array[String] = []


func check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passed += 1
		print("  [PASS] ", name)
	else:
		failed += 1
		var line := name + (" — " + detail if detail != "" else "")
		_fail_lines.append(line)
		print("  [FAIL] ", line)


func _near(a: float, b: float, eps: float) -> bool:
	return absf(a - b) <= eps


func _initialize() -> void:
	_run()


func _run() -> void:
	print("=== Sandbox Lab headless tests ===")
	_test_materials_basics()
	_test_sand_falls_and_piles()
	_test_water_spreads_and_extinguishes()
	_test_fire_wood_smoke()
	_test_wind()
	_test_counters_consistency()
	_test_medium_config()
	_test_energy_formulas()
	_test_benchmark()
	await _test_rigid_physics()
	await _test_main_scene_smoke()
	print("=== RESULT: %d passed, %d failed ===" % [passed, failed])
	if failed > 0:
		for l in _fail_lines:
			print("  FAILED: ", l)
	quit(1 if failed > 0 else 0)


func _test_materials_basics() -> void:
	print("[1] materials & grid basics")
	check(Materials.COUNT == 8, "물질 8종 정의")
	check(Materials.NAMES.size() == 8 and Materials.COLORS.size() == 8, "이름·색 배열 길이")
	var g := CAGrid.new()
	check(g.active_count == 0, "초기 격자 비어 있음")
	var changed := g.paint_circle(Vector2(10.0, 10.0), Materials.SAND, 0.5)
	check(changed == 1, "반지름 0.5 붓 → 1칸 칠함", "changed=%d" % changed)
	check(g.get_cell(10, 10) == Materials.SAND, "모래 칸 확인")
	check(g.active_count == 1 and g.powder_count == 1, "카운터 증가")
	g.set_cell(-5, 0, Materials.WATER)
	g.set_cell(999, 999, Materials.WATER)
	check(g.active_count == 1, "격자 밖 좌표는 무시")
	g.paint_circle(Vector2(20, 20), Materials.STONE, 4.0)
	check(g.get_cell(20, 20) == Materials.STONE and g.get_cell(24, 20) == Materials.STONE, "돌 원형 붓")
	check(g.get_cell(25, 20) == Materials.EMPTY, "붓 반지름 밖은 빈칸")
	var before := g.active_count
	var erased := g.erase_circle(Vector2(20, 20), 4.0)
	check(erased == before - 1, "지우개가 돌을 지움", "erased=%d before=%d" % [erased, before])
	g.clear()
	check(g.active_count == 0 and g.get_cell(10, 10) == Materials.EMPTY, "clear 후 빈 격자")
	var rgb := g.update_rgb()
	check(rgb.size() == 160 * 120 * 3, "RGB 버퍼 크기 160×120×3")
	check(rgb[0] < 60 and rgb[2] < 60, "빈칸 색은 어두운 배경색", "rgb0=%d,%d,%d" % [rgb[0], rgb[1], rgb[2]])


func _test_sand_falls_and_piles() -> void:
	print("[2] sand falls & piles")
	var g := CAGrid.new()
	g.set_cell(80, 10, Materials.SAND)
	for i in range(5):
		g.tick()
	check(g.get_cell(80, 15) == Materials.SAND, "모래가 5틱에 5칸 아래로")
	check(g.get_cell(80, 10) == Materials.EMPTY, "원래 칸은 빈칸")
	check(g.active_count == 1, "모래 수 보존")

	var g2 := CAGrid.new()
	for x in range(70, 91):
		g2.set_cell(x, 110, Materials.STONE)
	g2.set_cell(80, 100, Materials.SAND)
	for i in range(20):
		g2.tick()
	check(g2.get_cell(80, 109) == Materials.SAND, "돌 위에 멈춰 쌓임")
	check(g2.get_cell(80, 110) == Materials.STONE, "돌은 그대로")
	# 쌓인 모래 더미: 위에 떨어뜨리면 빈 대각선으로 흘러내림
	for i in range(30):
		g2.tick()
	g2.set_cell(80, 90, Materials.SAND)
	for i in range(40):
		g2.tick()
	var sand_count := 0
	var min_x := 999
	var max_x := -1
	for y in range(100, 110):
		for x in range(60, 101):
			if g2.get_cell(x, y) == Materials.SAND:
				sand_count += 1
				min_x = mini(min_x, x)
				max_x = maxi(max_x, x)
	check(sand_count == 2, "두 번째 모래도 보존", "count=%d" % sand_count)
	check(min_x <= 80 and max_x >= 80, "모래가 범위 안에 정착", "x=%d..%d" % [min_x, max_x])


func _test_water_spreads_and_extinguishes() -> void:
	print("[3] water spreads & extinguishes fire")
	var g := CAGrid.new()
	for x in range(60, 101):
		g.set_cell(x, 60, Materials.STONE)
	g.set_cell(80, 59, Materials.WATER)
	var start_x := 80
	var moved_side := false
	for i in range(4):
		g.tick()
		for x in range(60, 101):
			if g.get_cell(x, 59) == Materials.WATER and x != start_x:
				moved_side = true
	check(moved_side, "물이 아래가 막히면 옆으로 퍼짐")
	check(g.liquid_count == 1 and g.active_count >= 1, "물 수 보존(1칸)")

	var g2 := CAGrid.new()
	g2.set_cell(50, 60, Materials.WATER)
	g2.set_cell(51, 60, Materials.FIRE, 30)
	g2.tick()
	check(g2.get_cell(51, 60) == Materials.EMPTY, "물이 닿은 불이 꺼짐")
	check(g2.get_cell(50, 60) == Materials.EMPTY, "불을 끈 물은 사라짐(1단계 규칙)")
	check(g2.active_count == 0, "둘 다 사라진 뒤 빈 격자")

	# 물은 연기 속을 통과해 아래로
	var g3 := CAGrid.new()
	g3.set_cell(70, 50, Materials.WATER)
	g3.set_cell(70, 51, Materials.SMOKE, 200)
	g3.tick()
	check(g3.get_cell(70, 51) == Materials.WATER, "물이 연기와 자리를 바꿔 내려감")
	check(g3.gas_count == 1, "연기가 사라지지 않고 유지됨")
	var smoke_above := false
	for yy in range(0, 51):
		if g3.get_cell(70, yy) == Materials.SMOKE:
			smoke_above = true
	check(smoke_above, "연기는 물 위로 밀려남")


func _test_fire_wood_smoke() -> void:
	print("[4] fire, wood burning, smoke")
	# 불 수명 → 연기 또는 재
	var g := CAGrid.new()
	g.set_cell(80, 80, Materials.FIRE, 3)
	for i in range(4):
		g.tick()
	var found_smoke := 0
	var found_ash := 0
	var still_fire := 0
	for y in range(120):
		for x in range(160):
			var m := g.get_cell(x, y)
			if m == Materials.SMOKE:
				found_smoke += 1
			elif m == Materials.ASH:
				found_ash += 1
			elif m == Materials.FIRE:
				still_fire += 1
	check(still_fire == 0 and (found_smoke + found_ash) == 1, "수명이 다한 불은 연기나 재 1칸으로 변함", "fire=%d smoke=%d ash=%d" % [still_fire, found_smoke, found_ash])

	# 나무에 불 옮겨붙기 (고정 시드로 결정적)
	var g2 := CAGrid.new()
	g2.reset_rng(12345)
	for y in range(75, 86):
		for x in range(45, 56):
			g2.set_cell(x, y, Materials.WOOD)
	# 가운데 아래에 불을 붙임
	g2.set_cell(50, 85, Materials.FIRE, 45)
	g2.set_cell(50, 84, Materials.FIRE, 45)
	var wood_before := g2.static_count
	var target_index := g2.idx(50, 83)
	var burned := false
	for i in range(300):
		g2.tick()
		if g2.cells[target_index] != Materials.WOOD:
			burned = true
			break
	check(burned, "불이 닿은 나무가 불에 옮겨붙음", "static_count=%d" % g2.static_count)
	check(g2.static_count < wood_before, "나무 칸이 줄어듦(연소)", "before=%d after=%d" % [wood_before, g2.static_count])
	# 계속 태우면 연기나 재가 생긴다
	var has_smoke_or_ash := false
	for i in range(120):
		g2.tick()
		if g2.gas_count > 0 or g2.powder_count > 0:
			has_smoke_or_ash = true
			break
	check(has_smoke_or_ash, "나무가 타서 연기·재가 생김")

	# 연기는 위로 오르고 수명이 다하면 사라짐
	var g3 := CAGrid.new()
	g3.reset_rng(777)
	g3.set_cell(80, 100, Materials.SMOKE, 200)
	for i in range(12):
		g3.tick()
	var smoke_y := -1
	for y in range(120):
		for x in range(160):
			if g3.get_cell(x, y) == Materials.SMOKE:
				smoke_y = y
	check(smoke_y >= 0 and smoke_y < 100, "연기가 위로 떠오름", "smoke_y=%d" % smoke_y)
	for i in range(260):
		g3.tick()
	check(g3.gas_count == 0, "수명이 다한 연기는 사라짐", "gas=%d" % g3.gas_count)


func _test_wind() -> void:
	print("[5] wind")
	# 전역 바람: 연기가 바람 방향으로 흐름
	var g := CAGrid.new()
	g.reset_rng(4242)
	g.set_cell(20, 60, Materials.SMOKE, 500)
	g.wind = Vector2(2.0, 0.0)
	for i in range(15):
		g.tick()
	var smoke_x := -1
	var smoke_y := -1
	for y in range(120):
		for x in range(160):
			if g.get_cell(x, y) == Materials.SMOKE:
				smoke_x = x
				smoke_y = y
	check(smoke_x > 20, "바람이 연기를 오른쪽으로 밀어냄", "x=%d y=%d" % [smoke_x, smoke_y])

	# 바람 브러시: 연기·재·불만 밀고 모래는 안 밀림
	var g2 := CAGrid.new()
	g2.set_cell(50, 50, Materials.SMOKE, 300)
	g2.set_cell(60, 50, Materials.ASH)
	g2.set_cell(70, 50, Materials.SAND)
	g2.set_cell(56, 56, Materials.FIRE, 50)
	var affected := g2.apply_wind_brush(Vector2(58, 53), 14.0, Vector2(1, 0), 2.0)
	check(g2.get_cell(50, 50) == Materials.EMPTY, "연기가 바람 브러시로 밀림")
	check(g2.get_cell(52, 50) == Materials.SMOKE, "연기가 오른쪽으로 2칸 이동")
	check(g2.get_cell(60, 50) == Materials.EMPTY and g2.get_cell(62, 50) == Materials.ASH, "재도 바람에 밀림")
	check(g2.get_cell(70, 50) == Materials.SAND, "모래는 바람 브러시에 안 밀림")
	check(g2.get_cell(58, 56) == Materials.FIRE, "불도 바람에 밀림")
	check(affected == 3, "밀린 칸 수 3", "affected=%d" % affected)
	check(g2.wind.x > 0.5, "전역 바람 세팅됨", "wind=%s" % str(g2.wind))


func _test_counters_consistency() -> void:
	print("[6] counters consistency")
	var g := CAGrid.new()
	g.reset_rng(99)
	g.paint_circle(Vector2(40, 30), Materials.SAND, 8.0)
	g.paint_circle(Vector2(80, 20), Materials.WATER, 8.0)
	g.paint_circle(Vector2(110, 40), Materials.WOOD, 5.0)
	g.paint_circle(Vector2(112, 46), Materials.FIRE, 3.0)
	g.paint_circle(Vector2(30, 60), Materials.SMOKE, 5.0)
	for i in range(120):
		g.tick()
	var act := 0
	var powder := 0
	var liquid := 0
	var gas := 0
	var static_c := 0
	for i in range(CAGrid.N):
		var m := g.cells[i]
		match m:
			Materials.EMPTY:
				pass
			Materials.SAND, Materials.ASH:
				powder += 1
				act += 1
			Materials.WATER:
				liquid += 1
				act += 1
			Materials.FIRE, Materials.SMOKE:
				gas += 1
				act += 1
			_:
				static_c += 1
				act += 1
	check(act == g.active_count, "active_count 일치", "%d vs %d" % [act, g.active_count])
	check(powder == g.powder_count, "powder_count 일치", "%d vs %d" % [powder, g.powder_count])
	check(liquid == g.liquid_count, "liquid_count 일치", "%d vs %d" % [liquid, g.liquid_count])
	check(gas == g.gas_count, "gas_count 일치", "%d vs %d" % [gas, g.gas_count])
	check(static_c == g.static_count, "static_count 일치", "%d vs %d" % [static_c, g.static_count])


func _test_medium_config() -> void:
	print("[7] medium levels")
	check(Medium.NAMES.size() == 4, "매질 4단계")
	check(Medium.LINEAR_DAMP[0] == 0.0, "진공은 감쇠 0")
	check(Medium.LINEAR_DAMP[0] < Medium.LINEAR_DAMP[1] and Medium.LINEAR_DAMP[1] < Medium.LINEAR_DAMP[2] and Medium.LINEAR_DAMP[2] < Medium.LINEAR_DAMP[3], "단계가 올라갈수록 감쇠 증가")
	check(Medium.name_of(0) == "진공" and Medium.name_of(3) == "짙은 공기", "매질 이름")


func _test_energy_formulas() -> void:
	print("[8] energy formulas")
	var d := EnergyCalc.compute(0.5, 100.0, 100.0, 200.0, 2.0)
	# h=1m, v=2m/s, I_si=0.01, ω=2
	check(_near(d.height_m, 1.0, 1e-9), "높이 100칸 = 1 m", str(d.height_m))
	check(_near(d.speed_mps, 2.0, 1e-9), "속도 200칸/s = 2 m/s", str(d.speed_mps))
	check(_near(d.ep_j, 0.5 * 9.8 * 1.0, 1e-6), "위치E = mgh = 4.9 J", str(d.ep_j))
	check(_near(d.ek_lin_j, 0.5 * 0.5 * 4.0, 1e-6), "병진 운동E = 1.0 J", str(d.ek_lin_j))
	check(_near(d.ek_rot_j, 0.5 * 0.01 * 4.0, 1e-6), "회전 운동E = 0.02 J", str(d.ek_rot_j))
	check(_near(d.ek_j, 1.02, 1e-6), "운동E 합 = 1.02 J", str(d.ek_j))
	check(_near(d.total_j, 5.92, 1e-6), "합계 = 5.92 J", str(d.total_j))
	var d2 := EnergyCalc.compute(1.0, 0.0, -50.0, 0.0, 0.0)
	check(d2.height_m == 0.0 and d2.ep_j == 0.0, "기준선 아래 높이는 0으로 자름")


func _test_benchmark() -> void:
	print("[9] CA benchmark (headless)")
	var g := CAGrid.new()
	g.reset_rng(1)
	# 바쁜 격자: 아래 절반에 모래/물, 위쪽에 연기, 일부 나무·불
	for y in range(60, 115):
		for x in range(160):
			var r := (x * 7 + y * 13) % 10
			if y > 100 and x > 30 and x < 130:
				g.set_cell(x, y, Materials.SAND)
			elif r < 5:
				g.set_cell(x, y, Materials.WATER)
			elif r < 8:
				g.set_cell(x, y, Materials.SAND)
			else:
				g.set_cell(x, y, Materials.EMPTY)
	for y in range(10, 40):
		for x in range(0, 160, 3):
			g.set_cell(x, y, Materials.SMOKE, 100)
	for x in range(0, 160, 10):
		for y in range(40, 60):
			g.set_cell(x, y, Materials.WOOD)
	for x in range(0, 160, 17):
		g.set_cell(x, 59, Materials.FIRE, 40)
	print("  active=", g.active_count, " powder=", g.powder_count, " liquid=", g.liquid_count, " gas=", g.gas_count)
	# 워밍업
	for i in range(5):
		g.tick()
	var t0 := Time.get_ticks_usec()
	var n := 30
	for i in range(n):
		g.tick()
	var avg_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(n)
	print("  BENCH CA tick avg = %.3f ms (grid 160x120, active %d)" % [avg_ms, g.active_count])
	# RGB 버퍼 변환 시간
	var t1 := Time.get_ticks_usec()
	for i in range(10):
		g.update_rgb()
	var rgb_ms := float(Time.get_ticks_usec() - t1) / 1000.0 / 10.0
	print("  BENCH RGB buffer avg = %.3f ms" % rgb_ms)
	check(avg_ms < 33.0, "CA 틱 평균이 1프레임(33ms) 미만", "avg=%.2f ms" % avg_ms)


func _fall_frames(rw, level: int) -> Dictionary:
	rw.set_medium(level)
	rw.preset_feather_iron()
	var bodies: Array = rw.get_bodies()
	var feather = bodies[0]
	var iron = bodies[1]
	var f_frame := -1
	var i_frame := -1
	for f in range(1, 600):
		await physics_frame
		if not is_instance_valid(feather) or not is_instance_valid(iron):
			break
		if f_frame < 0 and feather.position.y >= 98.0:
			f_frame = f
		if i_frame < 0 and iron.position.y >= 98.0:
			i_frame = f
		if f_frame > 0 and i_frame > 0:
			break
	return {"feather": f_frame, "iron": i_frame}


func _test_rigid_physics() -> void:
	print("[10] rigid world physics (headless)")
	var host := Node2D.new()
	root.add_child(host)
	var rw = RigidWorldScript.new()
	host.add_child(rw)
	await physics_frame
	check(rw.get_static_rects().size() >= 1, "영구 바닥 생성")

	# 진공: 깃털과 쇠공이 거의 동시에 착지
	var vac: Dictionary = await _fall_frames(rw, Medium.Level.VACUUM)
	check(vac.feather > 0 and vac.iron > 0, "진공에서 둘 다 착지", str(vac))
	check(absf(float(vac.feather - vac.iron)) <= 2.0, "진공에서는 거의 동시에 떨어짐", "feather=%d iron=%d" % [vac.feather, vac.iron])

	# 짙은 공기: 쇠공이 훨씬 먼저 착지
	var thick: Dictionary = await _fall_frames(rw, Medium.Level.THICK)
	check(thick.feather > 0 and thick.iron > 0, "짙은 공기에서 둘 다 착지", str(thick))
	check(thick.iron + 20 < thick.feather, "짙은 공기에서는 쇠공이 먼저 착지", "feather=%d iron=%d" % [thick.feather, thick.iron])

	# 보통 공기에서도 깃털이 느리다
	var norm: Dictionary = await _fall_frames(rw, Medium.Level.NORMAL)
	check(norm.iron + 3 < norm.feather, "보통 공기에서도 쇠공이 더 빠름", "feather=%d iron=%d" % [norm.feather, norm.iron])

	# 매질별 감쇠 값이 몸체에 적용되는지
	rw.set_medium(Medium.Level.VACUUM)
	var bodies: Array = rw.get_bodies()
	var bb = bodies[0]
	check(bb.linear_damp == 0.0 and bb.angular_damp == 0.0, "진공에서 감쇠 0 적용")
	rw.set_medium(Medium.Level.THICK)
	var feather_b = bodies[0]
	var iron_b = bodies[1]
	check(_near(feather_b.linear_damp, Medium.LINEAR_DAMP[3] * 8.0, 1e-4), "깃털 저항 계수 8배", str(feather_b.linear_damp))
	check(_near(iron_b.linear_damp, Medium.LINEAR_DAMP[3] * 0.05, 1e-4), "쇠공 저항 계수 0.05배", str(iron_b.linear_damp))
	check(feather_b.linear_damp > iron_b.linear_damp * 50.0, "깃털이 쇠공보다 공기 저항 훨씬 큼")

	# 진공 낙하 중 에너지 보존(근사)과 계기판 데이터
	rw.set_medium(Medium.Level.VACUUM)
	rw.clear_all()
	var ball = rw.spawn_ball(Vector2(80, 20), "ball")
	await physics_frame
	var d0: Dictionary = rw.get_energy(ball)
	check(d0.has("ep_j") and d0.label == "공", "계기판 데이터에 위치E·이름 포함")
	check(d0.ep_j > 0.0 and d0.ek_j < d0.ep_j * 0.05, "출발 직후: 위치E가 대부분이고 운동E는 아주 작음", str(d0))
	for i in range(15):
		await physics_frame
	var d1: Dictionary = rw.get_energy(ball)
	check(d1.speed_mps > 1.0, "낙하 중 속도 증가", "v=%.2f m/s" % d1.speed_mps)
	check(d1.ep_j < d0.ep_j, "높이 감소로 위치E 감소", "ep %.4f → %.4f" % [d0.ep_j, d1.ep_j])
	check(d1.ek_j > 0.5 * d0.ep_j * 0.5, "운동E 증가", "ek=%.4f" % d1.ek_j)
	var ratio: float = d1.total_j / d0.total_j
	check(ratio > 0.80 and ratio < 1.25, "진공 낙하 중 합계 에너지 대체로 유지", "ratio=%.3f (%.4f → %.4f)" % [ratio, d0.total_j, d1.total_j])
	print("  energy check: initial=%.4f J (ep=%.4f) → after 15f total=%.4f J (ep=%.4f ek=%.4f) ratio=%.3f" % [d0.total_j, d0.ep_j, d1.total_j, d1.ep_j, d1.ek_j, ratio])

	# 겹침 방지·바디 집기 판정
	rw.clear_all()
	rw.set_medium(Medium.Level.NORMAL)
	var box = rw.spawn_box(Vector2(40, 50))
	await physics_frame
	check(rw.body_at(Vector2(40, 50)) == box, "상자 탭 판정")
	check(rw.body_at(Vector2(90, 50)) == null, "빈 곳 탭은 null")
	check(not rw.can_place(Vector2(41, 50), 6.0), "겹치는 자리에는 놓기 거부")
	check(rw.can_place(Vector2(70, 50), 6.0), "빈 자리에는 놓기 허용")
	check(box.mass > 0.0 and box.inertia > 0.0, "상자 질량·관성 설정")

	host.queue_free()
	await process_frame


func _test_main_scene_smoke() -> void:
	print("[11] main scene smoke test (headless)")
	var packed: PackedScene = load("res://main.tscn")
	check(packed != null, "main.tscn 로드")
	if packed == null:
		return
	var main = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	check(main.grid != null and main.rigid != null, "모델 생성")
	check(main._canvas != null and main._energy_panel != null and main._hud_label != null, "UI 구성 요소 생성")
	check(main._hud_label.text.contains("FPS") and main._hud_label.text.contains("입자"), "HUD 텍스트", main._hud_label.text)

	# 원소 칠하기 (기본 도구: 모래)
	main._on_pointer_pressed(Vector2(80, 20))
	main._on_pointer_dragged(Vector2(80, 30), Vector2(0, 10))
	main._on_pointer_released(Vector2(80, 30))
	check(main.grid.active_count > 0, "캔버스 입력으로 모래 칠해짐", "active=%d" % main.grid.active_count)
	await process_frame
	check(main.ca_texture != null, "ImageTexture 유지")

	# 기계 탭 → 상자·공·바닥·집기
	main._on_tab_pressed("machines")
	check(main._tool_ids_by_tab["machines"].has("pick"), "기계 탭 도구 목록")
	main._select_tool("box")
	main._on_pointer_pressed(Vector2(40, 30))
	main._on_pointer_released(Vector2(40, 30))
	check(main.rigid.get_dynamic_count() == 1, "상자 배치")
	main._select_tool("ball")
	main._on_pointer_pressed(Vector2(100, 30))
	main._on_pointer_released(Vector2(100, 30))
	check(main.rigid.get_dynamic_count() == 2, "공 배치")
	main._select_tool("floor")
	main._on_pointer_pressed(Vector2(60, 90))
	main._on_pointer_dragged(Vector2(120, 90), Vector2(60, 0))
	main._on_pointer_released(Vector2(120, 90))
	check(main.rigid.get_static_rects().size() >= 2, "바닥(플랫폼) 생성")

	# 집기: 상자 선택 → 계기판 표시
	main._select_tool("pick")
	main._on_pointer_pressed(Vector2(40, 30))
	await process_frame
	check(main._selected_body != null and main._energy_panel.visible, "집기로 물체 선택 → 계기판 표시")
	main._on_pointer_dragged(Vector2(60, 40), Vector2(20, 10))
	check(main._selected_body != null and main._selected_body.position.distance_to(Vector2(60, 40)) < 1.0, "집기 드래그로 물체 이동")
	main._on_pointer_released(Vector2(60, 40))
	check(main._drag_body == null, "놓으면 드래그 종료")

	# 프리셋 + 매질 토글
	main._on_preset_pressed()
	check(main.rigid.get_dynamic_count() == 2, "깃털 vs 쇠공 프리셋이 물체 2개 배치")
	check(main._selected_body == null and not main._energy_panel.visible, "프리셋 시 선택 해제")
	main._on_medium_pressed(Medium.Level.VACUUM)
	check(main._medium_level == 0 and main._medium_buttons[0].button_pressed, "매질 진공 토글")
	check(main.rigid.get_bodies()[0].linear_damp == 0.0, "진공 감쇠 적용")

	# 일시정지/재생/한 틱
	main._on_pause_pressed()
	check(main.paused and main._pause_button.text == "재생", "일시정지")
	main._on_step_pressed()
	main._on_pause_pressed()
	check(not main.paused and main._pause_button.text == "일시정지", "재생 복귀")

	# 기계 탭 → 원소 탭 복귀
	main._on_tab_pressed("elements")
	check(main._tool_buttons.has("mat_sand"), "원소 탭 도구 버튼 생성")
	await process_frame
	var hud_text: String = main._hud_label.text
	check(hud_text.contains("매질 진공"), "HUD에 매질 표시", hud_text)
	print("  HUD sample: ", hud_text)

	main.queue_free()
	await process_frame
	await process_frame
