import SwiftUI
import WebKit

@main
struct PortalApp: App {
    @UIApplicationDelegateAdaptor(PortalNotifications.self) private var notifications
    @StateObject private var session = PortalSession(route: .configured)

    var body: some Scene {
        WindowGroup {
            PortalRoot(session: session, notifications: notifications)
                .tint(Color("Jade"))
                .preferredColorScheme(session.scheme)
                .onOpenURL(perform: session.open)
                .onAppear {
                    if session.role.isPersonal {
                        notifications.attach(to: session)
                    }
                    session.start()
                    #if PORTAL_CHECK && DEBUG && targetEnvironment(simulator)
                    Task { await SimulatorProbe.run(session) }
                    #endif
                }
        }
        .commands {
            CommandMenu("页面") {
                Button("页面工具", action: session.presentTools).keyboardShortcut("t", modifiers: [.command, .shift])
                Button("返回首页", action: session.home).keyboardShortcut("h", modifiers: [.command, .shift])
                Button("重新加载", action: session.reload).keyboardShortcut("r")
                Button("页内查找") { session.webView.findInteraction?.presentFindNavigator(showingReplace: false) }
                    .keyboardShortcut("f")
                Button("打印") { session.printPage(session.webView) }.keyboardShortcut("p")
            }
        }
    }
}

private struct WebContent: UIViewRepresentable {
    let view: WKWebView

    func makeUIView(context: Context) -> WKWebView { view }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

private struct PortalRoot: View {
    @ObservedObject var session: PortalSession
    let notifications: PortalNotifications
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pending: ToolsAction?
    @State private var windowHost = ""
    private var text: (String, String, String) -> String { session.text }

    var body: some View {
        ZStack {
            Color("Paper").ignoresSafeArea()
            if session.role.isPersonal {
                PersonalContainer(session: session) { WebContent(view: session.webView) }
            } else {
                ManagementContainer(session: session) { WebContent(view: session.webView) }
            }
            if session.failedURL != nil {
                failure
            } else if !session.ready {
                VStack(spacing: 20) {
                    Image("Brand").resizable().scaledToFit().frame(width: 108, height: 108)
                        .accessibilityLabel(session.role.title)
                    ProgressView().tint(Color("Jade"))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color("Paper"))
                .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if session.ready && session.loading && session.failedURL == nil {
                ProgressView(value: session.progress).progressViewStyle(.linear).allowsHitTesting(false)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: session.ready)
        .sheet(isPresented: $session.showingTools, onDismiss: performPendingAction) {
            PageTools(session: session, notifications: notifications, pending: $pending)
        }
        .sheet(item: $session.popup, onDismiss: { windowHost = "" }) { window in
            NavigationStack {
                WebContent(view: window.view)
                    .background(Color("Paper"))
                    .onReceive(window.view.publisher(for: \.url)) { url in
                        windowHost = window.kind == .checkout ? (url?.host ?? "") : ""
                    }
                    .navigationTitle(windowHost)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if #available(iOS 27.0, *) {
                            ToolbarItem(placement: .topBarPinnedTrailing) { closeWindow }
                                .visibilityPriority(.high)
                        } else {
                            ToolbarItem(placement: .confirmationAction) { closeWindow }
                        }
                    }
            }
            .presentationDetents([.large])
            .interactiveDismissDisabled(window.kind == .checkout)
        }
        .alert(text("文件下载失败", "檔案下載失敗", "Download failed"), isPresented: $session.downloadError) {
            Button(text("好","好","OK"), role: .cancel) {}
        }
    }

    private var closeWindow: some View {
        Button(text("关闭","關閉","Close"), systemImage: "xmark") { session.popup = nil }
            .accessibilityIdentifier("portal.closeWindow")
    }

    private var failure: some View {
        ContentUnavailableView {
            Label(text("页面暂时无法打开", "頁面暫時無法打開", "Page unavailable"),
                  systemImage: "wifi.exclamationmark")
                .foregroundStyle(Color("Ink"))
        } description: {
            Text(text("检查网络连接后再试。", "檢查網絡連線後再試。", "Check your connection and try again."))
        } actions: {
            if #available(iOS 26.0, *) {
                retry.buttonStyle(.glassProminent)
            } else {
                retry.buttonStyle(.borderedProminent)
            }
            Button(text("返回首页","返回首頁","Go home"), action: session.home)
        }
        .background(Color("Paper"))
    }

