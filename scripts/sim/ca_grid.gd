extends RefCounted
## 원소 입자 셀룰러 오토마타 (격자 160×120, 1바이트/칸) + 온도장.
##
## alpha.2 확장
##  - 물질 19종: 모래/물/돌/나무/불/연기/재 + 구리/철/알루미늄/유리/얼음 +
##    기름/화약/용암/증기/산성액/히터
##  - 온도장(PackedFloat32Array)과 열전도: 금속 > 물 > 돌/유리 > 나무/고무 순
##  - 진공(공기 없음)에서는 불이 바로 꺼지고, 나무·기름·화약에 불이 옮지 않으며 바람도 없다
##  - 물 100°C → 증기, 증기 식으면 물, 얼음 0°C → 물, 용암+물 → 돌+증기, 산성액 부식, 화약 폭발
##  - 강체(solid) 마스크: 강체가 차지한 칸으로 입자가 통과하지 못한다
##
## 성능
##  - 세로 스캔 방향을 매 틱 번갈아 써서 좌우 치우침을 줄인다.
##  - 16×15 청크(10×8=80개) 단위 활성 플래그: 움직임이 없던 청크는 다음 틱에 건너뛴다.
##  - 열 계산도 별도의 "뜨거운 청크" 집합만 계산하고, 상온으로 돌아온 청크는 자동으로 빠진다.

const M = preload("res://scripts/sim/materials.gd")

## 기본 격자 크기(기본 모드 160×120). 실제 크기는 인스턴스 변수 w·h 를 쓴다.
const WIDTH := 160
const HEIGHT := 120
const N := WIDTH * HEIGHT
const DEFAULT_SIZE := Vector2i(160, 120)
const WORLD_SIZE := Vector2(160.0, 120.0)

const CHUNK_W := 16
const CHUNK_H := 15
## 320×240(4배 격자)에서는 더 잘게 나눈 8×8 청크를 써서 노는 표면 근처만 계산한다.
const FINE_CHUNK_W := 8
const FINE_CHUNK_H := 8

# 자주 쓰는 값 (성능을 위해 지역 상수로)
const EMPTY := 0
const SAND := 1
const WATER := 2
const STONE := 3
const WOOD := 4
const FIRE := 5
const SMOKE := 6
const ASH := 7
const COPPER := 8
const IRON := 9
const ALUMINUM := 10
const GLASS := 11
const ICE := 12
const OIL := 13
const GUNPOWDER := 14
const LAVA := 15
const STEAM := 16
const ACID := 17
const HEATER := 18

const AMBIENT := 20.0

## 증기가 물로 응결하는 온도(°C). 이 아래로 떨어지면 확률적으로 응결한다.
const STEAM_CONDENSE_TEMP := 85.0
## 응결 확률: 기준 온도에서 틱당 6/255, 25°C 더 차가워지면 200/255.
const STEAM_CONDENSE_MIN := 6
const STEAM_CONDENSE_MAX := 200
## 증기 수명(틱). 온도 기반 응결이 주된 규칙이고, 이 수명은 안전장치다.
## life는 1바이트라 255를 넘지 않게 잡는다(넘으면 값이 잘려 오히려 짧아진다).
const STEAM_LIFE_MIN := 200
const STEAM_LIFE_SPAN := 55
## 위가 막혔을 때 관을 따라 내려가는 확률(3분의 2).
const STEAM_DOWN_CHANCE := 3

## 침식 설정 (alpha.6): 물이 흐르며 모래에 부딪히면 일정 확률로 모래를 흐름 방향으로 밀어낸다.
## 값이 클수록 침식이 드물다(1/8 = 8번 중 1번).
const EROSION_SIDE_MASK := 7
const EROSION_DOWN_MASK := 15
## 이번 틱에 물이 이만큼 움직였을 때만 침식한다(잔잔한 물에서는 모래가 그대로).
const EROSION_FLOW_MIN := 10

## 열 계산은 2틱마다(≈15 Hz). 모바일 예산 확보용.
const THERMAL_EVERY := 2
const THERMAL_STEP := 0.85
const AIR_COOL := 0.012

## 이 격자의 실제 크기(기본 160×120, 넓은 정밀 320×240)와 월드 좌표 기준 칸 크기.
var w: int = WIDTH
var h: int = HEIGHT
var n: int = N
var cw: int = CHUNK_W
var ch: int = CHUNK_H
var chunks_x: int = 10
var chunks_y: int = 8
var chunk_count: int = 80
## 월드 1칸(1.0)에 대응하는 격자 칸 수의 역수. 160×120 → 1.0, 320×240 → 0.5.
var cell_size: float = 1.0
## 열 계산 주기(틱). 기본 2(15 Hz), 320×240은 3(10 Hz)으로 둔다.
var thermal_every: int = THERMAL_EVERY
## RGB 재계산이 필요한 청크 표시.
var rgb_dirty: PackedByteArray
## 마지막 update_rgb()에서 실제로 다시 그린 청크 수(0이면 텍스처 갱신을 건너뛴다).
var rgb_dirty_count: int = 0
var _rgb_full_dirty: bool = true

var cells: PackedByteArray
var life: PackedByteArray
var temp: PackedFloat32Array
var moved: PackedByteArray
var shade: PackedByteArray
var rgb_buffer: PackedByteArray
## 칸→청크 번호. 320×240(청크 1200개)은 1바이트에 안 들어가므로 32비트 정수로 둔다.
var cell_chunk: PackedInt32Array
## 청크 번호 → 청크 열·행 (이웃 청크 깨우기용, 나눗셈을 피한다).
var chunk_cx: PackedInt32Array
var chunk_cy: PackedInt32Array
## 이번 틱에 이미 깨운 청크 경계 방향(bit). 같은 방향은 한 번만 깨워 배열 쓰기를 줄인다.
var chunk_wake: PackedByteArray
var cell_edge: PackedByteArray
var chunk_active: PackedByteArray
var chunk_next: PackedByteArray
var heat_active: PackedByteArray
var heat_next: PackedByteArray
var solid: PackedByteArray
## 증기의 진행 방향(0=아직 없음, 1=오른쪽, 2=왼쪽). 관을 따라 한 방향으로 흐르게 한다.
var steam_dir: PackedByteArray
var chunk_nbrs: Array = []

var tick_count: int = 0
var active_count: int = 0
var powder_count: int = 0
var liquid_count: int = 0
var gas_count: int = 0
var fire_count: int = 0
var water_count: int = 0
var lava_count: int = 0
## 이번 틱에 물이 실제로 움직인 횟수. 침식은 물이 흐르고 있을 때만 일어난다.
var water_moves: int = 0
var static_count: int = 0
var heat_chunk_count: int = 0
## 가장 높은 셀 온도(°C). HUD 표시용.
var max_temp: float = AMBIENT

## 진공 여부 (공기 없음 — 불·바람·연소 불가)
var in_vacuum: bool = false

## 전역 바람 벡터 (칸/틱 근사).
var wind: Vector2 = Vector2.ZERO

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _base_r: PackedByteArray
var _base_g: PackedByteArray
var _base_b: PackedByteArray
var _cond: PackedFloat32Array
var _rate: PackedFloat32Array
var _cap: PackedFloat32Array
var _density: PackedFloat32Array
var _source: PackedFloat32Array
var _init_temp: PackedFloat32Array
var _ignite: PackedFloat32Array
var _flammable: PackedByteArray
var _corrodible: PackedByteArray
var _kind: PackedByteArray
var _solid_marked: PackedInt32Array = PackedInt32Array()
## 열별 액체 표면 y (없으면 999). update_rgb()에서 갱신한다.
var col_surface: PackedInt32Array = PackedInt32Array()
## 수면 계산용 행별 액체 칸 수 버퍼(매번 새로 만들지 않는다).
var _row_counts: PackedInt32Array = PackedInt32Array()
## 액체가 있는 열들의 표면 중앙값(장면 전체 물높이 근사). 부력 계산용.
var surface_y: int = 999
## 화면에서 붉게/푸르게 표시할 셀 목록 (열 계산 때 갱신)
var hot_list: PackedInt32Array = PackedInt32Array()
var _has_solid := false
var _thermal_frame := 0


