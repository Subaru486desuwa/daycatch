import Foundation

/// 设置里可选的服务商
enum ProviderKind: String, CaseIterable, Sendable {
    case anthropic, openai, deepseek, qwen, custom

    private var info: (name: String, baseURL: String, model: String) {
        switch self {
        case .anthropic: (L("Claude（Anthropic）", "Claude (Anthropic)"), "https://api.anthropic.com", "claude-opus-5-5")
        case .openai: ("OpenAI", "https://api.openai.com/v1", "gpt-5-mini")
        case .deepseek: ("DeepSeek", "https://api.deepseek.com", "deepseek-flash")
        case .qwen: (L("通义千问", "Qwen"), "https://dashscope.aliyuncs.com/compatible-mode/v1", "qwen-plus")
        case .custom: (L("自定义（OpenAI 兼容）", "Custom (OpenAI-compatible)"), "", "")
        }
    }
    var displayName: String { info.name }
    var defaultModel: String { info.model }

    /// DeepSeek 两种协议的官方地址不一样
    func defaultBaseURL(for style: APIStyle) -> String {
        self == .deepseek && style == .messages ? "https://api.deepseek.com/anthropic" : info.baseURL
    }

    var defaultAPIStyle: APIStyle { self == .anthropic ? .messages : .chatCompletions }
    /// DeepSeek 官方两种协议都有，自定义地址要看对方；其他家只有一种，不用选
    var hasAPIStyleChoice: Bool { self == .deepseek || self == .custom }
}

/// 接口协议：OpenAI 的 chat/completions，或 Anthropic 的 v1/messages。中转和自建服务可能只支持其中一种
enum APIStyle: String, CaseIterable, Sendable { case chatCompletions, messages }

struct AICompletionRequest: Sendable {
    var system: String
    var user: String
    /// 期望返回的 JSON Schema，支持结构化输出的服务商会用它约束回复
    var responseSchema: Data
}

/// 输入提示词，返回模型的原始文本回复
protocol AIProvider: Sendable {
    func complete(_ request: AICompletionRequest) async throws -> String
}

protocol HTTPClient: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

extension URLSession: HTTPClient {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await data(for: request)
            return (data, response as! HTTPURLResponse) // 地址只能是 http(s)，回来的一定是它
        } catch let error as URLError { throw AIError(error) }
    }
}

/// 一个填好地址、模型和 Key 的 AI 服务
struct AIClient: AIProvider {
    let provider: ProviderKind
    let apiKey, model: String
    let baseURL: URL
    let apiStyle: APIStyle
    let http: any HTTPClient

    /// 支持 `output_config.effort` 的模型前缀
    private static let effortModels = ["claude-opus-5", "claude-fable-5", "claude-sonnet-5", "claude-haiku-5-5", "claude-opus-4-8", "claude-opus-4-7", "claude-opus-4-6"]
    /// 支持 `fallbacks: "default"` 的模型
    private static let fallbackModels = ["claude-opus-5-5", "claude-opus-5", "claude-fable-5-1", "claude-sonnet-5-5"]

    init(provider: ProviderKind, apiKey: String, model: String, baseURL: String, apiStyle: APIStyle? = nil, http: any HTTPClient = URLSession.shared) throws {
        self.provider = provider
        self.apiKey = apiKey.trimmed
        self.model = model.trimmed
        self.apiStyle = apiStyle ?? provider.defaultAPIStyle
        self.http = http
        guard !self.apiKey.isEmpty else { throw AIError.missingAPIKey }
        guard !self.model.isEmpty else { throw AIError.missingModel }
        guard let url = URL(string: baseURL.trimmed), url.host != nil,
              ["http", "https"].contains(url.scheme?.lowercased()) else { throw AIError.invalidBaseURL }
        self.baseURL = url
    }

    /// 先带上可选参数；对方不认（400）就去掉，再试一次
    func complete(_ request: AICompletionRequest) async throws -> String {
        do { return try await send(request, full: true) } catch AIError.badRequest { return try await send(request, full: false) }
    }

