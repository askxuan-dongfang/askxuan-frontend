import SwiftUI
import WebKit

@main
struct AskXuanAdminApp: App {
    @StateObject private var session = AdminSession()
    @State private var showingFind = false

    var body: some Scene {
        Window(session.route.adminTitle, id: "workspace") {
            AdminPageView(session: session, showingFind: $showingFind)
                .appLanguage()
                .frame(minWidth: 660, minHeight: 480)
                .preferredColorScheme(session.appearance)
                .onAppear {
                    guard session.webView.url == nil, !session.loading else { return }
                    #if DEBUG
                    if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
                    #endif
                    session.home()
                }
                .onOpenURL { link in
                    if let url = session.route.destination(link) { session.load(url) }
                }
        }
        .defaultSize(width: 1360, height: 880)
        .windowToolbarStyle(.unifiedCompact)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appSettings) {
                Picker(L10n.text("语言"), selection: Binding(get: { L10n.store.preference }, set: session.updateLanguage)) {
                    ForEach(LanguagePreference.allCases) { language in
                        Text(verbatim: language.title).tag(language)
                    }
                }
                .pickerStyle(.menu)
            }
            CommandMenu(L10n.text("管理台")) {
                Button(L10n.text("后退")) { session.back() }
                    .keyboardShortcut("[").disabled(!session.canGoBack)
                Button(L10n.text("前进")) { session.forward() }
                    .keyboardShortcut("]").disabled(!session.canGoForward)
                Button(L10n.text("重新载入"), action: session.reload).keyboardShortcut("r")
                Button(L10n.text("返回后台首页"), action: session.home).keyboardShortcut("h", modifiers: [.command, .shift])
                Divider()
                WorkspaceMenu(navigation: session.navigation, choose: session.choose, search: session.searchMenu)
                Button(L10n.text("查找")) { showingFind = true }.keyboardShortcut("f")
                Divider()
                Button(L10n.text("放大")) { session.zoom(by: 0.1) }.keyboardShortcut("+")
                Button(L10n.text("缩小")) { session.zoom(by: -0.1) }.keyboardShortcut("-")
                Button(L10n.text("实际大小")) { session.webView.pageZoom = 1 }.keyboardShortcut("0")
                Button(L10n.text("打印当前页…"), action: session.printPage).keyboardShortcut("p")
            }
        }
    }
}

private struct WorkspaceMenu: View {
    @ObservedObject var navigation: ManagementNavigation
    let choose: (Int) -> Void
    let search: () -> Void

