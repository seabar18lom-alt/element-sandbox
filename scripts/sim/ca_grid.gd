extends RefCounted
## 원소 입자 셀룰러 오토마타 (격자 160×120, 1바이트/칸).
##
## - 세로 스캔 방향을 매 틱 번갈아 써서 좌우 치우침을 줄인다.
## - 아래로 가는 입자(모래·물·재)는 아래→위로, 위로 가는 입자(불·연기)는 위→아래로 훑는다.
## - moved[] 플래그로 한 틱에 같은 입자가 두 번 움직이지 않게 막는다.
## - 16×15 청크(10×8=80개) 단위 활성 플래그: 움직임이 없던 청크는 다음 틱에 건너뛴다.
## - 바람은 "연기·재·불"에만 작용하는 단순 상수 기반 이동(압력·유체 계산 없음).

const M = preload("res://scripts/sim/materials.gd")

const WIDTH := 160
const HEIGHT := 120
const N := WIDTH * HEIGHT

const CHUNK_W := 16
const CHUNK_H := 15
const CHUNKS_X := WIDTH / CHUNK_W
const CHUNKS_Y := HEIGHT / CHUNK_H
const CHUNK_COUNT := CHUNKS_X * CHUNKS_Y

# 자주 쓰는 값 (성능을 위해 지역 상수로)
const EMPTY := 0
const SAND := 1
const WATER := 2
const STONE := 3
const WOOD := 4
const FIRE := 5
const SMOKE := 6
const ASH := 7

var cells: PackedByteArray
var life: PackedByteArray
var moved: PackedByteArray
var shade: PackedByteArray
var rgb_buffer: PackedByteArray
var cell_chunk: PackedByteArray
var cell_edge: PackedByteArray
var chunk_active: PackedByteArray
var chunk_next: PackedByteArray
var chunk_nbrs: Array = []

var tick_count: int = 0
var active_count: int = 0
var powder_count: int = 0
var liquid_count: int = 0
var gas_count: int = 0
var fire_count: int = 0
var static_count: int = 0

## 전역 바람 벡터 (칸/틱 근사). 바람 브러시가 세팅하고 매 틱 10%씩 줄어든다.
var wind: Vector2 = Vector2.ZERO

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _base_r: PackedByteArray
var _base_g: PackedByteArray
var _base_b: PackedByteArray


func _init() -> void:
	cells = PackedByteArray()
	cells.resize(N)
	life = PackedByteArray()
	life.resize(N)
	moved = PackedByteArray()
	moved.resize(N)
	shade = PackedByteArray()
	shade.resize(N)
	rgb_buffer = PackedByteArray()
	rgb_buffer.resize(N * 3)
	cell_chunk = PackedByteArray()
	cell_chunk.resize(N)
	cell_edge = PackedByteArray()
	cell_edge.resize(N)
	chunk_active = PackedByteArray()
	chunk_active.resize(CHUNK_COUNT)
	chunk_next = PackedByteArray()
	chunk_next.resize(CHUNK_COUNT)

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

	# 칸마다 고정된 밝기 변화(±6) + 칸→청크 색인
	for y in range(HEIGHT):
		var cy := y / CHUNK_H
		for x in range(WIDTH):
			var i := y * WIDTH + x
			var h := (i * 2654435761) & 0xFFFFFFFF
			shade[i] = 8 + int(h % 13) - 6
			cell_chunk[i] = cy * CHUNKS_X + (x / CHUNK_W)
			var lx := x % CHUNK_W
			var ly := y % CHUNK_H
			if lx == 0 or lx == CHUNK_W - 1 or ly == 0 or ly == CHUNK_H - 1:
				cell_edge[i] = 1

	# 청크별 이웃 목록(자기 자신 포함 3×3)
	for cy in range(CHUNKS_Y):
		for cx in range(CHUNKS_X):
			var list: Array = []
			for ny in range(maxi(0, cy - 1), mini(CHUNKS_Y - 1, cy + 1) + 1):
				for nx in range(maxi(0, cx - 1), mini(CHUNKS_X - 1, cx + 1) + 1):
					list.append(ny * CHUNKS_X + nx)
			chunk_nbrs.append(list)

	_rng.seed = 0x2F6E2B1
	update_rgb()


