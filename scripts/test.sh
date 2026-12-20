#!/bin/bash
# 编译并运行单元测试。只需要 Command Line Tools：用 scripts/XCTest.swift 代替 Xcode 才有的 XCTest。
# 不联网、不启动 App：只编译纯逻辑源码。最后顺便测一下 server/ 里的插件。
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=build/tests
TARGET="$(uname -m)-apple-macosx26.0"
mkdir -p "$OUT"

xcrun swiftc -swift-version 6 -target "$TARGET" -parse-as-library -module-name XCTest \
    -emit-module -emit-module-path "$OUT/XCTest.swiftmodule" -emit-library -static -o "$OUT/libXCTest.a" \
    scripts/XCTest.swift

# 没有 Xcode 的测试发现机制：扫一遍 "func testXxx()" 生成入口
{
    echo 'import XCTest'
    echo '@main enum AllTests { static func main() async {'
    awk '
        /class [A-Za-z0-9_]+: XCTestCase/ { match($0, /class [A-Za-z0-9_]+/); type = substr($0, RSTART + 6, RLENGTH - 6) }
        /^ *func test[A-Za-z0-9_]*\(\)/ {
            match($0, /test[A-Za-z0-9_]*/); name = substr($0, RSTART, RLENGTH)
            call = "test." name "()"
            if ($0 ~ /\) async/) call = "await " call
            if ($0 ~ / throws/) call = "try " call
            printf "await runTest(\"%s.%s\") { let test = %s(); test.setUp(); defer { test.tearDown() }; %s }\n", type, name, type, call
        }
    ' DaycatchTests/*.swift
    echo 'finishTests() } }'
} > "$OUT/AllTests.swift"

xcrun swiftc -swift-version 6 -target "$TARGET" -parse-as-library -module-name DaycatchTests \
    -I "$OUT" -L "$OUT" -lXCTest -o "$OUT/DaycatchTests" \
    DaycatchTests/*.swift Daycatch/Model/*.swift Daycatch/AI/*.swift Daycatch/Localization/*.swift \
    Daycatch/Agenda/AgendaQuery.swift Daycatch/QQ/QQAlert.swift Daycatch/Hotkeys/Shortcut.swift Daycatch/Settings/CredentialStore.swift \
    Daycatch/Recognition/SpeechAudioConverter.swift "$OUT/AllTests.swift"

# 测试里的期望文案是中文，固定界面语言，不受系统语言影响
"$OUT/DaycatchTests" -AppleLanguages '(zh-Hans)'

python3 server/test_plugin.py
