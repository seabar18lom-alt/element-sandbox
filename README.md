# 🧪 Sandbox Lab (`element-sandbox`)

2D 물리 샌드박스 안드로이드 앱 — **alpha.3: 증기 이동·온도 응결(증류)** (`v0.1.0-alpha.3`)

- Godot **4.7.2** (2D, GDScript, GL Compatibility)
- 패키지 ID `com.hayeon.sandboxlab` · 표시 이름 **Sandbox Lab**
- 배포: **GitHub Releases APK + Obtainium 자동 업데이트**
  - 저장소 주소: <https://github.com/seabar18lom-alt/element-sandbox>
  - Obtainium에서 위 주소를 추가하면 새 릴리스를 자동으로 받습니다.

## 이 버전(alpha.3)에 들어간 것

| 영역 | 내용 |
|---|---|
| 원소 입자 시뮬 | 160×120 격자, **물질 19종**(빈칸·모래·물·돌·나무·불·연기·재 + 구리·철·알루미늄·유리·얼음·기름·화약·용암·증기·산성액·히터), 원형 붓 3단계, 바람 브러시, 지우개, 배속 0.25×~2×, 일시정지, 한 틱 |
| 열전도·온도 | 칸마다 온도(°C)와 열전도. **구리 > 알루미늄 > 철 > 유리 > 나무** 순으로 열이 퍼지고, 물은 100°C에서 증기가 되고 식으면 다시 물이 됩니다 |
| 증기 흐름 (alpha.3) | 증기가 위·대각선 위로 오르다가 천장에 막히면 **옆으로 퍼지고**, 천장이 있는 기울어진 관에서는 **진행 방향을 유지한 채 관을 따라 내려갑니다**(리비히 냉각관). 응결은 고정 타이머가 아니라 **온도**로 판단합니다 — 차가운 유리·얼음에 열을 뺏겨 85°C 아래로 떨어지면 물이 됩니다 |
| 진공 규칙 | 진공(공기 없음)에서는 불이 **바로 꺼지고**, 나무·기름·화약에 불이 옮지 않으며, 바람 브러시도 작동하지 않습니다. 단 고체 열전도와 용암↔물 열전달은 진공에서도 작동합니다 |
| 강체 재질 | 상자·공·바닥에 **나무·철·구리·알루미늄·돌·고무·얼음** 7종 재질. 밀도·색·마찰·부력이 재질을 따르고, 이미 놓은 물체의 재질도 바꿀 수 있습니다 |
| 입자 ↔ 강체 | 강체가 차지한 칸으로 입자가 통과하지 못해 모래가 상자 위에 쌓이고 물이 흘러내립니다. **부력**으로 나무·고무·얼음은 뜨고 철·구리·알루미늄·돌은 가라앉습니다 |
| 재질 반응 | 나무 강체는 불에 타 사라지며 불·재를 남기고, 얼음 강체는 열에 녹아 물이 되며, 산성액은 나무·금속을 서서히 부식시킵니다 |
| 팔레트 | 4개 카테고리 탭(**원소 / 금속 / 강체·도구 / 매질**) — 세로 화면에서는 팔레트가 캔버스 아래로 내려가 엄지 영역을 유지합니다 |
| 프리셋 | **깃털 vs 쇠공 · 구리 냄비 끓이기 · 재질 부력 비교 · 진공에서는 불이 꺼짐 · 증류 실험(기울어진 냉각관)** 5종 |
| 에너지 계기판 | 물체를 탭하면 높이 h · 속도 v · 각속도 ω · 질량 · 재질 · 위치E · 운동E · 합계를 실시간 표시 |
| 성능 HUD | 상단에 `FPS / CA 틱 ms / 활성 입자 수 / 매질 / 최고 온도` |

## 실행·조작 요약 (폰)

