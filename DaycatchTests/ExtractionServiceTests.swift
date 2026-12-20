import XCTest

final class ExtractionServiceTests: XCTestCase {
    private func service(_ provider: FakeProvider) -> ExtractionService {
        ExtractionService(provider: provider, timeZone: shanghai, now: { referenceNow })
    }

    func testEndToEndWithFakeAI() async throws {
        let provider = FakeProvider(reply: specSampleJSON)
        let result = try await service(provider).extract(text: "周四下午3点开 Q4 复盘会")
        XCTAssertEqual(result.items.map(\.title), ["Q4 复盘会", "准备各自模块的 Q4 数据"])

        let request = try XCTUnwrap(provider.requests.first)
        XCTAssertTrue(request.user.contains("2026-11-17T17:43:00+08:00"))
        XCTAssertTrue(request.user.contains("周四下午3点开 Q4 复盘会"))
        XCTAssertFalse(request.responseSchema.isEmpty)
    }

    /// 选中和截图的是别人的文字，只提取不回答；自己输入或说出来的才可能是提问
    func testOnlyAnswersQuestionsWhenAsked() async throws {
        let provider = FakeProvider(reply: #"{"items":[],"answer":"好"}"#)
        let ignored = try await service(provider).extract(text: "最近有什么要做的")
        XCTAssertNil(ignored.answer)
        var asking = service(provider)
        asking.answersQuestions = true
        let answered = try await asking.extract(text: "最近有什么要做的")
        XCTAssertEqual(answered.answer, "好")

        func fields(_ request: AICompletionRequest) throws -> Set<String> {
            let schema = try XCTUnwrap(JSONSerialization.jsonObject(with: request.responseSchema) as? [String: Any])
            return try Set(XCTUnwrap(schema["properties"] as? [String: Any]).keys)
        }
        let plain = provider.requests[0], question = provider.requests[1]
        XCTAssertFalse(plain.system.contains("\"query\""))
        XCTAssertEqual(try fields(plain), ["summary", "items"])
        XCTAssertTrue(question.system.hasPrefix(plain.system))
        XCTAssertTrue(question.system.contains("\"query\"") && question.system.contains("\"answer\""))
        XCTAssertEqual(try fields(question), ["summary", "items", "query", "answer"])
    }

    func testPropagatesProviderErrors() async {
        do {
            _ = try await service(FakeProvider(error: AIError.unauthorized)).extract(text: "明天开会")
            XCTFail()
        } catch {
            XCTAssertEqual(error as? AIError, .unauthorized)
        }
    }

    func testUnparseableReplyIsFriendlyError() async {
        do {
            _ = try await service(FakeProvider(reply: "我不确定你的意思")).extract(text: "明天开会")
            XCTFail()
        } catch {
            XCTAssertEqual(error as? ExtractionError, .notJSON)
            XCTAssertEqual(Notice(error), Notice(title: "AI 返回的内容无法解析", message: "AI 返回的内容不是有效的 JSON。可以重试一次，或在设置里换一个模型。", action: .retry))
        }
    }

    func testEmptyInputSkipsAI() async throws {
        let provider = FakeProvider(reply: specSampleJSON)
        let result = try await service(provider).extract(text: "   \n ")
        XCTAssertTrue(result.items.isEmpty)
        XCTAssertTrue(provider.requests.isEmpty)
    }

    func testTooLongInputRejected() async {
        let text = String(repeating: "字", count: ExtractionService.maxInputLength + 1)
        do {
            _ = try await service(FakeProvider(reply: "{}")).extract(text: text)
            XCTFail()
        } catch {
            XCTAssertEqual(error as? AIError, .textTooLong(ExtractionService.maxInputLength))
        }
    }
}

final class ExtractionPromptTests: XCTestCase {
    func testUserMessageContainsDateContext() {
        let message = ExtractionPrompt.userMessage(text: "下周一前发给法务", now: referenceNow, timeZone: shanghai)
        XCTAssertTrue(message.contains("当前时间：2026-11-17T17:43:00+08:00（星期二）"))
        XCTAssertTrue(message.contains("时区：Asia/Shanghai（UTC+08:00）"))
        XCTAssertTrue(message.contains("- 2026-11-17 星期二（今天）"))
        XCTAssertTrue(message.contains("- 2026-11-18 星期三（明天）"))
        XCTAssertTrue(message.contains("- 2026-11-23 星期一"))
        XCTAssertTrue(message.contains("<text>\n下周一前发给法务\n</text>"))
    }

    func testNegativeOffset() {
        let newYork = TimeZone(identifier: "America/New_York")!
        let message = ExtractionPrompt.userMessage(text: "x", now: referenceNow, timeZone: newYork)
        XCTAssertTrue(message.contains("UTC-05:00"))
        XCTAssertTrue(message.contains("2026-11-17T04:43:00-05:00"))
    }

    func testSchemaIsValidJSON() throws {
        let schema = try XCTUnwrap(JSONSerialization.jsonObject(with: ExtractionPrompt.responseSchema()) as? [String: Any])
        XCTAssertEqual(schema["additionalProperties"] as? Bool, false)
        for language in [AppLanguage.chinese, .english] { XCTAssertTrue(inLanguage(language) { ExtractionPrompt.system() }.contains("inferred")) }
    }

    /// 分钟数由设置里的表决定，AI 只判断类型。示例里不能出现提前量，否则模型会照抄，盖过那张表。
    func testPromptsAskForCategoryAndDoNotSuggestLeadTime() throws {
        for language in [AppLanguage.chinese, .english] {
            let prompt = inLanguage(language) { ExtractionPrompt.system() }
            for category in ItemCategory.allCases { XCTAssertTrue(prompt.contains("\"\(category.rawValue)\""), category.rawValue) }
            XCTAssertFalse(prompt.contains("\"alarmMinutesBefore\":"))
        }
        let schema = try XCTUnwrap(JSONSerialization.jsonObject(with: ExtractionPrompt.responseSchema()) as? [String: Any])
        let items = try XCTUnwrap((schema["properties"] as? [String: Any])?["items"] as? [String: Any])
        let item = try XCTUnwrap(items["items"] as? [String: Any])
        let category = try XCTUnwrap((item["properties"] as? [String: Any])?["category"] as? [String: Any])
        XCTAssertEqual(category["enum"] as? [String], ItemCategory.allCases.map(\.rawValue) + ["other"])
        XCTAssertTrue((item["required"] as? [String])?.contains("category") == true)
    }

    /// 截图里的倒计时（"将在 1小时26分钟后重置 · 15:49"）也要能被识别成待办，
    /// 提示词里必须有「等待某个时刻」和「相对时长换算」这两条规则。
    func testPromptsCoverCountdownWaiting() {
        let chinese = ExtractionPrompt.system(), english = inLanguage(.english) { ExtractionPrompt.system() }
        XCTAssertTrue(chinese.contains("重置") && chinese.contains("相对时长"))
        XCTAssertTrue(english.contains("resets") && english.contains("relative durations"))
    }
}
