import Foundation
import Observation

/// 一次识别的全部界面状态，三种入口共用
@MainActor
@Observable
final class RecognitionModel {
    /// ① 选中文字  ② 截图  ③ 菜单栏下的输入框，打字或说话
    enum Source { case selection, screenshot, manual }
    enum Phase: Equatable { case idle, loading(String), results, agenda(AgendaAnswer), answer(String), empty, notice(Notice) }
    /// ③ 说话的进度。不是 off 时输入框只读，文字由听写实时更新。
    /// preparing：等待授权、接上麦克风；finishing：说完了，等最后几个字
    enum Voice { case off, preparing, listening, finishing }
    /// ③ 请输入框做的事。每次都是新的一个，连着两次一样的也认得出来
    struct InputRequest: Equatable {
        enum Kind { case focus, blur, selectAll }
        var kind: Kind
        let id = UUID()
    }

    struct Row: Identifiable, Equatable {
        var item: ExtractedItem
        var isChecked = true
        var id: UUID { item.id }
    }

    let source: Source
    var phase = Phase.idle
    /// 送去识别的原文，截图的是识别出来的文字
    var sourceText = ""
    var summary: String?
    var rows: [Row] = []
    var isEditing = false
    var showsSource = false
    var isAdding = false
    /// 没写进日历的原因，显示在列表下面
    var addError: Notice?
    var inputText = ""
    var inputRequest: InputRequest?
    var voice = Voice.off

    /// 日程会写进哪个日历，显示在「日程 · 工作」里
    var calendarTitle = ""
    var alarmDefaults = AlarmDefaults()
    /// 判断提醒来不来得及用的当前时刻：出结果、重新打开面板时更新
    var now = Date()
    @ObservationIgnored var task: Task<Void, Never>?

    init(source: Source) { self.source = source }

    var checkedItems: [ExtractedItem] { rows.filter(\.isChecked).map(\.item) }
    var isLoading: Bool { if case .loading = phase { true } else { false } }
    /// 是提问，不是安排
    var isAnswer: Bool { switch phase { case .agenda, .answer: true; default: false } }
    var canAdd: Bool { phase == .results && !checkedItems.isEmpty && !isAdding && voice == .off }

    func apply(_ result: ExtractionResult, agenda: AgendaAnswer?) {
        now = Date()
        summary = result.summary
        rows = result.items.map { Row(item: $0) }
        phase = !rows.isEmpty ? .results : agenda.map(Phase.agenda) ?? result.answer.map(Phase.answer) ?? .empty
    }

    func askInput(_ kind: InputRequest.Kind) { inputRequest = InputRequest(kind: kind) }

    func reset() {
        task?.cancel()
        (phase, sourceText, summary, rows, addError) = (.idle, "", nil, [], nil)
        (isEditing, showsSource, isAdding) = (false, false, false)
    }

    /// ③「取消」：丢掉这次结果和文字，从头开始；正在识别时也用它中断
    func discard() {
        reset()
        inputText = ""
        askInput(.focus)
    }
}