func reset_rng(seed_value: int = 0x2F6E2B1) -> void:
	_rng.seed = seed_value if seed_value != 0 else 1


func idx(x: int, y: int) -> int:
	return y * WIDTH + x


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < WIDTH and y >= 0 and y < HEIGHT


func get_cell(x: int, y: int) -> int:
	if x < 0 or x >= WIDTH or y < 0 or y >= HEIGHT:
		return STONE
	return cells[y * WIDTH + x]


func set_cell(x: int, y: int, material: int, life_value: int = 0) -> void:
	if x < 0 or x >= WIDTH or y < 0 or y >= HEIGHT:
		return
	_change(y * WIDTH + x, material, life_value)


func clear() -> void:
	cells.fill(EMPTY)
	life.fill(0)
	moved.fill(0)
	chunk_active.fill(0)
	chunk_next.fill(0)
	wind = Vector2.ZERO
	tick_count = 0
	active_count = 0
	powder_count = 0
	liquid_count = 0
	gas_count = 0
	fire_count = 0
	static_count = 0


# ---------------------------------------------------------------- 그리기(붓)

## 원형 붓으로 칠한다. 반환값: 바뀐 칸 수.
func paint_circle(center: Vector2, material: int, radius: float) -> int:
	var cx := int(round(center.x))
	var cy := int(round(center.y))
	var r := int(ceil(radius))
	if r < 0:
		r = 0
	var r2 := radius * radius
	var y0 := maxi(0, cy - r)
	var y1 := mini(HEIGHT - 1, cy + r)
	var x0 := maxi(0, cx - r)
	var x1 := mini(WIDTH - 1, cx + r)
	var changed := 0
	for yy in range(y0, y1 + 1):
		var dy := yy - cy
		var row := yy * WIDTH
		for xx in range(x0, x1 + 1):
			var dx := xx - cx
			if float(dx * dx + dy * dy) > r2:
				continue
			var i := row + xx
			var cur := cells[i]
			if cur == material:
				if material == FIRE or material == SMOKE:
					life[i] = _initial_life(material)
				continue
			_change(i, material, _initial_life(material))
			changed += 1
	return changed


func erase_circle(center: Vector2, radius: float) -> int:
	return paint_circle(center, EMPTY, radius)


func _initial_life(material: int) -> int:
	if material == FIRE:
		return 24 + (_rng.randi() % 22)
	if material == SMOKE:
		return 110 + (_rng.randi() % 130)
	return 0


## 바람 브러시: 원 안의 연기·재·불을 드래그 방향으로 밀고 전역 바람을 세운다.
## 반환값: 밀린 칸 수.
func apply_wind_brush(center: Vector2, radius: float, direction: Vector2, strength: float) -> int:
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
	var y1 := mini(HEIGHT - 1, cy + r)
	var x0 := maxi(0, cx - r)
	var x1 := mini(WIDTH - 1, cx + r)
	var affected := 0
	moved.fill(0)
	for yy in range(y0, y1 + 1):
		var dy := yy - cy
		var row := yy * WIDTH
		for xx in range(x0, x1 + 1):
			var dx := xx - cx
			if float(dx * dx + dy * dy) > r2:
				continue
			var i := row + xx
			if moved[i] != 0:
				continue
			var m := cells[i]
			if m != FIRE and m != SMOKE and m != ASH:
				continue
			# 2칸 밀어 보고, 막혀 있으면 1칸만 민다.
			var nx := xx + step_x * 2
			var ny := yy + step_y * 2
			if nx >= 0 and nx < WIDTH and ny >= 0 and ny < HEIGHT:
				var j := ny * WIDTH + nx
				if cells[j] == EMPTY:
					_move(i, j)
					affected += 1
					continue
			nx = xx + step_x
			ny = yy + step_y
			if nx >= 0 and nx < WIDTH and ny >= 0 and ny < HEIGHT:
				var j2 := ny * WIDTH + nx
				if cells[j2] == EMPTY:
					_move(i, j2)
					affected += 1
	return affected


# ---------------------------------------------------------------- 시뮬레이션

