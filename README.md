# 🧪 Sandbox Lab (`element-sandbox`)

2D 물리 샌드박스 안드로이드 앱 — **1단계: 뼈대 + 첫 실측 빌드** (`v0.1.0-alpha.1`)

- Godot **4.7.2** (2D, GDScript, GL Compatibility)
- 패키지 ID `com.hayeon.sandboxlab` · 표시 이름 **Sandbox Lab**
- 배포: **GitHub Releases APK + Obtainium 자동 업데이트**
  - 저장소 주소: <https://github.com/seabar18lom-alt/element-sandbox>
  - Obtainium에서 위 주소를 추가하면 새 릴리스를 자동으로 받습니다.

## 이 버전(1단계)에 들어간 것

| 영역 | 내용 |
|---|---|
| 원소 입자 시뮬 | 160×120 격자, 물질 8종(빈칸·모래·물·돌·나무·불·연기·재), 원형 붓 3단계(작게/보통/크게), 바람 브러시, 지우개, 배속 0.25×·0.5×·1×·2×, 일시정지, 한 틱 |
| 강체 맛보기 | 상자(12×8칸)·공(반지름 5칸)·바닥(드래그로 만드는 정지 발판)·집기/선택, 영구 바닥 + 좌우 벽 |
| 매질(공기 저항) | 전역 4단계 토글 — 진공 / 옅은 공기 / 보통 / 짙은 공기 |
| 낙하 비교 프리셋 | **깃털 vs 쇠공** — 같은 모양(반지름 5칸)·같은 높이에서 출발, 매질에 따라 다르게 떨어짐 |
| 에너지 계기판 | 물체를 탭하면 높이 h · 속도 v · 각속도 ω · 질량 · **위치E · 운동E · 합계**를 숫자와 막대로 실시간 표시 |
| 성능 HUD | 상단에 `FPS / CA 틱 ms / 활성 입자 수 / 매질` |
| 조작 | 가로 화면 고정(양쪽 가로), 한 손가락 = 도구, 두 손가락 = 확대·이동, 마우스 휠 확대, "화면 맞춤" 버튼 |

## 실행·조작 요약 (폰)

1. 앱을 열면 위에 `Sandbox Lab v0.1.0-alpha.1`과 HUD가 보이고, 왼쪽에 `[원소] [기계]` 탭이 있습니다.
2. **원소** 탭에서 물질을 고르고 캔버스를 드래그해 칠합니다. `바람` 도구는 드래그한 방향으로 연기·재·불만 밀어냅니다.
3. **기계** 탭에서 `상자`·`공`을 탭해 놓고, `바닥`은 가로로 드래그해 만듭니다. `집기·선택`으로 물체를 탭하면 오른쪽 위에 계기판이 뜨고, 끌면 옮길 수 있습니다.
4. 아래 바에서 `일시정지 / 한 틱 / 배속 / 매질(진공·옅은 공기·보통·짙은 공기)`을 바꿉니다.
5. `깃털 vs 쇠공` 버튼을 누르면 물체를 초기화하고 같은 높이에 깃털(가볍고 공기 저항 큼)과 쇠공(무겁고 공기 저항 작음)을 놓습니다. `진공`에서 다시 누르면 거의 동시에 떨어지고, `짙은 공기`에서는 쇠공이 먼저 떨어집니다.

## 저장소 구조

```
project.godot / main.tscn / export_presets.cfg / icon.svg
scripts/
  main.gd                 화면·입력·도구 상태 (오케스트레이터)
  sim/                    ── 시뮬레이션 계층 (화면과 분리, 헤드리스 테스트 가능)
    materials.gd          물질 8종 정의·성질
    ca_grid.gd            원소 CA 격자 (청크 활성화·바람·RGB 버퍼)
    medium.gd             매질 4단계 설정
    rigid_world.gd        강체 세계 (상자·공·플랫폼·프리셋·계기판 데이터)
    energy_calc.gd        에너지 순수 계산 함수 (mgh, ½mv²+½Iω²)
  ui/                     ── 표시 계층
    canvas_view.gd        실험 캔버스 렌더링·터치(핀치 줌/팬) 입력
    energy_panel.gd       에너지 계기판 패널
    theme_builder.gd      어두운 테마(큰 터치 버튼)
assets/                   폰트(NanumGothic, OFL) · 런처 아이콘
tests/test_runner.gd      헤드리스 자동 검증 (102개 체크 + 벤치마크)
signing/                  공개 알파 테스트 키스토어 (비밀 아님 — docs/SIGNING.md)
docs/SIGNING.md           서명 키 · 정식 키 전환 안내
docs/STAGE1_REPORT.md     검증 프로토콜 보고서(흐름·가짜 처리·취약점·테스트 표)
docs/workflows/build-android.yml   Android APK 자동 빌드 워크플로 원본 (아래 "자동 빌드(CI) 붙이는 법" 참고)
```

