.PHONY: help run build bundle dmg clean test

BUILD_DIR := $(abspath .build/make)
APP_BUNDLE := $(BUILD_DIR)/Release/Agent Task Manager.app
XCODEBUILD := xcodebuild -project AgentTaskManager.xcodeproj -scheme AgentTaskManager

help:
	@printf '%-14s %s\n' \
		'make help' 'List available targets' \
		'make run' 'Build and open Agent Task Manager' \
		'make build' 'Build the Release app with local signing' \
		'make bundle' 'Verify the app bundle in .build/make/Release/' \
		'make dmg' 'Package the locally signed Release app in a DMG' \
		'make clean' 'Remove this Makefile’s outputs from .build/make/' \
		'make test' 'Run the AgentTaskManagerTests unit test target'

run: bundle
	open -n "$(APP_BUNDLE)"

build:
	$(XCODEBUILD) -configuration Release -destination 'generic/platform=macOS' \
		-derivedDataPath "$(BUILD_DIR)/DerivedData" \
		CONFIGURATION_BUILD_DIR="$(BUILD_DIR)/Release" CODE_SIGN_IDENTITY=- build

bundle: build
	codesign --verify --deep --strict --verbose=2 "$(APP_BUNDLE)"
	@printf 'App bundle: %s\n' "$(APP_BUNDLE)"

dmg: bundle
	@set -eu; \
		version=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$(APP_BUNDLE)/Contents/Info.plist"); \
		staging=$$(mktemp -d "$(BUILD_DIR)/dmg.XXXXXX"); \
		trap 'rm -rf "$$staging"' EXIT; \
		mkdir "$$staging/contents"; \
		ditto "$(APP_BUNDLE)" "$$staging/contents/Agent Task Manager.app"; \
		ln -s /Applications "$$staging/contents/Applications"; \
		hdiutil create -volname "Agent Task Manager" -srcfolder "$$staging/contents" \
			-format UDZO "$$staging/image.dmg"; \
		hdiutil verify "$$staging/image.dmg"; \
		dmg="$(BUILD_DIR)/Release/Agent-Task-Manager-$$version.dmg"; \
		mv -f "$$staging/image.dmg" "$$dmg"; \
		printf 'Disk image: %s\n' "$$dmg"

clean:
	$(RM) -r .build/make

test:
	$(XCODEBUILD) -configuration Debug -destination 'platform=macOS' \
		-derivedDataPath "$(BUILD_DIR)/TestDerivedData" \
		-only-testing:AgentTaskManagerTests -parallel-testing-enabled NO \
		CODE_SIGN_IDENTITY=- GENERATE_INFOPLIST_FILE=YES test