func tick() -> void:
	tick_count += 1
	if active_count == 0:
		chunk_active.fill(0)
		wind *= 0.90
		if wind.length_squared() < 0.0004:
			wind = Vector2.ZERO
		return
	moved.fill(0)
	chunk_next.fill(0)
	if powder_count + liquid_count > 0:
		_tick_pass_down()
	if gas_count > 0:
		_tick_pass_up()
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
	for cy in range(CHUNKS_Y - 1, -1, -1):
		var y_start := cy * CHUNK_H
		var y_end := y_start + CHUNK_H - 1
		for cxk in range(CHUNKS_X):
			var cx: int = (CHUNKS_X - 1 - cxk) if flip else cxk
			var ci := cy * CHUNKS_X + cx
			if ca[ci] == 0:
				continue
			var x0 := cx * CHUNK_W
			var x1 := x0 + CHUNK_W - 1
			for y in range(y_end, y_start - 1, -1):
				var row := y * WIDTH
				for k in range(CHUNK_W):
					var x: int = (x1 - k) if flip else (x0 + k)
					var i := row + x
					if mv[i] != 0:
						continue
					var m := cs[i]
					if m == SAND or m == ASH:
						_update_powder(i, x, y, m)
					elif m == WATER:
						_update_water(i, x, y)


func _tick_pass_up() -> void:
	var cs := cells
	var mv := moved
	var ca := chunk_active
	var flip: bool = (tick_count & 1) == 1
	for cy in range(CHUNKS_Y):
		var y_start := cy * CHUNK_H
		var y_end := y_start + CHUNK_H - 1
		for cxk in range(CHUNKS_X):
			var cx: int = (CHUNKS_X - 1 - cxk) if flip else cxk
			var ci := cy * CHUNKS_X + cx
			if ca[ci] == 0:
				continue
			var x0 := cx * CHUNK_W
			var x1 := x0 + CHUNK_W - 1
			for y in range(y_start, y_end + 1):
				var row := y * WIDTH
				for k in range(CHUNK_W):
					var x: int = (x1 - k) if flip else (x0 + k)
					var i := row + x
					if mv[i] != 0:
						continue
					var m := cs[i]
					if m == FIRE:
						_update_fire(i, x, y)
					elif m == SMOKE:
						_update_smoke(i, x, y)


func _update_powder(i: int, x: int, y: int, m: int) -> void:
	var cs := cells
	if y + 1 < HEIGHT:
		var below := i + WIDTH
		var bm := cs[below]
		if bm == EMPTY:
			_move(i, below)
			return
		if bm == WATER or bm == SMOKE:
			# 모래·재는 물/연기 속을 가라앉는다(교환)
			if (_rng.randi() & 1) == 0:
				_swap(i, below)
				return
		# 대각선 아래
		var first_right := (_rng.randi() & 1) == 0
		if first_right:
			if x < WIDTH - 1 and cs[below + 1] == EMPTY:
				_move(i, below + 1)
				return
			if x > 0 and cs[below - 1] == EMPTY:
				_move(i, below - 1)
				return
		else:
			if x > 0 and cs[below - 1] == EMPTY:
				_move(i, below - 1)
				return
			if x < WIDTH - 1 and cs[below + 1] == EMPTY:
				_move(i, below + 1)
				return
	if m == ASH:
		_wind_drift(i, x, y, 1.0)


