import SwiftUI
import UIKit

struct AiChart: Decodable, Identifiable {
    let id: Int64
    let title: String
    let skill: String
    let createdAt: String
    let origin: String
    let sourceId: Int64?
    let blocks: [AiReportBlock]?

    static let techniques = [
        "bazi", "ziwei", "qimen", "liuyao", "tarot", "meihua", "daliuren", "xiaoliuren",
        "taiyi", "astrology", "almanac", "naming", "fengshui", "date_select", "fortune"
    ]
    static let studios = [
        ("xiaoliuren", "小六壬", "circle.hexagongrid"), ("daliuren", "大六壬", "safari"),
        ("meihua", "梅花易数", "camera.macro"), ("tarot", "塔罗", "rectangle.portrait.on.rectangle.portrait"),
        ("liuyao", "六爻", "line.3.horizontal")
    ]
    static let examples: [String: [AiReportBlock]] = {
        guard let url = Bundle.main.url(forResource: "PlateSamples", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: [AiReportBlock]].self, from: data)) ?? [:]
    }()

    static func lunarInputs(for date: Date) -> [String: String] {
        var calendar = Calendar(identifier: .chinese)
        calendar.timeZone = TimeZone(secondsFromGMT: 28800)!
        let parts = calendar.dateComponents([.month, .day, .hour], from: date)
        return [
            "lunarMonth": String(parts.month!), "lunarDay": String(parts.day!),
            "hourIndex": String(((parts.hour! + 1) / 2) % 12 + 1)
        ]
    }

    static func page(before: Int64 = 0) async throws -> [Self] {
        try await CashAPI.request("ai/charts?before=\(before)")
    }

    static func remove(_ id: Int64) async throws {
        struct Removal: Decodable { let id: Int64 }
        var request = URLRequest(url: APIClient.shared.baseURL.appending(path: "ai/charts/\(id)"))
        request.httpMethod = "DELETE"
        let (data, _) = try await APIClient.shared.sessionData(for: request)
        let reply = try JSONDecoder().decode(APIResponse<Removal>.self, from: data)
        guard reply.isSuccess, reply.data?.id == id else { throw APIError.serverError(reply.code, reply.message) }
    }
}

struct SaveAiChart: View {
    let source: String
    let id: Int64
    @State private var saved = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        Button {
            guard !busy else { return }
            busy = true
            Task {
                defer { busy = false }
                do {
                    let _: AiChart = try await CashAPI.request("ai/charts", body: [source: id])
                    saved = true
                    error = nil
                } catch { self.error = error.localizedDescription }
            }
        } label: {
            Label(L10n.lookup(saved ? "已保存到命盘" : "保存命盘"), systemImage: saved ? "checkmark" : "square.and.arrow.down")
        }
        .disabled(busy || saved)
        .font(.subheadline)
        if let error { Text(error).font(.caption).foregroundStyle(Color.stateError) }
    }
}

struct AiChartLibrary: View {
    @ObservedObject var model: AiDivinationViewModel
    var selectOnly = false
    var ask: (([Int64], String) -> Void)?
    @ObservedObject private var auth = AuthStore.shared
    @State private var rows: [AiChart] = []
    @State private var search = ""
    @State private var filter = ""
    @State private var hasMore = false
    @State private var busy = false
    @State private var error: String?
    @State private var open: AiChart?
    @State private var deletion: AiChart?
    @State private var studio: Method?
    private struct Method: Identifiable {
        let id: String
        let title: String
    }

    private var matches: [AiChart] {
        rows.filter {
            (filter.isEmpty || filter == $0.skill) && (search.isEmpty ||
                [$0.title, label($0.skill), $0.createdAt].joined(separator: " ").localizedCaseInsensitiveContains(search))
        }
    }

    private func label(_ code: String) -> String {
        model.skills.first { $0.code == code }?.name ?? AiChart.studios.first { $0.0 == code }?.1 ?? code
    }

