# Daycatch 命令行构建。只需要 Command Line Tools（xcode-select --install），不需要 Xcode。
APP := build/Daycatch.app
CONTENTS := $(APP)/Contents
BUNDLE_ID := com.subaru486desuwa.daycatch
# 本机语音识别（SpeechAnalyzer）从 macOS 26 才有
TARGET := $(shell uname -m)-apple-macosx26.0

# 版本号给人看（默认取最近一个 git tag），构建号是提交数
VERSION := $(shell git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//')
ifeq ($(VERSION),)
VERSION := 0.1.0
endif
BUILD_NUMBER := $(shell git rev-list --count HEAD 2>/dev/null)
ifeq ($(BUILD_NUMBER),)
BUILD_NUMBER := 1
endif

.PHONY: build test run clean

build:
	mkdir -p build/AppIcon.iconset $(CONTENTS)/MacOS $(CONTENTS)/Resources
	xcrun swiftc -O -wmo -swift-version 6 -target $(TARGET) -module-name Daycatch \
		-o build/Daycatch $$(find Daycatch -name '*.swift')
	mv -f build/Daycatch $(CONTENTS)/MacOS/Daycatch
	cp Daycatch/Assets.xcassets/AppIcon.appiconset/*.png build/AppIcon.iconset/
	iconutil -c icns -o $(CONTENTS)/Resources/AppIcon.icns build/AppIcon.iconset
	cp Daycatch/Assets.xcassets/MenuBarIcon.imageset/*.png $(CONTENTS)/Resources/
	cp -R Daycatch/*.lproj $(CONTENTS)/Resources/
	cp Daycatch/Info.plist $(CONTENTS)/Info.plist
	plutil -replace CFBundleShortVersionString -string "$(VERSION)" $(CONTENTS)/Info.plist
	plutil -replace CFBundleVersion -string "$(BUILD_NUMBER)" $(CONTENTS)/Info.plist
	@# 同步盘可能给新文件附上 FinderInfo / 来源标记；只清理本次构建产物，避免 codesign 拒绝签名
	xattr -cr $(APP)
	@# ad-hoc 签名默认以二进制哈希为身份，每次编译都会变，已授予的权限随之失效；
	@# 这里把身份固定为 Bundle ID，重新编译后不用重新授权
	codesign --force --options runtime --entitlements Daycatch/Daycatch.entitlements --sign - \
		-r='designated => identifier "$(BUNDLE_ID)"' $(APP)
	codesign --verify --strict $(APP)

test:
	scripts/test.sh

run: build
	-pkill -x Daycatch
	open $(APP)

clean:
	rm -rf build
