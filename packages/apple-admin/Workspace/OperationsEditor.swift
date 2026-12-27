import SwiftUI
import UniformTypeIdentifiers

struct InputSpec: Identifiable {
    enum Format { case text, memo, integer, number, boolean, strings, picture, date, secret, pick([String]) }
    let id: String
    var title: String
    var format: Format
    var optional: Bool
    init(_ id: String, _ format: Format = .text, _ title: String = "", optional: Bool = false) {
        self.id = id
        self.title = title.isEmpty ? AdminDisplay.label(id) : L10n.lookup(title)
        self.format = format
        self.optional = optional
    }

    func decode(_ value: String) throws -> Any? {
        let raw = value.trimmingCharacters(in:.whitespacesAndNewlines)
        if optional && raw.isEmpty {
            if case .secret = format { return nil }
            if case .strings = format { return [String]() }
            if case .integer = format { return nil }
            if case .number = format { return nil }
            return ""
        }
        guard !raw.isEmpty else { throw AdminIssue(L10n.text("请填写\(title)")) }
        switch format {
        case .integer:
            guard let number = Int(raw) else { throw AdminIssue(title + L10n.text("需要整数")) }
            return number
        case .number:
            guard let number = Double(raw), number.isFinite else { throw AdminIssue(title + L10n.text("需要数字")) }
            return number
        case .boolean: return raw == "true" || raw == "1"
        case .strings:
            return raw.components(separatedBy:CharacterSet(charactersIn:"、,，\n")).map { $0.trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
        default: return raw
        }
    }
}

struct Operation: Identifiable {
    let id = UUID()
    let title: String
    let method: String
    let endpoint: String
    var fixed: AdminRecord
    var inputs: [InputSpec]
    var initial: AdminRecord
    var destructive: Bool
    var message: String
    var wrap: String?

    init(_ title: String, _ method: String, _ endpoint: String, _ fields: [InputSpec] = [],
         fixed:AdminRecord = [:], initial:AdminRecord = [:], destructive:Bool = false,
         message:String = "", wrap:String? = nil) {
        self.title = L10n.lookup(title)
        self.method = method
        self.endpoint = endpoint
        inputs = fields
        self.fixed = fixed
        self.initial = initial
        self.destructive = destructive
        self.message = message
        self.wrap = wrap
    }

    func payload(_ values: [String:String]) throws -> AdminRecord {
        var body = fixed
        var draft = wrap.flatMap { fixed[$0] as? AdminRecord } ?? [:]
        for field in inputs {
            if let value = try field.decode(values[field.id] ?? "") { draft[field.id] = value }
        }
        if let wrap { body[wrap] = draft }
        else { body.merge(draft) { _,new in new } }
        if endpoint.hasSuffix("/restore"), endpoint.contains("/admin/files/backups/"),
           body["confirm"] as? String != initial["filename"] as? String { throw AdminIssue("文件名不匹配") }
        if endpoint.hasSuffix("/intentions/bindings"), body["mode"] as? String == "inherit" { body["tags"] = [String]() }
        if endpoint.hasPrefix("/admin/temples/services"), let times = body["timeSlots"] as? [String] {
            let existing = body["slots"] as? [AdminRecord] ?? []
            body["slots"] = try times.enumerated().map { index, time -> AdminRecord in
                let parts = time.split(separator:"-").map(String.init)
                guard parts.count == 2, parts[0] < parts[1], parts.allSatisfy({
                    $0.range(of:#"^(?:[01]\d|2[0-3]):[0-5]\d$"#,options:.regularExpression) != nil
                }) else { throw AdminIssue("时段需为 09:00-10:00 格式，结束时间须晚于开始时间") }
                var slot = existing.first { $0.firstText("startTime") == parts[0] && $0.firstText("endTime") == parts[1] } ??
                    ["code":String(format:"slot_%02d",index+1), "label":time, "startTime":parts[0], "endTime":parts[1],"capacity":10,"status":"enabled"]
                slot["sort"] = index+1
                return slot
            }
            if method == "PUT" { body.removeValue(forKey:"serviceCode") }
            if body["intentMode"] as? String != "custom" { body.removeValue(forKey:"intentTags") }
        }
        return body
    }
}

struct OperationsEditor: View {
    @ObservedObject var session: AdminSession
    let action: Operation
    var completed: (Any) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var values: [String:String]
    @State private var saving = false
    @State private var error = ""
    @State private var ask = false
    @State private var importing = false
    @State private var mediaKey = ""
    @State private var dirty = false

