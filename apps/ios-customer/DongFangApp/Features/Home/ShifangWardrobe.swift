import SwiftUI
import SceneKit

/// Absence of an avatar follows the region. Zero means a hand-picked look.
/// The service applies paid garments and earned gear after validating the base.
struct ShifangLook: Equatable, Codable {
    struct Field {
        let key, title: String
        let options: [String]
        init(_ key:String, _ title:String, _ options:[String]) {
            self.key = key
            self.title = title
            self.options = options
        }
    }
    static let wardrobe = [
        Field("outfit","衣装",["随寺着装","长衫","宽袖","系裙","斜帛","斗笠","披纱","围裙"]),
        Field("color","衣色",["随寺配色","松石","晴蓝","朱红","秋黄","紫藤","墨青","米白"]),
        Field("bag","行囊",["轻装","卷轴包","采花篓"]),
        Field("beads","手串",["不戴","檀木","翡翠","紫檀","黑曜"]),
        Field("face","表情",["安静","微笑","欢喜","弯眼笑"]),
        Field("cheeks","面饰",["素颜","红晕","雀斑","星点"]),
        Field("skin","肤色",["一","二","三","四","五","六"]),
        Field("hair","发型",["短发","齐耳","发髻","马尾","长发","编发","光头"]),
        Field("hairColor","发色",["深棕","栗色","浅栗","棕金","紫黑","赤棕","墨色","银白"]),
        Field("ornament","饰品",["不戴","佩戴"]),
        Field("wood","木鱼",["原木","红木","暖铜"])
    ]
    static let presets = [
        ("礼佛", [0,0,1,2,1,1,0,2,0,1,0]), ("供花", [0,5,2,3,2,2,0,5,1,1,0]),
        ("听雨", [0,2,1,4,0,0,0,3,4,0,0]), ("晚照", [0,3,0,1,3,3,0,1,3,1,0])
    ]
    static let poses = ["idle","walk","greet","bow","bead","wood","incense","sit","carry","tea","wave"]
    static let poseLabels = ["站立","走路","合掌","礼拜","念珠","木鱼","敬香","静坐","搬瓦","奉茶","招手"]
    var avatar = -1
    var alias = ""
    var custom = ["bag":1,"hair":2,"face":1,"cheeks":1,"ornament":1]

    var wire: [String:Int] {
        var chosen: [String:Int] = [:]
        if (0...8).contains(avatar) { chosen["avatar"] = avatar }
        for field in Self.wardrobe where avatar == 0 || field.key == "wood" {
            if let value = custom[field.key], field.options.indices.contains(value) { chosen[field.key] = value }
        }
        return chosen
    }

    static func saved(for owner:String) -> Self {
        let storage = UserDefaults.standard
        if let data = storage.data(forKey:"shifang.look."+owner), let look = try? JSONDecoder().decode(Self.self,from:data) { return look }
        let legacy = storage.integer(forKey:"shifang.avatar")
        return Self(avatar:(1...8).contains(legacy) ? legacy : -1)
    }

    func save(for owner:String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(self),forKey:"shifang.look."+owner)
    }

    mutating func apply(_ values:[Int]) {
        avatar = 0
        for (key,value) in zip(Self.wardrobe,values) { custom[key.key] = value }
    }

    static func accepted(_ data:[String:NativeSearchValue]?) -> [String:Int] {
        var fields: [String:Int] = [:]
        for (key,value) in data ?? [:] {
            if case .bool(true) = value, key == "brocade" { fields[key] = 1 }
            if case .integer(let n) = value, (0...8).contains(n) { fields[key] = Int(n) }
        }
        return fields
    }
}