    var body: some View {
        if let menu = navigation.menu {
            Button(L10n.text("搜索") + menu.title, action: search).keyboardShortcut("k")
            if !menu.groups.isEmpty {
                Menu(menu.title) {
                    ForEach(menu.groups) { group in
                        if group.direct || group.items.isEmpty {
                            Button(group.title) { choose(group.id) }
                        } else {
                            Menu(group.title) {
                                ForEach(group.items) { item in
                                    Button { choose(item.id) } label: {
                                        if item.current {
                                            Label(item.title, systemImage: "checkmark")
                                        } else {
                                            Text(verbatim: item.title)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct AdminPageView: View {
    @ObservedObject var session: AdminSession
    @Binding var showingFind: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    private var paper: Color {
        scheme == .dark ? Color(red: 21/255, green: 30/255, blue: 32/255) : Color(red: 248/255, green: 246/255, blue: 239/255)
    }
    private var jade: Color {
        scheme == .dark ? Color(red: 133/255, green: 210/255, blue: 188/255) : Color(red: 33/255, green: 105/255, blue: 88/255)
    }
    private var retryButton: some View {
        Button(L10n.text("重新载入"), action: session.reload).controlSize(.large)
    }

    var body: some View {
        ZStack(alignment: .top) {
            AdminWebView(webView: session.webView, paper: paper)
            if session.loading {
                ProgressView(value: session.progress)
                    .progressViewStyle(.linear)
                    .accessibilityLabel(L10n.text("页面加载中"))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
            if let failure = session.failure {
                ContentUnavailableView {
                    Label(L10n.text("暂时无法打开\(session.route.adminTitle)"), systemImage: "wifi.exclamationmark")
                } description: {
                    Text(L10n.lookup(failure)).textSelection(.enabled)
                } actions: {
                    if #available(macOS 26.0, *), !reduceTransparency {
                        retryButton.buttonStyle(.glassProminent)
                    } else {
                        retryButton.buttonStyle(.borderedProminent)
                    }
                    Button(L10n.text("返回首页"), action: session.home).controlSize(.large)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(paper)
                .transition(.opacity)
            }
        }
        .background(paper)
        .tint(jade)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: session.loading)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: session.failure)
        .navigationTitle(session.route.adminTitle)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { session.back() } label: { Label(L10n.text("后退"), systemImage: "chevron.left") }
                    .help(L10n.text("后退")).disabled(!session.canGoBack)
                Button { session.forward() } label: { Label(L10n.text("前进"), systemImage: "chevron.right") }
                    .help(L10n.text("前进")).disabled(!session.canGoForward)
            }
            ToolbarItemGroup {
                Button(action: session.home) { Label(L10n.text("首页"), systemImage: "house") }
                    .help(L10n.text("返回后台首页"))
                Button(action: session.reload) { Label(L10n.text("重新载入"), systemImage: "arrow.clockwise") }
                    .help(L10n.text("重新载入"))
                Button { showingFind.toggle() } label: { Label(L10n.text("查找"), systemImage: "magnifyingglass") }
                    .help(L10n.text("查找"))
                    .popover(isPresented: $showingFind) { FindPage(webView: session.webView) }
                Menu {
                    Button(action: session.printPage) { Label(L10n.text("打印当前页…"), systemImage: "printer") }
                    Button(action: session.openInBrowser) { Label(L10n.text("在浏览器中打开"), systemImage: "safari") }
                } label: { Label(L10n.text("更多"), systemImage: "ellipsis") }
                .menuIndicator(.hidden)
                .help(L10n.text("更多"))
            }
        }
        .sheet(isPresented: Binding(get: { session.preview != nil }, set: { if !$0 { session.preview = nil } })) {
            if let preview = session.preview {
                AdminWebView(webView: preview, paper: paper)
                    .frame(minWidth: 540, idealWidth: 740, minHeight: 360, idealHeight: 520)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(L10n.text("完成")) { session.preview = nil }.keyboardShortcut(.cancelAction)
                        }
                    }
            }
        }
        .alert(L10n.text("下载"), isPresented: Binding(get: { session.downloadMessage != nil }, set: { if !$0 { session.downloadMessage = nil } })) {
            Button(L10n.text("好"), role: .cancel) { session.downloadMessage = nil }
        } message: { Text(L10n.lookup(session.downloadMessage ?? "")) }
    }
}

private struct FindPage: View {
    let webView: WKWebView
    @State private var query = ""
    @State private var notFound = false
    @FocusState private var focused: Bool

    private func find(backward: Bool) {
        guard !query.isEmpty else { return }
        let configuration = WKFindConfiguration()
        configuration.backwards = backward
        configuration.wraps = true
        webView.find(query, configuration: configuration) { result in notFound = !result.matchFound }
    }

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                TextField(L10n.text("查找"), text: $query)
                    .focused($focused)
                    .frame(width: 200)
                    .onSubmit { find(backward: false) }
                    .onChange(of: query) { notFound = false }
                ControlGroup {
                    Button { find(backward: true) } label: { Label(L10n.text("上一个"), systemImage: "chevron.up") }
                    Button { find(backward: false) } label: { Label(L10n.text("下一个"), systemImage: "chevron.down") }
                }
                .disabled(query.isEmpty)
            }
            if notFound { Text(L10n.text("当前筛选无结果")).foregroundStyle(.secondary) }
        }
        .padding(12)
        .onAppear { focused = true }
        .onDisappear { webView.find("") { _ in } }
    }
}

private struct AdminWebView: NSViewRepresentable {
    let webView: WKWebView
    let paper: Color
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ view: WKWebView, context: Context) { view.underPageBackgroundColor = NSColor(paper) }
}
