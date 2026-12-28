import SwiftUI
import PhotosUI

struct AiClarification: Decodable, Identifiable {
    let skillCode: String; let question: String; let fields: [AiSkillField]; let values: [String: String]
    var id: String { skillCode + question }
    private enum CodingKeys: String, CodingKey { case skillCode, question, fields, values }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        skillCode = try container.decode(String.self, forKey: .skillCode)
        question = try container.decode(String.self, forKey: .question)
        fields = try container.decode([AiSkillField].self, forKey: .fields)
        values = (try container.decodeIfPresent([String: ConfirmedValue].self, forKey: .values) ?? [:]).compactMapValues(\.text)
    }
    private struct ConfirmedValue: Decodable {
        let text: String?
        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            if value.decodeNil() { text = nil }
            else if let s = try? value.decode(String.self) { text = s }
            else if let n = try? value.decode(Int64.self) { text = String(n) }
            else if let n = try? value.decode(Double.self) { text = String(n) }
            else if let b = try? value.decode(Bool.self) { text = String(b) }
            else { text = nil }
        }
    }
}
struct AiAgentState: Decodable {
    let runtime: String; let modelCalls: Int; let toolCalls: Int
    var charts: [AiReportBlock]?
    var memoryCount: Int?
    var recommendations: [AiRecommendation]?
    struct Citation: Decodable { let citation: Int; let title, text, locator: String }
    var references: [Citation]?
    var clarification: AiClarification?
    var context: Context?
    struct Context: Decodable { let window: Int; let outputBudget: Int; let estimatedInputTokens: Int; let droppedMessages: Int; let summaryIncluded: Bool }
}
struct AiToolTrace: Decodable {
    let status: String; let tools: [Tool]
    struct Tool: Decodable, Identifiable { let id: Int64; let tool: String; let status: String; let latencyMs: Int }
}
struct AiTraceView: View {
    let message: AiChatMessage
    @State private var trace: AiToolTrace?
    @State private var expanded = false
    @State private var error = ""
    var body: some View {
        DisclosureGroup(L10n.text("查看处理过程"), isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                if let agent = message.agent {
                    Text(L10n.text("Harness · 模型 \(agent.modelCalls) 次 · 工具 \(agent.toolCalls) 次"))
                    if let context = agent.context {
                        Text(L10n.text("上下文估算 \(context.estimatedInputTokens) / \(context.window) token · 输出预算 \(context.outputBudget)"))
                        if context.droppedMessages > 0 { Text(L10n.text("已压缩较早消息，保留必要上下文")) }
                    }
                }
                if let trace {
                    if trace.tools.isEmpty { Text(L10n.text("本轮未调用计算工具")) }
                    ForEach(trace.tools) { tool in
                        HStack { Text(L10n.lookup(tool.tool)); Spacer(); Text(L10n.lookup(tool.status == "completed" ? L10n.text("完成") : tool.status == "failed" ? L10n.text("失败") : tool.status)); Text("\(tool.latencyMs) ms") }
                    }
                } else if error.isEmpty { ProgressView() }
                if !error.isEmpty { Text(L10n.lookup(error)); Button(L10n.text("重试")) { Task { await load() } } }
            }.font(.caption).foregroundStyle(.secondary).padding(.vertical, 8)
        }.font(.caption).task(id: expanded) { if expanded { await load() } }
    }
    private func load() async {
        error = ""
        do { trace = try await APIClient.shared.request(.aiTrace(message.sessionId, message.id)) }
        catch is CancellationError {} catch { self.error = "处理记录暂未加载" }
    }
}
struct AiNativeFields: View {
    let fields: [AiSkillField]
    @Binding var values: [String: String]
    @State private var dateField: AiSkillField?
    @State private var date = Date()
    private func set(_ field: AiSkillField, _ value: String) {
        values[field.key] = value
        values = values.filter { key, value in !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && fields.contains { $0.key == key && $0.visible(in: values) } }
    }
    private func binding(_ field: AiSkillField) -> Binding<String> { Binding(get: { values[field.key] ?? "" }, set: { set(field, $0) }) }
    private func formatter(_ type: String) -> DateFormatter {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 28800)
        f.dateFormat = type == "date" ? "yyyy-MM-dd" : type == "time" ? "HH:mm" : "yyyy-MM-dd'T'HH:mm"; return f
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(fields.filter { $0.visible(in: values) }) { field in
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.lookup(field.label + (field.needed(in: values) ? L10n.text(" · 必填") : L10n.text(" · 选填")))).font(.subheadline.weight(.medium))
                    if let help = field.helpText { Text(L10n.lookup(help)).font(.caption).foregroundStyle(.secondary) }
                    if field.type == "floorplan" {
                        AiFloorInput(value: binding(field))
                    } else if field.type == "select" {
                        ForEach(field.options ?? []) { option in
                            Button { set(field, option.value) } label: {
                                HStack { VStack(alignment: .leading, spacing: 4) { Text(L10n.lookup(option.label)); if let description = option.description { Text(L10n.lookup(description)).font(.caption).foregroundStyle(.secondary) } }; Spacer(); Image(systemName: values[field.key] == option.value ? "checkmark.circle.fill" : "circle") }
                                    .padding(12).frame(minHeight: 44).background(Color.bgPrimary, in: RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(AiExperiencePressStyle()).accessibilityAddTraits(values[field.key] == option.value ? .isSelected : [])
                        }
                    } else if ["date", "time", "datetime"].contains(field.type), !field.lunar(in: values) {
                        Button { date = formatter(field.type).date(from: values[field.key] ?? "") ?? Date(); dateField = field } label: {
                            HStack { Text(L10n.lookup(values[field.key] ?? L10n.text("请选择") + field.label)); Spacer(); Image(systemName: field.type == "time" ? "clock" : "calendar") }.padding(14).background(Color.bgPrimary, in: RoundedRectangle(cornerRadius: 12))
                        }.accessibilityLabel(L10n.lookup(field.label)).accessibilityValue(values[field.key] ?? L10n.text("未填写"))
                        if field.type == "datetime" { Button(L10n.text("使用当前北京时间")) { set(field, formatter(field.type).string(from: Date())) }.font(.caption).frame(minHeight: 44) }
                    } else {
                        TextField(L10n.lookup(field.lunar(in: values) ? L10n.text("YYYY-MM-DD，例如 1990-02-30") : field.placeholder ?? L10n.text("请填写")), text: binding(field), axis: field.key == "dream" ? .vertical : .horizontal)
                            .lineLimit(field.key == "dream" ? 4...8 : 1...3).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .keyboardType(field.type == "number" ? .numbersAndPunctuation : .default).padding(14)
                            .background(Color.bgPrimary, in: RoundedRectangle(cornerRadius: 12)).accessibilityLabel(L10n.lookup(field.label))
                    }
                    if !(values[field.key] ?? "").isEmpty && !field.valid(in: values) {
                        Text(L10n.lookup(L10n.text("请核对格式和范围。") + (field.helpText ?? ""))).font(.caption).foregroundStyle(Color.stateError)
                    }
                }.font(.body)
            }
        }.sheet(item: $dateField) { field in
            NavigationStack {
                DatePicker(field.label, selection: $date, displayedComponents: field.type == "date" ? [.date] : field.type == "time" ? [.hourAndMinute] : [.date, .hourAndMinute])
                    .datePickerStyle(.wheel).labelsHidden().environment(\.locale, Locale(identifier: "zh_CN")).environment(\.timeZone, TimeZone(secondsFromGMT: 28800) ?? .current)
                    .workspaceTitle(L10n.lookup(field.label)).navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L10n.text("确定")) { set(field, formatter(field.type).string(from: date)); dateField = nil } }; ToolbarItem(placement: .cancellationAction) { Button(L10n.text("取消")) { dateField = nil } } }
            }.appSheetSurface()
        }
    }
}
struct AiClarificationView: View {
    let clarification: AiClarification
    let messageID: Int64
    @ObservedObject var model: AiDivinationViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var values: [String: String]
    init(clarification: AiClarification, messageID: Int64, model: AiDivinationViewModel) {
        self.clarification = clarification
        self.messageID = messageID
        self.model = model
        _values = State(initialValue: clarification.values)
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(clarification.question)
                    AiNativeFields(fields: clarification.fields, values: $values)
                    Button(L10n.text("确认资料并继续")) {
                        let confirmed = values.filter { key, value in !value.isEmpty && clarification.fields.contains { $0.key == key && $0.visible(in: values) } }
                        Task { await model.send(confirmedInputs: confirmed, clarificationID: messageID) { dismiss() } }
                    }.buttonStyle(.borderedProminent)
                    .disabled(!model.clarificationReady || !clarification.fields.allSatisfy { $0.valid(in: values) })
                    if model.isSending { ProgressView() }
                    if let error = model.errorMessage {
                        Text(L10n.lookup(error)).font(.footnote).foregroundStyle(Color.stateError)
                    }
                    Text(L10n.text("请只填写已确认的资料，不确定时可以取消。")).font(.caption).foregroundStyle(.secondary)
                }.padding(20)
            }.disabled(model.isSending).scrollDismissesKeyboard(.interactively)
                .background(Color.bgPrimary).workspaceTitle(L10n.text("补充资料"))
                .navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .cancellationAction) { Button(L10n.text("取消")) { dismiss() } } }
        }.presentationDragIndicator(.visible)
    }
}
@MainActor enum AiReportUpload {
    static func image(_ data: Data) async throws -> AiImageAttachment {
        guard data.count <= 8 * 1024 * 1024 else { throw APIError.serverError(400, "图片请小于 8MB") }
        let credential: MediaUploadCredential = try await APIClient.shared.request(.mediaUploadCredential(.init(fileName: "ai-" + UUID().uuidString + ".jpg", mediaType: "image", contentType: "image/jpeg", fileSize: Int64(data.count))))
        guard let url = remoteMediaAddress(credential.uploadUrl, baseURL: APIClient.shared.baseURL) else { throw APIError.invalidURL }
        var headers = credential.uploadHeaders; headers["Content-Type"] = "image/jpeg"
        try await APIClient.shared.upload(data, to: url, headers: headers)
        let asset: MediaAsset = try await APIClient.shared.request(.mediaComplete(id: credential.mediaId, .init(coverMediaId: nil)))
        let raw = asset.playbackUrl.isEmpty ? asset.coverUrl : asset.playbackUrl
        guard !raw.isEmpty, let origin = URL(string: "/", relativeTo: AppConfig.baseURL), let value = URL(string: raw, relativeTo: origin)?.absoluteURL else { throw APIError.invalidURL }
        return AiImageAttachment(mediaId: asset.id, url: value.absoluteString, contentType: "image/jpeg", width: nil, height: nil)
    }
}

