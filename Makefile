PROJECT := MacRemote.xcodeproj
IOS     := MacRemote

.PHONY: generate build-ios open clean

# 소스 파일 추가/삭제 시 xcodeproj 재생성
generate:
	xcodegen generate

# 아이폰 앱 컴파일 확인용 (서명 없이 시뮬레이터 빌드)
build-ios: generate
	xcodebuild -project $(PROJECT) -scheme $(IOS) -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO

# 아이폰 실기기 설치는 Xcode에서 MacRemote 스킴을 선택해 실행
open: generate
	open $(PROJECT)

clean:
	rm -rf build
	xcodebuild -project $(PROJECT) -scheme $(IOS) clean