    private var retry: some View {
        Button(text("重新加载", "重新載入", "Try again"), systemImage: "arrow.clockwise", action: session.reload)
            .controlSize(.large)
            .accessibilityIdentifier("portal.retry")
    }

    private func performPendingAction() {
        defer { pending = nil }
        switch pending {
        case .back: session.back()
        case .forward: session.forward()
        case .reload: session.reload()
        case .home: session.home()
        case .find: session.webView.findInteraction?.presentFindNavigator(showingReplace: false)
        case .print: session.printPage(session.webView)
        case nil: break
        }
    }
}

private enum ToolsAction { case back, forward, reload, home, find, print }

private struct PageTools: View {
    @ObservedObject var session: PortalSession
    let notifications: PortalNotifications
    @Binding var pending: ToolsAction?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    private var text: (String, String, String) -> String { session.text }

    var body: some View {
        NavigationStack {
            List {
                if session.role.isPersonal {
                    Section {
                        HStack {
                            action(.back, "chevron.backward", text("后退", "後退", "Back")).disabled(!session.canGoBack)
                            Spacer()
                            action(.forward, "chevron.forward", text("前进", "前進", "Forward")).disabled(!session.canGoForward)
                            Spacer()
                            action(.home, "house", text("首页", "首頁", "Home"))
                            Spacer()
                            action(.reload, "arrow.clockwise", text("重新加载", "重新載入", "Reload"))
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                } else {
                    action(.home, "house", text("返回首页","返回首頁","Go home"))
                    action(.reload, "arrow.clockwise", text("重新加载","重新載入","Reload"))
                }
                Section {
                    HStack {
                        Button(text("缩小", "縮小", "Zoom out"), systemImage: "textformat.size.smaller") { zoom(-1) }
                            .labelStyle(.iconOnly).disabled(session.pageZoom <= 0.8)
                        Spacer()
                        Button(session.pageZoom.formatted(.percent.precision(.fractionLength(0)))) { session.pageZoom = 1 }
                            .monospacedDigit()
                            .contentTransition(reduceMotion ? .identity : .numericText())
                            .accessibilityHint(text("恢复默认大小","恢復預設大小","Reset zoom"))
                        Spacer()
                        Button(text("放大", "放大", "Zoom in"), systemImage: "textformat.size.larger") { zoom(1) }
                            .labelStyle(.iconOnly).disabled(session.pageZoom >= 2)
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.large)
                    .sensoryFeedback(.selection, trigger: session.pageZoom)
                    action(.find, "doc.text.magnifyingglass", text("页内查找","頁內尋找","Find on page"))
                        .accessibilityIdentifier("portal.find")
                    action(.print, "printer", text("打印","列印","Print"))
                    if let url = session.webView.url.flatMap(session.route.shareablePage) {
                        ShareLink(item: url) {
                            Label(text("分享链接", "分享連結", "Share link"), systemImage: "square.and.arrow.up")
                        }
                    }
                }
                if session.role.isPersonal { PortalNotificationButton(notifications: notifications) }
            }
            .scrollContentBackground(.hidden)
            .background(Color("Paper"))
            .navigationTitle(text("页面工具","頁面工具","Page tools"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(text("完成","完成","Done"), systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(460), .large])
        .presentationDragIndicator(.visible)
    }

    private func action(_ value: ToolsAction, _ icon: String, _ label: String) -> some View {
        Button {
            pending = value
            dismiss()
        } label: {
            Label(label, systemImage: icon).frame(minWidth: 44, minHeight: 44)
        }
    }

    private func zoom(_ delta: Int) {
        let percent = Int((session.pageZoom * 10).rounded()) + delta
        withAnimation(reduceMotion ? nil : .snappy) { session.pageZoom = Double(percent) / 10 }
    }
}
