import SwiftUI
import AVFoundation

struct ShifangView: View {
    @ObservedObject private var auth = AuthStore.shared
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var room = ShifangRoom()
    @State private var directory = ShifangArchive.bundled?.directory
    @State private var selected = ""
    @State private var revision = 0
    @State private var bundledOnly = false
    @State private var largeView = false
    @State private var panel: String?
    @State private var touring = false
    @State private var reading: Bool

    init(reading: Bool? = nil) {
        _reading = State(initialValue: reading ?? UserDefaults.standard.bool(forKey: "shifang.reading"))
    }

    private var places: [ShifangPlace] { directory?.places ?? [] }
    private var place: ShifangPlace? { places.first { $0.id == selected } ?? places.first }
    private var site: Int { place?.site ?? 0 }
    private var connectionID: String { "\(site)-\(revision)-\(auth.sessionID)-\(phase)-\(reading)" }

    var body: some View {
        Group {
            if let place {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Picker(L10n.text("浏览方式"), selection: $reading) {
                            Text(L10n.text("3D 观像")).tag(false)
                            Text(L10n.text("轻量阅读")).tag(true)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("shifang.mode")
                        .onChange(of: reading) { _, value in
                            UserDefaults.standard.set(value, forKey: "shifang.reading")
                        }
                        HStack {
                            Menu {
                                ForEach(Array(Set(places.map(\.site))).sorted(), id: \.self) { site in
                                    let locations = places.filter { $0.site == site }
                                    if let first = locations.first {
                                        Menu(first.region + " · " + first.room) {
                                            ForEach(locations) { item in
                                                Button(item.title + " · " + item.name) { selected = item.id }
                                            }
                                        }
                                    }
                                }
                            } label: {
                                Label(L10n.lookup(place.region + " · " + place.room), systemImage: "globe.asia.australia")
                                    .font(AppTypography.body).frame(minHeight: 44)
                            }
                            Spacer()
                            if !reading, let branch = room.branch {
                                Text(L10n.text("\(branch) 房 · \(room.peers.count + 1) 人同游"))
                                    .font(AppTypography.caption).foregroundStyle(Color.textSecondary)
                            }
                        }
                        if reading {
                            readingPage(place)
                        } else {
                            gallery(place)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(places.filter { $0.site == place.site }) { item in
                                    Button(item.title) { selected = item.id }
                                        .buttonStyle(.bordered)
                                        .tint(item.id == place.id ? Color.accentDefault : Color.secondary)
                                        .accessibilityAddTraits(item.id == place.id ? .isSelected : [])
                                }
                            }
                        }
                        if !reading && !place.note.isEmpty {
                            Text(place.note).font(AppTypography.caption).foregroundStyle(Color.textSecondary)
                        }
                        if !reading, let notice = room.notice {
                            HStack {
                                Text(notice).font(.footnote)
                                Spacer()
                                if room.branch == nil { Button(L10n.text("重试")) { revision += 1 } }
                            }
                        }
                        if bundledOnly {
                            Text(L10n.text("当前展示随应用提供的殿堂资料，实时开放状态以服务端为准。"))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        actions(place)
                        if !reading && !room.peers.isEmpty {
                            DisclosureGroup(L10n.text("同游香客")) {
                                ForEach(room.peers) { visitor in
                                    HStack {
                                        Text(visitor.alias)
                                        Spacer()
                                        if auth.isLoggedIn {
                                            Button(L10n.text("去茶亭")) { touring = true }
                                        }
                                    }.frame(minHeight: 44)
                                }
                            }
                        }
                        Text(L10n.text("虚拟祈福与静修，不代表线下寺院服务，不承诺祈愿结果。"))
                            .font(AppTypography.caption).foregroundStyle(.secondary)
                    }.padding(.horizontal, 18).padding(.bottom, 32)
                }
                .refreshable { await load(); revision += 1 }
                .fullScreenCover(isPresented: $largeView) {
                    NavigationStack {
                        ShifangScene(place: place).workspaceTitle(place.name)
                            .toolbar { Button(L10n.text("完成")) { largeView = false } }
                    }
                }
            } else {
                ContentUnavailableView {
                    Label(L10n.text("问玄·十方"), systemImage: "mountain.2")
                } description: { Text(directory?.message ?? L10n.text("暂无开放的殿堂")) }
                actions: { Button(L10n.text("重试")) { Task { await load() } } }
            }
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("问玄·十方"))
        .toolbar(.visible, for: .navigationBar)
        .task { await load() }
        .task(id: connectionID) {
            guard !reading, site > 0, phase == .active else { room.close(); return }
            await room.enter(site: site, guest: !auth.isLoggedIn)
        }
        .onDisappear { if !touring && !largeView { room.close() } }
        .confirmationDialog(room.teaFrom.map { $0 + " 请你喝茶" } ?? "", isPresented: Binding(
            get: { room.teaFrom != nil }, set: { if !$0 { room.teaFrom = nil } }
        ), titleVisibility: .visible) {
            Button(L10n.text("收下")) { room.send("acceptTea") }
            Button(L10n.text("留给下一位")) { room.send("returnTea") }
        }
    }

    private func readingPage(_ place: ShifangPlace) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(place.city + " · " + place.reference + " · " + place.title)
                .font(AppTypography.caption).foregroundStyle(Color.accentDefault)
            Text(place.name)
                .font(AppTypography.title(25)).accessibilityAddTraits(.isHeader)
            if !place.note.isEmpty {
                Text(place.note).font(AppTypography.reading).lineSpacing(6)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            if let map = ShifangMaps.data?.tours.first(where: { $0.site == place.site }), !map.reading.isEmpty {
                Divider()
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(map.reading.enumerated()), id: \.offset) { _, line in
                            Text(verbatim: line).font(AppTypography.reading).textSelection(.enabled)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                } label: {
                    Label(L10n.lookup(map.site == 22 ? "平安祈愿文" : "心经节选"), systemImage: "book")
                        .frame(minHeight: 44)
                }
            }
        }
        .foregroundStyle(Color.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
        .padding(18).appCardSurface().id(place.id)
        .accessibilityIdentifier("shifang.reading")
    }

    @ViewBuilder private func gallery(_ place: ShifangPlace) -> some View {
        if let map = ShifangMaps.data?.tours.first(where: { $0.site == place.site }) {
            Button { touring = true } label: {
                HStack {
                    Label(L10n.text("游览庭院"), systemImage: "figure.walk")
                    Spacer()
                    Text(L10n.text("同游与装束")).font(.caption)
                    Image(systemName: "chevron.right")
                }.padding(.horizontal, 16).frame(minHeight: 48).appCardSurface()
            }
            .buttonStyle(CardPressButtonStyle())
            .sheet(isPresented: $touring) {
                NavigationStack {
                    ShifangTour(map: map, places: places.filter { $0.site == place.site }, room: room) {
                        selected = $0.id
                        touring = false
                    }
                }
            }
        }
        ZStack(alignment: .bottomLeading) {
            ShifangScene(place: place).id(place.id)
            LinearGradient(colors: [.clear, .black.opacity(0.70)], startPoint: .top, endPoint: .bottom)
                .frame(height: 115).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 4) {
                Text(place.name).font(AppTypography.title(22))
                Text(place.city + " · " + place.reference + " · " + place.title)
                    .font(AppTypography.caption)
            }
            .foregroundStyle(.white).shadow(radius: 3).padding(16).padding(.trailing, 54)
            .allowsHitTesting(false)
            Button { largeView = true } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 44, height: 44)
                    .background(.thinMaterial, in: Circle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(12)
            .accessibilityLabel(L10n.text("全屏观像"))
        }
        .frame(height: 330)
        .clipShape(.rect(cornerRadius: 22))
        .animation(reduceMotion ? nil : AppMotion.reveal, value: place.id)
    }

    private func actions(_ place: ShifangPlace) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 12)], spacing: 12) {
            link("静修", "circle.hexagongrid", member: false) { ShifangPractice(place: place, room: room) }
            link("抽签与掷筊", "sparkles", member: false) { ShifangOracle(place: place) }
            link("许愿与还愿", "flame") { ShifangWishes(place: place, room: room) }
            link("祈愿回应", "waveform") { ShifangPrayer(place: place) }
            link("随喜供养", "gift") {
                ShifangOrders(site: place.site, hall: place.hall, venue: place.venue, directoryVersion: directory?.version ?? 0)
            }
            link("供奉记录", "list.bullet.rectangle") { ShifangOrders() }
            link("活动与共修", "person.2") { ShifangCommunity(place: place) }
            link("家人与反馈", "person.crop.rectangle.stack") { ShifangFamily(place: place) }
        }
    }

    private func link<Destination: View>(_ label: String, _ image: String, member: Bool = true,
                                         @ViewBuilder destination: @escaping () -> Destination) -> some View {
        Button { panel = label } label: {
            Label(L10n.lookup(label), systemImage: image)
                .font(AppTypography.body).foregroundStyle(Color.accentDefault)
                .frame(maxWidth: .infinity, minHeight: 54).appCardSurface()
        }.buttonStyle(CardPressButtonStyle())
        .sheet(isPresented: Binding(get: { panel == label }, set: { if !$0 { panel = nil } })) {
            NavigationStack {
                Group {
                    if member { destination().requireAuth(title: L10n.text("登录后使用") + L10n.lookup(label)) }
                    else { destination() }
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L10n.text("关闭")) { panel = nil } } }
            }
        }
    }

    private func load() async {
        do {
            let current = try await ShifangAPI.directory()
            guard !Task.isCancelled else { return }
            directory = current
            bundledOnly = false
        } catch { if !Task.isCancelled { bundledOnly = true } }
    }
}

