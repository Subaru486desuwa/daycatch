import SwiftUI

/// 所有非敏感设置，存 UserDefaults。API Key 不在这里，见 `CredentialStore`
@MainActor
@Observable
final class SettingsStore {
    private let defaults: UserDefaults
    /// 改过几次。读写都经过它，界面才知道要刷新
    private var revision = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        Localization.language = language
    }

    private subscript<Value>(key: String) -> Value? {
        get {
            _ = revision
            return defaults.object(forKey: key) as? Value
        }
        set {
            defaults.set(newValue, forKey: key)
            revision += 1
        }
    }

    // MARK: - AI 服务

    var provider: ProviderKind {
        get { self["ai.provider"].flatMap(ProviderKind.init) ?? .deepseek }
        set { self["ai.provider"] = newValue.rawValue }
    }

    /// 每家服务商各记一份
    private subscript(perProvider key: String) -> String? {
        get { (self[key] as [String: String]?)?[provider.rawValue] }
        set { self[key] = ((self[key] as [String: String]?) ?? [:]).merging([provider.rawValue: newValue ?? ""]) { $1 } }
    }

    var model: String {
        get { self[perProvider: "ai.models"] ?? provider.defaultModel }
        set { self[perProvider: "ai.models"] = newValue }
    }

    var baseURL: String {
        get { self[perProvider: "ai.baseURLs"] ?? provider.defaultBaseURL(for: apiStyle) }
        set { self[perProvider: "ai.baseURLs"] = newValue }
    }

    var apiStyle: APIStyle {
        get { self[perProvider: "ai.apiStyles"].flatMap(APIStyle.init) ?? provider.defaultAPIStyle }
        set { self[perProvider: "ai.apiStyles"] = newValue.rawValue }
    }

    func aiClient() throws -> AIClient {
        try AIClient(provider: provider, apiKey: CredentialStore.shared.apiKey(for: provider), model: model, baseURL: baseURL, apiStyle: apiStyle)
    }

    // MARK: - 默认写入

    /// 写到哪个日历 / 提醒事项列表；nil = 自动选
    subscript(target kind: ItemKind) -> String? {
        get { self[kind == .event ? "write.eventCalendarID" : "write.reminderListID"] }
        set { self[kind == .event ? "write.eventCalendarID" : "write.reminderListID"] = newValue }
    }

    var alarmDefaults: AlarmDefaults {
        let leads: [String: Int] = self["write.leadMinutes"] ?? [:]
        return AlarmDefaults(
            leadMinutes: Dictionary(uniqueKeysWithValues: leads.compactMap { name, minutes in ItemCategory(rawValue: name).map { ($0, minutes) } }),
            otherEventMinutes: self[lead: nil])
    }

    /// 这类事项提前多久提醒，只存改过的。没有类型的日程（nil）可以不提醒，存成负数
    subscript(lead category: ItemCategory?) -> Int? {
        get {
            guard let category else { return [self["write.defaultAlarmMinutes"] ?? 15].first { $0 >= 0 } }
            return alarmDefaults.lead(for: category)
        }
        set {
            guard let category else { return self["write.defaultAlarmMinutes"] = newValue ?? -1 }
            self["write.leadMinutes"] = (self["write.leadMinutes"] ?? [:]).merging([category.rawValue: newValue ?? 0]) { $1 }
        }
    }

    /// 把提醒同步到哪台服务器再发到 QQ，「主机:文件夹」；空 = 不发
    var qqServer: String {
        get { self["qq.server"] ?? "" }
        set { self["qq.server"] = newValue }
    }

    // MARK: - 通用

    var language: AppLanguage {
        get { self["general.language"].flatMap(AppLanguage.init) ?? .system }
        set {
            Localization.language = newValue
            self["general.language"] = newValue.rawValue
        }
    }

    var accentHex: String {
        get { self["general.accent"] ?? Theme.accents[0] }
        set { self["general.accent"] = newValue }
    }

    /// nil = 用户清除了这个快捷键，存成空数据
    subscript(shortcut action: HotkeyAction) -> Shortcut? {
        get {
            guard let data = (self["general.shortcuts"] as [String: Data]?)?[action.rawValue] else { return action.defaultShortcut }
            return try? JSONDecoder().decode(Shortcut.self, from: data)
        }
        set {
            let data = newValue.flatMap { try? JSONEncoder().encode($0) } ?? Data()
            self["general.shortcuts"] = (self["general.shortcuts"] ?? [:]).merging([action.rawValue: data]) { $1 }
        }
    }

    var shortcuts: [HotkeyAction: Shortcut] {
        Dictionary(uniqueKeysWithValues: HotkeyAction.allCases.compactMap { action in self[shortcut: action].map { (action, $0) } })
    }

    /// 第一次启动时自动登记过开机启动了。只做一次，用户之后关掉就不再打开
    var hasSetLaunchAtLogin: Bool {
        get { self["general.hasSetLaunchAtLogin"] ?? false }
        set { self["general.hasSetLaunchAtLogin"] = newValue }
    }

    // MARK: - 隐私

    var attachSourceToNotes: Bool {
        get { self["privacy.attachSourceToNotes"] ?? false }
        set { self["privacy.attachSourceToNotes"] = newValue }
    }

    var discardSourceAfterAdd: Bool {
        get { self["privacy.discardSourceAfterAdd"] ?? false }
        set { self["privacy.discardSourceAfterAdd"] = newValue }
    }
}
