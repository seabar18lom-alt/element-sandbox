extends RefCounted
## 전역 매질(공기 저항) 4단계 설정.
## 강체의 linear_damp / angular_damp 값은 "매질 기본값 × 물체별 저항 계수"로 정해진다.
## (간단한 감쇠식 근사이며 실제 유체 시뮬레이션이 아니다 — v0.1/1단계 한계)

enum Level {
	VACUUM = 0,
	THIN = 1,
	NORMAL = 2,
	THICK = 3,
}

const NAMES := ["진공", "옅은 공기", "보통", "짙은 공기"]
const SHORT_NAMES := ["진공", "옅음", "보통", "짙음"]
const DESCRIPTIONS := [
	"공기 저항 없음 — 무거운 것도 가벼운 것도 같이 떨어집니다",
	"공기 저항 약함",
	"공기 저항 보통",
	"공기 저항 강함 — 깃털이 천천히 떨어집니다",
]

## 강체 기본 선형 감쇠 (1/s). Godot linear_damp 와 같은 단위.
const LINEAR_DAMP := [0.0, 0.35, 1.0, 2.0]

## 강체 기본 회전 감쇠 (1/s).
const ANGULAR_DAMP := [0.0, 0.20, 0.60, 1.20]


static func linear_damp(level: int) -> float:
	return LINEAR_DAMP[clampi(level, 0, 3)]


static func angular_damp(level: int) -> float:
	return ANGULAR_DAMP[clampi(level, 0, 3)]


static func name_of(level: int) -> String:
	return NAMES[clampi(level, 0, 3)]
