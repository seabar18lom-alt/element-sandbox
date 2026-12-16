extends SceneTree
## 헤드리스 자동 검증 (alpha.5): `godot --headless --path . -s res://tests/test_runner.gd`
## 통과/실패를 출력하고, 실패가 있으면 종료 코드 1.

const Materials = preload("res://scripts/sim/materials.gd")
const CAGrid = preload("res://scripts/sim/ca_grid.gd")
const Medium = preload("res://scripts/sim/medium.gd")
const EnergyCalc = preload("res://scripts/sim/energy_calc.gd")
const RigidWorld = preload("res://scripts/sim/rigid_world.gd")
const MachineWorld = preload("res://scripts/sim/machine_world.gd")
const SaveSystem = preload("res://scripts/sim/save_system.gd")

var passed := 0
var failed := 0
var _fail_lines: Array[String] = []
var _bench := {}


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
	print("=== Sandbox Lab alpha.5 headless tests ===")
	_test_materials()
	_test_palette()
	_test_grid_basics()
	_test_sand_and_water()
	_test_fire_and_smoke()
	_test_vacuum_rules()
	_test_heat_conduction()
	_test_phase_changes()
	_test_liquids()
	_test_acid_and_gunpowder()
	_test_counters()
	_test_medium_and_energy()
	_test_benchmark()
	await _test_rigid_materials()
	await _test_particles_on_bodies()
	await _test_buoyancy()
	await _test_body_reactions()
	await _test_main_ui()
	_test_steam_physics()
	await _test_presets()
	await _test_distillation_screen()
	_test_machines_kinematics()
	_test_electromagnet()
	await _test_machines_interaction()
	await _test_crane_preset()
	await _test_save_load_slots()
	await _test_machine_ui()
	await _test_layout()
	await _test_clear_all()
	await _test_screen_modes()
	await _test_gravity_draw()
	await _test_shape_buoyancy()
	await _test_drawers_and_touch()
	await _test_boat_preset()
	await _test_hand_drawn_boats()
	await _test_sand_erosion()
	await _test_perf_guards()
	await _test_real_grid_flooding()
	await _test_gravity_draw_residue()
	print("=== RESULT: %d passed, %d failed ===" % [passed, failed])
	if failed > 0:
		for l in _fail_lines:
			print("  FAILED: ", l)
	quit(1 if failed > 0 else 0)


# ---------------------------------------------------------------- 1 물질 정의

func _test_materials() -> void:
	print("[1] materials")
	check(Materials.COUNT == 19, "물질 19종 정의", "COUNT=%d" % Materials.COUNT)
	check(Materials.NAMES.size() == Materials.COUNT, "이름 배열 길이")
	check(Materials.COLORS.size() == Materials.COUNT, "색 배열 길이")
	check(Materials.KIND.size() == Materials.COUNT, "종류 배열 길이")
	check(Materials.CONDUCT.size() == Materials.COUNT, "열전도 배열 길이")
	check(Materials.HEAT_CAP.size() == Materials.COUNT, "비열 배열 길이")
	check(Materials.THERMAL_RATE.size() == Materials.COUNT, "열 섞임 배열 길이")
	check(Materials.DENSITY.size() == Materials.COUNT, "밀도 배열 길이")
	check(Materials.SOURCE_TEMP.size() == Materials.COUNT, "열원 배열 길이")
	check(Materials.NAMES[Materials.COPPER] == "구리" and Materials.NAMES[Materials.HEATER] == "히터", "신규 물질 이름")
	check(Materials.is_powder(Materials.SAND) and Materials.is_powder(Materials.GUNPOWDER), "가루 분류")
	check(Materials.is_liquid(Materials.WATER) and Materials.is_liquid(Materials.LAVA) and Materials.is_liquid(Materials.ACID) and Materials.is_liquid(Materials.OIL), "액체 분류")
	check(Materials.is_gas(Materials.FIRE) and Materials.is_gas(Materials.STEAM), "기체 분류")
	check(Materials.is_static(Materials.COPPER) and Materials.is_static(Materials.ICE) and Materials.is_static(Materials.HEATER), "고체 분류")
	# 열전도 순서: 구리 > 알루미늄 > 철 > 유리 > 나무
	check(Materials.CONDUCT[Materials.COPPER] > Materials.CONDUCT[Materials.ALUMINUM], "열전도 구리 > 알루미늄")
	check(Materials.CONDUCT[Materials.ALUMINUM] > Materials.CONDUCT[Materials.IRON], "열전도 알루미늄 > 철")
	check(Materials.CONDUCT[Materials.IRON] > Materials.CONDUCT[Materials.GLASS], "열전도 철 > 유리")
	check(Materials.CONDUCT[Materials.GLASS] > Materials.CONDUCT[Materials.WOOD], "열전도 유리 > 나무")
	# 밀도 순서: 철 > 물 > 기름
	check(Materials.DENSITY[Materials.IRON] > Materials.DENSITY[Materials.WATER], "철이 물보다 무겁다")
	check(Materials.DENSITY[Materials.OIL] < Materials.DENSITY[Materials.WATER], "기름이 물보다 가볍다")
	check(Materials.SOURCE_TEMP[Materials.LAVA] > Materials.SOURCE_TEMP[Materials.HEATER], "용암이 히터보다 뜨겁다")
	check(Materials.is_flammable(Materials.WOOD) and Materials.is_flammable(Materials.OIL) and Materials.is_flammable(Materials.GUNPOWDER), "가연물 표시")
	check(not Materials.is_flammable(Materials.STONE), "돌은 불이 붙지 않음")


func _test_palette() -> void:
	print("[2] palette")
	var elements := Materials.palette_list("element")
	var metals := Materials.palette_list("metal")
	check(elements.size() >= 10, "원소 탭 물질 10종 이상", str(elements.size()))
	check(metals.size() >= 5, "금속·고체 탭 물질 5종 이상", str(metals.size()))
	check(elements.has(Materials.SAND) and elements.has(Materials.WATER) and elements.has(Materials.LAVA) and elements.has(Materials.ACID), "원소 탭에 모래·물·용암·산성액")
	check(metals.has(Materials.COPPER) and metals.has(Materials.IRON) and metals.has(Materials.ALUMINUM) and metals.has(Materials.GLASS) and metals.has(Materials.ICE), "금속 탭에 구리·철·알루미늄·유리·얼음")
	var total := elements.size() + metals.size()
	check(total == Materials.COUNT - 1, "팔레트가 빈칸을 뺀 모든 물질을 담음", "%d vs %d" % [total, Materials.COUNT - 1])


# ---------------------------------------------------------------- 3 격자 기본

func _test_grid_basics() -> void:
	print("[3] grid basics")
	var g := CAGrid.new()
	check(g.active_count == 0, "초기 격자 비어 있음")
	var changed := g.paint_circle(Vector2(10.0, 10.0), Materials.SAND, 0.5)
	check(changed == 1, "반지름 0.5 붓 → 1칸", "changed=%d" % changed)
	check(g.get_cell(10, 10) == Materials.SAND, "모래 칸 확인")
	g.set_cell(-5, 0, Materials.WATER)
	g.set_cell(999, 999, Materials.WATER)
	check(g.active_count == 1, "격자 밖 좌표는 무시")
	check(g.get_temp(0, 0) == 20.0, "빈칸 온도는 주변(20°C)")
	g.set_cell(20, 20, Materials.HEATER)
	check(_near(g.get_temp(20, 20), 320.0, 0.01), "히터를 칠하면 바로 320°C")
	g.set_cell(30, 30, Materials.LAVA)
	check(_near(g.get_temp(30, 30), 1200.0, 0.01), "용암을 칠하면 바로 1200°C")
	var erased := g.erase_circle(Vector2(20, 20), 2.0)
	check(erased >= 1 and g.get_cell(20, 20) == Materials.EMPTY, "지우개로 열원도 지운다", "erased=%d" % erased)
	var rgb := g.update_rgb()
	check(rgb.size() == 160 * 120 * 3, "RGB 버퍼 크기")
	g.clear()
	check(g.active_count == 0 and g.get_cell(10, 10) == Materials.EMPTY, "clear 후 빈 격자")


# ---------------------------------------------------------------- 4 모래·물

func _test_sand_and_water() -> void:
	print("[4] sand & water")
	var g := CAGrid.new()
	g.set_cell(80, 10, Materials.SAND)
	for i in range(5):
		g.tick()
	check(g.get_cell(80, 15) == Materials.SAND, "모래가 5틱에 5칸 아래로")
	check(g.active_count == 1, "모래 수 보존")

	var g2 := CAGrid.new()
	for x in range(60, 101):
		g2.set_cell(x, 60, Materials.STONE)
	g2.set_cell(80, 59, Materials.WATER)
	var spread := false
	for i in range(4):
		g2.tick()
		for x in range(60, 101):
			if g2.get_cell(x, 59) == Materials.WATER and x != 80:
				spread = true
	check(spread, "물이 아래가 막히면 옆으로 퍼짐")
	check(g2.liquid_count == 1, "물 수 보존")

	var g3 := CAGrid.new()
	for x in range(60, 100):
		g3.set_cell(x, 100, Materials.STONE)
	g3.set_cell(80, 90, Materials.SAND)
	for i in range(20):
		g3.tick()
	check(g3.get_cell(80, 99) == Materials.SAND, "돌 위에 모래가 쌓임", "cell=%d" % g3.get_cell(80, 99))


# ---------------------------------------------------------------- 5 불·연기

func _test_fire_and_smoke() -> void:
	print("[5] fire & smoke")
	var g := CAGrid.new()
	g.set_cell(80, 80, Materials.FIRE, 3)
	for i in range(4):
		g.tick()
	var smoke := 0
	var ash := 0
	var fire := 0
	for i in range(CAGrid.N):
		match g.cells[i]:
			Materials.SMOKE:
				smoke += 1
			Materials.ASH:
				ash += 1
			Materials.FIRE:
				fire += 1
	check(fire == 0 and (smoke + ash) == 1, "수명이 다한 불은 연기나 재 1칸", "fire=%d smoke=%d ash=%d" % [fire, smoke, ash])

	var g2 := CAGrid.new()
	g2.reset_rng(12345)
	for y in range(75, 86):
		for x in range(45, 56):
			g2.set_cell(x, y, Materials.WOOD)
	g2.set_cell(50, 85, Materials.FIRE, 45)
	g2.set_cell(50, 84, Materials.FIRE, 45)
	var wood_before := g2.static_count
	var burned := false
	for i in range(300):
		g2.tick()
		if g2.cells[g2.idx(50, 83)] != Materials.WOOD:
			burned = true
			break
	check(burned, "공기 중에서는 불이 나무로 옮겨붙음")
	check(g2.static_count < wood_before, "나무 칸이 줄어듦(연소)")

	var g3 := CAGrid.new()
	g3.reset_rng(777)
	g3.set_cell(80, 100, Materials.SMOKE, 200)
	for i in range(12):
		g3.tick()
	var smoke_y := -1
	for i in range(CAGrid.N):
		if g3.cells[i] == Materials.SMOKE:
			smoke_y = i / 160
	check(smoke_y >= 0 and smoke_y < 100, "연기가 위로 떠오름", "y=%d" % smoke_y)
	for i in range(260):
		g3.tick()
	check(g3.gas_count == 0, "수명이 다한 연기는 사라짐")


# ---------------------------------------------------------------- 6 진공

func _test_vacuum_rules() -> void:
	print("[6] vacuum rules")
	var g := CAGrid.new()
	g.set_vacuum(true)
	g.set_cell(80, 80, Materials.FIRE, 60)
	g.tick()
	check(g.fire_count == 0, "진공에서는 불이 바로 꺼짐", "fire=%d" % g.fire_count)
	check(g.get_cell(80, 80) != Materials.FIRE, "불 칸이 불이 아님")

	# 진공에서는 나무에 불이 옮지 않는다
	var g2 := CAGrid.new()
	g2.set_vacuum(true)
	for y in range(70, 80):
		for x in range(70, 90):
			g2.set_cell(x, y, Materials.WOOD)
	var wood0 := g2.static_count
	for i in range(120):
		g2.set_cell(80, 69, Materials.FIRE, 60)
		g2.tick()
	check(g2.static_count == wood0, "진공에서는 나무가 타지 않음", "%d vs %d" % [g2.static_count, wood0])

	# 진공에서는 바람 브러시가 작동하지 않는다
	var g3 := CAGrid.new()
	g3.set_vacuum(true)
	g3.set_cell(50, 50, Materials.SMOKE, 300)
	var moved := g3.apply_wind_brush(Vector2(50, 50), 12.0, Vector2(1, 0), 2.0)
	check(moved == 0 and g3.wind == Vector2.ZERO, "진공에서는 바람이 불지 않음", "moved=%d" % moved)

	# 같은 바람 브러시가 공기 중에서는 작동
	var g4 := CAGrid.new()
	g4.set_cell(50, 50, Materials.SMOKE, 300)
	var moved2 := g4.apply_wind_brush(Vector2(50, 50), 12.0, Vector2(1, 0), 2.0)
	check(moved2 == 1, "공기 중에서는 바람이 연기를 밀어냄", "moved=%d" % moved2)

	# 진공에서도 고체 열전도는 작동
	var g5 := CAGrid.new()
	g5.set_vacuum(true)
	for y in range(50, 60):
		for x in range(70, 90):
			g5.set_cell(x, y, Materials.COPPER)
	for x in range(70, 90):
		g5.set_cell(x, 60, Materials.HEATER)
	for i in range(10):
		g5.tick()
	check(g5.get_temp(80, 59) > 100.0, "진공에서도 구리 열전도가 작동", "%.0f°C" % g5.get_temp(80, 59))


# ---------------------------------------------------------------- 7 열전도

func _test_heat_conduction() -> void:
	print("[7] heat conduction")
	var temps := {}
	for mat in [Materials.COPPER, Materials.ALUMINUM, Materials.IRON, Materials.GLASS, Materials.WOOD]:
		var g := CAGrid.new()
		for y in range(40, 60):
			for x in range(70, 90):
				g.set_cell(x, y, mat)
		for x in range(70, 90):
			g.set_cell(x, 60, Materials.HEATER)
		for i in range(30):
			g.tick()
		temps[mat] = g.get_temp(80, 58)
	check(temps[Materials.COPPER] > temps[Materials.WOOD] * 1.5, "구리가 나무보다 열을 잘 옮김", "구리 %.0f / 나무 %.0f" % [temps[Materials.COPPER], temps[Materials.WOOD]])
	check(temps[Materials.COPPER] > temps[Materials.GLASS], "구리가 유리보다 열을 잘 옮김", "구리 %.0f / 유리 %.0f" % [temps[Materials.COPPER], temps[Materials.GLASS]])
	check(temps[Materials.ALUMINUM] > temps[Materials.WOOD], "알루미늄이 나무보다 열을 잘 옮김")
	check(temps[Materials.IRON] > temps[Materials.WOOD], "철이 나무보다 열을 잘 옮김")
	check(temps[Materials.WOOD] < 40.0, "나무는 단열에 가까움", "%.0f°C" % temps[Materials.WOOD])

	# 열원 자체는 식지 않는다
	var g2 := CAGrid.new()
	g2.set_cell(50, 50, Materials.HEATER)
	for i in range(300):
		g2.tick()
	check(_near(g2.get_temp(50, 50), 320.0, 1.0), "히터는 계속 320°C 유지", "%.1f" % g2.get_temp(50, 50))

	# 불은 뜨겁고 주변을 데운다
	var g3 := CAGrid.new()
	for x in range(60, 80):
		g3.set_cell(x, 80, Materials.COPPER)
	for i in range(20):
		g3.set_cell(70, 79, Materials.FIRE, 60)
		g3.tick()
	check(g3.get_temp(70, 80) > 100.0, "불이 닿은 구리가 뜨거워짐", "%.0f°C" % g3.get_temp(70, 80))


# ---------------------------------------------------------------- 8 상변화

func _test_phase_changes() -> void:
	print("[8] phase changes")
	# 물 100°C → 증기
	var g := CAGrid.new()
	g.reset_rng(5)
	for x in range(40, 60):
		g.set_cell(x, 50, Materials.WATER)
	for x in range(40, 60):
		g.set_cell(x, 51, Materials.HEATER)
	var steam_seen := 0
	for i in range(120):
		g.tick()
		steam_seen = maxi(steam_seen, _count(g, Materials.STEAM))
	check(steam_seen > 0, "물이 100°C에 도달하면 증기가 생김", "steam=%d" % steam_seen)
	check(_count(g, Materials.WATER) < 20, "끓으면서 물이 줄어듦", "water=%d" % _count(g, Materials.WATER))

	# 증기는 위로 오르고 식으면 물로 돌아온다
	var g2 := CAGrid.new()
	g2.reset_rng(11)
	g2.set_cell(80, 110, Materials.STEAM, 400)
	var rose := false
	for i in range(20):
		g2.tick()
		# 대각선으로 비껴 오를 수 있으므로 증기 칸을 찾아 높이만 본다
		for j in range(CAGrid.N):
			if g2.cells[j] == Materials.STEAM and j / CAGrid.WIDTH < 100:
				rose = true
	check(rose, "증기가 위로 상승")
	for i in range(400):
		g2.tick()
	check(_count(g2, Materials.STEAM) == 0 and _count(g2, Materials.WATER) >= 1, "식은 증기는 물로 응결", "steam=%d water=%d" % [_count(g2, Materials.STEAM), _count(g2, Materials.WATER)])

	# 얼음은 열을 받으면 물이 된다
	var g3 := CAGrid.new()
	g3.set_cell(50, 50, Materials.ICE)
	check(_near(g3.get_temp(50, 50), -6.0, 0.01), "얼음은 차갑게 칠해짐")
	for i in range(6):
		g3.tick()
	check(_count(g3, Materials.ICE) == 1, "상온에서는 얼음이 바로 녹지 않음")
	g3.set_cell(50, 51, Materials.HEATER)
	for i in range(40):
		g3.tick()
	check(_count(g3, Materials.WATER) >= 1 and _count(g3, Materials.ICE) == 0, "뜨거운 열원에 닿은 얼음이 물이 됨")


func _count_region(g, m: int, x0: int, x1: int, y0: int, y1: int) -> int:
	var n := 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if g.get_cell(x, y) == m:
				n += 1
	return n


func _count(g, m: int) -> int:
	var n := 0
	var cs: PackedByteArray = g.cells
	for i in range(cs.size()):
		if cs[i] == m:
			n += 1
	return n


# ---------------------------------------------------------------- 9 액체

func _test_liquids() -> void:
	print("[9] liquids")
	# 기름은 물 위에 뜬다
	var g := CAGrid.new()
	for y in range(100, 110):
		for x in range(60, 80):
			g.set_cell(x, y, Materials.WATER)
	for x in range(60, 80):
		g.set_cell(x, 99, Materials.OIL)
	for i in range(30):
		g.tick()
	var oil_y := -1
	var water_top := 999
	for y in range(90, 112):
		if g.get_cell(70, y) == Materials.OIL and oil_y < 0:
			oil_y = y
		if g.get_cell(70, y) == Materials.WATER:
			water_top = mini(water_top, y)
	check(oil_y > 0 and water_top < 999 and oil_y < water_top, "기름이 물 위에 뜸", "oil_y=%d water_top=%d" % [oil_y, water_top])

	# 용암 + 물 → 돌 + 증기
	var g2 := CAGrid.new()
	g2.set_cell(50, 50, Materials.LAVA)
	g2.set_cell(50, 49, Materials.WATER)
	for i in range(3):
		g2.tick()
	check(_count(g2, Materials.STONE) >= 1, "용암과 물이 만나면 돌이 생김", "stone=%d" % _count(g2, Materials.STONE))
	check(_count(g2, Materials.STEAM) >= 1, "용암과 물이 만나면 증기가 생김", "steam=%d" % _count(g2, Materials.STEAM))
	check(_count(g2, Materials.LAVA) == 0, "만난 용암은 돌로 바뀜")

	# 물이 불을 끄면 증기가 된다
	var g3 := CAGrid.new()
	g3.set_cell(50, 60, Materials.WATER)
	g3.set_cell(51, 60, Materials.FIRE, 500)
	g3.tick()
	check(g3.fire_count == 0, "물이 닿은 불이 꺼짐", "fire=%d" % g3.fire_count)
	check(_count(g3, Materials.STEAM) + _count(g3, Materials.WATER) >= 1, "불을 끈 뒤 물이나 증기가 남음")

	# 산성액은 나무를 부식시킨다
	var g4 := CAGrid.new()
	g4.reset_rng(31)
	for y in range(50, 55):
		for x in range(50, 55):
			g4.set_cell(x, y, Materials.WOOD)
	for x in range(50, 55):
		g4.set_cell(x, 49, Materials.ACID)
	var wood0 := g4.static_count
	for i in range(300):
		g4.tick()
	check(g4.static_count < wood0, "산성액이 나무를 부식시킴", "%d → %d" % [wood0, g4.static_count])