func _init(width: int = WIDTH, height: int = HEIGHT) -> void:
	w = width
	h = height
	n = w * h
	if n > 40000:
		cw = FINE_CHUNK_W
		ch = FINE_CHUNK_H
		thermal_every = 3
	chunks_x = w / cw
	chunks_y = h / ch
	chunk_count = chunks_x * chunks_y
	cell_size = WORLD_SIZE.x / float(w)
	cells = PackedByteArray()
	cells.resize(n)
	life = PackedByteArray()
	life.resize(n)
	temp = PackedFloat32Array()
	temp.resize(n)
	temp.fill(AMBIENT)
	moved = PackedByteArray()
	moved.resize(n)
	shade = PackedByteArray()
	shade.resize(n)
	rgb_buffer = PackedByteArray()
	rgb_buffer.resize(n * 3)
	cell_chunk = PackedInt32Array()
	cell_chunk.resize(n)
	chunk_wake = PackedByteArray()
	chunk_wake.resize(chunk_count)
	chunk_cx = PackedInt32Array()
	chunk_cy = PackedInt32Array()
	chunk_cx.resize(chunk_count)
	chunk_cy.resize(chunk_count)
	for ci in range(chunk_count):
		chunk_cx[ci] = ci % chunks_x
		chunk_cy[ci] = ci / chunks_x
	cell_edge = PackedByteArray()
	cell_edge.resize(n)
	chunk_active = PackedByteArray()
	chunk_active.resize(chunk_count)
	chunk_next = PackedByteArray()
	chunk_next.resize(chunk_count)
	heat_active = PackedByteArray()
	heat_active.resize(chunk_count)
	heat_next = PackedByteArray()
	heat_next.resize(chunk_count)
	rgb_dirty = PackedByteArray()
	rgb_dirty.resize(chunk_count)
	solid = PackedByteArray()
	solid.resize(n)
	steam_dir = PackedByteArray()
	steam_dir.resize(n)
	col_surface = PackedInt32Array()
	col_surface.resize(w)
	col_surface.fill(999)
	_row_counts = PackedInt32Array()
	_row_counts.resize(h)

	_base_r = PackedByteArray()
	_base_g = PackedByteArray()
	_base_b = PackedByteArray()
	_base_r.resize(M.COUNT)
	_base_g.resize(M.COUNT)
	_base_b.resize(M.COUNT)
	for m in range(M.COUNT):
		var c: Color = M.COLORS[m]
		_base_r[m] = clampi(int(round(c.r * 255.0)), 12, 246)
		_base_g[m] = clampi(int(round(c.g * 255.0)), 12, 246)
		_base_b[m] = clampi(int(round(c.b * 255.0)), 12, 246)

	_cond = PackedFloat32Array(M.CONDUCT)
	_rate = PackedFloat32Array(M.THERMAL_RATE)
	_cap = PackedFloat32Array()
	_cap.resize(M.COUNT)
	for m in range(M.COUNT):
		_cap[m] = 0.39 / float(M.HEAT_CAP[m])
	_density = PackedFloat32Array(M.DENSITY)
	_source = PackedFloat32Array(M.SOURCE_TEMP)
	_init_temp = PackedFloat32Array(M.INITIAL_TEMP)
	_ignite = PackedFloat32Array(M.IGNITE_TEMP)
	_flammable = PackedByteArray()
	_flammable.resize(M.COUNT)
	_corrodible = PackedByteArray()
	_corrodible.resize(M.COUNT)
	_kind = PackedByteArray()
	_kind.resize(M.COUNT)
	for m in range(M.COUNT):
		_flammable[m] = 1 if M.FLAMMABLE[m] else 0
		_corrodible[m] = 1 if M.CORRODIBLE[m] else 0
		_kind[m] = int(M.KIND[m])

	# 칸마다 고정된 밝기 변화(±6) + 칸→청크 색인
	for y in range(h):
		var cy := y / ch
		for x in range(w):
			var i := y * w + x
			var hv := (i * 2654435761) & 0xFFFFFFFF
			shade[i] = 8 + int(hv % 13) - 6
			cell_chunk[i] = cy * chunks_x + (x / cw)
			var lx := x % cw
			var ly := y % ch
			var em := 0
			if lx == 0:
				em |= 1
			if lx == cw - 1:
				em |= 2
			if ly == 0:
				em |= 4
			if ly == ch - 1:
				em |= 8
			cell_edge[i] = em

	# 청크별 이웃 목록(자기 자신 포함 3×3)
	for cy in range(chunks_y):
		for cx in range(chunks_x):
			var list: Array = []
			for ny in range(maxi(0, cy - 1), mini(chunks_y - 1, cy + 1) + 1):
				for nx in range(maxi(0, cx - 1), mini(chunks_x - 1, cx + 1) + 1):
					list.append(ny * chunks_x + nx)
			chunk_nbrs.append(list)

	_rng.seed = 0x2F6E2B1
	update_rgb()


func reset_rng(seed_value: int = 0x2F6E2B1) -> void:
	_rng.seed = seed_value if seed_value != 0 else 1


func idx(x: int, y: int) -> int:
	return y * w + x


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < w and y >= 0 and y < h


func get_cell(x: int, y: int) -> int:
	if x < 0 or x >= w or y < 0 or y >= h:
		return STONE
	return cells[y * w + x]


func get_temp(x: int, y: int) -> float:
	if x < 0 or x >= w or y < 0 or y >= h:
		return AMBIENT
	return temp[y * w + x]


func set_temp(x: int, y: int, value: float) -> void:
	if x < 0 or x >= w or y < 0 or y >= h:
		return
	var i := y * w + x
	temp[i] = value
	_mark_heat(i)


func set_cell(x: int, y: int, material: int, life_value: int = 0) -> void:
	if x < 0 or x >= w or y < 0 or y >= h:
		return
	var i := y * w + x
	var lv := life_value
	# 불·연기·증기는 수명이 있어야 제대로 동작한다(0이면 바로 꺼지거나 응결한다).
	if lv <= 0 and (material == FIRE or material == SMOKE or material == STEAM):
		lv = _initial_life(material)
	_change(i, material, lv)
	temp[i] = _init_temp[material]
	if _source[material] > 0.0 or absf(_init_temp[material] - AMBIENT) > 0.5:
		_mark_heat(i)


func set_vacuum(value: bool) -> void:
	in_vacuum = value
	if in_vacuum:
		wind = Vector2.ZERO


func clear() -> void:
	cells.fill(EMPTY)
	life.fill(0)
	temp.fill(AMBIENT)
	moved.fill(0)
	solid.fill(0)
	steam_dir.fill(0)
	_solid_marked.clear()
	chunk_active.fill(0)
	chunk_next.fill(0)
	heat_active.fill(0)
	heat_next.fill(0)
	rgb_dirty.fill(1)
	_rgb_full_dirty = true
	wind = Vector2.ZERO
	col_surface.fill(999)
	surface_y = 999
	tick_count = 0
	active_count = 0
	powder_count = 0
	liquid_count = 0
	gas_count = 0
	fire_count = 0
	water_count = 0
	lava_count = 0
	static_count = 0
	heat_chunk_count = 0


# ---------------------------------------------------------------- 강체 마스크

## 강체가 차지하는 칸을 표시한다. 입자는 이 칸으로 들어가지 못한다.
func clear_solid() -> void:
	var sm := solid
	for k in range(_solid_marked.size()):
		sm[_solid_marked[k]] = 0
	_solid_marked.clear()
	_has_solid = false


## 반환값: 0 = 칸이 비었거나 밀어낼 입자 없음, 1 = 입자가 선체 칸에 갇힘(주변에 빈칸 없음, 배 바깥 물),
## 2 = 공기실 쪽으로는 밀지 않음(push_block 때문에 못 밀어냄 — 배 안쪽 물).
func mark_solid(i: int, push_block = null) -> int:
	if solid[i] != 0:
		return 0
	solid[i] = 1
	_solid_marked.append(i)
	_has_solid = true
	if cells[i] != EMPTY:
		return _push_out(i, push_block)
	return 0


