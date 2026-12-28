import SwiftUI
import UniformTypeIdentifiers

struct InputSpec: Identifiable {
    enum Format { case text, memo, integer, number, yuan, boolean, switchFlag, strings, picture, date, dateTime, secret, pick([String]) }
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
        case .yuan:
            guard raw.range(of:#"^\d+(?:\.\d{1,2})?$"#,options:.regularExpression) != nil,
                  let number=Decimal(string:raw,locale:Locale(identifier:"en_US_POSIX")),number>=0.01,number<=1_000_000 else {
                throw AdminIssue("请输入 0.01–1,000,000.00 元之间的价格")
            }
            return NSDecimalNumber(decimal:number*100).intValue
        case .number:
            guard let number = Double(raw), number.isFinite else { throw AdminIssue(title + L10n.text("需要数字")) }
            return number
        case .boolean: return raw == "true" || raw == "1"
        case .switchFlag: return raw == "true" || raw == "1" ? 1 : 0
        case .pick(let options):
            guard options.contains(raw) else { throw AdminIssue(L10n.text("请重新选择") + title) }
            return raw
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
        if endpoint.hasPrefix("/admin/marketing/"), draft["startTime"] != nil {
            guard let start = PromotionChoice.time(draft.firstText("startTime")),
                  let end = PromotionChoice.time(draft.firstText("endTime"),end:true),start < end else {
                throw AdminIssue("结束时间应晚于开始时间")
            }
        }
        if endpoint.hasPrefix("/admin/marketing/banners"), draft["linkType"] != nil {
            let kind = draft.firstText("linkType")
            if ["ai","diy"].contains(kind) { draft["linkValue"] = "" }
            guard PromotionChoice.validLink(kind, draft.firstText("linkValue")) else {
                throw AdminIssue("请按跳转类型填写有效的目标")
            }
        }
        if endpoint.hasPrefix("/admin/marketing/coupons"), let amount = draft["value"] as? Double {
            guard draft.firstText("type") != "discount" || (1...10).contains(amount) else {
                throw AdminIssue("折扣须在 1 到 10 之间")
            }
            guard amount >= 0, (draft["minAmount"] as? Double ?? 0) >= 0, (draft["totalCount"] as? Int ?? 0) >= 0 else {
                throw AdminIssue("面额、使用门槛及发放总量不可为负数")
            }
        }
        if endpoint.hasPrefix(ShippingPlan.freight), draft["config"] != nil {
            try ShippingPlan.validate(draft)
        }
        if endpoint.hasPrefix("/admin/finance/commission-config/"), let rate = draft["rate"] as? Double,
           !(0...1).contains(rate) { throw AdminIssue("费率须在 0 到 1 之间") }
        if endpoint.hasPrefix("/admin/platform/regions") {
            let code = draft.firstText("code").isEmpty ? fixed.firstText("code") : draft.firstText("code")
            guard code.range(of: #"^[a-z][a-z0-9_]{2,31}$"#,options:.regularExpression) != nil,
                  (0...9999).contains(draft["sort"] as? Int ?? 0) else {
                throw AdminIssue("地区编码应为 3 到 32 位小写字母、数字或下划线，以字母开头。排序范围为 0 到 9999。")
            }
        }
        if endpoint == "/admin/finance/payout-sandbox" {
            guard let amount=draft["amountCents"] as? Int,(1...1_000_000).contains(amount) else {
                throw AdminIssue("模拟金额范围为 1 至 1000000 分")
            }
        }
        if endpoint.hasPrefix("/admin/orders/returns/"), endpoint.hasSuffix("/review"),
           draft.firstText("reason").unicodeScalars.count > 500 {
            throw AdminIssue("售后处理说明最多 500 字")
        }
        if endpoint.hasSuffix("/refund"), let amount=draft["amount"] as? Double {
            guard amount > 0, let maximum = initial["refundAmount"] as? NSNumber, amount <= maximum.doubleValue,
                  values["amount"]?.trimmingCharacters(in:.whitespacesAndNewlines)
                    .range(of: #"^[0-9]+(?:\.[0-9]{1,2})?$"#, options:.regularExpression) != nil else {
                throw AdminIssue("退款金额应大于零，不得超过申请金额，最多保留两位小数")
            }
        }
        if endpoint.hasPrefix("/admin/platform/masters"), let belief=draft["beliefCode"] as? String {
            draft["type"] = AdminDisplay.values[belief] ?? belief
            if method=="POST" {
                guard let codes=draft["traditionCodes"] as? [String],(1...12).contains(codes.count),Set(codes).count==codes.count else {
                    throw AdminIssue("请至少选择一个标准宗派或信俗")
                }
            } else if belief != initial.firstText("beliefCode"), !(initial["traditionCodes"] as? [String] ?? []).isEmpty {
                throw AdminIssue("请先核对原有宗派与信俗关联")
            }
        }
        if let explanation=draft["resolution"] as? String,explanation.count>500 { throw AdminIssue("处理说明最多 500 字") }
        if let wrap { body[wrap] = draft }
        else { body.merge(draft) { _,new in new } }
        if endpoint.hasSuffix("/restore"), endpoint.contains("/admin/files/backups/"),
           body["confirm"] as? String != initial["filename"] as? String { throw AdminIssue("文件名不匹配") }
        if endpoint.hasSuffix("/intentions/bindings"), body["mode"] as? String == "inherit" { body["tags"] = [String]() }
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
    @State private var priceRevision:Int?
    @State private var sandboxCommand: SandboxRequest?
    @State private var dirty = false
    @State private var confirmDiscard = false
    @State private var imageReady = false
    @State private var traditions = [TempleTag]()
    @State private var catalogFailure = ""
    private var masterProfile:Bool { action.endpoint.hasPrefix("/admin/platform/masters") && action.inputs.contains { $0.id == "beliefCode" } }
    private var publishing:Bool { action.endpoint.hasPrefix("/admin/marketing/banners/") && action.fixed.firstText("status") == "enabled" }

    init(session:AdminSession, action:Operation, completed:@escaping (Any)->Void) {
        self.session = session
        self.action = action
        self.completed = completed
        var values = [String:String]()
        for field in action.inputs {
            let value = action.initial[field.id]
            switch field.format {
            case .boolean, .switchFlag: values[field.id] = (value as? NSNumber)?.boolValue == true ? "true" : "false"
            case .pick(let choices):
                if field.id == "expressCompany" { values[field.id] = "" }
                else { values[field.id] = value as? String ?? choices.first }
            case .secret: values[field.id] = ""
            case .yuan: values[field.id] = String(format:"%.2f",((value as? NSNumber)?.doubleValue ?? 0)/100)
            case .dateTime:
                let when = Date().addingTimeInterval(field.id == "endTime" ? 86400*7 : 0)
                let raw=value as? String
                values[field.id] = raw ?? PromotionChoice.dateParser().string(from:when)
            case .date: values[field.id] = value as? String ?? OperationsCatalog.date()
            default:
                values[field.id] = (value as? [String])?.joined(separator:"、") ?? action.initial.firstText(field.id)
                if field.id == "amount", action.endpoint.hasSuffix("/refund") { values[field.id]=action.initial.firstText("refundAmount") }
                if field.id == "reason", action.endpoint.hasSuffix("/review") { values[field.id] = "" }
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
                if publishing {
                    if let url = URL(string:action.initial.firstText("imageUrl"),relativeTo:session.origin) {
                        AsyncImage(url:url.absoluteURL) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFit().frame(maxHeight:240).clipShape(RoundedRectangle(cornerRadius:16))
                                    .onAppear { imageReady=true }
                            case .failure: Text(L10n.text("海报尚未正常加载，请完善图片后上架。")).foregroundStyle(.red)
                            default: ProgressView()
                            }
                        }
                    }
                    RecordFields(data:action.initial,excluding:["id","imageUrl","title","status"])
                }
                ForEach(action.inputs) { input in
                    if input.id == "userId", action.endpoint == "/admin/messages/push",session.canOpen("/user/list") {
                        NavigationLink {
                            RecipientPicker(session:session,selected:Binding(get:{values["userId"] ?? ""},set:{values["userId"]=$0;dirty=true}))
                        } label: {
                            LabeledContent(L10n.text("选择收件人"),value:values["userId"] ?? "")
                        }
                    } else if input.id == "traditionCodes",masterProfile {
                        traditionChoices
                    } else if input.id != "linkValue" || !["ai","diy"].contains(values["linkType"] ?? "") { row(input) }
                }
                if !error.isEmpty {
                    Text(error).foregroundStyle(.red).textSelection(.enabled)
                    if action.endpoint.hasPrefix("/ai/admin/products/") {
                        Button(L10n.text("重新读取当前价格")) { Task { await reprice() } }
                    }
                }
                if saving { ProgressView() }
            }
            .formStyle(.grouped)
            .disabled(saving)
            .task { if masterProfile && action.method == "POST" { await loadTraditions() } }
            .onChange(of:values["beliefCode"]) { before,after in
                if masterProfile && before != after && action.method == "POST" { values["traditionCodes"]="" }
            }
            .navigationTitle(action.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button(L10n.text("取消")) { if dirty { confirmDiscard=true } else { dismiss() } }.disabled(saving)
                }
                ToolbarItem(placement:.confirmationAction) {
                    Button(action.inputs.isEmpty ? action.title : L10n.text("提交")) {
                        if action.destructive { ask = true }
                        else { Task { await submit() } }
                    }.disabled(saving || (publishing && !imageReady))
                }
            }
            .confirmationDialog(L10n.text("放弃未保存修改？"),isPresented:$confirmDiscard,titleVisibility:.visible) {
                Button(L10n.text("放弃修改"),role:.destructive) { dismiss() }
            }
            .interactiveDismissDisabled(dirty || saving)
            .confirmationDialog(action.title, isPresented:$ask, titleVisibility:.visible) {
                Button(action.title, role:.destructive) { Task { await submit() } }
                Button(L10n.text("取消"),role:.cancel) {}
            } message: { Text(confirmationText) }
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

    private var confirmationText: String {
        if action.endpoint.hasSuffix("/ship") {
            return [action.initial.firstText("orderNo","orderId"), values["expressCompany"] ?? values["carrier"] ?? "",
                    values["trackingNo"] ?? "", L10n.text("请核对快递公司和运单号，确认后更新发货状态。")]
                .filter { !$0.isEmpty }.joined(separator:" · ")
        }
        if action.endpoint.hasSuffix("/refund") {
            return L10n.text("退款金额") + " ¥" + (values["amount"] ?? "") + " · " + L10n.text("提交后将进入退款流程，无法在此撤回。")
        }
        return action.message.isEmpty ? L10n.text("操作生效后可能无法撤回。") : L10n.lookup(action.message)
    }

    private var traditionChoices:some View {
        let selected=Set((values["traditionCodes"] ?? "").split(separator:"、").map(String.init))
        let available=traditions.filter { $0.belief==values["beliefCode"] && $0.enabled }
        return Section(L10n.text("宗派与信俗")) {
            if !catalogFailure.isEmpty {
                Text(catalogFailure).foregroundStyle(.red)
                Button(L10n.text("重试")) { Task { await loadTraditions() } }
            } else if available.isEmpty { Text(L10n.text("暂无可用内容")) }
            ForEach(available) { tag in
                Toggle(tag.title,isOn:Binding(get:{ selected.contains(tag.id) },set:{ on in
                    var codes=selected
                    if on { codes.insert(tag.id) } else { codes.remove(tag.id) }
                    values["traditionCodes"]=codes.sorted().joined(separator:"、")
                    dirty=true
                })).disabled(!selected.contains(tag.id) && selected.count>=12)
            }
        }
    }

    private func loadTraditions() async {
        catalogFailure=""
        do {
            let data=try await session.object("GET","/beliefs/directory-tags")
            traditions=try TempleContract.list(data).compactMap(TempleTag.init)
        } catch { catalogFailure=error.localizedDescription }
    }

    @ViewBuilder private func row(_ field: InputSpec) -> some View {
        let discount = field.id == "value" && action.endpoint.hasPrefix("/admin/marketing/coupons") && values["type"] == "discount"
        let name = (discount ? L10n.text("折扣（1–10）") : field.title) + (field.optional ? L10n.text("（选填）") : "")
        let binding = Binding(get: { values[field.id] ?? "" }, set: { values[field.id] = $0; dirty = true })
        switch field.format {
        case .boolean, .switchFlag:
            Toggle(name,isOn:Binding(get:{binding.wrappedValue=="true"},set:{binding.wrappedValue = $0 ? "true" : "false"}))
        case .pick(let options):
            Picker(name,selection:binding) {
                if binding.wrappedValue.isEmpty { Text(L10n.text("请选择")).tag("") }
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
        case .dateTime:
            if action.endpoint.hasPrefix("/admin/marketing/banners") {
                Toggle(name,isOn:Binding(get:{!binding.wrappedValue.isEmpty},set:{binding.wrappedValue=$0 ? Self.timestamp.string(from:Date()) : ""}))
            }
            if !binding.wrappedValue.isEmpty {
                DatePicker(name,selection:Binding(get:{PromotionChoice.time(binding.wrappedValue,end:field.id == "endTime") ?? Date()},
                                                  set:{binding.wrappedValue=Self.timestamp.string(from:$0)}),
                           displayedComponents:[.date,.hourAndMinute])
                    .environment(\.timeZone,TimeZone(identifier:"Asia/Shanghai")!)
            }
        case .date:
            DatePicker(name,selection:Binding(get: { Self.parser.date(from:binding.wrappedValue) ?? Date() },
                                             set:{ binding.wrappedValue = Self.parser.string(from:$0) }),displayedComponents:.date)
        case .memo:
            VStack(alignment:.leading) {
                Text(name).font(.callout)
                TextEditor(text:binding).frame(minHeight:105)
                    .accessibilityLabel(name).accessibilityIdentifier("form." + field.id)
                if field.id == "config", action.endpoint.hasPrefix(ShippingPlan.freight) {
                    if values["type"] == "by_weight" && values["freeShipping"] != "true" {
                        Label(L10n.text("按重模板可保存，当前商城结算只支持包邮或按件计费。"),systemImage:"exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.orange)
                    } else if values["freeShipping"] != "true" {
                        Text(L10n.text("首件数 first 和续件数 next 至少为 1。首费 firstFee 和续费 nextFee 按元填写，可在 regions 按省份覆盖。"))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        default:
            if field.id == "linkValue" && values["linkType"] == "ad_landing" {
                Picker(name,selection:binding) {
                    Text(L10n.text("请选择")).tag("")
                    ForEach(PromotionChoice.landings,id:\.self) { Text($0).tag($0) }
                }
            } else {
                HStack {
                    Text(name).frame(minWidth:74,alignment:.leading)
                    TextField(name,text:binding).labelsHidden().multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("form." + field.id)
                }
            }
        }
    }

    private static let timestamp = PromotionChoice.dateParser()
    private static let parser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier:"en_US_POSIX")
        return formatter
    }()

    private func reprice() async {
        saving=true
        defer { saving=false }
        do {
            let response=try await session.request("GET","/ai/admin/products")
            guard let rows=response as? [AdminRecord],let row=rows.first(where:{$0.firstText("code")==action.initial.firstText("code")}),
                  let revision=row["revision"] as? Int,let price=row["priceCents"] as? Int else { throw AdminIssue("该专题已不可用，请关闭后刷新列表") }
            priceRevision=revision
            values["priceCents"]=String(format:"%.2f",Double(price)/100)
            error=""
        } catch { self.error=error.localizedDescription }
    }

    private func submit() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            var body = try action.payload(values)
            if let priceRevision { body["revision"]=priceRevision }
            if action.endpoint.hasPrefix("/admin/finance/payout-sandbox") {
                let command = SandboxRequest.reusing(sandboxCommand, body:body)
                sandboxCommand = command
                body["requestId"] = command.id
            }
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