struct AiFloorPlan: Codable, Equatable {
    struct Point: Codable, Hashable {
        var x: Double
        var y: Double
    }
    struct Room: Codable, Equatable {
        var name: String
        var points: [Point]
        var issue: String? {
            guard !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, name.count <= 40 else { return "请填写 40 字以内的房间名称" }
            guard (3...50).contains(points.count), Set(points).count == points.count else { return "请沿边界标注 3 至 50 个不同角点，不必重复起点。" }
            guard points.allSatisfy({ (0...10000).contains($0.x) && (0...10000).contains($0.y) }) else { return "角点超出范围，请检查单位和坐标。" }
            var area = 0.0
            for i in points.indices {
                let a = points[i], b = points[(i+1)%points.count]
                area += a.x*b.y - b.x*a.y
                for j in points.indices where j > i+1 && !(i == 0 && j == points.count-1) {
                    if intersects(a,b,points[j],points[(j+1)%points.count]) { return "房间轮廓自相交，请重新标注" }
                }
            }
            return abs(area) > 0 ? nil : "房间面积为零"
        }

        private func intersects(_ a:Point, _ b:Point, _ c:Point, _ d:Point) -> Bool {
            func cross(_ p:Point, _ q:Point, _ r:Point) -> Double { (q.x-p.x)*(r.y-p.y) - (q.y-p.y)*(r.x-p.x) }
            return cross(a,b,c)*cross(a,b,d) <= 0 && cross(c,d,a)*cross(c,d,b) <= 0 &&
                max(a.x,b.x) >= min(c.x,d.x) && max(c.x,d.x) >= min(a.x,b.x) &&
                max(a.y,b.y) >= min(c.y,d.y) && max(c.y,d.y) >= min(a.y,b.y)
        }
    }
    var confirmed = false
    var metersPerUnit = 0.0
    var rooms = [Room]()

