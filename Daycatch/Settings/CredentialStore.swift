import Foundation

/// API Key 存在 `~/Library/Application Support/com.subaru486desuwa.daycatch/credentials.json`，只有当前用户能读写。
/// 不用钥匙串：App 是 ad-hoc 签名，每次重新编译签名都会变，钥匙串会反复弹窗要求授权
struct CredentialStore: Sendable {
    static let shared = CredentialStore(directory: .applicationSupportDirectory.appending(path: "com.subaru486desuwa.daycatch", directoryHint: .isDirectory))

    let directory: URL
    var fileURL: URL { directory.appending(path: "credentials.json") }

    private var keys: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: fileURL))) ?? [:]
    }

    func apiKey(for provider: ProviderKind) -> String { keys[provider.rawValue] ?? "" }

    @discardableResult
    func setAPIKey(_ key: String, for provider: ProviderKind) -> Bool {
        var keys = keys
        let trimmed = key.trimmed, manager = FileManager.default
        keys[provider.rawValue] = trimmed.isEmpty ? nil : trimmed
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            // 先收紧文件夹，别的用户进不来，里面的文件就没有能被读到的一瞬间
            try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            return manager.createFile(atPath: fileURL.path, contents: try JSONEncoder().encode(keys), attributes: [.posixPermissions: 0o600])
        } catch { return false }
    }
}