# ---------------------------------------------------------------- 10 산성·화약

func _test_acid_and_gunpowder() -> void:
	print("[10] acid & gunpowder")
	# 화약은 불에 폭발한다
	var g := CAGrid.new()
	g.reset_rng(9)
	for x in range(55, 76):
		g.set_cell(x, 90, Materials.STONE)
	for y in range(85, 90):
		for x in range(60, 70):
			g.set_cell(x, y, Materials.GUNPOWDER)
	var powder0 := _count(g, Materials.GUNPOWDER)
	var fire_peak := 0
	for i in range(30):
		g.set_cell(65, 84, Materials.FIRE, 60)
		g.tick()
		fire_peak = maxi(fire_peak, _count(g, Materials.FIRE))
	check(fire_peak > 2, "화약이 불에 닿으면 폭발해 불이 번짐", "fire peak=%d" % fire_peak)
	check(_count(g, Materials.GUNPOWDER) < powder0, "폭발로 화약이 줄어듦", "%d → %d" % [powder0, _count(g, Materials.GUNPOWDER)])

	# 화약은 뜨거운 금속 위에서도 터진다
	var g2 := CAGrid.new()
	g2.reset_rng(3)
	for x in range(60, 70):
		g2.set_cell(x, 80, Materials.HEATER)
	for x in range(60, 70):
		g2.set_cell(x, 79, Materials.GUNPOWDER)
	var fire2 := 0
	for i in range(40):
		g2.tick()
		fire2 = maxi(fire2, _count(g2, Materials.FIRE))
	check(fire2 > 0, "뜨거운 열원 위의 화약도 폭발", "fire=%d" % fire2)


# ---------------------------------------------------------------- 11 카운터

func _test_counters() -> void:
	print("[11] counters")
	var g := CAGrid.new()
	g.reset_rng(99)
	g.paint_circle(Vector2(40, 30), Materials.SAND, 8.0)
	g.paint_circle(Vector2(80, 20), Materials.WATER, 8.0)
	g.paint_circle(Vector2(110, 40), Materials.COPPER, 5.0)
	g.paint_circle(Vector2(112, 46), Materials.FIRE, 3.0)
	g.paint_circle(Vector2(30, 60), Materials.SMOKE, 5.0)
	g.paint_circle(Vector2(50, 60), Materials.OIL, 3.0)
	g.paint_circle(Vector2(70, 60), Materials.LAVA, 3.0)
	for i in range(120):
		g.tick()
	var act := 0
	var powder := 0
	var liquid := 0
	var gas := 0
	var static_c := 0
	for i in range(CAGrid.N):
		var m := g.cells[i]
		if m == Materials.EMPTY:
			continue
		act += 1
		match Materials.KIND[m]:
			Materials.KIND_POWDER:
				powder += 1
			Materials.KIND_LIQUID:
				liquid += 1
			Materials.KIND_GAS:
				gas += 1
			_:
				static_c += 1
	check(act == g.active_count, "active_count 일치", "%d vs %d" % [act, g.active_count])
	check(powder == g.powder_count, "powder_count 일치", "%d vs %d" % [powder, g.powder_count])
	check(liquid == g.liquid_count, "liquid_count 일치", "%d vs %d" % [liquid, g.liquid_count])
	check(gas == g.gas_count, "gas_count 일치", "%d vs %d" % [gas, g.gas_count])
	check(static_c == g.static_count, "static_count 일치", "%d vs %d" % [static_c, g.static_count])


# ---------------------------------------------------------------- 12 매질·에너지

func _test_medium_and_energy() -> void:
	print("[12] medium & energy")
	check(Medium.NAMES.size() == 4, "매질 4단계")
	check(Medium.LINEAR_DAMP[0] == 0.0, "진공은 감쇠 0")
	check(Medium.LINEAR_DAMP[0] < Medium.LINEAR_DAMP[3], "짙은 공기가 진공보다 감쇠 큼")
	var d := EnergyCalc.compute(0.5, 100.0, 100.0, 200.0, 2.0)
	check(_near(d.height_m, 1.0, 1e-9), "높이 100칸 = 1 m")
	check(_near(d.ep_j, 4.9, 1e-6), "위치E = 4.9 J", str(d.ep_j))
	check(_near(d.total_j, 5.92, 1e-6), "합계 = 5.92 J", str(d.total_j))


# ---------------------------------------------------------------- 13 벤치마크

func _test_benchmark() -> void:
	print("[13] CA benchmark")
	var g := CAGrid.new()
	g.reset_rng(1)
	for y in range(60, 115):
		for x in range(160):
			var r := (x * 7 + y * 13) % 10
			if y > 100 and x > 30 and x < 130:
				g.set_cell(x, y, Materials.SAND)
			elif r < 4:
				g.set_cell(x, y, Materials.WATER)
			elif r < 7:
				g.set_cell(x, y, Materials.SAND)
	for y in range(10, 40):
		for x in range(0, 160, 3):
			g.set_cell(x, y, Materials.STEAM, 200)
	for x in range(0, 160, 10):
		for y in range(40, 60):
			g.set_cell(x, y, Materials.COPPER)
	for x in range(0, 160, 17):
		g.set_cell(x, 59, Materials.HEATER)
	print("  active=", g.active_count, " powder=", g.powder_count, " liquid=", g.liquid_count, " gas=", g.gas_count)
	for i in range(5):
		g.tick()
	var t0 := Time.get_ticks_usec()
	for i in range(30):
		g.tick()
	var stress_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 30.0
	var t1 := Time.get_ticks_usec()
	for i in range(10):
		g.update_rgb()
	var rgb_ms := float(Time.get_ticks_usec() - t1) / 1000.0 / 10.0
	print("  BENCH stress CA tick avg = %.3f ms (active %d)" % [stress_ms, g.active_count])
	print("  BENCH RGB buffer avg = %.3f ms" % rgb_ms)
	_bench["stress_ms"] = stress_ms
	_bench["rgb_ms"] = rgb_ms

	# 보통 사용(입자 수백 개)
	var g2 := CAGrid.new()
	g2.reset_rng(2)
	g2.paint_circle(Vector2(40, 30), Materials.SAND, 8.0)
	g2.paint_circle(Vector2(80, 20), Materials.WATER, 8.0)
	g2.paint_circle(Vector2(110, 40), Materials.COPPER, 5.0)
	g2.paint_circle(Vector2(112, 46), Materials.FIRE, 3.0)
	for i in range(5):
		g2.tick()
	var t2 := Time.get_ticks_usec()
	for i in range(30):
		g2.tick()
	var normal_ms := float(Time.get_ticks_usec() - t2) / 1000.0 / 30.0
	print("  BENCH normal CA tick avg = %.3f ms (active %d)" % [normal_ms, g2.active_count])
	_bench["normal_ms"] = normal_ms
	check(normal_ms < 8.0, "보통 사용 틱 시간 8ms 미만", "%.2f ms" % normal_ms)
	check(stress_ms < 33.0, "스트레스 틱 시간 1프레임(33ms) 미만", "%.2f ms" % stress_ms)


# ---------------------------------------------------------------- 14 강체 재질

func _test_rigid_materials() -> void:
	print("[14] rigid materials")
	var host := Node2D.new()
	root.add_child(host)
	var rw = RigidWorld.new()
	host.add_child(rw)
	await physics_frame
	check(rw.get_static_rects().size() >= 1, "영구 바닥 생성")
	check(rw.MAT_NAMES.size() == 7, "강체 재질 7종")
	var wood := rw.spawn_box(Vector2(30, 50), Vector2(12, 8), RigidWorld.WOOD)
	var iron := rw.spawn_box(Vector2(60, 50), Vector2(12, 8), RigidWorld.IRON)
	var alu := rw.spawn_box(Vector2(90, 50), Vector2(12, 8), RigidWorld.ALUMINUM)
	await physics_frame
	check(iron.mass > alu.mass and alu.mass > wood.mass, "질량: 철 > 알루미늄 > 나무", "%.3f/%.3f/%.3f" % [iron.mass, alu.mass, wood.mass])
	var info_w: Dictionary = wood.get_meta("info")
	check(info_w.material == RigidWorld.WOOD, "상자 재질 정보 저장")
	check(rw.get_energy(wood).has("material_name"), "계기판에 재질 이름 포함")

	rw.set_body_material(wood, RigidWorld.COPPER)
	await physics_frame
	var info2: Dictionary = wood.get_meta("info")
	check(info2.material == RigidWorld.COPPER, "재질 변경 반영")
	check(wood.mass > iron.mass, "구리로 바꾸면 질량이 철보다 커짐", "%.3f" % wood.mass)

	# 바닥 전체 재질 변경: 콜라이더 유지 → 위 물체가 떨어지지 않음
	rw.clear_all()
	var box = rw.spawn_box(Vector2(80, 111), Vector2(12, 8), RigidWorld.WOOD)
	await physics_frame
	for i in range(5):
		await physics_frame
	var y_before: float = box.position.y
	var n := rw.set_floor_material(RigidWorld.ALUMINUM)
	check(n >= 1, "바닥 재질 변경 개수", str(n))
	for i in range(30):
		await physics_frame
	check(absf(box.position.y - y_before) < 2.0, "바닥 재질을 바꿔도 위 물체가 빠지지 않음", "%.1f → %.1f" % [y_before, box.position.y])
	check(rw.get_static_rects().size() >= 1, "바닥 콜라이더 유지")

	# 집기 드래그 중 물체가 사라지면 안전하게 풀린다 (본체 레벨 동작은 아래 UI 테스트)
	host.queue_free()
	await process_frame


# ---------------------------------------------------------------- 15 입자 ↔ 강체

func _test_particles_on_bodies() -> void:
	print("[15] particles on bodies")
	var g := CAGrid.new()
	g.reset_rng(17)
	var host := Node2D.new()
	root.add_child(host)
	var rw = RigidWorld.new()
	host.add_child(rw)
	rw.set_grid(g)
	rw.ensure_world()
	await physics_frame
	var box = rw.spawn_box(Vector2(80, 108), Vector2(20, 8), RigidWorld.STONE)
	box.freeze = true
	await physics_frame
	# 상자 위에 모래를 붓는다
	for i in range(60):
		g.set_cell(80, 60, Materials.SAND)
		rw.apply_to_grid(g)
		g.tick()
		rw.interact_with_grid(g)
		if i % 2 == 0:
			await physics_frame
	var above := 0
	for y in range(95, 105):
		for x in range(70, 91):
			if g.get_cell(x, y) == Materials.SAND:
				above += 1
	check(above > 0, "모래가 강체 위에 쌓임", "sand above=%d" % above)
	var inside := 0
	for y in range(105, 112):
		for x in range(71, 90):
			if g.get_cell(x, y) == Materials.SAND:
				inside += 1
	check(inside < 12, "모래가 강체를 통과하지 않음", "inside=%d" % inside)

	# 물은 강체를 통과하지 못하고 옆으로 흐른다
	var g2 := CAGrid.new()
	host.queue_free()
	await process_frame


# ---------------------------------------------------------------- 16 부력

func _test_buoyancy() -> void:
	print("[16] buoyancy")
	var g := CAGrid.new()
	g.reset_rng(23)
	var host := Node2D.new()
	root.add_child(host)
	var rw = RigidWorld.new()
	host.add_child(rw)
	rw.set_grid(g)
	rw.ensure_world()
	await physics_frame
	for y in range(70, 115):
		for x in range(26, 30):
			g.set_cell(x, y, Materials.STONE)
		for x in range(130, 134):
			g.set_cell(x, y, Materials.STONE)
	for y in range(96, 115):
		for x in range(31, 129):
			g.set_cell(x, y, Materials.WATER)
	var wood = rw.spawn_box(Vector2(50, 88), Vector2(12, 8), RigidWorld.WOOD)
	var iron = rw.spawn_box(Vector2(80, 88), Vector2(12, 8), RigidWorld.IRON)
	var iceb = rw.spawn_ball(Vector2(105, 88), "ball", RigidWorld.ICE)
	var rub = rw.spawn_ball(Vector2(120, 88), "ball", RigidWorld.RUBBER)
	for f in range(360):
		await physics_frame
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
	check(wood.position.y < 104.0, "나무 상자는 물에 뜸", "y=%.1f" % wood.position.y)
	check(iron.position.y > 108.0, "철 상자는 가라앉음", "y=%.1f" % iron.position.y)
	check(iceb.position.y < 105.0, "얼음 공은 물에 뜸", "y=%.1f" % iceb.position.y)
	check(rub.position.y < 105.0, "고무 공은 물에 뜸", "y=%.1f" % rub.position.y)
	check(_count(g, Materials.WATER) > 1800, "부력 계산 중 물이 사라지지 않음", "water=%d" % _count(g, Materials.WATER))
	host.queue_free()
	await process_frame


# ---------------------------------------------------------------- 17 강체 반응

func _test_body_reactions() -> void:
	print("[17] body reactions")
	var g := CAGrid.new()
	g.reset_rng(29)
	var host := Node2D.new()
	root.add_child(host)
	var rw = RigidWorld.new()
	host.add_child(rw)
	rw.set_grid(g)
	rw.ensure_world()
	await physics_frame

	# 나무 강체는 불에 타서 사라진다
	var wbox = rw.spawn_box(Vector2(40, 108), Vector2(12, 8), RigidWorld.WOOD)
	wbox.freeze = true
	await physics_frame
	var count0 := rw.get_dynamic_count()
	for i in range(120):
		g.set_cell(40, 103, Materials.FIRE, 80)
		rw.apply_to_grid(g)
		g.tick()
		rw.interact_with_grid(g)
		if not is_instance_valid(wbox) or wbox.is_queued_for_deletion():
			break
		await physics_frame
	check(rw.get_dynamic_count() < count0, "나무 강체가 불에 타서 사라짐", "%d → %d" % [count0, rw.get_dynamic_count()])
	check(_count(g, Materials.FIRE) + _count(g, Materials.ASH) > 0, "불·재 입자가 남음")

	# 얼음 강체는 열에 녹아 물이 된다
	var g2 := CAGrid.new()
	g2.reset_rng(33)
	var ice_box = rw.spawn_box(Vector2(110, 108), Vector2(10, 8), RigidWorld.ICE)
	ice_box.freeze = true
	await physics_frame
	var before := rw.get_dynamic_count()
	for i in range(90):
		g2.set_cell(110, 103, Materials.FIRE, 80)
		rw.apply_to_grid(g2)
		g2.tick()
		rw.interact_with_grid(g2)
		await physics_frame
		if not is_instance_valid(ice_box) or ice_box.is_queued_for_deletion():
			break
	check(rw.get_dynamic_count() < before, "얼음 강체가 녹아 사라짐")
	check(_count(g2, Materials.WATER) > 0, "녹은 자리에 물이 생김", "water=%d" % _count(g2, Materials.WATER))

	# 산성액은 나무 강체를 부식시킨다
	var g3 := CAGrid.new()
	g3.reset_rng(37)
	var acid_box = rw.spawn_box(Vector2(60, 108), Vector2(12, 8), RigidWorld.WOOD)
	acid_box.freeze = true
	await physics_frame
	var before3 := rw.get_dynamic_count()
	for i in range(140):
		for x in range(52, 69):
			g3.set_cell(x, 103, Materials.ACID)
		rw.apply_to_grid(g3)
		g3.tick()
		rw.interact_with_grid(g3)
		await physics_frame
		if not is_instance_valid(acid_box) or acid_box.is_queued_for_deletion():
			break
	check(rw.get_dynamic_count() < before3, "산성액이 나무 강체를 부식시킴")

	# 진공에서는 나무 강체가 타지 않는다
	var g4 := CAGrid.new()
	g4.set_vacuum(true)
	var safe_box = rw.spawn_box(Vector2(30, 108), Vector2(10, 8), RigidWorld.WOOD)
	safe_box.freeze = true
	await physics_frame
	var before4 := rw.get_dynamic_count()
	for i in range(60):
		g4.set_cell(30, 103, Materials.FIRE, 80)
		rw.apply_to_grid(g4)
		g4.tick()
		rw.interact_with_grid(g4)
		await physics_frame
	check(rw.get_dynamic_count() == before4, "진공에서는 나무 강체가 타지 않음")
	host.queue_free()
	await process_frame


# ---------------------------------------------------------------- 18 메인 UI

func _test_main_ui() -> void:
	print("[18] main UI")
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
	check(main._tab_buttons.has("elements") and main._tab_buttons.has("metals") and main._tab_buttons.has("rigid") and main._tab_buttons.has("machine"), "카테고리 탭 4개(원소·금속·강체·도구·기계·전기)")

	# 원소 탭: 모든 물질 버튼이 있고, 누르면 현재 물질이 바뀐다
	main._on_tab_pressed("elements")
	var element_buttons: Array = main._tool_buttons.keys()
	check(element_buttons.size() >= 10, "원소 탭 버튼 10개 이상", str(element_buttons.size()))
	main._select_tool("mat_%d" % Materials.LAVA)
	check(main._current_material == Materials.LAVA, "용암 도구 선택")
	main._on_pointer_pressed(Vector2(50, 40))
	main._on_pointer_released(Vector2(50, 40))
	check(main.grid.get_cell(50, 40) == Materials.LAVA, "캔버스에 용암이 칠해짐")

	# 금속 탭
	main._on_tab_pressed("metals")
	check(main._tool_buttons.has("mat_%d" % Materials.COPPER) and main._tool_buttons.has("mat_%d" % Materials.ICE), "금속 탭에 구리·얼음 버튼")
	main._select_tool("mat_%d" % Materials.HEATER)
	check(main._current_material == Materials.HEATER, "히터 도구 선택")

	# 매질(왼쪽 설정 서랍 버튼)
	main._on_medium_pressed(0)
	check(main._medium_level == 0 and main.grid.in_vacuum and main._medium_buttons[0].button_pressed, "설정 서랍에서 진공 선택 → 격자가 진공")
	main._on_medium_pressed(2)
	check(main._medium_level == 2 and not main.grid.in_vacuum and main._medium_buttons[2].button_pressed, "설정 서랍에서 보통 공기 복귀")

	# 강체 탭 + 재질 버튼
	main._on_tab_pressed("rigid")
	check(main._tool_ids_by_tab["rigid"].has("box") and main._tool_ids_by_tab["rigid"].has("floor"), "강체 탭 도구 목록")
	main._on_rigid_material_pressed(RigidWorld.IRON)
	check(main._rigid_material == RigidWorld.IRON, "강체 재질 선택(철)")
	main._select_tool("box")
	main._on_pointer_pressed(Vector2(40, 30))
	main._on_pointer_released(Vector2(40, 30))
	check(main.rigid.get_dynamic_count() == 1, "상자 배치")
	var spawned: RigidBody2D = main.rigid.get_bodies()[0]
	var sinfo: Dictionary = spawned.get_meta("info")
	check(int(sinfo.material) == RigidWorld.IRON, "상자가 선택한 철 재질로 생성")

	# 집기 → 선택한 물체 재질 변경
	main._select_tool("pick")
	main._on_pointer_pressed(Vector2(40, 30))
	await process_frame
	check(main._selected_body != null and main._energy_panel.visible, "집기로 물체 선택 → 계기판 표시")
	main._on_rigid_material_pressed(RigidWorld.COPPER)
	var sinfo2: Dictionary = main._selected_body.get_meta("info")
	check(int(sinfo2.material) == RigidWorld.COPPER, "선택한 물체 재질을 구리로 변경")
	main._on_pointer_released(Vector2(40, 30))
	check(main._drag_body == null, "놓으면 드래그 종료")

	# 잡고 있던 물체가 사라지면 드래그가 안전하게 풀린다
	main._on_pointer_pressed(Vector2(40, 30))
	await process_frame
	var grabbed = main._drag_body
	main.rigid.remove_body(grabbed)
	await process_frame
	await process_frame
	check(main._drag_body == null and main._selected_body == null, "잡던 물체가 사라지면 집기가 풀림")
	check(not main._energy_panel.visible, "사라진 물체의 계기판이 닫힘")

	# 일시정지/재생/한 틱·매질 버튼
	main._on_medium_pressed(Medium.Level.VACUUM)
	check(main._medium_level == 0 and main._medium_buttons[0].button_pressed, "매질 진공 토글")
	main._on_pause_pressed()
	check(main.paused and main._pause_button.text == "재생", "일시정지")
	main._on_step_pressed()
	main._on_pause_pressed()
	check(not main.paused, "재생 복귀")

	await process_frame
	var hud: String = main._hud_label.text
	check(hud.contains("°C") and (hud.contains("매질") or hud.contains("진공")), "HUD에 매질·최고 온도 표시", hud)
	print("  HUD sample: ", hud)
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 19 프리셋