func is_solid(x: int, y: int) -> bool:
	if x < 0 or x >= w or y < 0 or y >= h:
		return false
	return solid[y * w + x] != 0


## 강체가 밀고 들어온 칸의 입자를 가까운 빈 칸으로 밀어낸다.
## 단단한 칸(solid)을 만나면 그 방향으로는 멈춘다 — 배 밑바닥을 뚫고 공기실로 물이 텔레포트하지 않게.
## push_block(선택, Dictionary): 이번 강체의 공기실 칸 번호 집합. 그쪽으로는 밀어내지 않는다(alpha.7) —
## 배가 물에 잠기며 밀어낸 물이 바닥을 타고 공기실 안으로 거꾸로 밀려 들어가던 것을 막는다.
## 배 안의 물은 위에서 넘치거나 물을 부을 때만 들어온다.
func _push_out(i: int, push_block = null) -> int:
	var x := i % w
	var y := i / w
	var blocked := false
	# 위로 1~4칸 (단단한 칸을 만나면 중단)
	for up in range(1, 5):
		var ny := y - up
		if ny < 0:
			break
		var j := ny * w + x
		if solid[j] != 0:
			break
		if push_block != null and push_block.has(j):
			blocked = true
			break
		if cells[j] == EMPTY:
			_move(i, j)
			return 0
	# 옆으로 1~2칸
	for dx in [-1, 1]:
		for dy in range(-1, 2):
			var nx: int = x + dx
			var ny2: int = y + dy
			if nx < 0 or nx >= w or ny2 < 0 or ny2 >= h:
				continue
			var j2: int = ny2 * w + nx
			if push_block != null and push_block.has(j2):
				blocked = true
				continue
			if solid[j2] == 0 and cells[j2] == EMPTY:
				_move(i, j2)
				return 0
	# 아래로 1~4칸 (단단한 칸을 만나면 중단)
	for down in range(1, 5):
		var ny3 := y + down
		if ny3 >= h:
			break
		var j3 := ny3 * w + x
		if solid[j3] != 0:
			break
		if push_block != null and push_block.has(j3):
			blocked = true
			break
		if cells[j3] == EMPTY:
			_move(i, j3)
			return 0
	# 자리를 못 찾으면 입자를 지우지 않고 그 칸에 둔다(강체가 비키면 다시 움직인다).
	return 2 if blocked else 1


# ---------------------------------------------------------------- 그리기(붓)

## 원형 붓으로 칠한다. 반환값: 바뀐 칸 수.
## collect(선택, Dictionary) 를 넘기면 이번에 칠해진(또는 이미 같은 재질이라 남아 있는) 칸 번호를
## 빠짐없이 담는다(alpha.7 — 중력 물체 획에서 칠한 칸과 기록 칸이 어긋나 잔해가 남던 문제 수정).
func paint_circle(center: Vector2, material: int, radius: float, collect = null) -> int:
	var cx := int(round(center.x))
	var cy := int(round(center.y))
	var r := int(ceil(radius))
	if r < 0:
		r = 0
	var r2 := radius * radius
	var y0 := maxi(0, cy - r)
	var y1 := mini(h - 1, cy + r)
	var x0 := maxi(0, cx - r)
	var x1 := mini(w - 1, cx + r)
	var changed := 0
	for yy in range(y0, y1 + 1):
		var dy := yy - cy
		var row := yy * w
		for xx in range(x0, x1 + 1):
			var dx := xx - cx
			if float(dx * dx + dy * dy) > r2:
				continue
			var i := row + xx
			if solid[i] != 0 and material != EMPTY:
				continue
			if collect != null:
				collect[i] = material
			var cur := cells[i]
			if cur == material:
				if material == FIRE or material == SMOKE or material == STEAM:
					life[i] = _initial_life(material)
				continue
			_change(i, material, _initial_life(material))
			temp[i] = _init_temp[material]
			if _source[material] > 0.0 or absf(_init_temp[material] - AMBIENT) > 0.5:
				_mark_heat(i)
			changed += 1
	return changed


func erase_circle(center: Vector2, radius: float) -> int:
	return paint_circle(center, EMPTY, radius)


func _initial_life(material: int) -> int:
	if material == FIRE:
		return 24 + (_rng.randi() % 22)
	if material == SMOKE:
		return 110 + (_rng.randi() % 130)
	if material == STEAM:
		return STEAM_LIFE_MIN + (_rng.randi() % STEAM_LIFE_SPAN)
	return 0


## 뜨거운 증기를 만든다. 물·액체에서 올라온 증기는 생성 온도(110°C) 이상으로 시작해
## 관을 타고 이동하는 동안 식어야 응결한다.
func _make_steam(i: int) -> void:
	_change(i, STEAM, _initial_life(STEAM))
	if temp[i] < _init_temp[STEAM]:
		temp[i] = _init_temp[STEAM]
		_mark_heat(i)


## 바람 브러시: 원 안의 연기·재·불·증기를 드래그 방향으로 밀고 전역 바람을 세운다.
## 진공에서는 공기가 없으므로 아무 일도 하지 않는다.
func apply_wind_brush(center: Vector2, radius: float, direction: Vector2, strength: float) -> int:
	if in_vacuum:
		return 0
	if direction.length_squared() < 1e-6:
		return 0
	var dir := direction.normalized()
	wind = wind.lerp(dir * clampf(strength, 0.4, 3.0), 0.6)
	var cx := int(round(center.x))
	var cy := int(round(center.y))
	var r := int(ceil(radius))
	var r2 := radius * radius
	var step_x := 0
	var step_y := 0
	if absf(dir.x) >= absf(dir.y):
		step_x = 1 if dir.x > 0.0 else -1
	else:
		step_y = 1 if dir.y > 0.0 else -1
	var y0 := maxi(0, cy - r)
	var y1 := mini(h - 1, cy + r)
	var x0 := maxi(0, cx - r)
	var x1 := mini(w - 1, cx + r)
	var affected := 0
	moved.fill(0)
	for yy in range(y0, y1 + 1):
		var dy := yy - cy
		var row := yy * w
		for xx in range(x0, x1 + 1):
			var dx := xx - cx
			if float(dx * dx + dy * dy) > r2:
				continue
			var i := row + xx
			if moved[i] != 0:
				continue
			var m := cells[i]
			if m == WATER or m == OIL or m == ACID:
				# 물도 바람에 밀린다(파도). 표면의 물은 솟아올랐다가 옆으로 퍼져 물결이 된다.
				if (_rng.randi() & 1) == 0:
					continue
				if yy > 0 and (_rng.randi() & 1) == 0:
					var upj := i - w
					if cells[upj] == EMPTY and solid[upj] == 0:
						_move(i, upj)
						affected += 1
						continue
			elif m != FIRE and m != SMOKE and m != ASH and m != STEAM:
				continue
			# 2칸 밀어 보고, 막혀 있으면 1칸만 민다.
			var nx := xx + step_x * 2
			var ny := yy + step_y * 2
			if nx >= 0 and nx < w and ny >= 0 and ny < h:
				var j := ny * w + nx
				if cells[j] == EMPTY and solid[j] == 0:
					_move(i, j)
					affected += 1
					continue
			nx = xx + step_x
			ny = yy + step_y
			if nx >= 0 and nx < w and ny >= 0 and ny < h:
				var j2 := ny * w + nx
				if cells[j2] == EMPTY and solid[j2] == 0:
					_move(i, j2)
					affected += 1
	return affected


# ---------------------------------------------------------------- 시뮬레이션

