import SwiftUI
import Foundation

@main
struct AskXuanOperations: App {
    @StateObject private var session: AdminSession
    @StateObject private var navigation = AdminNavigation()
    @AppStorage("admin.appearance") private var appearance = "system"
    @State private var restored = false

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        guard let value = info["ASKXUAN_ROLE"] as? String, let role = AdminRole(rawValue: value),
              let raw = info["ASKXUAN_API_ORIGIN"] as? String, let url = URL(string: raw),
              url.scheme == "https", url.user == nil, url.password == nil, url.host != nil else {
            preconditionFailure("Missing API configuration")
        }
        var origin = url
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["ASKXUAN_TEST_API"],
           let local = URL(string: test), local.scheme == "http", local.host == "127.0.0.1",
           local.user == nil, local.password == nil { origin = local }
        #endif
        #if NATIVE_ADMIN_CHECK && DEBUG
        _session = StateObject(wrappedValue: AdminProbe.makeSession(role))
        #else
        _session = StateObject(wrappedValue: AdminSession(role: role, origin: origin))
        #endif
    }

    var body: some Scene {
        #if os(macOS)
        Window(brandTitle, id: "workspace") {
            root.frame(minWidth: 730, minHeight: 520)
        }
        .defaultSize(width: 1300, height: 870)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            CommandGroup(replacing: .newItem) {}
            CommandMenu(L10n.text("管理台")) {
                Button(L10n.text("查找功能")) { navigation.find() }.keyboardShortcut("k")
                    .disabled(!session.signedIn)
                Button(L10n.text("返回首页")) { navigation.show(session.homePath) }
                    .keyboardShortcut("h", modifiers: [.command,.shift]).disabled(!session.signedIn)
                Button(L10n.text("刷新")) { navigation.revision += 1 }.keyboardShortcut("r")
                    .disabled(!session.signedIn)
                Divider()
                ForEach(session.groups) { group in
                    Menu(L10n.lookup(group.title)) {
                        ForEach(group.items) { item in
                            Button(L10n.lookup(item.title)) { navigation.show(item.path) }
                        }
                    }
                }
            }
        }
        #else
        WindowGroup { root }
        #endif
    }

    private var brandTitle: String { L10n.lookup(session.role == .platform ? "问玄管理台" : "问玄寺院") }

    private var root: some View {
        ZStack {
            Color("Paper").ignoresSafeArea()
            if !restored {
                VStack(spacing: 22) {
                    Image("Brand").resizable().scaledToFit().frame(width: 94, height: 94)
                    ProgressView()
                }
            } else if session.signedIn {
                AdminWorkspace(session: session, brandTitle: brandTitle, appearance: $appearance)
                    .environmentObject(navigation)
            } else {
                AdminSignInView(session: session)
            }
        }
        .appLanguage()
        .tint(Color("Jade"))
        .preferredColorScheme(appearance == "system" ? nil : (appearance == "dark" ? .dark : .light))
        .task {
            if !restored {
                #if NATIVE_ADMIN_CHECK && DEBUG
                await AdminProbe.signIn(session)
                restored = true
                if !AdminProbe.interactive { await AdminProbe.walk(session, navigation) }
                #else
                await session.restore()
                restored = true
                #endif
            }
        }
        .onChange(of: session.signedIn) { _, signed in
            let pending = navigation.deferred.flatMap { session.canOpen($0) ? $0 : nil }
            navigation.show(signed ? (pending ?? session.homePath) : "",parameters:pending == nil ? [:]:navigation.deferredQuery)
            navigation.account = false
        }
        .onOpenURL { link in
            let expected = session.role == .platform ? "askxuan-admin" : "askxuan-temple"
            let prefix = session.role == .platform ? "/admin/" : "/temple/"
            guard link.scheme == expected, link.host == "open",
                  link.path == String(prefix.dropLast()) || link.path.hasPrefix(prefix),
                  link.user == nil, link.password == nil else { return }
            guard link.path.count > prefix.count else {
                navigation.deferred = nil
                if session.signedIn { navigation.show(session.homePath) }
                return
            }
            let path = AdminRoutes.canonical("/" + link.path.dropFirst(prefix.count),role:session.role)
            let query=AdminRoutes.parameters(link)
            if session.signedIn && session.canOpen(path) { navigation.show(path,parameters:query) }
            else if !session.signedIn { navigation.deferred=path;navigation.deferredQuery=query }
        }
    }
}