func _test_presets() -> void:
	print("[19] presets")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	# 프리셋 목록
	check(main._preset_option.item_count >= 3, "프리셋 3개 이상", str(main._preset_option.item_count))
	main._on_preset_selected(0)
	await process_frame
	check(main.rigid.get_dynamic_count() == 2, "깃털 vs 쇠공 프리셋이 물체 2개")

	# 구리 냄비 끓이기
	main._on_preset_selected(1)
	await process_frame
	var water0 := _count(main.grid, Materials.WATER)
	var copper0 := _count(main.grid, Materials.COPPER)
	var heater0 := _count(main.grid, Materials.HEATER)
	check(water0 > 200 and copper0 > 100 and heater0 > 30, "냄비 프리셋: 물·구리·히터 배치", "water=%d copper=%d heater=%d" % [water0, copper0, heater0])
	var steam_peak := 0
	for i in range(320):
		main._simulate_tick()
		steam_peak = maxi(steam_peak, _count(main.grid, Materials.STEAM))
	check(steam_peak > 5, "냄비 프리셋에서 물이 끓어 증기가 생김", "steam peak=%d" % steam_peak)
	check(main.grid.get_temp(80, 93) > 150.0, "구리 냄비 바닥이 뜨거워짐", "%.0f°C" % main.grid.get_temp(80, 93))

	# 부력 프리셋
	main._on_preset_selected(2)
	await process_frame
	check(main.rigid.get_dynamic_count() == 4, "부력 프리셋이 물체 4개", str(main.rigid.get_dynamic_count()))
	check(_count(main.grid, Materials.WATER) > 1500, "부력 프리셋에 물이 채워짐")

	# 진공 프리셋
	main._on_preset_selected(3)
	check(main._medium_level == Medium.Level.VACUUM and main.grid.in_vacuum, "진공 프리셋이 매질을 진공으로")
	check(_count(main.grid, Materials.FIRE) > 0, "진공 프리셋에 불이 칠해짐")
	await process_frame
	for i in range(6):
		main._simulate_tick()
	await process_frame
	check(_count(main.grid, Materials.FIRE) == 0, "진공 프리셋의 불이 바로 꺼짐", "fire=%d" % _count(main.grid, Materials.FIRE))

	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 20 화면 방향

func _test_layout() -> void:
	print("[20] responsive layout (drawers)")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.size = Vector2(1280, 720)
	main._apply_layout()
	await process_frame
	check(not main._is_portrait, "가로 화면 판정")
	check(main._settings_drawer != null and main._tools_drawer != null and main._settings_button != null and main._tools_button != null, "좌우 서랍과 토글 버튼 존재")
	# 가로: 두 서랍 접으면 캔버스가 화면 대부분
	main._set_settings_open(false, false)
	main._set_tools_open(false, false)
	await process_frame
	check(not main._settings_drawer.visible and not main._tools_drawer.visible, "가로: 두 서랍 접힘")
	var area: Rect2 = main._canvas_holder.get_global_rect()
	check(area.size.x >= 1270.0 and area.size.y >= 650.0, "가로: 서랍 접으면 캔버스가 화면 대부분", str(area))
	check(main._settings_button.custom_minimum_size.y >= 44.0 and main._tools_button.custom_minimum_size.y >= 44.0, "서랍 토글 버튼 높이 44 이상")
	# 왼쪽 설정 서랍
	main._toggle_settings_drawer()
	await process_frame
	await process_frame
	check(main._settings_open and main._settings_drawer.visible and main._settings_button.button_pressed, "⚙ 설정 버튼으로 왼쪽 서랍 펼침")
	check(_rect_inside(main._settings_drawer.get_global_rect(), main.get_global_rect()), "가로: 설정 서랍이 화면 안에 들어옴", str(main._settings_drawer.get_global_rect()))
	check(_rect_inside(main._settings_drawer.get_global_rect(), area), "가로: 설정 서랍이 캔버스 영역 안에 떠 있음")
	# 오른쪽 도구 서랍
	main._set_settings_open(false, false)
	main._set_tools_open(true, false)
	await process_frame
	await process_frame
	check(main._tools_open and main._tools_drawer.visible and main._tools_button.button_pressed, "🛠 도구 버튼으로 오른쪽 서랍 펼침")
	check(_rect_inside(main._tools_drawer.get_global_rect(), main.get_global_rect()), "가로: 도구 서랍이 화면 안에 들어옴", str(main._tools_drawer.get_global_rect()))
	check(main._tool_grid.columns == 2, "가로: 도구 2열")
	# 둘 다 펼쳐도 서로 겹치지 않음
	main._set_settings_open(true, false)
	await process_frame
	await process_frame
	check(not _rect_overlap(main._settings_drawer.get_global_rect(), main._tools_drawer.get_global_rect()), "가로: 좌우 서랍이 서로 겹치지 않음")
	# 세로
	main.size = Vector2(720, 1280)
	main._apply_layout()
	await process_frame
	await process_frame
	check(main._is_portrait, "세로 화면 판정")
	check(_rect_inside(main._settings_drawer.get_global_rect(), main.get_global_rect()), "세로: 설정 서랍이 화면 안에 들어옴", str(main._settings_drawer.get_global_rect()))
	check(_rect_inside(main._tools_drawer.get_global_rect(), main.get_global_rect()), "세로: 도구 서랍이 화면 안에 들어옴", str(main._tools_drawer.get_global_rect()))
	check(not _rect_overlap(main._settings_drawer.get_global_rect(), main._tools_drawer.get_global_rect()), "세로: 좌우 서랍이 서로 겹치지 않음")
	check(not main._title_label.visible and not main._ver_label.visible, "세로: 제목·버전 숨기고 HUD 압축")
	# 세로에서 두 서랍 접으면 캔버스 최대
	main._set_settings_open(false, false)
	main._set_tools_open(false, false)
	await process_frame
	var area2: Rect2 = main._canvas_holder.get_global_rect()
	check(area2.size.x >= 700.0 and area2.size.y >= 1200.0, "세로: 서랍 접으면 캔버스가 화면 대부분", str(area2))
	# 다시 가로
	main.size = Vector2(1280, 720)
	main._apply_layout()
	await process_frame
	check(not main._is_portrait, "다시 가로로 돌아옴")
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 21 증기 물리 (alpha.3)

func _test_steam_physics() -> void:
	print("[21] steam physics (alpha.3)")
	# 1) 온도는 셀과 함께 이동한다
	var g := CAGrid.new()
	g.reset_rng(101)
	g.set_cell(80, 60, Materials.STEAM)
	g.set_temp(80, 60, 110.0)
	g.tick()
	var top := -1
	var top_x := 80
	for j in range(CAGrid.N):
		if g.cells[j] == Materials.STEAM:
			top = j / CAGrid.WIDTH
			top_x = j % CAGrid.WIDTH
	check(_count(g, Materials.STEAM) == 1 and top >= 0 and top < 60, "증기가 위로 이동", "y=%d" % top)
	check(g.get_temp(top_x, top) > 105.0, "이동한 칸이 증기의 열도 함께 옮긴다", "%.0f°C" % g.get_temp(top_x, top))

	# 2) 85°C 아래로 식은 증기는 물이 된다(고정 타이머가 아니라 온도 기준)
	var g2 := CAGrid.new()
	g2.reset_rng(202)
	g2.set_cell(80, 60, Materials.STEAM)
	g2.set_temp(80, 60, 60.0)
	for i in range(12):
		g2.tick()
	check(_count(g2, Materials.WATER) == 1 and _count(g2, Materials.STEAM) == 0,
		"85°C 아래 증기는 물로 응결", "water=%d steam=%d" % [_count(g2, Materials.WATER), _count(g2, Materials.STEAM)])

	# 3) 뜨거운 증기는 바로 응결하지 않는다
	var g3 := CAGrid.new()
	g3.reset_rng(303)
	g3.set_cell(80, 60, Materials.STEAM)
	g3.set_temp(80, 60, 110.0)
	for i in range(20):
		g3.tick()
	check(_count(g3, Materials.STEAM) == 1, "뜨거운 증기는 관을 타는 동안 그대로")

	# 4) 관을 따라 한 방향으로 흐른다(무작위 확산이면 30틱에 5칸 남짓)
	var g4 := CAGrid.new()
	g4.reset_rng(404)
	for x in range(0, CAGrid.WIDTH):
		g4.set_cell(x, 49, Materials.GLASS)
		g4.set_cell(x, 51, Materials.GLASS)
	g4.set_cell(80, 50, Materials.STEAM)
	g4.set_temp(80, 50, 110.0)
	for i in range(30):
		g4.tick()
	var sx := -1
	for x in range(0, CAGrid.WIDTH):
		if g4.get_cell(x, 50) == Materials.STEAM:
			sx = x
	check(sx >= 0 and absi(sx - 80) >= 15, "수평 유리관에서 증기가 한 방향으로 흐른다", "x=%d" % sx)

	# 5) 진공에서는 공기에 열을 뺏기지 않아 증기가 오래 유지된다
	var g5 := CAGrid.new()
	g5.set_vacuum(true)
	g5.set_cell(80, 60, Materials.STEAM)
	g5.set_temp(80, 60, 110.0)
	for i in range(40):
		g5.tick()
	check(_count(g5, Materials.STEAM) == 1, "진공에서는 증기가 응결하지 않고 유지", "steam=%d" % _count(g5, Materials.STEAM))

	# 6) 밀폐된 유리 상자: 증기가 밖으로 새지 않고 안에서 물이 된다
	var g6 := CAGrid.new()
	g6.reset_rng(606)
	for x in range(50, 71):
		g6.set_cell(x, 60, Materials.GLASS)
		g6.set_cell(x, 80, Materials.GLASS)
	for y in range(60, 81):
		g6.set_cell(50, y, Materials.GLASS)
		g6.set_cell(70, y, Materials.GLASS)
	g6.set_cell(60, 76, Materials.STEAM)
	g6.set_temp(60, 76, 110.0)
	for i in range(300):
		g6.tick()
	var inside := _count_region(g6, Materials.STEAM, 51, 69, 61, 79) + _count_region(g6, Materials.WATER, 51, 69, 61, 79)
	var outside := _count(g6, Materials.STEAM) + _count(g6, Materials.WATER) - inside
	check(outside == 0, "밀폐 상자 밖으로 증기·물이 새지 않음", "outside=%d" % outside)
	check(inside == 1 and _count_region(g6, Materials.WATER, 51, 69, 61, 79) == 1,
		"밀폐 상자 안에서 식은 증기가 물이 된다", "inside=%d" % inside)

	# 7) 얼음에 둘러싸인 증기는 빨리 응결한다
	var g7 := CAGrid.new()
	g7.reset_rng(707)
	for y in range(48, 57):
		for x in range(55, 66):
			g7.set_cell(x, y, Materials.ICE)
	g7.set_cell(60, 52, Materials.STEAM)
	g7.set_temp(60, 52, 110.0)
	var condense_tick := -1
	for i in range(200):
		g7.tick()
		if _count(g7, Materials.WATER) >= 1:
			condense_tick = i + 1
			break
	check(condense_tick > 0, "얼음에 둘러싸인 증기가 물로 응결", "tick=%d" % condense_tick)


# ---------------------------------------------------------------- 22 증류 통합 (alpha.3)

func _test_distillation_screen() -> void:
	print("[22] distillation preset (alpha.3)")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main._on_preset_selected(4)
	await process_frame
	var g = main.grid
	var water0 := _count(g, Materials.WATER)
	check(water0 > 250, "증류 프리셋: 냄비에 물이 채워짐", "water=%d" % water0)
	check(_count(g, Materials.HEATER) > 30, "증류 프리셋: 냄비 아래 히터")
	check(_count(g, Materials.ICE) > 40, "증류 프리셋: 냉각관에 얼음 재킷")
	check(_count(g, Materials.GLASS) > 150, "증류 프리셋: 유리관·비커")

	var riser_steam := 0
	var condenser_steam := 0
	var beaker_water := 0
	for i in range(900):
		main._simulate_tick()
		if i % 10 == 0:
			riser_steam = maxi(riser_steam, _count_region(g, Materials.STEAM, 37, 39, 74, 90))
			condenser_steam = maxi(condenser_steam, _count_region(g, Materials.STEAM, 56, 100, 74, 97))
			beaker_water = maxi(beaker_water, _count_region(g, Materials.WATER, 100, 124, 101, 112))
	check(riser_steam > 0, "냄비에서 끓어오른 증기가 상승관을 타고 올라감", "riser steam=%d" % riser_steam)
	check(condenser_steam > 0, "증기가 기울어진 냉각관까지 흘러감", "condenser steam=%d" % condenser_steam)
	check(beaker_water >= 40, "증기가 응결해 반대쪽 비커에 물이 모임", "beaker water=%d" % beaker_water)
	check(_count_region(g, Materials.WATER, 24, 52, 98, 107) < water0, "냄비의 물이 줄어듦")
	# 관 밖으로 새지 않았는지: 비커 밖 바닥에 고인 물이 거의 없다
	var spilled := _count_region(g, Materials.WATER, 0, 159, 113, 114)
	check(spilled <= 12, "관 밖으로 새서 바닥에 고인 물이 거의 없음", "spilled=%d" % spilled)
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 23 기계 운동학 (alpha.4)

func _test_machines_kinematics() -> void:
	print("[23] machines kinematics (alpha.4)")
	var mw = MachineWorld.new()
	root.add_child(mw)
	# 1) 연속 회전 모터: 방향·속도·토크
	var m = mw.add_motor(Vector2(40, 40), MachineWorld.MOTOR_CONTINUOUS)
	var g1 = mw.add_gear(Vector2(40, 40), 0)
	m.rpm = 120.0
	m.torque = 1.0
	m.direction = 1
	mw.step(1.0 / 30.0)
	check(_near(mw.rpm_of(g1.omega), 120.0, 0.01), "연속 모터: 동축 소기어가 120 RPM으로 회전", "%.2f" % mw.rpm_of(g1.omega))
	check(mw.rpm_of(g1.omega) > 0.0, "연속 모터: 시계 방향(+)")
	var a0: float = g1.angle
	mw.step(1.0 / 30.0)
	check(g1.angle > a0, "연속 모터: 각도가 진행")
	m.direction = -1
	mw.step(1.0 / 30.0)
	check(_near(mw.rpm_of(g1.omega), -120.0, 0.01), "연속 모터: 방향 반전 시 -120 RPM", "%.2f" % mw.rpm_of(g1.omega))
	m.rpm = 300.0
	mw.step(1.0 / 30.0)
	check(_near(absf(mw.rpm_of(g1.omega)), 300.0, 0.01), "연속 모터: 속도 설정 반영(300 RPM)", "%.2f" % mw.rpm_of(g1.omega))
	m.torque = 2.0
	mw.step(1.0 / 30.0)
	check(_near(g1.torque, 2.0, 0.001), "연속 모터: 토크 설정이 기어에 전달", "%.2f" % g1.torque)

	# 2) 왕복(서보) 모터
	mw.clear_all()
	var ms = mw.add_motor(Vector2(80, 60), MachineWorld.MOTOR_SERVO)
	ms.servo_range = 45.0
	ms.rpm = 180.0
	var lo := 0.0
	var hi := 0.0
	var flipped := false
	var last_omega := 0.0
	for i in range(240):
		mw.step(1.0 / 30.0)
		lo = minf(lo, ms.angle)
		hi = maxf(hi, ms.angle)
		if i > 0 and ms.omega * last_omega < 0.0:
			flipped = true
		last_omega = ms.omega
	check(_near(rad_to_deg(hi), 45.0, 1.5) and _near(rad_to_deg(lo), -45.0, 1.5), "왕복(서보) 모터: ±45° 범위를 왕복", "%.1f ~ %.1f" % [rad_to_deg(lo), rad_to_deg(hi)])
	check(flipped, "왕복(서보) 모터: 회전 방향이 주기적으로 뒤집힘")
	check(absf(rad_to_deg(ms.angle)) <= 45.5, "왕복(서보) 모터: 범위를 넘지 않음")

	# 3) 전원 제어 모터
	mw.clear_all()
	var mp = mw.add_motor(Vector2(30, 30), MachineWorld.MOTOR_POWERED)
	mw.step(1.0 / 30.0)
	check(bool(mp.running) and absf(mp.omega) > 1.0 and bool(mp.self_driven), "전원 제어 모터: 전선 미연결이면 자체 구동", "running=%s omega=%.2f" % [str(mp.running), mp.omega])
	var bat = mw.add_battery(Vector2(10, 30))
	var sw = mw.add_switch(Vector2(20, 30), false)
	mw.add_wire(bat.pos, sw.pos, "battery", 0, "switch", 0)
	mw.add_wire(sw.pos, mp.pos, "switch", 0, "motor", 0)
	mw.step(1.0 / 30.0)
	check(bool(mp.connected) and not bool(mp.powered) and not bool(mp.running) and absf(mp.omega) < 0.001, "전원 제어 모터: 스위치 열림(회로 연결) → 정지", "powered=%s omega=%.2f" % [str(mp.powered), mp.omega])
	sw.closed = true
	mw.step(1.0 / 30.0)
	check(bool(mp.powered) and bool(mp.running) and absf(mp.omega) > 1.0, "전원 제어 모터: 스위치 닫힘 → 회전", "omega=%.2f" % mp.omega)
	sw.closed = false
	mw.step(1.0 / 30.0)
	check(absf(mp.omega) < 0.001, "전원 제어 모터: 스위치를 다시 열면 즉시 정지")

	# 4) 기어 트레인: 소→중→대 감속 + 방향 반전 + 토크 증가
	mw.clear_all()
	var m2 = mw.add_motor(Vector2(40, 40), MachineWorld.MOTOR_CONTINUOUS)
	m2.rpm = 120.0
	m2.torque = 1.0
	m2.direction = 1
	var gs = mw.add_gear(Vector2(40, 40), 0)
	var gm = mw.add_gear(Vector2(52.8, 40), 1)
	var gl = mw.add_gear(Vector2(73.6, 40), 2)
	mw.step(1.0 / 30.0)
	var w0: float = m2.omega
	check(_near(gm.omega, -w0 * 12.0 / 20.0, 0.001), "기어비: 소(12T)→중(20T) ω₂ = -ω₁·r₁/r₂ (방향 반전·감속)", "%.3f vs %.3f" % [gm.omega, -w0 * 12.0 / 20.0])
	check(_near(gl.omega, w0 * (12.0 / 20.0) * (20.0 / 32.0), 0.001), "기어비: 다단(중→대) 연쇄 전달 (최종 0.375×)", "%.3f" % gl.omega)
	check(gl.omega > 0.0 and gl.omega < w0, "기어 트레인: 소→대 감속(최종 같은 방향)")
	check(_near(gm.torque, 1.0 * 20.0 / 12.0, 0.001), "기어 토크: τ₂ = τ₁·r₂/r₁ (20/12배)", "%.3f" % gm.torque)
	check(_near(gl.torque, 1.0 * 20.0 / 12.0 * 32.0 / 20.0, 0.001), "기어 토크: 다단 최종 32/12 = 2.667배", "%.3f" % gl.torque)
	check(_near(gl.ratio, 0.375, 0.001) and _near(gm.ratio, -0.6, 0.001), "기어비 표시: 중 -0.6, 대 +0.375", "%.3f / %.3f" % [gm.ratio, gl.ratio])
	check(_near(mw.rpm_of(gs.omega), 120.0, 0.01) and _near(mw.rpm_of(gl.omega), 45.0, 0.01), "기어 RPM: 소 120 → 대 45 RPM", "%.2f" % mw.rpm_of(gl.omega))

	# 5) 반대 방향(대→소): 가속·토크 감소
	mw.clear_all()
	var m3 = mw.add_motor(Vector2(40, 40), MachineWorld.MOTOR_CONTINUOUS)
	m3.rpm = 120.0
	m3.torque = 1.0
	m3.direction = 1
	var gl2 = mw.add_gear(Vector2(40, 40), 2)
	var gm2 = mw.add_gear(Vector2(60.8, 40), 1)
	var gs2 = mw.add_gear(Vector2(73.6, 40), 0)
	var stray = mw.add_gear(Vector2(92.0, 40), 0)  # 너무 멀리 있어 맞물리지 않음
	mw.step(1.0 / 30.0)
	var w3: float = m3.omega
	check(_near(gs2.omega, w3 * (12.8 / 8.0) * (8.0 / 4.8), 0.001), "기어비: 대→소 가속(32/12 = 2.667배)", "%.3f vs %.3f" % [gs2.omega, w3 * 2.66667])
	check(gs2.omega > w3, "기어 트레인: 대→소 가속")
	check(_near(gs2.torque, 1.0 * 4.8 / 12.8, 0.001), "기어 토크: 대→소는 토크 감소(0.375배)", "%.3f" % gs2.torque)
	check((not bool(stray.driven)) and absf(stray.omega) < 0.001, "기어: 맞물림 거리(±%.1f칸) 밖이면 전달되지 않음" % MachineWorld.MESH_TOLERANCE)
	check(_near(gs2.ratio, 2.66667, 0.001) and _near(gm2.ratio, -1.6, 0.001), "기어비 표시: 중 -1.6, 소 +2.667", "%.3f / %.3f" % [gm2.ratio, gs2.ratio])
	mw.queue_free()


