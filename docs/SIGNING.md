# 서명 키 안내 (Signing)

## 현재 상태 — 알파 테스트 키 (공개·비밀 아님)

- 파일: `signing/sandboxlab-alpha.keystore` (PKCS12)
- 키 별칭(alias): `sandboxlab-alpha`
- 저장소·키 비밀번호: `sandboxlab-alpha` (둘 다 공개)
- 인증서: `CN=Sandbox Lab Alpha Test Key, OU=Alpha, O=Sandbox Lab, L=Gwangju, C=KR`
- SHA-256 지문: `0B:17:61:6B:90:25:AF:C2:89:FE:DA:8B:14:A3:28:C6:3C:ED:16:41:94:E9:15:C3:79:70:B5:0E:03:30:80:AF`

**왜 저장소에 키를 넣었나:** GitHub Actions가 실행될 때마다 같은 키로 서명해야, 폰에 설치된 앱 위로 새 버전이 업데이트(덮어쓰기 설치)됩니다. 서명이 매번 달라지면 Obtainium 업데이트가 실패하고 매번 삭제 후 재설치해야 합니다. 알파 기간에는 비밀로 할 개인정보가 없는 전용 테스트 키를 저장소에 공개해 빌드를 재현 가능하게 했습니다.

> ⚠️ 이 키는 **테스트 전용**입니다. 스토어 정식 배포, 유료 판매, 진짜 개인 키처럼 쓰지 마세요. 이 키를 가진 사람은 누구나 같은 패키지 이름(`com.hayeon.sandboxlab`)으로 서명된 APK를 만들 수 있습니다.

## 정식 릴리스 키로 바꾸는 방법

워크플로는 아래 GitHub 저장소 Secret이 있으면 자동으로 그 키를 사용하고, 없으면 알파 테스트 키를 사용합니다.

1. 새 릴리스 키스토어 생성 (예: 로컬에서 한 번, 안전한 곳에 백업):

   ```bash
   keytool -genkeypair -v \
     -keystore sandboxlab-release.keystore \
     -alias sandboxlab \
     -keyalg RSA -keysize 2048 -validity 10000 \
     -dname "CN=Sandbox Lab, O=<본인/조직>, L=Gwangju, C=KR"
   ```

   - 비밀번호는 특수문자를 피하고 영문·숫자만 쓰는 것을 권장합니다(Godot/apksigner 이슈 예방).
   - 키스토어 파일과 비밀번호를 따로 백업하세요. **잃어버리면 기존 앱을 업데이트할 수 없습니다.**

2. GitHub 저장소 → `Settings → Secrets and variables → Actions`에 세 Secret 추가:

   | Secret | 값 |
   |---|---|
   | `ANDROID_KEYSTORE_BASE64` | `base64 -w 0 sandboxlab-release.keystore` 결과 |
   | `ANDROID_KEY_ALIAS` | `sandboxlab` |
   | `ANDROID_KEYSTORE_PASSWORD` | 키스토어 비밀번호 (키 비밀번호와 동일하게) |

3. 다음 태그를 푸시하면 Releases의 APK가 정식 키로 서명됩니다.

4. **서명 키를 바꾸면 기존 알파 앱 위에 덮어쓰기가 안 됩니다.** 폰에서 기존 `Sandbox Lab`을 한 번 삭제한 뒤 새 APK를 설치해야 합니다(이후부터는 같은 키라 자동 업데이트 유지).

## 수동 빌드 시 (로컬)

`export_presets.cfg`의 `keystore/release*` 값은 비워 두었습니다(경로·비밀번호를 저장소에 커밋하지 않기 위함). 대신 Godot이 지원하는 환경 변수로 넘깁니다:

```bash
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$PWD/signing/sandboxlab-alpha.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="sandboxlab-alpha"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="sandboxlab-alpha"
godot --headless --path . --export-release "Android" build/SandboxLab.apk
```

검증:

```bash
apksigner verify --verbose --print-certs build/SandboxLab.apk
```

## 키를 저장소에서 완전히 빼려면

정식 Secret으로 전환한 뒤에는 `signing/sandboxlab-alpha.keystore`를 저장소에서 삭제해도 됩니다. 단, 알파 키로 서명된 설치본이 남아 있다면 그 사용자는 한 번 재설치가 필요합니다.