private struct ShifangOracle: View {
    let place: ShifangPlace
    @State private var number: Int?
    @State private var answer: String?
    @State private var shake = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        List {
            if let book = ShifangArchive.bundled, !book.lines.isEmpty {
                let index = number ?? book.dailyIndex(zone: place.zone)
                let slip = book.lines[index]
                Section(L10n.lookup(number == nil ? "今日一签" : "第 \(index + 1) 签")) {
                    VStack(spacing: 28) {
                        Image(systemName: "sparkles").font(.title).foregroundStyle(Color.accentDefault)
                        Text(slip.title).font(AppTypography.title(24)).multilineTextAlignment(.center)
                        Text(slip.note).font(.subheadline).foregroundStyle(.secondary)
                        ShareLink(item: slip.title + "\n" + slip.note)
                    }.padding(24).frame(maxWidth: .infinity).id(index)
                    .transition(.opacity)
                    .sensoryFeedback(.selection, trigger: number)
                }
                Section {
                    Button(L10n.text("摇一支签")) { cast(book) }
                    Toggle(L10n.text("开启摇一摇"), isOn: $shake)
                        .background { if shake { ShakeReceiver { cast(book) } } }
                    Button(L10n.text("今日一签")) { number = nil; answer = nil }
                }
            }
            Section {
                Button(L10n.text("掷筊")) {
                    answer = ["阴筊", "圣筊", "圣筊", "笑筊"].randomElement()
                }
                if let answer { Text(answer).font(.title) }
            }
        }
        .workspaceTitle(L10n.text("抽签与掷筊"))
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in shake = false }
    }

    private func cast(_ book: ShifangArchive) {
        withAnimation(reduceMotion ? nil : AppMotion.reveal) {
            number = Int.random(in: book.lines.indices)
            answer = nil
        }
    }
}