    init(session:AdminSession, action:Operation, completed:@escaping (Any)->Void) {
        self.session = session
        self.action = action
        self.completed = completed
        var values = [String:String]()
        for field in action.inputs {
            let value = action.initial[field.id]
            switch field.format {
            case .boolean: values[field.id] = (value as? Bool == true) ? "true" : "false"
            case .pick(let choices): values[field.id] = value as? String ?? choices.first
            case .secret: values[field.id] = ""
            case .date: values[field.id] = value as? String ?? OperationsCatalog.date()
            default: values[field.id] = (value as? [String])?.joined(separator:"、") ?? action.initial.firstText(field.id)
            }
        }
        _values = State(initialValue:values)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !action.message.isEmpty { Text(L10n.lookup(action.message)) }
                if !action.initial.recordTitle.isEmpty { Text(action.initial.recordTitle).font(.headline) }
                if action.inputs.isEmpty && action.message.isEmpty {
                    Text(L10n.text("请确认操作对象与当前状态。提交后会立即生效。"))
                }
                ForEach(action.inputs) { input in row(input) }
                if !error.isEmpty { Text(error).foregroundStyle(.red).textSelection(.enabled) }
                if saving { ProgressView() }
            }
            .formStyle(.grouped)
            .disabled(saving)
            .navigationTitle(action.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button(L10n.text("取消")) { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement:.confirmationAction) {
                    Button(action.inputs.isEmpty ? action.title : L10n.text("提交")) {
                        if action.destructive { ask = true }
                        else { Task { await submit() } }
                    }.disabled(saving)
                }
            }
            .interactiveDismissDisabled(dirty || saving)
            .confirmationDialog(action.title, isPresented:$ask, titleVisibility:.visible) {
                Button(action.title, role:.destructive) { Task { await submit() } }
                Button(L10n.text("取消"),role:.cancel) {}
            } message: { Text(action.message.isEmpty ? L10n.text("操作生效后可能无法撤回。") : L10n.lookup(action.message)) }
            .fileImporter(isPresented:$importing,allowedContentTypes:[.image]) { result in
                Task {
                    saving = true
                    defer { saving = false }
                    do {
                        let url = try result.get()
                        let response = try await session.uploadFile(url, endpoint:"/files/upload")
                        let link = response.firstText("url","fileUrl","path")
                        guard !link.isEmpty else { throw AdminIssue("未收到图片地址") }
                        values[mediaKey] = link
                        dirty = true
                    } catch { self.error = error.localizedDescription }
                }
            }
        }.managementSheet()
    }

    @ViewBuilder private func row(_ field: InputSpec) -> some View {
        let name = field.title + (field.optional ? L10n.text("（选填）") : "")
        let binding = Binding(get: { values[field.id] ?? "" }, set: { values[field.id] = $0; dirty = true })
        switch field.format {
        case .boolean:
            Toggle(name,isOn:Binding(get:{binding.wrappedValue=="true"},set:{binding.wrappedValue = $0 ? "true" : "false"}))
        case .pick(let options):
            Picker(name,selection:binding) {
                ForEach(options,id:\.self) { choice in Text(AdminDisplay.value(choice,"type")).tag(choice) }
            }
        case .secret: SecureField(name,text:binding)
        case .picture:
            VStack(alignment:.leading) {
                TextField(name,text:binding)
                Button { mediaKey = field.id; importing = true } label: { Label(L10n.text("选择图片"),systemImage:"photo") }
            }
        case .strings:
            VStack(alignment:.leading) {
                Text(name).font(.callout)
                TextField(L10n.text("多项用顿号分隔"),text:binding,axis:.vertical).lineLimit(1...5)
            }
        case .date:
            DatePicker(name,selection:Binding(get: { Self.parser.date(from:binding.wrappedValue) ?? Date() },
                                             set:{ binding.wrappedValue = Self.parser.string(from:$0) }),displayedComponents:.date)
        case .memo:
            VStack(alignment:.leading) {
                Text(name).font(.callout)
                TextEditor(text:binding).frame(minHeight:105)
            }
        default:
            HStack {
                Text(name).frame(minWidth:74,alignment:.leading)
                TextField(field.title,text:binding).multilineTextAlignment(.trailing)
            }
        }
    }

    private static let parser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier:"en_US_POSIX")
        return formatter
    }()

    private func submit() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            let body = try action.payload(values)
            let reply = try await session.request(action.method,action.endpoint,body:body.isEmpty ? nil : body)
            completed(reply)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

extension AdminSession {
    func uploadFile(_ file:URL,endpoint:String,extra:[String:String] = [:]) async throws -> AdminRecord {
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        let boundary = UUID().uuidString
        let filename = file.lastPathComponent.replacingOccurrences(of:"\"",with:"").replacingOccurrences(of:"\r",with:"").replacingOccurrences(of:"\n",with:"")
        let mime = UTType(filenameExtension:file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        var body = Data()
        for (name,value) in extra {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8))
        body.append(try Data(contentsOf:file,options:.mappedIfSafe))
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var request = authorizedRequest(endpoint)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)",forHTTPHeaderField:"Content-Type")
        request.httpBody = body
        let (data,_) = try await send(request,asJSON:true)
        guard let envelope = try JSONSerialization.jsonObject(with:data) as? AdminRecord else { throw AdminIssue("上传失败") }
        return envelope["data"] as? AdminRecord ?? envelope
    }
}
