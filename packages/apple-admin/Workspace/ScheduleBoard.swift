import SwiftUI

struct ScheduleBoard: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var masters: [AdminRecord] = []
    @State private var master = ""
    @State private var day = Date()
    @State private var off = false
    @State private var revision = 0
    @State private var periods: [String] = []
    @State private var start = Calendar.current.date(bySettingHour:9,minute:0,second:0,of:Date()) ?? Date()
    @State private var end = Calendar.current.date(bySettingHour:12,minute:0,second:0,of:Date()) ?? Date()
    @State private var saving = false
    @State private var ready = false
    @State private var error = ""
    @State private var notice = ""
    @Environment(\.accessibilityReduceMotion) private var reduced
    private let endpoint = "/admin/temples/schedules"

    private func format(_ date:Date, _ pattern:String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier:"en_US_POSIX")
        f.dateFormat = pattern
        return f.string(from:date)
    }
    private var date: String { format(day,"yyyy-MM-dd") }

    var body: some View {
        Form {
            Section {
                Picker(L10n.text("师傅"),selection:$master) {
                    if masters.isEmpty { Text(L10n.text("暂无师傅")).tag("") }
                    ForEach(masters.indices,id:\.self) { i in
                        Text(masters[i].recordTitle).tag(masters[i].firstText("id","code","masterCode"))
                    }
                }
                DatePicker(L10n.text("排班日期"),selection:$day,displayedComponents:.date)
                    .datePickerStyle(.graphical)
            }.disabled(saving)
            if ready {
                Section {
                    Toggle(L10n.text("全天休息"),isOn:$off)
                    if !off {
                        ForEach(periods,id:\.self) { period in
                            HStack {
                                Label(period,systemImage:"clock").monospacedDigit()
                                Spacer()
                                Button(role:.destructive) { periods.removeAll { $0 == period } } label: { Image(systemName:"minus.circle") }
                                    .buttonStyle(.plain).accessibilityLabel(L10n.text("删除时段"))
                            }
                        }
                        HStack {
                            DatePicker(L10n.text("开始时间"),selection:$start,displayedComponents:.hourAndMinute).labelsHidden()
                            Text("–")
                            DatePicker(L10n.text("结束时间"),selection:$end,displayedComponents:.hourAndMinute).labelsHidden()
                            Spacer()
                            Button { add() } label: { Label(L10n.text("添加时段"),systemImage:"plus") }.labelStyle(.iconOnly)
                        }
                    }
                } header: { Text(L10n.text("可预约时段")) }
                .disabled(saving)
                Button(L10n.text("保存排班")) { Task { await save() } }
                    .managementTab(selected:true).disabled(saving || (!off && periods.isEmpty))
            }
            if !notice.isEmpty { Text(notice).foregroundStyle(Color("Jade")) }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .animation(reduced ? nil : .snappy,value:periods)
        .task(id:navigation.revision) {
            do {
                var result: [AdminRecord] = []
                var page = 1
                while !Task.isCancelled {
                    let response = try await session.object("GET","/admin/temples/masters",query:["templeId":session.templeID,"page":String(page),"size":"100"])
                    let list = response["list"] as? [AdminRecord] ?? []
                    result += list
                    if list.isEmpty || result.count >= (response["total"] as? Int ?? list.count) { break }
                    page += 1
                }
                masters = result
                master = masters.first?.firstText("id","code","masterCode") ?? ""
            } catch { self.error = error.localizedDescription }
        }
        .task(id:master+"|"+date+"|"+String(navigation.revision)) { await load() }
    }

    private func add() {
        let a = format(start,"HH:mm"), b = format(end,"HH:mm")
        guard a < b else { error = L10n.text("结束时间需晚于开始时间"); return }
        let range = a+"-"+b
        if !periods.contains(range) { periods.append(range); periods.sort() }
        error = ""
    }

    private func load() async {
        ready = false
        notice = ""
        guard !master.isEmpty else { return }
        error = ""
        do {
            let data = try await session.object("GET",endpoint,query:["masterCode":master,"date":date])
            if Task.isCancelled { return }
            let item = (data["list"] as? [AdminRecord])?.first
            off = item?.firstText("status") == "off"
            revision = item?["revision"] as? Int ?? 0
            periods = item?["timeSlots"] as? [String] ?? []
            ready = true
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func save() async {
        guard ready && !saving else { return }
        saving = true
        defer { saving = false }
        do {
            let payload: AdminRecord = ["masterCode":master,"date":date,"revision":revision,
                                         "status":off ? "off":"available","timeSlots":off ? [] : periods]
            _ = try await session.request("PUT",endpoint,body:payload)
            await load()
            if ready { notice = L10n.text("排班已更新") }
        } catch { self.error = error.localizedDescription }
    }
}
