import SwiftUI

@MainActor
enum BoardAnalytics {
    enum Board: String, Encodable {
        case platform, wish, diy, shop, ai, points
    }

    enum Placement: String, Encodable {
        case home, banner, navigation
    }

    enum Action: String, Encodable {
        case visit, show, click, design, save, product, cart
    }

    struct Event: Encodable {
        let id = UUID()
        let board: Board
        let action: Action
        let at = Int64(Date().timeIntervalSince1970 * 1_000)
        var placement: Placement? = nil
        var durationMs = 0
    }

    private struct Batch: Encodable {
        let client = "ios"
        let visitor: String
        let events: [Event]
    }

    private static let visitor: String = {
        let key = "board-analytics-visitor"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()
    private static var shown = Set<String>()
    private static var shownIdentity: UUID?
    private static var shownDay = day

    static var day: Int {
        Int((Date().timeIntervalSince1970 + 28_800) / 86_400)
    }

    static func board(for route: String?) -> Board? {
        guard let route, let root = route.split(separator: "/").dropFirst().first else { return nil }
        switch root {
        case "temples", "masters", "services", "intentions": return .wish
        case "diy": return .diy
        case "shop": return .shop
        case "ai": return .ai
        case "points", "rewards": return .points
        default: return nil
        }
    }

    static func send(_ events: [Event]) {
        guard !events.isEmpty else { return }
        let auth = AuthStore.shared
        let token = auth.isLoggedIn ? auth.accessToken : nil
        if auth.isLoggedIn && token == nil { return }
        let batch = Batch(visitor: token == nil ? visitor : "", events: events)
        guard let body = try? JSONEncoder().encode(batch) else { return }
        let url = APIClient.shared.baseURL.appendingPathComponent("users/analytics/events")
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        Task { _ = try? await URLSession.shared.data(for: request) }
    }

    static func action(_ board: Board, _ action: Action) {
        send([Event(board: board, action: action)])
    }

    static func entry(_ board: Board, _ placement: Placement, clicked: Bool = false) {
        let identity = AuthStore.shared.sessionID
        if shownIdentity != identity || shownDay != day {
            shown.removeAll()
            shownIdentity = identity
            shownDay = day
        }
        var events: [Event] = []
        if shown.insert(board.rawValue + ":" + placement.rawValue).inserted {
            events.append(Event(board: board, action: .show, placement: placement))
        }
        if clicked { events.append(Event(board: board, action: .click, placement: placement)) }
        send(events)
    }
}

private struct BoardVisit: ViewModifier {
    let board: BoardAnalytics.Board
    let action: BoardAnalytics.Action?
    @Environment(\.scenePhase) private var scene
    @ObservedObject private var auth = AuthStore.shared
    @State private var onScreen = false
    @State private var visit: BoardAnalytics.Event?
    @State private var started: TimeInterval = 0
    @State private var day = 0
    @State private var owner: UUID?

    func body(content: Content) -> some View {
        content
            .onAppear { onScreen = true; begin() }
            .onDisappear { finish(); onScreen = false }
            .onChange(of: scene) { _, phase in
                if phase == .active { begin() } else { finish() }
            }
            .onChange(of: auth.sessionID) { _, _ in finish(); begin() }
            .task(id: onScreen && scene == .active) {
                guard onScreen, scene == .active else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    guard !Task.isCancelled else { return }
                    if day != BoardAnalytics.day { finish(); begin() }
                    else { sample() }
                }
            }
    }

    private func begin() {
        guard onScreen, scene == .active, visit == nil else { return }
        let event = BoardAnalytics.Event(board: board, action: .visit)
        visit = event
        started = ProcessInfo.processInfo.systemUptime
        day = BoardAnalytics.day
        owner = auth.sessionID
        let events = action.map { [event, BoardAnalytics.Event(board: board, action: $0)] } ?? [event]
        BoardAnalytics.send(events)
    }

    private func sample() {
        guard var event = visit, board != .platform, owner == auth.sessionID else { return }
        event.durationMs = min(86_400_000, Int((ProcessInfo.processInfo.systemUptime - started) * 1_000))
        if event.durationMs > 0 { BoardAnalytics.send([event]) }
    }

    private func finish() {
        sample()
        visit = nil
    }
}

private struct BoardEntry: ViewModifier {
    let board: BoardAnalytics.Board
    let placement: BoardAnalytics.Placement
    let enabled: Bool
    @Environment(\.scenePhase) private var scene
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) { proxy in
                guard let scroll = proxy.bounds(of: .scrollView) else { return false }
                let rect = proxy.frame(in: .scrollView)
                let intersection = rect.intersection(CGRect(origin: .zero, size: scroll.size))
                return !intersection.isNull && intersection.width * intersection.height >= rect.width * rect.height / 2
                    && rect.width > 0 && rect.height > 0
            } action: { isVisible in
                visible = isVisible
                reportVisibility()
            }
            .onChange(of: scene) { _, _ in reportVisibility() }
            .onChange(of: enabled) { _, _ in reportVisibility() }
            .simultaneousGesture(TapGesture().onEnded {
                if enabled, scene == .active { BoardAnalytics.entry(board, placement, clicked: true) }
            })
    }

    private func reportVisibility() {
        if visible, enabled, scene == .active { BoardAnalytics.entry(board, placement) }
    }
}

extension View {
    func boardVisit(_ board: BoardAnalytics.Board, action: BoardAnalytics.Action? = nil) -> some View {
        modifier(BoardVisit(board: board, action: action))
    }

    @ViewBuilder
    func boardEntry(_ board: BoardAnalytics.Board?, placement: BoardAnalytics.Placement = .home, enabled: Bool = true) -> some View {
        if let board { modifier(BoardEntry(board: board, placement: placement, enabled: enabled)) }
        else { self }
    }
}