1. 앱을 열면 위에 `Sandbox Lab v0.1.0-alpha.3`와 HUD가 보이고, 왼쪽(세로 화면에서는 아래)에 `[원소] [금속] [강체·도구] [매질]` 탭이 있습니다.
2. **원소** 탭에서 모래·물·불·기름·용암·산성액 등을 골라 캔버스를 드래그해 칠합니다.
3. **금속** 탭에서 구리·철·알루미늄·유리·얼음·히터를 칠합니다. 구리 막대 끝에 히터를 칠하면 열이 구리를 타고 퍼지는 것이 색으로 보입니다.
4. **강체·도구** 탭에서 상자·공·바닥을 놓고, 아래 재질 버튼으로 나무·철·구리 등을 고릅니다. 물을 채운 곳에 나무 상자를 넣으면 뜨고 철 상자는 가라앉습니다. `집기·선택`으로 물체를 탭하면 계기판이 뜨고 재질도 바꿀 수 있습니다.
5. 아래 바 `프리셋`에서 **구리 냄비 끓이기**를 고르면 구리 냄비+물+히터가 한 번에 놓이고, 몇 초 뒤 물이 끓어 증기가 올라옵니다.
6. 아래 `프리셋`에서 **증류 실험(기울어진 냉각관)**을 고르면 구리 냄비의 증기가 유리관을 타고 올라가 기울어진 냉각관(얼음 재킷)에서 물방울이 되어 오른쪽 비커에 고입니다.
7. `매질`을 **진공**으로 바꾸고 불을 칠하면 바로 꺼집니다(산소 없음). 나무에 불이 옮지도 않습니다.

## 저장소 구조

```
project.godot / main.tscn / export_presets.cfg / icon.svg
scripts/
  main.gd                 화면·입력·도구 상태 (오케스트레이터)
  sim/                    ── 시뮬레이션 계층 (화면과 분리, 헤드리스 테스트 가능)
    materials.gd          물질 19종 정의·물성(밀도·열전도·비열·발화점)
    ca_grid.gd            원소 CA 격자 + 온도장(열전도·상변화) + 강체 마스크·RGB 버퍼
    medium.gd             매질 4단계 설정
    rigid_world.gd        강체 세계 (재질 7종·입자 충돌·부력·연소/용해/부식·계기판 데이터)
    energy_calc.gd        에너지 순수 계산 함수 (mgh, ½mv²+½Iω²)
  ui/                     ── 표시 계층
    canvas_view.gd        실험 캔버스 렌더링·터치(핀치 줌/팬) 입력
    energy_panel.gd       에너지 계기판 패널
    theme_builder.gd      어두운 테마(큰 터치 버튼)
assets/                   폰트(NanumGothic, OFL) · 런처 아이콘
tests/test_runner.gd      헤드리스 자동 검증 (174개 체크 + 벤치마크)
tools/capture.gd          실제 화면 캡처 스크립트 (Xvfb+OpenGL)
screenshots/              릴리스용 실제 화면 캡처 PNG
signing/                  공개 알파 테스트 키스토어 (비밀 아님 — docs/SIGNING.md)
docs/SIGNING.md           서명 키 · 정식 키 전환 안내
docs/STAGE1_REPORT.md     alpha.1 검증 보고서
docs/STAGE2_REPORT.md     alpha.2 검증 보고서(흐름·가짜 처리·취약점·테스트 표·캡처)
docs/STAGE3_REPORT.md     alpha.3 검증 보고서(증기 흐름·온도 응결·증류 프리셋)
docs/workflows/build-android.yml   Android APK 자동 빌드 워크플로 원본 (아래 "자동 빌드(CI) 붙이는 법" 참고)
```

### 3단계 확장을 위한 분리

- **시뮬레이션(`scripts/sim/`)은 Godot 노드 트리·UI를 모릅니다.** `ca_grid.gd`는 `RefCounted` 순수 격자, `energy_calc.gd`는 순수 함수라 헤드리스에서 바로 검증됩니다.
- **강체 부품**은 `rigid_world.gd`의 `spawn_*()` + `info` 메타데이터(재질·질량·관성·저항·모양·색)로 정의됩니다. 모터·기어·조인트는 이 위에 얹으면 됩니다.
- **열·물성**은 `materials.gd`의 배열(밀도·열전도·비열·열 섞임 비율·발화점)에 모여 있어, 새 물질은 배열에 한 줄씩 추가하면 팔레트·열 계산·부력에 자동으로 반영됩니다.
- **표시 계층**은 `rigid_world.get_energy()`가 주는 같은 딕셔너리를 `energy_panel.gd`가 그리는 구조라, 기어 트레인 표·전자석 힘 행은 계기판 패널에 행만 추가하면 됩니다.
- **저장 3슬롯**은 `ca_grid`(cells/life RLE)·`rigid_world`(바디 info/위치/속도)·`medium_level`·카메라를 직렬화하는 `scripts/sim/save_state.gd`를 2단계에 추가하는 자리를 남겨 두었습니다.
- 도구는 `main.gd`의 `_build_tool_defs()`에 탭별 목록으로 모여 있어, 새 도구는 정의 1개 + 포인터 처리 분기로 붙습니다.