func _update_water(i: int, x: int, y: int) -> void:
	var cs := cells
	# 인접한 불을 끄고 함께 사라진다 (증기 물질 없음 — 1단계 한계)
	if fire_count > 0:
		if x > 0 and cs[i - 1] == FIRE:
			_change(i - 1, EMPTY)
			_change(i, EMPTY)
			return
		if x < WIDTH - 1 and cs[i + 1] == FIRE:
			_change(i + 1, EMPTY)
			_change(i, EMPTY)
			return
		if y > 0 and cs[i - WIDTH] == FIRE:
			_change(i - WIDTH, EMPTY)
			_change(i, EMPTY)
			return
		if y < HEIGHT - 1 and cs[i + WIDTH] == FIRE:
			_change(i + WIDTH, EMPTY)
			_change(i, EMPTY)
			return

	# 아래로
	if y + 1 < HEIGHT:
		var below := i + WIDTH
		var bm := cs[below]
		if bm == EMPTY:
			_move(i, below)
			return
		if bm == SMOKE:
			_swap(i, below)
			return
		# 대각선 아래
		var first_right := (_rng.randi() & 1) == 0
		if first_right:
			if x < WIDTH - 1:
				var br := below + 1
				var brc := cs[br]
				if brc == EMPTY:
					_move(i, br)
					return
				if brc == SMOKE:
					_swap(i, br)
					return
			if x > 0:
				var bl := below - 1
				var blc := cs[bl]
				if blc == EMPTY:
					_move(i, bl)
					return
				if blc == SMOKE:
					_swap(i, bl)
					return
		else:
			if x > 0:
				var bl2 := below - 1
				var bl2c := cs[bl2]
				if bl2c == EMPTY:
					_move(i, bl2)
					return
				if bl2c == SMOKE:
					_swap(i, bl2)
					return
			if x < WIDTH - 1:
				var br2 := below + 1
				var br2c := cs[br2]
				if br2c == EMPTY:
					_move(i, br2)
					return
				if br2c == SMOKE:
					_swap(i, br2)
					return
	# 옆으로 퍼짐
	var side_first := 1 if ((_rng.randi() & 1) == 0) else -1
	for s in range(2):
		var dir: int = side_first if s == 0 else -side_first
		var nx := x + dir
		if nx < 0 or nx >= WIDTH:
			continue
		var j := i + dir
		var sm := cs[j]
		if sm == EMPTY:
			_move(i, j)
			return
		if sm == SMOKE:
			_swap(i, j)
			return


func _update_fire(i: int, x: int, y: int) -> void:
	var cs := cells
	# 불은 수명이 있으므로 움직이지 않아도 매 틱 처리해야 한다.
	chunk_next[int(cell_chunk[i])] = 1
	# 물이 옆에 닿으면 꺼진다 (물 쪽 패스가 놓친 경우의 안전장치)
	if (x > 0 and cs[i - 1] == WATER) or (x < WIDTH - 1 and cs[i + 1] == WATER) \
			or (y > 0 and cs[i - WIDTH] == WATER) or (y < HEIGHT - 1 and cs[i + WIDTH] == WATER):
		_change(i, EMPTY)
		return
	# 주변 나무에 옮겨붙기
	if x > 0 and cs[i - 1] == WOOD:
		_try_ignite(i - 1)
	if x < WIDTH - 1 and cs[i + 1] == WOOD:
		_try_ignite(i + 1)
	if y > 0 and cs[i - WIDTH] == WOOD:
		_try_ignite(i - WIDTH)
	if y < HEIGHT - 1 and cs[i + WIDTH] == WOOD:
		_try_ignite(i + WIDTH)
	# 수명
	var lf := int(life[i]) - 1
	if lf <= 0:
		if (_rng.randi() % 100) < 58:
			_change(i, SMOKE, 110 + (_rng.randi() % 130))
		else:
			_change(i, ASH, 0)
		return
	life[i] = lf
	# 불꽃은 제자리에서 타오르다 가끔 위로 오른다
	var r := _rng.randi() % 100
	if r < 16 and y > 0:
		var up := i - WIDTH
		var um := cs[up]
		if um == EMPTY:
			_move(i, up)
			return
		if um == SMOKE:
			_swap(i, up)
			return
	elif r >= 16 and r < 26 and y > 0:
		var nx := x + (1 if ((_rng.randi() & 1) == 0) else -1)
		if nx >= 0 and nx < WIDTH:
			var j := i - WIDTH + (nx - x)
			if cs[j] == EMPTY:
				_move(i, j)
				return
	elif r >= 26 and r < 38:
		var nx2 := x + (1 if ((_rng.randi() & 1) == 0) else -1)
		if nx2 >= 0 and nx2 < WIDTH:
			var j2 := i + (nx2 - x)
			if cs[j2] == EMPTY:
				_move(i, j2)
				return
	_wind_drift(i, x, y, 0.8)


func _try_ignite(n: int) -> void:
	if (_rng.randi() % 100) < 9:
		_change(n, FIRE, 24 + (_rng.randi() % 22))


