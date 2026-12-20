import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let app: AppController
    @State private var page = 0

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 2) {
                tab(0, L("通用", "General"), "gearshape")
                tab(1, L("AI 服务", "AI service"), "sparkles")
                tab(2, L("默认写入", "Default destinations"), "calendar")
                tab(3, L("QQ 提醒", "QQ alerts"), "message")
                tab(4, L("隐私", "Privacy"), "hand.raised")
                Spacer()
            }
            .padding(12)
            .frame(width: 210)
            Divider()
            Group {
                switch page {
                case 0: GeneralSettings(app: app, settings: app.settings)
                case 1: AISettings(app: app, settings: app.settings)
                case 2: TargetSettings(app: app, settings: app.settings)
                case 3: QQSettings(sync: app.qqSync, settings: app.settings)
                default: PrivacySettings(settings: app.settings)
                }
            }
            .formStyle(.grouped)
        }
        .frame(minWidth: 680, minHeight: 480)
    }

    private func tab(_ index: Int, _ title: String, _ icon: String) -> some View {
        Button { page = index } label: {
            HStack {
                Image(systemName: icon).frame(width: 20).foregroundStyle(.tint)
                Text(title)
                Spacer()
            }
            .padding(8)
            .background(.black.opacity(page == index ? 0.07 : 0), in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(page == index ? .isSelected : [])
    }
}

private struct GeneralSettings: View {
    let app: AppController
    @Bindable var settings: SettingsStore
    @State private var launch = SMAppService.mainApp.status
    @State private var launchError: String?
    @State private var isTrusted = Permissions.isAccessibilityTrusted
    /// 正在录哪个快捷键，以及没录成的原因
    @State private var recording: HotkeyAction?
    @State private var recordingError: String?

    var body: some View {
        Form {
            Section {
                Toggle(L("登录时启动", "Launch at login"), isOn: Binding(get: { launch == .enabled }, set: { setLaunch($0) }))
                if launch == .requiresApproval {
                    LabeledContent(L("在系统设置里被关掉了，要到「登录项」里重新打开。", "Turned off in System Settings. Turn it back on under Login Items.")) {
                        Button(L("打开系统设置", "Open System Settings")) { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let launchError { Text(launchError).foregroundStyle(.failure) }
                Picker(L("语言", "Language"), selection: $settings.language) {
                    Text(L("跟随系统", "System")).tag(AppLanguage.system)
                    Text("简体中文").tag(AppLanguage.chinese)
                    Text("English").tag(AppLanguage.english)
                }
                .onChange(of: settings.language) { app.languageChanged() }
                LabeledContent(L("点缀色", "Accent color")) {
                    ForEach(Theme.accents, id: \.self) { hex in
                        Button { settings.accentHex = hex } label: {
                            Image(systemName: settings.accentHex == hex ? "checkmark.circle.fill" : "circle.fill").font(.system(size: 18)).foregroundStyle(Theme.accent(hex))
                        }
                        .buttonStyle(.plain).accessibilityLabel(hex)
                    }
                }
            }
            Section {
                ForEach(HotkeyAction.allCases, id: \.self) { action in
                    LabeledContent(action.title) {
                        Button(recording == action ? L("按下新的快捷键…", "Press a new shortcut…") : settings[shortcut: action]?.spacedDisplay ?? L("未设置", "Not set")) {
                            recordingError = nil
                            recording = recording == action ? nil : action
                        }
                    }
                }
                if let recordingError { Text(recordingError).foregroundStyle(.warning) }
                LabeledContent(L("辅助功能权限", "Accessibility access")) {
                    if isTrusted { Text(L("已开启", "On")) } else {
                        Button(L("去开启", "Turn on")) {
                            Permissions.promptAccessibility()
                            Permissions.openSystemSettings(.accessibility)
                        }
                    }
                }
            } header: { Text(L("快捷键", "Shortcuts")) } footer: {
                Text(L(
                    "选中识别需开启“辅助功能”权限，读取失败时自动改用 ⌘C。如果开关已打开仍提示无权限，在列表里用「−」移除 Daycatch 后重新添加。",
                    "Selection capture needs Accessibility access; Daycatch falls back to ⌘C when reading fails. If the switch is already on but you still see a permission warning, remove Daycatch with “−” and add it again."))
            }
        }
        .onChange(of: recording) { app.hotkeys.onRecord = recording.map { action in { record($0, for: action) } } }
        .onDisappear { app.hotkeys.onRecord = nil } // 录到一半换到别的页
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            (isTrusted, launch) = (Permissions.isAccessibilityTrusted, SMAppService.mainApp.status)
        }
    }

    private func setLaunch(_ isOn: Bool) {
        do {
            launchError = nil
            try isOn ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        } catch { launchError = L("设置失败：\(error.localizedDescription)", "Couldn’t update: \(error.localizedDescription)") }
        launch = SMAppService.mainApp.status
    }

    /// esc 取消，⌫ 清除
    private func record(_ event: NSEvent, for action: HotkeyAction) {
        let shortcut = Shortcut(keyCode: event.keyCode, flags: event.modifierFlags), isPlain = shortcut.modifiers.isEmpty
        if isPlain, event.keyCode == 53 { return recording = nil }
        let isClearing = isPlain && [51, 117].contains(event.keyCode)
        guard isClearing || shortcut.isValidGlobalShortcut else { return recordingError = L("需要包含 ⌃ ⌥ 或 ⌘", "Include ⌃, ⌥, or ⌘") }
        recording = nil
        if !isClearing, let other = HotkeyAction.allCases.first(where: { $0 != action && settings[shortcut: $0] == shortcut }) {
            return recordingError = L(
                "\(shortcut.spacedDisplay) 已用于「\(other.title)」，请换一个组合。", "\(shortcut.spacedDisplay) is already used for “\(other.title)”. Choose another combination.")
        }
        recordingError = nil
        settings[shortcut: action] = isClearing ? nil : shortcut
        app.hotkeys.shortcuts = settings.shortcuts
    }
}

private struct AISettings: View {
    let app: AppController
    @Bindable var settings: SettingsStore
    @State private var apiKey = ""
    @State private var showsKey = false
    @State private var isTesting = false
    @State private var outcome: (isSuccess: Bool, text: String)?

    var body: some View {
        let provider = settings.provider, style = settings.apiStyle
        Form {
            Section {
                Picker(L("服务商", "Provider"), selection: $settings.provider) { ForEach(ProviderKind.allCases, id: \.self) { Text($0.displayName) } }
                HStack {
                    let prompt = Text(L("粘贴 API Key", "Paste API key"))
                    if showsKey { TextField("API Key", text: $apiKey, prompt: prompt) } else { SecureField("API Key", text: $apiKey, prompt: prompt) }
                    IconButton(icon: showsKey ? "eye.slash" : "eye", label: showsKey ? L("隐藏 API Key", "Hide API key") : L("显示 API Key", "Show API key")) { showsKey.toggle() }
                }
                TextField(L("模型", "Model"), text: $settings.model, prompt: Text(provider.defaultModel.isEmpty ? L("模型名称", "Model name") : provider.defaultModel))
                if provider.hasAPIStyleChoice {
                    Picker(L("接口协议", "API format"), selection: $settings.apiStyle) {
                        Text(L("OpenAI 兼容", "OpenAI-compatible")).tag(APIStyle.chatCompletions)
                        Text("Anthropic Messages").tag(APIStyle.messages)
                    }
                }
                if provider != .anthropic {
                    let official = provider.defaultBaseURL(for: style), example = style == .messages ? "https://example.com" : "https://example.com/v1"
                    TextField("Base URL", text: $settings.baseURL, prompt: Text(verbatim: official.isEmpty ? example : official))
                }
                LabeledContent {
                    Button(L("测试", "Test"), action: test).disabled(isTesting)
                } label: {
                    if isTesting { Text(L("测试中…", "Testing…")) } else if let outcome { StatusText(text: outcome.text, isGood: outcome.isSuccess) }
                }
            } footer: { Text(L("API Key 只保存在这台 Mac 上，仅你的账户可读。", "Your API key is stored only on this Mac and is readable only by your account.")) }
        }
        .onChange(of: provider, initial: true) { (apiKey, showsKey) = (CredentialStore.shared.apiKey(for: provider), false) }
        .onChange(of: apiKey) { CredentialStore.shared.setAPIKey(apiKey, for: settings.provider) }
        .onChange(of: [provider.rawValue, apiKey, settings.model, style.rawValue, settings.baseURL]) { outcome = nil }
    }

    private func test() {
        isTesting = true
        Task {
            do {
                outcome = (true, try await app.testConnection())
            } catch {
                let notice = Notice(error)
                outcome = (false, notice.title + L("：", ": ") + notice.message)
            }
            isTesting = false
        }
    }
}

private struct TargetSettings: View {
    let app: AppController
    @Bindable var settings: SettingsStore
    /// 授权以后加一，列表才会重新读
    @State private var revision = 0

    var body: some View {
        Form {
            Section {
                target(.event, L("日程 → 日历", "Events → Calendar"))
                target(.todo, L("待办 → 提醒事项", "Todos → Reminders"))
            }
            .id(revision)
            Section {
                ForEach(ItemCategory.allCases + [nil], id: \.self) { category in
                    Picker(Self.title(category), selection: Binding(get: { settings[lead: category] ?? -1 }, set: { settings[lead: category] = $0 < 0 ? nil : $0 })) {
                        ForEach(AlarmDefaults.options, id: \.self) { Text($0 == 0 && category == .deadline ? L("到点", "At due time") : DateText.lead($0)) }
                        if category == nil { Text(L("不提醒", "None")).tag(-1) }
                    }
                }
            } footer: {
                Text(L(
                    "每件事提醒两次：先按上面的时间提前一次，到点再一次；吃药这类到点才做的待办只响一次。你说了提前多久就以你说的为准，来不及时自动缩短。没写几点的事项在当天 9:00 提醒，日程和截止任务前一天 9:00 也先提醒一次。待办的提前提醒由日历里一条同名日程负责。",
                    "Each item alerts twice: once ahead of time as set above, and once when it’s due. Todos you just do at a set time, like taking medicine, alert once. A lead time you state yourself always wins, and it shrinks when there isn’t enough time left. Items without a time alert at 9:00 that day; events and deadlines also alert at 9:00 the day before. A todo’s early alert comes from an event with the same name in Calendar."))
            }
        }
    }

    private static func title(_ category: ItemCategory?) -> String {
        switch category {
        case .meeting: L("会议提醒", "Meeting alert")
        case .outing: L("外出提醒", "Outing alert")
        case .flight: L("飞机提醒", "Flight alert")
        case .deadline: L("截止任务提醒", "Deadline alert")
        case nil: L("其他日程提醒", "Other event alert")
        }
    }

    @ViewBuilder private func target(_ kind: ItemKind, _ title: String) -> some View {
        if CalendarStore.hasAccess(kind) {
            let lists = app.calendar.lists(kind)
            // 不止一个账号，或者有同名的（比如两个都叫「个人」），要标出账号才分得清
            let needsAccount = Set(lists.map(\.source?.title)).count > 1 || Set(lists.map(\.title)).count < lists.count
            Picker(title, selection: Binding(get: { app.calendar.target(kind, id: settings[target: kind])?.calendarIdentifier }, set: { settings[target: kind] = $0 })) {
                ForEach(lists, id: \.calendarIdentifier) { list in
                    Text(list.title + (needsAccount ? " — \(list.source?.title ?? "")" : "")).tag(String?.some(list.calendarIdentifier))
                }
            }
        } else {
            LabeledContent(title) {
                Button(L("授权访问", "Grant access")) {
                    Task {
                        if await !app.calendar.requestAccess(kind) { Permissions.openSystemSettings(kind == .event ? .calendars : .reminders) }
                        revision += 1
                    }
                }
            }
        }
    }
}

private struct QQSettings: View {
    var sync: QQSync
    @Bindable var settings: SettingsStore

    var body: some View {
        Form {
            Section {
                TextField(L("服务器", "Server"), text: $settings.qqServer, prompt: Text(L("主机:文件夹", "host:folder"))).onSubmit { Task { await sync.sync(force: true) } }
                // 清空了但服务器上那份还没清掉时，也要写明
                if !settings.qqServer.isEmpty || sync.status != .off {
                    LabeledContent {
                        if !settings.qqServer.isEmpty { Button(L("测试", "Test")) { Task { await sync.sendTest() } }.disabled(sync.isTesting) }
                    } label: {
                        switch sync.status {
                        case _ where sync.isTesting: Text(L("测试中…", "Testing…"))
                        case .off: EmptyView()
                        case .ready(let count):
                            StatusText(text: L("接下来 30 天有 \(count) 条提醒会发到 QQ。", "\(plural(count, "alert")) will go to QQ in the next 30 days."), isGood: true)
                        case .problem(let problem): StatusText(text: problem, isGood: false)
                        }
                    }
                }
            } footer: {
                Text(L(
                    "填好后，接下来 30 天的提醒会同步到你自己的服务器，到点由那里的 AstrBot 机器人发到你的 QQ，Mac 睡着时也会发。同步过去的只有标题和时间。怎么装见 README；清空后按回车就不再发。",
                    "Alerts for the next 30 days are synced to your own server, and the AstrBot bot there sends them to your QQ on time, even while this Mac sleeps. Only titles and times are synced. See the README for setup. To stop, clear the field and press Return."))
            }
        }
    }
}

private struct PrivacySettings: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        Form {
            Section {
                LabeledContent(L("截图和语音只在本机识别", "Screenshots and speech are recognized on this Mac"), value: L("始终开启", "Always on"))
                Toggle(L("在日程备注里附上原文", "Attach source text to notes"), isOn: $settings.attachSourceToNotes)
                Toggle(L("添加后不保留原文", "Discard source text after adding"), isOn: $settings.discardSourceAfterAdd)
            } footer: {
                Text(L(
                    "只有识别出的文字会发送给你选择的 AI 服务商；截图和声音不会离开这台 Mac，截图识别后立即删除，声音不保存。",
                    "Only the recognized text is sent to your AI provider. Screenshots and audio never leave this Mac: screenshots are deleted right after recognition, and audio is never saved."))
            }
            let info = Bundle.main.infoDictionary ?? [:]
            LabeledContent(L("版本", "Version"), value: "\(info["CFBundleShortVersionString"] ?? "—") (\(info["CFBundleVersion"] ?? "—"))")
        }
    }
}

/// 绿点 = 正常，红点 = 有问题
private struct StatusText: View {
    var text: String
    var isGood: Bool

    var body: some View {
        HStack {
            Image(systemName: "circle.fill").font(.system(size: 7)).foregroundStyle(isGood ? .green : .failure)
            Text(text).foregroundStyle(isGood ? .soft : .failure)
        }
    }
}