struct ShifangWardrobe: View {
    let map: ShifangMaps.Tour
    @ObservedObject var room: ShifangRoom
    @State private var draft: ShifangLook
    @State private var facingBack = false
    @State private var pose = "idle"
    @State private var selection = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.verticalSizeClass) private var vertical
    @ObservedObject private var auth = AuthStore.shared

    init(map:ShifangMaps.Tour, room:ShifangRoom) {
        self.map = map
        self.room = room
        _draft = State(initialValue:room.look)
    }

    var body: some View {
        NavigationStack {
            let layout = vertical == .compact ? AnyLayout(HStackLayout(spacing:0)) : AnyLayout(VStackLayout(spacing:0))
            layout {
                ZStack(alignment:.bottomTrailing) {
                    ShifangMirror(look:draft.wire, regional:map.avatar, pose:pose, back:facingBack, reduced:reduced)
                        .accessibilityLabel(L10n.text("装束预览"))
                    Button((facingBack ? L10n.text("看正面") : L10n.text("看背面")),systemImage:"rotate.3d") { facingBack.toggle() }
                        .buttonStyle(.bordered).controlSize(.large).padding(12)
                }
                .frame(maxWidth:vertical == .compact ? 240 : .infinity)
                .frame(height:vertical == .compact ? nil : 225)
                .background(RadialGradient(colors:[Color.accentDefault.opacity(0.18), Color.bgPrimary],center:.center,startRadius:2,endRadius:250))
                Form {
                    if auth.isLoggedIn {
                        Section {
                            TextField(L10n.text("同游称呼（最多 10 个字符）"),text:$draft.alias)
                                .onChange(of:draft.alias) { _,value in
                                    if value.utf16.count > 10 {
                                        var clipped = String(value.prefix(10))
                                        while clipped.utf16.count > 10 { clipped.removeLast() }
                                        draft.alias = clipped
                                    }
                                }
                        } footer: { Text(L10n.text("同房其他香客可以看到此称呼。")) }
                    }
                    Picker(L10n.text("香客"),selection:$draft.avatar) {
                        Text(L10n.text("随地区")).tag(-1)
                        Text(L10n.text("自定义")).tag(0)
                        ForEach(ShifangMaps.data?.visitors ?? []) { visitor in
                            Text(visitor.country+" · "+visitor.name).tag(visitor.id)
                        }
                    }
                    if draft.avatar == 0 {
                        Section {
                            Menu(L10n.text("试穿搭配")) {
                                ForEach(ShifangLook.presets.indices,id:\.self) { i in
                                    Button(L10n.lookup(ShifangLook.presets[i].0)) { draft.apply(ShifangLook.presets[i].1) }
                                }
                                Button(L10n.text("随机试穿")) {
                                    draft.apply(ShifangLook.wardrobe.map { Int.random(in:$0.options.indices) })
                                }
                            }
                            Picker(L10n.text("调整"),selection:$selection) {
                                Text(L10n.text("衣履")).tag(0)
                                Text(L10n.text("面容")).tag(1)
                                Text(L10n.text("发饰")).tag(2)
                            }.pickerStyle(.segmented)
                            ForEach([0..<4,4..<7,7..<10][selection],id:\.self) { index in
                                choice(ShifangLook.wardrobe[index])
                            }
                        }
                    }
                    Section {
                        Picker(L10n.text("动作预览"),selection:$pose) {
                            ForEach(ShifangLook.poses.indices,id:\.self) { i in
                                Text(L10n.lookup(ShifangLook.poseLabels[i])).tag(ShifangLook.poses[i])
                            }
                        }
                        if let wood = ShifangLook.wardrobe.last { choice(wood) }
                    } footer: {
                        if !room.equipped.isEmpty {
                            Text(L10n.text("预览为基础装束。进入庭院后优先使用已装备的服饰和修行奖励。"))
                        }
                    }
                }.scrollContentBackground(.hidden).scrollDismissesKeyboard(.interactively)
            }
            .background(Color.bgPrimary)
            .workspaceTitle(L10n.text("我的形象"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("穿这一套")) {
                        draft.alias = draft.alias.trimmingCharacters(in:.whitespacesAndNewlines)
                        room.wear(draft)
                        dismiss()
                    }
                }
            }
        }
    }

    private func choice(_ field:ShifangLook.Field) -> some View {
        Picker(L10n.lookup(field.title),selection:Binding(get:{ draft.custom[field.key] ?? 0 },set:{ draft.custom[field.key] = $0 })) {
            ForEach(field.options.indices,id:\.self) { i in Text(L10n.lookup(field.options[i])).tag(i) }
        }
    }
}

