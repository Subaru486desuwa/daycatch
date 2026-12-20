import SwiftUI

/// 点菜单栏图标打开的日程面板：左边日程、右边待办，都按时间由近到远。某一栏空着就只显示另一栏
struct AgendaPanel: View {
    var agenda: AgendaModel
    let app: AppController

    static func width(_ agenda: AgendaModel) -> CGFloat { agenda.hasLoaded && agenda.denied.count < 2 && agenda.columns.count == 2 ? 657 : 360 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 2) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L("接下来", "Upcoming")).font(.system(size: 22, weight: .semibold))
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(.muted)
                }
                Spacer()
                let shortcut = app.shortcutText(.manual)
                IconButton(icon: "text.cursor", label: L("输入文字识别（\(shortcut)）", "Recognize text (\(shortcut))")) { app.openManual() }
                IconButton(icon: "slider.horizontal.3", label: L("设置", "Settings")) { app.openSettings() }
            }
            .padding(.init(top: 18, leading: 20, bottom: 14, trailing: 16))
            Divider()
            content.frame(maxHeight: .infinity)
        }
        .frame(width: Self.width(agenda), height: 430)
    }

    private var subtitle: String {
        let counts = AgendaRows.counts(agenda.events + agenda.todos)
        let state = !agenda.hasLoaded ? L("正在读取…", "Loading…") : agenda.denied.count == 2 ? L("需要访问权限", "Access needed")
            : counts.isEmpty ? L("没有安排", "Nothing scheduled") : counts
        return "\(DateText().dayTitle(Date())) · \(state)"
    }

    @ViewBuilder private var content: some View {
        if !agenda.hasLoaded {
            ProgressView(L("正在读取日历和提醒事项…", "Reading Calendar and Reminders…")).controlSize(.small)
        } else if agenda.denied.count == 2 {
            explanation("calendar.badge.exclamationmark", L("需要访问「日历」和「提醒事项」", "Calendar and Reminders access needed"), L(
                "在系统设置的「隐私与安全性」中允许 Daycatch 访问后，这里会显示接下来的日程和未完成的待办。",
                "Allow Daycatch in System Settings → Privacy & Security and upcoming events and open reminders will appear here.")) {
                Button(L("日历权限", "Calendar access")) { Permissions.openSystemSettings(.calendars) }
                Button(L("提醒事项权限", "Reminders access")) { Permissions.openSystemSettings(.reminders) }
            }
        } else if agenda.columns.isEmpty {
            explanation("checkmark.circle", L("最近没有安排", "Nothing coming up"),
                L("未来一年没有日程，也没有未完成的待办。", "No events in the next year and no open reminders.")) {
                Button(L("识别一段文字", "Recognize some text")) { app.openManual() }
            }
        } else {
            HStack(spacing: 0) {
                ForEach(agenda.columns, id: \.self) { kind in
                    if kind != agenda.columns[0] { Divider() }
                    column(kind)
                }
            }
        }
    }

    private func column(_ kind: ItemKind) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                KindDot(kind: kind)
                Text(kind == .event ? L("日程", "Events") : L("待办", "Todos")).fontWeight(.semibold)
                if !agenda.denied.contains(kind) { Text("\(agenda.entries(kind).count)").foregroundStyle(.muted) }
                Spacer()
            }
            .font(.system(size: 12)).padding(.horizontal, 18).padding(.vertical, 9)
            Divider()
            if agenda.denied.contains(kind) {
                explanation("lock", CalendarError.denied(kind).notice.title, kind == .event
                    ? L("在系统设置的「隐私与安全性」中允许 Daycatch 访问后，这里会显示日程。", "Allow Daycatch in System Settings → Privacy & Security and your events will appear here.")
                    : L("在系统设置的「隐私与安全性」中允许 Daycatch 访问后，这里会显示待办。", "Allow Daycatch in System Settings → Privacy & Security and your reminders will appear here.")) {
                    Button(L("打开系统设置", "Open System Settings")) { Permissions.openSystemSettings(kind == .event ? .calendars : .reminders) }
                }
            } else {
                ScrollView { LazyVStack(spacing: 0) { AgendaRows(entries: agenda.entries(kind), agenda: agenda) } }
            }
        }
    }

    private func explanation(_ icon: String, _ title: String, _ message: String, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 22)).foregroundStyle(.muted)
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(message).font(.system(size: 12)).foregroundStyle(.muted).lineSpacing(4)
            HStack(content: buttons).buttonStyle(PanelButtonStyle(look: .capsule))
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 一条条安排，中间有分隔线。日程面板和回答共用
struct AgendaRows: View {
    var entries: [AgendaEntry]
    var agenda: AgendaModel