func tick() -> void:
	tick_count += 1
	water_moves = 0
	_thermal_tick()
	moved.fill(0)
	chunk_next.fill(0)
	chunk_wake.fill(0)
	if active_count > 0:
		if powder_count + liquid_count > 0:
			_tick_pass_down()
		if gas_count > 0:
			_tick_pass_up()
	# 열별 액체 표면은 부력 계산용으로 몇 틱에 한 번만 갱신한다.
	# 표면이 아직 한 번도 계산되지 않았으면(장면을 막 만든 직후) 바로 계산한다.
	if ((tick_count % 6) == 0 or int(surface_y) >= 999) and liquid_count > 0 and _has_solid:
		_refresh_surface()
	# 다음 틱에는 "이번 틱에 무언가 움직인 청크"만 활성으로 남는다.
	var tmp := chunk_active
	chunk_active = chunk_next
	chunk_next = tmp
	wind *= 0.90
	if wind.length_squared() < 0.0004:
		wind = Vector2.ZERO


func _tick_pass_down() -> void:
	var cs := cells
	var mv := moved
	var ca := chunk_active
	var flip: bool = (tick_count & 1) == 1
	for cy in range(chunks_y - 1, -1, -1):
		var y_start := cy * ch
		var y_end := y_start + ch - 1
		for cxk in range(chunks_x):
			var cx: int = (chunks_x - 1 - cxk) if flip else cxk
			var ci := cy * chunks_x + cx
			if ca[ci] == 0:
				continue
			var x0 := cx * cw
			var x1 := x0 + cw - 1
			for y in range(y_end, y_start - 1, -1):
				var row := y * w
				for k in range(cw):
					var x: int = (x1 - k) if flip else (x0 + k)
					var i := row + x
					if mv[i] != 0:
						continue
					var m := cs[i]
					if m == EMPTY:
						continue
					var kd := int(_kind[m])
					if kd == M.KIND_POWDER:
						_update_powder(i, x, y, m)
					elif kd == M.KIND_LIQUID:
						_update_liquid(i, x, y, m)


func _tick_pass_up() -> void:
	var cs := cells
	var mv := moved
	var ca := chunk_active
	var flip: bool = (tick_count & 1) == 1
	for cy in range(chunks_y):
		var y_start := cy * ch
		var y_end := y_start + ch - 1
		for cxk in range(chunks_x):
			var cx: int = (chunks_x - 1 - cxk) if flip else cxk
			var ci := cy * chunks_x + cx
			if ca[ci] == 0:
				continue
			var x0 := cx * cw
			var x1 := x0 + cw - 1
			for y in range(y_start, y_end + 1):
				var row := y * w
				for k in range(cw):
					var x: int = (x1 - k) if flip else (x0 + k)
					var i := row + x
					if mv[i] != 0:
						continue
					var m := cs[i]
					if m == FIRE:
						_update_fire(i, x, y)
					elif m == SMOKE:
						_update_smoke(i, x, y)
					elif m == STEAM:
						_update_steam(i, x, y)


func _update_powder(i: int, x: int, y: int, m: int) -> void:
	var cs := cells
	if y + 1 < h:
		var below := i + w
		if solid[below] == 0:
			var bm := cs[below]
			if bm == EMPTY:
				_move(i, below)
				return
			if bm != m:
				var bk := int(_kind[bm])
				if bk == M.KIND_LIQUID or bk == M.KIND_GAS:
					# 무거운 가루는 액체·기체 속을 가라앉고, 가벼운 재는 뜬다
					if _density[m] > _density[bm]:
						_swap(i, below)
						return
		# 대각선 아래
		var first_right := (_rng.randi() & 1) == 0
		if first_right:
			if x < w - 1 and cs[below + 1] == EMPTY and solid[below + 1] == 0:
				_move(i, below + 1)
				return
			if x > 0 and cs[below - 1] == EMPTY and solid[below - 1] == 0:
				_move(i, below - 1)
				return
		else:
			if x > 0 and cs[below - 1] == EMPTY and solid[below - 1] == 0:
				_move(i, below - 1)
				return
			if x < w - 1 and cs[below + 1] == EMPTY and solid[below + 1] == 0:
				_move(i, below + 1)
				return
	if m == GUNPOWDER:
		chunk_next[int(cell_chunk[i])] = 1
		_check_powder_heat(i, x, y)
		if _wind_drift(i, x, y, 1.0):
			return
	elif m == ASH:
		if _wind_drift(i, x, y, 1.0):
			return


func _update_liquid(i: int, x: int, y: int, m: int) -> void:
	var cs := cells
	if m == WATER:
		# 인접한 불을 끄고 함께 증기가 된다
		if fire_count > 0:
			if x > 0 and cs[i - 1] == FIRE:
				_change(i - 1, SMOKE, 60)
				_make_steam(i)
				return
			if x < w - 1 and cs[i + 1] == FIRE:
				_change(i + 1, SMOKE, 60)
				_make_steam(i)
				return
			if y > 0 and cs[i - w] == FIRE:
				_change(i - w, SMOKE, 60)
				_make_steam(i)
				return
			if y < h - 1 and cs[i + w] == FIRE:
				_change(i + w, SMOKE, 60)
				_make_steam(i)
				return
		# 용암과 만나면 돌 + 증기 (용암이 한 칸이라도 있을 때만 이웃을 확인한다)
		if lava_count > 0:
			var lj := _lava_neighbor(i, x, y)
			if lj >= 0:
				_change(lj, STONE)
				_make_steam(i)
				return
	elif m == LAVA:
		if water_count > 0:
			var wj := _water_neighbor(i, x, y)
			if wj >= 0:
				_make_steam(wj)
				_change(i, STONE)
				return
	elif m == ACID:
		chunk_next[int(cell_chunk[i])] = 1
		_try_corrode(i, x, y)

	# 아래로
	if y + 1 < h:
		var below := i + w
		if solid[below] == 0:
			var bm := cs[below]
			if bm == EMPTY:
				_move(i, below)
				return
			if bm != m:
				var bk := int(_kind[bm])
				if bk == M.KIND_LIQUID:
					if _density[m] > _density[bm] + 0.05:
						_swap(i, below)
						return
				elif bk == M.KIND_GAS:
					_swap(i, below)
					return
				elif bm == SAND and m == WATER and water_moves >= EROSION_FLOW_MIN and (_rng.randi() & EROSION_DOWN_MASK) == 0:
					# 물이 위에서 쏟아져 내려와 모래에 부딪히면 모래를 옆으로 밀어낸다(침식).
					var sdir := 1 if ((_rng.randi() & 1) == 0) else -1
					_wash_sand(below, x, y + 1, sdir)
		# 대각선 아래
		var first_right := (_rng.randi() & 1) == 0
		if first_right:
			if x < w - 1 and cs[below + 1] == EMPTY and solid[below + 1] == 0:
				_move(i, below + 1)
				return
			if x > 0 and cs[below - 1] == EMPTY and solid[below - 1] == 0:
				_move(i, below - 1)
				return
		else:
			if x > 0 and cs[below - 1] == EMPTY and solid[below - 1] == 0:
				_move(i, below - 1)
				return
			if x < w - 1 and cs[below + 1] == EMPTY and solid[below + 1] == 0:
				_move(i, below + 1)
				return
	# 옆으로 퍼짐
	var side_first := 1 if ((_rng.randi() & 1) == 0) else -1
	for s in range(2):
		var dir: int = side_first if s == 0 else -side_first
		var nx := x + dir
		if nx < 0 or nx >= w:
			continue
		var j := i + dir
		if solid[j] != 0:
			continue
		var sm := cs[j]
		if sm == EMPTY:
			_move(i, j)
			return
		if sm == m:
			continue
		var sk := int(_kind[sm])
		if sk == M.KIND_GAS:
			_swap(i, j)
			return
		# 물이 옆으로 흐르며 노출된 모래에 부딪히면 흐름 방향으로 모래를 밀어낸다(파도·흐름 침식).
		if sm == SAND and m == WATER and water_moves >= EROSION_FLOW_MIN and (_rng.randi() & EROSION_SIDE_MASK) == 0:
			if _wash_sand(j, nx, y, dir):
				_move(i, j)
				return


