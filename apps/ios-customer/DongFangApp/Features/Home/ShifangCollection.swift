import SwiftUI
import SceneKit
import Compression

// Museum-only entries have no site or offering address. They cannot become live halls.
struct ShifangStudy: Decodable, Identifiable {
    let id: Int
    let name, region, era, metal, code, creator, license: String
    let original, desc, measureNote: String?
    let mm: Double?
    let approx, relief: Bool?
    let url: URL
    let modelURL, licenseURL: URL?
    let count, indices, offset, length: Int
    let across: Double

    static let all: [Self] = {
        guard let url = Bundle.main.url(forResource: "ShifangStudies", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }()
    private static let archive = Bundle.main.url(forResource: "ShifangStudies", withExtension: "mesh")
        .flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) }

    var size: String {
        guard let mm, mm > 0 else { return L10n.text("比例展示") }
        let figure = mm >= 3000 ? mm / 1000 : mm / 10
        let value = figure.formatted(.number.precision(.fractionLength(0...3)))
        return (approx == true ? L10n.text("约 ") : "") + value + (mm >= 3000 ? " m" : " cm")
    }

    func sculpture() -> SCNGeometry? {
        guard let archive = Self.archive, offset >= 0, length > 0, offset + length <= archive.count else { return nil }
        let end = 12 * count
        var raw = [UInt8](repeating: 0, count: end + 2 * indices)
        let n = archive.withUnsafeBytes { bytes in
            compression_decode_buffer(&raw, raw.count, bytes.bindMemory(to: UInt8.self).baseAddress!.advanced(by: offset),
                                      length, nil, COMPRESSION_ZLIB)
        }
        guard n == raw.count else { return nil }
        var positions: [SCNVector3] = [], normals: [SCNVector3] = [], colors: [Float] = []
        positions.reserveCapacity(count)
        normals.reserveCapacity(count)
        colors.reserveCapacity(4 * count)
        let factor = Float(across) / 65535
        let pigment = (0...255).map { pow(Float($0) / 255, 2.2) }
        for p in stride(from: 0, to: end, by: 12) {
            func component(_ i: Int) -> Float { Float(Int(raw[p+i]) + (Int(raw[p+i+1]) << 8)) }
            func normal(_ i: Int) -> Float { Float(Int8(bitPattern: raw[p+i])) / 127 }
            positions.append(.init((component(0) - 32767) * factor, component(2) / 65535 - 0.5, (component(4) - 32767) * factor))
            normals.append(.init(normal(9),normal(10),normal(11)))
            for c in (p+6)...(p+8) { colors.append(pigment[Int(raw[c])]) }
            colors.append(1)
        }
        let color = SCNGeometrySource(data: colors.withUnsafeBytes { Data($0) }, semantic: .color, vectorCount: count,
                                      usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4,
                                      dataOffset: 0, dataStride: 16)
        let faces = SCNGeometryElement(data: Data(raw[end...]), primitiveType: .triangles,
                                       primitiveCount: indices / 3, bytesPerIndex: 2)
        return SCNGeometry(sources: [.init(vertices: positions), .init(normals: normals), color], elements: [faces])
    }
}

struct ShifangCollection: View {
    @State private var selected: String
    init(region: String) {
        _selected = State(initialValue: ShifangStudy.all.contains { $0.region == region } ? region : "")
    }
    @State private var keyword = ""
    private var groups: [String] {
        ShifangStudy.all.reduce(into: []) { result, item in
            if result.last != item.region { result.append(item.region) }
        }
    }
    var body: some View {
        List {
            Section {
                Picker(L10n.text("地区"), selection: $selected) {
                    Text(L10n.text("全部")).tag("")
                    ForEach(groups, id:\.self) { Text(L10n.lookup($0)) }
                }
            } footer: {
                Text(L10n.text("史册仅供鉴赏与查验出处。"))
            }
            let matches = ShifangStudy.all.filter { item in
                (selected.isEmpty || item.region == selected) &&
                (keyword.isEmpty || [item.name,item.code,item.metal,item.era,item.creator].contains { $0.localizedCaseInsensitiveContains(keyword) })
            }
            ForEach(groups, id:\.self) { group in
                let items = matches.filter { $0.region == group }
                if !items.isEmpty {
                    Section(L10n.lookup(group)) {
                        ForEach(items) { item in
                            NavigationLink {
                                ShifangStudyPage(items: matches, start: item.id)
                            } label: {
                                VStack(alignment:.leading,spacing:6) {
                                    Text(item.name).font(AppTypography.section)
                                    Text(item.era + " · " + item.metal + " · " + item.size)
                                        .font(AppTypography.caption).foregroundStyle(.secondary)
                                }.padding(.vertical,6)
                            }
                        }
                    }
                }
            }
            if matches.isEmpty {
                if keyword.isEmpty { ContentUnavailableView(L10n.text("资料暂不可用"),systemImage:"books.vertical") }
                else { ContentUnavailableView.search(text:keyword) }
            }
        }
        .searchable(text:$keyword, prompt:Text(L10n.text("查找造像、年代或材质")))
        .workspaceTitle(L10n.text("造像史册"))
        .accessibilityIdentifier("shifang.collection")
    }
}