private struct ShifangMirror: UIViewRepresentable {
    let look: [String:Int]
    let regional: Int
    let pose: String
    let back, reduced: Bool

    func makeCoordinator() -> ShifangActorFactory { ShifangActorFactory() }
    func makeUIView(context:Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling2X
        let scene = SCNScene()
        view.scene = scene
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 41
        camera.position = SCNVector3(0,1.07,2.6)
        camera.look(at:SCNVector3(0,0.90,0))
        scene.rootNode.addChildNode(camera)
        view.pointOfView = camera
        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .directional
        light.light?.intensity = 780
        light.position = SCNVector3(2,4,5)
        light.look(at:.init(0,1,0))
        scene.rootNode.addChildNode(light)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 570
        scene.rootNode.addChildNode(fill)
        return view
    }

    func updateUIView(_ view:SCNView,context:Context) {
        guard let root = view.scene?.rootNode else { return }
        let factory = context.coordinator
        if factory.previewLook != look || factory.previewPose != pose || factory.reduced != reduced {
            root.childNode(withName:"visitor",recursively:false)?.removeFromParentNode()
            factory.previewLook = look
            factory.previewPose = pose
            factory.reduced = reduced
            let actor = factory.make(look, regional:regional, pose:pose)
            actor.name = "visitor"
            actor.position = SCNVector3(0,0.88,0)
            actor.eulerAngles.y = back ? .pi : 0
            root.addChildNode(actor)
        }
        let actor = root.childNode(withName:"visitor",recursively:false)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = reduced ? 0 : 0.35
        actor?.eulerAngles.y = back ? .pi : 0
        SCNTransaction.commit()
    }
}

/// Reuse the regional meshes for the eight authored characters. Custom garments
/// are assembled by part, in the same coordinate system as the Web catalog.
@MainActor final class ShifangActorFactory {
    var previewLook: [String:Int]?
    var previewPose = ""
    var reduced = false
    private var cache = [String:SCNGeometry]()
    private var library = [String:SCNMaterial]()
    private let sphere:SCNSphere = { let g = SCNSphere(radius:0.5); g.segmentCount = 16; return g }()
    private let cylinder:SCNCylinder = { let g = SCNCylinder(radius:0.5,height:1); g.radialSegmentCount = 16; return g }()
    private let box = SCNBox(width:1,height:1,length:1,chamferRadius:0.08)
    private let cone = SCNCone(topRadius:0.05,bottomRadius:0.5,height:1)

    func make(_ look:[String:Int],regional:Int,pose:String) -> SCNNode {
        let avatar = look["avatar"] ?? ((look["hair"] != nil || look["bag"] != nil) ? 0:regional)
        let joined = ["greet","bow","bead","incense","tea"].contains(pose)
        let root = SCNNode()
        if avatar == 0 || look["robe"] != nil || look["brocade"] == 1 {
            let regionalStyle = max(0,min(6,regional-2))
            let style = (look["outfit"] ?? 0) > 0 ? min(6,look["outfit"]!-1) : regionalStyle
            tailor(root,look,style,joined)
        } else {
            for name in joined ? ["greet"] : ["body","armL","armR","footL","footR"] {
                let key = "pilgrim-\(avatar)-\(name)"
                if cache[key] == nil { cache[key] = ShifangSculpture.mesh(key) }
                let node = SCNNode(geometry:cache[key])
                node.name = name
                if name.hasPrefix("arm") {
                    node.pivot = SCNMatrix4MakeTranslation(0,-0.18,0)
                    node.position.y = -0.18
                }
                root.addChildNode(node)
            }
        }
        adorn(root,look,pose)
        root.scale = SCNVector3(1.7,1.7,1.7)
        animate(root,pose:pose)
        return root
    }

