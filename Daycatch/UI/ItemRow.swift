import SwiftUI

/// 识别出来的一项：日期 | 类型、标题、详情、AI 猜测的提示 | 勾选。`⌘E` 后在原处修改
struct ItemRow: View {
    @Binding var row: RecognitionModel.Row
    var model: RecognitionModel
    private let text = DateText()

    var body: some View {
        let item = row.item, alerts = item.alertPlan(defaults: model.alarmDefaults, now: model.now, calendar: text.calendar)
        HStack(alignment: .top, spacing: 16) {
            DateColumn(date: item.primaryDate?.date, caption: nil, size: 28)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    KindDot(kind: item.kind)
                    Text(item.kind == .event ? L("日程 · \(model.calendarTitle)", "Event · \(model.calendarTitle)") : L("待办 · 提醒事项", "Todo · Reminders"))
                        .font(.system(size: 11)).foregroundStyle(.muted)
                }
                if model.isEditing {
                    ItemEditor(item: $row.item, alerts: alerts, choices: item.alertChoices(defaults: model.alarmDefaults, now: model.now, calendar: text.calendar))
                } else {
                    Text(item.title).font(.system(size: 15, weight: .semibold))
                    let lines = text.detailLines(for: item, alerts: alerts)
                    if !lines.isEmpty { Text(lines.joined(separator: "\n")).foregroundStyle(.soft).lineSpacing(5).lineLimit(4).monospacedDigit() }
                    ForEach(text.warnings(for: item), id: \.self) { Text($0).font(.system(size: 12)).foregroundStyle(.warning) }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            CheckCircle(isChecked: row.isChecked, label: L("添加 \(item.title)", "Add \(item.title)")) { row.isChecked.toggle() }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 22)
        .opacity(row.isChecked || model.isEditing ? 1 : 0.55)
    }
}

/// 竖排的月、日、星期几；没有日期时是一条横线
struct DateColumn: View {
    var date: Date?
    /// 写在日号下面，代替星期几
    var caption: String?
    var size: CGFloat

    var body: some View {
        let text = DateText()
        VStack(spacing: 0) {
            if let date { Text(text.month(date)) }
            Text(date.map { "\(text.calendar.component(.day, from: $0))" } ?? "—")
                .font(.system(size: size, weight: .medium)).monospacedDigit().foregroundStyle(date == nil ? .faint : .black)
            Text(caption ?? date.map(text.weekday) ?? L("无日期", "No date")).foregroundStyle(caption == nil ? .muted : .warning).fixedSize()
        }
        .font(.system(size: 11))
        .foregroundStyle(.muted)
        .frame(width: 44)
    }
}

private struct ItemEditor: View {
    @Binding var item: ExtractedItem
    var alerts: AlertPlan?
    var choices: [AlertPlan]
    private let text = DateText()

    var body: some View {
        let time: DatePickerComponents = (item.kind == .event ? !item.isAllDay : item.due?.hasTime == true) ? [.date, .hourAndMinute] : [.date]
        Form {
            Picker(L("类型", "Type"), selection: bind(item.kind) { item.setKind($0, now: Date()) }) {
                Text(L("日程", "Event")).tag(ItemKind.event)
                Text(L("待办", "Todo")).tag(ItemKind.todo)
            }
            .pickerStyle(.segmented).fixedSize()
            TextField(L("标题", "Title"), text: $item.title)

            if item.kind == .event {
                Toggle(L("全天", "All-day"), isOn: bind(item.isAllDay) { item.setAllDay($0, calendar: text.calendar) })
                DatePicker(L("开始", "Start"), selection: bind(item.start?.date ?? Date()) { item.setStart($0) }, displayedComponents: time)
                DatePicker(
                    L("结束", "End"), selection: bind(item.end?.date ?? item.start?.date ?? Date()) { item.setEnd($0) },
                    in: (item.start?.date ?? .distantPast)..., displayedComponents: time)
                TextField(L("地点", "Location"), text: bind(item.location ?? "") {
                    item.location = $0.trimmed.isEmpty ? nil : $0
                    item.inferred.remove("location")
                })
            } else {
                Toggle(L("截止", "Due"), isOn: bind(item.due != nil) { item.setDue($0 ? day(Date(), adding: .day, 1) : nil, hasTime: false) })
                if let due = item.due {
                    DatePicker(L("日期", "Date"), selection: bind(due.date) { item.setDue($0, hasTime: due.hasTime) }, displayedComponents: time)
                    Toggle(L("具体时间", "Specific time"), isOn: bind(due.hasTime) { item.setDue(day(due.date, adding: .hour, $0 ? 18 : 0), hasTime: $0) })
                }
            }
            TextField(L("备注", "Notes"), text: bind(item.notes ?? "") { item.notes = $0.trimmed.isEmpty ? nil : $0 })
            if item.primaryDate != nil {
                // 显示的就是实际会写入的提前量；选了就记在这一项上，不再跟随设置
                Picker(L("提醒", "Alert"), selection: bind(alerts?.minutesBefore[0] ?? ExtractedItem.alarmNone) { item.alarmMinutesBefore = $0 }) {
                    Text(L("不提醒", "None")).tag(ExtractedItem.alarmNone)
                    ForEach(choices, id: \.minutesBefore[0]) { Text(text.alertOption($0.minutesBefore[0], $0, for: item)).tag($0.minutesBefore[0]) }
                }
            }
        }
        .formStyle(.columns)
        .textFieldStyle(.roundedBorder)
        .datePickerStyle(.field)
    }

    private func bind<Value>(_ value: Value, _ set: @escaping (Value) -> Void) -> Binding<Value> { Binding(get: { value }, set: { set($0) }) }

    /// 那天 0 点往后几天或几小时
    private func day(_ date: Date, adding unit: Calendar.Component, _ count: Int) -> Date {
        let start = text.calendar.startOfDay(for: date)
        return text.calendar.date(byAdding: unit, value: count, to: start) ?? start
    }
}