    static func read(_ raw:String) -> Self? {
        if raw.utf8.count > 20000 { return nil }
        return try? JSONDecoder().decode(Self.self, from:Data(raw.utf8))
    }

    var valid: Bool {
        confirmed && metersPerUnit > 0 && metersPerUnit <= 100 &&
        (1...20).contains(rooms.count) && rooms.allSatisfy { $0.issue == nil }
    }

    var extent: CGSize {
        let pts = rooms.flatMap(\.points)
        return CGSize(width:max(1,(pts.map(\.x).max() ?? 0)),height:max(1,(pts.map(\.y).max() ?? 0)))
    }
}

struct AiFloorOutline: View {
    let rooms: [AiFloorPlan.Room]
    let bounds: CGSize
    var draft: [AiFloorPlan.Point] = []
    var ruler: [AiFloorPlan.Point] = []

    var body: some View {
        Canvas { context,size in
            func location(_ p:AiFloorPlan.Point) -> CGPoint {
                CGPoint(x: p.x*size.width/bounds.width, y:p.y*size.height/bounds.height)
            }
            for room in rooms where !room.points.isEmpty {
                let points = room.points.map(location)
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                context.fill(path,with:.color(Color.brandDefault.opacity(0.17)))
                context.stroke(path,with:.color(Color.brandDefault),lineWidth:1.6)
                let center = path.boundingRect
                context.draw(Text(room.name).font(.caption.bold()).foregroundStyle(Color.textPrimary),
                             at:CGPoint(x:center.midX,y:center.midY))
            }
            for (points,ink) in [(draft,Color.cinnabarDefault),(ruler,Color.accentDefault)] where !points.isEmpty {
                let positions = points.map(location)
                context.stroke(Path { $0.addLines(positions) },with:.color(ink),lineWidth:2)
                for p in positions {
                    context.fill(Path(ellipseIn:CGRect(x:p.x-3,y:p.y-3,width:6,height:6)),with:.color(ink))
                }
            }
        }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(L10n.text("户型轮廓") + " · " + rooms.map(\.name).joined(separator:"、"))
    }
}