    var body: some View {
        ForEach(entries) { entry in
            AgendaRow(entry: entry, agenda: agenda)
            if entry.id != entries.last?.id { Divider().padding(.leading, 18) }
        }
    }

    /// 「3 个日程 · 2 个待办」
    static func counts(_ entries: [AgendaEntry]) -> String {
        let todos = entries.count { $0.kind == .todo }, events = entries.count - todos
        return [(events, L("\(events) 个日程", plural(events, "event"))), (todos, L("\(todos) 个待办", plural(todos, "todo")))]
            .filter { $0.0 > 0 }.map(\.1).joined(separator: " · ")
    }
}

private struct AgendaRow: View {
    var entry: AgendaEntry
    var agenda: AgendaModel
    private let text = DateText()

    var body: some View {
        let isChecked = agenda.checked.contains(entry.id)
        HStack(alignment: .top, spacing: 12) {
            Group {
                DateColumn(date: entry.date, caption: entry.isOverdue ? L("已过期", "Overdue") : nil, size: 20)
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.title).font(.system(size: 14, weight: .semibold)).strikethrough(isChecked).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(detail).foregroundStyle(entry.isOverdue ? .warning : .soft)
                    HStack(spacing: 4) {
                        Image(systemName: "circle.fill").font(.system(size: 5)).foregroundStyle(entry.calendarColorHex.map(Color.init(hex:)) ?? .faint)
                        Text(entry.calendarTitle).font(.system(size: 10)).foregroundStyle(.muted)
                        Spacer(minLength: 6)
                        if let (text, color) = countdown { Text(text).fontWeight(.medium).foregroundStyle(color).fixedSize() }
                    }
                }
                .font(.system(size: 11)).monospacedDigit().lineLimit(1)
            }
            .opacity(isChecked ? 0.55 : 1)
            if entry.kind == .todo { CheckCircle(isChecked: isChecked, label: L("完成 \(entry.title)", "Complete \(entry.title)")) { agenda.toggle(entry) } }
        }
        .padding(.horizontal, 18).padding(.vertical, 11)
    }

    private var detail: String {
        let time = entry.date.map { date in
            entry.kind == .event ? text.eventTime(start: date, end: entry.end, isAllDay: entry.isAllDay)
                : entry.isOverdue ? L("已过期", "Overdue") : text.dueTime(date, hasTime: entry.hasTime)
        }
        return [time ?? L("无截止日期", "No due date"), entry.location].compactMap(\.self).joined(separator: " · ")
    }

    /// 离现在还有几天
    private var countdown: (String, AnyShapeStyle)? {
        guard let date = entry.date else { return nil }
        let now = Date(), days = text.daysBetween(now, date)
        if entry.isOverdue { return (days < 0 ? text.countdown(days: days) : L("已过期", "Overdue"), AnyShapeStyle(.warning)) }
        // 跨天、还在进行的日程也算「今天」；已经结束的（只在提问时会列出来）不写
        if days < 0, (entry.end ?? date) < now { return nil }
        return (text.countdown(days: max(days, 0)), days <= 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(days < 3 ? .black : .soft))
    }
}