private struct ShifangPractice: View {
    let place: ShifangPlace
    @ObservedObject var room: ShifangRoom
    @ObservedObject private var auth = AuthStore.shared
    @State private var counts: [String: Int] = [:]
    @State private var record: ShifangAPI.Practice?
    @State private var error: String?
    @State private var requestID = UUID()
    @State private var busy = false
    @State private var deadline: Date?
    @State private var minutes = 3
    @State private var auto = false
    @Environment(\.scenePhase) private var phase
    private let activities = [
        ("greet","合掌","hands.clap"), ("bow","礼拜","figure.mind.and.body"), ("wood","木鱼","circle.circle"),
        ("bead","念珠","circle.hexagongrid"), ("lamp","点灯","flame"), ("incense","上香","wind"),
        ("bell","敲钟","bell"), ("tea","奉茶","cup.and.saucer"), ("tile","添瓦","house.lodge")
    ]

    var body: some View {
        List {
            Section {
                Picker(L10n.text("静坐时长"), selection: $minutes) {
                    ForEach([1,3,5,10,15,30], id: \.self) { Text(L10n.text("\($0) 分钟")).tag($0) }
                }.disabled(deadline != nil)
                if let deadline {
                    Text(deadline, style: .timer).font(.largeTitle).monospacedDigit()
                    Button(L10n.text("结束静坐")) { self.deadline = nil }
                } else {
                    Button(L10n.text("开始静坐")) { deadline = Date().addingTimeInterval(TimeInterval(minutes * 60)) }
                }
            }
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))], spacing: 12) {
                    ForEach(activities, id: \.0) { kind, name, symbol in
                        Button { tap(kind) } label: {
                            VStack(spacing: 6) {
                                Image(systemName: symbol).font(.title2)
                                Text(L10n.lookup(name))
                                Text("\(counts[kind, default: 0])").monospacedDigit().font(.caption)
                            }.frame(maxWidth: .infinity, minHeight: 86)
                                .background(Color.bgPrimary, in: .rect(cornerRadius: 12))
                        }
                        .buttonStyle(CardPressButtonStyle())
                        .disabled(busy || counts[kind, default: 0] >= 120)
                        .sensoryFeedback(.impact, trigger: counts[kind, default: 0])
                    }
                }
                Toggle(L10n.text("自动敲木鱼"), isOn: $auto).disabled(counts["wood", default: 0] >= 120)
            }
            Section {
                if let error { Text(error).foregroundStyle(Color.stateError) }
                if auth.isLoggedIn {
                    Button(L10n.text("保存本次修行")) { Task { await save() } }.disabled(busy || counts.isEmpty)
                } else { Text(L10n.text("游客可在当前页面体验，登录后可保存记录。")) }
                if let record {
                    LabeledContent(L10n.text("累计修行"), value: L10n.text("\(record.totalDays) 天"))
                    LabeledContent(L10n.text("连续修行"), value: L10n.text("\(record.streak) 天"))
                    ForEach(activities, id: \.0) { key, name, _ in
                        if let total = record.totals[key] { LabeledContent(L10n.lookup(name), value: String(total)) }
                    }
                    ForEach([(7,"菩提子念珠"),(21,"红木木鱼"),(49,"海青"),(108,"沉香念珠"),(365,"袈裟")], id: \.0) { days, title in
                        Button(L10n.text("\(days) 天 · \(title)")) { Task { await equip(days) } }
                            .disabled(record.longest < days || busy)
                    }
                }
            }
        }
        .workspaceTitle(L10n.text("静修"))
        .task {
            if auth.isLoggedIn {
                do { record = try await ShifangAPI.request("progress", site: place.site) }
                catch { self.error = error.localizedDescription }
            }
        }
        .task(id: auto) {
            while auto && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                tap("wood")
                if counts["wood", default: 0] >= 120 { auto = false }
            }
        }
        .task(id: deadline) {
            guard let deadline else { return }
            do { try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow))) } catch { return }
            tap("sit")
            self.deadline = nil
        }
        .onChange(of: phase) { _, phase in if phase != .active { auto = false } }
    }

    private func tap(_ kind: String) {
        guard !busy, counts[kind, default: 0] < 120 else { return }
        counts[kind, default: 0] += 1
        requestID = UUID()
        if auth.isLoggedIn || ["greet","bow"].contains(kind) { room.send(kind) }
    }
    private func save() async {
        guard !busy, !counts.isEmpty else { return }
        auto = false
        busy = true
        defer { busy = false }
        do {
            record = try await ShifangAPI.request("practice", site: place.site,
                ["requestId": requestID.uuidString.lowercased(), "counts": counts])
            counts = [:]
            error = nil
        } catch { self.error = error.localizedDescription }
    }
    private func equip(_ days: Int) async {
        busy = true
        defer { busy = false }
        do { record = try await ShifangAPI.request("wearReward", site: place.site, ["days": days]); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

private struct ShifangWishes: View {
    let place: ShifangPlace
    @ObservedObject var room: ShifangRoom
    @State private var kind = "心愿"
    @State private var visibility = "private"
    @State private var message = ""
    @State private var signed = false
    @State private var color = 0
    @State private var mine = [ShifangAPI.Wish]()
    @State private var lights = [ShifangAPI.Wish]()
    @State private var removing: ShifangAPI.Wish?
    @State private var resolving: ShifangAPI.Wish?
    @State private var thanks = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        List {
            Section(L10n.lookup(place.title)) {
                Picker(L10n.text("心意"), selection: $kind) {
                    ForEach(["心愿","明灯","追思","还愿"], id: \.self) { Text(L10n.lookup($0)) }
                }.pickerStyle(.segmented)
                TextField(L10n.text("写下心意"), text: $message, axis: .vertical).lineLimit(3...8)
                if kind == "心愿" {
                    Picker(L10n.text("灯色"), selection: $color) {
                        ForEach(Array(["朱砂","杏黄","桃粉","松青","青蓝","藤紫"].enumerated()), id: \.offset) { i, title in
                            Text(L10n.lookup(title)).tag(i)
                        }
                    }
                }
                Picker(L10n.text("可见范围"), selection: $visibility) {
                    Text(L10n.text("仅自己")).tag("private")
                    Text(L10n.text("审核后公开")).tag("pending")
                    if room.seatKey != nil && kind == "心愿" { Text(L10n.text("本分房可见")).tag("room") }
                    Text(L10n.text("仅链接可见")).tag("link")
                }
                Toggle(L10n.text("署名"), isOn: $signed)
                Button(L10n.text("提交")) {
                    Task {
                        var values: [String: Any] = ["kind":kind, "visibility":visibility, "body":message, "signed":signed, "color":color]
                        if visibility == "room" { values["seat"] = room.seatKey }
                        await run("post", values)
                    }
                }.disabled(busy || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || message.count > 300)
            }
            if let error { Section { Text(error).foregroundStyle(Color.stateError) } }
            Section(L10n.text("我的记录")) {
                if mine.isEmpty && !busy { Text(L10n.text("暂无记录")).foregroundStyle(.secondary) }
                ForEach(mine) { wish in
                    DisclosureGroup {
                        Text(wish.body).textSelection(.enabled)
                        if let value = wish.gratitude, !value.isEmpty { Text(value) }
                        if wish.kind == "心愿", wish.finished == 0, (wish.expires ?? 0) > Int(Date().timeIntervalSince1970 * 1000) {
                            Button(L10n.text("还愿")) { resolving = wish }
                        }
                        if wish.status != "private" {
                            Button(L10n.text("撤回")) { Task { await run("withdraw", ["id": wish.id]) } }
                        }
                        Button(L10n.text("删除"), role: .destructive) { removing = wish }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(wish.body).lineLimit(1)
                            Text(wish.kind + " · " + L10n.lookup(["private":"仅自己","pending":"待审核","link":"仅链接可见","room":"分房可见","public":"公开","hidden":"已隐藏"][wish.status ?? ""] ?? "已记录"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section(L10n.text("同游灯树")) {
                ForEach(lights.filter { $0.mine != 1 }) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.body)
                        Text(item.signature ?? "匿名香客").foregroundStyle(.secondary).font(.caption)
                        HStack {
                            if item.kind == "心愿" {
                                Button(L10n.text("随喜 · \(item.blessings ?? 0)")) { Task { await run("blessLight", ["id":item.id]) } }
                                    .disabled(item.blessed == 1 || busy)
                            }
                            Spacer()
                            Button(L10n.text("举报")) { Task { await run("report", ["id":item.id]) } }
                        }.buttonStyle(.borderless)
                    }
                }
            }
        }
        .workspaceTitle(L10n.text("许愿与还愿"))
        .onChange(of: kind) { visibility = "private" }
        .task { await run() }.refreshable { await run() }
        .confirmationDialog(L10n.text("删除这份记录？"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { item in
            Button(L10n.text("确认删除"), role: .destructive) { Task { await run("remove", ["id":item.id]) } }
        }
        .alert(L10n.text("还愿"), isPresented: Binding(get: { resolving != nil }, set: { if !$0 { resolving = nil } }), presenting: resolving) { item in
            TextField(L10n.text("感谢的话（选填）"), text: $thanks)
            Button(L10n.text("确认还愿")) { Task { await run("resolve", ["id":item.id, "gratitude":thanks]); thanks = "" } }
                .disabled(thanks.count > 60)
            Button(L10n.text("取消"), role: .cancel) { thanks = "" }
        }
    }

    private func run(_ action: String? = nil, _ values: [String: Any] = [:]) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            if let action {
                var payload = values
                payload["seat"] = room.seatKey
                let _: NativeSearchValue = try await ShifangAPI.request(action, site: place.site, payload)
                if action == "post" {
                    message = ""
                    if kind == "心愿" { room.send("wish") }
                }
            }
            mine = try await ShifangAPI.request("mine", site: place.site)
            lights = try await ShifangAPI.request("lights", site: place.site, ["seat":room.seatKey ?? ""])
        } catch { self.error = error.localizedDescription }
    }
}

private struct ShifangCommunity: View {
    let place: ShifangPlace
    @State private var events = [ShifangAPI.Event]()
    @State private var enrolled = [ShifangAPI.Enrollment]()
    @State private var groups = [ShifangAPI.Circle]()
    @State private var alias = ""
    @State private var code = ""
    @State private var title = ""
    @State private var minute = Date.now
    @State private var busy = false
    @State private var error: String?
    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(Color.stateError) }
            Section(L10n.text("活动报名")) {
                if events.isEmpty { Text(L10n.text("暂无开放活动")).foregroundStyle(.secondary) }
                else { TextField(L10n.text("报名人称呼"), text: $alias) }
                ForEach(events) { event in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(event.title).font(.headline)
                        Text(event.start.replacingOccurrences(of: "T", with: " ")).font(.subheadline)
                        if let details = event.description { Text(details).font(.caption) }
                        Button(L10n.text("报名 · \(event.registered)/\(event.capacity)")) {
                            Task { await run("enroll", ["id":event.id, "alias":alias]) }
                        }.disabled(alias.isEmpty || alias.count > 30 || event.registered >= event.capacity)
                    }
                }
            }
            Section(L10n.text("报名记录")) {
                ForEach(enrolled) { row in
                    VStack(alignment: .leading) {
                        Text(row.title + " · " + row.alias)
                        Text(row.start + " · " + row.status).font(.caption)
                        if ["待确认","确认"].contains(row.status) {
                            Button(L10n.text("取消报名"), role: .destructive) { Task { await run("cancel", ["id":row.id]) } }
                        }
                    }
                }
            }
            Section(L10n.text("同行小组")) {
                ForEach(groups) { group in
                    DisclosureGroup(group.title + " · " + group.minute) {
                        Text(L10n.text("今天 \(group.today) / \(group.count) 人 · 共修 \(group.days) 天"))
                        ShareLink(item: group.code) { Label(group.code, systemImage: "square.and.arrow.up") }
                        Button(L10n.text("退出小组"), role: .destructive) { Task { await run("leave", ["id":group.code]) } }
                    }
                }
                TextField(L10n.text("邀请码"), text: $code).textInputAutocapitalization(.characters)
                Button(L10n.text("加入小组")) { Task { await run("join", ["code":code]) } }.disabled(code.count != 8)
            }
            Section(L10n.text("新建共修小组")) {
                TextField(L10n.text("小组名称"), text: $title)
                DatePicker(L10n.text("每日共修时间"), selection: $minute, displayedComponents: .hourAndMinute)
                Button(L10n.text("创建小组")) {
                    let parts = Calendar.current.dateComponents([.hour,.minute], from: minute)
                    let value = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
                    Task { await run("createCircle", ["title": title, "minute":value]) }
                }.disabled(title.isEmpty || title.count > 24)
            }
        }
        .disabled(busy)
        .workspaceTitle(L10n.text("活动与共修"))
        .task { await run() }.refreshable { await run() }
    }

    private func run(_ action: String? = nil, _ payload: [String:Any] = [:]) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            if let action {
                let _: NativeSearchValue = try await ShifangAPI.request(action, site: place.site, payload)
                if action == "join" { code = "" }
                if action == "createCircle" { title = "" }
            }
            let opened: ShifangAPI.Open = try await ShifangAPI.request("open", site: place.site)
            events = opened.events
            enrolled = try await ShifangAPI.request("enrolled", site: place.site)
            groups = try await ShifangAPI.request("circles", site: place.site)
        } catch { self.error = error.localizedDescription }
    }
}

