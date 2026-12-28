import SwiftUI
import AVFoundation

struct ShifangView: View {
    @ObservedObject private var auth = AuthStore.shared
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var room = ShifangRoom()
    @State private var directory = ShifangArchive.bundled?.directory
    @AppStorage("shifang.lastPlace") private var selected = ""
    @State private var revision = 0
    @State private var bundledOnly = false
    @State private var largeView = false
    private struct Panel: Identifiable { let id: String; var entry: ShifangLink? = nil }
    @State private var panel: Panel?
    @State private var touring = false
    @State private var reading: Bool

    @State private var entry: ShifangLink?
    init(reading: Bool? = nil, link: ShifangLink? = nil) {
        _entry = State(initialValue: link)
        _reading = State(initialValue: reading ?? UserDefaults.standard.bool(forKey: "shifang.reading"))
    }

    private var places: [ShifangPlace] { directory?.places ?? [] }
    private var place: ShifangPlace? {
        let last = places.first { $0.id == selected } ?? places.first
        guard let entry else { return last }
        let candidates = places.filter { $0.site == (entry.site ?? last?.site) }
        return candidates.first { $0.hall == entry.hall } ?? candidates.first ?? last
    }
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
                                        Menu(first.region + " · " + first.room + (room.occupancy[String(site)].map { " · \($0)" } ?? "")) {
                                            ForEach(locations) { item in
                                                Button(item.title + " · " + item.name) { entry = nil; selected = item.id }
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
                                    Button(item.title) { entry = nil; selected = item.id }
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
                                            Button(L10n.text("合掌问候")) {
                                                room.face(visitor)
                                                room.send("greet")
                                                Task {
                                                    try? await Task.sleep(for:.milliseconds(1750))
                                                    if room.pose == "greet" { room.send("idle") }
                                                }
                                            }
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
                .sheet(item: $panel) { selected in
                    NavigationStack {
                        destination(selected, place: place)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button(L10n.text("关闭")) { panel = nil }
                                }
                            }
                    }.presentationDragIndicator(.visible)
                }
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
        .task {
            await load()
            if let entry, let target = place, !Task.isCancelled {
                selected = target.id
                self.entry = nil
                if let name = entry.panel { panel = Panel(id: name, entry: entry) }
            }
        }
        .task(id: connectionID) {
            guard !reading, site > 0, phase == .active else { room.close(); return }
            await room.enter(site: site, guest: !auth.isLoggedIn)
        }
        .task(id: "\(connectionID)-\(room.displayRevision)") {
            guard !reading, auth.isLoggedIn, site > 0, phase == .active else { return }
            while !Task.isCancelled {
                await room.loadExhibits(site:site)
                do { try await Task.sleep(for:.seconds(60)) } catch { return }
            }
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
                    Label((map.site == 22 ? L10n.text("平安祈愿文") : L10n.text("心经节选")), systemImage: "book")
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
                    .shifangGlass(in:Circle())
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
            link("静修", "circle.hexagongrid")
            link("造像史册", "books.vertical")
            link("抽签与掷筊", "sparkles")
            link("诵读", "book")
            link("许愿与还愿", "flame")
            link("祈愿回应", "waveform")
            link("随喜供养", "gift")
            link("供奉陈列", "lamp.table")
            link("供奉记录", "list.bullet.rectangle")
            link("活动与共修", "person.2")
            link("家人与反馈", "person.crop.rectangle.stack")
        }
    }

    private func link(_ label: String, _ image: String) -> some View {
        Button { panel = Panel(id: label) } label: {
            Label(L10n.lookup(label), systemImage: image)
                .font(AppTypography.body).foregroundStyle(Color.accentDefault)
                .frame(maxWidth: .infinity, minHeight: 54).appCardSurface()
        }.buttonStyle(CardPressButtonStyle()).accessibilityIdentifier("shifang." + image)
    }

    @ViewBuilder private func destination(_ selected: Panel, place: ShifangPlace) -> some View {
        switch selected.id {
        case "静修": ShifangPractice(place: place, room: room)
        case "造像史册": ShifangCollection(region: place.region)
        case "抽签与掷筊": ShifangOracle(place: place, initialNumber: selected.entry?.slip)
        case "诵读":
            if let map = ShifangMaps.data?.tours.first(where: { $0.site == place.site }) {
                ShifangReading(map: map)
            } else { ContentUnavailableView(L10n.text("暂无诵读内容"), systemImage: "book") }
        default:
            Group {
                switch selected.id {
                case "许愿与还愿": ShifangWishes(place: place, room: room)
                case "祈愿回应": ShifangPrayer(place: place)
                case "随喜供养":
                    ShifangOrders(site: place.site, hall: place.hall, venue: place.venue, directoryVersion: directory?.version ?? 0, room: room)
                case "供奉陈列": ShifangWall(place: place, room: room, tablet: selected.entry?.tablet)
                case "供奉记录": ShifangOrders(room: room, orderNumber: selected.entry?.order)
                case "活动与共修": ShifangCommunity(place: place)
                case "家人与反馈": ShifangFamily(place: place)
                case "朋友的寄语":
                    if let shared = selected.entry?.shared { ShifangSharedWish(site: place.site, key: shared) }
                default: EmptyView()
                }
            }.requireAuth(title: L10n.text("登录后使用") + L10n.lookup(selected.id))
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
    init(place: ShifangPlace, initialNumber: Int? = nil) {
        self.place = place
        let selected = initialNumber.flatMap { value in
            ShifangArchive.bundled?.lines.indices.contains(value) == true ? value : nil
        }
        _number = State(initialValue: selected)
    }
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
        .onDisappear { room.send("idle") }
        .task(id: auto) {
            while auto && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                tap("wood")
                if counts["wood", default: 0] >= 120 { auto = false }
            }
        }
        .task(id: deadline) {
            guard let deadline else { return }
            if auth.isLoggedIn { room.send("sit") }
            defer { if auth.isLoggedIn { room.send("idle") } }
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
        if auth.isLoggedIn || ["greet","bow"].contains(kind) { room.send(kind, hall:kind == "lamp" ? place.hall : nil) }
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
        do { record = try await ShifangAPI.request("wearReward", site: place.site, ["days": days, "seat":room.seatKey ?? ""]); error = nil }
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
                        if wish.status == "public" || wish.status == "link" {
                            let url = ShifangAPI.origin.appending(path: "yunxiu/").appending(queryItems: [
                                .init(name: "site", value: String(wish.site)), .init(name: "shared", value: wish.id)
                            ])
                            ShareLink(item: url) { Label(L10n.text("分享记录"), systemImage: "square.and.arrow.up") }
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


private struct ShifangSharedWish: View {
    let site: Int
    let key: String
    @State private var wish: ShifangAPI.Wish?
    @State private var error: String?
    @State private var busy = false
    @State private var sent = false

    var body: some View {
        List {
            if let wish {
                Section(wish.signature ?? L10n.text("匿名香客")) {
                    Text(wish.body).font(AppTypography.reading).textSelection(.enabled)
                    if let thanks = wish.gratitude, !thanks.isEmpty { Text(thanks).foregroundStyle(.secondary) }
                    if wish.kind == "心愿", wish.mine != 1 {
                        Button(L10n.lookup(sent ? "祝福已送到" : "随喜祝福")) { Task { await run(bless: true) } }
                            .disabled(sent || busy)
                    }
                }
            }
            if busy { ProgressView() }
            if let error {
                Text(error).foregroundStyle(Color.stateError)
                Button(L10n.text("重新加载")) { Task { await run() } }
            }
        }.workspaceTitle(L10n.text("朋友的寄语")).task { await run() }
    }

    private func run(bless: Bool = false) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            if bless, let wish {
                let _: NativeSearchValue = try await ShifangAPI.request("blessLight", site: wish.site, ["id": wish.id])
                sent = true
            } else { wish = try await ShifangAPI.request("shared", site: site, ["id": key]) }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
