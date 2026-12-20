import Foundation
import Observation

/// 菜单栏日程面板的数据：接下来的日程、没完成的待办、两边的访问权限，以及刚勾选的待办
@MainActor
@Observable
final class AgendaModel {
    private let store: CalendarStore

    private(set) var events: [AgendaEntry] = []
    var todos: [AgendaEntry] = []
    /// 没有权限的
    private(set) var denied: Set<ItemKind> = []
    private(set) var hasLoaded = false
    private(set) var isRefreshing = false
    private var needsRefresh = false

    /// 刚勾选、还没写进「提醒事项」的待办
    private(set) var checked: Set<AgendaEntry.ID> = []
    /// 过了能取消的时间，该写成已完成了
    @ObservationIgnored var onComplete: (Set<AgendaEntry.ID>) -> Void = { _ in }
    @ObservationIgnored private var checkedTask: Task<Void, Never>?
    /// 勾错了，这段时间里再点一下就取消
    private static let undoWindow = Duration.seconds(3)

    init(store: CalendarStore) { self.store = store }

    func entries(_ kind: ItemKind) -> [AgendaEntry] { kind == .event ? events : todos }

    /// 要显示的栏：空的不显示；没有权限的留着，用来放授权入口
    var columns: [ItemKind] { [.event, .todo].filter { denied.contains($0) || !entries($0).isEmpty } }

    func refresh() async {
        // 正在读的时候又有变化：读完再读一遍，不然刚勾掉的会留在列表里
        guard !isRefreshing else {
            needsRefresh = true
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }
        repeat {
            needsRefresh = false
            let canReadEvents = await store.requestAccess(.event), canReadTodos = await store.requestAccess(.todo)
            let now = Date(), today = Calendar.current.startOfDay(for: now)
            denied = Set([canReadEvents ? nil : .event, canReadTodos ? nil : .todo].compactMap(\.self))
            // 今天起一年内还没结束的，正在进行的也算「接下来」
            events = canReadEvents ? Array(store.eventEntries(from: today, to: today + 366 * 86400).filter { ($0.end ?? $0.sortDate) >= now }.prefix(200)) : []
            todos = canReadTodos ? Array(await store.todoEntries(now: now).prefix(200)) : []
            hasLoaded = true
        } while needsRefresh
    }

    func toggle(_ entry: AgendaEntry) {
        if checked.remove(entry.id) == nil { checked.insert(entry.id) }
        // 连着勾几条时从最后一下算起，免得列表在手底下变
        checkedTask?.cancel()
        checkedTask = Task { [weak self] in
            try? await Task.sleep(for: Self.undoWindow)
            if !Task.isCancelled { self?.completeChecked() }
        }
    }

    func completeChecked() {
        checkedTask?.cancel()
        let ids = checked
        guard !ids.isEmpty else { return }
        checked = []
        onComplete(ids)
    }

    /// 在本机查用户问的那段安排。要查的都没有权限时报错，只缺一种时先给出另一种
    func answer(_ query: AgendaQuery) async throws -> AgendaAnswer {
        let kinds: [ItemKind] = query.kind.map { [$0] } ?? [.event, .todo]
        let now = Date(), calendar = Calendar.current
        var entries: [AgendaEntry] = [], denied: [ItemKind] = []
        for kind in kinds {
            if await !store.requestAccess(kind) {
                denied.append(kind)
            } else if kind == .event {
                let range = query.interval(now: now, calendar: calendar)
                entries += store.eventEntries(from: range.start, to: range.end)
            } else {
                entries += await store.todoEntries(now: now)
            }
        }
        if denied.count == kinds.count { throw CalendarError.denied(denied[0]) }
        return AgendaAnswer(query: query, entries: query.matches(in: entries, now: now, calendar: calendar), denied: denied.first)
    }
}