private struct ShifangFamily: View {
    let place: ShifangPlace
    @State private var alias = ""
    @State private var feedback = ""
    @State private var family = [ShifangAPI.Person]()
    @State private var busy = false
    @State private var info = ""

    var body: some View {
        Form {
            Section(L10n.text("家人称呼")) {
                ForEach(family) { person in
                    Text(person.alias)
                        .swipeActions {
                            Button(L10n.text("删除"), role: .destructive) { Task { await run("familyDrop", ["id":person.id]) } }
                        }
                }
                TextField(L10n.text("称呼"), text: $alias)
                Button(L10n.text("添加")) { Task { await run("familyAdd", ["alias":alias]) } }.disabled(alias.isEmpty || alias.count > 30)
            }
            Section(L10n.text("意见反馈")) {
                TextField(L10n.text("填写反馈意见"), text: $feedback, axis: .vertical).lineLimit(3...8)
                Button(L10n.text("提交反馈")) { Task { await run("feedback", ["body":feedback]) } }
                    .disabled(feedback.isEmpty || feedback.count > 200)
            }
            if !info.isEmpty { Text(info) }
        }
        .disabled(busy)
        .workspaceTitle(L10n.text("家人与反馈"))
        .task { await run() }
    }
    private func run(_ action: String? = nil, _ payload: [String:Any] = [:]) async {
        guard !busy else { return }
        busy = true
        info = ""
        defer { busy = false }
        do {
            if let action {
                let _: NativeSearchValue = try await ShifangAPI.request(action, site: place.site, payload)
                if action == "feedback" { feedback = ""; info = L10n.text("已提交反馈"); return }
                alias = ""
            }
            family = try await ShifangAPI.request("family", site: place.site)
        } catch { info = error.localizedDescription }
    }
}