    @discardableResult private func part(_ shape:SCNGeometry,_ color:String,_ at:SIMD3<Float>,_ span:SIMD3<Float>,_ parent:SCNNode) -> SCNNode {
        let key = "\(ObjectIdentifier(shape))-\(color)"
        if cache[key] == nil {
            if library[color] == nil {
                let m = SCNMaterial()
                m.diffuse.contents = UIColor(Color(hex:color))
                m.shininess = 0.16
                library[color] = m
            }
            let g = shape.copy() as! SCNGeometry
            g.materials = [library[color]!]
            cache[key] = g
        }
        let node = SCNNode(geometry:cache[key])
        node.simdPosition = at
        node.simdScale = span
        parent.addChildNode(node)
        return node
    }

    private func tailor(_ root:SCNNode,_ look:[String:Int],_ style:Int,_ joined:Bool) {
        let robe = look["robe"] ?? 0
        let tones = ["28887D","3874AF","C9534C","E2A444","B47DAF","53617D","FFEAAC"]
        let palette = ["A4D6CB","F2DBC1","E8A598","FFF4D9","8BC2A0","CF8975","CFBA91"]
        let dye = (look["color"] ?? 0)-1
        let cloth = robe > 0 ? (robe == 2 ? "A53325":"334563") : (tones.indices.contains(dye) ? tones[dye] : palette[style])
        let trim = ["FAD28A","394269","F7BB86","EDB449","EFCA80","FFD16A","F1BC6C"][style]
        let dark = ["1F4F51","EEE2CB","943356","C7893C","144E49","722349","48332A"][style]
        let skin = ["FFE3C7","F0C49C","D9A47D","BD845F","926041","634535"][min(5,look["skin"] ?? 0)]
        let hair = ["3C2929","573D33","8C6048","AA7345","352F45","985539","202636","BFBBBB"][min(7,look["hairColor"] ?? 0)]
        let hairstyle = look["hair"] ?? 2
        let expression = look["face"] ?? 1
        let cheeks = look["cheeks"] ?? 1
        let bag = look["bag"] ?? 1
        let body = SCNNode()
        body.name = "body"
        root.addChildNode(body)
        // Bell-shaped lower garment and a curved upper tunic.
        let skirt = SCNCone(topRadius:0.145,bottomRadius:style == 2 ? 0.235:0.19,height:0.34)
        skirt.radialSegmentCount = 24
        let hem = SCNNode(geometry:skirt)
        skirt.firstMaterial?.diffuse.contents = UIColor(Color(hex:cloth))
        hem.position.y = -0.245
        hem.scale.z = 0.8
        body.addChildNode(hem)
        part(sphere,cloth,[0,-0.077,0],[0.32,0.31,0.244],body)
        part(cylinder,trim,[0,style == 2 ? -0.092 : -0.165,0],[0.35,style == 1 ? 0.066:0.032,0.286],body)
        for side:Float in [-1,1] {
            let sideName = side < 0 ? "L":"R"
            let foot = part(sphere,dark,[0.066*side,-0.451,0.03],[0.119,0.09,0.147],root)
            foot.name = "foot"+sideName
            let sleeve = SCNNode()
            sleeve.name = "arm"+sideName
            sleeve.position = SCNVector3(0.139*side,-0.05,0)
            root.addChildNode(sleeve)
            let width:Float = style == 1 ? 0.165 : 0.117
            part(sphere,cloth,[0,-0.107,0],[width,0.308,0.132],sleeve)
            part(cylinder,trim,[0,-0.205,0],[width,0.026,0.126],sleeve)
            part(sphere,skin,[0,-0.243,0],[0.083,0.10,0.089],sleeve)
            if joined {
                sleeve.eulerAngles = SCNVector3(-1.34,side * -0.50,side * -0.20)
            } else { sleeve.eulerAngles.z = 0.23*side }
            let collar = part(box,trim,[side*0.045,-0.064,0.112],[0.021,0.175,0.021],body)
            collar.eulerAngles.z = -side * 0.59
        }
        if style == 3 || style == 5 {
            let sash = part(box,style == 3 ? trim : dark,[0,-0.186,0.136],[0.076,0.46,0.029],body)
            sash.eulerAngles.z = 0.39
        }
        if style == 6 || look["brocade"] == 1 || robe > 0 {
            for i in 0..<3 {
                let w = Float(i)*0.009
                part(cylinder,i == 1 ? dark:trim,[0,-0.36+Float(i)*0.043,0],[0.386-w,0.018,0.312-w],body)
            }
        }
        if bag > 0 {
            part(box,dark,[0,-0.136,-0.168],[0.251,0.23,0.11],body)
            if bag == 1 {
                part(cylinder,"DEB775",[0,-0.018,-0.18],[0.068,0.32,0.068],body).eulerAngles.z = .pi/2
            } else {
                for i in 0..<5 {
                    let x = Float(i-2)*0.06
                    let y:Float = i.isMultiple(of:2) ? -0.01 : 0.03
                    part(sphere,i.isMultiple(of:2) ? "E68372":"FADCA5",[x,y,-0.179],[0.077,0.077,0.077],body)
                }
            }
        }
        let head = SCNNode()
        head.position.y = 0.205
        body.addChildNode(head)
        part(sphere,skin,[0,0,0],[0.472,0.418,0.441],head)
        if hairstyle != 6 {
            part(sphere,hair,[0,0.072,-0.046],[0.496,0.374,0.431],head)
            for side:Float in [-1,1] {
                part(sphere,hair,[side*0.098,0.132,0.113],[0.282,0.148,0.152],head).eulerAngles.z = -side*0.4
                if [1,4,5].contains(hairstyle) {
                    let depth:Float = hairstyle == 1 ? 0.24:0.397
                    part(sphere,hair,[side*0.211,0.043-depth/3,-0.033],[0.09,depth,0.178],head)
                }
                if hairstyle == 5 {
                    for i in 0..<5 {
                        part(sphere,hair,[side*0.182,-0.154-Float(i)*0.045,0.097],[0.066,0.079,0.06],head)
                    }
                }
            }
            if hairstyle == 2 { part(sphere,hair,[0,0.232,-0.09],[0.186,0.153,0.172],head) }
            if hairstyle == 3 { part(sphere,hair,[0,0.027,-0.254],[0.157,0.326,0.159],head) }
            if look["ornament"] != 0 {
                part(cylinder,trim,[0.205,0.142,0.116],[0.018,0.175,0.018],head).eulerAngles.z = -0.76
                part(sphere,"F5BE76",[0.252,0.205,0.116],[0.063,0.062,0.056],head)
            }
        }
        if style == 4 {
            part(cone,"D2A667",[0,0.24,0],[0.668,0.217,0.668],head)
        }
        for side:Float in [-1,1] {
            part(sphere,skin,[side*0.23,-0.01,0],[0.062,0.081,0.076],head)
            if expression == 3 {
                part(sphere,"39282A",[side*0.085,-0.018,0.204],[0.062,0.014,0.025],head).eulerAngles.z = -side*0.29
            } else {
                part(sphere,"322326",[side*0.083,-0.013,0.207],[0.043,0.061,0.031],head)
                part(sphere,"FFFFFF",[side*0.083+0.004,0.003,0.222],[0.014,0.013,0.013],head)
            }
            if cheeks == 1 { part(sphere,"F39986",[side*0.132,-0.072,0.163],[0.07,0.038,0.04],head) }
            if cheeks == 2 {
                for n in 0..<3 {
                    let x = Float(n)*0.014
                    part(sphere,"B67155",[side*(0.091+x),-0.071+Float(n%2)*0.016,0.188-x*0.7],[0.01,0.011,0.012],head)
                }
            }
            if cheeks == 3 { part(box,"FFD687",[side*0.114,-0.061,0.182],[0.031,0.031,0.013],head).eulerAngles.z = .pi/4 }
            if expression != 2 {
                part(sphere,"AC4D46",[side*0.017,-0.091,0.199],[0.042,0.011,0.016],head)
                    .eulerAngles.z = expression == 0 ? 0 : side * 0.34
            }
        }
        if expression == 2 { part(sphere,"953F36",[0,-0.085,0.202],[0.067,0.053,0.017],head) }
    }

