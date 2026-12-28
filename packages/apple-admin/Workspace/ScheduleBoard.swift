import SwiftUI

struct ScheduleBoard: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var masters: [AdminRecord] = []
    @State private var master = ""
    @State private var search = ""
    @State private var day = Date()
    @State private var off = false
    @State private var revision = 0
    @State private var periods: [String] = []
    @State private var start = "09:00"
    @State private var end = "12:00"
    @State private var saving = false
    @State private var rosterLoading = false
    @State private var loading = false
    @State private var rosterRevision = 0
    @State private var loadedKey = ""
    @State private var error = ""
    @State private var notice = ""
    private let endpoint = "/admin/temples/schedules"
    private static let clock = (0..<48).map { String(format: "%02d:%02d",$0 / 2,($0 % 2) * 30) }

    init(session: AdminSession, initial: [String:String] = [:]) {
        self.session = session
        _master = State(initialValue: initial["masterCode"] ?? initial["masterId"] ?? "")
        if let value=initial["date"], let when=PromotionChoice.time(value) { _day = State(initialValue:when) }
    }

    private var date: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Shanghai")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: day)
    }
    private var selection: String { master + "|" + date + "|" + String(rosterRevision) }
    private var editable: Bool { session.roles.contains("temple_admin") && session.can("temple.schedules.write") }
    private var filtered: [AdminRecord] {
        masters.filter { $0.identifier == master || search.isEmpty || ($0.recordTitle + $0.identifier).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        Form {
            Section {
                if masters.count > 1 { TextField(L10n.text("查找法师或编号"), text: $search) }
                Picker(L10n.text("法师"), selection: $master) {
                    if masters.isEmpty { Text(L10n.text("暂无可排班法师")).tag("") }
                    ForEach(filtered, id: \.identifier) { row in
                        Text(row.recordTitle + " · " + row.identifier).tag(row.identifier)
                    }
                }
                DatePicker(L10n.text("排班日期"), selection: $day, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.timeZone,TimeZone(identifier:"Asia/Shanghai")!)
            } footer: {
                Text(L10n.text("排班只影响新预约。已有订单仍需履约，如有冲突请到异常跟进处理。"))
            }.disabled(saving || rosterLoading)
            TempleFeedback(loading: loading || rosterLoading || saving, notice: notice, error: error,
                           retry: loadedKey == selection ? nil : { navigation.revision += 1 })
            if loadedKey == selection && !rosterLoading {
                Section {
                    Text(L10n.lookup(revision == 0 ? "尚未设置日期排班，当前沿用服务时段" : "已与法师端同步"))
                        .font(.callout).foregroundStyle(.secondary)
                    Toggle(L10n.text("全天休息"), isOn: $off)
                        .accessibilityIdentifier("temple.schedule.off")
                        .onChange(of:off) { _,_ in notice = "" }
                    if !off {
                        ForEach(periods, id: \.self) { period in
                            HStack {
                                Label(period, systemImage: "clock").monospacedDigit()
                                Spacer()
                                Button(role: .destructive) {
                                    periods.removeAll { $0 == period }
                                    error = ""
                                    notice = ""
                                } label: { Label(L10n.text("删除时段"), systemImage: "minus.circle") }
                                    .labelStyle(.iconOnly).buttonStyle(.borderless)
                            }
                        }
                        HStack {
                            Picker(L10n.text("开始时间"), selection: $start) {
                                ForEach(Self.clock, id: \.self) { Text($0) }
                            }.labelsHidden()
                            Text("–")
                            Picker(L10n.text("结束时间"), selection: $end) {
                                ForEach(Self.clock.dropFirst(), id: \.self) { Text($0) }
                            }.labelsHidden()
                            Spacer()
                            Button { add() } label: { Label(L10n.text("添加时段"), systemImage: "plus") }
                                .labelStyle(.iconOnly).managementTab(selected: false).disabled(periods.count >= 12)
                        }.monospacedDigit()
                    }
                } header: { Text(L10n.text("可预约时段")) } footer: {
                    if !off { Text(L10n.text("每天最多 12 个时段，时间不能重叠。")) }
                }.disabled(saving || !editable)
                if editable {
                    Button(L10n.text("保存排班")) { Task { await save() } }
                        .managementTab(selected: true).disabled(saving || (!off && periods.isEmpty))
                        .accessibilityIdentifier("temple.schedule.save")
                }
            }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden)
        .animation(reduced ? nil : .snappy(duration: 0.24), value: periods)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: off)
        .task(id: navigation.revision) {
            rosterLoading = true
            loadedKey = ""
            defer { if !Task.isCancelled { rosterLoading = false } }
            do {
                let all = try await session.templeMasters()
                try Task.checkCancellation()
                masters = all.filter { $0.firstText("manageBy") != "platform" }
                if !masters.contains(where: { $0.identifier == master }) { master = masters.first?.identifier ?? "" }
                error = ""
                rosterRevision += 1
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .task(id: selection) { if rosterRevision > 0 && !master.isEmpty { await load() } }
    }

    private func add() {
        do {
            periods = try TempleContract.schedule(periods + [start + "-" + end])
            error = ""
            notice = ""
        } catch { self.error = error.localizedDescription }
    }

    private func load() async {
        loadedKey = ""
        notice = ""
        error = ""
        loading = true
        let key = selection
        defer { if !Task.isCancelled && key == selection { loading = false } }
        do {
            let data = try await session.object("GET", endpoint, query: ["masterCode":master,"date":date])
            try Task.checkCancellation()
            guard key == selection else { return }
            let item = try TempleContract.list(data).first
            if let item, !(item["revision"] is Int) { throw AdminIssue("缺少排班版本，请刷新后重试") }
            off = item?.firstText("status") == "off"
            revision = item?["revision"] as? Int ?? 0
            periods = item?["timeSlots"] as? [String] ?? []
            loadedKey = key
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func save() async {
        guard loadedKey == selection, !saving, editable else { return }
        saving = true
        defer { saving = false }
        do {
            let slots = off ? [] : try TempleContract.schedule(periods)
            let payload: AdminRecord = ["masterCode":master,"date":date,"revision":revision,
                                        "status":off ? "off":"available","timeSlots":slots]
            _ = try await session.request("PUT", endpoint, body: payload)
            await load()
            if loadedKey == selection { notice = "排班已更新" }
        } catch { self.error = error.localizedDescription; loadedKey = "" }
    }
}