    private func send(_ request: AICompletionRequest, full: Bool) async throws -> String {
        let (data, response) = try await http.send(urlRequest(request, full: full))
        guard (200..<300).contains(response.statusCode) else { throw AIError(response, body: data, model: model) }
        guard let reply = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIError.badResponse(L("响应不是 JSON", "Response isn’t JSON"))
        }
        let text: String
        if apiStyle == .messages {
            if reply["stop_reason"] as? String == "refusal" { throw AIError.refused }
            guard let content = reply["content"] as? [[String: Any]] else { throw AIError.badResponse(L("缺少 content", "Missing content")) }
            // 只要正文，跳过 thinking 等其他内容块
            text = content.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
        } else {
            guard let message = (reply["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any] else {
                // 有的服务出错时也回 200
                if let reason = AIError.message(in: data) { throw AIError.badRequest(reason) }
                throw AIError.badResponse(L("缺少 choices", "Missing choices"))
            }
            if let refusal = message["refusal"] as? String, !refusal.isEmpty { throw AIError.refused }
            text = message["content"] as? String ?? ""
        }
        guard !text.isEmpty else { throw ExtractionError.emptyResponse }
        return text
    }

    private func urlRequest(_ request: AICompletionRequest, full: Bool) throws -> URLRequest {
        var body: [String: Any] = ["model": model], headers = ["Content-Type": "application/json"], path = "chat/completions"
        let user = ["role": "user", "content": request.user]
        if apiStyle == .chatCompletions {
            headers["Authorization"] = "Bearer \(apiKey)"
            body["messages"] = [["role": "system", "content": request.system], user]
            if full { body["response_format"] = ["type": "json_object"] }
        } else {
            // 中转给的地址有的带 /v1，有的不带
            path = baseURL.lastPathComponent == "v1" ? "messages" : "v1/messages"
            headers["x-api-key"] = apiKey
            headers["anthropic-version"] = "2023-06-01"
            // 有的中转只认这种写法，两个头里是同一个 Key
            if provider != .anthropic { headers["Authorization"] = "Bearer \(apiKey)" }
            body["max_tokens"] = 16000
            body["system"] = request.system
            body["messages"] = [user]
            // DeepSeek 不支持按 Schema 输出，JSON 格式靠提示词约束
            if full, provider != .deepseek {
                var output: [String: Any] = ["format": ["type": "json_schema", "schema": try JSONSerialization.jsonObject(with: request.responseSchema)]]
                // 提取任务简单，低 effort 响应更快
                if Self.effortModels.contains(where: model.hasPrefix) { output["effort"] = "low" }
                body["output_config"] = output
            }
            if full, Self.fallbackModels.contains(model) {
                body["fallbacks"] = "default"
                headers["anthropic-beta"] = "server-side-fallback-2026-07-01"
            }
        }
        // DeepSeek 默认先思考再回答，提取任务用不上，关掉更快更省。参数是它私有的，不能发给别家；messages 中转可能不认，重试时去掉
        if provider == .deepseek, full || apiStyle == .chatCompletions { body["thinking"] = ["type": "disabled"] }

        var result = URLRequest(url: baseURL.appending(path: path), timeoutInterval: 60)
        result.httpMethod = "POST"
        result.allHTTPHeaderFields = headers
        result.httpBody = try JSONSerialization.data(withJSONObject: body)
        return result
    }
}

enum AIError: NoticeError, Equatable {
    case missingAPIKey, missingModel, invalidBaseURL, offline, timedOut, unauthorized, rateLimited, refused
    case network(String), forbidden(String), badRequest(String), badResponse(String), server(Int, String)
    case modelNotFound(String)
    /// 服务器上没有这个地址，参数是完整地址
    case endpointNotFound(String)
    case textTooLong(Int)