    var body: some View {
        List {
            if !selectOnly {
                Section(L10n.text("独立排盘")) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 82))], spacing: 12) {
                        ForEach(AiChart.studios, id: \.0) { technique in
                            Button { studio = Method(id: technique.0, title: technique.1) } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: technique.2).font(.title2)
                                    Text(L10n.lookup(technique.1)).font(AppTypography.caption)
                                }
                                .frame(maxWidth: .infinity, minHeight: 72)
                                .background(Color.bgPrimary, in: .rect(cornerRadius: 12))
                            }
                            .buttonStyle(AiExperiencePressStyle())
                        }
                    }
                    if auth.isLoggedIn {
                        Menu(L10n.text("新建命盘"), systemImage: "plus.circle") {
                            ForEach(model.skills.filter { AiChart.techniques.contains($0.code) }) { skill in
                                Button(L10n.lookup(skill.name)) { studio = Method(id: skill.code, title: skill.name) }
                            }
                        }.disabled(model.skills.isEmpty)
                    } else {
                        Text(L10n.text("登录后可排自己的盘、保存和对照。")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if auth.isLoggedIn {
                Section(selectOnly ? L10n.text("最多选择两张命盘") : L10n.text("我的命盘")) {
                    if !rows.isEmpty {
                        TextField(L10n.text("搜索名称、类型或日期"), text: $search)
                        Picker(L10n.text("筛选盘面"), selection: $filter) {
                            Text(L10n.text("全部类型")).tag("")
                            ForEach(Set(rows.map(\.skill)).sorted(), id: \.self) { code in
                                Text(L10n.lookup(label(code))).tag(code)
                            }
                        }
                    }
                    if let error {
                        Text(error).foregroundStyle(Color.stateError)
                        Button(L10n.text("重试")) { Task { await load() } }
                    } else if matches.isEmpty && !busy {
                        Text(L10n.lookup(rows.isEmpty ? "还没有保存的命盘" : "没有匹配的命盘")).foregroundStyle(.secondary)
                    }
                    ForEach(matches) { row in
                        Button { choose(row) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(row.title).font(AppTypography.body).foregroundStyle(Color.textPrimary)
                                    Text(L10n.lookup(label(row.skill)) + " · " + row.createdAt.prefix(16).replacingOccurrences(of: "T", with: " "))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                let selected = model.chartIDs.contains(row.id)
                                Image(systemName: selectOnly ? (selected ? "checkmark.circle.fill" : "circle") : "chevron.right")
                            }
                        }
                        .disabled(selectOnly && model.chartIDs.count == 2 && !model.chartIDs.contains(row.id))
                        .swipeActions {
                            if !selectOnly {
                                Button(L10n.text("删除"), role: .destructive) { deletion = row }
                            }
                        }
                    }
                    if busy { ProgressView() }
                    else if hasMore { Button(L10n.text("加载更多命盘")) { Task { await load(more: true) } } }
                }
            }
        }
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .task(id: auth.sessionID) { rows = []; await load() }
        .refreshable { await load() }
        .sheet(item: $studio) { entry in
            NavigationStack {
                AiChartStudio(code: entry.id, title: entry.title, skill: model.skills.first { $0.code == entry.id }) { result in
                    rows.removeAll { $0.id == result.id }
                    rows.insert(result, at: 0)
                    studio = nil
                    open = result
                }
            }
        }
        .sheet(item: $open) { item in
            NavigationStack {
                AiChartComparison(item: item, choices: rows) { ids, question in
                    open = nil
                    ask?(ids, question)
                }
            }
        }
        .confirmationDialog(L10n.text("删除这张命盘？"), isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), presenting: deletion) { target in
            Button(L10n.text("确认删除"), role: .destructive) { Task { await remove(target.id) } }
        }
    }

    private func choose(_ row: AiChart) {
        if !selectOnly { open = row }
        else if model.chartIDs.contains(row.id) { model.chartIDs.removeAll { $0 == row.id } }
        else if model.chartIDs.count < 2 { model.chartIDs.append(row.id) }
    }

    private func load(more: Bool = false) async {
        guard auth.isLoggedIn, !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let batch = try await AiChart.page(before: more ? rows.last?.id ?? 0 : 0)
            guard !Task.isCancelled else { return }
            let old = Set(rows.map(\.id))
            rows = more ? rows + batch.filter { !old.contains($0.id) } : batch
            hasMore = batch.count == 40
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func remove(_ id: Int64) async {
        do {
            try await AiChart.remove(id)
            rows.removeAll { $0.id == id }
            model.chartIDs.removeAll { $0 == id }
        } catch { self.error = error.localizedDescription }
    }
}

