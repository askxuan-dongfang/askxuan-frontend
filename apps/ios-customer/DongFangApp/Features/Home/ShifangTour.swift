import SwiftUI
import SceneKit
import AVFoundation
import simd

struct ShifangMaps: Decodable {
    struct Visitor: Decodable, Identifiable {
        let id: Int
        let name, country: String
    }
    struct Point: Decodable, Identifiable {
        let id: Int
        let title: String
        let x, z: Double
        var location: SIMD2<Double> { [x,z] }
        var entrance: SIMD2<Double> {
            location - simd_normalize(location) * (id == 8 ? 3.1 : 1.8)
        }
    }
    struct Tour: Decodable {
        let site, avatar: Int
        let points: [Point]
        let reading: [String]

        func walkable(_ position: SIMD2<Double>) -> Bool {
            guard simd_length(position) <= 21.8 else { return false }
            return !points.contains { point in
                let location = point.location
                if point.id < 6 {
                    let normal = simd_normalize(location)
                    let depth = simd_dot(location - position, normal)
                    let lateral = abs(position.x * normal.y - position.y * normal.x)
                    return abs(depth) < 3.2 && lateral < 3.75 && !(lateral < 1.25 && depth >= 1.05)
                }
                return simd_distance(location, position) < (point.id == 8 ? 2.85 : point.id == 13 ? 0.12 : 1.05)
            }
        }
    }

    let visitors: [Visitor]
    let tours: [Tour]
    static let data: Self? = {
        guard let url = Bundle.main.url(forResource: "Shifang", withExtension: "json"),
              let raw = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: raw)
    }()
}