    init(_ error: URLError) {
        self = switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: .offline
        case .timedOut: .timedOut
        default: .network(error.localizedDescription)
        }
    }

    init(_ response: HTTPURLResponse, body: Data, model: String) {
        let status = response.statusCode, message = Self.message(in: body) ?? HTTPURLResponse.localizedString(forStatusCode: status)
        let lowercased = message.lowercased(), mentionsModel = lowercased.contains("model")
        self = switch status {
        case 401: .unauthorized
        case 403: .forbidden(message)
        // 模型不存在时，各家都会在说明里提到 model。别的 404 是地址或协议不对，不能说成模型名写错了
        case 404: mentionsModel ? .modelNotFound(model) : .endpointNotFound(response.url?.absoluteString ?? "")
        case 408: .timedOut
        case 429: .rateLimited
        case 400..<500 where mentionsModel && (message.contains("not") || message.contains("invalid")): .modelNotFound(model)
        case 400..<500 where lowercased.contains("api key") || lowercased.contains("api_key"): .unauthorized
        case 400..<500: .badRequest(message)
        default: .server(status, message)
        }
    }

    /// `{"error": {"message": …}}`、`{"error": "…"}`、`{"message": …}` 都有人用；不是 JSON 就取开头一段
    static func message(in body: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            let text = String(decoding: body, as: UTF8.self).trimmed
            return text.isEmpty ? nil : String(text.prefix(200))
        }
        return (object["error"] as? [String: Any])?["message"] as? String ?? object["error"] as? String ?? object["message"] as? String
    }

    var notice: Notice {
        func notice(_ title: String, _ message: String, _ action: Notice.Action) -> Notice { Notice(title: title, message: message, action: action) }
        return switch self {
        case .missingAPIKey:
            notice(L("还没有填写 API Key", "No API key yet"),
                   L("在设置的「AI 服务」里选择服务商并填写 API Key 后再试。", "Pick a provider and enter your API key in Settings → AI service, then try again."), .openSettings)
        case .missingModel:
            notice(L("还没有填写模型名称", "No model name yet"), L("在设置的「AI 服务」里填写模型名称。", "Enter a model name in Settings → AI service."), .openSettings)
        case .invalidBaseURL:
            notice(L("服务地址无效", "Invalid endpoint"),
                   L("请检查「Base URL」，例如 https://api.example.com/v1。", "Check the Base URL, for example https://api.example.com/v1."), .openSettings)
        case .offline:
            notice(L("网络未连接", "No network connection"),
                   L("连接网络后重试。识别需要把文字发送给 AI 服务。", "Reconnect and try again — recognition sends the text to your AI provider."), .retry)
        case .timedOut:
            notice(L("请求超时", "Request timed out"), L("AI 服务响应太慢，可以稍后重试。", "The AI provider is responding slowly. Try again in a moment."), .retry)
        case .unauthorized:
            notice(L("API Key 无效", "Invalid API key"),
                   L("服务商拒绝了这个 Key，请检查是否填写正确、是否已过期。", "The provider rejected this key. Check that it is correct and hasn’t expired."), .openSettings)
        case .rateLimited:
            notice(L("请求太频繁或额度不足", "Too many requests or out of quota"),
                   L("稍等片刻再试，或检查账户余额。", "Wait a moment and try again, or check your account balance."), .retry)
        case .refused:
            notice(L("AI 拒绝处理这段文字", "The AI declined this text"),
                   L("可以换一段文字，或在设置里换一个模型。", "Try different text, or pick another model in Settings."), .retry)
        case .forbidden(let reason): notice(L("没有访问权限", "Access denied"), reason, .openSettings)
        case .modelNotFound(let model):
            notice(L("找不到模型「\(model)」", "Model “\(model)” not found"),
                   L("请在设置里检查模型名称是否正确，以及当前 Key 是否能使用该模型。", "Double-check the model name in Settings, and whether your key has access to that model."), .openSettings)
        case .endpointNotFound(let url):
            notice(L("找不到这个接口", "Endpoint not found"),
                   L("服务器上没有 \(url)。请在设置里检查「接口协议」和「Base URL」。", "The server has nothing at \(url). Check the API format and Base URL in Settings."), .openSettings)
        case .network(let reason): .failed(L("网络错误：\(reason)", "Network error: \(reason)"))
        case .badRequest(let reason): .failed(L("请求被拒绝：\(reason)", "Request rejected: \(reason)"))
        case .badResponse(let reason): .failed(L("AI 返回了无法理解的响应：\(reason)", "Unreadable AI response: \(reason)"))
        case .server(let status, let reason):
            .failed(L("AI 服务暂时不可用（HTTP \(status)）：\(reason)", "The AI service is temporarily unavailable (HTTP \(status)): \(reason)"))
        case .textTooLong(let limit): .failed(L("文字太长（超过 \(limit) 字）", "Text is too long (over \(limit) characters)"))
        }
    }
}