# ---------------------------------------------------------------- 24 전자석 (alpha.4)

func _test_electromagnet() -> void:
	print("[24] electromagnet & coil turns (alpha.4)")
	var mw = MachineWorld.new()
	root.add_child(mw)
	var g := CAGrid.new()
	mw.set_grid(g)
	var mg = mw.add_magnet(Vector2(80, 60), 100, -1)
	var bat = mw.add_battery(Vector2(60, 60))
	mw.add_wire(bat.pos, mg.pos, "battery", 0, "magnet", 0)
	mw.step(1.0 / 30.0)
	check(bool(mg.powered), "전자석: 전지와 전선으로 이으면 통전 ON")
	check(_near(MachineWorld.magnet_accel(100, 10.0), MachineWorld.magnet_accel(10, 10.0) * 10.0, 0.001), "전자석 자기력: 코일 100턴은 10턴의 10배")
	check(MachineWorld.magnet_accel(60, 5.0) > MachineWorld.magnet_accel(60, 15.0), "전자석 자기력: 가까울수록 강함")
	# 철 입자만 끌린다
	var dist_result := {}
	for m in [Materials.IRON, Materials.COPPER, Materials.ALUMINUM, Materials.WOOD, Materials.STONE, Materials.SAND]:
		var gt := CAGrid.new()
		gt.reset_rng(777)
		gt.set_cell(90, 60, m)
		mw.set_grid(gt)
		mw.reset_rng(777)
		mg.turns = 100
		for i in range(240):
			mw.step(1.0 / 30.0)
		var pos := Vector2(-1, -1)
		for k in range(CAGrid.N):
			if gt.cells[k] == m:
				pos = Vector2(float(k % CAGrid.WIDTH), float(k / CAGrid.WIDTH))
				break
		dist_result[m] = pos.distance_to(mg.pos)
	check(dist_result[Materials.IRON] < 3.0, "전자석: 철(IRON) 입자가 전자석 쪽으로 끌려감", "거리 %.1f" % dist_result[Materials.IRON])
	check(_near(dist_result[Materials.COPPER], 10.0, 0.01) and _near(dist_result[Materials.ALUMINUM], 10.0, 0.01), "전자석: 구리·알루미늄 입자는 끌리지 않음", "%.1f / %.1f" % [dist_result[Materials.COPPER], dist_result[Materials.ALUMINUM]])
	check(_near(dist_result[Materials.WOOD], 10.0, 0.01) and _near(dist_result[Materials.STONE], 10.0, 0.01) and _near(dist_result[Materials.SAND], 10.0, 0.01), "전자석: 나무·돌·모래 입자는 끌리지 않음", "%.1f / %.1f / %.1f" % [dist_result[Materials.WOOD], dist_result[Materials.STONE], dist_result[Materials.SAND]])
	# 코일 10턴 vs 100턴: 끌린 정도 차이
	var d_small := 0.0
	var d_big := 0.0
	for turns in [10, 100]:
		var gt2 := CAGrid.new()
		gt2.reset_rng(999)
		gt2.set_cell(92, 60, Materials.IRON)
		mw.set_grid(gt2)
		mw.reset_rng(999)
		mg.turns = int(turns)
		for i in range(120):
			mw.step(1.0 / 30.0)
		var p2 := Vector2(-1, -1)
		for k in range(CAGrid.N):
			if gt2.cells[k] == Materials.IRON:
				p2 = Vector2(float(k % CAGrid.WIDTH), float(k / CAGrid.WIDTH))
				break
		if int(turns) == 10:
			d_small = p2.distance_to(mg.pos)
		else:
			d_big = p2.distance_to(mg.pos)
	check(d_big < d_small - 2.0, "전자석: 코일 턴수가 많을수록 철 입자를 더 멀리 끌어당김", "100턴 거리 %.1f < 10턴 거리 %.1f" % [d_big, d_small])
	# 스위치 ON/OFF
	mw.clear_all()
	var mg2 = mw.add_magnet(Vector2(80, 60), 60, -1)
	var bat2 = mw.add_battery(Vector2(50, 60))
	var sw2 = mw.add_switch(Vector2(65, 60), true)
	mw.add_wire(bat2.pos, sw2.pos, "battery", 0, "switch", 0)
	mw.add_wire(sw2.pos, mg2.pos, "switch", 0, "magnet", 0)
	mw.step(1.0 / 30.0)
	check(bool(mg2.powered), "전자석 회로: 스위치 닫힘 → 통전 ON")
	sw2.closed = false
	mw.step(1.0 / 30.0)
	check(not bool(mg2.powered), "전자석 회로: 스위치 열림 → 즉시 통전 OFF")
	var g3 := CAGrid.new()
	g3.reset_rng(555)
	g3.set_cell(90, 60, Materials.IRON)
	mw.set_grid(g3)
	mw.reset_rng(555)
	for i in range(120):
		mw.step(1.0 / 30.0)
	check(_count_region(g3, Materials.IRON, 89, 91, 59, 61) == 1, "전자석: 통전 OFF면 철 입자를 끌지 않음")
	mw.queue_free()
	await process_frame


# ---------------------------------------------------------------- 25 기어×강체·입자, 전자석×강체 (alpha.4)

func _test_machines_interaction() -> void:
	print("[25] gears × rigid bodies & particles, magnet × rigid bodies (alpha.4)")
	var host := Node2D.new()
	root.add_child(host)
	var rw = RigidWorld.new()
	host.add_child(rw)
	var mw = MachineWorld.new()
	host.add_child(mw)
	mw.set_rigid(rw)
	await physics_frame
	# 1) 회전하는 기어 위 상자가 접선(오른쪽)으로 밀린다
	var m = mw.add_motor(Vector2(80, 88), MachineWorld.MOTOR_CONTINUOUS)
	m.rpm = 12.0
	m.direction = 1
	mw.add_gear(Vector2(80, 88), 2)
	var box = rw.spawn_box(Vector2(80, 71), Vector2(12, 8), RigidWorld.WOOD)
	for i in range(6):
		mw.step(1.0 / 30.0)
		await physics_frame
	var x0: float = box.position.x
	for i in range(24):
		mw.step(1.0 / 30.0)
		await physics_frame
	check(box.position.x > x0 + 0.5, "회전 기어 위 강체: 시계 방향 접선(오른쪽)으로 밀림", "x %.2f → %.2f" % [x0, box.position.x])
	# 2) 반대로 도는 기어는 왼쪽으로 밀음
	m.direction = -1
	var box2 = rw.spawn_box(Vector2(80, 71), Vector2(12, 8), RigidWorld.WOOD)
	for i in range(6):
		mw.step(1.0 / 30.0)
		await physics_frame
	var x2: float = box2.position.x
	for i in range(24):
		mw.step(1.0 / 30.0)
		await physics_frame
	check(box2.position.x < x2 - 0.5, "회전 기어 위 강체: 반시계 방향이면 왼쪽으로 밀림", "x %.2f → %.2f" % [x2, box2.position.x])
	# 3) 회전 기어 위 입자가 기어 윗면을 따라 이동
	mw.clear_all()
	rw.clear_all()
	var g := CAGrid.new()
	mw.set_grid(g)
	var m2 = mw.add_motor(Vector2(80, 80), MachineWorld.MOTOR_CONTINUOUS)
	m2.rpm = 12.0
	m2.direction = 1
	mw.add_gear(Vector2(80, 80), 2)
	g.set_cell(80, 67, Materials.SAND)
	for i in range(12):
		mw.apply_to_grid(g)
		mw.step(1.0 / 30.0)
		g.tick()
	var spos := Vector2(-1, -1)
	for k in range(CAGrid.N):
		if g.cells[k] == Materials.SAND:
			spos = Vector2(float(k % CAGrid.WIDTH), float(k / CAGrid.WIDTH))
	check(spos.x > 81.0 and spos.y < 75.0, "회전 기어 위 모래 입자가 기어 윗면을 따라 이동", "(%.0f,%.0f)" % [spos.x, spos.y])
	# 4) 전자석 × 철 강체: 턴수 비례 당김, 철만 당김
	mw.clear_all()
	rw.clear_all()
	mw.set_grid(null)
	var lift := {}
	for cfg in [[100, RigidWorld.IRON], [10, RigidWorld.IRON], [100, RigidWorld.COPPER], [100, RigidWorld.WOOD]]:
		mw.clear_all()
		rw.clear_all()
		var mag = mw.add_magnet(Vector2(80, 100), int(cfg[0]), -1)
		var bat = mw.add_battery(Vector2(60, 100))
		mw.add_wire(bat.pos, mag.pos, "battery", 0, "magnet", 0)
		var b2 = rw.spawn_box(Vector2(80, 111), Vector2(12, 8), int(cfg[1]))
		mw.step(1.0 / 30.0)
		for i in range(12):
			await physics_frame
		lift["%d_%d" % [int(cfg[0]), int(cfg[1])]] = b2.position.y
	check(lift["100_%d" % RigidWorld.IRON] < 110.0, "전자석: 100턴이면 철 강체를 위로 끌어올림", "y=%.1f" % lift["100_%d" % RigidWorld.IRON])
	check(lift["10_%d" % RigidWorld.IRON] > 110.5, "전자석: 10턴은 철 상자를 들어올리지 못함(턴수 비례)", "y=%.1f" % lift["10_%d" % RigidWorld.IRON])
	check(lift["100_%d" % RigidWorld.COPPER] > 110.5 and lift["100_%d" % RigidWorld.WOOD] > 110.5, "전자석: 구리·나무 강체는 100턴에도 끌리지 않음", "구리 %.1f / 나무 %.1f" % [lift["100_%d" % RigidWorld.COPPER], lift["100_%d" % RigidWorld.WOOD]])
	host.queue_free()
	await process_frame


# ---------------------------------------------------------------- 26 크레인 프리셋 (alpha.4)

func _test_crane_preset() -> void:
	print("[26] gear train & electromagnet crane preset (alpha.4)")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	check(main._preset_option.item_count == 8, "프리셋 8개(크레인·철배·모래 침식)", str(main._preset_option.item_count))
	check(main.PRESET_NAMES.has("철배 vs 쇠덩어리 부력 실험"), "프리셋 목록에 철배 vs 쇠덩어리 부력 실험")
	main._on_preset_selected(5)
	await process_frame
	check(main.machines.motors.size() == 1 and main.machines.gears.size() == 3 and main.machines.magnets.size() == 1 and main.machines.switches.size() == 1 and main.machines.batteries.size() == 1, "크레인 프리셋: 모터·기어 3·스위치·전지·전자석 배치", "%d/%d/%d/%d/%d" % [main.machines.motors.size(), main.machines.gears.size(), main.machines.magnets.size(), main.machines.switches.size(), main.machines.batteries.size()])
	check(main.machines.wires.size() == 3, "크레인 프리셋: 전선 3가닥(전지-스위치-모터/전자석)", str(main.machines.wires.size()))
	check(main.rigid.get_dynamic_count() == 1 and int(main.rigid.get_bodies()[0].get_meta("info").material) == RigidWorld.IRON, "크레인 프리셋: 바닥에 철 상자 1개")
	var mag = main.machines.magnets[0]
	check(int(mag.winch_gear) == 2, "크레인 프리셋: 전자석이 대기어(32T) 윈치에 매달림", "winch=%d" % int(mag.winch_gear))
	check(int(main.machines.motors[0].mode) == MachineWorld.MOTOR_POWERED, "크레인 프리셋: 전원 제어 모터 사용")
	var body = main.rigid.get_bodies()[0]
	var box_y0: float = body.position.y
	for i in range(120):
		main._simulate_tick()
	check(bool(main.machines.motors[0].powered) and bool(mag.powered), "크레인: 스위치 닫힘 → 모터·전자석 통전 ON")
	check(_near(main.machines.gears[2].ratio, 0.375, 0.001) and _near(main.machines.gears[2].torque, 2.66667, 0.01), "크레인: 기어 트레인 기어비 0.375×, 토크 2.67×", "%.3f / %.2f" % [main.machines.gears[2].ratio, main.machines.gears[2].torque])
	check(mag.attached != null, "크레인: 전자석이 철 상자를 붙잡음")
	check(body.position.y < box_y0 - 5.0, "크레인: 모터+기어 윈치가 전자석·철 상자를 들어올림", "y %.1f → %.1f" % [box_y0, body.position.y])
	for i in range(500):
		main._simulate_tick()
	check(body.position.y < 70.0, "크레인: 620틱 뒤 상자가 위쪽까지 올라감", "y=%.1f" % body.position.y)
	var top_y: float = body.position.y
	# 방향 전환 → 내리기
	main._selected_machine = {"kind": "motor", "index": 0}
	main._on_machine_action("dir_toggle")
	for i in range(200):
		main._simulate_tick()
	check(body.position.y > top_y + 10.0, "크레인: 모터 방향 전환 → 상자 내리기", "y %.1f → %.1f" % [top_y, body.position.y])
	# 스위치 OFF → 즉시 놓음 → 떨어짐
	main.machines.switches[0].closed = false
	main._simulate_tick()
	check(not bool(mag.powered) and mag.attached == null and not body.freeze, "크레인: 스위치 OFF → 전자석 즉시 통전 OFF·상자 놓음")
	var y_release: float = body.position.y
	for i in range(90):
		await physics_frame
	check(body.position.y > y_release + 2.0, "크레인: 전자석이 놓은 철 상자가 중력으로 떨어짐", "y %.1f → %.1f" % [y_release, body.position.y])
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 27 저장/불러오기 3슬롯 (alpha.4)

func _snapshot_main(main) -> Dictionary:
	var g = main.grid
	var grid_counts := {}
	for m in range(Materials.COUNT):
		grid_counts[m] = _count(g, m)
	var bodies := []
	for b in main.rigid.get_bodies():
		var info: Dictionary = b.get_meta("info")
		bodies.append([int(info.material), snappedf(b.position.x, 0.01), snappedf(b.position.y, 0.01), snappedf(b.rotation, 0.001), snappedf(b.linear_velocity.x, 0.01), snappedf(b.linear_velocity.y, 0.01), snappedf(b.angular_velocity, 0.01)])
	var platforms := []
	for e in main.rigid.get_static_rects():
		if e.kind == "platform":
			platforms.append([snappedf(e.rect.position.x, 0.01), snappedf(e.rect.position.y, 0.01), snappedf(e.rect.size.x, 0.01), snappedf(e.rect.size.y, 0.01), int(e.material)])
	var motors := []
	for m in main.machines.motors:
		motors.append([snappedf(m.pos.x, 0.01), snappedf(m.pos.y, 0.01), int(m.mode), int(m.direction), snappedf(m.rpm, 0.01), snappedf(m.torque, 0.01), snappedf(m.angle, 0.0001), snappedf(m.servo_range, 0.01), snappedf(m.servo_phase, 0.0001)])
	var gears := []
	for gr in main.machines.gears:
		gears.append([snappedf(gr.pos.x, 0.01), snappedf(gr.pos.y, 0.01), int(gr.size), snappedf(gr.angle, 0.0001)])
	var wires := []
	for w in main.machines.wires:
		var a: Vector2 = main.machines.endpoint_pos(w, "a")
		var b: Vector2 = main.machines.endpoint_pos(w, "b")
		wires.append([snappedf(a.x, 0.01), snappedf(a.y, 0.01), snappedf(b.x, 0.01), snappedf(b.y, 0.01), String(w.get("a_kind", "")), int(w.get("a_index", -1)), String(w.get("b_kind", "")), int(w.get("b_index", -1))])
	var switches := []
	for s in main.machines.switches:
		switches.append([snappedf(s.pos.x, 0.01), snappedf(s.pos.y, 0.01), bool(s.closed)])
	var batteries := []
	for b2 in main.machines.batteries:
		batteries.append([snappedf(b2.pos.x, 0.01), snappedf(b2.pos.y, 0.01)])
	var magnets := []
	for mg in main.machines.magnets:
		magnets.append([snappedf(mg.pos.x, 0.01), snappedf(mg.pos.y, 0.01), int(mg.turns), int(mg.winch_gear)])
	return {
		"medium": main._medium_level, "tick": g.tick_count, "in_vacuum": g.in_vacuum,
		"grid_counts": grid_counts,
		"cells": Marshalls.raw_to_base64(g.cells), "life": Marshalls.raw_to_base64(g.life),
		"steam_dir": Marshalls.raw_to_base64(g.steam_dir), "temp": Marshalls.raw_to_base64(g.temp.to_byte_array()),
		"sample": [snappedf(g.get_temp(30, 80), 0.01), int(g.get_cell(30, 80))],
		"bodies": bodies, "platforms": platforms, "ground_mat": main.rigid.get_floor_material(),
		"motors": motors, "gears": gears, "wires": wires, "switches": switches, "batteries": batteries, "magnets": magnets,
	}


func _snap_equal(a: Dictionary, b: Dictionary) -> bool:
	return JSON.stringify(a) == JSON.stringify(b)


func _snap_diff(a: Dictionary, b: Dictionary) -> String:
	var out: Array = []
	for k in a.keys():
		if JSON.stringify(a[k]) != JSON.stringify(b.get(k)):
			out.append(String(k))
	return ", ".join(out)


func _test_save_load_slots() -> void:
	print("[27] save/load 3 slots (alpha.4)")
	for s in range(1, 4):
		SaveSystem.delete_slot(s)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	# 슬롯 1: 크레인 프리셋 + 100틱 (격자·강체·기계가 모두 변한 시점)
	main._on_preset_selected(5)
	for i in range(100):
		main._simulate_tick()
	main.grid.set_cell(30, 80, Materials.SAND)
	main.grid.set_temp(30, 80, 123.0)
	var snap1: Dictionary = _snapshot_main(main)
	var res1 = main._save_slot(1)
	check(bool(res1.get("ok", false)), "슬롯 1 저장 성공", str(res1.get("message", "")))
	var path1 := SaveSystem.slot_path(1)
	check(path1.ends_with("slot_1.json") and FileAccess.file_exists(path1), "저장 파일: user://saves/slot_1.json", ProjectSettings.globalize_path(path1))
	var f1 := FileAccess.open(path1, FileAccess.READ)
	var parsed = JSON.parse_string(f1.get_as_text())
	f1.close()
	check(typeof(parsed) == TYPE_DICTIONARY and parsed.has("grid") and parsed.has("rigid") and parsed.has("machines") and parsed.has("medium") and parsed.has("saved_at"), "저장 JSON에 격자·강체·기계·매질·시각 포함")
	# 슬롯 2: 구리 냄비 프리셋
	main._on_preset_selected(1)
	for i in range(30):
		main._simulate_tick()
	var snap2: Dictionary = _snapshot_main(main)
	var res2 = main._save_slot(2)
	check(bool(res2.get("ok", false)) and FileAccess.file_exists(SaveSystem.slot_path(2)), "슬롯 2 저장 성공")
	# 슬롯 3: 증류 프리셋 + 매질 옅은 공기
	main._on_preset_selected(4)
	main._select_medium(Medium.Level.THIN, false)
	for i in range(20):
		main._simulate_tick()
	var snap3: Dictionary = _snapshot_main(main)
	var res3 = main._save_slot(3)
	check(bool(res3.get("ok", false)) and FileAccess.file_exists(SaveSystem.slot_path(3)), "슬롯 3 저장 성공")
	check(FileAccess.file_exists(SaveSystem.slot_path(1)) and FileAccess.file_exists(SaveSystem.slot_path(2)) and FileAccess.file_exists(SaveSystem.slot_path(3)), "슬롯 1·2·3 파일이 따로 존재")
	# 슬롯 1 불러오기 → 저장 시점과 정합
	var l1 = main._load_slot(1)
	check(bool(l1.get("ok", false)), "슬롯 1 불러오기 성공", str(l1.get("message", "")))
	var after1: Dictionary = _snapshot_main(main)
	check(_snap_equal(snap1, after1), "슬롯 1 왕복 정합: 격자(종류·온도·수명·방향)·매질·강체·기계 상태 일치", _snap_diff(snap1, after1))
	check(main.machines.motors.size() == 1 and int(main.machines.motors[0].mode) == MachineWorld.MOTOR_POWERED and main.machines.gears.size() == 3 and main.machines.magnets.size() == 1, "슬롯 1: 모터·기어·전자석 구성 복원")
	# 슬롯 2·3 불러오기
	var l2 = main._load_slot(2)
	var after2: Dictionary = _snapshot_main(main)
	check(bool(l2.get("ok", false)) and _snap_equal(snap2, after2), "슬롯 2 왕복 정합", _snap_diff(snap2, after2))
	var l3 = main._load_slot(3)
	var after3: Dictionary = _snapshot_main(main)
	check(bool(l3.get("ok", false)) and _snap_equal(snap3, after3), "슬롯 3 왕복 정합", _snap_diff(snap3, after3))
	check(main._medium_level == Medium.Level.THIN and not main.grid.in_vacuum, "슬롯 3: 매질 설정(옅은 공기) 복원")
	# 불러온 뒤 시뮬레이션이 이어지는지
	var tick_before: int = main.grid.tick_count
	for i in range(10):
		main._simulate_tick()
	check(main.grid.tick_count == tick_before + 10, "불러온 뒤 격자 시뮬레이션 계속 진행")
	# 다시 슬롯 1 불러와 다음 틱에 크레인이 이어 동작하는지
	main._load_slot(1)
	for i in range(3):
		main._simulate_tick()
	check(main.machines.gears[2].driven and _near(main.machines.gears[2].ratio, 0.375, 0.001) and main.machines.magnets[0].attached != null and bool(main.machines.magnets[0].powered), "슬롯 1: 불러온 크레인이 다음 틱에도 동작(기어비 0.375·전자석 다시 붙잡음)", "ratio=%.3f attached=%s" % [float(main.machines.gears[2].ratio), str(main.machines.magnets[0].attached != null)])
	# 예외: 빈 슬롯 / 손상된 파일
	SaveSystem.delete_slot(2)
	var l_empty = main._load_slot(2)
	check(not bool(l_empty.get("ok", true)), "예외: 빈 슬롯 불러오기 → 실패 안내", str(l_empty.get("message", "")))
	var fw := FileAccess.open(SaveSystem.slot_path(3), FileAccess.WRITE)
	fw.store_string("{ broken json")
	fw.close()
	var l_bad = main._load_slot(3)
	check(not bool(l_bad.get("ok", true)), "예외: 손상된 슬롯 파일 → 실패 안내", str(l_bad.get("message", "")))
	check(main.grid != null and main.rigid != null and main.machines != null and main.machines.gears.size() == 3, "예외: 손상 파일 실패 후에도 앱 상태 유지")
	var info1: Dictionary = SaveSystem.slot_info(1)
	check(bool(info1.exists) and str(info1.summary).contains("입자") and str(info1.saved_at) != "", "슬롯 정보: 저장 시각·요약 표시", str(info1.summary))
	for s in range(1, 4):
		SaveSystem.delete_slot(s)
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 28 기계·저장 UI (alpha.4)