## 물 흐름에 의한 모래 침식 (alpha.6).
## 모래의 위가 비어 있거나 액체인 '노출된' 모래만, 흐름 방향(dx) 칸이 비어 있거나 물이면
## 그쪽으로 한 칸 밀려난다. 물은 모래가 비킨 자리로 들어간다.
## → 파도·쏟아지는 물·바람이 모래 언덕의 바깥층을 조금씩 깎아 물 흐름 방향으로 옮긴다.
func _wash_sand(i: int, x: int, y: int, dx: int) -> bool:
	var cs := cells
	var gw := w
	if y > 0:
		var upm := cs[i - gw]
		if upm != EMPTY and int(_kind[upm]) != M.KIND_LIQUID:
			return false
	var nx := x + dx
	if nx < 0 or nx >= gw:
		return false
	var j := i + dx
	if solid[j] != 0:
		return false
	var jm := cs[j]
	if jm == EMPTY:
		_move(i, j)
		return true
	if jm == WATER:
		_swap(i, j)
		return true
	return false


func _check_powder_heat(i: int, x: int, y: int) -> void:
	var cs := cells
	var hot := false
	if x > 0 and cs[i - 1] == FIRE:
		hot = true
	elif x < w - 1 and cs[i + 1] == FIRE:
		hot = true
	elif y > 0 and cs[i - w] == FIRE:
		hot = true
	elif y < h - 1 and cs[i + w] == FIRE:
		hot = true
	if not hot and (_lava_neighbor(i, x, y) >= 0 or _hot_solid_neighbor(i, x, y)):
		hot = true
	if hot and (_rng.randi() & 7) == 0:
		explode(x, y, 5)


func _hot_solid_neighbor(i: int, x: int, y: int) -> bool:
	var cs := cells
	if x > 0 and cs[i - 1] == HEATER and temp[i - 1] > 150.0:
		return true
	if x < w - 1 and cs[i + 1] == HEATER and temp[i + 1] > 150.0:
		return true
	if y > 0 and cs[i - w] == HEATER and temp[i - w] > 150.0:
		return true
	if y < h - 1 and cs[i + w] == HEATER and temp[i + w] > 150.0:
		return true
	return false


func _lava_neighbor(i: int, x: int, y: int) -> int:
	var cs := cells
	if x > 0 and cs[i - 1] == LAVA:
		return i - 1
	if x < w - 1 and cs[i + 1] == LAVA:
		return i + 1
	if y > 0 and cs[i - w] == LAVA:
		return i - w
	if y < h - 1 and cs[i + w] == LAVA:
		return i + w
	return -1


func _water_neighbor(i: int, x: int, y: int) -> int:
	var cs := cells
	if x > 0 and cs[i - 1] == WATER:
		return i - 1
	if x < w - 1 and cs[i + 1] == WATER:
		return i + 1
	if y > 0 and cs[i - w] == WATER:
		return i - w
	if y < h - 1 and cs[i + w] == WATER:
		return i + w
	return -1


func _try_corrode(i: int, x: int, y: int) -> void:
	var cs := cells
	for d in [-1, 1, -w, w]:
		var j: int = i + d
		if d == -1 and x == 0:
			continue
		if d == 1 and x == w - 1:
			continue
		if j < 0 or j >= n:
			continue
		var nm := cs[j]
		if nm == EMPTY:
			continue
		if _corrodible[nm] == 0:
			continue
		if (_rng.randi() % 100) < 6:
			_change(j, EMPTY)
			if (_rng.randi() & 1) == 0:
				_change(i, SMOKE, 70)
			return


func _update_fire(i: int, x: int, y: int) -> void:
	var cs := cells
	# 불은 수명이 있으므로 움직이지 않아도 매 틱 처리해야 한다.
	chunk_next[int(cell_chunk[i])] = 1
	if in_vacuum:
		# 산소가 없으면 바로 꺼진다
		_change(i, SMOKE, 50)
		return
	# 물이 옆에 닿으면 꺼진다 (물 쪽 패스가 놓친 경우의 안전장치)
	if (x > 0 and cs[i - 1] == WATER) or (x < w - 1 and cs[i + 1] == WATER) \
			or (y > 0 and cs[i - w] == WATER) or (y < h - 1 and cs[i + w] == WATER):
		_make_steam(i)
		return
	# 주변 가연물에 옮겨붙기
	if x > 0:
		_try_ignite(i - 1)
	if x < w - 1:
		_try_ignite(i + 1)
	if y > 0:
		_try_ignite(i - w)
	if y < h - 1:
		_try_ignite(i + w)
	# 수명
	var lf := int(life[i]) - 1
	if lf <= 0:
		if (_rng.randi() % 100) < 58:
			_change(i, SMOKE, 110 + (_rng.randi() % 130))
		else:
			_change(i, ASH, 0)
		return
	life[i] = lf
	temp[i] = 700.0
	_mark_heat(i)
	# 불꽃은 제자리에서 타오르다 가끔 위로 오른다
	var r := _rng.randi() % 100
	if r < 16 and y > 0:
		var up := i - w
		var um := cs[up]
		if um == EMPTY and solid[up] == 0:
			_move(i, up)
			return
		if um == SMOKE:
			_swap(i, up)
			return
	elif r >= 16 and r < 26 and y > 0:
		var nx := x + (1 if ((_rng.randi() & 1) == 0) else -1)
		if nx >= 0 and nx < w:
			var j := i - w + (nx - x)
			if cs[j] == EMPTY and solid[j] == 0:
				_move(i, j)
				return
	elif r >= 26 and r < 38:
		var nx2 := x + (1 if ((_rng.randi() & 1) == 0) else -1)
		if nx2 >= 0 and nx2 < w:
			var j2 := i + (nx2 - x)
			if cs[j2] == EMPTY and solid[j2] == 0:
				_move(i, j2)
				return
	_wind_drift(i, x, y, 0.8)


func _try_ignite(n: int) -> void:
	if in_vacuum:
		return
	var nm := cells[n]
	if _flammable[nm] == 0:
		return
	if (_rng.randi() % 100) >= 9:
		return
	if nm == GUNPOWDER:
		explode(n % w, n / w, 5)
	else:
		_change(n, FIRE, 24 + (_rng.randi() % 22))


## 화약 폭발: 반경 안의 화약에 연쇄 점화, 가연물은 불, 그 밖은 날린다.
func explode(cx: int, cy: int, radius: int) -> void:
	var r2 := radius * radius
	for yy in range(maxi(0, cy - radius), mini(h - 1, cy + radius) + 1):
		for xx in range(maxi(0, cx - radius), mini(w - 1, cx + radius) + 1):
			var dx := xx - cx
			var dy := yy - cy
			if dx * dx + dy * dy > r2:
				continue
			var j := yy * w + xx
			if solid[j] != 0:
				continue
			var nm := cells[j]
			if nm == EMPTY:
				if (dx * dx + dy * dy) <= (radius * radius) / 3 and (_rng.randi() % 3) == 0:
					_change(j, FIRE, 20 + (_rng.randi() % 20))
				continue
			if nm == GUNPOWDER or _flammable[nm] == 1:
				_change(j, FIRE, 26 + (_rng.randi() % 24))
			elif nm == STONE or nm == COPPER or nm == IRON or nm == ALUMINUM or nm == GLASS:
				pass
			elif _kind[nm] == M.KIND_LIQUID:
				_make_steam(j)
			else:
				_change(j, EMPTY)
	_change(idx(cx, cy), FIRE, 40)


func _update_smoke(i: int, x: int, y: int) -> void:
	var cs := cells
	chunk_next[int(cell_chunk[i])] = 1
	var lf := int(life[i]) - 1
	if lf <= 0:
		_change(i, EMPTY)
		return
	life[i] = lf
	if _wind_drift(i, x, y, 1.0):
		return
	var r := _rng.randi() % 100
	if r < 58 and y > 0:
		var up := i - w
		if cs[up] == EMPTY and solid[up] == 0:
			_move(i, up)
			return
	if r < 78 and y > 0:
		var nx := x + (1 if ((_rng.randi() & 1) == 0) else -1)
		if nx >= 0 and nx < w:
			var j := i - w + (nx - x)
			if cs[j] == EMPTY and solid[j] == 0:
				_move(i, j)
				return
	if r >= 78:
		var nx2 := x + (1 if ((_rng.randi() & 1) == 0) else -1)
		if nx2 >= 0 and nx2 < w:
			var j2 := i + (nx2 - x)
			if cs[j2] == EMPTY and solid[j2] == 0:
				_move(i, j2)
				return