struct ShifangTour: View {
    let map: ShifangMaps.Tour
    let places: [ShifangPlace]
    @ObservedObject var room: ShifangRoom
    let visit: (ShifangPlace) -> Void
    @ObservedObject private var auth = AuthStore.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("shifang.avatar") private var avatar = 0
    @State private var overview = false
    @State private var selected: ShifangMaps.Point?
    @State private var traveling: Task<Void, Never>?
    @State private var reading = false
    @State private var notice = ""

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(map.points) { point in
                        if point.id >= 6 || places.contains(where: { $0.hall == point.id }) {
                            Button(title(point)) { go(point) }.buttonStyle(.bordered)
                        }
                    }
                }.padding(.horizontal)
            }
            CourtyardDisplay(map: map, places: places, room: room, overview: overview, reduced: reduceMotion,
                             choose: go, walk: { walk(towards: $0) })
                .overlay(alignment: .topTrailing) {
                    Button { overview.toggle() } label: {
                        Label(L10n.lookup(overview ? "跟随视角" : "全景"), systemImage: overview ? "figure.walk" : "map")
                            .labelStyle(.iconOnly).frame(width: 44, height: 44)
                            .background(.regularMaterial, in: Circle())
                    }.padding()
                }
                .overlay(alignment: .bottomLeading) { controls.padding(14) }
                .accessibilityLabel(L10n.text("庭院"))
                .accessibilityHint(L10n.text("点选殿堂，或使用方向按钮移动"))
            if !notice.isEmpty {
                Text(notice).font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
            }
            if let selected {
                destinations(selected)
            } else {
                Text(L10n.text("轻点地面行走，选择殿堂观像。")).font(.footnote).foregroundStyle(.secondary)
            }
            HStack {
                Button(L10n.text("合掌"), systemImage: "hands.clap") { pose("greet") }
                Spacer()
                Button(L10n.text("礼拜"), systemImage: "figure.mind.and.body") { pose("bow") }
                Spacer()
                Button(L10n.text("诵读"), systemImage: "book") { reading = true }
            }.font(AppTypography.body).padding()
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("游览庭院"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(L10n.text("返回")) { dismiss() } }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker(L10n.text("装束"), selection: $avatar) {
                        Text(L10n.text("随地区")).tag(0)
                        ForEach(ShifangMaps.data?.visitors ?? []) { option in
                            Text(option.country + " · " + option.name).tag(option.id)
                        }
                    }
                } label: { Label(L10n.text("装束"), systemImage: "tshirt") }
            }
        }
        .onChange(of: avatar, initial: true) { _, value in
            room.avatar = value
            room.send("idle")
        }
        .onDisappear { traveling?.cancel(); room.send("idle") }
        .sheet(isPresented: $reading) { ShifangReading(map: map) }
        .confirmationDialog(room.teaFrom.map { $0 + " 请你喝茶" } ?? "",
                            isPresented: Binding(get: { room.teaFrom != nil }, set: { if !$0 { room.teaFrom = nil } }),
                            titleVisibility: .visible) {
            Button(L10n.text("收下")) { room.send("acceptTea") }
            Button(L10n.text("留给下一位")) { room.send("returnTea") }
        }
    }

    @ViewBuilder private func destinations(_ point: ShifangMaps.Point) -> some View {
        if point.id < 6 {
            ForEach(places.filter { $0.hall == point.id }) { place in
                Button(place.title + " · " + place.name) { visit(place) }.buttonStyle(.borderedProminent)
            }
        } else if point.id == 9 {
            HStack {
                Button(L10n.text("奉茶")) { room.send("tea") }.disabled(!auth.isLoggedIn)
                Button(L10n.text("领茶 · \(room.world?.tea ?? 0)")) { room.send("drink") }.disabled(!auth.isLoggedIn)
                if !room.peers.isEmpty && auth.isLoggedIn {
                    Menu(L10n.text("请同伴喝茶")) {
                        ForEach(room.peers) { peer in
                            Button(peer.alias) { room.send("offerTea", to: peer.id) }
                        }
                    }
                }
            }.buttonStyle(.bordered)
        } else if let action = [6:"bell", 11:"tile", 12:"tile", 14:"lamp", 15:"incense"][point.id] {
            let label = ["bell":"敲钟","tile":"添瓦","lamp":"点灯","incense":"上香"][action] ?? point.title
            Button(L10n.lookup(label)) { room.send(action) }.buttonStyle(.bordered).disabled(!auth.isLoggedIn || room.branch == nil)
        } else {
            Text(title(point)).font(AppTypography.body)
        }
    }

    private var controls: some View {
        VStack(spacing: 0) {
            arrow("上", "chevron.up", [0,-1])
            HStack(spacing: 0) {
                arrow("左", "chevron.left", [-1,0])
                arrow("下", "chevron.down", [0,1])
                arrow("右", "chevron.right", [1,0])
            }
        }
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
    }

    private func arrow(_ title: String, _ symbol: String, _ direction: SIMD2<Double>) -> some View {
        Button { walk(towards: room.position + direction * 1.5) } label: {
            Image(systemName: symbol).frame(width: 44, height: 44)
        }.accessibilityLabel(L10n.lookup(title))
    }

    private func title(_ point: ShifangMaps.Point) -> String {
        point.id < 6 ? places.first { $0.hall == point.id }?.title ?? point.title : point.title
    }

    private func go(_ point: ShifangMaps.Point) {
        traveling?.cancel()
        selected = point
        room.move(to: point.entrance, pose: "idle")
        notice = ""
    }

    private func walk(towards point: SIMD2<Double>) {
        traveling?.cancel()
        selected = nil
        notice = ""
        let start = room.position
        let steps = max(1, Int(ceil(simd_distance(point, start) / 0.44)))
        traveling = Task {
            for step in 1...steps {
                guard !Task.isCancelled else { return }
                let next = start + (point - start) * (Double(step) / Double(steps))
                guard map.walkable(next) else { notice = L10n.text("前方有障碍，请换个方向。"); break }
                if !reduceMotion || step == steps { room.move(to: next) }
                if !reduceMotion { do { try await Task.sleep(for: .milliseconds(95)) } catch { return } }
            }
            room.send("idle")
        }
    }

    private func pose(_ key: String) {
        traveling?.cancel()
        room.send(key)
        traveling = Task {
            do { try await Task.sleep(for: .milliseconds(1750)) } catch { return }
            room.send("idle")
        }
    }
}