private struct AiFloorInput: View {
    @Binding var value:String
    @State private var open = false
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            if let plan = AiFloorPlan.read(value), plan.valid {
                AiFloorOutline(rooms:plan.rooms,bounds:plan.extent)
                    .aspectRatio(plan.extent.width / plan.extent.height,contentMode:.fit)
                    .frame(maxHeight:200).padding(10)
                Text(L10n.text("已确认 \(plan.rooms.count) 个房间")).font(.footnote)
            }
            HStack {
                Button(value.isEmpty ? L10n.text("添加户型图") : L10n.text("编辑户型图"),systemImage:"square.on.square.dashed") { open = true }
                Spacer()
                if !value.isEmpty { Button(L10n.text("移除"),role:.destructive) { value = "" } }
            }.buttonStyle(.borderless).frame(minHeight:44)
        }
        .sheet(isPresented:$open) { FloorEditor(value:$value) }
    }
}

private struct FloorEditor: View {
    typealias Point = AiFloorPlan.Point
    private struct Vertex:Identifiable {
        let id = UUID()
        var x = ""
        var y = ""
    }

    @Binding var value: String
    @State private var plan: AiFloorPlan
    @State private var photo: PhotosPickerItem?
    @State private var picture: UIImage?
    @State private var roomName = L10n.text("客厅")
    @State private var drawing = [Point]()
    @State private var ruler = [Point]()
    @State private var calibrating = false
    @State private var length = ""
    @State private var vertices = [Vertex(),Vertex(),Vertex()]
    @State private var unit = "m"
    @State private var error = ""
    @State private var busy = false
    @State private var confirmParse = false
    @State private var imported = ""
    @Environment(\.dismiss) private var dismiss