    private func adorn(_ node:SCNNode,_ look:[String:Int],_ pose:String) {
        let beads = min(8,look["beads"] ?? 0)
        if beads > 0 || pose == "bead" {
            let tint = ["84421E","744421","369576","703722","292635","7C331E","AC7141","BF986A","5B3324"][beads]
            for i in 0..<16 {
                let a = Float(i)*Float.pi/8
                let offset:SIMD3<Float> = pose == "bead" ? [0,-0.118,0.264] : [0,-0.071,0.137]
                let p = offset + SIMD3<Float>(sin(a)*0.099,cos(a)*0.099,0)
                part(sphere,i % 8 == 0 ? "F2D08D" : tint,p,[0.036,0.036,0.036],node)
            }
        }
        switch pose {
        case "wood":
            let wood = ["A77346","A43728","C38649","855C35","6E3527"][min(4,look["wood"] ?? 0)]
            part(sphere,wood,[0,-0.136,0.223],[0.241,0.14,0.154],node)
            part(cylinder,"D5AB61",[0.059,-0.025,0.226],[0.014,0.235,0.014],node).eulerAngles.z = 1.04
        case "incense":
            for i:Float in [-0.025,0,0.025] { part(cylinder,"B3592C",[i,0.077,0.26],[0.009,0.26,0.009],node) }
        case "carry": part(box,"9B7965",[0,-0.172,0.254],[0.359,0.093,0.214],node)
        case "tea": part(cylinder,"EEE5C8",[0,-0.029,0.268],[0.112,0.076,0.11],node)
        case "sit": part(cylinder,"AA7236",[0,-0.414,0],[0.61,0.129,0.604],node)
        default: break
        }
    }

