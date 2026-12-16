extends RefCounted
## 원소 물질 19종 정의 (alpha.2 — 열전도·금속·액체·기체 확장).
## 셀 값은 1바이트(0~255)에 저장된다.
##
## 열/밀도 물성은 "게임용 근사값"이다. 실제 SI 값과 자릿수는 다르지만
## 서로의 상대 순서(구리 > 알루미늄 > 철 > 유리 > 나무)는 실제와 같게 맞췄다.

enum {
	EMPTY = 0,
	SAND = 1,
	WATER = 2,
	STONE = 3,
	WOOD = 4,
	FIRE = 5,
	SMOKE = 6,
	ASH = 7,
	COPPER = 8,
	IRON = 9,
	ALUMINUM = 10,
	GLASS = 11,
	ICE = 12,
	OIL = 13,
	GUNPOWDER = 14,
	LAVA = 15,
	STEAM = 16,
	ACID = 17,
	HEATER = 18,
}

const COUNT := 19

# 물질 종류 (움직임 계산 분기용)
const KIND_STATIC := 0
const KIND_POWDER := 1
const KIND_LIQUID := 2
const KIND_GAS := 3

const KIND := [
	KIND_STATIC,   # EMPTY
	KIND_POWDER,   # SAND
	KIND_LIQUID,   # WATER
	KIND_STATIC,   # STONE
	KIND_STATIC,   # WOOD
	KIND_GAS,      # FIRE
	KIND_GAS,      # SMOKE
	KIND_POWDER,   # ASH
	KIND_STATIC,   # COPPER
	KIND_STATIC,   # IRON
	KIND_STATIC,   # ALUMINUM
	KIND_STATIC,   # GLASS
	KIND_STATIC,   # ICE
	KIND_LIQUID,   # OIL
	KIND_POWDER,   # GUNPOWDER
	KIND_LIQUID,   # LAVA
	KIND_GAS,      # STEAM
	KIND_LIQUID,   # ACID
	KIND_STATIC,   # HEATER
]

const NAMES := [
	"빈칸", "모래", "물", "돌", "나무", "불", "연기", "재",
	"구리", "철", "알루미늄", "유리", "얼음",
	"기름", "화약", "용암", "증기", "산성액", "히터",
]

const COLORS := [
	Color(0.075, 0.086, 0.118), # EMPTY
	Color(0.86, 0.71, 0.36),    # SAND
	Color(0.20, 0.47, 0.90),    # WATER
	Color(0.43, 0.45, 0.51),    # STONE
	Color(0.55, 0.35, 0.17),    # WOOD
	Color(1.00, 0.46, 0.10),    # FIRE
	Color(0.56, 0.59, 0.65),    # SMOKE
	Color(0.36, 0.33, 0.31),    # ASH
	Color(0.85, 0.47, 0.26),    # COPPER
	Color(0.52, 0.55, 0.60),    # IRON
	Color(0.78, 0.80, 0.84),    # ALUMINUM
	Color(0.62, 0.82, 0.86),    # GLASS
	Color(0.62, 0.86, 0.97),    # ICE
	Color(0.35, 0.27, 0.16),    # OIL
	Color(0.24, 0.22, 0.20),    # GUNPOWDER
	Color(0.98, 0.32, 0.05),    # LAVA
	Color(0.85, 0.89, 0.94),    # STEAM
	Color(0.55, 0.92, 0.25),    # ACID
	Color(0.90, 0.22, 0.28),    # HEATER
]

const SHORT_DESC := [
	"빈칸(지우개로 사용)",
	"아래로 떨어져 쌓입니다",
	"떨어지고 퍼집니다. 100°C에서 수증기가 됩니다",
	"움직이지 않는 벽입니다",
	"불이 붙으면 탑니다",
	"나무·기름·화약을 태웁니다. 진공에서는 꺼집니다",
	"위로 떠오르며 흩어집니다",
	"가볍게 떨어지고 바람에 날립니다",
	"열전도 최상. 열을 빠르게 옮깁니다",
	"열전도 보통, 무겁습니다",
	"가볍고 열전도가 빠릅니다",
	"열을 거의 옮기지 않습니다",
	"녹아서 물이 됩니다(0°C 이상)",
	"물 위에 뜨고, 불이 붙으면 잘 탑니다",
	"열·불에 폭발합니다",
	"1200°C 열원. 물을 만나면 돌+증기",
	"위로 상승하고, 식으면 물로 응결합니다",
	"나무·금속을 서서히 부식시킵니다",
	"일정 온도(320°C)를 유지하는 열원. 냄비 가열용",
]

## 밀도 (g/cm³ 근사). 액체의 층 분리와 강체 부력에 쓴다.
const DENSITY := [
	0.001, 1.6, 1.0, 2.5, 0.6, 0.0002, 0.0003, 0.5,
	8.9, 7.8, 2.7, 2.5, 0.92,
	0.8, 1.0, 2.6, 0.0006, 1.15, 2.5,
]

