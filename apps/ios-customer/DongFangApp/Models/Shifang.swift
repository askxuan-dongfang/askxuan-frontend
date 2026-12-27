import Foundation
import Combine

enum ShifangAPI {
    struct Reply<T: Decodable>: Decodable {
        let code: Int
        let data: T?
        let message: String?
    }
    struct Event: Decodable, Identifiable { let id, title, start: String; let capacity, registered: Int; let description: String? }
    struct Open: Decodable { let events: [Event] }
    struct Enrollment: Decodable, Identifiable { let id, title, start, alias, status: String }
    struct Person: Decodable, Identifiable { let id, alias: String }
    struct Circle: Decodable, Identifiable {
        let code, title, minute: String
        let site, count, today, days: Int
        var id: String { code }
    }
    struct Wish: Decodable, Identifiable {
        let id, kind, body: String
        let signature, status, gratitude: String?
        let finished, expires, blessings, blessed, mine: Int?
        let site: Int
    }
    struct Practice: Decodable {
        let totalDays, streak, longest: Int
        let totals: [String: Int]
        let equipped: [String: Int]
    }

    static var origin: URL {
        // The app's configured gateway includes /api/v1. The garden is hosted at the same origin.
        URL(string: "/", relativeTo: APIClient.shared.baseURL)!.absoluteURL
    }

    static func directory() async throws -> ShifangDirectory {
        let language = await MainActor.run { L10n.store.resolved == "zh-Hant" ? "zh-TW" : "zh-CN" }
        let url = origin.appending(path: "yunxiu/park/directory.json").appending(queryItems: [.init(name: "lang", value: language)])
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(ShifangDirectory.self, from: data)
    }

    static func request<T: Decodable>(_ action: String, site: Int, _ values: [String: Any] = [:]) async throws -> T {
        var request = URLRequest(url: origin.appending(path: "yunxiu/api"), timeoutInterval: 65)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(String(origin.absoluteString.dropLast()), forHTTPHeaderField: "Origin")
        var body = values
        body["site"] = site
        body["action"] = action
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data
        if action == "tour" {
            request.httpShouldHandleCookies = false
            (data, _) = try await URLSession.shared.data(for: request)
        } else {
            (data, _) = try await APIClient.shared.sessionData(for: request)
        }
        let reply = try JSONDecoder().decode(Reply<T>.self, from: data)
        guard reply.code == 0, let value = reply.data else {
            throw APIError.serverError(reply.code, reply.message ?? "暂时无法进入问玄·十方")
        }
        return value
    }
}

@MainActor
final class ShifangRoom: ObservableObject {
    struct Visitor: Decodable, Identifiable {
        let id: Int
        let alias: String
        let pose: String
        let x, z: Double
        let yaw: Double?
        let look: [String: NativeSearchValue]?
        var avatar: Int? { look?["avatar"]?.strings.first.flatMap(Int.init) }
    }
    struct World: Decodable {
        let lights, tea, tiles: Int?
    }
    private struct Packet: Decodable {
        let kind: String
        let id, branch: Int?
        let people: [Visitor]?
        let world: World?
        let alias, seatKey: String?
    }
    @Published private(set) var peers: [Visitor] = []
    @Published private(set) var branch: Int?
    @Published private(set) var world: World?
    @Published private(set) var seatKey: String?
    @Published var teaFrom: String?
    @Published var notice: String?
    @Published private(set) var position = SIMD2<Double>(0, -2)
    @Published private(set) var yaw: Double = 0
    @Published private(set) var pose = "idle"
    @Published var avatar = 0
    private var ownID: Int?
    private var socket: URLSessionWebSocketTask?

    func close() {
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        position = SIMD2(0, -2)
        pose = "idle"
        peers = []
        branch = nil
        ownID = nil
        seatKey = nil
        world = nil
        teaFrom = nil
    }

    func enter(site: Int, guest: Bool) async {
        struct Ticket: Decodable { let pass: String }
        close()
        notice = nil
        do {
            let ticket: Ticket = try await ShifangAPI.request(guest ? "tour" : "room", site: site, ["dressed": !guest])
            try Task.checkCancellation()
            var address = URLComponents(url: ShifangAPI.origin, resolvingAgainstBaseURL: false)!
            address.path = "/yunxiu/park/garden"
            address.scheme = address.scheme == "https" ? "wss" : "ws"
            address.queryItems = [.init(name: "site", value: String(site))]
            guard let url = address.url else { throw APIError.invalidURL }
            var request = URLRequest(url: url)
            request.setValue(String(ShifangAPI.origin.absoluteString.dropLast()), forHTTPHeaderField: "Origin")
            request.setValue("yunxiu, " + ticket.pass, forHTTPHeaderField: "Sec-WebSocket-Protocol")
            let connection = URLSession.shared.webSocketTask(with: request)
            socket = connection
            connection.resume()
            while !Task.isCancelled, socket === connection {
                let frame = try await connection.receive()
                guard !Task.isCancelled, socket === connection else { return }
                guard case let .string(text) = frame else { continue }
                let packet = try JSONDecoder().decode(Packet.self, from: Data(text.utf8))
                if let state = packet.world { world = state }
                switch packet.kind {
                case "welcome":
                    branch = packet.branch
                    ownID = packet.id
                    seatKey = packet.seatKey
                    send("idle")
                case "room": peers = (packet.people ?? []).filter { $0.id != ownID }
                case "inviteTea": teaFrom = packet.alias
                case "teaThanks": notice = "茶已收下"
                case "empty": notice = "这杯茶刚好被领走了"
                case "teaUnavailable": notice = "同伴暂时无法收茶"
                case "acceptedTea": notice = "已收下茶"
                case "teaReturned": notice = "已留给下一位"
                case "occupied": notice = "座位已被占用"
                case "catalog": notice = "殿堂资料已更新，请重新进入。"
                default: break
                }
            }
        } catch {
            if !Task.isCancelled {
                close()
                notice = "暂时无法加入同游，可继续观像。"
            }
        }
    }

    func move(to point: SIMD2<Double>, pose: String = "walk") {
        let change = point - position
        if change != .zero { yaw = atan2(change.x, change.y) }
        position = point
        send(pose)
    }

    func send(_ action: String, to: Int? = nil) {
        var body: [String: Any] = ["kind": action]
        if let to { body["to"] = to }
        if ["walk", "bow", "greet", "bead", "wood", "wave", "sit", "idle"].contains(action) {
            pose = action
            body = ["kind": "move", "pose": action, "x": position.x, "z": position.y, "yaw": yaw]
            if avatar > 0 { body["look"] = ["avatar": avatar] }
        }
        guard let socket else { return }
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        socket.send(.string(String(decoding: data, as: UTF8.self))) { [weak self] error in
            if error != nil { Task { @MainActor in self?.notice = "同游已断开，请重新加入。" } }
        }
    }
}