## 개발자용 명령

```bash
# 자산 가져오기 (최초 1회)
godot --headless --path . --import

# 헤드리스 자동 검증
godot --headless --path . -s res://tests/test_runner.gd

# 로컬 Android APK 내보내기 (SDK·JDK17·4.7.2 템플릿 필요)
GODOT_ANDROID_KEYSTORE_RELEASE_PATH=signing/sandboxlab-alpha.keystore \
GODOT_ANDROID_KEYSTORE_RELEASE_USER=sandboxlab-alpha \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=sandboxlab-alpha \
godot --headless --path . --export-release "Android" build/SandboxLab-v0.1.0-alpha.3.apk
```

## 릴리스 방법

 같은 명령으로 빌드·서명해 Release에 게시했습니다.** Pickle GitHub App에는 구조상 `workflows` 권한이 없어 `.github/workflows/` 파일을 대신 푸시할 수 없었기 때문입니다. 워크플로 파일 원본은 `docs/workflows/build-android.yml`에 있습니다.
>
> **자동 빌드(CI) 붙이는 법 (GitHub 웹에서 한 번):** GitHub에서 `Add file → Create new file` → 파일 이름에 `.github/workflows/build-android.yml`을 입력하고 [`docs/workflows/build-android.yml`](docs/workflows/build-android.yml) 내용 전체를 붙여넣어 Commit하면 끝입니다. 이후부터 아래가 자동으로 동작합니다.

워크플로가 저장소에 올라가 있으면, 태그(`v*`)를 푸시하거나 `Actions → Build Android APK → Run workflow`를 실행할 때 GitHub Actions가:
1. Godot 4.7.2 + Android SDK 준비 → `--import`
2. 헤드리스 테스트 실행 (실패 시 빌드 중단)
3. 서명된 릴리스 APK 내보내기 (`versionName` = 태그에서 `v` 제외, `versionCode` = 1000 + 실행번호)
4. APK 서명·패키지명·버전 검증 + SHA-256 생성
5. **GitHub Release**에 APK·SHA-256 첨부 (`--latest`, prerelease 표시 없음 → Obtainium 기본 설정으로 추적 가능)

```bash
git tag v0.1.0-alpha.3
git push origin v0.1.0-alpha.3
```

## 알려진 alpha.3 한계

- **GitHub Actions 자동 빌드 워크플로**는 `docs/workflows/build-android.yml`에 준비되어 있으나 이번 빌드 시점에는 `.github/workflows/`에 올라가 있지 않습니다(위 "릴리스 방법"의 한 번 복사하면 활성화).
- 입자와 강체의 충돌은 **격자 마스크 방식**입니다(강체가 차지한 칸을 막음). 액체는 강체 속 칸으로 들어가지 못하므로 강체가 물을 밀어내며 물높이가 조금 출렁입니다.
- 공기 저항은 Godot `linear_damp`/`angular_damp`의 단순 감쇠식입니다(실제 유체 아님). 매질 토글은 강체에만 적용됩니다.
- `배속`은 원소 CA 틱에만 적용되고 강체 물리는 실시간(60 Hz)입니다. `일시정지`는 둘 다 멈춥니다.
- 부력은 몸체 주변 액체 비율로 근사합니다(유체 압력 계산 없음). 물체가 물에 잠긴 깊이에 따라 조금 흔들릴 수 있습니다.
- 열은 칸 단위 확산 근사이고 잠열(끓는 동안 온도 유지)은 없습니다. 얼음 녹는점은 상온에서 바로 녹지 않도록 게임값 60°C로 두었습니다.
- 증기 흐름은 눈금 사이를 옮겨 다니는 근사 모델입니다. 관 안에서 증기의 진행 방향을 칸마다 기억해 한 방향으로 흐르게 했기 때문에, 완전히 막힌 관에서는 증기가 벽을 따라 되돌아 흐를 수 있습니다.
- 응결 기준 온도는 85°C(게임값)이고, 증기는 110°C로 생성됩니다. 수명 타이머(200~255틱)는 온도가 계속 높아 응결하지 못할 때만 쓰는 안전장치입니다.
- 모터·기어·배선·전자석·저장은 다음 단계입니다.
- 서명 키는 공개 알파 테스트 키입니다 — 정식 키 전환은 [docs/SIGNING.md](docs/SIGNING.md).
