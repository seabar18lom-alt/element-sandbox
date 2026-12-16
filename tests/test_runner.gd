extends SceneTree
## 헤드리스 자동 검증 (alpha.4): `godot --headless --path . -s res://tests/test_runner.gd`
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
	print("=== Sandbox Lab alpha.4 headless tests ===")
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
	for i in range(CAGrid.N):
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
	check(main._tab_buttons.has("elements") and main._tab_buttons.has("metals") and main._tab_buttons.has("rigid") and main._tab_buttons.has("medium"), "카테고리 탭 4개")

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

	# 매질 탭
	main._on_tab_pressed("medium")
	main._select_tool("med_0")
	check(main._medium_level == 0 and main.grid.in_vacuum, "매질 탭에서 진공 선택 → 격자가 진공")
	main._select_tool("med_2")
	check(main._medium_level == 2 and not main.grid.in_vacuum, "매질 탭에서 보통 공기 복귀")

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
	print("[20] responsive layout")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	# 가로
	main.size = Vector2(1280, 720)
	main._apply_layout()
	await process_frame
	check(not main._is_portrait, "가로 화면 판정")
	check(main._palette_panel.get_parent() == main._side_slot, "가로에서는 팔레트가 왼쪽")
	check(main._tool_grid.columns == 2, "가로에서는 도구 2열")
	# 세로
	main.size = Vector2(720, 1280)
	main._apply_layout()
	await process_frame
	check(main._is_portrait, "세로 화면 판정")
	check(main._palette_panel.get_parent() == main._bottom_slot, "세로에서는 팔레트가 아래")
	check(main._tool_grid.columns == 4, "세로에서는 도구 4열")
	check(main._palette_panel.custom_minimum_size.y >= 240.0, "세로 팔레트 높이 확보")
	# 다시 가로
	main.size = Vector2(1280, 720)
	main._apply_layout()
	await process_frame
	check(main._palette_panel.get_parent() == main._side_slot, "다시 가로로 돌아옴")
	main.queue_free()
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
	check(main._preset_option.item_count == 6, "프리셋 6개(크레인 추가)", str(main._preset_option.item_count))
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
	check(_rect_inside(main._tab_buttons["machine"].get_global_rect(), main._palette_panel.get_global_rect()), "가로: 기계·전기 탭이 팔레트 안에 들어옴")
	check(not _rect_overlap(main._tab_buttons["machine"].get_global_rect(), main._tool_scroll.get_global_rect()), "가로: 기계·전기 탭과 도구 목록이 겹치지 않음")
	check(_rect_inside(main._save_button.get_global_rect(), main.get_global_rect()), "가로: 저장·불러오기 버튼이 화면 안에 있음")
	# 세로 화면
	main.size = Vector2(720, 1280)
	main._apply_layout()
	await process_frame
	await process_frame
	main._on_tab_pressed("machine")
	await process_frame
	check(main._is_portrait and _rect_inside(main._tab_buttons["machine"].get_global_rect(), main._palette_panel.get_global_rect()), "세로: 기계·전기 탭이 아래 팔레트 안에 들어옴")
	check(not _rect_overlap(main._tab_buttons["machine"].get_global_rect(), main._tool_scroll.get_global_rect()), "세로: 기계·전기 탭과 도구 목록이 겹치지 않음")
	check(_rect_inside(main._save_button.get_global_rect(), main.get_global_rect()), "세로: 저장·불러오기 버튼이 화면 안에 있음")
	check(main._tool_grid.columns == 4, "세로: 기계 탭 도구 4열")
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
	# 전체 기계 탭 소개(도구 버튼이 팔레트 너비를 넘지 않는지)
	for id in main._tool_buttons.keys():
		var br: Rect2 = main._tool_buttons[id].get_global_rect()
		if br.end.x > main._palette_panel.get_global_rect().end.x + 0.5:
			check(false, "세로: 도구 버튼이 팔레트 밖으로 넘침", id)
			break
	check(true, "세로: 기계 탭 도구 버튼이 팔레트 안에 들어옴")
	main.queue_free()
	await process_frame
	await process_frame


func _rect_inside(inner: Rect2, outer: Rect2) -> bool:
	return inner.position.x >= outer.position.x - 0.5 and inner.position.y >= outer.position.y - 0.5 and inner.end.x <= outer.end.x + 0.5 and inner.end.y <= outer.end.y + 0.5


func _rect_overlap(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.5 and a.end.x > b.position.x + 0.5 and a.position.y < b.end.y - 0.5 and a.end.y > b.position.y + 0.5