func _test_machine_ui() -> void:
	print("[28] machine & save UI (alpha.4)")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.size = Vector2(1280, 720)
	main._apply_layout()
	await process_frame
	check(main._tab_buttons.has("machine") and main._tab_buttons["machine"].text == "기계·전기", "기계·전기 탭 버튼 존재")
	check(main._tool_ids_by_tab["machine"].size() == 10, "기계·전기 탭 도구 10종", str(main._tool_ids_by_tab["machine"].size()))
	main._on_tab_pressed("machine")
	await process_frame
	check(main._tool_buttons.has("gear_s") and main._tool_buttons.has("gear_m") and main._tool_buttons.has("gear_l") and main._tool_buttons.has("motor_cont") and main._tool_buttons.has("motor_servo") and main._tool_buttons.has("motor_power") and main._tool_buttons.has("wire") and main._tool_buttons.has("battery") and main._tool_buttons.has("switch") and main._tool_buttons.has("magnet"), "기계 탭 버튼 10개 생성")
	# 배치 도구
	main._select_tool("gear_s")
	main._on_pointer_pressed(Vector2(40, 40))
	main._on_pointer_released(Vector2(40, 40))
	main._select_tool("gear_m")
	main._on_pointer_pressed(Vector2(52.8, 40))
	main._on_pointer_released(Vector2(52.8, 40))
	main._select_tool("motor_cont")
	main._on_pointer_pressed(Vector2(40, 40))
	main._on_pointer_released(Vector2(40, 40))
	main._select_tool("battery")
	main._on_pointer_pressed(Vector2(20, 70))
	main._on_pointer_released(Vector2(20, 70))
	main._select_tool("switch")
	main._on_pointer_pressed(Vector2(50, 70))
	main._on_pointer_released(Vector2(50, 70))
	main._select_tool("magnet")
	main._on_pointer_pressed(Vector2(80, 70))
	main._on_pointer_released(Vector2(80, 70))
	check(main.machines.gears.size() == 2 and main.machines.motors.size() == 1 and main.machines.magnets.size() == 1 and main.machines.batteries.size() == 1 and main.machines.switches.size() == 1, "기계 탭 도구로 기어·모터·전지·스위치·전자석 배치")
	# 전선 두 번 탭
	main._select_tool("wire")
	main._on_pointer_pressed(Vector2(20, 70))
	main._on_pointer_released(Vector2(20, 70))
	check(main._wire_pending and main._canvas.wire_preview_active, "전선 도구: 첫 탭에서 시작점 대기")
	main._on_pointer_pressed(Vector2(50, 70))
	main._on_pointer_released(Vector2(50, 70))
	check(not main._wire_pending and main.machines.wires.size() == 1, "전선 도구: 두 번째 탭으로 전선 연결")
	var w0: Dictionary = main.machines.wires[0]
	check(String(w0.get("a_kind", "")) == "battery" and String(w0.get("b_kind", "")) == "switch", "전선 끝점이 전지·스위치에 링크됨", "%s→%s" % [str(w0.get("a_kind", "")), str(w0.get("b_kind", ""))])
	main._on_pointer_pressed(Vector2(50, 70))
	main._on_pointer_released(Vector2(50, 70))
	main._on_pointer_pressed(Vector2(80, 70))
	main._on_pointer_released(Vector2(80, 70))
	check(main.machines.wires.size() == 2, "전선 도구: 스위치→전자석 연결")
	# 스위치 도구 토글
	var closed0: bool = main.machines.switches[0].closed
	main._select_tool("switch")
	main._on_pointer_pressed(Vector2(50, 70))
	main._on_pointer_released(Vector2(50, 70))
	check(main.machines.switches[0].closed != closed0, "스위치 도구: 기존 스위치 탭 → ON/OFF 토글")
	main._simulate_tick()
	check(bool(main.machines.magnets[0].powered) == bool(main.machines.switches[0].closed), "스위치 상태 = 전자석 통전 상태")
	# 집기 → 기계 계기판
	main._on_tab_pressed("rigid")
	main._select_tool("pick")
	main._on_pointer_pressed(Vector2(80, 70))
	await process_frame
	check(not main._selected_machine.is_empty() and String(main._selected_machine.get("kind", "")) == "magnet", "집기로 전자석 선택")
	check(main._machine_panel.visible and not main._energy_panel.visible, "기계 계기판 표시(에너지 계기판은 닫힘)")
	var desc: Dictionary = main.machines.describe(main._selected_machine)
	var desc_txt: String = str(desc.get("lines", []))
	check(desc_txt.contains("코일") and desc_txt.contains("통전") and desc_txt.contains("턴"), "전자석 계기판: 코일 턴수·통전 상태 표시")
	var turns0: int = int(main.machines.magnets[0].turns)
	main._on_machine_action("coil_inc")
	check(int(main.machines.magnets[0].turns) == mini(turns0 + 10, 100), "전자석 계기판: 턴 +10")
	main._on_machine_action("coil_max")
	check(int(main.machines.magnets[0].turns) == 100, "전자석 계기판: 100턴 버튼")
	main._on_machine_action("coil_min")
	check(int(main.machines.magnets[0].turns) == 10, "전자석 계기판: 10턴 버튼")
	main._on_machine_action("coil_dec")
	check(int(main.machines.magnets[0].turns) == 10, "전자석 계기판: 10턴 아래로 내려가지 않음")
	main._on_pointer_released(Vector2(80, 70))
	# 모터 선택(같은 자리 기어보다 모터 우선)
	main._on_pointer_pressed(Vector2(40, 40))
	check(not main._selected_machine.is_empty() and String(main._selected_machine.get("kind", "")) == "motor", "집기로 모터 선택(같은 자리 기어보다 모터 우선)", str(main._selected_machine))
	var rpm0: float = float(main.machines.motors[0].rpm)
	main._on_machine_action("speed_inc")
	check(float(main.machines.motors[0].rpm) > rpm0, "모터 계기판: 속도 +")
	main._on_machine_action("torque_inc")
	check(float(main.machines.motors[0].torque) > 1.0, "모터 계기판: 토크 +")
	var dir0: int = int(main.machines.motors[0].direction)
	main._on_machine_action("dir_toggle")
	check(int(main.machines.motors[0].direction) == -dir0, "모터 계기판: 방향 전환")
	var motor_txt: String = str(main.machines.describe(main._selected_machine).get("lines", []))
	check(motor_txt.contains("RPM") and motor_txt.contains("토크"), "모터 계기판: RPM·토크 표시")
	main._on_pointer_released(Vector2(40, 40))
	# 기어 선택 → RPM·기어비 표시
	main._simulate_tick()
	main._on_pointer_pressed(Vector2(52.8, 40))
	check(not main._selected_machine.is_empty() and String(main._selected_machine.get("kind", "")) == "gear", "집기로 기어 선택", str(main._selected_machine))
	var gear_txt: String = str(main.machines.describe(main._selected_machine).get("lines", []))
	check(gear_txt.contains("RPM") and gear_txt.contains("기어비") and gear_txt.contains("토크"), "기어 계기판: RPM·기어비·토크 표시")
	main._on_pointer_released(Vector2(52.8, 40))
	# 가로 화면: 기계 계기판·저장 대화상자가 캔버스 안에 들어온다
	main._set_tools_open(true, false)
	main._set_settings_open(true, false)
	await process_frame
	await process_frame
	main._on_pointer_pressed(Vector2(80, 70))
	await process_frame
	var holder: Rect2 = main._canvas_holder.get_global_rect()
	var mrect: Rect2 = main._machine_panel.get_global_rect()
	check(mrect.position.x >= holder.position.x - 0.5 and mrect.end.x <= holder.end.x + 0.5 and mrect.end.y <= holder.end.y + 0.5, "가로: 기계 계기판이 캔버스 안에 들어옴", "panel=%s holder=%s" % [str(mrect), str(holder)])
	main._on_pointer_released(Vector2(80, 70))
	main._on_save_dialog_pressed()
	await process_frame
	check(main._save_dialog.visible and main._slot_labels.size() == 3, "저장 대화상자 열림(슬롯 3줄)")
	var drect: Rect2 = main._save_dialog.get_global_rect()
	check(drect.position.x >= holder.position.x - 0.5 and drect.end.x <= holder.end.x + 0.5 and drect.position.y >= holder.position.y - 0.5 and drect.end.y <= holder.end.y + 0.5, "가로: 저장 대화상자가 캔버스 안에 들어옴", "dialog=%s holder=%s" % [str(drect), str(holder)])
	main._on_slot_save_pressed(1)
	await process_frame
	check(FileAccess.file_exists(SaveSystem.slot_path(1)) and main._slot_labels[0].text.contains("슬롯 1") and not main._slot_labels[0].text.contains("비어 있음"), "UI 저장 버튼: 슬롯 1 저장 + 라벨 갱신", main._slot_labels[0].text)
	main._on_slot_load_pressed(1)
	await process_frame
	check(not main._save_dialog.visible, "UI 불러오기 버튼: 불러온 뒤 대화상자 닫힘")
	SaveSystem.delete_slot(1)
	# 탭·버튼 겹침 확인 (가로)
	check(_rect_inside(main._tab_buttons["machine"].get_global_rect(), main._tools_drawer.get_global_rect()), "가로: 기계·전기 탭이 도구 서랍 안에 들어옴")
	check(not _rect_overlap(main._tab_buttons["machine"].get_global_rect(), main._tool_scroll.get_global_rect()), "가로: 기계·전기 탭과 도구 목록이 겹치지 않음")
	check(_rect_inside(main._save_button.get_global_rect(), main._settings_drawer.get_global_rect()), "가로: 저장·불러오기 버튼이 설정 서랍 안에 있음")
	# 세로 화면
	main.size = Vector2(720, 1280)
	main._apply_layout()
	await process_frame
	await process_frame
	main._on_tab_pressed("machine")
	await process_frame
	check(main._is_portrait and _rect_inside(main._tab_buttons["machine"].get_global_rect(), main._tools_drawer.get_global_rect()), "세로: 기계·전기 탭이 도구 서랍 안에 들어옴")
	check(not _rect_overlap(main._tab_buttons["machine"].get_global_rect(), main._tool_scroll.get_global_rect()), "세로: 기계·전기 탭과 도구 목록이 겹치지 않음")
	check(_rect_inside(main._save_button.get_global_rect(), main.get_global_rect()), "세로: 저장·불러오기 버튼이 화면 안에 있음")
	check(main._tool_grid.columns == 2, "세로: 기계 탭 도구 2열(큼직한 버튼)")
	# 세로에서 계기판·대화상자 크기 확인
	main._on_pointer_pressed(Vector2(80, 70))
	await process_frame
	var holder2: Rect2 = main._canvas_holder.get_global_rect()
	var mrect2: Rect2 = main._machine_panel.get_global_rect()
	check(mrect2.position.x >= holder2.position.x - 0.5 and mrect2.end.x <= holder2.end.x + 0.5 and mrect2.end.y <= holder2.end.y + 0.5, "세로: 기계 계기판이 캔버스 안에 들어옴", "panel=%s holder=%s" % [str(mrect2), str(holder2)])
	main._on_pointer_released(Vector2(80, 70))
	main._on_save_dialog_pressed()
	await process_frame
	var drect2: Rect2 = main._save_dialog.get_global_rect()
	check(drect2.position.x >= holder2.position.x - 0.5 and drect2.end.x <= holder2.end.x + 0.5 and drect2.position.y >= holder2.position.y - 0.5 and drect2.end.y <= holder2.end.y + 0.5, "세로: 저장 대화상자가 캔버스 안에 들어옴", "dialog=%s holder=%s" % [str(drect2), str(holder2)])
	main._on_save_dialog_close()
	# 도구 버튼이 도구 서랍 너비를 넘지 않는지
	for id in main._tool_buttons.keys():
		var br: Rect2 = main._tool_buttons[id].get_global_rect()
		if br.end.x > main._tools_drawer.get_global_rect().end.x + 0.5:
			check(false, "세로: 도구 버튼이 도구 서랍 밖으로 넘침", id)
			break
	check(true, "세로: 기계 탭 도구 버튼이 도구 서랍 안에 들어옴")
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 29 전체 지우기 (alpha.5)

func _test_clear_all() -> void:
	print("[29] clear all")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.paused = true
	await process_frame
	await process_frame
	main.paused = true
	main.size = Vector2(1280, 720)
	main._apply_layout()
	main._on_preset_selected(4)
	for i in range(10):
		main._simulate_tick()
	main._on_tab_pressed("machine")
	main._select_tool("motor_cont")
	main._on_pointer_pressed(Vector2(20, 20))
	main._on_pointer_released(Vector2(20, 20))
	main._select_tool("battery")
	main._on_pointer_pressed(Vector2(40, 20))
	main._on_pointer_released(Vector2(40, 20))
	main._on_tab_pressed("rigid")
	main._select_tool("box")
	main._on_pointer_pressed(Vector2(60, 20))
	main._on_pointer_released(Vector2(60, 20))
	main._select_tool("floor")
	main._on_pointer_pressed(Vector2(20, 100))
	main._on_pointer_dragged(Vector2(60, 100), Vector2(40, 0))
	main._on_pointer_released(Vector2(60, 100))
	var has_before: bool = main.grid.active_count > 0 and main.rigid.get_dynamic_count() >= 1 and main.rigid.get_static_rects().size() >= 2 and main.machines.motors.size() == 1 and main.machines.batteries.size() == 1
	check(has_before, "전체 지우기 전: 입자·강체·플랫폼·기계 있음", "입자 %d·강체 %d·기계 %d" % [main.grid.active_count, main.rigid.get_dynamic_count(), main.machines.motors.size()])
	main._on_clear_all_pressed()
	await process_frame
	check(main._clear_dialog.visible, "전체 지우기 확인 대화상자 열림")
	main._on_clear_cancel()
	await process_frame
	check(not main._clear_dialog.visible, "취소하면 대화상자 닫힘")
	check(main.grid.active_count > 0 and main.rigid.get_dynamic_count() >= 1 and main.machines.motors.size() == 1, "취소하면 내용 그대로 유지")
	main._on_clear_all_pressed()
	await process_frame
	check(main._clear_dialog.visible, "다시 열면 확인 대화상자 표시")
	main._on_clear_confirm()
	await process_frame
	check(not main._clear_dialog.visible, "확인하면 대화상자 닫힘")
	check(main.grid.active_count == 0 and _count(main.grid, Materials.WATER) == 0 and _count(main.grid, Materials.COPPER) == 0, "전체 지우기: 원소 격자 비움", "active=%d" % main.grid.active_count)
	check(main.rigid.get_dynamic_count() == 0 and main.rigid.get_bodies().size() == 0, "전체 지우기: 강체 비움")
	check(main.rigid.get_static_rects().size() == 1, "전체 지우기: 플랫폼까지 비우고 영구 바닥만 남음", str(main.rigid.get_static_rects().size()))
	check(main.machines.motors.size() == 0 and main.machines.gears.size() == 0 and main.machines.wires.size() == 0 and main.machines.batteries.size() == 0 and main.machines.switches.size() == 0 and main.machines.magnets.size() == 0, "전체 지우기: 기계(모터·기어·전선·전지·스위치·전자석) 비움")
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 30 화면 모드 320×240 (alpha.5)

func _test_screen_modes() -> void:
	print("[30] screen modes (160×120 ↔ 320×240)")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.paused = true
	await process_frame
	await process_frame
	main.paused = true
	main.size = Vector2(1280, 720)
	main._apply_layout()
	check(main._screen_mode == 0 and main.grid.w == 160 and main.grid.h == 120 and _near(main.grid.cell_size, 1.0, 0.001), "기본 모드 160×120 (칸 1.0)")
	check(main._mode_buttons.size() == 2 and main._mode_buttons[0].button_pressed, "화면 크기 버튼 2종(기본 선택)")
	# 160에서 물을 칠한 뒤 320으로 전환 → 칸이 4배로 이어짐
	main._select_tool("mat_%d" % Materials.WATER)
	main._on_pointer_pressed(Vector2(30, 30))
	main._on_pointer_released(Vector2(30, 30))
	var w160: int = _count(main.grid, Materials.WATER)
	main._on_screen_mode_pressed(1)
	await process_frame
	check(main._screen_mode == 1 and main.grid.w == 320 and main.grid.h == 240, "넓은 정밀 320×240 전환")
	check(_near(main.grid.cell_size, 0.5, 0.001) and main.grid.thermal_every == 3 and main.grid.cw == 8, "320×240: 입자 절반 크기·온도 주기 3틱·8×8 청크", "cell=%.2f every=%d cw=%d" % [main.grid.cell_size, main.grid.thermal_every, main.grid.cw])
	check(main.ca_texture.get_width() == 320 and main.ca_texture.get_height() == 240 and main.ca_image.get_width() == 320 and main.ca_image.get_height() == 240, "320×240: 캔버스 텍스처·이미지도 320×240")
	check(main._mode_buttons[1].button_pressed and not main._mode_buttons[0].button_pressed, "화면 크기 버튼: 320×240 선택 표시")
	check(_count(main.grid, Materials.WATER) >= w160 * 3, "전환 시 160→320 내용이 4배 칸으로 이어짐", "%d → %d" % [w160, _count(main.grid, Materials.WATER)])
	# 320에서 붓칠: 월드 (40,30) → 격자 (80,60)
	main.grid.clear()
	main._select_tool("mat_%d" % Materials.SAND)
	main._on_pointer_pressed(Vector2(40, 30))
	main._on_pointer_released(Vector2(40, 30))
	check(main.grid.get_cell(80, 60) == Materials.SAND and main.grid.get_cell(81, 61) == Materials.SAND, "320×240: 월드 (40,30) 붓이 절반 크기 격자 (80,60)에 칠해짐")
	check(_count(main.grid, Materials.SAND) > 20, "320×240: 붓 반경만큼 세밀하게 칠해짐", str(_count(main.grid, Materials.SAND)))
	# 320×240 증류: 같은 장면이 4배 격자에서 동작
	main._on_preset_selected(4)
	check(main.grid.w == 320 and main.grid.h == 240, "320 모드에서 프리셋도 320×240 유지")
	var g = main.grid
	check(_count(g, Materials.WATER) > 1000 and _count(g, Materials.GLASS) > 600 and _count(g, Materials.ICE) > 150 and _count(g, Materials.HEATER) > 120, "320×240 증류 프리셋: 물·유리·얼음·히터 4배 배치", "water=%d glass=%d ice=%d heater=%d" % [_count(g, Materials.WATER), _count(g, Materials.GLASS), _count(g, Materials.ICE), _count(g, Materials.HEATER)])
	var riser := 0
	var cond := 0
	var beaker := 0
	for i in range(1200):
		main._simulate_tick()
		if i % 10 == 0:
			riser = maxi(riser, _count_region(g, Materials.STEAM, 74, 79, 148, 180))
			cond = maxi(cond, _count_region(g, Materials.STEAM, 112, 200, 148, 194))
			beaker = maxi(beaker, _count_region(g, Materials.WATER, 200, 248, 202, 224))
	check(riser > 0, "320×240 증류: 증기가 상승관을 타고 올라감", "riser=%d" % riser)
	check(cond > 0, "320×240 증류: 증기가 기울어진 냉각관까지 흐름", "cond=%d" % cond)
	check(beaker >= 100, "320×240 증류: 응결한 물이 반대쪽 비커에 모임", "beaker=%d" % beaker)
	check(_count_region(g, Materials.WATER, 0, 319, 226, 229) <= 40, "320×240 증류: 관 밖 바닥에 고인 물 거의 없음", str(_count_region(g, Materials.WATER, 0, 319, 226, 229)))
	# 320×240 열전도: 구리 vs 나무
	main._perform_clear_all()
	main._select_medium(2, false)
	var gh = main.grid
	for y in range(150, 180):
		for x in range(100, 140):
			gh.set_cell(x, y, Materials.COPPER)
	for x in range(100, 140):
		for y in range(180, 184):
			gh.set_cell(x, y, Materials.HEATER)
	for y in range(150, 180):
		for x in range(150, 190):
			gh.set_cell(x, y, Materials.WOOD)
	for x in range(150, 190):
		for y in range(180, 184):
			gh.set_cell(x, y, Materials.HEATER)
	for i in range(40):
		main._simulate_tick()
	var cu_t: float = gh.get_temp(120, 176)
	var wood_t: float = gh.get_temp(170, 176)
	check(cu_t > 60.0, "320×240 열전도: 히터 위 구리가 뜨거워짐", "%.1f°C" % cu_t)
	check(cu_t > wood_t * 1.5, "320×240 열전도: 구리가 나무보다 열을 잘 옮김", "구리 %.1f / 나무 %.1f" % [cu_t, wood_t])
	# 다시 160으로 전환하면 내용이 160×120으로 돌아온다
	main._on_screen_mode_pressed(0)
	await process_frame
	check(main._screen_mode == 0 and main.grid.w == 160 and main.grid.h == 120 and main.ca_texture.get_width() == 160, "320→160 전환: 격자·텍스처 160×120 복귀")
	check(_count(main.grid, Materials.COPPER) > 100, "160 복귀 시 내용 유지(구리 블록)", str(_count(main.grid, Materials.COPPER)))
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 31 그린 중력 물체 (alpha.5)