@MainActor final class AdminNavigation: ObservableObject {
    @Published var selected = ""
    @Published var trail: [String] = []
    @Published var search = ""
    @Published var columns: NavigationSplitViewVisibility = .all
    @Published var compact: NavigationSplitViewColumn = .detail
    @Published var searching = false
    @Published var account = false
    @Published var revision = 0
    var deferred: String?
    var deferredQuery = [String:String]()
    @Published private(set) var query = [String:String]()

    func filter(_ status:String, at route:String) {
        show(route,parameters:["status":status])
    }

    func parameters(for path:String) -> [String:String] {
        selected == path ? query : [:]
    }

    func show(_ path: String,parameters:[String:String] = [:]) {
        query=parameters
        trail = []
        selected = path
        search = ""
        compact = .detail
        searching = false
    }
    func find() {
        columns = .all
        compact = .sidebar
        searching = true
    }
}

extension AdminMenuItem {
    var glyph: String {
        switch path.split(separator: "/").first {
        case "dashboard": return path.hasSuffix("boards") ? "chart.xyaxis.line" : "square.grid.2x2"
        case "temple", "temple-info": return "building.columns"
        case "master", "masters": return "person.2"
        case "user", "team": return "person.crop.circle"
        case "onboarding", "reviews": return "text.badge.checkmark"
        case "audit": return "checkmark.shield"
        case "marketing": return path.hasSuffix("garden") ? "mountain.2" : "megaphone"
        case "finance", "wallet": return "creditcard"
        case "booking", "bookings": return "calendar.badge.clock"
        case "blessing-tasks": return "sun.horizon"
        case "services", "fulfillment": return "checklist"
        case "schedules": return "calendar"
        case "growth": return "leaf"
        case "exceptions": return "exclamationmark.triangle"
        case "ai": return "sparkles"
        case "temple-gallery": return "photo.on.rectangle"
        case "report": return "chart.bar"
        case "commerce":
            if path.contains("orders") { return "shippingbox" }
            if path.contains("returns") { return "arrow.uturn.backward.circle" }
            if path.contains("logistics") { return "truck.box" }
            return "bag"
        default: return "gearshape"
        }
    }
}

