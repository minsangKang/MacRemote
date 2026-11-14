PROJECT := MacRemote.xcodeproj
HELPER  := MacRemoteHelper
IOS     := MacRemote
HELPER_DIR = $(shell xcodebuild -project $(PROJECT) -scheme $(HELPER) -configuration Release -showBuildSettings 2>/dev/null | awk '/ BUILT_PRODUCTS_DIR =/{print $$3}')

.PHONY: generate mac build-mac build-ios run open clean

# 소스 파일 추가/삭제 시 xcodeproj 재생성
generate:
	xcodegen generate

# 맥 헬퍼 Release 빌드 후 /Applications에 설치하고 실행
mac: build-mac
	-pkill -x $(HELPER)
	rm -rf /Applications/$(HELPER).app
	cp -R "$(HELPER_DIR)/$(HELPER).app" /Applications/
	open /Applications/$(HELPER).app
	@echo "✅ /Applications/$(HELPER).app 설치 완료"

build-mac: generate
	xcodebuild -project $(PROJECT) -scheme $(HELPER) -configuration Release build

# 아이폰 앱 컴파일 확인용 (서명 없이 시뮬레이터 빌드)
build-ios: generate
	xcodebuild -project $(PROJECT) -scheme $(IOS) -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO

run:
	open /Applications/$(HELPER).app

# 아이폰 실기기 설치는 Xcode에서 MacRemote 스킴을 선택해 실행
open: generate
	open $(PROJECT)

clean:
	rm -rf build
	xcodebuild -project $(PROJECT) -scheme $(HELPER) clean