func _test_gravity_draw() -> void:
	print("[31] gravity object drawing")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.paused = true
	await process_frame
	await process_frame
	main.paused = true
	main.size = Vector2(1280, 720)
	main._apply_layout()
	check(main._draw_mode == 0, "기본 그리기 방식: 고정 벽")
	main._set_tools_open(true, false)
	main._on_draw_mode_pressed(1)
	check(main._draw_mode == 1 and main._draw_mode_buttons[1].button_pressed, "그리기 방식: 중력 물체 선택")
	main._on_tab_pressed("metals")
	main._select_tool("mat_%d" % Materials.IRON)
	main._on_draw_mode_pressed(0)
	main._select_medium(Medium.Level.NORMAL, false)
	main._on_pointer_pressed(Vector2(30, 20))
	main._on_pointer_released(Vector2(30, 20))
	check(main.rigid.get_dynamic_count() == 0 and _count(main.grid, Materials.IRON) > 0, "고정 벽 모드: 그린 철이 격자 벽으로 남음")
	main._perform_clear_all()
	# 중력 물체: 철 막대를 그리면 터치를 뗄 때 강체 1개
	main._on_draw_mode_pressed(1)
	main._on_pointer_pressed(Vector2(60, 24))
	for i in range(1, 8):
		main._on_pointer_dragged(Vector2(60 + i * 2.0, 24), Vector2(2, 0))
	main._on_pointer_released(Vector2(74, 24))
	check(main.rigid.get_dynamic_count() == 1, "중력 물체: 그린 픽셀 덩어리가 강체 1개로 변환", str(main.rigid.get_dynamic_count()))
	if main.rigid.get_dynamic_count() >= 1:
		var body = main.rigid.get_bodies()[0]
		var binfo: Dictionary = body.get_meta("info")
		check(String(binfo.shape) == "blob" and binfo.pixels.size() >= 20, "그린 구조물: blob 강체·픽셀 보존", "px=%d" % binfo.pixels.size())
		check(int(binfo.material) == RigidWorld.IRON and _count(main.grid, Materials.IRON) == 0, "그린 철 픽셀은 격자에서 빠져 강체로 변환")
		var y0: float = body.position.y
		for f in range(420):
			if f % 2 == 0:
				main._simulate_tick()
			await physics_frame
		check(body.position.y > y0 + 30.0, "그린 중력 물체가 중력으로 떨어짐", "y %.1f → %.1f" % [y0, body.position.y])
		var info_b: Dictionary = body.get_meta("info")
		check(body.position.y + float(info_b.half_height) <= 116.5, "그린 중력 물체가 바닥과 충돌해 그 위에 멈춤", "bottom=%.1f" % (body.position.y + float(info_b.half_height)))
		check(body.linear_velocity.length() < 6.0, "충돌 후 속도가 거의 0", "v=%.2f" % body.linear_velocity.length())
		# 저장·불러오기 왕복
		var px_n: int = binfo.pixels.size()
		var res_s = main._save_slot(3)
		check(bool(res_s.get("ok", false)), "그린 구조물 저장 성공")
		main._perform_clear_all()
		check(main.rigid.get_dynamic_count() == 0, "지운 뒤 강체 0")
		var res_l = main._load_slot(3)
		check(bool(res_l.get("ok", false)) and main.rigid.get_dynamic_count() == 1, "불러오기 후 그린 구조물 복원")
		if main.rigid.get_dynamic_count() == 1:
			var lb = main.rigid.get_bodies()[0]
			var linfo: Dictionary = lb.get_meta("info")
			check(String(linfo.shape) == "blob" and linfo.pixels.size() == px_n, "불러온 그린 구조물: 픽셀 수 일치", "%d vs %d" % [linfo.pixels.size(), px_n])
		SaveSystem.delete_slot(3)
	# 하나의 획으로 L자(비대칭) 나무 구조물 → 떨어지며 충돌하고 기울어진다
	main._perform_clear_all()
	main._on_draw_mode_pressed(1)
	main._select_tool("mat_%d" % Materials.WOOD)
	main._on_pointer_pressed(Vector2(100, 20))
	for i in range(1, 9):
		main._on_pointer_dragged(Vector2(100 + i * 2.0, 20), Vector2(2, 0))
	for i in range(1, 5):
		main._on_pointer_dragged(Vector2(116, 20 + i * 2.0), Vector2(0, 2))
	main._on_pointer_released(Vector2(116, 28))
	check(main.rigid.get_dynamic_count() == 1, "L자 나무 구조물 그리기 → 강체 1개")
	var moved_or_turned := false
	if main.rigid.get_dynamic_count() == 1:
		var lb2 = main.rigid.get_bodies()[0]
		for f in range(300):
			if f % 2 == 0:
				main._simulate_tick()
			await physics_frame
			if absf(lb2.rotation) > 0.02 or lb2.position.y > 60.0:
				moved_or_turned = true
		check(moved_or_turned, "비대칭 그린 구조물이 떨어지고 기울며 충돌함", "y=%.1f rot=%.2f" % [lb2.position.y, lb2.rotation])
	# 끊어진 픽셀 덩어리는 따로 분리
	var comps: Array = main._split_blob_components([[10, 10, Materials.IRON], [11, 10, Materials.IRON], [30, 10, Materials.WOOD], [31, 10, Materials.WOOD], [31, 11, Materials.WOOD]])
	check(comps.size() == 2 and comps[0].size() + comps[1].size() == 5, "끊어진 픽셀은 연결 덩어리별로 분리", "components=%d" % comps.size())
	# 중력 물체 모드라도 물·모래 같은 비고체 재질은 기존처럼 입자로 칠해진다
	main._perform_clear_all()
	main._on_draw_mode_pressed(1)
	main._select_tool("mat_%d" % Materials.SAND)
	main._on_pointer_pressed(Vector2(40, 20))
	main._on_pointer_released(Vector2(40, 20))
	check(main.rigid.get_dynamic_count() == 0 and _count(main.grid, Materials.SAND) > 0, "중력 물체 모드에서도 모래는 입자로 남음")
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 32 모양 기반 부력 (alpha.5)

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


func _dry_hull_cells(g, body) -> void:
	if body == null:
		return
	var info: Dictionary = body.get_meta("info")
	var oc: Vector2i = info.origin_cell
	for h in info.hull:
		var gx: int = oc.x + int(h[0])
		var gy: int = oc.y + int(h[1])
		if gx >= 0 and gx < g.w and gy >= 0 and gy < g.h:
			g.set_cell(gx, gy, Materials.EMPTY)


func _test_shape_buoyancy() -> void:
	print("[32] shape-based buoyancy (boat)")
	var g := CAGrid.new(160, 120)
	g.reset_rng(41)
	var host := Node2D.new()
	root.add_child(host)
	var rw = RigidWorld.new()
	host.add_child(rw)
	rw.set_grid(g)
	rw.set_medium(Medium.Level.NORMAL)
	await physics_frame
	# 수조: 벽 x 6..10, 150..154 / 물 x 10..150, y 60..115
	for y in range(40, 115):
		for x in range(6, 10):
			g.set_cell(x, y, Materials.STONE)
		for x in range(150, 154):
			g.set_cell(x, y, Materials.STONE)
	for y in range(60, 115):
		for x in range(10, 150):
			g.set_cell(x, y, Materials.WATER)
	# 1) 꽉 찬 철 덩어리 16×16 — 가라앉는다
	var chunk_cells: Array = []
	for y in range(24, 40):
		for x in range(14, 30):
			chunk_cells.append([x, y, Materials.IRON])
	var chunk = rw.spawn_blob_cells(chunk_cells)
	# 2) U자 철배(60×24, 바닥 1·벽 1): 선체 106칸(무게 826.8) vs 행 채움 1440칸 → 부력이 더 커서 뜬다
	var iron_boat = rw.spawn_blob_cells(_boat_cells(34, 49, 60, 24, 1, 1, Materials.IRON), -1.0, 0.05)
	_dry_hull_cells(g, iron_boat)
	# 3) U자 유리배(46×24, 바닥 1·벽 1): 밀도 2.5지만 속이 비어 떠오른다
	var glass_boat = rw.spawn_blob_cells(_boat_cells(100, 44, 46, 24, 1, 1, Materials.GLASS), -1.0, -0.03)
	_dry_hull_cells(g, glass_boat)
	check(chunk != null and iron_boat != null and glass_boat != null, "그린 구조물 3개(쇠덩어리·철배·유리배) 생성")
	if chunk == null or iron_boat == null or glass_boat == null:
		host.queue_free()
		return
	var ih: Dictionary = iron_boat.get_meta("info")
	check(ih.hull.size() > ih.pixels.size() * 5, "철배 모양: 선체 픽셀보다 행 채움(선체+공기실)이 훨씬 큼", "pixels=%d hull=%d" % [ih.pixels.size(), ih.hull.size()])
	var glass_h: Dictionary = glass_boat.get_meta("info")
	check(glass_h.cavity_set.size() > 0, "U자 모양 안쪽 공기실(캐비티) 인식", str(glass_h.cavity_set.size()))
	var min_iron_y := 999.0
	var max_iron_y := -999.0
	for f in range(480):
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame
		if f >= 120:
			min_iron_y = minf(min_iron_y, iron_boat.position.y)
			max_iron_y = maxf(max_iron_y, iron_boat.position.y)
	check(chunk.position.y > 100.0, "꽉 찬 철 덩어리는 물에 가라앉음", "y=%.1f" % chunk.position.y)
	check(iron_boat.position.y < 80.0 and iron_boat.position.y > 35.0, "U자 철배는 물에 뜸(속이 빈 공기실이 물을 밀어냄)", "y=%.1f" % iron_boat.position.y)
	check(iron_boat.position.y + float(ih.half_height) < 110.0, "뜬 철배는 바닥에 닿지 않음", "bottom=%.1f" % (iron_boat.position.y + float(ih.half_height)))
	check(int(ih.flooded) == 0, "뜬 철배 공기실은 마른 상태", "flooded=%d" % int(ih.flooded))
	check(float(ih.submerged) > 0.4 and float(ih.submerged) < 0.8, "뜬 철배의 잠긴 비율이 부력 평형 범위", "%.2f" % float(ih.submerged))
	check(glass_boat.position.y < 80.0 and glass_boat.position.y > 25.0, "U자 유리배도 물에 뜸", "y=%.1f" % glass_boat.position.y)
	check(max_iron_y - min_iron_y > 0.02 or absf(iron_boat.rotation) < 0.05, "철배가 물 위에서 출렁이며 기울기가 바로잡힘", "y %.2f~%.2f rot=%.3f" % [min_iron_y, max_iron_y, iron_boat.rotation])
	# 4) 배 침수: 손으로 꾹 눌러 뱃전을 계속 잠그면 물이 서서히 차오르고, 놓으면 부력을 잃고 가라앉는다
	var y_before: float = iron_boat.position.y
	var hold_y: float = y_before + 13.0
	var flooded_mid := 0
	for f in range(60):
		iron_boat.position.y = hold_y
		iron_boat.linear_velocity = Vector2.ZERO
		iron_boat.angular_velocity = 0.0
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame
		if f == 40:
			flooded_mid = int(ih.flooded)
	check(flooded_mid > 0 and flooded_mid < int(ih.cavity_set.size()), "눌러 잠그면 공기실이 한 번에 아니라 서서히 찬다", "중간 flooded=%d / %d" % [flooded_mid, int(ih.cavity_set.size())])
	for f in range(360):
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame
	check(int(ih.flooded) > 200, "뱃전이 잠기면 공기실에 물이 넘쳐 침수", "flooded=%d" % int(ih.flooded))
	check(iron_boat.position.y > y_before + 15.0, "침수한 철배는 부력을 잃고 가라앉음", "y %.1f → %.1f" % [y_before, iron_boat.position.y])
	host.queue_free()
	await process_frame
	# 5) 무게 중심이 한쪽으로 쏠린 철배 → 한쪽으로 기운 채 뜬다 (별도 수조)
	var g2 := CAGrid.new(160, 120)
	g2.reset_rng(43)
	var host2 := Node2D.new()
	root.add_child(host2)
	var rw2 = RigidWorld.new()
	host2.add_child(rw2)
	rw2.set_grid(g2)
	rw2.set_medium(Medium.Level.NORMAL)
	await physics_frame
	for y in range(40, 115):
		for x in range(6, 10):
			g2.set_cell(x, y, Materials.STONE)
		for x in range(150, 154):
			g2.set_cell(x, y, Materials.STONE)
	for y in range(60, 115):
		for x in range(10, 150):
			g2.set_cell(x, y, Materials.WATER)
	var asym_cells: Array = _boat_cells(50, 50, 60, 24, 1, 1, Materials.IRON)
	# 왼쪽 뱃전 위에 추가 철 블록(2×4칸)을 얹어 무게 중심을 왼쪽으로 옮긴다
	for y in range(46, 50):
		for x in range(50, 52):
			asym_cells.append([x, y, Materials.IRON])
	var asym_boat = rw2.spawn_blob_cells(asym_cells)
	_dry_hull_cells(g2, asym_boat)
	check(asym_boat != null, "비대칭 철배 생성")
	if asym_boat != null:
		var ah: Dictionary = asym_boat.get_meta("info")
		for f in range(420):
			if f % 2 == 0:
				rw2.apply_to_grid(g2)
				g2.tick()
				rw2.interact_with_grid(g2)
			await physics_frame
		check(absf(asym_boat.rotation) > 0.02 and asym_boat.position.y < 90.0, "무게 중심이 쏠린 철배는 한쪽으로 기울어 뜸", "rot=%.3f y=%.1f flood=%d" % [asym_boat.rotation, asym_boat.position.y, int(ah.flooded)])
	host2.queue_free()
	await process_frame
	await process_frame


	await process_frame
	await process_frame


# ---------------------------------------------------------------- 33 서랍 토글·터치 크기 (alpha.5)