### 2단계 확장을 위한 분리

- **시뮬레이션(`scripts/sim/`)은 Godot 노드 트리·UI를 모릅니다.** `ca_grid.gd`는 `RefCounted` 순수 격자, `energy_calc.gd`는 순수 함수라 헤드리스에서 바로 검증됩니다.
- **강체 부품**은 `rigid_world.gd`의 `spawn_*()` + `info` 메타데이터(종류·질량·관성·저항·모양·색)로 정의됩니다. 2단계의 모터 3종(연속·서보·자유 회전축)·기어·기어 트레인은 이 위에 조인트/수식 연결을 얹고, 배선·전자석은 `ca_grid.gd` 옆에 별도 레이어(`scripts/sim/wiring.gd` 등)로 두면 됩니다.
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
godot --headless --path . --export-release "Android" build/SandboxLab.apk
```

## 릴리스 방법

> ℹ️ **이번 `v0.1.0-alpha.1`은 로컬에서 같은 명령으로 빌드·서명해 Release에 게시했습니다.** Pickle GitHub App에는 구조상 `workflows` 권한이 없어 `.github/workflows/` 파일을 대신 푸시할 수 없었기 때문입니다. 워크플로 파일 원본은 `docs/workflows/build-android.yml`에 있습니다.
>
> **자동 빌드(CI) 붙이는 법 (GitHub 웹에서 한 번):** GitHub에서 `Add file → Create new file` → 파일 이름에 `.github/workflows/build-android.yml`을 입력하고 [`docs/workflows/build-android.yml`](docs/workflows/build-android.yml) 내용 전체를 붙여넣어 Commit하면 끝입니다. 이후부터 아래가 자동으로 동작합니다.

워크플로가 저장소에 올라가 있으면, 태그(`v*`)를 푸시하거나 `Actions → Build Android APK → Run workflow`를 실행할 때 GitHub Actions가:
1. Godot 4.7.2 + Android SDK 준비 → `--import`
2. 헤드리스 테스트 실행 (실패 시 빌드 중단)
3. 서명된 릴리스 APK 내보내기 (`versionName` = 태그에서 `v` 제외, `versionCode` = 1000 + 실행번호)
4. APK 서명·패키지명·버전 검증 + SHA-256 생성
5. **GitHub Release**에 APK·SHA-256 첨부 (`--latest`, prerelease 표시 없음 → Obtainium 기본 설정으로 추적 가능)

```bash
git tag v0.1.0-alpha.2
git push origin v0.1.0-alpha.2
```

## 알려진 1단계 한계 (2단계에서 이어짐)

- **GitHub Actions 자동 빌드 워크플로**는 `docs/workflows/build-android.yml`에 준비되어 있으나 이번 빌드 시점에는 `.github/workflows/`에 올라가 있지 않습니다(위 "릴리스 방법"의 한 번 복사하면 활성화).
- 입자 격자와 강체는 아직 서로 충돌하지 않습니다(서로 통과).
- 공기 저항은 Godot `linear_damp`/`angular_damp`의 단순 감쇠식입니다(실제 유체 아님). 매질 토글은 강체에만 적용됩니다.
- `배속`은 원소 CA 틱에만 적용되고 강체 물리는 실시간(60 Hz)입니다. `일시정지`는 둘 다 멈춥니다.
- 물은 불을 끄면 함께 사라집니다(증기 물질 없음). 모터·기어·배선·전자석·저장은 2단계입니다.
- 서명 키는 공개 알파 테스트 키입니다 — 정식 키 전환은 [docs/SIGNING.md](docs/SIGNING.md).
