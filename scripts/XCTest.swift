// Command Line Tools 不带 XCTest。这里只实现 DaycatchTests 用到的那几个断言，
// 让测试文件不用改就能编译运行（见 scripts/test.sh）。
@_exported import Foundation
import Synchronization

open class XCTestCase {
    public required init() {}
    open func setUp() {}
    open func tearDown() {}
}

private let failureCount = Mutex(0)

public func XCTFail(_ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    failureCount.withLock { $0 += 1 }
    print("\(file):\(line): error: \(message)")
}

/// 断言失败时报告；表达式自己抛错也算失败。
private func check(
    _ passed: () throws -> Bool, _ failure: () -> String, _ message: () -> String, _ file: StaticString, _ line: UInt
) {
    do {
        if try !passed() { XCTFail("\(failure()) \(message())", file: file, line: line) }
    } catch {
        XCTFail("抛出了 \(error) \(message())", file: file, line: line)
    }
}

public func XCTAssertTrue(
    _ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    check(expression, { "应为 true" }, message, file, line)
}

public func XCTAssertFalse(
    _ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    check({ try !expression() }, { "应为 false" }, message, file, line)
}

public func XCTAssertEqual<T: Equatable>(
    _ left: @autoclosure () throws -> T, _ right: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    var values = ""
    check({
        let (a, b) = (try left(), try right())
        values = "(\(a)) 不等于 (\(b))"
        return a == b
    }, { values }, message, file, line)
}

public func XCTAssertNotEqual<T: Equatable>(
    _ left: @autoclosure () throws -> T, _ right: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    check({ try left() != right() }, { "两个值不应相等" }, message, file, line)
}

public func XCTAssertNil(
    _ expression: @autoclosure () throws -> Any?, _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    check({ try expression() == nil }, { "应为 nil" }, message, file, line)
}

public func XCTAssertNotNil(
    _ expression: @autoclosure () throws -> Any?, _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    check({ try expression() != nil }, { "不应为 nil" }, message, file, line)
}

public func XCTAssertThrowsError<T>(
    _ expression: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line, _ handler: (Error) -> Void = { _ in }
) {
    do {
        _ = try expression()
        XCTFail("应该抛错 \(message())", file: file, line: line)
    } catch {
        handler(error)
    }
}

public struct XCTUnwrapError: Error {}

public func XCTUnwrap<T>(
    _ expression: @autoclosure () throws -> T?, _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) throws -> T {
    if let value = try expression() { return value }
    XCTFail("不应为 nil \(message())", file: file, line: line)
    throw XCTUnwrapError()
}

// MARK: - 运行（由 scripts/test.sh 生成的入口调用）

private let results = Mutex((run: 0, failed: [String]()))

public func runTest(_ name: String, _ body: @Sendable () async throws -> Void) async {
    let before = failureCount.withLock { $0 }
    do { try await body() } catch { XCTFail("\(name) 抛出了 \(error)") }
    let failed = failureCount.withLock { $0 } > before
    results.withLock {
        $0.run += 1
        if failed { $0.failed.append(name) }
    }
}

public func finishTests() -> Never {
    let (run, failed) = results.withLock { $0 }
    for name in failed { print("失败：\(name)") }
    print("共 \(run) 个测试，\(failed.count) 个失败")
    exit(run > 0 && failed.isEmpty ? 0 : 1)
}
