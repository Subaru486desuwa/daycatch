import Foundation

/// 组合提示词 → 调用 AI → 解析 JSON
struct ExtractionService: Sendable {
    static let maxInputLength = 20_000

    var provider: any AIProvider
    var timeZone: TimeZone = .current
    var now: @Sendable () -> Date = { Date() }
    /// 自己输入或说出来的才可能是提问；选中和截图的是别人的文字，只提取不回答
    var answersQuestions = false

    func extract(text: String) async throws -> ExtractionResult {
        let input = text.trimmed
        guard input.count <= Self.maxInputLength else { throw AIError.textTooLong(Self.maxInputLength) }
        guard !input.isEmpty else { return ExtractionResult(items: []) }

        let reply = try await provider.complete(AICompletionRequest(
            system: ExtractionPrompt.system(answersQuestions: answersQuestions),
            user: ExtractionPrompt.userMessage(text: input, now: now(), timeZone: timeZone),
            responseSchema: ExtractionPrompt.responseSchema(answersQuestions: answersQuestions)
        ))
        try Task.checkCancellation()
        var result = try ExtractionParser(timeZone: timeZone).parse(reply)
        if !answersQuestions { (result.query, result.answer) = (nil, nil) }
        return result
    }
}