func _update_smoke(i: int, x: int, y: int) -> void:
	var cs := cells
	# 연기는 수명이 있으므로 움직이지 않아도 매 틱 처리해야 한다.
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
		var up := i - WIDTH
		if cs[up] == EMPTY:
			_move(i, up)
			return
	if r < 78 and y > 0:
		var nx := x + (1 if ((_rng.randi() & 1) == 0) else -1)
		if nx >= 0 and nx < WIDTH:
			var j := i - WIDTH + (nx - x)
			if cs[j] == EMPTY:
				_move(i, j)
				return
	if r >= 78:
		var nx2 := x + (1 if ((_rng.randi() & 1) == 0) else -1)
		if nx2 >= 0 and nx2 < WIDTH:
			var j2 := i + (nx2 - x)
			if cs[j2] == EMPTY:
				_move(i, j2)
				return


func _wind_drift(i: int, x: int, y: int, prob: float) -> bool:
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
	if nx < 0 or nx >= WIDTH or ny < 0 or ny >= HEIGHT:
		return false
	var j := ny * WIDTH + nx
	if cells[j] != EMPTY:
		return false
	_move(i, j)
	return true


# ---------------------------------------------------------------- 내부 이동/변경

func _move(i: int, j: int) -> void:
	var cs := cells
	var lf := life
	cs[j] = cs[i]
	lf[j] = lf[i]
	cs[i] = EMPTY
	lf[i] = 0
	moved[j] = 1
	var cc := cell_chunk
	var cn := chunk_next
	var ca := chunk_active
	var ci := int(cc[i])
	cn[ci] = 1
	ca[ci] = 1
	if cell_edge[i] != 0:
		for c in chunk_nbrs[ci]:
			cn[c] = 1
			ca[c] = 1
	var cj := int(cc[j])
	cn[cj] = 1
	ca[cj] = 1
	if cell_edge[j] != 0:
		for c in chunk_nbrs[cj]:
			cn[c] = 1
			ca[c] = 1


func _swap(i: int, j: int) -> void:
	var cs := cells
	var lf := life
	var tm := cs[i]
	cs[i] = cs[j]
	cs[j] = tm
	var tl := lf[i]
	lf[i] = lf[j]
	lf[j] = tl
	moved[j] = 1
	var cc := cell_chunk
	var cn := chunk_next
	var ca := chunk_active
	var ci := int(cc[i])
	cn[ci] = 1
	ca[ci] = 1
	if cell_edge[i] != 0:
		for c in chunk_nbrs[ci]:
			cn[c] = 1
			ca[c] = 1
	var cj := int(cc[j])
	cn[cj] = 1
	ca[cj] = 1
	if cell_edge[j] != 0:
		for c in chunk_nbrs[cj]:
			cn[c] = 1
			ca[c] = 1


func _change(i: int, new_m: int, new_life: int = 0) -> void:
	var old := cells[i]
	if old == new_m:
		life[i] = new_life
		return
	if old != EMPTY:
		active_count -= 1
		match old:
			SAND, ASH:
				powder_count -= 1
			WATER:
				liquid_count -= 1
			FIRE:
				gas_count -= 1
				fire_count -= 1
			SMOKE:
				gas_count -= 1
			_:
				static_count -= 1
	if new_m != EMPTY:
		active_count += 1
		match new_m:
			SAND, ASH:
				powder_count += 1
			WATER:
				liquid_count += 1
			FIRE:
				gas_count += 1
				fire_count += 1
			SMOKE:
				gas_count += 1
			_:
				static_count += 1
	cells[i] = new_m
	life[i] = new_life
	var ci := int(cell_chunk[i])
	for c in chunk_nbrs[ci]:
		chunk_next[c] = 1
		chunk_active[c] = 1


# ---------------------------------------------------------------- 화면용 RGB 버퍼

## cells[]를 RGB8 버퍼(rgb_buffer)로 바꾼다. ImageTexture 갱신용.
func update_rgb() -> PackedByteArray:
	for i in range(N):
		var m := cells[i]
		var s := int(shade[i]) - 8
		var o := i * 3
		rgb_buffer[o] = int(_base_r[m]) + s
		rgb_buffer[o + 1] = int(_base_g[m]) + s
		rgb_buffer[o + 2] = int(_base_b[m]) + s
	return rgb_buffer