private struct ShifangStudyPage: View {
    let items: [ShifangStudy]
    @State private var index: Int
    @State private var fullscreen = false

    init(items: [ShifangStudy], start: Int) {
        self.items = items
        _index = State(initialValue: items.firstIndex(where:{ $0.id == start }) ?? 0)
    }

    var body: some View {
        let item = items[index]
        ScrollView {
            VStack(alignment:.leading, spacing:14) {
                ShifangObjectViewer(entry:item)
                    .id(item.id).frame(height:348).clipShape(.rect(cornerRadius:22))
                    .overlay(alignment:.topTrailing) {
                        Button { fullscreen = true } label: {
                            Label(L10n.text("全屏"),systemImage:"arrow.up.left.and.arrow.down.right")
                                .labelStyle(.iconOnly).frame(width:44,height:44).shifangGlass(in:Circle())
                        }.padding(12)
                    }
                HStack {
                    Button { index -= 1 } label: {
                        Label(L10n.text("上一件"),systemImage:"chevron.left").frame(minHeight:44)
                    }.disabled(index == 0)
                    Spacer()
                    Text("\(index+1) / \(items.count)").font(.caption).monospacedDigit()
                    Spacer()
                    Button { index += 1 } label: {
                        Label(L10n.text("下一件"),systemImage:"chevron.right").frame(minHeight:44)
                    }.disabled(index + 1 >= items.count)
                }
                .sensoryFeedback(.selection,trigger:index)
                Text(item.era + " · " + item.metal + " · " + item.size).font(AppTypography.body)
                if let desc = item.desc { Text(desc).font(AppTypography.reading).lineSpacing(5) }
                Divider()
                Text(item.creator).font(AppTypography.body)
                if let title = item.original { Text(title).textSelection(.enabled) }
                Text(item.code + " · " + item.license).monospacedDigit()
                if let note = item.measureNote { Text(note) }
                Text(L10n.text("已按展示需要减面、统一坐标并调整颜色。三维材质为数字呈现，未获馆方背书。"))
                    .foregroundStyle(.secondary)
                Link(L10n.text("查验原始出处"),destination:item.url)
                if let url = item.modelURL, url != item.url { Link(L10n.text("原作资料"),destination:url) }
                if let url = item.licenseURL { Link(L10n.text("许可说明"),destination:url) }
            }
            .font(AppTypography.caption).padding(18).frame(maxWidth:780,alignment:.leading)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(item.name)
        .fullScreenCover(isPresented:$fullscreen) {
            NavigationStack {
                ShifangObjectViewer(entry:item).workspaceTitle(item.name)
                    .toolbar { Button(L10n.text("完成")) { fullscreen = false } }
            }
        }
    }
}

private struct ShifangObjectViewer: View {
    let entry: ShifangStudy
    @State private var geometry: SCNGeometry?
    @State private var failed = false
    @State private var back = false
    @State private var reset = 0
    var body: some View {
        ZStack(alignment:.bottom) {
            RadialGradient(colors: [Color(hex:"445846"), Color(hex:"0D2624")], center:.center, startRadius:3,endRadius:300)
            if let geometry {
                ShifangDisplay(geometry:geometry, back:back).id(reset)
                    .accessibilityLabel(entry.name)
                    .accessibilityHint(L10n.text("拖动旋转，双指缩放"))
                HStack {
                    Button((back ? L10n.text("看正面") : L10n.text("看背面"))) { back.toggle(); reset += 1 }
                    Button(L10n.text("还原视角"), systemImage:"arrow.counterclockwise") { back = false; reset += 1 }
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.bordered).tint(.white).controlSize(.large).padding(12)
            } else if failed {
                Text(L10n.text("造像资料暂不可用")).foregroundStyle(.white).padding()
            } else { ProgressView().tint(.white).frame(maxHeight:.infinity) }
        }
        .task(id:entry.id) {
            let selected = entry
            let value = await Task.detached(priority:.userInitiated) { selected.sculpture() }.value
            guard !Task.isCancelled else { return }
            geometry = value
            failed = value == nil
        }
    }
}