## 열전도 가중치 (0~1). 구리 1.0 기준 상대값.
const CONDUCT := [
	0.02,  # EMPTY (공기)
	0.08,  # SAND
	0.22,  # WATER (대류 포함 보정)
	0.10,  # STONE
	0.02,  # WOOD
	0.30,  # FIRE
	0.05,  # SMOKE
	0.05,  # ASH
	1.00,  # COPPER
	0.75,  # IRON
	0.95,  # ALUMINUM
	0.04,  # GLASS
	0.12,  # ICE
	0.06,  # OIL
	0.03,  # GUNPOWDER
	0.35,  # LAVA
	0.04,  # STEAM (기체는 열을 거의 옮기지 않는다)
	0.25,  # ACID
	1.00,  # HEATER
]

## 비열 (J/g·K 근사). 값이 클수록 데우기 어렵다.
const HEAT_CAP := [
	1.00, 0.80, 4.20, 0.80, 1.70, 1.00, 1.00, 0.80,
	0.39, 0.45, 0.90, 0.84, 2.10,
	2.00, 1.00, 1.00, 2.00, 3.00, 0.80,
]

## 한 번의 열 계산에서 이웃 평균 쪽으로 섞이는 비율(0~1).
## 금속은 거의 즉시, 물은 대류로 어느 정도, 나무·유리는 거의 안 섞인다.
const THERMAL_RATE := [
	0.00,  # EMPTY
	0.15,  # SAND
	0.35,  # WATER (대류)
	0.12,  # STONE
	0.04,  # WOOD
	0.50,  # FIRE
	0.45,  # SMOKE
	0.15,  # ASH
	0.95,  # COPPER
	0.90,  # IRON
	0.92,  # ALUMINUM
	0.05,  # GLASS
	0.20,  # ICE
	0.30,  # OIL
	0.05,  # GUNPOWDER
	0.50,  # LAVA
	0.12,  # STEAM (관을 타고 흐르는 동안 온도를 유지)
	0.35,  # ACID
	0.95,  # HEATER
]

## 스스로 유지하는 온도(°C). 0이면 열원이 아니다.
const SOURCE_TEMP := [
	0.0, 0.0, 0.0, 0.0, 0.0, 700.0, 0.0, 0.0,
	0.0, 0.0, 0.0, 0.0, 0.0,
	0.0, 0.0, 1200.0, 0.0, 0.0, 320.0,
]

## 칠할 때 처음 온도(°C). 주변 온도(20)와 다르면 표시된다.
const INITIAL_TEMP := [
	20.0, 20.0, 20.0, 20.0, 20.0, 700.0, 120.0, 20.0,
	20.0, 20.0, 20.0, 20.0, -6.0,
	20.0, 20.0, 1200.0, 110.0, 20.0, 320.0,
]

const FLAMMABLE := [
	false, false, false, false, true, false, false, false,
	false, false, false, false, false,
	true, true, false, false, false, false,
]

## 산성액에 부식되는 물질
const CORRODIBLE := [
	false, false, false, true, true, false, false, false,
	true, true, true, false, false,
	false, false, false, false, false, false,
]

## 불이 붙는 온도(°C)
const IGNITE_TEMP := [
	9999.0, 9999.0, 9999.0, 9999.0, 280.0, 9999.0, 9999.0, 9999.0,
	9999.0, 9999.0, 9999.0, 9999.0, 9999.0,
	180.0, 150.0, 9999.0, 9999.0, 9999.0, 9999.0,
]

## UI 팔레트 분류
const PALETTE := [
	"element",               # EMPTY (지우개로 대체)
	"element", "element", "element", "element",
	"element", "element", "element",
	"metal", "metal", "metal", "metal", "metal",
	"element", "element", "element", "element", "element", "metal",
]

const AMBIENT := 20.0


static func is_powder(m: int) -> bool:
	return KIND[m] == KIND_POWDER


static func is_liquid(m: int) -> bool:
	return KIND[m] == KIND_LIQUID


static func is_gas(m: int) -> bool:
	return KIND[m] == KIND_GAS


static func is_static(m: int) -> bool:
	return KIND[m] == KIND_STATIC


static func is_flammable(m: int) -> bool:
	return FLAMMABLE[m]


static func is_corrode_target(m: int) -> bool:
	return CORRODIBLE[m]


static func is_hot_source(m: int) -> bool:
	return SOURCE_TEMP[m] > 0.0


static func name_of(m: int) -> String:
	if m < 0 or m >= COUNT:
		return "?"
	return NAMES[m]


## 원소 탭·금속 탭에 넣을 물질 목록(팔레트 순서).
static func palette_list(category: String) -> Array:
	var out: Array = []
	for m in range(1, COUNT):
		if PALETTE[m] == category:
			out.append(m)
	return out
