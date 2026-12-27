import SwiftUI

/// A single WebView stays mounted across switches. Only its system tab bar
/// changes, so React's in-memory conversation, drafts and history stay intact.
struct PersonalContainer<Content: View>: View {
    private let session: PortalSession
    private let content: Content
    @ObservedObject private var navigation: PersonalNavigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var keyboardVisible = false

    init(session: PortalSession, @ViewBuilder content: () -> Content) {
        self.session = session
        self.content = content()
        self.navigation = session.personal
    }

    var body: some View {
        content.overlay(alignment: .bottom) {
            if let tabs = navigation.tabs, !keyboardVisible {
                PersonalTabBar(tabs: tabs, session: session)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: Int.self) { Int(ceil($0.size.height)) } action: { height in
                        guard height > 0 else { return }
                        session.run("window.askXuanPersonalTabs?.mounted(\(tabs.revision), \(height))")
                    }
                    .background {
                        // Fade scrolling content at the edge without covering the glass itself.
                        let paper = Color("Paper")
                        LinearGradient(colors: [paper.opacity(0), paper.opacity(reduceTransparency ? 1 : 0.76), paper],
                                       startPoint: .top, endPoint: .bottom)
                            .padding(.top, -22)
                            .allowsHitTesting(false)
                    }
                    .id(tabs.revision)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
    }
}

private struct PersonalTabBar: UIViewRepresentable {
    let tabs: PersonalNavigation.Tabs
    let session: PortalSession

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITabBar {
        // Leave the standard appearance intact for system glass and Reduce Transparency.
        let bar = UITabBar()
        bar.delegate = context.coordinator
        bar.accessibilityIdentifier = "personal.tabs"
        let hold = UILongPressGestureRecognizer(target: context.coordinator,
                                                action: #selector(Coordinator.showTools(_:)))
        hold.delegate = context.coordinator
        bar.addGestureRecognizer(hold)
        return bar
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView bar: UITabBar, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        let size = bar.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: max(44, size.height))
    }

    func updateUIView(_ bar: UITabBar, context: Context) {
        let coordinator = context.coordinator
        coordinator.owner = self
        bar.overrideUserInterfaceStyle = tabs.dark ? .dark : .light
        bar.tintColor = UIColor(named: "Jade")

        if bar.items?.map(\.accessibilityIdentifier) != tabs.items.map(\.path) {
            bar.items = tabs.items.enumerated().map { index, tab in
                let item = UITabBarItem(title: tab.title, image: UIImage(systemName: tab.symbol), tag: index)
                item.accessibilityIdentifier = tab.path
                return item
            }
        }
        guard let items = bar.items else { return }
        let tools = session.text("页面工具", "頁面工具", "Page tools")
        for (item, tab) in zip(items, tabs.items) {
            item.title = tab.title
            item.badgeValue = tab.badge.isEmpty ? nil : tab.badge
            item.accessibilityCustomActions = [
                UIAccessibilityCustomAction(name: tools) { [weak session] _ in
                    session?.presentTools()
                    return true
                }
            ]
        }
        let selected = items[tabs.selected]
        if bar.selectedItem !== selected { bar.selectedItem = selected }
    }

    @MainActor final class Coordinator: NSObject, UITabBarDelegate, UIGestureRecognizerDelegate {
        var owner: PersonalTabBar
        init(_ owner: PersonalTabBar) { self.owner = owner }

        func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
            if item.tag != owner.tabs.selected { UISelectionFeedbackGenerator().selectionChanged() }
            owner.session.run("window.askXuanPersonalTabs?.select(\(owner.tabs.revision), \(item.tag))")
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            !UILargeContentViewerInteraction.isEnabled && !UIAccessibility.isVoiceOverRunning
        }

        @objc func showTools(_ sender: UILongPressGestureRecognizer) {
            if sender.state == .began { owner.session.presentTools() }
        }
    }
}
