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
        let language = await MainActor.run { ["zh-Hant":"zh-TW","en":"en"][L10n.store.resolved] ?? "zh-CN" }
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
        let seat: Int?
        var appearance: [String:Int] { ShifangLook.accepted(look) }
    }
    struct World: Decodable {
        struct Lamp: Decodable { let hall: Int; let expires: Int64 }
        let lights, tea, tiles, rings: Int?
        let hallLamps: [Lamp]?
        let wishes: [Int64]?
    }
    private struct Packet: Decodable {
        let kind: String
        let id, branch, incense: Int?
        let spawn: [String:Double]?
        let counts: [String:Int]?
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
    @Published private(set) var look = ShifangLook()
    @Published private(set) var equipped = [String:Int]()
    @Published private(set) var seat: Int?
    @Published private(set) var incense = 0
    @Published private(set) var occupancy = [String:Int]()
    @Published private(set) var displayRevision = 0
    @Published private(set) var exhibits = [ShifangExhibit]()
    private var owner = ""
    private var roomSite: Int?
    private var guest = true
    var dressed: [String:Int] { look.wire.merging(equipped) { _,remote in remote } }

    func wear(_ draft:ShifangLook) {
        look = draft
        draft.save(for:owner)
        send("idle")
    }

    func face(_ visitor:Visitor) {
        let delta = SIMD2<Double>(visitor.x,visitor.z) - position
        yaw = atan2(delta.x,delta.y)
    }

    func sit(_ hall:ShifangMaps.Point) {
        guard !guest, branch != nil else { return }
        let taken = Set(peers.compactMap(\.seat))
        guard let index = (0..<3).first(where: { !taken.contains(hall.id * 3 + $0) }) else {
            notice = L10n.text("本殿坐垫已满")
            return
        }
        let point = hall.cushion(index)
        position = point
        yaw = atan2(hall.x,hall.z)
        seat = hall.id * 3 + index
        send("sit")
    }

    func loadExhibits(site:Int) async {
        guard !guest,roomSite == site else { return }
        let account = owner
        do {
            let rows = try await ShifangExhibit.fetch(site)
            guard !Task.isCancelled, roomSite == site, owner == account else { return }
            if rows != exhibits { exhibits = rows }
        } catch {
            if !Task.isCancelled, roomSite == site, owner == account {
                exhibits = []
            }
        }
    }

    func offeringChanged(site:Int, order:String) async {
        displayRevision += 1
        var fields: [String:Any] = ["orderNo":order]
        fields["seat"] = seatKey
        do { let _:NativeSearchValue = try await ShifangAPI.request("refreshOffering",site:roomSite ?? site,fields) }
        catch { notice = L10n.text("供奉状态已变更，重新进入后同步展示。") }
    }

    private var ownID: Int?
    private var socket: URLSessionWebSocketTask?

    func close() {
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        position = SIMD2(0, -2)
        yaw = 0
        pose = "idle"
        seat = nil
        incense = 0
        equipped = [:]
        occupancy = [:]
        exhibits = []
        roomSite = nil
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
        self.guest = guest
        roomSite = site
        owner = guest ? "guest" : AuthStore.shared.userId
        look = ShifangLook.saved(for:owner)
        displayRevision += 1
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
                if let count = packet.incense { incense = count }
                if let attendance = packet.counts { occupancy = attendance }
                switch packet.kind {
                case "welcome":
                    branch = packet.branch
                    ownID = packet.id
                    seatKey = packet.seatKey
                    if let spawn = packet.spawn, let x = spawn["x"], let z = spawn["z"], position == SIMD2(0,-2) {
                        position = SIMD2(x,z)
                    }
                    send("idle")
                case "room":
                    let people = packet.people ?? []
                    if let own = people.first(where:{ $0.id == ownID }) {
                        let accepted = own.appearance
                        var gear = [String:Int]()
                        if accepted["brocade"] == 1 {
                            for key in ["brocade","outfit","color"] { gear[key] = accepted[key] }
                        }
                        if (accepted["beads"] ?? 0) > 4 { gear["beads"] = accepted["beads"] }
                        if (accepted["wood"] ?? 0) > 2 { gear["wood"] = accepted["wood"] }
                        gear["robe"] = accepted["robe"]
                        if gear != equipped { equipped = gear }
                    }
                    peers = people.filter { $0.id != ownID }
                case "refreshOffering": displayRevision += 1
                case "received": notice = L10n.text("已领到同伴的一杯茶")
                case "teaSent": notice = (packet.alias ?? L10n.text("同伴")) + L10n.text(" 已收到邀请")
                case "midnight": notice = L10n.text("新年好 · 第 108 声钟响")
                case "inviteTea": teaFrom = packet.alias
                case "teaThanks": notice = L10n.text("茶已收下")
                case "empty": notice = L10n.text("这杯茶刚好被领走了")
                case "teaUnavailable": notice = L10n.text("同伴暂时无法收茶")
                case "acceptedTea": notice = L10n.text("已收下茶")
                case "teaReturned": notice = L10n.text("已留给下一位")
                case "occupied":
                    send("idle")
                    notice = L10n.text("座位已被占用")
                case "catalog": notice = L10n.text("殿堂资料已更新，请重新进入。")
                default: break
                }
            }
        } catch {
            if !Task.isCancelled, roomSite == site {
                socket?.cancel(with:.goingAway,reason:nil)
                socket = nil
                branch = nil
                seatKey = nil
                seat = nil
                peers = []
                pose = "idle"
                notice = L10n.text("暂时无法加入同游，可继续观像。")
            }
        }
    }

    func move(to point: SIMD2<Double>, pose: String = "walk") {
        let change = point - position
        if change != .zero { yaw = atan2(change.x, change.y) }
        position = point
        send(pose)
    }

    func send(_ action: String, to: Int? = nil, hall: Int? = nil, gesture: Bool = false) {
        var body: [String: Any] = ["kind": action]
        if let to { body["to"] = to }
        if let hall { body["hall"] = hall }
        if gesture || ["walk", "bow", "greet", "bead", "wood", "wave", "sit", "idle", "carry"].contains(action) {
            if action != "sit" { seat = nil }
            pose = action
            body = ["kind":"move","pose":action,"x":position.x,"z":position.y,"yaw":yaw,"look":look.wire]
            if !guest { body["alias"] = look.alias; body["seat"] = seat }
        }
        if guest && !["walk","greet","bow","idle"].contains(action) { return }
        guard let socket else { return }
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        socket.send(.string(String(decoding: data, as: UTF8.self))) { [weak self, weak socket] error in
            if error != nil {
                Task { @MainActor in
                    if let socket, self?.socket === socket { self?.notice = L10n.text("同游已断开，请重新加入。") }
                }
            }
        }
    }
}