private struct ShifangReading: View {
    let map: ShifangMaps.Tour
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var index: Int?
    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(map.reading.enumerated()), id: \.offset) { i, line in
                    Button {
                        let track = (map.site == 22 ? "prayer-" : "heart-") + String(i) + ".mp3"
                        player?.pause()
                        player = AVPlayer(url: ShifangAPI.origin.appending(path: "yunxiu/park/recitation/" + track))
                        player?.play()
                        index = i
                    } label: {
                        Label(line, systemImage: index == i ? "speaker.wave.2" : "play.circle")
                            .font(AppTypography.body)
                    }
                }
            }
            .workspaceTitle(L10n.lookup(map.site == 22 ? "平安祈愿文" : "心经节选"))
            .toolbar { Button(L10n.text("完成")) { dismiss() } }
        }.onDisappear { player?.pause() }
    }
}

private struct CourtyardDisplay: UIViewRepresentable {
    let map: ShifangMaps.Tour
    let places: [ShifangPlace]
    @ObservedObject var room: ShifangRoom
    let overview: Bool
    let reduced: Bool
    let choose: (ShifangMaps.Point) -> Void
    let walk: (SIMD2<Double>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        context.coordinator.build(view)
        return view
    }
    func updateUIView(_ view: SCNView, context: Context) { context.coordinator.update(self) }

    @MainActor
    final class Coordinator: NSObject {
        var parent: CourtyardDisplay
        let scene = SCNScene()
        let camera = SCNNode()
        var visitors = [Int: SCNNode]()
        var looks = [Int: String]()
        var cache = [String: SCNGeometry]()
        var viewed: SIMD2<Double>?
        var overhead = false

        init(_ parent: CourtyardDisplay) { self.parent = parent }

