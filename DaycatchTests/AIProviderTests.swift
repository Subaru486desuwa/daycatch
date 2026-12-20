import XCTest

final class AIProviderTests: XCTestCase {
    private let request = AICompletionRequest(system: "SYS", user: "USER", responseSchema: ExtractionPrompt.responseSchema())

    // MARK: - 工厂

    func testFactoryValidatesConfiguration() {
        func make(_ key: String, _ model: String, _ url: String, _ provider: ProviderKind = .openai) -> Error? {
            do {
                _ = try AIClient(provider: provider, apiKey: key, model: model, baseURL: url)
                return nil
            } catch { return error }
        }
        XCTAssertEqual(make(" ", "m", "https://a.com") as? AIError, .missingAPIKey)
        XCTAssertEqual(make("k", "", "https://a.com") as? AIError, .missingModel)
        XCTAssertEqual(make("k", "m", "") as? AIError, .invalidBaseURL)
        XCTAssertEqual(make("k", "m", "ftp://a.com") as? AIError, .invalidBaseURL)
        XCTAssertNil(make("k", "m", "https://a.com/v1/"))
        XCTAssertEqual(try AIClient(provider: .anthropic, apiKey: "k", model: "m", baseURL: "https://api.anthropic.com").apiStyle, .messages)
        XCTAssertEqual(try AIClient(provider: .deepseek, apiKey: "k", model: "m", baseURL: "https://api.deepseek.com/v1").apiStyle, .chatCompletions)
    }

    // MARK: - Anthropic

    private func anthropic(_ http: StubHTTPClient, model: String = "claude-opus-5-5") -> AIClient {
        try! AIClient(provider: .anthropic, apiKey: "sk-ant", model: model, baseURL: "https://api.anthropic.com", http: http)
    }