    private func animate(_ node:SCNNode,pose:String) {
        if pose == "sit" {
            for component in node.childNodes where ["body","footL","footR","armL","armR"].contains(component.name ?? "") {
                if component.name?.hasPrefix("foot") == true { component.isHidden = true }
                component.scale.y *= 0.78
                component.position.y -= 0.061
            }
        }
        guard !reduced else { return }
        switch pose {
        case "walk":
            for limb in node.childNodes {
                let side: CGFloat = limb.name?.hasSuffix("L") == true ? 1 : -1
                if limb.name?.hasPrefix("arm") == true {
                    limb.runAction(.repeatForever(.sequence([
                        .rotateBy(x:side*0.35,y:0,z:0,duration:0.21),
                        .rotateBy(x:-side*0.7,y:0,z:0,duration:0.42),
                        .rotateBy(x:side*0.35,y:0,z:0,duration:0.21)
                    ])))
                } else if limb.name?.hasPrefix("foot") == true {
                    limb.runAction(.repeatForever(.sequence([
                        .moveBy(x:0,y:0.035,z:-side*0.067,duration:0.21),
                        .moveBy(x:0,y:-0.035,z:side*0.067,duration:0.21),
                        .moveBy(x:0,y:0.035,z:side*0.067,duration:0.21),
                        .moveBy(x:0,y:-0.035,z:-side*0.067,duration:0.21)
                    ])))
                }
            }
        case "bow":
            for limb in node.childNodes where limb.name?.hasPrefix("foot") != true {
                limb.runAction(.sequence([.rotateBy(x:0.52,y:0,z:0,duration:0.69),
                                          .rotateBy(x:-0.52,y:0,z:0,duration:0.69)]))
            }
        case "wave":
            if let arm = node.childNode(withName:"armR",recursively:false) {
                arm.runAction(.sequence([.rotateBy(x:-1.7,y:0,z:1.28,duration:0.24),
                                         .repeat(.sequence([.rotateBy(x:0,y:0,z:0.41,duration:0.21),.rotateBy(x:0,y:0,z:-0.41,duration:0.21)]), count:3)]))
            }
        default: break
        }
    }
}
