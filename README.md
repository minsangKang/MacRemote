# MacRemote

아이폰으로 같은 Wi‑Fi에 있는 맥의 디스플레이 밝기, 볼륨, 잠자기, 잠자기 예약을 제어합니다.
아이폰 앱 설정에서 연결 방식을 고를 수 있습니다.

| | 헬퍼 앱 방식 | SSH 방식 |
|---|---|---|
| 맥 준비 | MacRemote Helper 실행 | 원격 로그인 + m1ddc (+ BetterDisplay) |
| 상태 동기화 | 실시간 | 5초마다 읽기 |
| DDC 안 되는 모니터 | 헬퍼가 직접 소프트웨어 디밍 | BetterDisplay가 있을 때만 조절 |
| 보안 | 6자리 코드 기반 TLS-PSK | SSH 비밀번호 + 호스트 키 고정 |

## 빌드

```bash
make generate   # xcodeproj 생성 (XcodeGen)
make mac        # 맥 헬퍼 빌드 → /Applications 설치 → 실행
make open       # Xcode 열기 → MacRemote 스킴 + 본인 팀 선택 → 아이폰에 설치
```

## 헬퍼 앱 방식

1. 맥미니에서 `make mac`을 실행합니다. (또는 빌드한 `MacRemoteHelper.app`을 복사)
2. 처음 실행할 때 로컬 네트워크 권한과 방화벽 허용을 승인합니다.
3. 메뉴바 아이콘을 눌러 페어링 코드를 확인하고 "로그인 시 실행"을 켭니다.
4. 아이폰 앱 설정 → 헬퍼 앱 → 맥 선택 → 코드 입력 → 저장

## SSH 방식

1. 맥미니: 시스템 설정 → 일반 → 공유 → 원격 로그인 켜기
2. 맥미니 터미널:
   ```bash
   brew install m1ddc
   ```
3. (선택) DDC가 안 되는 모니터: BetterDisplay를 실행해 두고
   ```bash
   brew install waydabber/betterdisplay/betterdisplaycli
   ```
4. 아이폰 앱 설정 → SSH → 호스트(예: `macmini.local`), 사용자 이름, 비밀번호 입력 → 저장

잠자기 예약은 맥의 `~/.macremote/`에 상태 파일을 두고 백그라운드 스크립트로 실행합니다.

## 참고

- DDC 코드는 [MonitorControl](https://github.com/MonitorControl/MonitorControl), [m1ddc](https://github.com/waydabber/m1ddc)(둘 다 MIT)를 참고했습니다.
- 잠든 맥은 아이폰에서 깨울 수 없습니다.
- 헬퍼 앱과 BetterDisplay를 동시에 쓰면 같은 모니터를 두 번 어둡게 할 수 있으니 테스트할 때는 한쪽만 켜 두세요.