    init(value: Binding<String>) {
        _value = value
        _plan = State(initialValue: AiFloorPlan.read(value.wrappedValue) ?? AiFloorPlan())
    }

    private var bounds: CGSize {
        if let picture { return CGSize(width:1000,height:(1000*picture.size.height/picture.size.width).rounded()) }
        return CGSize(width:max(1000,plan.extent.width),height:max(750,plan.extent.height))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    HStack {
                        PhotosPicker(selection:$photo,matching:.images) {
                            Label(L10n.text("选择底图"),systemImage:"photo")
                        }
                        Spacer()
                        if picture != nil {
                            Button(L10n.text("识别房间轮廓")) { confirmParse = true }
                        }
                    }.frame(minHeight:44)
                    Text((calibrating ? L10n.text("点选已知距离的两个端点，填写实际长度。") : L10n.text("依次点选边界角点，完成后添加房间。"))).font(.footnote)
                    drawingPad
                    drawControls
                    if !plan.rooms.isEmpty {
                        Divider()
                        ForEach(plan.rooms.indices,id:\.self) { i in
                            HStack {
                                Text(plan.rooms[i].name).font(.headline)
                                Spacer()
                                Text(L10n.text("\(plan.rooms[i].points.count) 个角点")).font(.caption)
                                Button(L10n.text("移除"),role:.destructive) {
                                    plan.rooms.remove(at:i)
                                    plan.confirmed = false
                                }
                            }.frame(minHeight:44)
                        }
                    }
                    DisclosureGroup(L10n.text("手动录入坐标")) { coordinates.padding(.top,8) }
                    DisclosureGroup(L10n.text("高级导入与编辑（JSON）")) {
                        TextEditor(text:$imported).font(.system(.footnote,design:.monospaced)).frame(minHeight:120)
                        Button(L10n.text("替换为导入的轮廓")) { importPlan() }
                    }.onAppear { imported = value }
                    if !error.isEmpty { Text(L10n.lookup(error)).foregroundStyle(Color.stateError) }
                    if busy { ProgressView() }
                    if plan.metersPerUnit > 0 {
                        Text(L10n.text("比例尺") + " · \(plan.metersPerUnit.formatted(.number.precision(.significantDigits(1...5)))) m")
                            .font(.footnote).monospacedDigit()
                    } else if !plan.rooms.isEmpty {
                        Text(L10n.text("请校准比例尺后再确认。")).font(.footnote).foregroundStyle(Color.stateWarning)
                    }
                    Toggle(L10n.text("我已核对房间边界和比例尺"),isOn:$plan.confirmed)
                        .disabled(plan.metersPerUnit <= 0 || plan.rooms.isEmpty || !drawing.isEmpty || calibrating)
                }.padding(18).frame(maxWidth:700)
            }
            .background(Color.bgPrimary).scrollDismissesKeyboard(.interactively)
            .disabled(busy).workspaceTitle(L10n.text("户型图")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(busy) }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("完成")) { finish() }.disabled(!plan.valid || !drawing.isEmpty || calibrating || busy)
                }
            }
            .task(id:photo) { if let photo { await loadImage(photo) } }
            .interactiveDismissDisabled(busy)
            .confirmationDialog(L10n.text("上传底图并识别房间轮廓？"),isPresented:$confirmParse,titleVisibility:.visible) {
                Button(L10n.text("上传并识别")) { Task { await recognize() } }
            } message: { Text(L10n.text("识别结果将替换当前轮廓，需重新校准并确认。")) }
        }
    }

    private var drawingPad: some View {
        ZStack {
            Color.bgSecondary
            if let picture { Image(uiImage:picture).resizable().opacity(0.75) }
            AiFloorOutline(rooms:plan.rooms,bounds:bounds,draft:drawing,ruler:ruler)
        }
        .aspectRatio(bounds.width/bounds.height,contentMode:.fit)
        .overlay {
            GeometryReader { geo in
                Color.clear.contentShape(Rectangle()).onTapGesture { location in
                    let p = Point(x:(location.x * bounds.width/geo.size.width).rounded(),
                                  y:(location.y * bounds.height/geo.size.height).rounded())
                    if calibrating { ruler = ruler.count == 2 ? [p] : ruler+[p] }
                    else if drawing.count < 50 { drawing.append(p) }
                    plan.confirmed = false
                }
            }
        }
        .clipShape(.rect(cornerRadius:10))
        .overlay { RoundedRectangle(cornerRadius:10).stroke(Color.borderDefault) }
    }

    private var drawControls: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Button((calibrating ? L10n.text("退出校准") : L10n.text("校准比例尺"))) {
                    calibrating.toggle()
                    ruler = []
                    length = ""
                    plan.confirmed = false
                }
                Spacer()
                if !calibrating && !drawing.isEmpty {
                    Button(L10n.text("撤销角点")) { drawing.removeLast() }
                }
            }.buttonStyle(.bordered)
            if calibrating {
                HStack {
                    TextField(L10n.text("实际距离（米）"),text:$length).keyboardType(.decimalPad)
                    Button(L10n.text("应用比例")) { calibrate() }.disabled(ruler.count != 2 || length.isEmpty)
                }
            } else {
                HStack {
                    TextField(L10n.text("房间名称"),text:$roomName)
                    Button(L10n.text("添加房间")) { append(drawing, scale:plan.metersPerUnit) }
                        .disabled(drawing.count < 3 || plan.rooms.count >= 20)
                }
            }
        }.textFieldStyle(.roundedBorder)
    }

    private var coordinates: some View {
        VStack(alignment:.leading,spacing:10) {
            TextField(L10n.text("房间名称"),text:$roomName)
            Picker(L10n.text("坐标单位"),selection:$unit) {
                Text(L10n.text("米")).tag("m")
                Text(L10n.text("厘米")).tag("cm")
                Text(L10n.text("图纸单位")).tag("plan")
            }.pickerStyle(.segmented)
            Text(L10n.text("以左上角为原点，向右为 X，向下为 Y。按边界顺序填写，不重复起点。")).font(.footnote)
            ForEach($vertices) { $vertex in
                HStack {
                    TextField("X",text:$vertex.x).keyboardType(.decimalPad)
                    TextField("Y",text:$vertex.y).keyboardType(.decimalPad)
                    Button(role:.destructive) { vertices.removeAll { $0.id == vertex.id } } label: { Image(systemName:"minus.circle") }
                        .frame(width:44,height:44).disabled(vertices.count <= 3)
                }
            }
            HStack {
                Button(L10n.text("增加角点")) { vertices.append(Vertex()) }.disabled(vertices.count >= 50)
                Spacer()
                Button(L10n.text("添加房间")) { manual() }.disabled(plan.rooms.count >= 20)
            }.frame(minHeight:44)
        }.textFieldStyle(.roundedBorder)
    }

    private func calibrate() {
        guard ruler.count == 2, let meters = Double(length), meters > 0 else { error = "请输入有效距离"; return }
        let distance = hypot(ruler[0].x - ruler[1].x,ruler[0].y - ruler[1].y)
        guard distance > 0, meters / distance <= 100 else { error = "请核对两个端点和实际距离"; return }
        plan.metersPerUnit = meters / distance
        calibrating = false
        ruler = []
        error = ""
    }

    private func manual() {
        let physical = unit != "plan"
        guard !physical || plan.metersPerUnit > 0 || (picture == nil && plan.rooms.isEmpty) else {
            error = "现有图纸尚未校准，请先按图纸单位录入。"; return
        }
        let scale = physical && plan.metersPerUnit == 0 ? 0.01 : plan.metersPerUnit
        let factor = physical ? (unit == "m" ? 1.0 : 0.01) / scale : 1.0
        var pts = [Point]()
        for vertex in vertices {
            guard let x = Double(vertex.x), let y = Double(vertex.y) else { error = "请填写每个角点的坐标"; return }
            pts.append(Point(x:x*factor,y:y*factor))
        }
        append(pts,scale:scale)
    }

    private func append(_ pts:[Point],scale:Double) {
        let room = AiFloorPlan.Room(name:roomName.trimmingCharacters(in:.whitespacesAndNewlines),points:pts)
        if let problem = room.issue { error = problem; return }
        plan.rooms.append(room)
        plan.confirmed = false
        plan.metersPerUnit = scale
        vertices = [Vertex(),Vertex(),Vertex()]
        roomName = L10n.text("房间 \(plan.rooms.count+1)")
        drawing = []
        error = ""
    }

    private func importPlan() {
        guard var next = AiFloorPlan.read(imported), (0...100).contains(next.metersPerUnit),
              (1...20).contains(next.rooms.count), next.rooms.allSatisfy({$0.issue == nil}) else {
            error = "请检查房间名称、顶点和比例尺"; return
        }
        next.confirmed = false
        plan = next
        drawing = []
        ruler = []
        error = ""
    }

    private func finish() {
        guard plan.valid, let data = try? JSONEncoder().encode(plan), data.count <= 20000 else {
            error = "户型数据过大，请简化轮廓"; return
        }
        value = String(decoding:data,as:UTF8.self)
        dismiss()
    }

    private func loadImage(_ item:PhotosPickerItem) async {
        busy = true
        defer { busy = false }
        do {
            guard let data = try await item.loadTransferable(type:Data.self), data.count <= 10*1024*1024,
                  let image = UIImage(data:data), image.size.width > 0 else { error = "请选择 10MB 以内的有效图片"; return }
            guard (0.1...4).contains(image.size.height/image.size.width) else {
                error = "请使用宽高比在 10:1 至 1:4 之间的户型图"; return
            }
            plan = AiFloorPlan()
            picture = image
            drawing = []
            ruler = []
            error = ""
        } catch { self.error = error.localizedDescription }
    }

    private func recognize() async {
        struct Reply: Decodable { let rooms:[AiFloorPlan.Room] }
        guard let data = picture?.jpegData(compressionQuality:0.82) else { return }
        busy = true
        defer { busy = false }
        do {
            let attachment = try await AiReportUpload.image(data)
            var request = URLRequest(url:APIClient.shared.baseURL.appending(path:"ai/floor-plan/parse"),timeoutInterval:90)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField:"Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject:["url":attachment.url,"height":Int(bounds.height)])
            let (payload,_) = try await APIClient.shared.sessionData(for:request)
            let result = try JSONDecoder().decode(APIResponse<Reply>.self,from:payload)
            guard result.isSuccess, let contents = result.data else { throw APIError.serverError(result.code,result.message) }
            guard (1...20).contains(contents.rooms.count), contents.rooms.allSatisfy({$0.issue == nil}) else {
                error = "识别结果无效，请手动标注"; return
            }
            plan = AiFloorPlan(rooms:contents.rooms)
            drawing = []
            ruler = []
            error = ""
        } catch { self.error = error.localizedDescription }
    }
}
