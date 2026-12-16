extends RefCounted
## 에너지 계산 (표시 전용, 순수 함수 — 헤드리스 테스트 가능).
##
## 단위 약속
##  - 시뮬레이션 격자 1칸 = 1 cm = 0.01 m (강체 물리 좌표도 "칸" 단위)
##  - 질량 mass: kg
##  - 관성모멘트 inertia_cells2: kg·cm² (= kg·칸²). SI는 × 1e-4
##  - 위치E = m·g·h,  운동E = ½·m·v² + ½·I·ω²
## 강체 엔진은 근사이므로 충돌·마찰에서 에너지가 조금씩 새어 나갈 수 있다.

const CELL_METERS := 0.01
const GRAVITY := 9.8


## 높이(칸) -> m. 바닥 기준선보다 아래면 0으로 자른다.
static func height_m(height_cells: float) -> float:
	return maxf(0.0, height_cells) * CELL_METERS


## 속도(칸/초) -> m/s
static func speed_mps(speed_cells: float) -> float:
	return speed_cells * CELL_METERS


## 관성모멘트(kg·칸²) -> kg·m²
static func inertia_si(inertia_cells2: float) -> float:
	return inertia_cells2 * CELL_METERS * CELL_METERS


static func potential_energy(mass_kg: float, height_cells: float) -> float:
	return mass_kg * GRAVITY * height_m(height_cells)


static func kinetic_energy(mass_kg: float, speed_cells: float, inertia_cells2: float, omega_rad_s: float) -> Dictionary:
	var v := speed_mps(speed_cells)
	var i_si := inertia_si(inertia_cells2)
	var lin := 0.5 * mass_kg * v * v
	var rot := 0.5 * i_si * omega_rad_s * omega_rad_s
	return {"linear": lin, "rotational": rot, "total": lin + rot}


## 계기판이 쓰는 한 묶음 결과.
static func compute(mass_kg: float, inertia_cells2: float, height_cells: float, speed_cells: float, omega_rad_s: float) -> Dictionary:
	var ep := potential_energy(mass_kg, height_cells)
	var ek := kinetic_energy(mass_kg, speed_cells, inertia_cells2, omega_rad_s)
	return {
		"mass_kg": mass_kg,
		"height_m": height_m(height_cells),
		"height_cells": maxf(0.0, height_cells),
		"speed_mps": speed_mps(speed_cells),
		"omega": omega_rad_s,
		"inertia_si": inertia_si(inertia_cells2),
		"ep_j": ep,
		"ek_lin_j": ek.linear,
		"ek_rot_j": ek.rotational,
		"ek_j": ek.total,
		"total_j": ep + ek.total,
	}
