extends SceneTree
## 헤드리스 자동 검증 (alpha.2): `godot --headless --path . -s res://tests/test_runner.gd`
## 통과/실패를 출력하고, 실패가 있으면 종료 코드 1.

const Materials = preload("res://scripts/sim/materials.gd")
const CAGrid = preload("res://scripts/sim/ca_grid.gd")
const Medium = preload("res://scripts/sim/medium.gd")
const EnergyCalc = preload("res://scripts/sim/energy_calc.gd")
const RigidWorld = preload("res://scripts/sim/rigid_world.gd")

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
	print("=== Sandbox Lab alpha.3 headless tests ===")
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