private struct AiChartComparison: View {
    let item: AiChart
    let choices: [AiChart]
    let ask: ([Int64], String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var compared: Int64 = 0
    @State private var orderReversed = false
    @State private var charts: [AiChart] = []
    @State private var question = ""
    @State private var error: String?
    @State private var revision = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Picker(L10n.text("对照另一张命盘"), selection: $compared) {
                        Text(L10n.text("对照另一张命盘")).tag(Int64(0))
                        ForEach(choices.filter { $0.id != item.id }) { Text($0.title).tag($0.id) }
                    }
                    if compared != 0 {
                        Button(L10n.text("交换顺序"), systemImage: "arrow.up.arrow.down") { orderReversed.toggle() }
                            .labelStyle(.iconOnly)
                    }
                }
                if let error {
                    Text(error).foregroundStyle(Color.stateError)
                    Button(L10n.text("重试")) { revision += 1 }
                } else if charts.isEmpty { ProgressView() }
                else {
                    TextField(L10n.lookup(compared == 0 ? "围绕这张原盘提问" : "问两张盘有哪些异同"), text: $question, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                    Button(L10n.lookup(compared == 0 ? "带盘提问" : "对比提问")) {
                        ask(displayed.map(\.id), question)
                    }.buttonStyle(.borderedProminent)
                        .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || question.count > 1500)
                    ForEach(displayed) { chart in
                        Text(chart.title).font(AppTypography.page)
                        if chart.origin == "report", let id = chart.sourceId {
                            NavigationLink(L10n.text("读报告")) { AiReportWorkspace(reportID: id) }
                        }
                        ChartBlocks(blocks: chart.blocks ?? [])
                        Divider()
                    }
                }
            }.padding()
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("我的命盘"))
        .toolbar { Button(L10n.text("完成")) { dismiss() } }
        .task(id: "\(compared)-\(revision)") {
            error = nil
            charts = []
            do {
                var batch: [AiChart] = []
                for id in [item.id, compared] where id > 0 {
                    batch.append(try await CashAPI.request("ai/charts/\(id)"))
                }
                if !Task.isCancelled { charts = batch }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
    private var displayed: [AiChart] { orderReversed ? Array(charts.reversed()) : charts }
}

struct ChartBlocks: View {
    let blocks: [AiReportBlock]
    @State private var revealed = Set<Int>()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let ordered = blocks.filter { $0.title != "排盘时间核对" } + blocks.filter { $0.title == "排盘时间核对" }
        ForEach(Array(ordered.enumerated()), id: \.offset) { _, block in
            if block.kind == "cards", let cards = block.items {
                Text(block.title).font(AppTypography.section)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104))]) {
                    ForEach(Array(cards.enumerated()), id: \.offset) { i, item in
                        Button {
                            withAnimation(reduceMotion ? nil : AppMotion.reveal) { _ = revealed.insert(i) }
                        } label: {
                            VStack(spacing: 8) {
                                Text(item.label).font(.caption)
                                if revealed.contains(i) {
                                    Text(item.value).font(.headline)
                                    if let detail = item.detail { Text(detail).font(.caption) }
                                } else {
                                    Image(systemName: "sparkles").font(.title)
                                    Text(L10n.text("翻开")).font(.caption)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 154)
                            .background(Color.bgSecondary, in: .rect(cornerRadius: 14))
                            .rotation3DEffect(.degrees(reduceMotion || revealed.contains(i) ? 0 : 360), axis: (0,1,0))
                        }
                    }
                }
            } else { AiReportBlockView(block: block).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }
}

struct AiChartStudio: View {
    let code: String
    let title: String
    let skill: AiSkill?
    let saved: (AiChart) -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var auth = AuthStore.shared
    @State private var name = ""
    @State private var values = [String: String]()
    @State private var tosses = [Int]()
    @State private var clock = Date()
    @State private var manual = false
    @State private var key = UUID()
    @State private var busy = false
    @State private var error: String?
    @State private var shake = false
    private var automatic: Bool { code == "xiaoliuren" && !manual }
    private var coin: Bool { code == "liuyao" && !manual }
    private var fields: [AiSkillField] {
        guard !automatic else { return [] }
        return (skill?.inputSchema.fields ?? []).filter {
            (!coin || ["yongShenTarget", "location", "timeBasis"].contains($0.key))
                && ($0.key != "location" || values["timeBasis"] == "true_solar")
        }
    }

