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
        func cushion(_ index: Int) -> SIMD2<Double> {
            let normal = simd_normalize(location)
            let scaled = id == 0 ? 1.14 : 0.87
            let offset = [0.0,-1.0,1.0][index] * min(1.15,1.13 * scaled)
            return location - normal * (1.4 * scaled) + SIMD2(normal.y,-normal.x) * offset
        }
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
    @State private var wardrobe = false
    @AppStorage("shifang.overview") private var overview = false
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
                        Label(overview ? L10n.text("跟随视角") : L10n.text("全景"), systemImage: overview ? "figure.walk" : "map")
                            .labelStyle(.iconOnly).frame(width: 44, height: 44)
                            .shifangGlass(in: Circle())
                    }.padding()
                }
                .overlay(alignment: .bottomLeading) { controls.padding(14) }
                .accessibilityLabel(L10n.text("庭院"))
                .accessibilityHint(L10n.text("点选殿堂，或使用方向按钮移动"))
            if let status = room.notice {
                Button { room.notice = nil } label: { Label(L10n.lookup(status),systemImage:"xmark.circle") }
                    .font(.footnote).padding(.horizontal)
            }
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
                Button { wardrobe = true } label: { Label(L10n.text("装束"), systemImage:"tshirt") }
            }
            ToolbarItem(placement:.primaryAction) {
                Menu {
                    if let branch = room.branch {
                        Text(L10n.text("\(branch) 房 · \(room.peers.count + 1) 人同游"))
                        Text(L10n.text("灯 \(room.world?.lights ?? 0) · 香 \(room.incense) · 瓦 \(room.world?.tiles ?? 0)"))
                    }
                    ForEach(room.peers) { peer in
                        Menu(peer.alias) {
                            Button(L10n.text("合掌问候")) {
                                room.face(peer)
                                pose("greet")
                            }
                            if auth.isLoggedIn, let tea = map.points.first(where:{ $0.id == 9 }) {
                                Button(L10n.text("去茶亭")) { go(tea) }
                            }
                        }
                    }
                    if room.peers.isEmpty { Text(L10n.text("暂无同游香客")) }
                } label: { Label(L10n.text("同游香客"),systemImage:"person.2") }
            }
        }
        .sheet(isPresented:$wardrobe) { ShifangWardrobe(map:map,room:room) }
        .sensoryFeedback(.selection,trigger:selected?.id)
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
            HStack {
                if auth.isLoggedIn && room.branch != nil {
                    Button(room.seat == nil ? L10n.text("入座") : L10n.text("起身")) {
                        traveling?.cancel()
                        if room.seat == nil { room.sit(point) } else { room.send("idle") }
                    }.buttonStyle(.bordered)
                    Button(L10n.text("点灯")) { room.send("lamp",hall:point.id) }.buttonStyle(.bordered)
                }
            }
            ForEach(places.filter { $0.hall == point.id }) { place in
                Button(place.title + " · " + place.name) { visit(place) }.buttonStyle(.borderedProminent)
            }
        } else if point.id == 9 {
            HStack {
                Button(L10n.text("奉茶")) { room.send("tea"); pose("tea") }.disabled(!auth.isLoggedIn)
                Button(L10n.text("领茶 · \(room.world?.tea ?? 0)")) { room.send("drink") }.disabled(!auth.isLoggedIn)
                if !room.peers.isEmpty && auth.isLoggedIn {
                    Menu(L10n.text("请同伴喝茶")) {
                        ForEach(room.peers) { peer in
                            Button(peer.alias) { room.send("offerTea", to: peer.id); pose("tea") }
                        }
                    }
                }
            }.buttonStyle(.bordered).disabled(room.branch == nil)
        } else if let action = [6:"bell", 11:"tile", 12:"tile", 14:"lamp", 15:"incense"][point.id] {
            let label = ["bell":"敲钟","tile":"添瓦","lamp":"点灯","incense":"上香"][action] ?? point.title
            Button(L10n.lookup(label)) {
                room.send(action)
                if action == "incense" || action == "tile" { pose(action == "tile" ? "carry" : action) }
            }.buttonStyle(.bordered).disabled(!auth.isLoggedIn || room.branch == nil)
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
        .shifangGlass(in: RoundedRectangle(cornerRadius:24))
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
        room.send(key,gesture:true)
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
            .workspaceTitle(map.site == 22 ? L10n.text("平安祈愿文") : L10n.text("心经节选"))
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
        let actors = ShifangActorFactory()
        var exhibitIDs = [String]()
        var hallLights = [Int]()
        var viewed: SIMD2<Double>?
        var overhead = false
        lazy var style = CourtStyle(parent.map.site)
        lazy var contact = style.contact()

        init(_ parent: CourtyardDisplay) { self.parent = parent }

        func build(_ view: SCNView) {
            let tap = UITapGestureRecognizer(target: self, action: #selector(touched(_:)))
            view.addGestureRecognizer(tap)
            view.scene = scene
            scene.background.contents = style.color(0xD7E8E3)
            scene.fogColor = style.color(0xCBDFD9)
            scene.fogDensityExponent = 1.3
            camera.camera = SCNCamera()
            camera.camera?.zNear = 0.05
            camera.camera?.zFar = 105
            camera.camera?.fieldOfView = 49
            scene.rootNode.addChildNode(camera)
            view.pointOfView = camera
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = 570
            scene.rootNode.addChildNode(ambient)
            let sun = SCNNode()
            sun.light = SCNLight()
            sun.light?.type = .directional
            sun.light?.intensity = 920
            sun.position = SCNVector3(6,12,8)
            sun.look(at: SCNVector3Zero)
            scene.rootNode.addChildNode(sun)
            let ground = SCNNode(geometry:SCNPlane(width:45,height:45))
            let paving = SCNMaterial()
            paving.diffuse.contents = style.paving(parent.map.points)
            paving.diffuse.maxAnisotropy = 4
            paving.diffuse.mipFilter = .linear
            ground.geometry?.materials = [paving]
            ground.eulerAngles.x = -.pi/2
            ground.name = "ground"
            scene.rootNode.addChildNode(ground)
            scene.rootNode.addChildNode(style.greenery())
            let main = style.hall(main:true,open:false)
            let sideHall = style.hall(main:false,open:false)
            let kiosk = style.hall(main:false,open:true)
            for point in parent.map.points {
                if point.id < 6 && !parent.places.contains(where: { $0.hall == point.id }) { continue }
                let site = SCNNode()
                site.name = "place-\(point.id)"
                site.position = SCNVector3(Float(point.x), 0, Float(point.z))
                site.eulerAngles.y = Float(atan2(-point.x, -point.z))
                scene.rootNode.addChildNode(site)
                switch point.id {
                case 0..<6:
                    site.addChildNode((point.id == 0 ? main:sideHall).clone())
                    for index in 0..<3 {
                        let p = point.cushion(index)
                        let cushion = part(SCNCylinder(radius:0.42,height:0.08),"BC7D40",
                                           at:[Float(p.x),0.41,Float(p.y)],parent:scene.rootNode)
                        cushion.name = site.name
                    }
                    if let location = parent.places.first(where: { $0.hall == point.id }) {
                        Task { [weak site] in
                            let mesh = await Task.detached(priority: .utility) { ShifangSculpture.mesh(location.model) }.value
                            guard let site, let mesh else { return }
                            let figure = SCNNode(geometry: mesh)
                            figure.position = SCNVector3(0, 1.775, -0.23)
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
                    site.addChildNode(kiosk.clone())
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
                scene.fogStartDistance = overhead ? 76:22
                scene.fogEndDistance = overhead ? 108:48
                viewed = state.position
                let x = Float(state.position.x)
                let z = Float(state.position.y)
                SCNTransaction.begin()
                SCNTransaction.animationDuration = owner.reduced || first ? 0 : 0.13
                if overhead {
                    camera.position = SCNVector3(0, 67, 8)
                    camera.look(at: SCNVector3Zero)
                } else if let hall = owner.map.points.first(where:{ $0.id < 6 && simd_distance($0.location,state.position) < 2.4 }) {
                    let normal = simd_normalize(hall.location)
                    camera.position = SCNVector3(x-Float(normal.x)*5.6, 2.72, z-Float(normal.y)*5.6)
                    camera.look(at:SCNVector3(Float(hall.x),1.35,Float(hall.z)))
                } else {
                    camera.position = SCNVector3(x, 4.28, z + 6.97)
                    camera.look(at: SCNVector3(x, 1.13, z - 2))
                }
                SCNTransaction.commit()
            }
            let ids = Set(state.peers.map(\.id) + [0])
            for key in visitors.keys.filter({ !ids.contains($0) }) {
                visitors.removeValue(forKey: key)?.removeFromParentNode()
                looks.removeValue(forKey: key)
            }
            let motionChanged = actors.reduced != parent.reduced
            actors.reduced = parent.reduced
            updateActor(0,point:state.position,angle:state.yaw,pose:state.pose,look:state.dressed)
            for peer in state.peers {
                updateActor(peer.id,point:[peer.x,peer.z],angle:peer.yaw ?? 0,pose:peer.pose,look:peer.appearance)
            }
            updateDisplays(state,refresh:motionChanged)
        }

        // Heights only: server movement, seating and collision coordinates stay in the original XZ plane.
        private func floor(at point: SIMD2<Double>) -> Float {
            for hall in parent.map.points where hall.id < 6 {
                let normal = simd_normalize(hall.location)
                let depth = simd_dot(hall.location-point,normal)
                let offset = abs(point.x*normal.y-point.y*normal.x)
                guard abs(depth) <= 3.25, offset <= 1.72 else { continue }
                if abs(depth) <= 2.33 {
                    let seated = (0..<3).contains { simd_distance(point,hall.cushion($0)) <= 0.425 }
                    return seated ? 0.45:0.37
                }
                if depth > 0 { return depth < 2.64 ? 0.28:depth < 2.94 ? 0.19:0.10 }
            }
            return 0
        }

        private func updateActor(_ id:Int, point:SIMD2<Double>, angle:Double, pose:String, look:[String:Int]) {
            let signature = look.keys.sorted().map { "\($0)=\(look[$0] ?? 0)" }.joined() + pose + String(parent.reduced)
            let location = SCNVector3(Float(point.x),floor(at:point),Float(point.y))
            if looks[id] != signature {
                let body = actors.make(look,regional:parent.map.avatar,pose:pose)
                let node = SCNNode()
                let shade = SCNNode(geometry:contact)
                shade.eulerAngles.x = -.pi/2
                shade.position = SCNVector3(-0.08,0.012,-0.04)
                node.addChildNode(shade)
                body.position.y = -body.boundingBox.min.y * body.scale.y
                node.addChildNode(body)
                let previous = visitors.removeValue(forKey:id)
                node.position = previous?.presentation.position ?? location
                node.eulerAngles.y = previous?.presentation.eulerAngles.y ?? Float(angle)
                previous?.removeFromParentNode()
                scene.rootNode.addChildNode(node)
                visitors[id] = node
                looks[id] = signature
            }
            guard let visitor = visitors[id] else { return }
            SCNTransaction.begin()
            SCNTransaction.animationDuration = parent.reduced ? 0 : 0.11
            visitor.position = location
            visitor.simdOrientation = simd_quatf(angle:Float(angle),axis:[0,1,0])
            SCNTransaction.commit()
        }

        private func updateDisplays(_ state: ShifangRoom,refresh:Bool) {
            let ids = state.exhibits.map { $0.id }
            let lamps = (state.world?.hallLamps ?? []).map(\.hall)
            guard refresh || exhibitIDs != ids || lamps != hallLights else { return }
            exhibitIDs = ids
            hallLights = lamps
            for hall in parent.map.points where hall.id < 6 {
                guard let site = scene.rootNode.childNode(withName:"place-\(hall.id)",recursively:false) else { continue }
                site.childNode(withName:"display",recursively:false)?.removeFromParentNode()
                let display = SCNNode()
                display.name = "display"
                site.addChildNode(display)
                var items = state.exhibits.filter { $0.hall == hall.id }.map(\.category)
                items += lamps.filter { $0 == hall.id }.map { _ in "lamp" }
                for (i,kind) in items.prefix(16).enumerated() {
                    let x:Float = (i % 2 == 0 ? -1:1) * (1.49 + Float(i / 2 % 4) * 0.28)
                    let z = 0.6 + Float(i / 8) * 0.58
                    let h:Float = 1.03
                    if i % 8 < 2 {
                        let center:Float = i % 2 == 0 ? -1.91:1.91
                        part(SCNBox(width:1.21,height:0.52,length:0.48,chamferRadius:0.04),"753E32",
                             at:[center,0.63,z],parent:display)
                    }
                    switch kind {
                    case "memory":
                        part(SCNBox(width:0.21,height:0.43,length:0.09,chamferRadius:0.03),"412E29",
                             at:[x,h+0.07,z],parent:display)
                        part(SCNBox(width:0.04,height:0.26,length:0.012,chamferRadius:0),"FFDA80",
                             at:[x,h+0.08,z+0.05],parent:display)
                    case "incense":
                        part(SCNCylinder(radius:0.12,height:0.16),"A88955",at:[x,h-0.05,z],parent:display)
                        for j in -1...1 {
                            part(SCNCylinder(radius:0.009,height:0.38),"D85533",at:[x+Float(j)*0.03,h+0.18,z],parent:display)
                        }
                    case "offering":
                        part(SCNSphere(radius:0.125),"DD9663",at:[x,h,z],parent:display)
                    default:
                        let flame = part(SCNSphere(radius:0.12),kind == "lantern" ? "DD4224":"E09432",at:[x,h,z],parent:display)
                        flame.scale.y = 1.24
                        flame.geometry?.firstMaterial?.emission.contents = UIColor.orange.withAlphaComponent(0.46)
                        if !parent.reduced {
                            flame.runAction(.repeatForever(.sequence([.fadeOpacity(to:0.65,duration:0.88),.fadeIn(duration:0.88)])))
                        }
                    }
                }
            }
        }
    }
}

extension View {
    @ViewBuilder func shifangGlass<S: Shape>(in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(),in: shape)
        } else {
            background(.regularMaterial,in: shape)
        }
    }
}

// A single vertex-colour mesh per hall or landscape section keeps the native
// tap targets separate while sharing a draw call across the small carvings.
private typealias CourtPoint = SIMD3<Float>

private final class CourtMesh {
    private struct Vertex {
        var p, n, rgb: CourtPoint
    }
    private var vertices: [Vertex] = []
    private var indices: [UInt32] = []
    private var colors: [Int:CourtPoint] = [:]

    func face(_ a:CourtPoint, _ b:CourtPoint, _ c:CourtPoint, _ d:CourtPoint, _ tint:Int) {
        let n = simd_cross(b-a,c-a)
        guard simd_length_squared(n) > 1e-11 else { return }
        if colors[tint] == nil {
            func linear(_ value:Int) -> Float { pow(Float(value & 255) / 255,2.2) }
            colors[tint] = CourtPoint(linear(tint >> 16),linear(tint >> 8),linear(tint))
        }
        let normal = simd_normalize(n)
        let color = colors[tint]!
        let i = UInt32(vertices.count)
        vertices.append(.init(p:a,n:normal,rgb:color))
        vertices.append(.init(p:b,n:normal,rgb:color))
        vertices.append(.init(p:c,n:normal,rgb:color))
        vertices.append(.init(p:d,n:normal,rgb:color))
        indices.append(contentsOf:[i,i+1,i+2,i,i+2,i+3])
    }

    func box(_ center:CourtPoint,_ size:CourtPoint,_ color:Int) {
        let h = size * 0.5
        for i in 0..<3 {
            var x = CourtPoint.zero, y = CourtPoint.zero, z = CourtPoint.zero
            x[i] = h[i]
            y[(i+1)%3] = h[(i+1)%3]
            z[(i+2)%3] = h[(i+2)%3]
            let front = center + z
            let back = center - z
            face(front-x-y, front+x-y, front+x+y, front-x+y,color)
            face(back+x-y, back-x-y, back-x+y, back+x+y,color)
        }
    }

    // Round beams are drawn between their actual mounting points, including
    // where the upturned roof corners meet the ridge.
    func beam(_ start:CourtPoint, _ end:CourtPoint, _ radius:Float, _ color:Int, top:Float? = nil, sides:Int = 6) {
        let axis = simd_normalize(end-start)
        let reference:CourtPoint = abs(axis.y) < 0.96 ? [0,1,0] : [0,0,1]
        let x = simd_normalize(simd_cross(axis,reference))
        let y = simd_cross(axis,x)
        var previous = x
        for i in 1...sides {
            let a = Float(i) * 2 * .pi / Float(sides)
            let next = x * cos(a) + y * sin(a)
            face(start+previous*radius, start+next*radius, end+next*(top ?? radius), end+previous*(top ?? radius), color)
            previous = next
        }
    }

    func post(_ p:CourtPoint,_ height:Float,_ radius:Float,_ color:Int, top:Float? = nil, sides:Int = 8) {
        let offset = CourtPoint(0,height/2,0)
        beam(p-offset,p+offset,radius,color,top:top,sides:sides)
    }

    func oval(_ p:CourtPoint,_ radius:CourtPoint,_ color:Int) {
        for i in 0..<7 {
            let a = Float(i) * 2 * .pi / 7
            let b = Float(i+1) * 2 * .pi / 7
            let l = CourtPoint(cos(a),0,sin(a))*radius
            let r = CourtPoint(cos(b),0,sin(b))*radius
            let h = CourtPoint(0,radius.y,0)
            let u = h * 0.63
            face(p+l, p+l*0.78+u, p+r*0.78+u, p+r,color)
            face(p+l*0.78+u, p+h, p+r*0.78+u, p+r*0.78+u,color)
            face(p+l, p+r, p-h, p-h,color)
        }
    }

    func node() -> SCNNode {
        let data = vertices.withUnsafeBytes { Data($0) }
        func source(_ semantic:SCNGeometrySource.Semantic,_ offset:Int) -> SCNGeometrySource {
            SCNGeometrySource(data:data,semantic:semantic,vectorCount:vertices.count,usesFloatComponents:true,
                              componentsPerVector:3,bytesPerComponent:4,dataOffset:offset,dataStride:MemoryLayout<Vertex>.stride)
        }
        let geometry = SCNGeometry(sources:[source(.vertex,0),source(.normal,16),source(.color,32)],
                                   elements:[SCNGeometryElement(indices:indices,primitiveType:.triangles)])
        let finish = SCNMaterial()
        finish.lightingModel = .lambert
        finish.isDoubleSided = true
        finish.diffuse.contents = UIColor.white
        geometry.materials = [finish]
        return SCNNode(geometry:geometry)
    }
}

private struct CourtStyle {
    let region: Int
    let pillar, roof, beam, rib, gold, shade, flower: Int

    init(_ site:Int) {
        let index = min(6,max(0,site-22))
        region = index
        pillar = site == 22 ? 0x893122 : [0xA53C2C,0x783C27,0xB0412E,0xFFECCF,0x93322A,0xAC5E42,0x603521][index]
        roof = [0x254B48,0x3D444E,0x32495C,0x9E3A22,0x82382D,0xA45134,0x514B48][index]
        beam = [0x284B41,0x583323,0x226758,0x934025,0x643728,0x78452C,0x544136][index]
        rib = [0x527777,0x6D7582,0x5B7482,0xEEB05D,0xB05249,0xE59A66,0x736E6D][index]
        gold = [0xE7BD72,0xCF8B49,0xDFAE62,0xF3C551,0xE6C67C,0xEABB62,0xCEAD70][index]
        shade = [0xFF9A41,0xFFF1CB,0xFF7956,0xFFF3CB,0xEF6342,0xEC9264,0xF4C98B][index]
        flower = [0xEB9788,0xDB6140,0xE79191,0xF6B146,0xE17469,0xF6AE4E,0xD98F62][index]
    }

    private func roofTiles(_ mesh:CourtMesh,_ base:Float,_ width:Float,_ depth:Float,_ rise:Float) {
        let lift:Float = region == 1 ? 0.16 : region == 3 ? 0.55 : 0.37
        let cols = width > 3 ? 32:22
        for side:Float in [-1,1] {
            func tile(_ j:Int,_ row:Int) -> CourtPoint {
                let t = 2 * Float(j) / Float(cols) - 1
                let u = Float(row)/5
                let edge = t*t*t*t
                let x = t * width * (0.65+0.35*u)
                let height = rise * pow(1-u,1.48) + lift*edge*(0.48+0.52*u*u)
                return [x,base+height,depth*side*u]
            }
            for j in 0..<cols {
                for row in 0..<5 {
                    let a = tile(j,row), b = tile(j,row+1)
                    let c = tile(j+1,row+1), d = tile(j+1,row)
                    if side > 0 { mesh.face(a,b,c,d,roof) } else { mesh.face(a,d,c,b,roof) }
                    mesh.beam(a,b,0.036,rib,sides:4)
                    if j == cols-1 { mesh.beam(c,d,0.074,gold,sides:4) }
                    if j == 0 || j == cols-1 {
                        let near = j == 0 ? a:d, far = j == 0 ? b:c
                        let edge = CourtPoint(near.x,base-0.06,near.z)
                        let end = CourtPoint(far.x,base-0.06,far.z)
                        mesh.face(near,far,end,edge,beam)
                        mesh.beam(near,far,0.065,gold)
                    }
                }
                let edge = tile(j,5), end = tile(j+1,5)
                let below = CourtPoint(0,0.15,0)
                mesh.face(edge,edge-below,end-below,end,beam)
                mesh.beam(edge-below,end-below,0.037,gold,sides:4)
                mesh.beam(edge,end,0.068,rib)
                let a = tile(j,0), b = tile(j+1,0)
                mesh.beam(a,b,0.143,roof)
                mesh.beam(a+[0,0.122,0],b+[0,0.122,0],0.045,gold,sides:4)
                if j%2 == 0 { mesh.oval(edge+[0,-0.067,side*0.05],[0.052,0.052,0.043],gold) }
            }
            for j in [0,cols] {
                let e = tile(j,5)
                let tip = e + CourtPoint(j == 0 ? -0.15:0.15,region == 3 ? 0.48:0.18,side*0.09)
                mesh.beam(e,tip,0.077,gold,top:0.012)
            }
        }
    }

    func hall(main:Bool,open:Bool) -> SCNNode {
        let m = CourtMesh()
        m.box([0,0.15,0],[6.72,0.30,4.6],0x8B8176)
        m.box([0,0.32,0],[6.85,0.10,4.66],0xD5BA96)
        for i in 0..<3 {
            let h = 0.091 * Float(i+1)
            let z = 3.08 - Float(i)*0.30
            m.box([0,h/2,z],[3.43,h,0.32],0xC8BBA9)
            m.box([0,h,z+0.12],[3.46,0.03,0.095],0xE7DACA)
        }
        for dir:Float in [-1,1] {
            let x = dir * 2.55
            for j in 0..<4 {
                let offset = dir * (1.84 + 0.44*Float(j))
                m.box([offset,0.63,2.15],[0.093,0.58,0.11],pillar)
                m.oval([offset,0.95,2.15],[0.078,0.092,0.078],gold)
            }
            m.box([x,0.84,2.15],[1.52,0.092,0.145],beam)
            m.box([x,0.58,2.15],[1.48,0.064,0.12],pillar)
            for postX in [dir*1.67,dir*3.03] {
                for z:Float in [-1.78,1.76] {
                    m.box([postX,0.46,z],[0.43,0.19,0.43],0x9A8D7C)
                    if region > 4 { m.box([postX,1.78,z],[0.29,2.5,0.29],pillar) }
                    else { m.post([postX,1.78,z],2.55,0.145,pillar,sides:12) }
                    for y:Float in [0.59,0.68,2.82,2.95] { m.post([postX,y,z],0.061,0.17,gold) }
                    for j in 0..<3 {
                        let f = Float(j)
                        m.box([postX,3.01+0.104*f,z+dir*0.012],[0.39+f*0.22,0.112,0.46+f*0.23],j == 1 ? gold:beam)
                    }
                }
            }
            let lamp:CourtPoint = [dir*2.35,2.55,2.17]
            m.post(lamp+[0,0.38,0],0.51,0.018,gold)
            m.oval(lamp,[0.224,0.331,0.224],shade)
            for s:Float in [-1,1] { m.post(lamp+[0,0.26*s,0],0.075,0.145,beam) }
            m.post(lamp-[0,0.395,0],0.26,0.044,0xBF4633)
            if open { continue }
            m.box([dir*2.34,1.78,0.49],[1.55,2.80,0.16],beam)
            m.box([dir*2.34,1.87,0.60],[1.2,1.92,0.10],region == 1 ? 0xECDABC:0xD29458)
            for j in -3...3 {
                m.box([dir*2.34+Float(j)*0.183,1.87,0.67],[0.045,1.94,0.055],pillar)
                m.box([dir*2.34,1.87+Float(j)*0.301,0.674],[1.24,0.055,0.06],pillar)
            }
            for j in -1...1 {
                let p:CourtPoint = [dir*2.34,1.87+Float(j)*0.602,0.722]
                for side:Float in [-1,1] {
                    m.beam(p-[0,0.24,0],p+[side*0.214,0,0],0.028,gold,sides:4)
                    m.beam(p+[0,0.24,0],p+[side*0.214,0,0],0.028,gold,sides:4)
                }
            }
        }
        if !open {
            m.box([0,1.83,-1.93],[6.27,2.93,0.19],0x6B2C24)
            for i in -12...12 {
                m.box([Float(i)*0.243,1.83,-1.814],[0.035,2.91,0.068],0x913C2B)
            }
            for i in 0..<48 {
                let a = Float(i)*Float.pi/24, b = Float(i+1)*Float.pi/24
                let mid:CourtPoint = [0,1.86,-1.69]
                let p = CourtPoint(sin(a),cos(a),0), q = CourtPoint(sin(b),cos(b),0)
                m.face(mid,mid+p*1.34,mid+q*1.34,mid+q*1.34,0xA9502C)
                for r:Float in [1.14,1.28,1.35] {
                    let c = mid+CourtPoint(0,0,0.04)
                    m.beam(c+p*r,c+q*r,0.018,gold,sides:4)
                }
            }
            m.box([0,0.47,-0.23],[2.89,0.20,1.42],beam)
            m.box([0,0.603,-0.23],[2.94,0.075,1.46],gold)
        }
        m.box([0,3.29,0],[6.95,0.20,4.63],beam)
        m.box([0,3.185,2.32],[6.95,0.069,0.15],gold)
        for j in -12...12 {
            m.box([Float(j)*0.281,3.31,2.44],[0.095,0.14,0.71],j%3==0 ? gold:pillar)
        }
        if region >= 5 {
            for i in 0..<4 {
                let f = Float(i)
                m.box([0,3.51+f*0.298,0],[7.45-f*1.05,0.32,5.52-f*0.85],i%2==0 ? roof:beam)
                m.box([0,3.44+f*0.298,0],[7.65-f*1.05,0.074,5.72-f*0.85],i%2==0 ? gold:rib)
                if region == 5 {
                    for j in -3...3 {
                        m.oval([Float(j)*(1.0-f*0.14),3.60+f*0.298,2.73-f*0.425],[0.24,0.185,0.13],0xDA9053)
                    }
                }
            }
            m.oval([0,4.62,0],[1.09,0.642,1.09],rib)
            m.post([0,5.24,0],0.41,0.16,gold,top:0.02)
        } else {
            let split = main && region != 1
            roofTiles(m,3.49,3.97,2.89,split ? 0.88:1.34)
            if split {
                m.box([0,4.16,0],[4.62,0.61,2.29],beam)
                m.box([0,4.14,0],[4.67,0.068,2.36],gold)
                roofTiles(m,4.42,2.85,1.68,0.73)
            }
        }
        return m.node()
    }
}

private extension CourtStyle {
    func greenery() -> SCNNode {
        let mesh = CourtMesh()
        for i in 0..<48 {
            let a = Float(i)*Float.pi/24, b = Float(i+1)*Float.pi/24
            let p = CourtPoint(sin(a),0,cos(a)), q = CourtPoint(sin(b),0,cos(b))
            let left = p * 22.38, right = q * 22.38
            let h:CourtPoint = [0,1.39,0]
            mesh.face(left,left+h,right+h,right,0xCEC2AD)
            mesh.post(left+h*0.5,1.54,0.12,pillar)
            mesh.beam(left+h,right+h,0.19,roof)
            if i%2 == 0 {
                let hill = p * (36 + Float(i%5)*2)
                mesh.oval(hill,[10,Float(4+i%7),8],i%3==0 ? 0x719B8A:0x8CAB9C)
            }
            let c = p * (20.3+Float((i*3)%5)*0.31)
            let scale:Float = 0.72+0.123*Float(i*5%7)
            mesh.beam(c,c+[0.10,2.73*scale,0],0.16,0x664A35,top:0.09)
            if i%3 != 0 && region < 3 {
                for j in 0..<4 {
                    let r = (1.05-Float(j)*0.186)*scale
                    let at = c+CourtPoint(0,2.46+Float(j)*0.87,0)*scale
                    mesh.post(at,2.04*scale,r,[0x254F48,0x315F50,0x3D745D,0x669069][j],top:0.04)
                }
            } else {
                let tropical = [3,5,6].contains(region) && i%2 == 0
                let leaf = [0x286455,0x477D5C,0x689A65]
                for j in 0..<(tropical ? 9:6) {
                    let angle = Float(j)*2.4
                    let d = CourtPoint(cos(angle),0,sin(angle))
                    let base = c+CourtPoint(0.08,2.02*scale,0)
                    let tip = base + (d*1.12 + CourtPoint(0,0.4+Float(j%4)*0.37,0))*scale
                    let tint = i%4 == 0 ? (j%2 == 0 ? flower:0xF6BD9D) : leaf[j%3]
                    if tropical {
                        let top = base+CourtPoint(0,0.81*scale,0)
                        let axis = d * scale
                        let tangent = CourtPoint(-d.z,0,d.x) * (0.29*scale)
                        let mid = top + axis + CourtPoint(0,0.46,0)
                        mesh.face(top,mid+tangent,top+axis*2,mid-tangent,leaf[j%3])
                    } else {
                        mesh.beam(base,tip,0.092,0x744B35,top:0.049)
                        mesh.oval(tip,CourtPoint(1.24,0.86,1.18)*scale,tint)
                        mesh.oval(tip+[0.34,0.52,0.25],CourtPoint(0.83,0.57,0.8)*scale,tint)
                    }
                }
            }
        }
        // Low plantings and lanterns frame the central path without creating new collision zones.
        for side:Float in [-1,1] {
            for i in 0..<14 {
                let z = -4.1-Float(i)*0.691
                let x = side * (2.84+0.39*sin(Float(i)*1.61))
                let h = 0.29+Float(i%4)*0.059
                mesh.oval([x,0.12,z],[0.69,h,0.67],i%3==0 ? 0x47745C:0x669055)
                mesh.oval([x+side*0.74,0.14,z+0.13],[0.63,h+0.21,0.71],i%3==0 ? 0x68975A:0x355F47)
                for j in 0..<3 {
                    mesh.oval([x+0.17*Float(j-1),h+0.079,z-0.082*Float(j)],[0.076,0.07,0.079],j==1 ? 0xFDE2AE:flower)
                }
            }
            for z:Float in [-5.62,-10.37] {
                let x = side*2.54
                mesh.box([x,0.25,z],[0.62,0.48,0.62],0x948F7B)
                mesh.post([x,0.71,z],0.59,0.172,0xBBB59F)
                mesh.box([x,1.02,z],[0.56,0.14,0.56],beam)
                mesh.box([x,1.29,z],[0.35,0.46,0.35],shade)
                for t:Float in [-0.187,0.187] {
                    for u:Float in [-0.187,0.187] { mesh.box([x+t,1.28,z+u],[0.044,0.48,0.044],beam) }
                }
                mesh.post([x,1.64,z],0.281,0.449,roof,top:0.053,sides:4)
                mesh.oval([x,1.82,z],[0.068,0.101,0.068],gold)
            }
        }
        return mesh.node()
    }

    func color(_ hex:Int,alpha:CGFloat=1) -> UIColor {
        UIColor(red:CGFloat(hex >> 16)/255,green:CGFloat((hex >> 8)&255)/255,blue:CGFloat(hex&255)/255,alpha:alpha)
    }

    func image(_ size:CGFloat,_ draw:(CGContext)->Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size:CGSize(width:size,height:size),format:format).image { draw($0.cgContext) }
    }

    // Bake the joints, inlaid central rosette and fixed shadows into a single native texture.
    func paving(_ points:[ShifangMaps.Point]) -> UIImage {
        let stones = [
            [0xCCC8BE,0xC9C5BD,0xD4D0C7,0xD0CCC2],[0xCCC7BB,0xDDD8CA,0xD2C9BD,0xCFC7C0],
            [0xBEBFC1,0xC6C8C8,0xCCCBC9,0xD0D2D3],[0xDAD4CC,0xD7D3CB,0xE3DBD5,0xDFD9D1],
            [0xC9B197,0xC9B8AC,0xD3C3AC,0xDCC3B2],[0xC78767,0xD69876,0xDB9D7E,0xCE8866],
            [0x848992,0x818490,0x878B90,0x838387]
        ][region]
        let edge = [0x56716A,0x896450,0x557771,0xAC8652,0x884C3A,0x884C36,0x545C65][region]
        return image(1536) { c in
            c.translateBy(x:768,y:768)
            c.scaleBy(x:1536/45,y:1536/45)
            func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ tint:Int) {
                c.setFillColor(color(tint).cgColor)
                c.fill(CGRect(x:x,y:y,width:w,height:h))
            }
            rect(-23,-23,46,46,0x819B77)
            for i in -21...21 {
                for j in -21...21 {
                    let d = i*i+j*j
                    if d>434 { continue }
                    if (d<49 || abs(d-115)<22 || abs(i)==abs(j) || abs(j)<=1) {
                        rect(CGFloat(i)-0.489,CGFloat(j)-0.489,0.978,0.978,stones[abs(i*3+j)%4])
                    }
                }
            }
            for point in points where point.id < 6 && point.id != 0 {
                c.saveGState()
                c.rotate(by:CGFloat(atan2(point.z,point.x)))
                for i in 4..<Int(hypot(point.x,point.z)) {
                    rect(CGFloat(i),-0.94,0.977,0.925,stones[i%4])
                    rect(CGFloat(i),0,0.977,0.925,stones[(i+1)%4])
                }
                c.restoreGState()
            }
            rect(-2.15,-16,4.3,34,0x908D86)
            for i in -16..<18 {
                let y = CGFloat(i)
                rect(-1.745,y,1.725,0.972,stones[abs(i)%4])
                rect(0.008,y,1.732,0.972,stones[abs(i+1)%4])
                for side:CGFloat in [-1,1] {
                    let x = side*1.947
                    rect(x-0.19,y,0.38,0.982,edge)
                    rect(x-0.136,y,0.025,1,0xE0C392)
                    rect(x+0.112,y,0.025,1,0xE0C392)
                    c.saveGState()
                    c.translateBy(x:x,y:y+0.49)
                    c.rotate(by:.pi/4)
                    rect(-0.054,-0.054,0.108,0.108,0xF4D994)
                    c.restoreGState()
                }
            }
            c.saveGState()
            c.translateBy(x:0,y:-2)
            c.setFillColor(color(stones[2]).cgColor)
            c.fillEllipse(in:CGRect(x:-1.49,y:-1.49,width:2.98,height:2.98))
            c.setLineWidth(0.032)
            c.setStrokeColor(color(edge).cgColor)
            for r:CGFloat in [1.47,1.38,1.14] { c.strokeEllipse(in:CGRect(x:-r,y:-r,width:r*2,height:r*2)) }
            for i in 0..<16 {
                c.rotate(by:.pi/8)
                c.setFillColor(color(i%2==0 ? edge:0xB69460).cgColor)
                c.move(to:CGPoint(x:0,y:-1.05))
                c.addQuadCurve(to:CGPoint(x:0,y:-0.22),control:CGPoint(x:0.263,y:-0.69))
                c.addQuadCurve(to:CGPoint(x:0,y:-1.05),control:CGPoint(x:-0.263,y:-0.69))
                c.fillPath()
                c.fillEllipse(in:CGRect(x:-0.035,y:-1.29,width:0.07,height:0.07))
            }
            c.restoreGState()
            c.setFillColor(color(0x263C33,alpha:0.22).cgColor)
            c.setShadow(offset:CGSize(width:-13,height:7),blur:11,color:color(0x162C25,alpha:0.61).cgColor)
            for point in points {
                let r:CGFloat = point.id < 6 ? 3.92 : point.id == 8 ? 2.9 : 1.43
                let x = CGFloat(point.x), y = CGFloat(point.z)
                c.fillEllipse(in:CGRect(x:x-r-0.43,y:y-r*0.67,width:2*r,height:r*1.42))
            }
            for side:CGFloat in [-1,1] {
                c.fillEllipse(in:CGRect(x:side*2.91-1.14,y:-14,width:2.4,height:10.15))
            }
        }
    }

    func contact() -> SCNGeometry {
        let disk = SCNPlane(width:1.27,height:0.77)
        let shade = SCNMaterial()
        shade.lightingModel = .constant
        shade.writesToDepthBuffer = false
        shade.diffuse.contents = image(96) { c in
            let a = color(0x30241C,alpha:0.64), b = color(0x30241C,alpha:0)
            let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[a.cgColor,b.cgColor] as CFArray,locations:nil)!
            c.drawRadialGradient(gradient,startCenter:CGPoint(x:48,y:48),startRadius:4,
                                 endCenter:CGPoint(x:48,y:48),endRadius:48,options:[])
        }
        disk.materials = [shade]
        return disk
    }
}