private struct AdminWorkspace: View {
    @ObservedObject var session: AdminSession
    let brandTitle: String
    @Binding var appearance: String
    @EnvironmentObject private var navigation: AdminNavigation
    @StateObject private var draft = AgentDraft()
    @State private var confirmLogout = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sidebarIdentity: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(brandTitle)
                .font(.custom("AskXuanSerif-Semibold", size: 18, relativeTo: .headline))
                .minimumScaleFactor(0.82).lineLimit(1)
            Text(session.organization.isEmpty ? session.name : session.organization)
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
    }

    private func matches(_ item: AdminMenuItem) -> Bool {
        let query = navigation.search.trimmingCharacters(in: .whitespaces)
        return query.isEmpty || ([item.title] + item.aliases).contains { $0.localizedCaseInsensitiveContains(query) }
    }

    private func results(_ group: AdminMenuGroup) -> [AdminMenuItem] {
        guard !navigation.search.isEmpty else { return group.items }
        var seen = Set<String>()
        return group.items.flatMap { [$0] + $0.pages + $0.shortcuts }.filter { matches($0) && seen.insert($0.path).inserted }
    }

    private var selection: Binding<String?> {
        Binding(get: { navigation.selected }, set: { selected in
            guard let selected, selected != navigation.selected else { return }
            // Allow the native list to finish its selection before a search is cleared.
            Task { @MainActor in navigation.show(selected) }
        })
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $navigation.columns, preferredCompactColumn: $navigation.compact) {
            List(selection: selection) {
                if navigation.search.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            Image("Brand").resizable().scaledToFit().frame(width: 34, height: 34)
                            sidebarIdentity.fixedSize(horizontal: true, vertical: false)
                        }
                        sidebarIdentity
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                }
                ForEach(session.groups) { group in
                    let links = results(group)
                    if !links.isEmpty {
                        Section(L10n.lookup(group.title)) {
                            ForEach(links) { item in
                                NavigationLink(value: item.path) {
                                    Label(L10n.lookup(item.title), systemImage: item.glyph)
                                        .frame(minHeight: 30)
                                }.accessibilityIdentifier("open" + item.path)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            #if os(macOS)
            .frame(minWidth: 215, idealWidth: 247)
            #endif
            .navigationSplitViewColumnWidth(min: 225, ideal: 260, max: 330)
            .overlay {
                if !navigation.search.isEmpty && session.groups.allSatisfy({ results($0).isEmpty }) {
                    ContentUnavailableView.search(text: navigation.search)
                }
            }
            .searchable(text: $navigation.search, isPresented: $navigation.searching, prompt: Text(L10n.text("查找功能")))

        } detail: {
            NavigationStack(path: $navigation.trail) {
                destination(navigation.selected.isEmpty ? session.homePath : navigation.selected)
                    .navigationDestination(for: String.self) { path in destination(path) }
                    .toolbar {
                        if !(navigation.trail.last ?? navigation.selected).hasPrefix("/services/edit") {
                            ToolbarItemGroup(placement: .primaryAction) {
                                Button { navigation.find() } label: { Label(L10n.text("查找功能"), systemImage: "magnifyingglass") }
                                    .accessibilityIdentifier("menu.search")
                                Button { navigation.revision += 1 } label: {
                                    Label(L10n.text("刷新"), systemImage: "arrow.clockwise")
                                        .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? 0 : navigation.revision)
                                }
                                .accessibilityIdentifier("menu.refresh")
                            }
                            #if os(iOS)
                            if #available(iOS 27.0, *) {
                                ToolbarItem(placement:.topBarPinnedTrailing) { accountMenu }.visibilityPriority(.high)
                            } else {
                                ToolbarItem(placement:.primaryAction) { accountMenu }
                            }
                            #else
                            ToolbarItem(placement:.primaryAction) { accountMenu }
                            #endif
                        }
                    }
            }
            .background { Color("Paper").ignoresSafeArea() }
        }
        .environmentObject(draft)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2, extraBounce: 0), value: navigation.searching)
        .onDisappear { draft.stopMonitoring() }
        .navigationSplitViewStyle(.balanced)
        .onAppear {
            if let path = navigation.deferred, session.canOpen(path) { navigation.show(path,parameters:navigation.deferredQuery) }
            else if navigation.selected.isEmpty || !session.canOpen(navigation.selected) { navigation.show(session.homePath) }
            navigation.deferred = nil
            navigation.deferredQuery.removeAll()
        }
        .sheet(isPresented: $navigation.account) {
            NavigationStack {
                AdminAccountView(session: session)
                    .toolbar { ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.text("完成")) { navigation.account = false }
                    } }
            }.managementSheet()
        }
        .confirmationDialog(L10n.text("退出登录"), isPresented: $confirmLogout, titleVisibility: .visible) {
            Button(L10n.text("退出登录"), role: .destructive) { Task { await session.logout() } }
            Button(L10n.text("取消"), role: .cancel) {}
        }
    }

    private var accountMenu: some View {
        Menu {
            Button { navigation.account = true } label: { Label(session.name.isEmpty ? L10n.text("我的账号") : session.name, systemImage: "person") }
            Picker(L10n.text("外观"), selection: $appearance) {
                Text(L10n.text("跟随系统")).tag("system")
                Text(L10n.text("浅色")).tag("light")
                Text(L10n.text("深色")).tag("dark")
            }
            Picker(L10n.text("语言"), selection: Binding(get: { L10n.store.preference }, set: { L10n.store.preference = $0 })) {
                ForEach(LanguagePreference.allCases) { Text($0.title).tag($0) }
            }
            Divider()
            Button(L10n.text("退出登录"), role: .destructive) { confirmLogout = true }
        } label: { Label(L10n.text("我的账号"), systemImage: "person.crop.circle") }
    }

    @ViewBuilder private func destination(_ path: String) -> some View {
        if path.isEmpty || path == "/access-denied" || !session.canOpen(path) {
            ContentUnavailableView(L10n.text("当前账号无此功能权限"), systemImage: "lock")
        } else {
            let items = session.groups.flatMap(\.items)
            let parent = items.first { $0.path == path || $0.pages.contains { $0.path == path } }
            let title = parent?.pages.first { $0.path == path }?.title ?? parent?.title ?? AdminRoutes.title(path, fallback:brandTitle)
            VStack(spacing: 0) {
                if let pages = parent?.pages, pages.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(pages) { page in
                                Button(L10n.lookup(page.title)) { navigation.show(page.path) }
                                    .managementTab(selected: page.path == path)
                            }
                        }.padding(.horizontal, 16).padding(.vertical, 9)
                    }.scrollIndicators(.hidden)
                }
                if path == "/marketing/rewards" && session.canOpen("/marketing/growth") {
                    HStack {
                        Spacer()
                        Button { navigation.show("/marketing/growth") } label: {
                            Label(L10n.text("成长体系"),systemImage:"leaf")
                        }.buttonStyle(.borderless)
                    }.padding(.horizontal,16)
                }
                Group {
                    if session.role == .temple && TempleDesk.handles(path) {
                        TempleDesk(session:session,path:path)
                    } else if path == "/dashboard" {
                        AdminDashboard(session: session)
                    } else if path == "/dashboard/boards" {
                        BoardReport(session:session)
                    } else if path == "/settings/account" || path == "/settings/role" || path.hasPrefix("/settings/accounts/") {
                        AdminUsersView(session: session, path: path)
                    } else if path == "/marketing/growth" || path == "/growth" {
                        GrowthDesk(session:session)
                    } else if path == "/commerce/categories" {
                        ProductCategories(session:session)
                    } else if path == "/audit/bracelets" {
                        BraceletModeration(session:session)
                    } else if CommerceRouting.matches(path) {
                        CommerceDesk(session:session,path:path)
                    } else if session.role == .temple && path == "/services" {
                        TempleServices(session:session, initial:navigation.parameters(for:path))
                    } else if session.role == .temple && (path == "/services/edit" || path.hasPrefix("/services/edit/")) {
                        let id = path == "/services/edit" ? "" : String(path.dropFirst("/services/edit/".count))
                        TempleServiceEditor(session:session,id:id) { _ in navigation.show("/services") }
                            #if os(iOS)
                            .navigationBarBackButtonHidden()
                            #endif
                    } else if path == "/schedules" {
                        ScheduleBoard(session: session, initial:navigation.parameters(for:path))
                    } else if path == "/settings/service-intentions" {
                        ServiceIntentions(session:session)
                    } else if path == "/commerce/logistics" {
                        LogisticsDesk(session:session, initial:navigation.parameters(for:path))
                    } else if ["/commerce/dashboard","/commerce/reports","/commerce"].contains(path) {
                        StoreReport(session:session, path:path)
                    } else if path == "/master/create" {
                        NewMasterView(session: session)
                    } else if path == "/ai" || path.hasPrefix("/ai/") {
                        AIWorkspace(session: session, path: path, initial:navigation.parameters(for:path))
                    } else if path == "/marketing/garden" {
                        GardenDesk(session: session)
                    } else {
                        ResourceDeck(session: session, path: path,parameters:navigation.parameters(for:path))
                    }
                }
                #if NATIVE_ADMIN_CHECK && DEBUG
                .onAppear { AdminProbe.appeared = path; AdminProbe.destination = path }
                #endif
                .id(path)
                .id(navigation.parameters(for:path))
                .transition(reduceMotion ? .identity : .opacity)
            }
            .background { Color("Paper").ignoresSafeArea() }
            .navigationTitle(L10n.lookup(parent?.pages.count ?? 0 > 1 ? (parent?.title ?? title) : title))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: path)
        }
    }
}

