import SwiftUI

/// 串起各模块：快捷键 / 菜单栏 → 识别（选中、截图、打字、说话）→ AI 提取 → 用户确认 → 写入日历 → 通知与撤销
@MainActor
final class AppController {
    let settings = SettingsStore()
    let calendar = CalendarStore()
    let hotkeys = HotkeyManager()
    private(set) lazy var agenda = AgendaModel(store: calendar)
    private(set) lazy var qqSync = QQSync(calendar: calendar, settings: settings)
    private let statusItem = StatusItem()

    // 界面用到才建，关掉就放掉
    private var agendaPanel: FloatingPanel?
    private var manualPanel: FloatingPanel?
    private var resultPanel: FloatingPanel?
    private var toastPanel: FloatingPanel?
    private var settingsWindow: NSWindow?
    private var toastTask: Task<Void, Never>?
    private var clickMonitor: Any?

    private let manual = RecognitionModel(source: .manual)
    private var result: RecognitionModel?
    /// ③ 上次识别成功的输入，用来判断输入框里的文字是不是处理过了
    private var recognizedInput = ""
    /// ③ 已经办完的输入：添加过，或者是回答过的问题
    private var finishedInput: String?
    private var recorder: SpeechRecorder?
    private var voiceTask: Task<Void, Never>?
    private var isCapturing = false
    private var isReadingSelection = false
    private var cleanupTask: Task<Void, Never>?
    private var idleTask: Task<Void, Never>?

    /// 说完忘了停时，最多录这么久（提示和 README 里写了 5 分钟）
    private static let longestRecording = Duration.seconds(5 * 60)
    /// 收尾一般不到一秒，过了这么久就是卡住了
    private static let longestFinish = Duration.seconds(10)
    /// 勾错了马上取消的，提前提醒还要留着，所以等一会儿再删
    private static let cleanupDelay = Duration.seconds(10)
    private static let idleDelay = Duration.seconds(60)

    init() {
        statusItem.onClick = { [self] in agendaPanel == nil ? openAgenda() : close(\.agendaPanel) }
        statusItem.onSettings = { [self] in openSettings() }
        hotkeys.onPress = { [self] action in
            switch action {
            case .selection: startSelection()
            case .screenshot: startScreenshot()
            case .manual: manualPanel == nil ? openManual() : closeManual()
            case .voice: toggleVoice()
            }
        }
        hotkeys.shortcuts = settings.shortcuts
        agenda.onComplete = { [self] in complete($0) }
        calendar.onChange = { [self] in
            for model in [manual, result] { model?.calendarTitle = calendarTitle }
            if agendaPanel != nil { refreshAgenda() }
            cleanUpEarlyAlerts()
            qqSync.syncSoon()
        }
        qqSync.onProblem = { [self] in hint(L("QQ 提醒没有在工作", "QQ alerts aren’t working"), $0, action: openSettings) }
        // App 没开着的时候勾掉的
        cleanUpEarlyAlerts()
        qqSync.syncSoon()
        // 先读好，第一次点图标就不用等。还没授权时不读，免得一启动就弹授权
        if CalendarStore.hasAccess(.event), CalendarStore.hasAccess(.todo) { refreshAgenda() }
    }

    private func cleanUpEarlyAlerts() {
        cleanupTask?.cancel()
        cleanupTask = Task {
            try? await Task.sleep(for: Self.cleanupDelay)
            guard !Task.isCancelled else { return }
            calendar.removeFinishedEarlyAlerts()
            cleanupTask = nil
        }
    }

    // MARK: - 面板

    private func makePanel(_ view: some View, onKey: ((FloatingPanel.Key) -> Bool)? = nil) -> FloatingPanel {
        idleTask?.cancel()
        return FloatingPanel(view.modifier(AppStyle(settings: settings)), onKey: onKey)
    }

    private func close(_ panel: ReferenceWritableKeyPath<AppController, FloatingPanel?>) {
        guard let open = self[keyPath: panel] else { return }
        open.close()
        self[keyPath: panel] = nil
        menuBarPanelsChanged()
        replaceSelfWhenIdle()
    }

