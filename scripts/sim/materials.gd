extends RefCounted
## 원소 물질 8종 정의 (1단계).
## 셀 값은 1바이트(0~255)에 저장된다.

enum {
	EMPTY = 0,
	SAND = 1,
	WATER = 2,
	STONE = 3,
	WOOD = 4,
	FIRE = 5,
	SMOKE = 6,
	ASH = 7,
}

const COUNT := 8

const NAMES := ["빈칸", "모래", "물", "돌", "나무", "불", "연기", "재"]

const COLORS := [
	Color(0.075, 0.086, 0.118), # EMPTY
	Color(0.86, 0.71, 0.36),    # SAND
	Color(0.20, 0.47, 0.90),    # WATER
	Color(0.43, 0.45, 0.51),    # STONE
	Color(0.55, 0.35, 0.17),    # WOOD
	Color(1.00, 0.46, 0.10),    # FIRE
	Color(0.56, 0.59, 0.65),    # SMOKE
	Color(0.36, 0.33, 0.31),    # ASH
]

const SHORT_DESC := [
	"빈칸",
	"아래로 떨어져 쌓입니다",
	"떨어지고 옆으로 퍼집니다. 불을 끕니다",
	"움직이지 않는 벽입니다",
	"불이 붙으면 탑니다",
	"나무를 태우고 연기·재가 됩니다",
	"위로 떠오르며 흩어집니다",
	"가볍게 떨어지고 바람에 날립니다",
]


static func is_powder(m: int) -> bool:
	return m == SAND or m == ASH


static func is_liquid(m: int) -> bool:
	return m == WATER


static func is_gas(m: int) -> bool:
	return m == FIRE or m == SMOKE


static func is_static(m: int) -> bool:
	return m == STONE or m == WOOD


static func is_flammable(m: int) -> bool:
	return m == WOOD