## 증기 이동 (alpha.3 개선)
##  1) 온도로 응결을 판단한다 — 관을 타고 이동하는 동안에는 뜨겁게 유지되고,
##     차가운 유리·얼음·공기에 열을 뺏겨 85°C 아래로 떨어지면 물이 된다.
##  2) 위 → 대각선 위 → 옆(관을 따라) → 대각선 아래 순서로 빈 칸을 찾는다.
##     위가 막혀도 옆으로 퍼지고, 천장이 있는 기울어진 관에서는 진행 방향을 유지한 채
##     관을 따라 내려간다(리비히 냉각관).
func _update_steam(i: int, x: int, y: int) -> void:
	var cs := cells
	chunk_next[int(cell_chunk[i])] = 1

	# 1) 온도 기반 응결: 85°C 아래로 떨어지면 확률적으로 물이 된다.
	var t := temp[i]
	if t < STEAM_CONDENSE_TEMP:
		var cold := clampf((STEAM_CONDENSE_TEMP - t) / 25.0, 0.0, 1.0)
		var chance := int(float(STEAM_CONDENSE_MIN) + float(STEAM_CONDENSE_MAX - STEAM_CONDENSE_MIN) * cold)
		if (_rng.randi() & 255) < chance:
			_change(i, WATER)
			return

	# 2) 온도가 계속 높아 응결하지 못한 증기를 위한 안전 수명
	var lf := int(life[i]) - 1
	if lf <= 0:
		_change(i, WATER)
		return
	life[i] = lf

	if _wind_drift(i, x, y, 0.8):
		return

	var dir := _steam_dir_of(i)
	var ndir := -dir
	var up := i - w
	if y > 0:
		# 3) 바로 위 (물·기름·산성액 속에서도 떠오른다).
		#    네 번에 한 번은 대각선으로 비껴 올라가 김 기둥이 곧게 뻗지 않게 한다.
		if (_rng.randi() & 3) == 0:
			var xd := x + dir
			if xd >= 0 and xd < w:
				var jdr := up + dir
				if solid[jdr] == 0 and cs[jdr] == EMPTY:
					_steam_move(i, jdr, dir)
					return
		if solid[up] == 0:
			var um := cs[up]
			if um == EMPTY:
				_steam_move(i, up, dir)
				return
			if um == WATER or um == OIL or um == ACID or um == SMOKE:
				_steam_swap(i, up, dir)
				return
		# 4) 대각선 위 — 진행 방향을 먼저 본다
		var nx := x + dir
		if nx >= 0 and nx < w:
			var jd := up + dir
			if solid[jd] == 0 and cs[jd] == EMPTY:
				_steam_move(i, jd, dir)
				return
		nx = x + ndir
		if nx >= 0 and nx < w:
			var jd2 := up + ndir
			if solid[jd2] == 0 and cs[jd2] == EMPTY:
				_steam_move(i, jd2, ndir)
				return
	# 5) 위가 막혔다 → 옆으로 퍼진다. 관 안에서는 이 이동이 진행 방향으로 이어진다.
	var sx := x + dir
	if sx >= 0 and sx < w:
		var js := i + dir
		if solid[js] == 0:
			var sm := cs[js]
			if sm == EMPTY:
				_steam_move(i, js, dir)
				return
			if sm == SMOKE:
				_steam_swap(i, js, dir)
				return
	var sx2 := x + ndir
	if sx2 >= 0 and sx2 < w:
		var js2 := i + ndir
		if solid[js2] == 0:
			var sm2 := cs[js2]
			if sm2 == EMPTY:
				_steam_move(i, js2, ndir)
				return
			if sm2 == SMOKE:
				_steam_swap(i, js2, ndir)
				return
	# 6) 천장에 막힌 채 아래-옆이 비어 있으면 기체 확산·압력으로 관을 따라 내려간다.
	if y < h - 1 and (_rng.randi() % STEAM_DOWN_CHANCE) != 0:
		if sx >= 0 and sx < w:
			var jb := i + w + dir
			if solid[jb] == 0:
				var bm := cs[jb]
				if bm == EMPTY or bm == SMOKE:
					_steam_move(i, jb, dir)
					return
		if sx2 >= 0 and sx2 < w:
			var jb2 := i + w + ndir
			if solid[jb2] == 0:
				var bm2 := cs[jb2]
				if bm2 == EMPTY or bm2 == SMOKE:
					_steam_move(i, jb2, ndir)
					return


## 증기의 진행 방향(+1 오른쪽, -1 왼쪽). 처음에는 무작위로 정하고 이후 유지된다.
func _steam_dir_of(i: int) -> int:
	var d := int(steam_dir[i])
	if d == 0:
		d = 1 if (_rng.randi() & 1) == 0 else 2
		steam_dir[i] = d
	return 1 if d == 1 else -1


func _steam_move(i: int, j: int, dir: int) -> void:
	steam_dir[j] = 1 if dir > 0 else 2
	steam_dir[i] = 0
	_move(i, j)


func _steam_swap(i: int, j: int, dir: int) -> void:
	var other := int(steam_dir[j])
	steam_dir[j] = 1 if dir > 0 else 2
	steam_dir[i] = other
	_swap(i, j)


func _wind_drift(i: int, x: int, y: int, prob: float) -> bool:
	if in_vacuum:
		return false
	var wl := wind.length()
	if wl < 0.2:
		return false
	if float(_rng.randi() & 255) > minf(255.0, wl * 170.0 * prob):
		return false
	var nx := x
	var ny := y
	if absf(wind.x) >= absf(wind.y):
		nx += 1 if wind.x > 0.0 else -1
	else:
		ny += 1 if wind.y > 0.0 else -1
	if nx < 0 or nx >= w or ny < 0 or ny >= h:
		return false
	var j := ny * w + nx
	if cells[j] != EMPTY or solid[j] != 0:
		return false
	_move(i, j)
	return true


# ---------------------------------------------------------------- 열전도