    var body: some View {
        Form {
            if let skill, auth.isLoggedIn {
                Section {
                    TextField(L10n.text("命盘名称"), text: $name)
                    if code == "xiaoliuren" || code == "liuyao" {
                        Picker(L10n.text("起盘方式"), selection: $manual) {
                            Text(L10n.lookup(code == "liuyao" ? "铜钱起卦" : "公历时间")).tag(false)
                            Text(L10n.lookup(code == "liuyao" ? "其他起卦方式" : "手填农历")).tag(true)
                        }.pickerStyle(.segmented)
                    }
                    if automatic {
                        DatePicker(L10n.text("起课时间（北京时间）"), selection: $clock)
                            .environment(\.timeZone, TimeZone(secondsFromGMT: 28_800)!)
                        let lunar = AiChart.lunarInputs(for: clock)
                        Text("农历 \(lunar["lunarMonth"]!) 月 \(lunar["lunarDay"]!) 日 · 第 \(lunar["hourIndex"]!) 时辰")
                            .font(.caption).foregroundStyle(.secondary)
                    } else { AiNativeFields(fields: fields, values: $values) }
                }
                if coin {
                    Section(L10n.text("三枚铜钱")) {
                        HStack {
                            ForEach(0..<3) { i in
                                Text(tosses.last.map { $0 & (1 << i) == 0 ? "字" : "背" } ?? "·")
                                    .font(.title).frame(width: 62, height: 62)
                                    .background(.yellow.gradient, in: Circle())
                                    .foregroundStyle(Color.brown)
                                    .accessibilityLabel(L10n.text("铜钱 \(i + 1)"))
                            }
                        }.frame(maxWidth: .infinity).sensoryFeedback(.impact, trigger: tosses.count)
                        ForEach(Array(tosses.enumerated()), id: \.offset) { index, mask in
                            let n = mask.nonzeroBitCount
                            LabeledContent(["初爻","二爻","三爻","四爻","五爻","上爻"][index],
                                           value: "\(6 + n) · " + ["老阴","少阳","少阴","老阳"][n])
                        }
                        if tosses.count < 6 {
                            Button(L10n.text("投币 · \(tosses.count) / 6")) { toss(count: 1) }
                            Button(L10n.text("一次投完剩余爻")) { toss(count: 6 - tosses.count) }
                        }
                        if !tosses.isEmpty { Button(L10n.text("重新投币")) { tosses.removeAll() } }
                    }
                }
                Section {
                    if coin || code == "tarot" {
                        Toggle(L10n.text("摇一摇"), isOn: $shake)
                            .background {
                                if shake { ShakeReceiver { if coin { toss(count: 1) } else { Task { await submit() } } } }
                            }
                    }
                    if let error { Text(error).foregroundStyle(Color.stateError) }
                    if busy { ProgressView() }
                    Button(L10n.lookup(code == "tarot" ? "洗牌并抽牌" : "排盘并保存")) { Task { await submit() } }
                        .disabled(coin && tosses.count != 6)
                }
                .task {
                    guard values.isEmpty else { return }
                    for field in skill.inputSchema.fields {
                        if let value = field.defaultValue, field.options?.contains(where: { $0.value == value }) == true {
                            values[field.key] = value
                        }
                        if field.key == "timeBasis" { values[field.key] = "beijing" }
                        if field.key == "meihuaMethod" { values[field.key] = "time" }
                        if field.key == "eventTime" {
                            let format = DateFormatter()
                            format.locale = Locale(identifier: "en_US_POSIX")
                            format.timeZone = TimeZone(secondsFromGMT: 28_800)
                            format.dateFormat = "yyyy-MM-dd'T'HH:mm"
                            values[field.key] = format.string(from: clock)
                        }
                    }
                }
            } else if auth.isLoggedIn {
                Text(L10n.text("该专题暂未开放，请稍后再来"))
            } else {
                NavigationLink { LoginView() } label: {
                    Label(L10n.text("登录后排自己的盘"), systemImage: "person.crop.circle")
                        .font(AppTypography.body).foregroundStyle(Color.accentDefault)
                }
            }
            if let example = AiChart.examples[code] {
                Section(L10n.text("示例盘面 · 合成资料")) { ChartBlocks(blocks: example) }
            }
        }
        .disabled(busy)
        .scrollContentBackground(.hidden)
        .background(Color.bgPrimary)
        .onChange(of: name) { key = UUID() }
        .onChange(of: clock) { key = UUID() }
        .onChange(of: manual) { key = UUID() }
        .onChange(of: values) { key = UUID() }
        .onChange(of: tosses) { key = UUID() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in shake = false }
        .workspaceTitle(L10n.lookup(title))
        .toolbar { Button(L10n.text("关闭")) { dismiss() }.disabled(busy) }
        .interactiveDismissDisabled(busy)
    }

    private func toss(count: Int) {
        guard !busy, tosses.count + count <= 6 else { return }
        tosses.append(contentsOf: (0..<count).map { _ in Int.random(in: 0...7) })
    }

    @MainActor private func submit() async {
        guard !busy, skill != nil, !coin || tosses.count == 6 else { return }
        var inputs = automatic ? AiChart.lunarInputs(for: clock) : [:]
        for field in fields where field.visible(in: values) {
            let value = (values[field.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard field.valid(in: values), field.key != "location" || !value.isEmpty else {
                error = "请核对" + field.label
                return
            }
            if !value.isEmpty { inputs[field.key] = value }
        }
        busy = true
        error = nil
        defer { busy = false }
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var body: [String: Any] = ["skill": code, "title": label.isEmpty ? title : label,
                                   "inputs": inputs, "requestKey": key.uuidString.lowercased()]
        if coin { body["tosses"] = tosses }
        do { saved(try await CashAPI.request("ai/charts", body: body)) }
        catch { self.error = error.localizedDescription }
    }
}

struct ShakeReceiver: UIViewRepresentable {
    var action: () -> Void
    final class Sensor: UIView {
        var action: (() -> Void)?
        override var canBecomeFirstResponder: Bool { true }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { becomeFirstResponder() }
        }
        override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
            if motion == .motionShake { action?() }
        }
    }
    func makeUIView(context: Context) -> Sensor { Sensor() }
    func updateUIView(_ view: Sensor, context: Context) { view.action = action }
}