extension View {
    @ViewBuilder func managementTab(selected: Bool) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            if selected { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else if selected {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }

    func managementSheet() -> some View {
        #if os(macOS)
        frame(minWidth: 500, idealWidth: 610, minHeight: 440, idealHeight: 620)
        #else
        presentationDragIndicator(.visible)
        #endif
    }
}

enum CommerceRouting {
    static func matches(_ path:String) -> Bool {
        ["/commerce/products","/commerce/materials","/commerce/points-mall","/commerce/points-orders","/marketing/rewards"].contains(path)
        || path.hasPrefix("/commerce/products/edit") || path.hasPrefix("/commerce/materials/edit")
    }
}

enum AdminRoutes {
    static func parameters(_ link:URL) -> [String:String] {
        var values=[String:String]()
        for item in URLComponents(url:link,resolvingAgainstBaseURL:false)?.queryItems ?? [] {
            guard let raw=item.value, !raw.isEmpty, raw.count<=160 else { continue }
            switch item.name {
            case "page": if let n=Int(raw),(1...100000).contains(n) { values[item.name]=String(n) }
            case "size": if ["10","20","50","100"].contains(raw) { values[item.name]=raw }
            case "rating": if ["1","2","3","4","5"].contains(raw) { values[item.name]=raw }
            case "site","userId","roleId","categoryId":
                if let n = Int(raw), n > 0 { values[item.name] = String(n) }
            case "date","from","to","startTime","endTime":
                if raw.range(of: #"^[0-9]{4}-[0-9]{2}-[0-9]{2}$"#,options:.regularExpression) != nil,
                   PromotionChoice.time(raw) != nil { values[item.name]=raw }
            case "work": values[item.name] = raw
            case "status","filter","kind","order","templeId","masterId","templeCode","no","tab","mode",
                 "sourceKind","sourceId","masterCode","applicantType","tool","type","code","trackingNo",
                 "paymentStatus","method","result","targetType","actorId","platformStatus","shelfStatus",
                 "traditionCode","regionCode","beliefCode","bizType","targetAudience","category":
                if raw.range(of:#"^[A-Za-z0-9_-]{1,64}$"#,options:.regularExpression) != nil { values[item.name]=raw }
            case "q","keyword","action","name","sect","region": values[item.name]=raw
            default: continue
            }
        }
        return values
    }
    static func title(_ path:String, fallback:String) -> String {
        let titles = ["/marketing/growth":"成长体系","/master/create":"新增独立师傅","/master/detail/":"师傅详情",
                      "/temple/detail/":"寺院详情","/user/detail/":"用户资料","/commerce/dashboard":"商城工作台",
                      "/commerce/orders/":"商城订单详情","/commerce/diy-orders/":"手串订单详情","/commerce/returns/":"退货详情",
                      "/commerce/services/edit":"历史服务","/commerce/products/edit":"商品编辑","/commerce/materials/edit":"材料编辑",
                      "/settings/accounts/":"管理账号","/bookings/":"预约详情","/blessing-tasks/":"加持任务详情",
                      "/masters/edit":"法师档案","/services/edit":"服务设置"]
        return titles.first { path.hasPrefix($0.key) }?.value ?? fallback
    }

    static func canonical(_ path:String,role:AdminRole) -> String {
        if role == .temple { return path == "/team" ? "/settings" : path }
        switch path {
        case "/ai/operations","/ai/agent": return "/ai"
        case "/ai/connections","/ai/connections/knowledge","/settings/ai": return "/ai/connections/models"
        case "/commerce/services/edit": return "/commerce/services"
        default: return path
        }
    }
}