func _thermal_tick() -> void:
	_thermal_frame += 1
	if _thermal_frame % thermal_every != 0:
		return
	var cs := cells
	var tp := temp
	var ha := heat_active
	var hn := heat_next
	hn.fill(0)
	var step := THERMAL_STEP * 0.25
	var vac := in_vacuum
	var _peak_temp := AMBIENT
	var hot: PackedInt32Array = PackedInt32Array()
	for ci in range(chunk_count):
		if ha[ci] == 0:
			continue
		var cx := ci % chunks_x
		var cy := ci / chunks_x
		var x0 := cx * cw
		var x1 := x0 + cw - 1
		var y0 := cy * ch
		var y1 := y0 + ch - 1
		var chunk_hot := false
		for y in range(y0, y1 + 1):
			var row := y * w
			for x in range(x0, x1 + 1):
				var i := row + x
				var m := cs[i]
				if m == EMPTY:
					continue
				var t := tp[i]
				var src := _source[m]
				if src > 0.0:
					t = src
					tp[i] = t
				# 이웃 4방향 전도: 전도 가중치로 가중 평균을 내고, 물질별 섞임 비율만큼 다가간다.
				var sum := 0.0
				var wsum := 0.0
				var ca := _cond[m]
				if x > 0:
					var mn := cs[i - 1]
					if mn != EMPTY:
						var w: float = ca if ca < _cond[mn] else _cond[mn]
						sum += w * tp[i - 1]
						wsum += w
					elif not vac:
						sum += AIR_COOL * AMBIENT
						wsum += AIR_COOL
				if x < w - 1:
					var mn2 := cs[i + 1]
					if mn2 != EMPTY:
						var w2: float = ca if ca < _cond[mn2] else _cond[mn2]
						sum += w2 * tp[i + 1]
						wsum += w2
					elif not vac:
						sum += AIR_COOL * AMBIENT
						wsum += AIR_COOL
				if y > 0:
					var mn3 := cs[i - w]
					if mn3 != EMPTY:
						var w3: float = ca if ca < _cond[mn3] else _cond[mn3]
						sum += w3 * tp[i - w]
						wsum += w3
					elif not vac:
						sum += AIR_COOL * AMBIENT
						wsum += AIR_COOL
				if y < h - 1:
					var mn4 := cs[i + w]
					if mn4 != EMPTY:
						var w4: float = ca if ca < _cond[mn4] else _cond[mn4]
						sum += w4 * tp[i + w]
						wsum += w4
					elif not vac:
						sum += AIR_COOL * AMBIENT
						wsum += AIR_COOL
				var nt := t
				if wsum > 0.0001:
					var avg := sum / wsum
					var f: float = _rate[m] * (wsum if wsum < 1.0 else 1.0)
					nt = t + (avg - t) * f
				if nt > 1600.0:
					nt = 1600.0
				elif nt < -60.0:
					nt = -60.0
				if src > 0.0:
					tp[i] = src
				else:
					tp[i] = nt
				# 다음 계산에 이 청크(와 이웃)를 남길지 판단
				if nt > 20.5 or nt < 19.5:
					chunk_hot = true
				if nt > _peak_temp:
					_peak_temp = nt
				if nt > 90.0 or nt < 2.0:
					hot.append(i)

				# 상변화·연소 반응
				if m == WATER:
					if nt >= 100.0 and (_rng.randi() & 255) < 4:
						_make_steam(i)
						continue
				elif m == ICE:
					if nt >= 60.0:
						_change(i, WATER)
						continue
				elif m == STEAM:
					# 응결은 _update_steam이 온도(STEAM_CONDENSE_TEMP)로 판단한다.
					# 여기서는 아주 차가워진 증기만 확실히 물로 돌린다(안전장치).
					if nt < 40.0:
						_change(i, WATER)
						continue
				elif m == LAVA:
					if src > 0.0:
						tp[i] = src
				elif _flammable[m] == 1 and m != FIRE:
					if not vac and nt > _ignite[m] and (_rng.randi() & 255) < 10:
						if m == GUNPOWDER:
							explode(x, y, 5)
						else:
							_change(i, FIRE, 24 + (_rng.randi() % 22))
						continue
		if chunk_hot:
			for c in chunk_nbrs[ci]:
				hn[c] = 1
		rgb_dirty[ci] = 1
	var tmp := heat_active
	heat_active = heat_next
	heat_next = tmp
	heat_chunk_count = 0
	var ha2 := heat_active
	for c in range(chunk_count):
		if ha2[c] != 0:
			heat_chunk_count += 1
	max_temp = _peak_temp
	hot_list = hot


func _refresh_surface() -> void:
	# 열별 액체 표면과 행별 액체 칸 수를 '한 번의 순회'로 동시에 센다(예전에는 두 번 순회).
	var cs := cells
	var gw := w
	var gh := h
	var kd := _kind
	var rc := _row_counts
	col_surface.fill(999)
	var max_row := 0
	var found_any := false
	for y in range(gh):
		var row := y * gw
		var cnt := 0
		for x in range(gw):
			if int(kd[cs[row + x]]) == M.KIND_LIQUID:
				cnt += 1
				if col_surface[x] >= 999:
					col_surface[x] = y
					found_any = true
		rc[y] = cnt
		if cnt > max_row:
			max_row = cnt
	if not found_any:
		surface_y = 999
		return
	# 행별 액체 칸 수: 배가 떠서 아래 칸이 가려진 열을 건너뛰고 실제 수면 높이를 찾는다.
	if max_row >= 6:
		var thresh := maxi(3, int(float(max_row) * 0.25))
		for y in range(gh):
			if rc[y] >= thresh:
				surface_y = y
				return
	# 아주 좁은 물기둥이면 기록된 열 표면의 중앙값으로 대신한다.
	var vals: Array = []
	for x in range(gw):
		if col_surface[x] < 999:
			vals.append(col_surface[x])
	vals.sort()
	surface_y = vals[vals.size() / 2]


func _mark_heat(i: int) -> void:
	var ci := int(cell_chunk[i])
	heat_next[ci] = 1
	heat_active[ci] = 1
	for c in chunk_nbrs[ci]:
		heat_next[c] = 1
		heat_active[c] = 1


# ---------------------------------------------------------------- 내부 이동/변경

func _move(i: int, j: int) -> void:
	var cs := cells
	var lf := life
	cs[j] = cs[i]
	lf[j] = lf[i]
	temp[j] = temp[i]
	cs[i] = EMPTY
	lf[i] = 0
	temp[i] = AMBIENT
	moved[j] = 1
	if cs[j] == WATER:
		water_moves += 1
	var cc := cell_chunk
	var cn := chunk_next
	var xm1 := chunks_x - 1
	var ym1 := chunks_y - 1
	var ci := int(cc[i])
	cn[ci] = 1
	var ei := cell_edge[i]
	if ei != 0:
		var wm := chunk_wake[ci]
		if (wm & ei) != ei:
			chunk_wake[ci] = wm | ei
			var cx := int(chunk_cx[ci])
			var cy := int(chunk_cy[ci])
			if (ei & 1) != 0 and cx > 0:
				cn[ci - 1] = 1
			if (ei & 2) != 0 and cx < xm1:
				cn[ci + 1] = 1
			if (ei & 4) != 0 and cy > 0:
				cn[ci - chunks_x] = 1
			if (ei & 8) != 0 and cy < ym1:
				cn[ci + chunks_x] = 1
	var cj := int(cc[j])
	cn[cj] = 1
	rgb_dirty[ci] = 1
	rgb_dirty[cj] = 1
	if _source[cs[j]] > 0.0:
		_mark_heat(j)


func _swap(i: int, j: int) -> void:
	var cs := cells
	var lf := life
	var tm := cs[i]
	cs[i] = cs[j]
	cs[j] = tm
	var tl := lf[i]
	lf[i] = lf[j]
	lf[j] = tl
	var tt := temp[i]
	temp[i] = temp[j]
	temp[j] = tt
	moved[j] = 1
	if cs[i] == WATER or cs[j] == WATER:
		water_moves += 1
	var cc := cell_chunk
	var cn := chunk_next
	var xm1 := chunks_x - 1
	var ym1 := chunks_y - 1
	var ci := int(cc[i])
	cn[ci] = 1
	var ei := cell_edge[i]
	if ei != 0:
		var wm := chunk_wake[ci]
		if (wm & ei) != ei:
			chunk_wake[ci] = wm | ei
			var cx := int(chunk_cx[ci])
			var cy := int(chunk_cy[ci])
			if (ei & 1) != 0 and cx > 0:
				cn[ci - 1] = 1
			if (ei & 2) != 0 and cx < xm1:
				cn[ci + 1] = 1
			if (ei & 4) != 0 and cy > 0:
				cn[ci - chunks_x] = 1
			if (ei & 8) != 0 and cy < ym1:
				cn[ci + chunks_x] = 1
	var cj := int(cc[j])
	cn[cj] = 1
	rgb_dirty[ci] = 1
	rgb_dirty[cj] = 1


func _change(i: int, new_m: int, new_life: int = 0) -> void:
	var old := cells[i]
	if old == new_m:
		life[i] = new_life
		return
	if old != EMPTY:
		_count(old, -1)
	if new_m != EMPTY:
		_count(new_m, 1)
	cells[i] = new_m
	life[i] = new_life
	if new_m == EMPTY:
		temp[i] = AMBIENT
	var ci := int(cell_chunk[i])
	for c in chunk_nbrs[ci]:
		chunk_next[c] = 1
		chunk_active[c] = 1
		rgb_dirty[c] = 1
	if _source[new_m] > 0.0 or _source[old] > 0.0:
		_mark_heat(i)


