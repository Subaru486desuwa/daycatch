import SwiftUI

/// 识别面板。选中和截图的在鼠标旁边，直接列出结果；手动的在菜单栏下：打字或说话 → ⌘↩ 识别 → 勾选 → 添加，是提问就显示回答
struct RecognitionPanel: View {
    @Bindable var model: RecognitionModel
    let app: AppController

    private var isManual: Bool { model.source == .manual }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.system(size: isManual ? 13 : 20, weight: .semibold))
                Spacer()
                if isManual { IconButton(icon: "slider.horizontal.3", label: L("设置", "Settings")) { perform(.openSettings) } }
                else { IconButton(icon: "xmark", label: L("关闭", "Close")) { app.close(model) } }
            }
            .padding(.init(top: 16, leading: 22, bottom: isManual ? 8 : 14, trailing: 16))
            if isManual { input }
            content
            if !isManual, model.phase != .results, !model.isLoading, !model.sourceText.isEmpty { source.padding(.init(top: 0, leading: 22, bottom: 20, trailing: 22)) }
        }
        .frame(width: isManual ? 420 : 480)
    }

    private var title: String {
        switch model.phase {
        case _ where isManual: L("识别", "Recognize")
        case .loading: L("正在识别…", "Recognizing…")
        case .results: L("识别到 \(model.rows.count) 项", "Found \(plural(model.rows.count, "item"))")
        default: model.source == .screenshot ? L("截图识别", "Screenshot") : L("选中识别", "Selection")
        }
    }

    // MARK: - 输入

    private var input: some View {
        VStack(alignment: .leading, spacing: 12) {
            let shortcut = app.shortcutText(.voice)
            InputTextView(model: model, placeholder: model.voice == .off
                ? L("粘贴或输入你的安排，也可以直接提问", "Paste or type your plans, or ask a question")
                : L("说出你的安排或问题，说完再按一次 \(shortcut)", "Say your plans or ask a question, then press \(shortcut) again"))
                .frame(height: 84)
                .accessibilityLabel(L("输入安排或问题", "Plans or a question"))
            HStack(spacing: 14) {
                if model.voice != .off {
                    if model.voice == .listening { KindDot(kind: .event) } else { ProgressView().controlSize(.mini) }
                    Text(model.voice == .listening ? L("正在听…", "Listening…") : model.voice == .preparing ? L("正在准备…", "Getting ready…") : L("识别中…", "Recognizing…"))
                    Spacer()
                    Button(L("⌘↩ 说完了", "⌘↩ Done")) { app.toggleVoice() }.disabled(model.voice != .listening)
                } else {
                    Button(L("语音", "Voice")) { app.toggleVoice() }.help(L("说出你的安排或问题（\(shortcut)）", "Say your plans or ask a question (\(shortcut))"))
                    Button(L("粘贴", "Paste")) { app.pasteInput() }
                    Button(L("截图", "Screenshot")) { app.startScreenshot() }
                    Spacer()
                    if model.isLoading {
                        ProgressView().controlSize(.mini)
                        Text(L("识别中…", "Recognizing…"))
                        Button(L("取消", "Cancel")) { model.discard() }.help(L("中断这次识别，清空输入重新开始（⌘.）", "Stop this recognition and start over (⌘.)"))
                    } else {
                        Button(L("⌘↩ 识别", "⌘↩ Recognize")) { app.recognizeInput() }.disabled(model.inputText.trimmed.isEmpty)
                    }
                }
            }
            .font(.system(size: 12)).foregroundStyle(.muted).buttonStyle(PanelButtonStyle())
        }
        .padding(.init(top: 10, leading: 22, bottom: 16, trailing: 22))
    }

    // MARK: - 结果

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .idle: EmptyView()
        case .loading(let message):
            if !isManual {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text(message).foregroundStyle(.soft)
                    }
                    if !model.sourceText.isEmpty { Text(model.sourceText).font(.system(size: 12)).foregroundStyle(.muted).lineLimit(3) }
                }
                .padding(.horizontal, 22).padding(.bottom, 24)
            }
        case .results: results
        case .agenda(let answer):
            Divider()
            NoticeView(notice: Self.summary(answer))
            if !answer.entries.isEmpty {
                Divider()
                FittingScroll(maxHeight: 330) { AgendaRows(entries: answer.entries, agenda: app.agenda) }
            }
        case .answer(let text):
            Divider()
            FittingScroll(maxHeight: 330) {
                Text(text).font(.system(size: 14)).lineSpacing(6).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.vertical, 18)
            }
        case .empty:
            if isManual { Divider() }
            NoticeView(notice: Notice(title: L("没有识别到日程或待办", "No events or todos found"), message: isManual
                ? L("可以补充时间、地点等信息后再识别一次。", "Add a time, place, or other details and try again.")
                : L("AI 没有在这段文字里找到时间安排。", "The AI didn’t find any schedule in this text."), action: isManual ? nil : .retry), perform: perform)
        case .notice(let notice):
            if isManual { Divider() }
            NoticeView(notice: notice, perform: perform)
        }
    }

    @ViewBuilder private var results: some View {
        if model.source == .selection, let summary = model.summary {
            Text(summary).foregroundStyle(.soft).lineSpacing(5).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 22).padding(.bottom, 16)
        }
        Divider()
        FittingScroll(maxHeight: isManual ? 330 : 440) {
            ForEach($model.rows) { $row in
                ItemRow(row: $row, model: model)
                Divider()
            }
        }
        if let error = model.addError { NoticeView(notice: error, isError: true, perform: perform) }
        VStack(alignment: .leading, spacing: 12) {
            Button { app.add(model) } label: {
                let count = model.checkedItems.count
                let title = model.isAdding ? L("正在添加…", "Adding…") : count == 0 ? L("未选择事项", "Nothing selected") : L("添加 \(count) 项", "Add \(plural(count, "item"))")
                Text("\(title)  \(Text(verbatim: "↩").foregroundStyle(.faint))")
            }
            .buttonStyle(PanelButtonStyle(look: .primary)).disabled(!model.canAdd)
            HStack(spacing: 14) {
                Button(model.isEditing ? L("完成", "Done") : L("编辑", "Edit")) { app.toggleEditing(model) }
                    .help(model.isEditing ? L("完成编辑（⌘E）", "Finish editing (⌘E)") : L("修改识别出的事项（⌘E）", "Edit the extracted items (⌘E)"))
                if isManual {
                    Button(L("取消", "Cancel")) { model.discard() }
                        .help(L("放弃这次识别结果并清空输入，重新开始（⌘.）", "Discard these results and clear the input (⌘.)"))
                } else { sourceButtons }
            }
            .buttonStyle(PanelButtonStyle()).disabled(model.isAdding)
            if !isManual, model.showsSource { sourceBox }
        }
        .padding(.init(top: 16, leading: 22, bottom: 20, trailing: 22))
    }

    /// 送去识别的原文，默认收着
    private var source: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) { sourceButtons }.buttonStyle(PanelButtonStyle())
            if model.showsSource { sourceBox }
        }
    }

    @ViewBuilder private var sourceButtons: some View {
        if model.source == .screenshot { Button(L("重新框选", "Capture again")) { perform(.recapture) } }
        Button(model.showsSource ? L("收起原文", "Hide original") : model.source == .screenshot
            ? L("查看识别文字", "Show recognized text") : L("查看原文", "Show original")) { model.showsSource.toggle() }
    }

    private var sourceBox: some View {
        FittingScroll(maxHeight: 140) {
            Text(model.sourceText).font(.system(size: 12)).foregroundStyle(.soft).lineSpacing(4).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(12)
        }
        .background(.black.opacity(0.05), in: .rect(cornerRadius: 8))
    }

    private func perform(_ action: Notice.Action) { app.perform(action, model) }

    /// 写明查的是哪段时间、哪些词，AI 理解错了一眼就能看出来
    private static func summary(_ answer: AgendaAnswer) -> Notice {
        let query = answer.query, counts = AgendaRows.counts(answer.entries)
        let nothing = query.keywords.isEmpty ? L("没有安排", "Nothing scheduled") : L("没有找到相关的安排", "Nothing matching found")
        let scope = [DateText().range(from: query.from, to: query.to), query.keywords.joined(separator: L("、", ", ")), answer.denied.map { CalendarError.denied($0).notice.title } ?? ""]
        return Notice(title: counts.isEmpty ? nothing : counts, message: scope.filter { !$0.isEmpty }.joined(separator: " · "))
    }
}