func _all_buttons(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is Button:
			out.append(c)
		_all_buttons(c, out)


func _test_drawers_and_touch() -> void:
	print("[33] drawer toggles & touch sizes")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.paused = true
	await process_frame
	await process_frame
	main.paused = true
	main.size = Vector2(1280, 720)
	main._apply_layout()
	await process_frame
	check(main._tools_open and main._tools_drawer.visible and not main._settings_open and not main._settings_drawer.visible, "처음: 도구 서랍 열림·설정 서랍 닫힘")
	main._toggle_tools_drawer()
	await process_frame
	check(not main._tools_open and not main._tools_drawer.visible and not main._tools_button.button_pressed, "🛠 도구 접기")
	main._toggle_tools_drawer()
	await process_frame
	check(main._tools_open and main._tools_drawer.visible and main._tools_button.button_pressed, "🛠 도구 펼치기")
	main._toggle_settings_drawer()
	await process_frame
	check(main._settings_open and main._settings_drawer.visible and main._settings_button.button_pressed, "⚙ 설정 펼치기")
	main._toggle_settings_drawer()
	await process_frame
	check(not main._settings_open and not main._settings_drawer.visible and not main._settings_button.button_pressed, "⚙ 설정 접기")
	# 왼쪽 서랍 구성
	main._set_settings_open(true, false)
	main._set_tools_open(true, false)
	await process_frame
	await process_frame
	var srect: Rect2 = main._settings_drawer.get_global_rect()
	check(_rect_inside(main._pause_button.get_global_rect(), srect) and _rect_inside(main._step_button.get_global_rect(), srect), "설정 서랍: 일시정지·한 틱 버튼")
	check(main._speed_buttons.size() == 4 and main._medium_buttons.size() == 4 and main._mode_buttons.size() == 2, "설정 서랍: 배속 4·매질 4·화면 크기 2 버튼")
	check(main._preset_option.item_count == 8 and main._preset_option.item_count >= 8, "설정 서랍: 프리셋 8종(철배·모래 침식 포함)", str(main._preset_option.item_count))
	check(_rect_inside(main._save_button.get_global_rect(), srect) and _rect_inside(main._clear_button.get_global_rect(), srect), "설정 서랍: 저장·불러오기·전체 지우기 버튼")
	for i in range(main._mode_buttons.size()):
		check(main._mode_buttons[i].get_global_rect().size.y >= 40.0, "화면 크기 버튼 터치 높이 40 이상", "%.0f" % main._mode_buttons[i].get_global_rect().size.y)
	# 도구 서랍 구성
	check(main._tab_buttons.size() == 4 and main._tab_buttons.has("elements") and main._tab_buttons.has("metals") and main._tab_buttons.has("rigid") and main._tab_buttons.has("machine"), "도구 서랍: 카테고리 탭 4개(원소·금속·강체·도구·기계·전기)")
	check(not main._tab_buttons.has("medium"), "매질 선택은 왼쪽 설정 서랍으로 이동")
	check(main._draw_mode_buttons.size() == 2 and main._draw_mode_buttons[0].text == "고정 벽" and main._draw_mode_buttons[1].text == "중력 물체", "도구 서랍: 그리기 방식 고정 벽/중력 물체 토글")
	check(main._brush_buttons.size() == 3, "도구 서랍: 붓 크기 3단계")
	# 서랍의 모든 버튼이 최소 터치 크기(>=40px) — 보이는 버튼만
	var btns: Array = []
	_all_buttons(main._settings_drawer, btns)
	_all_buttons(main._tools_drawer, btns)
	var small: Array = []
	var n_checked := 0
	for b in btns:
		if not b.is_visible_in_tree():
			continue
		var r: Rect2 = b.get_global_rect()
		n_checked += 1
		if r.size.y < 40.0 or r.size.x < 40.0:
			small.append("%s %.0fx%.0f" % [b.text, r.size.x, r.size.y])
	check(n_checked >= 20, "서랍 버튼 검사 대상 20개 이상", str(n_checked))
	check(small.is_empty(), "설정·도구 서랍의 모든 버튼이 최소 터치 크기(>=40px)", ", ".join(small))
	# 도구 버튼 최소 높이 44px(엄지 기준) — 네 탭 모두 확인
	var min_tool_h := 999.0
	var min_tool_w := 999.0
	for tab in ["elements", "metals", "rigid", "machine"]:
		main._on_tab_pressed(tab)
		await process_frame
		for id in main._tool_buttons.keys():
			var r3: Rect2 = main._tool_buttons[id].get_global_rect()
			min_tool_h = minf(min_tool_h, r3.size.y)
			min_tool_w = minf(min_tool_w, r3.size.x)
	check(min_tool_h >= 44.0, "도구 버튼 최소 높이 44px 이상(모든 탭)", "%.1f" % min_tool_h)
	check(min_tool_w >= 40.0, "도구 버튼 최소 폭 40px 이상", "%.1f" % min_tool_w)
	# 선택 도구 배지·힌트(작게 유지)
	main._on_tab_pressed("elements")
	main._select_tool("mat_%d" % Materials.WATER)
	check(main._tool_badge != null and main._tool_badge.text.contains("도구") and main._tool_badge.text.contains("물"), "선택 중인 도구 배지 표시", main._tool_badge.text)
	check(main._hint_label != null and main._hint_label.get_theme_font_size("font_size") <= 13, "힌트 글자 13px 이하로 작게 유지")
	check(main._tool_badge.get_theme_font_size("font_size") <= 13, "도구 배지 글자 13px 이하로 작게 유지")
	# 서랍이 덮은 터치는 캔버스로 전달되지 않는다(차단 목록에 서랍 포함)
	main._refresh_input_blockers()
	var blocked_ok := false
	var tcenter: Vector2 = main._tools_drawer.get_global_rect().get_center()
	for r2 in main._canvas.blocked_rects:
		if (r2 as Rect2).has_point(tcenter):
			blocked_ok = true
	check(blocked_ok, "서랍이 덮은 터치는 캔버스 입력 차단 목록에 포함")
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 34 철배 vs 쇠덩어리 프리셋 (alpha.5)

func _test_boat_preset() -> void:
	print("[34] boat buoyancy preset (320×240)")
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
	check(main._screen_mode == 1 and main.grid.w == 320 and main.grid.h == 240, "프리셋 6: 320×240 넓은 정밀 모드로 전환")
	check(main._preset_option.item_count == 8 and main.PRESET_NAMES[6] == "철배 vs 쇠덩어리 부력 실험" and main.PRESET_NAMES[7] == "파도로 모래언덕 깎기", "프리셋 이름: 철배 vs 쇠덩어리 부력 실험 · 파도로 모래언덕 깎기")
	check(main.rigid.get_dynamic_count() == 3, "프리셋 6: 쇠덩어리·철배·나무배 3개", str(main.rigid.get_dynamic_count()))
	check(_count(main.grid, Materials.WATER) > 20000, "프리셋 6: 넓은 수조에 물이 가득", str(_count(main.grid, Materials.WATER)))
	var shapes: Array = []
	for b in main.rigid.get_bodies():
		var inf: Dictionary = b.get_meta("info")
		shapes.append(inf.shape)
	check(shapes.count("blob") == 3, "프리셋 6: 세 물체 모두 그린 구조물(blob)")
	var iron_boat = main.rigid.get_bodies()[1]
	var wood_boat = main.rigid.get_bodies()[2]
	var chunk = main.rigid.get_bodies()[0]
	for f in range(400):
		if f % 2 == 0:
			main._simulate_tick()
		await physics_frame
	var ih: Dictionary = iron_boat.get_meta("info")
	var wh: Dictionary = wood_boat.get_meta("info")
	var chh: Dictionary = chunk.get_meta("info")
	check(chunk.position.y > 100.0, "프리셋 6: 꽉 찬 철 덩어리는 가라앉음", "y=%.1f" % chunk.position.y)
	check(iron_boat.position.y < 80.0 and iron_boat.position.y > 55.0, "프리셋 6: U자 철배는 물에 뜸", "y=%.1f" % iron_boat.position.y)
	check(int(ih.flooded) == 0 and float(ih.submerged) > 0.3 and float(ih.submerged) < 0.7, "프리셋 6: 철배 공기실은 말라 있고 잠긴 비율이 평형", "sub=%.2f flood=%d" % [float(ih.submerged), int(ih.flooded)])
	check(wood_boat.position.y < 70.0 and wood_boat.position.y > 45.0, "프리셋 6: 나무배는 물 위에 높이 뜸", "y=%.1f" % wood_boat.position.y)
	check(float(wh.submerged) > 0.02 and float(wh.submerged) < 0.25, "프리셋 6: 나무배는 조금만 잠김", "sub=%.2f" % float(wh.submerged))
	check(int(wh.flooded) == 0, "프리셋 6: 나무배 공기실도 마름")
	# 물리 프레임당 비용(참고): 틱 평균
	print("  BENCH boat preset 320 tick_avg=%.3f ms" % main._tick_ms_avg)
	main.queue_free()
	await process_frame
	await process_frame


func _rect_inside(inner: Rect2, outer: Rect2) -> bool:
	return inner.position.x >= outer.position.x - 0.5 and inner.position.y >= outer.position.y - 0.5 and inner.end.x <= outer.end.x + 0.5 and inner.end.y <= outer.end.y + 0.5


func _rect_overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.5 and a.end.x > b.position.x + 0.5 and a.position.y < b.end.y - 0.5 and a.end.y > b.position.y + 0.5


# ---------------------------------------------------------------- 35 손으로 그린 두꺼운 금속 배 (alpha.6)

func _tank_160(g) -> void:
	for y in range(30, 116):
		for x in range(4, 8):
			g.set_cell(x, y, Materials.STONE)
		for x in range(152, 156):
			g.set_cell(x, y, Materials.STONE)
	for y in range(60, 115):
		for x in range(8, 152):
			g.set_cell(x, y, Materials.WATER)


func _make_world(g) -> Array:
	var host := Node2D.new()
	root.add_child(host)
	var rw = RigidWorld.new()
	host.add_child(rw)
	rw.set_grid(g)
	rw.set_medium(Medium.Level.NORMAL)
	return [host, rw]


func _test_hand_drawn_boats() -> void:
	print("[35] hand-drawn thick metal boats (alpha.6)")
	# ── A) 보통 붓(5칸 두께)로 그린 40×20 구리·철·알루미늄 U자 배: 물에 뜬다
	var g := CAGrid.new(160, 120)
	g.reset_rng(45)
	var pair = _make_world(g)
	var rw = pair[1]
	await physics_frame
	_tank_160(g)
	var cu = rw.spawn_blob_cells(_boat_cells(12, 40, 40, 20, 5, 5, Materials.COPPER))
	var fe = rw.spawn_blob_cells(_boat_cells(58, 40, 40, 20, 5, 5, Materials.IRON))
	var al = rw.spawn_blob_cells(_boat_cells(104, 40, 40, 20, 5, 5, Materials.ALUMINUM))
	check(cu != null and fe != null and al != null, "두꺼운 U자 배 3척(구리·철·알루미늄) 생성")
	if cu == null or fe == null or al == null:
		pair[0].queue_free()
		return
	var cuh: Dictionary = cu.get_meta("info")
	var feh: Dictionary = fe.get_meta("info")
	check(bool(cuh.boat) and bool(feh.boat), "두꺼운 U자는 '속이 빈 배'로 인식", "hull=%d cav=%d" % [int(cuh.hull_cells), int(cuh.cavity_cells)])
	check(float(cuh.mass) < float(cuh.mass_actual), "구리 배에 껍데기 유효 질량 상한 적용", "%.3f < %.3f" % [float(cuh.mass), float(cuh.mass_actual)])
	check(float(cuh.mass) > float(int(cuh.hull_cells)) * 0.001, "상한 뒤에도 선체 배수량보다 무거워 침수되면 가라앉는다", "m=%.3f hull_disp=%.3f" % [float(cuh.mass), float(int(cuh.hull_cells)) * 0.001])
	for f in range(420):
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame
	for entry in [[cu, "구리"], [fe, "철"], [al, "알루미늄"]]:
		var b = entry[0]
		var nm: String = entry[1]
		var inf: Dictionary = b.get_meta("info")
		check(b.position.y > 48.0 and b.position.y < 74.0, "두꺼운 %s U자 배가 물에 뜸(가라앉지 않음)" % nm, "y=%.1f" % b.position.y)
		check(int(inf.flooded) == 0, "두꺼운 %s 배 공기실은 마른 상태" % nm, "flooded=%d" % int(inf.flooded))
		check(float(inf.submerged) > 0.25 and float(inf.submerged) < 0.8, "두꺼운 %s 배의 잠긴 비율이 평형 범위" % nm, "sub=%.2f" % float(inf.submerged))
	check(absf(cu.rotation) < 0.35, "두꺼운 구리 배가 뒤집히지 않고 바로 떠 있음", "rot=%.2f" % cu.rotation)
	# ── B) 잠깐 잠겼다 나오는 출렁임은 침수가 아니다 (0.5초 미만)
	var y_float: float = fe.position.y
	for f in range(12):
		fe.position.y = y_float + 8.0
		fe.linear_velocity = Vector2.ZERO
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
		await physics_frame
	for f in range(150):
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame
	check(int(feh.flooded) == 0, "잠깐(0.2초) 뱃전이 잠기는 출렁임으로는 침수되지 않음", "flooded=%d" % int(feh.flooded))
	check(fe.position.y < 74.0, "출렁인 뒤 다시 떠오름", "y=%.1f" % fe.position.y)
	# ── C) 꾹 눌러 계속 잠그면 서서히 차오른 뒤 가라앉는다
	var y0: float = al.position.y
	var hold := y0 + 24.0
	var mid := 0
	var cav: int = int(al.get_meta("info").cavity_set.size())
	for f in range(130):
		al.position.y = hold
		al.linear_velocity = Vector2.ZERO
		al.angular_velocity = 0.0
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame
		if f == 36:
			mid = int(al.get_meta("info").flooded)
	check(mid > 0 and mid < cav, "꾹 눌러 잠그면 공기실이 한 번에 아니라 조금씩 찬다", "flooded=%d / cavity=%d" % [mid, cav])
	for f in range(300):
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame
	check(int(al.get_meta("info").flooded) == cav, "계속 잠그면 공기실이 끝까지 참", "flooded=%d" % int(al.get_meta("info").flooded))
	check(al.position.y > y0 + 20.0, "침수된 두꺼운 알루미늄 배는 부력을 잃고 가라앉음", "y %.1f → %.1f" % [y0, al.position.y])
	pair[0].queue_free()
	await process_frame
	await process_frame
	# ── D) 꽉 찬 구리·철 덩어리와 구멍 하나 뚫린 덩어리는 그대로 가라앉는다
	var g2 := CAGrid.new(160, 120)
	g2.reset_rng(46)
	var pair2 = _make_world(g2)
	var rw2 = pair2[1]
	await physics_frame
	_tank_160(g2)
	var solid_cu: Array = []
	var solid_fe: Array = []
	var nearly_solid: Array = []
	for y in range(20, 34):
		for x in range(16, 30):
			solid_cu.append([x, y, Materials.COPPER])
	for y in range(20, 34):
		for x in range(56, 70):
			solid_fe.append([x, y, Materials.IRON])
	for y in range(20, 40):
		for x in range(100, 120):
			# 20×20 구리 덩어리 가운데 2×2 구멍 → 캐비티 비율이 극히 작아 배가 아니다
			if x >= 109 and x <= 110 and y >= 29 and y <= 30:
				continue
			nearly_solid.append([x, y, Materials.COPPER])
	var bcu = rw2.spawn_blob_cells(solid_cu)
	var bfe = rw2.spawn_blob_cells(solid_fe)
	var bns = rw2.spawn_blob_cells(nearly_solid)
	check(bcu != null and bfe != null and bns != null, "꽉 찬 구리·철 덩어리와 구멍 뚫린 덩어리 생성")
	if bcu == null or bfe == null or bns == null:
		pair2[0].queue_free()
		return
	check(not bool(bcu.get_meta("info").boat) and not bool(bfe.get_meta("info").boat), "꽉 찬 구리·철 덩어리는 배로 인정하지 않음")
	check(not bool(bns.get_meta("info").boat), "구멍 하나(2×2) 뚫린 덩어리는 캐비티 비율이 작아 배로 인정하지 않음", "cav=%d" % int(bns.get_meta("info").cavity_cells))
	for f in range(420):
		if f % 2 == 0:
			rw2.apply_to_grid(g2)
			g2.tick()
			rw2.interact_with_grid(g2)
		await physics_frame
	check(bcu.position.y > 98.0 and bfe.position.y > 98.0, "꽉 찬 구리·철 덩어리는 물에 가라앉음", "cu=%.1f fe=%.1f" % [bcu.position.y, bfe.position.y])
	check(bns.position.y > 98.0, "구멍 뚫린 구리 덩어리도 가라앉음", "y=%.1f" % bns.position.y)
	pair2[0].queue_free()
	await process_frame
	await process_frame
	# ── E) 물이 채워진 수조 수면에 겹쳐 그려도 첫 프레임부터 뜬다(공기실의 물을 빼고 시작)
	var g3 := CAGrid.new(160, 120)
	g3.reset_rng(47)
	var pair3 = _make_world(g3)
	var rw3 = pair3[1]
	await physics_frame
	_tank_160(g3)
	var water_before: int = g3.liquid_count
	var b3 = rw3.spawn_blob_cells(_boat_cells(50, 52, 40, 20, 5, 5, Materials.COPPER))
	check(b3 != null, "수면에 겹쳐 그린 구리 배 생성")
	if b3 != null:
		var inf3: Dictionary = b3.get_meta("info")
		check(g3.liquid_count < water_before, "그린 배 공기실 안의 물을 빼고 마른 상태로 시작", "water %d → %d" % [water_before, g3.liquid_count])
		var min_y := 999.0
		for f in range(240):
			if f % 2 == 0:
				rw3.apply_to_grid(g3)
				g3.tick()
				rw3.interact_with_grid(g3)
			await physics_frame
			min_y = minf(min_y, b3.position.y)
		check(b3.position.y > 48.0 and b3.position.y < 74.0, "수면에 겹쳐 그린 배도 뚫고 가라앉지 않고 뜬다", "y=%.1f (최저 %.1f)" % [b3.position.y, min_y])
		check(int(inf3.flooded) == 0, "수면에 그린 배 공기실은 마름", "flooded=%d" % int(inf3.flooded))
	pair3[0].queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 36 물 흐름·파도에 의한 모래 침식 (alpha.6)

func _sand_profile(g) -> Array:
	var out: Array = []
	for x in range(g.w):
		var top := -1
		for y in range(g.h):
			if int(g.cells[y * g.w + x]) == Materials.SAND:
				top = y
				break
		out.append(top)
	return out


func _count_material(g, m: int) -> int:
	var n := 0
	for i in range(g.n):
		if int(g.cells[i]) == m:
			n += 1
	return n


func _dune(g, cx: int, half: int, height: int, base: int) -> void:
	for dx in range(-half, half + 1):
		var x := cx + dx
		if x < 0 or x >= g.w:
			continue
		var hgt := int(round(float(height) * (1.0 - absf(float(dx)) / float(half + 1))))
		for k in range(hgt):
			if base - k >= 0:
				g.set_cell(x, base - k, Materials.SAND)


func _test_sand_erosion() -> void:
	print("[36] sand erosion by water flow / waves (alpha.6)")
	# ── A) 바람으로 파도를 일으켜 모래언덕 깎기
	var g := CAGrid.new(160, 120)
	g.reset_rng(91)
	for y in range(30, 116):
		g.set_cell(4, y, Materials.STONE)
		g.set_cell(5, y, Materials.STONE)
		g.set_cell(154, y, Materials.STONE)
		g.set_cell(155, y, Materials.STONE)
	for x in range(6, 154):
		for y in range(112, 116):
			g.set_cell(x, y, Materials.STONE)
	_dune(g, 120, 24, 26, 111)
	for x in range(6, 96):
		for y in range(84, 112):
			g.set_cell(x, y, Materials.WATER)
	var before := _sand_profile(g)
	var sand_before := _count_material(g, Materials.SAND)
	for t in range(600):
		if t < 120 and t % 8 == 0:
			g.apply_wind_brush(Vector2(80, 92), 12.0, Vector2(1.0, 0.0), 2.2)
		g.tick()
	var after := _sand_profile(g)
	var changed := 0
	for x in range(g.w):
		if before[x] != after[x]:
			changed += 1
	var downstream := 0
	for x in range(126, g.w):
		if before[x] < 0 and after[x] >= 0:
			downstream += 1
	check(changed >= 15, "바람 파도가 모래언덕 표면을 깎아냄", "바뀐 열 %d개" % changed)
	check(after[120] > before[120], "언덕 꼭대기가 낮아짐(침식)", "top@120 %d → %d" % [before[120], after[120]])
	check(downstream > 0, "깎인 모래가 물 흐름 방향(오른쪽)으로 쌓임", "오른쪽에 새로 쌓인 열 %d개" % downstream)
	check(_count_material(g, Materials.SAND) == sand_before, "모래 알갱이 수는 늘거나 줄지 않음(이동만)", "%d → %d" % [sand_before, _count_material(g, Materials.SAND)])
	# ── B) 위에서 물을 쏟아 모래언덕 깎기
	var g2 := CAGrid.new(160, 120)
	g2.reset_rng(92)
	for y in range(30, 116):
		g2.set_cell(4, y, Materials.STONE)
		g2.set_cell(155, y, Materials.STONE)
	for x in range(5, 155):
		for y in range(112, 116):
			g2.set_cell(x, y, Materials.STONE)
	_dune(g2, 100, 20, 24, 111)
	var b2 := _sand_profile(g2)
	var n2 := _count_material(g2, Materials.SAND)
	for t in range(600):
		if t < 300 and t % 2 == 0:
			for x in range(96, 105):
				g2.set_cell(x, 58, Materials.WATER)
		g2.tick()
	var a2 := _sand_profile(g2)
	var changed2 := 0
	for x in range(g2.w):
		if b2[x] != a2[x]:
			changed2 += 1
	check(a2[100] > b2[100], "쏟아지는 물이 언덕 꼭대기를 깎음", "top@100 %d → %d" % [b2[100], a2[100]])
	check(changed2 >= 10, "모래가 좌우로 흩어져 침식", "바뀐 열 %d개" % changed2)
	check(_count_material(g2, Materials.SAND) == n2, "침식 뒤에도 모래 수 보존", "%d → %d" % [n2, _count_material(g2, Materials.SAND)])
	# ── C) 잔잔한 물속에서는 모래가 저절로 깎이지 않는다
	var g3 := CAGrid.new(160, 120)
	g3.reset_rng(93)
	for y in range(30, 116):
		g3.set_cell(4, y, Materials.STONE)
		g3.set_cell(155, y, Materials.STONE)
	for x in range(5, 155):
		for y in range(112, 116):
			g3.set_cell(x, y, Materials.STONE)
	_dune(g3, 80, 20, 24, 111)
	for x in range(5, 155):
		for y in range(70, 112):
			g3.set_cell(x, y, Materials.WATER)
	var b3 := _sand_profile(g3)
	for t in range(400):
		g3.tick()
	var a3 := _sand_profile(g3)
	var changed3 := 0
	for x in range(g3.w):
		if b3[x] != a3[x]:
			changed3 += 1
	check(changed3 <= 4, "물이 흐르지 않으면 모래언덕이 그대로 유지됨", "바뀐 열 %d개" % changed3)
	# ── D) 바람 도구가 물을 밀어 파도를 만든다
	var g4 := CAGrid.new(160, 120)
	g4.reset_rng(94)
	for y in range(80, 116):
		for x in range(4, 155):
			g4.set_cell(x, y, Materials.WATER)
	g4.tick()
	var moved: int = g4.apply_wind_brush(Vector2(80, 82), 12.0, Vector2(1.0, 0.0), 2.5)
	check(moved > 0, "바람 도구가 물을 밀어 파도를 일으킴", "affected=%d wind=%.1f" % [moved, g4.wind.length()])
	for t in range(20):
		g4.tick()
	check(g4.water_moves >= 0 and g4.liquid_count > 0, "파도 뒤에도 물이 남아 있음")
	# ── E) 떨어지는 상자가 만든 파도로도 모래가 깎인다
	var g5 := CAGrid.new(160, 120)
	g5.reset_rng(77)
	var pair5 = _make_world(g5)
	var rw5 = pair5[1]
	await physics_frame
	for y in range(20, 116):
		g5.set_cell(4, y, Materials.STONE)
		g5.set_cell(155, y, Materials.STONE)
	for x in range(5, 155):
		for y in range(112, 116):
			g5.set_cell(x, y, Materials.STONE)
	_dune(g5, 115, 18, 20, 111)
	for x in range(5, 96):
		for y in range(88, 112):
			g5.set_cell(x, y, Materials.WATER)
	var b5 := _sand_profile(g5)
	var box = rw5.spawn_box(Vector2(70.0, 20.0), Vector2(16.0, 12.0), RigidWorld.IRON)
	for f in range(600):
		if f % 2 == 0:
			rw5.apply_to_grid(g5)
			g5.tick()
			rw5.interact_with_grid(g5)
		await physics_frame
	var a5 := _sand_profile(g5)
	var changed5 := 0
	for x in range(g5.w):
		if b5[x] != a5[x]:
			changed5 += 1
	check(changed5 >= 6, "떨어지는 상자가 만든 파도가 모래언덕을 깎음", "바뀐 열 %d개, box y=%.1f" % [changed5, box.position.y])
	pair5[0].queue_free()
	await process_frame
	await process_frame
	# ── F) 프리셋 `파도로 모래언덕 깎기` 장면이 실제로 만들어지는지
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	main.size = Vector2(1280, 720)
	main._apply_layout()
	main._on_preset_selected(7)
	main.paused = true
	check(main._screen_mode == 1, "프리셋 7: 320×240 넓은 수조로 전환")
	check(_count_material(main.grid, Materials.SAND) > 1000 and _count_material(main.grid, Materials.WATER) > 3000, "프리셋 7: 모래언덕과 물이 채워짐", "sand=%d water=%d" % [_count_material(main.grid, Materials.SAND), _count_material(main.grid, Materials.WATER)])
	check(main.rigid.get_dynamic_count() == 1, "프리셋 7: 파도를 만드는 철 상자 1개", str(main.rigid.get_dynamic_count()))
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 37 320×240 성능·프레임 방어 (alpha.6)

func _test_perf_guards() -> void:
	print("[37] 320×240 performance guards (alpha.6)")
	# 1) 물·용암 카운터 유지
	var g := CAGrid.new(80, 60)
	g.set_cell(10, 10, Materials.WATER)
	g.set_cell(11, 10, Materials.WATER)
	g.set_cell(20, 20, Materials.LAVA)
	check(g.water_count == 2 and g.lava_count == 1, "물·용암 개수 카운터 유지", "w=%d l=%d" % [g.water_count, g.lava_count])
	g.set_cell(10, 10, Materials.EMPTY)
	check(g.water_count == 1, "칸을 지우면 물 카운터 감소", "w=%d" % g.water_count)
	# 2) 바뀐 칸이 없으면 RGB 버퍼를 다시 그리지 않는다
	var g2 := CAGrid.new(320, 240)
	check(g2.rgb_buffer.size() == g2.n * 3, "RGB 버퍼 크기(칸×3) 한 번에 준비", "%d" % g2.rgb_buffer.size())
	g2.update_rgb()
	check(g2.rgb_dirty_count == 0, "바뀐 칸이 없으면 RGB 갱신 0청크(텍스처 업로드 생략)", "%d" % g2.rgb_dirty_count)
	g2.set_cell(100, 100, Materials.SAND)
	g2.update_rgb()
	check(g2.rgb_dirty_count > 0 and g2.rgb_dirty_count < 20, "바뀐 곳 주변 청크만 다시 그림", "%d청크" % g2.rgb_dirty_count)
	# 3) 수면 계산(한 번 순회) 결과
	var g3 := CAGrid.new(160, 120)
	for x in range(0, 160):
		for y in range(70, 120):
			g3.set_cell(x, y, Materials.WATER)
	g3._refresh_surface()
	check(g3.surface_y == 70, "수면 계산이 액체 첫 행을 찾음", "surface_y=%d" % g3.surface_y)
	# 4) 프레임 방어: 틱 비용이 예산을 넘으면 한 프레임에 1틱만
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	main.size = Vector2(1280, 720)
	main._apply_layout()
	main._set_screen_mode(1, false, false)
	main._tick_ms_avg = 20.0
	check(main._max_steps_for_frame() == 1, "320×240에서 틱 20ms면 프레임당 1틱으로 제한", "%d" % main._max_steps_for_frame())
	main._tick_ms_avg = 5.0
	check(main._max_steps_for_frame() == 2, "320×240에서 틱 5ms면 2틱까지", "%d" % main._max_steps_for_frame())
	main._tick_ms_avg = 0.5
	check(main._max_steps_for_frame() == 4, "가벼운 장면은 최대 4틱", "%d" % main._max_steps_for_frame())
	main._tick_ms_avg = 20.0
	main._accum = 1.0
	main.paused = false
	main._process(1.0 / 60.0)
	check(main._last_steps == 1, "무거운 장면에서 한 프레임에 몰아 돌지 않음", "steps=%d" % main._last_steps)
	check(main._accum <= 1.0 / main.TICK_HZ + 0.0001, "밀린 시간을 버려 다음 프레임 폭주를 막음", "accum=%.3f" % main._accum)
	main.paused = true
	main._screen_mode = 0
	main._tick_ms_avg = 1.0
	# 5) 빈 격자에서는 텍스처 갱신을 건너뛴다
	main._perform_clear_all()
	main._refresh_ca_texture()
	main._tex_dirty = true
	main._simulate_tick()
	main._refresh_ca_texture()
	check(not main._tex_dirty, "갱신 후 텍스처 dirty 해제", "dirty=%s" % str(main._tex_dirty))
	# 6) 320×240 합성 스트레스 비용(참고 출력)
	var gs := CAGrid.new(320, 240)
	gs.reset_rng(7)
	for y in range(120, 230):
		for x in range(320):
			var r := (x * 7 + y * 13) % 10
			if r < 4:
				gs.set_cell(x, y, Materials.WATER)
			elif r < 7:
				gs.set_cell(x, y, Materials.SAND)
	for i in range(5):
		gs.tick()
	var t0 := Time.get_ticks_usec()
	for i in range(10):
		gs.tick()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 10.0
	print("  BENCH 320 stress tick=%.2f ms (active=%d, chunks %d/%d)" % [ms, gs.active_count, gs.chunk_count, gs.chunk_count])
	check(ms > 0.0, "320×240 합성 스트레스 측정", "%.2f ms" % ms)
	main.queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 38 실제 격자 기반 배 내부 침수 (alpha.7)

func _cavity_fill_cells(g, body, water: int, min_ky: int = -999, max_ky: int = 999) -> int:
	var info: Dictionary = body.get_meta("info")
	var cs: float = float(info.cell_size)
	var cr := cos(body.rotation)
	var sr := sin(body.rotation)
	var n := 0
	for key in info.cavity_set.keys():
		if int(key.y) < min_ky or int(key.y) > max_ky:
			continue
		var lx: float = (float(key.x) + 0.5) * cs
		var ly: float = (float(key.y) + 0.5) * cs
		var gx := int(floor((body.position.x + lx * cr - ly * sr) / g.cell_size))
		var gy := int(floor((body.position.y + lx * sr + ly * cr) / g.cell_size))
		if gx >= 0 and gx < g.w and gy >= 0 and gy < g.h and g.solid[gy * g.w + gx] == 0:
			g.set_cell(gx, gy, water)
			n += 1
	return n


func _cavity_erase_cells(g, body) -> int:
	# 사용자가 배 위를 지우개로 쓸듯이 선체+공기실 영역(바운딩 박스) 안의 액체를 모두 지운다.
	var info: Dictionary = body.get_meta("info")
	var cs: float = float(info.cell_size)
	var cr := cos(body.rotation)
	var sr := sin(body.rotation)
	var bl: Rect2 = info.bounds_local
	var n := 0
	for ky in range(int(floor(bl.position.y / cs)) - 1, int(ceil(bl.end.y / cs)) + 2):
		for kx in range(int(floor(bl.position.x / cs)) - 1, int(ceil(bl.end.x / cs)) + 2):
			var lx: float = (float(kx) + 0.5) * cs
			var ly: float = (float(ky) + 0.5) * cs
			var gx := int(floor((body.position.x + lx * cr - ly * sr) / g.cell_size))
			var gy := int(floor((body.position.y + lx * sr + ly * cr) / g.cell_size))
			if gx >= 0 and gx < g.w and gy >= 0 and gy < g.h:
				var mm: int = int(g.cells[gy * g.w + gx])
				if mm > 0 and int(Materials.KIND[mm]) == Materials.KIND_LIQUID:
					g.set_cell(gx, gy, Materials.EMPTY)
					n += 1
	return n


func _wet_boat_world(rng_seed: int) -> Array:
	var g := CAGrid.new(160, 120)
	g.reset_rng(rng_seed)
	var pair = _make_world(g)
	var rw = pair[1]
	await physics_frame
	_tank_160(g)
	rw.apply_to_grid(g)
	g.tick()
	var boat = rw.spawn_blob_cells(_boat_cells(30, 40, 40, 20, 5, 5, Materials.COPPER))
	return [g, rw, pair[0], boat]


func _step_world(g, rw, frames: int, tick_every: int = 2) -> void:
	for f in range(frames):
		if f % tick_every == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame


func _test_real_grid_flooding() -> void:
	print("[38] real-grid cavity flooding (alpha.7)")
	# ── A) 마른 배: 정상적으로 뜨고, 공기실 격자에 배가 쓸어 담은 물이 있어도 침수로 세지 않는다
	var w1 = await _wet_boat_world(48)
	var g = w1[0]
	var rw = w1[1]
	var boat = w1[3]
	check(boat != null, "실제 격자 침수 실험용 구리 U자 배 생성")
	if boat == null:
		w1[2].queue_free()
		return
	var info: Dictionary = boat.get_meta("info")
	check(int(info.inner_cavity_count) > 200 and int(info.inner_cavity_count) < int(info.cavity_cells), "공기실 안쪽 칸(경계 한 겹 제외) 인식", "%d / %d" % [int(info.inner_cavity_count), int(info.cavity_cells)])
	await _step_world(g, rw, 360)
	var y_dry: float = boat.position.y
	var sub_dry: float = float(info.submerged)
	check(y_dry > 52.0 and y_dry < 70.0, "마른 구리 U자 배가 물에 뜸", "y=%.1f" % y_dry)
	check(int(info.actual_wet_count) == 0, "뜬 마른 배: 공기실에 배가 쓸어 담은 물은 있어도 침수 0", "wet=%d scoop=%d" % [int(info.actual_wet_count), int(info.scoop_cells.size())])
	check(int(info.flooded) == 0 and sub_dry > 0.45 and sub_dry < 0.65, "마른 배 흘수 평형·오버플로 침수 0", "sub=%.2f flooded=%d" % [sub_dry, int(info.flooded)])
	var scoop_water := 0
	for key in info.cavity_set.keys():
		var lx0: float = (float(key.x) + 0.5) * float(info.cell_size)
		var ly0: float = (float(key.y) + 0.5) * float(info.cell_size)
		var gx0 := int(floor((boat.position.x + lx0) / g.cell_size))
		var gy0 := int(floor((boat.position.y + ly0) / g.cell_size))
		if gx0 >= 0 and gx0 < g.w and gy0 >= 0 and gy0 < g.h and int(g.cells[gy0 * g.w + gx0]) == Materials.WATER:
			scoop_water += 1
	check(scoop_water > 0 and int(info.actual_wet_count) == 0, "공기실 격자에 물이 실제로 있지만 '마른 배'로 정확히 구분", "물 %d칸/wet %d" % [scoop_water, int(info.actual_wet_count)])
	w1[2].queue_free()
	await process_frame
	await process_frame

	# ── B) 위에서 물 붓기: 뱃전 위로 물을 떨어뜨리면 공기실 격자에 들어와 침수로 잡히고 흘수가 깊어진다
	var w2 = await _wet_boat_world(50)
	g = w2[0]
	rw = w2[1]
	boat = w2[3]
	info = boat.get_meta("info")
	await _step_world(g, rw, 360)
	y_dry = boat.position.y
	var rim_top := int(floor(boat.position.y - 10.0))
	var poured := 0
	for k in range(4):
		for x in range(44, 56):
			g.set_cell(x, rim_top - 2, Materials.WATER)
			poured += 1
		for f in range(2):
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
			await physics_frame
	await _step_world(g, rw, 140)
	var y_pour: float = boat.position.y
	check(int(info.actual_wet_count) > 0, "위에서 부은 물이 공기실 격자에 들어와 침수로 감지됨", "wet=%d poured=%d" % [int(info.actual_wet_count), poured])
	check(y_pour > y_dry + 0.05 and y_pour < 92.0, "물이 들어온 만큼 배가 더 깊이 잠김", "y %.2f → %.2f wet=%d" % [y_dry, y_pour, int(info.actual_wet_count)])
	check(int(info.flooded) == 0, "물을 조금 부은 것으로는 오버플로 타이머 침수는 아직 0", "flooded=%d" % int(info.flooded))
	# ── C) 지우개로 공기실의 물을 빼면 부력 회복 — 마른 배로 돌아온다
	var erased := _cavity_erase_cells(g, boat)
	await _step_world(g, rw, 240)
	check(erased > 0 and int(info.actual_wet_count) == 0, "공기실의 물을 빼면 침수 0으로 돌아와 부력 회복", "뺀 칸=%d wet=%d" % [erased, int(info.actual_wet_count)])
	check(absf(float(info.submerged) - sub_dry) < 0.1 and boat.position.y < 78.0, "물을 빼면 마른 배 흘수로 돌아와 떠 있음", "sub %.2f → %.2f y=%.1f" % [sub_dry, float(info.submerged), boat.position.y])
	w2[2].queue_free()
	await process_frame
	await process_frame

	# ── D) 반쯤 채우기: 공기실 아래쪽에 물을 채우면 흘수가 깊어지되 아직 뜬다
	var w3 = await _wet_boat_world(51)
	g = w3[0]
	rw = w3[1]
	boat = w3[3]
	info = boat.get_meta("info")
	await _step_world(g, rw, 360)
	y_dry = boat.position.y
	sub_dry = float(info.submerged)
	var n_half := _cavity_fill_cells(g, boat, Materials.WATER, -2)
	check(n_half > 100, "공기실 아래쪽에 물 채우기", "%d칸" % n_half)
	await _step_world(g, rw, 160)
	check(int(info.actual_wet_count) > 0, "채운 물이 침수로 감지됨", "wet=%d" % int(info.actual_wet_count))
	check(boat.position.y > y_dry + 0.1 and boat.position.y < y_dry + 9.0, "반쯤 차면 흘수가 깊어지되 아직 가라앉지 않음", "y %.2f → %.2f sub=%.2f" % [y_dry, boat.position.y, float(info.submerged)])
	check(boat.position.y < 100.0, "반쯤 찬 배는 아직 물 위에 떠 있음", "y=%.1f" % boat.position.y)
	w3[2].queue_free()
	await process_frame
	await process_frame

	# ── E) 가득 채우기: 뱃전 위로 계속 물을 부어 공기실을 가득 채우면 부력을 잃고 가라앉는다
	var w4 = await _wet_boat_world(52)
	g = w4[0]
	rw = w4[1]
	boat = w4[3]
	info = boat.get_meta("info")
	await _step_world(g, rw, 360)
	y_dry = boat.position.y
	rim_top = int(floor(y_dry - 10.0))
	var poured_full := 0
	for k in range(28):
		for x in range(42, 55):
			g.set_cell(x, rim_top - 2, Materials.WATER)
			poured_full += 1
		rw.apply_to_grid(g)
		g.tick()
		rw.interact_with_grid(g)
		for f in range(2):
			await physics_frame
	var wet_peak := 0
	for f in range(360):
		if f % 2 == 0:
			rw.apply_to_grid(g)
			g.tick()
			rw.interact_with_grid(g)
		await physics_frame
		wet_peak = maxi(wet_peak, int(info.actual_wet_count))
	check(poured_full > 300, "뱃전 위로 물을 부어 가득 채우기", "%d칸" % poured_full)
	check(wet_peak > 100, "가득 찬 공기실이 침수로 계산됨", "wet_peak=%d" % wet_peak)
	check(boat.position.y > 95.0, "가득 차면 부력을 잃고 가라앉음", "y=%.1f" % boat.position.y)
	w4[2].queue_free()
	await process_frame
	await process_frame

	# ── F) 산성액(ACID)도 액체 침수로 감지되는지(다른 우물 재질)
	var w5 = await _wet_boat_world(53)
	g = w5[0]
	rw = w5[1]
	boat = w5[3]
	info = boat.get_meta("info")
	await _step_world(g, rw, 360)
	_cavity_erase_cells(g, boat)
	await _step_world(g, rw, 30)
	var n_acid := _cavity_fill_cells(g, boat, Materials.ACID, -2)
	await _step_world(g, rw, 12)
	var has_acid := false
	for mk in info.wet_map.values():
		if int(mk) == Materials.ACID:
			has_acid = true
			break
	check(n_acid > 0 and int(info.actual_wet_count) > 0 and has_acid, "산성액(ACID)도 액체 침수로 감지·재질 기록", "wet=%d" % int(info.actual_wet_count))
	w5[2].queue_free()
	await process_frame
	await process_frame


# ---------------------------------------------------------------- 39 중력 물체 그리기 잔해 0 (alpha.7)

func _grid_material_count(main, m: int) -> int:
	var n := 0
	var cells: PackedByteArray = main.grid.cells
	for i in range(cells.size()):
		if int(cells[i]) == m:
			n += 1
	return n


func _test_gravity_draw_residue() -> void:
	print("[39] gravity draw residue (alpha.7)")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	main.paused = true
	await process_frame
	await process_frame
	main.paused = true
	main.size = Vector2(1280, 720)
	main._apply_layout()
	main._on_tab_pressed("metals")
	main._select_tool("mat_%d" % Materials.COPPER)
	main._on_draw_mode_pressed(1)
	main._on_brush_size_pressed(0)
	check(main._use_blob_draw(), "중력 물체 + 구리 + 작은 붓 → blob 그리기 모드")
	main._perform_clear_all()
	# 1) 소수점 좌표 + 빠른 스윕(먼 점프 포함): 예전에는 스탬프 가장자리 칸이 기록에서 빠져 공중 잔해로 남았다
	main._on_pointer_pressed(Vector2(20.3, 16.7))
	for i in range(1, 26):
		var p := Vector2(20.3 + i * 2.1, 16.7 + sin(i * 0.4) * 3.0)
		main._on_pointer_dragged(p, Vector2(2.1, 0.0))
	main._on_pointer_dragged(Vector2(128.6, 28.4), Vector2(70.0, 8.0))
	main._on_pointer_released(Vector2(128.6, 28.4))
	check(main.rigid.get_dynamic_count() >= 1, "빠른 스윕 획이 중력 물체(blob)로 변환됨", "bodies=%d" % main.rigid.get_dynamic_count())
	var residue1 := _grid_material_count(main, Materials.COPPER)
	check(residue1 == 0, "빠른 스윕 획: 격자에 고정 구리 픽셀 잔해 0칸", "남은 구리=%d" % residue1)
	var total_px := 0
	for b in main.rigid.get_bodies():
		var bi: Dictionary = b.get_meta("info")
		total_px += bi.pixels.size()
	check(total_px > 100, "획의 모든 픽셀이 blob으로 보존됨", "px=%d" % total_px)
	# 2) 끊긴 획 + 작은 점(한 번 탭) 포함 — 각각 중력 물체로 변환되고 잔해 0
	main._perform_clear_all()
	main._on_pointer_pressed(Vector2(40.4, 30.2))
	for i in range(1, 6):
		main._on_pointer_dragged(Vector2(40.4 + i * 2.0, 30.2), Vector2(2.0, 0.0))
	main._on_pointer_released(Vector2(50.4, 30.2))
	var after_a: int = main.rigid.get_dynamic_count()
	main._on_pointer_pressed(Vector2(100.7, 25.3))
	main._on_pointer_released(Vector2(100.7, 25.3))
	var after_b: int = main.rigid.get_dynamic_count()
	check(after_a >= 1 and after_b == after_a + 1, "끊긴 획 + 1방울 점이 각각 중력 물체로 변환", "bodies=%d → %d" % [after_a, after_b])
	var residue2 := _grid_material_count(main, Materials.COPPER)
	check(residue2 == 0, "끊긴 획·작은 점: 격자에 고정 구리 잔해 0칸", "남은 구리=%d" % residue2)
	for f in range(60):
		if f % 2 == 0:
			main._simulate_tick()
		await physics_frame
	var air_residue := 0
	for yy in range(10, 40):
		for xx in range(0, 160):
			if int(main.grid.cells[yy * main.grid.w + xx]) == Materials.COPPER:
				air_residue += 1
	check(air_residue == 0, "60물리프레임 뒤 공중(그렸던 위치)에 고정 구리 잔해 0칸", "air=%d" % air_residue)
	check(_grid_material_count(main, Materials.COPPER) == 0, "격자 전체 고정 구리 잔해 0칸", "%d" % _grid_material_count(main, Materials.COPPER))
	# 3) 터치 취소로 획이 끊기면 미리보기 픽셀까지 지운다(잔상 0)
	main._perform_clear_all()
	main._on_pointer_pressed(Vector2(60.2, 20.5))
	main._on_pointer_dragged(Vector2(90.6, 22.1), Vector2(30.0, 1.6))
	check(_grid_material_count(main, Materials.COPPER) > 0, "그리는 중에는 미리보기 픽셀이 격자에 보임")
	main._on_pointer_cancelled()
	check(_grid_material_count(main, Materials.COPPER) == 0 and main.rigid.get_dynamic_count() == 0, "터치 취소 시 미리보기 픽셀 잔상 0칸·강체 0개")
	# 4) 획 도중 도구 전환: 미리보기 픽셀 정리
	main._on_pointer_pressed(Vector2(70.1, 18.9))
	main._on_pointer_dragged(Vector2(95.4, 20.2), Vector2(25.0, 1.3))
	main._select_tool("mat_%d" % Materials.IRON)
	check(_grid_material_count(main, Materials.COPPER) == 0 and main.rigid.get_dynamic_count() == 0, "획 도중 도구 전환 시 미리보기 픽셀 잔상 0칸")
	main.queue_free()
	await process_frame
	await process_frame