func _count(m: int, d: int) -> void:
	match int(_kind[m]):
		M.KIND_POWDER:
			powder_count += d
			active_count += d
		M.KIND_LIQUID:
			liquid_count += d
			active_count += d
			if m == WATER:
				water_count += d
			elif m == LAVA:
				lava_count += d
		M.KIND_GAS:
			gas_count += d
			active_count += d
			if m == FIRE:
				fire_count += d
		_:
			static_count += d
			active_count += d


# ---------------------------------------------------------------- 저장 / 불러오기 (alpha.4)

## 저장용 딕셔너리. 큰 배열은 base64로 묶어 JSON 크기를 줄인다.
## cells(종류) · life(수명) · steam_dir(증기 진행 방향) · temp(온도) · 진공 여부.
func to_save_dict() -> Dictionary:
	return {
		"grid_w": w,
		"grid_h": h,
		"cells": Marshalls.raw_to_base64(cells),
		"life": Marshalls.raw_to_base64(life),
		"steam_dir": Marshalls.raw_to_base64(steam_dir),
		"temp": Marshalls.raw_to_base64(temp.to_byte_array()),
		"in_vacuum": in_vacuum,
		"tick_count": tick_count,
	}


## 저장 딕셔너리로부터 격자 상태를 복원한다. 형식이 맞지 않으면 false.
func load_save_dict(d: Dictionary) -> bool:
	if not d.has("cells"):
		return false
	if d.has("grid_w") and d.has("grid_h"):
		if int(d.get("grid_w", w)) != w or int(d.get("grid_h", h)) != h:
			return false
	var c: PackedByteArray = Marshalls.base64_to_raw(String(d.get("cells", "")))
	if c.size() != n:
		return false
	var lf: PackedByteArray = Marshalls.base64_to_raw(String(d.get("life", "")))
	var sd: PackedByteArray = Marshalls.base64_to_raw(String(d.get("steam_dir", "")))
	var tb: PackedByteArray = Marshalls.base64_to_raw(String(d.get("temp", "")))
	cells = c
	if lf.size() == n:
		life = lf
	else:
		life.resize(n)
		life.fill(0)
	if sd.size() == n:
		steam_dir = sd
	else:
		steam_dir.resize(n)
		steam_dir.fill(0)
	if tb.size() == n * 4:
		temp = tb.to_float32_array()
	else:
		temp.resize(n)
		temp.fill(AMBIENT)
	in_vacuum = bool(d.get("in_vacuum", false))
	if in_vacuum:
		wind = Vector2.ZERO
	tick_count = int(d.get("tick_count", 0))
	moved.fill(0)
	solid.fill(0)
	_solid_marked.clear()
	_has_solid = false
	col_surface.fill(999)
	surface_y = 999
	hot_list = PackedInt32Array()
	rgb_dirty.fill(1)
	_rgb_full_dirty = true
	recount_all()
	return true


## 격자 배열에서 각종 개수와 활성 청크를 다시 센다(불러오기 직후용).
func recount_all() -> void:
	powder_count = 0
	liquid_count = 0
	gas_count = 0
	fire_count = 0
	water_count = 0
	lava_count = 0
	static_count = 0
	active_count = 0
	max_temp = AMBIENT
	for i in range(n):
		var m := cells[i]
		if m == EMPTY:
			continue
		_count(m, 1)
		if temp[i] > max_temp:
			max_temp = temp[i]
	# 한 번 전체를 돌려 현재 상태를 다시 잡는다.
	chunk_active.fill(1)
	chunk_next.fill(1)
	heat_active.fill(1)
	heat_next.fill(1)
	rgb_dirty.fill(1)
	_rgb_full_dirty = true
	moved.fill(0)


# ---------------------------------------------------------------- 화면용 RGB 버퍼

## cells[] + 온도를 RGB8 버퍼(rgb_buffer)로 바꾼다. ImageTexture 갱신용.
## 바뀐 청크(rgb_dirty)만 다시 그리고, 최초·불러오기·모드 전환 때는 전체를 다시 그린다.
func update_rgb() -> PackedByteArray:
	var cs := cells
	var full := _rgb_full_dirty
	var dirty_chunks: Array = []
	if full:
		dirty_chunks.resize(chunk_count)
		for ci in range(chunk_count):
			dirty_chunks[ci] = ci
		rgb_dirty.fill(1)
		_rgb_full_dirty = false
	else:
		for ci in range(chunk_count):
			if rgb_dirty[ci] != 0:
				dirty_chunks.append(ci)
	rgb_dirty_count = dirty_chunks.size()
	if dirty_chunks.size() == 0:
		return rgb_buffer
	if dirty_chunks.size() > 0:
		var br := _base_r
		var bg := _base_g
		var bb := _base_b
		var sh := shade
		var rb := rgb_buffer
		for ci in dirty_chunks:
			var cx: int = int(ci) % chunks_x
			var cy: int = int(ci) / chunks_x
			var x0 := cx * cw
			var x1 := x0 + cw
			var y0 := cy * ch
			var y1 := y0 + ch
			for y in range(y0, y1):
				var row := y * w
				for x in range(x0, x1):
					var i := row + x
					var m := int(cs[i])
					var s := int(sh[i]) - 8
					var o := i * 3
					var r := int(br[m]) + s
					var g := int(bg[m]) + s
					var b := int(bb[m]) + s
					if r < 0:
						r = 0
					elif r > 255:
						r = 255
					if g < 0:
						g = 0
					elif g > 255:
						g = 255
					if b < 0:
						b = 0
					elif b > 255:
						b = 255
					rb[o] = r
					rb[o + 1] = g
					rb[o + 2] = b
		# 뜨거운/차가운 셀만 따로 덧칠한다 (목록은 열 계산 때 갱신). 다시 그린 청크의 셀만.
		var tp := temp
		var cc := cell_chunk
		for k in range(hot_list.size()):
			var hi := hot_list[k]
			if rgb_dirty[cc[hi]] == 0:
				continue
			var o2 := hi * 3
			var t := tp[hi]
			if t > 90.0:
				var glow := int((t - 90.0) * 0.16)
				if glow > 96:
					glow = 96
				var rr := int(rgb_buffer[o2]) + glow
				var gg := int(rgb_buffer[o2 + 1]) + glow / 3
				var b2 := int(rgb_buffer[o2 + 2]) - glow / 2
				rgb_buffer[o2] = rr if rr < 255 else 255
				rgb_buffer[o2 + 1] = gg if gg < 255 else 255
				rgb_buffer[o2 + 2] = b2 if b2 > 0 else 0
			elif t < 2.0:
				var cold := int((2.0 - t) * 3.0)
				if cold > 46:
					cold = 46
				var rr2 := int(rgb_buffer[o2]) - cold / 3
				var bb2 := int(rgb_buffer[o2 + 2]) + cold
				rgb_buffer[o2] = rr2 if rr2 > 0 else 0
				rgb_buffer[o2 + 2] = bb2 if bb2 < 255 else 255
		for ci in dirty_chunks:
			rgb_dirty[ci] = 0
	return rgb_buffer


## 다른 크기의 격자 내용을 이 격자 크기로 이웃 표본(최근접) 복사한다.
## 160×120 → 320×240 이면 각 칸이 2×2 칸으로, 반대면 2칸 중 한 칸을 표본한다.
func resample_from(other) -> void:
	var ow: int = other.w
	var oh: int = other.h
	for y in range(h):
		var sy: int = mini(oh - 1, int(y * oh / h))
		var srow: int = sy * ow
		var drow: int = y * w
		for x in range(w):
			var sx: int = mini(ow - 1, int(x * ow / w))
			var si: int = srow + sx
			var di: int = drow + x
			cells[di] = other.cells[si]
			life[di] = other.life[si]
			temp[di] = other.temp[si]
			steam_dir[di] = other.steam_dir[si]
	in_vacuum = other.in_vacuum
	tick_count = other.tick_count
	wind = other.wind
	moved.fill(0)
	solid.fill(0)
	_solid_marked.clear()
	_has_solid = false
	col_surface.fill(999)
	surface_y = 999
	hot_list = PackedInt32Array()
	max_temp = AMBIENT
	rgb_dirty.fill(1)
	_rgb_full_dirty = true
	recount_all()