    func testAnthropicRequestShape() async throws {
        let http = StubHTTPClient([(200, #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"{\"items\":[]}"}],"stop_reason":"end_turn"}"#)])
        let text = try await anthropic(http).complete(request)
        XCTAssertEqual(text, #"{"items":[]}"#)

        let sent = http.requests[0]
        XCTAssertEqual(sent.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(sent.value(forHTTPHeaderField: "x-api-key"), "sk-ant")
        XCTAssertNil(sent.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(sent.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
        XCTAssertEqual(sent.value(forHTTPHeaderField: "anthropic-beta"), "server-side-fallback-2026-07-01")

        let body = http.body(at: 0)
        XCTAssertEqual(body["model"] as? String, "claude-opus-5-5")
        XCTAssertEqual(body["system"] as? String, "SYS")
        XCTAssertEqual(body["fallbacks"] as? String, "default")
        let output = try XCTUnwrap(body["output_config"] as? [String: Any])
        XCTAssertEqual(output["effort"] as? String, "low")
        XCTAssertEqual((output["format"] as? [String: Any])?["type"] as? String, "json_schema")
        XCTAssertNil(body["temperature"])
        XCTAssertNil(body["thinking"])
    }

    func testAnthropicOldModelOmitsOptionalParameters() async throws {
        let http = StubHTTPClient([(200, #"{"content":[{"type":"text","text":"{}"}]}"#)])
        _ = try await anthropic(http, model: "claude-3-5-haiku-latest").complete(request)
        let body = http.body(at: 0)
        XCTAssertNil(body["fallbacks"])
        XCTAssertNil((body["output_config"] as? [String: Any])?["effort"])
        XCTAssertNil(http.requests[0].value(forHTTPHeaderField: "anthropic-beta"))
    }

    func testAnthropicRetriesWithoutOptionalParametersOn400() async throws {
        let http = StubHTTPClient([
            (400, #"{"type":"error","error":{"type":"invalid_request_error","message":"output_config: not supported"}}"#),
            (200, #"{"content":[{"type":"text","text":"ok"}]}"#),
        ])
        let text = try await anthropic(http).complete(request)
        XCTAssertEqual(text, "ok")
        XCTAssertEqual(http.requests.count, 2)
        XCTAssertNil(http.body(at: 1)["output_config"])
        XCTAssertNil(http.body(at: 1)["fallbacks"])
    }

    func testAnthropicErrors() async {
        await assertError(anthropic(StubHTTPClient([(401, #"{"error":{"message":"invalid x-api-key"}}"#)])), .unauthorized)
        await assertError(anthropic(StubHTTPClient([(404, #"{"error":{"message":"model: x"}}"#)])), .modelNotFound("claude-opus-5-5"))
        await assertError(anthropic(StubHTTPClient([(429, "{}")])), .rateLimited)
        await assertError(anthropic(StubHTTPClient([(529, #"{"error":{"message":"Overloaded"}}"#)])), .server(529, "Overloaded"))
        await assertError(anthropic(StubHTTPClient([(200, #"{"content":[],"stop_reason":"refusal"}"#)])), .refused)
        await assertError(anthropic(StubHTTPClient([(200, "<html>")])), .badResponse("响应不是 JSON"))

        let offline = StubHTTPClient([])
        offline.error = AIError(URLError(.notConnectedToInternet))
        await assertError(anthropic(offline), .offline)
    }

    // MARK: - OpenAI 兼容

    private func openAI(_ http: StubHTTPClient) -> AIClient {
        try! AIClient(provider: .custom, apiKey: "sk-oa", model: "deepseek-chat", baseURL: "https://api.deepseek.com/v1", http: http)
    }

    func testOpenAIRequestShape() async throws {
        let http = StubHTTPClient([(200, #"{"choices":[{"message":{"role":"assistant","content":"{\"items\":[]}"}}]}"#)])
        let text = try await openAI(http).complete(request)
        XCTAssertEqual(text, #"{"items":[]}"#)

        let sent = http.requests[0]
        XCTAssertEqual(sent.url?.absoluteString, "https://api.deepseek.com/v1/chat/completions")
        XCTAssertEqual(sent.value(forHTTPHeaderField: "Authorization"), "Bearer sk-oa")
        let body = http.body(at: 0)
        let messages = try XCTUnwrap(body["messages"] as? [[String: String]])
        XCTAssertEqual(messages, [["role": "system", "content": "SYS"], ["role": "user", "content": "USER"]])
        XCTAssertEqual((body["response_format"] as? [String: String])?["type"], "json_object")
    }

    func testOpenAIRetriesWithoutJSONMode() async throws {
        let http = StubHTTPClient([
            (400, #"{"error":{"message":"response_format is not supported"}}"#),
            (200, #"{"choices":[{"message":{"content":"ok"}}]}"#),
        ])
        let text = try await openAI(http).complete(request)
        XCTAssertEqual(text, "ok")
        XCTAssertNil(http.body(at: 1)["response_format"])
    }

    func testOpenAIErrors() async {
        await assertError(openAI(StubHTTPClient([(401, #"{"error":{"message":"Incorrect API key provided"}}"#)])), .unauthorized)
        await assertError(openAI(StubHTTPClient([(200, #"{"choices":[{"message":{"content":null,"refusal":"no"}}]}"#)])), .refused)
        await assertError(openAI(StubHTTPClient([(500, "oops")])), .server(500, "oops"))
    }

    /// 地址或协议不对时也是 404，以前会说成模型名写错了
    func testEmpty404IsNotAboutTheModel() async {
        await assertError(openAI(StubHTTPClient([(404, "")])), .endpointNotFound("https://api.deepseek.com/v1/chat/completions"))
        await assertError(openAI(StubHTTPClient([(404, #"{"error":{"message":"The model `x` does not exist"}}"#)])), .modelNotFound("deepseek-chat"))
        await assertError(anthropic(StubHTTPClient([(404, "")])), .endpointNotFound("https://api.anthropic.com/v1/messages"))
    }

    /// 中转没有某个模型时常报 503，原因只写在说明里
    func testServerErrorKeepsReason() {
        XCTAssertTrue(AIError.server(503, "No available channel for model x").notice.message.contains("No available channel for model x"))
    }

    // MARK: - DeepSeek

    private func provider(_ kind: ProviderKind, _ http: StubHTTPClient) throws -> any AIProvider {
        let baseURL = kind.defaultBaseURL(for: kind.defaultAPIStyle)
        return try AIClient(
            provider: kind, apiKey: "k", model: kind.defaultModel.isEmpty ? "m" : kind.defaultModel,
            baseURL: baseURL.isEmpty ? "https://example.com/v1" : baseURL, http: http
        )
    }

    /// deepseek-flash 默认会先思考再回答；提取日程用不上，白白变慢变贵
    func testDeepSeekUsesFlashWithThinkingOff() async throws {
        let http = StubHTTPClient([
            (400, #"{"error":{"message":"response_format is not supported"}}"#),
            (200, #"{"choices":[{"message":{"content":"ok"}}]}"#),
        ])
        _ = try await provider(.deepseek, http).complete(request)
        XCTAssertEqual(http.requests[0].url?.absoluteString, "https://api.deepseek.com/chat/completions")
        XCTAssertEqual(http.requests.count, 2)
        // 去掉 JSON 模式重试的那次也要关
        for index in http.requests.indices {
            XCTAssertEqual(http.body(at: index)["model"] as? String, "deepseek-flash")
            XCTAssertEqual((http.body(at: index)["thinking"] as? [String: String])?["type"], "disabled")
        }
    }

    /// 这个参数是 DeepSeek 私有的，发给别家可能直接报 400
    func testOtherProvidersDoNotGetThinkingParameter() async throws {
        for kind in [ProviderKind.openai, .qwen, .custom] {
            let http = StubHTTPClient([(200, #"{"choices":[{"message":{"content":"ok"}}]}"#)])
            _ = try await provider(kind, http).complete(request)
            XCTAssertNil(http.body(at: 0)["thinking"], kind.rawValue)
        }
    }

    /// 有的中转只有 messages 接口
    func testDeepSeekOverMessages() async throws {
        let http = StubHTTPClient([
            (400, #"{"error":{"message":"thinking is not supported"}}"#),
            (200, #"{"content":[{"type":"text","text":"ok"}]}"#),
        ])
        let text = try await AIClient(
            provider: .deepseek, apiKey: "k", model: "deepseek-flash", baseURL: "https://relay.example", apiStyle: .messages, http: http
        ).complete(request)
        XCTAssertEqual(text, "ok")

        let sent = http.requests[0]
        XCTAssertEqual(sent.url?.absoluteString, "https://relay.example/v1/messages")
        XCTAssertEqual(sent.value(forHTTPHeaderField: "x-api-key"), "k")
        XCTAssertEqual(sent.value(forHTTPHeaderField: "Authorization"), "Bearer k")
        XCTAssertEqual(http.body(at: 0)["model"] as? String, "deepseek-flash")
        XCTAssertEqual(http.body(at: 0)["system"] as? String, "SYS")
        XCTAssertEqual((http.body(at: 0)["thinking"] as? [String: String])?["type"], "disabled")
        XCTAssertNil(http.body(at: 0)["output_config"])
        // 中转不认这个参数时，去掉再试一次
        XCTAssertEqual(http.requests.count, 2)
        XCTAssertNil(http.body(at: 1)["thinking"])
    }

    func testMessagesURL() async throws {
        for (base, expected) in [
            (ProviderKind.deepseek.defaultBaseURL(for: .messages), "https://api.deepseek.com/anthropic/v1/messages"),
            ("https://relay.example/v1", "https://relay.example/v1/messages"),
            ("https://relay.example/v1/", "https://relay.example/v1/messages"),
        ] {
            let http = StubHTTPClient([(200, #"{"content":[{"type":"text","text":"ok"}]}"#)])
            _ = try await AIClient(provider: .custom, apiKey: "k", model: "m", baseURL: base, apiStyle: .messages, http: http).complete(request)
            XCTAssertEqual(http.requests[0].url?.absoluteString, expected)
        }
        // 末尾多写一个斜杠也行
        let chat = StubHTTPClient([(200, #"{"choices":[{"message":{"content":"ok"}}]}"#)])
        _ = try await AIClient(provider: .custom, apiKey: "k", model: "m", baseURL: " https://relay.example/v1/ ", http: chat).complete(request)
        XCTAssertEqual(chat.requests[0].url?.absoluteString, "https://relay.example/v1/chat/completions")
    }

    private func assertError(_ provider: any AIProvider, _ expected: AIError, file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await provider.complete(request)
            XCTFail("应该抛出 \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? AIError, expected, file: file, line: line)
        }
    }
}