    /// 居中挂在菜单栏图标下面；图标还没就位时放在屏幕右上角
    private func menuBarPoint(width: CGFloat) -> NSPoint {
        if let icon = statusItem.frame { return NSPoint(x: icon.midX - width / 2, y: icon.minY - 8) }
        let visible = NSScreen.main?.visibleFrame ?? .zero
        return NSPoint(x: visible.maxX - width - 24, y: visible.maxY - 8)
    }

    /// 菜单栏下的面板开着时，图标高亮，点别的地方就收起
    private func menuBarPanelsChanged() {
        statusItem.isHighlighted = manualPanel != nil || agendaPanel != nil
        clickMonitor.map(NSEvent.removeMonitor)
        clickMonitor = !statusItem.isHighlighted ? nil : NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [self] _ in
            MainActor.assumeIsolated {
                // 说话时常要点开别的窗口对照着念，不能收起
                if manualPanel != nil, !manual.isAdding, manual.voice == .off { closeManual() }
                close(\.agendaPanel)
            }
        }
    }

    // MARK: - 日程面板

    func openAgenda() {
        closeManual()
        closeResult()
        agendaPanel = makePanel(AgendaPanel(agenda: agenda, app: self)) { [self] key in
            if key == .escape { close(\.agendaPanel) }
            return key == .escape
        }
        agendaPanel?.show(at: menuBarPoint(width: AgendaPanel.width(agenda)))
        menuBarPanelsChanged()
        refreshAgenda()
    }

    private func refreshAgenda() {
        Task {
            await agenda.refresh()
            // 两栏变成一栏以后，要重新对齐到图标下面
            agendaPanel?.move(to: menuBarPoint(width: AgendaPanel.width(agenda)))
        }
    }

    /// 勾选的待办写成已完成。没写成的变回没勾的样子，并说明原因
    private func complete(_ ids: Set<AgendaEntry.ID>) {
        do {
            try calendar.complete(ids.map(CalendarStore.itemID))
            agenda.todos.removeAll { ids.contains($0.id) }
            guard case .agenda(var answer) = manual.phase else { return }
            answer.entries.removeAll { ids.contains($0.id) }
            manual.phase = .agenda(answer)
        } catch { showFailure(error, for: 8) }
    }

    /// 退出前把刚勾选、还在等的写进去
    func finishBeforeQuit() { agenda.completeChecked() }

    // MARK: - ③ 输入框

    private var trimmedInput: String { manual.inputText.trimmed }

    func openManual() {
        close(\.agendaPanel)
        prepare(manual)
        if manualPanel == nil { manualPanel = makePanel(RecognitionPanel(model: manual, app: self)) { [self] in handle($0, manual) } }
        manualPanel?.show(at: menuBarPoint(width: 420))
        menuBarPanelsChanged()
        manual.askInput(.focus)
    }

    func closeManual() {
        stopVoice()
        // 看过的回答不留到下次打开
        if manualPanel != nil, manual.isAnswer { manual.discard() }
        manual.isEditing = false
        close(\.manualPanel)
    }

    func recognizeInput() {
        if manual.voice != .off { return finishVoice() }
        if !trimmedInput.isEmpty, !manual.isLoading { recognize(manual, text: trimmedInput) }
    }

    func pasteInput() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return }
        manual.inputText = text
        manual.askInput(.focus)
    }

    // MARK: - ③ 说话

    /// 按一次开始说，再按一次结束并识别
    func toggleVoice() {
        switch manual.voice {
        case .off: startVoice()
        case .preparing: stopVoice()
        case .listening: finishVoice()
        case .finishing: break
        }
    }

    private func startVoice() {
        guard !manual.isAdding else { return }
        manual.voice = .preparing
        voiceTask = Task {
            let isAllowed = await Permissions.requestMicrophone()
            guard !Task.isCancelled else { return }
            guard isAllowed else {
                manual.voice = .off
                return permissionHint(
                    L("需要开启「麦克风」权限", "Microphone access is needed"),
                    L("允许后再按一次 \(shortcutText(.voice)) 即可。", "Allow it, then press \(shortcutText(.voice)) again."), .microphone)
            }
            // 已经办完的不带进来，免得又处理一遍；重新打开面板时，识别过的也不带。其余的留着，接着说
            if trimmedInput == finishedInput || (manualPanel == nil && trimmedInput == recognizedInput) { manual.inputText = "" }
            manual.reset()
            openManual()

            let before = manual.inputText.isEmpty ? "" : manual.inputText + "\n"
            do {
                let recorder = try await SpeechRecorder(onText: { [manual] in manual.inputText = before + $0 }, onFailure: { [self] in interruptVoice() })
                guard !Task.isCancelled else { return recorder.cancel() }
                self.recorder = recorder
                manual.voice = .listening
                // 到时间就停，但不拿去识别：忘了停的话，后面录到的不一定是说给 App 听的
                try await Task.sleep(for: Self.longestRecording)
                stopVoice()
                manual.phase = .notice(Notice(title: L("已经听写 5 分钟，先停下了", "Stopped after 5 minutes"), message: L(
                    "文字还没有发给 AI。看一下有没有录到别的内容，再按 ⌘↩ 识别，或按 \(shortcutText(.voice)) 接着说。",
                    "Nothing has been sent to the AI yet. Check the text for anything you didn’t mean to record, then press ⌘↩ to extract or \(shortcutText(.voice)) to keep talking.")))
            } catch {
                guard !Task.isCancelled else { return }
                manual.voice = .off
                manual.phase = .notice(Notice(title: L("无法开始语音输入", "Couldn’t start voice input"), message: error.localizedDescription))
            }
        }
    }

    private func finishVoice() {
        guard manual.voice == .listening, let recorder else { return }
        manual.voice = .finishing
        voiceTask?.cancel() // 不用再计时了
        voiceTask = Task {
            do { try await recorder.finish() } catch {
                if !Task.isCancelled { interruptVoice() }
                return
            }
            guard !Task.isCancelled else { return }
            self.recorder = nil
            manual.voice = .off
            if !trimmedInput.isEmpty { return recognizeInput() }
            manual.phase = .notice(Notice(title: L("没有听到说话", "Nothing was heard"), message: L(
                "请检查「系统设置 → 声音 → 输入」里选的麦克风，再试一次。", "Check the microphone selected in System Settings → Sound → Input, then try again.")))
        }
        Task {
            try? await Task.sleep(for: Self.longestFinish)
            if self.recorder === recorder { interruptVoice() }
        }
    }

    /// 听写断了：麦克风接不上、识别器出错，或者收尾卡住。
    /// 最后几句可能没记下来，所以不直接拿去识别，让用户先看一眼
    private func interruptVoice() {
        guard manual.voice != .off else { return }
        stopVoice()
        manual.phase = .notice(Notice(title: L("听写中断了", "Dictation was interrupted"), message: L(
            "最后几句可能没记下来。看一下输入框里的文字，缺的打字补上，或按 \(shortcutText(.voice)) 接着说。",
            "The last part may be missing. Check the text above and type in what’s missing, or press \(shortcutText(.voice)) to keep talking.")))
    }

    /// 停止听写，不识别；已经写进输入框的文字留着
    private func stopVoice() {
        guard manual.voice != .off else { return }
        voiceTask?.cancel()
        recorder?.cancel()
        recorder = nil
        manual.voice = .off
    }

    // MARK: - ① 选中的文字

    /// 选中了文字就识别，没选中就打开输入框，输入框开着时收起
    func startSelection() {
        guard !isReadingSelection else { return }
        guard manualPanel == nil else { return closeManual() }
        let hadOwnPanel = resultPanel != nil || agendaPanel != nil, mouse = NSEvent.mouseLocation
        close(\.agendaPanel)
        closeResult()
        guard Permissions.isAccessibilityTrusted else {
            // 系统自己会弹授权对话框（只问一次），不再叠一个自己的
            Permissions.promptAccessibility()
            return permissionHint(
                L("需要开启「辅助功能」权限", "Accessibility access is needed"),
                L("允许后再按一次 \(shortcutText(.selection)) 即可。", "Allow it, then press \(shortcutText(.selection)) again."), .accessibility)
        }
        isReadingSelection = true
        Task {
            defer { isReadingSelection = false }
            // 必须在面板出现之前读取，否则焦点已经到了 Daycatch 自己身上
            if hadOwnPanel { try? await Task.sleep(for: .milliseconds(80)) }
            guard let text = await SelectionReader.read() else { return openManual() }
            recognize(showResult(.selection, near: mouse), text: text)
        }
    }

    // MARK: - ② 截图

    func startScreenshot() {
        guard !isCapturing else { return }
        close(\.agendaPanel)
        closeManual()
        closeResult()
        guard Permissions.hasScreenRecordingAccess else {
            Permissions.requestScreenRecording()
            return permissionHint(
                L("需要开启「屏幕录制」权限", "Screen Recording access is needed"),
                L("允许后重新截图；未生效就重启一次 Daycatch。", "Allow it and capture again; restart Daycatch if it doesn’t take effect."), .screenRecording)
        }
        isCapturing = true
        Task {
            defer { isCapturing = false }
            var failure = L("无法启动截图", "Couldn’t start the capture"), model: RecognitionModel?
            do {
                guard let file = try await ScreenCapture.capture() else { return } // 用户按了 esc
                defer { try? FileManager.default.removeItem(at: file) }
                failure = L("文字识别失败", "Text recognition failed")
                let shown = showResult(.screenshot, near: NSEvent.mouseLocation, phase: .loading(L("正在本机识别文字…", "Recognizing text on this Mac…")))
                model = shown
                let text = try await ScreenCapture.text(in: file)
                guard result === shown else { return } // 等的时候关掉了
                if !text.trimmed.isEmpty { return recognize(shown, text: text) }
                shown.phase = .notice(Notice(
                    title: L("截图里没有识别到文字", "No text found in the screenshot"),
                    message: L("换一个区域再试，或者框选得大一些。", "Try another area or select a larger region."), action: .recapture))
            } catch {
                (model ?? showResult(.screenshot, near: NSEvent.mouseLocation)).phase = .notice(Notice(title: failure, message: error.localizedDescription, action: .recapture))
            }
        }
    }

    /// 出现在鼠标右下方，右边放不下就换到左边
    @discardableResult
    private func showResult(_ source: RecognitionModel.Source, near mouse: NSPoint, phase: RecognitionModel.Phase = .idle) -> RecognitionModel {
        closeResult()
        let model = RecognitionModel(source: source)
        model.phase = phase
        prepare(model)
        result = model
        resultPanel = makePanel(RecognitionPanel(model: model, app: self)) { [self] in handle($0, model) }
        let edge = NSScreen.screens.first { $0.frame.contains(mouse) }?.visibleFrame.maxX ?? .infinity
        resultPanel?.show(at: NSPoint(x: mouse.x + 16 + 480 > edge - 8 ? mouse.x - 16 - 480 : mouse.x + 16, y: mouse.y - 16))
        return model
    }

    private func closeResult() {
        result?.task?.cancel()
        result = nil
        close(\.resultPanel)
    }

    // MARK: - 识别

    private var calendarTitle: String { calendar.target(.event, id: settings[target: .event])?.title ?? L("日历", "Calendar") }

    private func prepare(_ model: RecognitionModel) {
        (model.alarmDefaults, model.now, model.calendarTitle) = (settings.alarmDefaults, Date(), calendarTitle)
    }

    private func recognize(_ model: RecognitionModel, text: String) {
        model.task?.cancel()
        (model.sourceText, model.addError, model.isEditing) = (text, nil, false)
        model.phase = .loading(L("AI 正在提取日程和待办…", "Extracting events and todos with AI…"))
        model.task = Task {
            do {
                let isManual = model === manual
                let result = try await ExtractionService(provider: settings.aiClient(), answersQuestions: isManual).extract(text: text)
                var answer: AgendaAnswer?
                if result.items.isEmpty, let query = result.query { answer = try await agenda.answer(query) }
                guard !Task.isCancelled else { return }
                model.apply(result, agenda: answer)
                guard isManual else { return }
                recognizedInput = text
                if model.isAnswer { finishedInput = text }
                // 回答完了，接着打字就是下一个问题；有结果时 ↩ 用来添加
                model.askInput(model.isAnswer ? .selectAll : .blur)
            } catch {
                if !Task.isCancelled { model.phase = .notice(Notice(error)) }
            }
        }
    }

    /// 设置里的「测试」：用一段固定的文字走一遍
    func testConnection() async throws -> String {
        let text = L("明天下午 3 点在 2 楼会议室开周会", "Team sync tomorrow at 3pm in the 2nd floor meeting room")
        let count = try await ExtractionService(provider: settings.aiClient()).extract(text: text).items.count
        return L("连接正常，识别到 \(count) 项", "Connected — extracted \(plural(count, "item"))")
    }

    // MARK: - 添加和撤销

    func add(_ model: RecognitionModel) {
        guard model.canAdd else { return }
        (model.isAdding, model.addError, model.isEditing) = (true, nil, false)
        let options = WriteOptions(
            eventCalendarID: settings[target: .event], reminderListID: settings[target: .todo], alarmDefaults: model.alarmDefaults,
            sourceText: settings.attachSourceToNotes ? model.sourceText : nil, previewedAt: model.now)
        Task {
            do {
                let receipt = try await calendar.write(model.checkedItems, options: options)
                close(model)
                if model === manual {
                    model.reset()
                    finishedInput = recognizedInput
                    if settings.discardSourceAfterAdd { model.inputText = "" }
                }
                show(Toast(
                    title: L("已添加 \(receipt.count) 项", "Added \(plural(receipt.count, "item"))"), detail: receipt.summary, dot: .event,
                    button: (L("撤销", "Undo"), { [self] in undo(receipt) })), for: 8)
            } catch {
                // 列表里的提醒按现在重新算，再点一次写入的就是它们
                (model.isAdding, model.now, model.addError) = (false, Date(), Notice(error))
            }
        }
    }

    private func undo(_ receipt: WriteReceipt) {
        do {
            try calendar.undo(receipt)
            finishedInput = nil
            show(Toast(title: L("已撤销", "Undone"), detail: L("刚写入的事项已删除", "The items just added were deleted"), dot: .todo), for: 2.5)
        } catch { showFailure(error, for: 2.5) }
    }

    // MARK: - 通知

    private func show(_ toast: Toast, for seconds: Double) {
        toastTask?.cancel()
        toastPanel?.close()
        let panel = makePanel(toast), visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        toastPanel = panel
        panel.show(at: NSPoint(x: visible.maxX - 340 - 24, y: visible.minY + 24 + 64))
        toastTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            // 鼠标停在上面时不消失
            while !Task.isCancelled, panel.frame.contains(NSEvent.mouseLocation) { try? await Task.sleep(for: .milliseconds(500)) }
            if !Task.isCancelled { close(\.toastPanel) }
        }
    }

    private func showFailure(_ error: any Error, for seconds: Double) {
        show(Toast(title: L("操作失败", "Something went wrong"), detail: error.localizedDescription), for: seconds)
    }

    private func permissionHint(_ title: String, _ detail: String, _ pane: Permissions.Pane) {
        hint(title, detail) { Permissions.openSystemSettings(pane) }
    }

    /// 只在角落说明，不抢焦点，也不需要用户在这里做决定
    private func hint(_ title: String, _ detail: String, action: @escaping () -> Void) {
        show(Toast(title: title, detail: detail, dot: .todo, button: (L("去设置", "Open Settings"), { [self] in
            toastTask?.cancel()
            close(\.toastPanel)
            action()
        })), for: 10)
    }

    // MARK: - 键盘和按钮

    func close(_ model: RecognitionModel) { model === manual ? closeManual() : closeResult() }

    /// 结束编辑时让焦点离开文本框，↩ 才能用来添加
    func toggleEditing(_ model: RecognitionModel) {
        model.isEditing.toggle()
        if !model.isEditing { (model === manual ? manualPanel : resultPanel)?.makeFirstResponder(nil) }
    }

    func perform(_ action: Notice.Action, _ model: RecognitionModel) {
        switch action {
        case .retry: model === manual ? recognizeInput() : recognize(model, text: model.sourceText)
        case .recapture: startScreenshot()
        case .openSettings:
            close(model)
            openSettings()
        case .calendarPrivacy: Permissions.openSystemSettings(.calendars)
        case .remindersPrivacy: Permissions.openSystemSettings(.reminders)
        }
    }

    private func handle(_ key: FloatingPanel.Key, _ model: RecognitionModel) -> Bool {
        switch key {
        case .escape where model.voice != .off: stopVoice()
        case .escape: model.isEditing ? toggleEditing(model) : close(model)
        case .commandEnter where model === manual: recognizeInput()
        case .enter where !model.canAdd: return false
        case .enter, .commandEnter: add(model)
        case .commandE where model.phase == .results: toggleEditing(model)
        // 放弃这次识别（听写、结果、回答或正在进行的请求），回到输入框
        case .commandPeriod where model === manual && !model.isAdding && (model.voice != .off || model.phase == .results || model.isAnswer || model.isLoading):
            stopVoice()
            model.discard()
        default: return false
        }
        return true
    }

    // MARK: - 设置

    func openSettings() {
        close(\.agendaPanel)
        if settingsWindow == nil {
            idleTask?.cancel()
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 560), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(app: self).modifier(AppStyle(settings: settings)))
            window.appearance = NSAppearance(named: .aqua)
            window.center()
            window.setFrameAutosaveName("DaycatchSettings")
            settingsWindow = window
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [self] _ in
                MainActor.assumeIsolated {
                    hotkeys.onRecord = nil
                    settingsWindow = nil
                    replaceSelfWhenIdle()
                }
            }
            languageChanged()
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// 面板和设置里的文字自己会换，这些要另外换
    func languageChanged() {
        settingsWindow?.title = L("Daycatch 设置", "Daycatch Settings")
        statusItem.updateText()
        qqSync.syncSoon()
    }

    func shortcutText(_ action: HotkeyAction) -> String { settings[shortcut: action]?.compactDisplay ?? L("快捷键", "Shortcut") }

    // MARK: - 闲置时换一个新的自己

    /// 开过界面以后，SwiftUI 占的内存（二十多 MB）要到退出才还。放着不用一会儿，就换成一个刚启动的自己。
    /// 还有事没做完时不换，过一会儿再看
    private func replaceSelfWhenIdle() {
        idleTask?.cancel()
        idleTask = Task {
            repeat { try? await Task.sleep(for: Self.idleDelay) } while !Task.isCancelled && !isIdle
            guard !Task.isCancelled else { return }
            hotkeys.isSuspended = true // 两个同时在的一瞬间，只让新的响应
            let options = NSWorkspace.OpenConfiguration()
            options.createsNewApplicationInstance = true
            options.activates = false
            options.addsToRecentItems = false
            if (try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: options)) != nil { exit(0) }
            hotkeys.isSuspended = false
        }
    }

    private var isIdle: Bool {
        // QQ 有问题时也不换：新的不知道已经提醒过，会反复提醒
        if case .problem = qqSync.status { return false }
        let isClosed = [agendaPanel, manualPanel, resultPanel, toastPanel, settingsWindow].allSatisfy { $0 == nil }
        let isDone = manual.phase == .idle && manual.voice == .off && ["", finishedInput].contains(trimmedInput)
        return isClosed && isDone && !isCapturing && !isReadingSelection && !agenda.isRefreshing && agenda.checked.isEmpty && cleanupTask == nil && !qqSync.isSyncing && !qqSync.isTesting
    }
}