        func build(_ view: SCNView) {
            let tap = UITapGestureRecognizer(target: self, action: #selector(touched(_:)))
            view.addGestureRecognizer(tap)
            view.scene = scene
            scene.background.contents = UIColor(red: 0.79, green: 0.86, blue: 0.83, alpha: 1)
            camera.camera = SCNCamera()
            camera.camera?.zNear = 0.05
            camera.camera?.zFar = 105
            camera.camera?.fieldOfView = 49
            scene.rootNode.addChildNode(camera)
            view.pointOfView = camera
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = 500
            scene.rootNode.addChildNode(ambient)
            let sun = SCNNode()
            sun.light = SCNLight()
            sun.light?.type = .directional
            sun.light?.intensity = 920
            sun.position = SCNVector3(6,12,8)
            sun.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(sun)
            let ground = part(SCNCylinder(radius: 22.5, height: 0.4), "C7C5AE", at: [0,-0.21,0], parent: scene.rootNode)
            ground.name = "ground"
            for i in -6...6 {
                let stone = part(SCNBox(width: 2.3, height: 0.05, length: 1.92, chamferRadius: 0.03),
                                 "E2DAC4", at: [0,0,Float(i)*2], parent: scene.rootNode)
                stone.name = "ground"
            }
            for i in 0..<42 {
                let angle = Float(i) * 2 * .pi / 42
                let trunk = SCNNode()
                trunk.position = SCNVector3(cos(angle)*21.6,0,sin(angle)*21.6)
                scene.rootNode.addChildNode(trunk)
                part(SCNCylinder(radius: 0.18, height: 2.3), "774F3F", at: [0,1,0], parent: trunk)
                let leaf = part(SCNSphere(radius: 1.25), i % 3 == 0 ? "5B7656" : "3C6553", at: [0,2.4,0], parent: trunk)
                leaf.scale.y = 1 + Float(i % 4) * 0.16
            }
            for point in parent.map.points {
                if point.id < 6 && !parent.places.contains(where: { $0.hall == point.id }) { continue }
                let site = SCNNode()
                site.name = "place-\(point.id)"
                site.position = SCNVector3(Float(point.x), 0, Float(point.z))
                site.eulerAngles.y = Float(atan2(-point.x, -point.z))
                scene.rootNode.addChildNode(site)
                switch point.id {
                case 0..<6:
                    pavilion(site)
                    if let location = parent.places.first(where: { $0.hall == point.id }) {
                        Task { [weak site] in
                            let mesh = await Task.detached(priority: .utility) { ShifangSculpture.mesh(location.model) }.value
                            guard let site, let mesh else { return }
                            let figure = SCNNode(geometry: mesh)
                            figure.position = SCNVector3(0, 1.54, 0)
                            figure.scale = SCNVector3(2.27,2.27,2.27)
                            site.addChildNode(figure)
                        }
                    }
                case 7:
                    part(SCNCylinder(radius: 0.32, height: 3.2), "68482F", at: [0,1.55,0], parent: site)
                    part(SCNSphere(radius: 1.65), "47745A", at: [0,3.35,0], parent: site)
                    for i in 0..<12 {
                        let angle = Float(i) * .pi / 6
                        part(SCNCylinder(radius: 0.14, height: 0.36), "CA5139",
                             at: [sin(angle)*1.57,2.88 + 0.2 * Float(i%3),cos(angle)*1.57], parent: site)
                    }
                case 8: part(SCNCylinder(radius: 2.85, height: 0.12), "528A86", at: [0,0,0], parent: site)
                case 9, 12, 13:
                    site.scale = SCNVector3(0.56,0.74,0.56)
                    pavilion(site)
                case 10:
                    for i in 0...4 {
                        let radius = CGFloat(1.25) - CGFloat(i)*0.18
                        part(SCNCylinder(radius: radius*0.62, height: 0.7), "AD714B",
                             at: [0,0.35 + Float(i)*0.93,0], parent: site)
                        part(SCNCone(topRadius: radius*0.35, bottomRadius: radius, height: 0.46), "28483D",
                             at: [0,0.83 + Float(i)*0.93,0], parent: site)
                    }
                default:
                    part(SCNCylinder(radius: 0.85, height: 0.42), "8A8777", at: [0,0.2,0], parent: site)
                    part(SCNCylinder(radius: 0.53, height: 1.1), "AB6841", at: [0,0.96,0], parent: site)
                    part(SCNSphere(radius: 0.36), "DCAB62", at: [0,1.58,0], parent: site)
                }
            }
        }

        private func pavilion(_ site: SCNNode) {
            part(SCNBox(width: 6.3, height: 0.34, length: 4.6, chamferRadius: 0.05), "988E7E", at: [0,0.2,0], parent: site)
            for x: Float in [-2.5,2.5] {
                for z: Float in [-1.6,1.6] {
                    part(SCNCylinder(radius: 0.17, height: 3.0), "9F4832", at: [x,1.78,z], parent: site)
                    part(SCNCylinder(radius: 0.26, height: 0.19), "C39855", at: [x,2.94,z], parent: site)
                }
            }
            for i in 0...1 {
                let roof = SCNCone(topRadius: 1.38, bottomRadius: 4.8, height: 1.13)
                roof.radialSegmentCount = 4
                let edge = part(roof, "284D45", at: [0,3.65 + Float(i)*0.8,0], parent: site)
                edge.eulerAngles.y = .pi / 4
                edge.scale = i == 0 ? SCNVector3(1.12,1,0.84) : SCNVector3(0.83,0.87,0.59)
            }
            part(SCNCylinder(radius: 0.1, height: 3.5), "DAA85B", at: [0,5.05,0], parent: site).eulerAngles.z = .pi/2
        }

        @discardableResult private func part(_ shape: SCNGeometry, _ color: String, at point: SIMD3<Float>,
                                              parent: SCNNode) -> SCNNode {
            let material = SCNMaterial()
            material.diffuse.contents = UIColor(Color(hex: color))
            shape.materials = [material]
            let node = SCNNode(geometry: shape)
            node.simdPosition = point
            parent.addChildNode(node)
            return node
        }

        @objc private func touched(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? SCNView else { return }
            let hit = view.hitTest(gesture.location(in: view), options: [:])
            for result in hit {
                var node: SCNNode? = result.node
                while let current = node {
                    if let name = current.name, name.hasPrefix("place-"), let id = Int(name.dropFirst(6)),
                       let point = parent.map.points.first(where: { $0.id == id }) {
                        parent.choose(point)
                        return
                    }
                    if current.name == "ground" {
                        parent.walk([Double(result.worldCoordinates.x), Double(result.worldCoordinates.z)])
                        return
                    }
                    node = current.parent
                }
            }
        }

        func update(_ owner: CourtyardDisplay) {
            parent = owner
            let state = owner.room
            let first = viewed == nil
            if viewed != state.position || owner.overview != overhead {
                overhead = owner.overview
                viewed = state.position
                let x = Float(state.position.x)
                let z = Float(state.position.y)
                SCNTransaction.begin()
                SCNTransaction.animationDuration = owner.reduced || first ? 0 : 0.13
                if overhead {
                    camera.position = SCNVector3(0, 67, 8)
                    camera.look(at: SCNVector3Zero)
                } else {
                    camera.position = SCNVector3(x, 4.2, z + 6.7)
                    camera.look(at: SCNVector3(x, 1, z - 2))
                }
                SCNTransaction.commit()
            }
            let ids = Set(state.peers.map(\.id) + [0])
            for key in visitors.keys.filter({ !ids.contains($0) }) {
                visitors.removeValue(forKey: key)?.removeFromParentNode()
                looks.removeValue(forKey: key)
            }
            updateActor(0, point: state.position, angle: state.yaw, pose: state.pose, avatar: state.avatar)
            for peer in state.peers {
                updateActor(peer.id, point: [peer.x,peer.z], angle: peer.yaw ?? 0, pose: peer.pose, avatar: peer.avatar ?? 0)
            }
        }

        private func updateActor(_ id: Int, point: SIMD2<Double>, angle: Double, pose: String, avatar: Int) {
            let look = (1...8).contains(avatar) ? avatar : parent.map.avatar
            let joined = pose == "greet" || pose == "bow"
            let signature = "\(look)-\(joined)"
            if looks[id] != signature {
                visitors.removeValue(forKey: id)?.removeFromParentNode()
                let body = SCNNode()
                for name in joined ? ["greet"] : ["body","armL","armR","footL","footR"] {
                    let key = "pilgrim-\(look)-\(name)"
                    if cache[key] == nil { cache[key] = ShifangSculpture.mesh(key) }
                    let part = SCNNode(geometry: cache[key])
                    part.name = name
                    if name.hasPrefix("arm") {
                        part.pivot = SCNMatrix4MakeTranslation(0,-0.18,0)
                        part.position.y = -0.18
                    }
                    body.addChildNode(part)
                }
                body.scale = SCNVector3(1.7,1.7,1.7)
                body.position = SCNVector3(Float(point.x), 0.88, Float(point.y))
                scene.rootNode.addChildNode(body)
                visitors[id] = body
                looks[id] = signature
            }
            guard let visitor = visitors[id] else { return }
            SCNTransaction.begin()
            SCNTransaction.animationDuration = parent.reduced ? 0 : 0.11
            visitor.position = SCNVector3(Float(point.x), 0.88, Float(point.y))
            visitor.eulerAngles.y = Float(angle)
            SCNTransaction.commit()
            guard !parent.reduced else { return }
            if pose == "walk" {
                for part in visitor.childNodes where part.actionKeys.isEmpty {
                    let side: CGFloat = part.name?.hasSuffix("L") == true ? 1 : -1
                    if part.name?.hasPrefix("arm") == true {
                        part.runAction(.repeatForever(.sequence([
                            .rotateTo(x:side*0.48, y:0,z:0,duration:0.21),
                            .rotateTo(x:-side*0.48, y:0,z:0,duration:0.42),
                            .rotateTo(x:0,y:0,z:0,duration:0.21)
                        ])), forKey: "walk")
                    } else if part.name?.hasPrefix("foot") == true {
                        part.runAction(.repeatForever(.sequence([
                            .moveBy(x:0,y:0.035,z:-side*0.067,duration:0.21),
                            .moveBy(x:0,y:-0.035,z:side*0.067,duration:0.21),
                            .moveBy(x:0,y:0.035,z:side*0.067,duration:0.21),
                            .moveBy(x:0,y:-0.035,z:-side*0.067,duration:0.21)
                        ])), forKey: "walk")
                    }
                }
            } else {
                for part in visitor.childNodes where part.action(forKey: "walk") != nil {
                    part.removeAction(forKey: "walk")
                    part.eulerAngles.x = 0
                    if part.name?.hasPrefix("foot") == true { part.position = SCNVector3Zero }
                }
                if pose == "bow", let body = visitor.childNodes.first, body.action(forKey: "bow") == nil {
                    body.runAction(.sequence([.rotateBy(x: 0.52,y:0,z:0,duration:0.75),
                                              .rotateBy(x:-0.52,y:0,z:0,duration:0.75)]), forKey:"bow")
                }
            }
        }
    }
}