private struct ShifangPrayer: View {
    struct Answer: Decodable { let text: String; let heard, audio: String? }
    let place: ShifangPlace
    @State private var text = ""
    @State private var history: [[String: String]] = []
    @State private var busy = false
    @State private var error: String?
    @State private var recording: AVAudioRecorder?
    @State private var player: AVAudioPlayer?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        List {
            Section {
                ForEach(Array(history.enumerated()), id: \.offset) { _, turn in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(turn["role"] == "user" ? L10n.text("我") : place.name).font(.caption).foregroundStyle(.secondary)
                        Text(turn["content"] ?? "").textSelection(.enabled)
                    }
                }
                if let error { Text(error).foregroundStyle(Color.stateError) }
                if busy { ProgressView(L10n.text("正在回应")) }
            }
            Section {
                TextField(L10n.text("说说你的心愿"), text: $text, axis: .vertical).lineLimit(2...8)
                Button(L10n.text("发送")) { Task { await submit() } }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || recording != nil)
                if recording != nil {
                    Button(L10n.text("说完了，发送语音")) { Task { await submit() } }
                    Button(L10n.text("取消录音"), role: .cancel) { stop() }
                } else {
                    Button(L10n.text("录制语音（最多 45 秒）"), systemImage: "mic") { Task { await startRecording() } }
                    if let player { Button(L10n.text("重听")) { player.currentTime = 0; player.play() } }
                }
            } footer: { Text(L10n.text("录音会发到问玄服务进行听写和回复，对话只在本次页面保留。")) }
        }
        .disabled(busy)
        .workspaceTitle(place.name)
        .onChange(of: phase) { _, value in if value == .background { stop() } }
        .onDisappear(perform: stop)
    }

    @MainActor private func startRecording() async {
        guard await AVAudioApplication.requestRecordPermission() else { error = "请在系统设置中允许使用麦克风。"; return }
        do {
            player?.stop()
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playAndRecord, options: [.defaultToSpeaker])
            try audio.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
            let mic = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000.0, AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false
            ])
            guard mic.record(forDuration: 45) else { throw URLError(.cannotCreateFile) }
            recording = mic
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    private func stop() {
        recording?.stop()
        recording?.deleteRecording()
        recording = nil
        player?.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    @MainActor private func submit() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            let spoken = recording != nil
            var body: [String:Any] = ["hall": place.hall, "turns": Array(history.suffix(6))]
            if let mic = recording {
                mic.stop()
                defer { stop() }
                body["audio"] = try Self.wave(mic.url).base64EncodedString()
            } else { body["text"] = text }
            let reply: Answer = try await ShifangAPI.request(spoken ? "talk" : "ask", site: place.site, body)
            history.append(["role":"user","content":reply.heard ?? text])
            history.append(["role":"assistant","content":reply.text])
            if !spoken { text = "" }
            if phase == .active, let base64 = reply.audio, let data = Data(base64Encoded: base64) {
                let audio = try AVAudioPlayer(data: data)
                player = audio
                audio.play()
            }
        } catch { self.error = error.localizedDescription }
    }

    // AVAudioRecorder can add metadata chunks. The speech service accepts a 44-byte PCM header.
    static func wave(_ url: URL) throws -> Data {
        let input = try AVAudioFile(forReading: url, commonFormat: .pcmFormatInt16, interleaved: false)
        guard input.length >= 4000, input.length <= 720000, input.processingFormat.channelCount == 1,
              input.processingFormat.sampleRate == 16000,
              let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: AVAudioFrameCount(input.length))
        else { throw APIError.serverError(400, "请录制 45 秒以内清晰的语音。") }
        try input.read(into: buffer)
        guard let samples = buffer.int16ChannelData?[0] else { throw APIError.invalidURL }
        let length = Int(buffer.frameLength) * 2
        var result = Data()
        func field(_ value: Int, _ count: Int = 4) {
            for i in 0..<count { result.append(UInt8(truncatingIfNeeded: value >> (8*i))) }
        }
        result.append(contentsOf: "RIFF".utf8)
        field(36 + length)
        result.append(contentsOf: "WAVEfmt ".utf8)
        field(16); field(1,2); field(1,2); field(16000); field(32000); field(2,2); field(16,2)
        result.append(contentsOf: "data".utf8)
        field(length)
        result.append(Data(bytes: samples, count: length))
        return result
    }
}
