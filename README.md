# MacRemote

아이폰으로 같은 Wi‑Fi에 있는 맥의 디스플레이 밝기, 볼륨, 미디어 재생·일시정지, 잠자기, 잠자기 예약을 SSH로 제어합니다.

## 빌드

```bash
make generate   # xcodeproj 생성 (XcodeGen)
make open       # Xcode 열기 → MacRemote 스킴 + 본인 팀 선택 → 아이폰에 설치
```

## 맥 준비

1. 시스템 설정 → 일반 → 공유 → 원격 로그인 켜기
2. 터미널:
   ```bash
   brew install m1ddc
   ```
3. (선택) DDC가 안 되는 모니터: BetterDisplay를 실행해 두고
   ```bash
   brew install waydabber/betterdisplay/betterdisplaycli
   ```
4. (선택) 영상 재생·일시정지: Chrome → 보기 → 개발자 → **Apple 이벤트의 JavaScript 허용** 켜기
   - 처음 누를 때 맥 화면에 Chrome 제어 권한 창이 뜨면 허용합니다.
5. 아이폰 앱 설정 → 호스트(예: `macmini.local`), 사용자 이름, 비밀번호 입력 → 저장

- 상태는 5초마다 읽어옵니다.
- 잠자기 예약은 맥의 `~/.macremote/`에 상태 파일을 두고 백그라운드 스크립트로 실행합니다.
- 재생·일시정지는 Chrome의 모든 탭에 있는 영상(넷플릭스, 유튜브 등)을 직접 제어합니다.

## 참고

- DDC 제어는 [m1ddc](https://github.com/waydabber/m1ddc)(MIT)를 사용합니다.
- 잠든 맥은 아이폰에서 깨울 수 없습니다.
