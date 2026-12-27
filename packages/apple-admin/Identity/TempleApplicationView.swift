import SwiftUI
import UniformTypeIdentifiers
import PDFKit

private struct TempleTag: Identifiable {
    let id: String
    let title: String
    let belief: String
    let enabled: Bool
    init?(_ row: [String: Any]) {
        guard row["group"] as? String == "tradition", let code = row["code"] as? String else { return nil }
        id = code
        title = row["name"] as? String ?? code
        let parent = row["beliefCode"] as? String ?? ""
        belief = parent == "taoism" ? "daoism" : parent
        enabled = row["status"] as? String == "enabled"
    }
}

private struct Evidence: FileDocument, Identifiable {
    static let readableContentTypes: [UTType] = [.png, .jpeg, .pdf]
    let data: Data
    let type: UTType
    let id = UUID()
    init(data: Data, type: UTType) { self.data = data; self.type = type }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.init(data: data, type: configuration.contentType)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

#if os(iOS)
private typealias EvidencePDFHost = UIViewRepresentable
#else
private typealias EvidencePDFHost = NSViewRepresentable
#endif

private struct EvidencePDF: EvidencePDFHost {
    let data: Data
    private func make() -> PDFView {
        let view = PDFView()
        view.document = PDFDocument(data: data)
        view.autoScales = true
        return view
    }
    #if os(iOS)
    func makeUIView(context: Context) -> PDFView { make() }
    func updateUIView(_ uiView: PDFView, context: Context) {}
    #else
    func makeNSView(context: Context) -> PDFView { make() }
    func updateNSView(_ nsView: PDFView, context: Context) {}
    #endif
}

private struct EvidencePreview: View {
    let evidence: Evidence
    @Environment(\.dismiss) private var dismiss
    @State private var export = false
    @State private var failure = ""

    var body: some View {
        NavigationStack {
            VStack {
                if evidence.type == .pdf {
                    EvidencePDF(data: evidence.data)
                } else {
                    #if os(iOS)
                    if let image = UIImage(data: evidence.data) { Image(uiImage: image).resizable().scaledToFit() }
                    #else
                    if let image = NSImage(data: evidence.data) { Image(nsImage: image).resizable().scaledToFit() }
                    #endif
                }
                if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
            }
            .navigationTitle(L10n.text("证明材料"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.text("关闭")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("保存"), systemImage: "square.and.arrow.down") { export = true }
                }
            }
            .fileExporter(isPresented: $export, document: evidence, contentType: evidence.type,
                          defaultFilename: L10n.text("认证材料")) { result in
                if case .failure(let error) = result { failure = error.localizedDescription }
            }
        }
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 600)
        #endif
    }
}

struct TempleApplicationView: View {
    @ObservedObject var session: AdminSession
    @State private var fields: [String: String] = [:]
    @State private var revision = 0
    @State private var status = ""
    @State private var review = ""
    @State private var tags: [TempleTag] = []
    @State private var selected: [String] = []
    @State private var evidence: [String] = []
    @State private var history: [[String: Any]] = []
    @State private var busy = false
    @State private var error = ""
    @State private var catalogError = ""
    @State private var feedback = ""
    @State private var chooseFile = false
    @State private var preview: Evidence?
    @State private var confirmExit = false
    @State private var confirmSubmission = false

    private let beliefs = [("han_buddhism", "汉传佛教"), ("tibetan_buddhism", "藏传佛教"),
                           ("theravada_buddhism", "南传佛教"), ("daoism", "道教"), ("folk", "民间信仰")]
    private let labels = ["name": "寺院名称", "legalName": "经办人姓名", "contact": "联系电话", "region": "所在地区",
                          "address": "详细地址", "sect": "宗派补充说明（可选）", "registrationNumber": "机构登记证号", "description": "寺院简介"]
    private var editable: Bool { status == "draft" || status == "rejected" }
    private var belief: String { fields["belief"] ?? "" }
    private var incompatible: [String] {
        selected.filter { code in !tags.contains { $0.id == code && $0.enabled && $0.belief == belief } }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Image("Brand").resizable().scaledToFit().frame(width: 40, height: 40)
                        Text(L10n.lookup(["draft":"待完善资料", "rejected":"请补充材料", "submitted":"平台审核中",
                                          "approved":"已通过审核"][status] ?? "正在加载申请")).font(.headline)
                        Spacer()
                        if busy { ProgressView().controlSize(.small) }
                    }
                    if !review.isEmpty { LabeledContent(L10n.text("审核意见"), value: review) }
                    Text(status == "approved" ? L10n.text("审核已通过，请重新登录以进入工作台。") :
                            L10n.text("请由获得寺院授权的经办人填写机构资料。"))
                        .font(.callout).foregroundStyle(.secondary)
                }
                if !status.isEmpty && status != "approved" {
                    Section(L10n.text("寺院资料")) {
                        ForEach(["name", "legalName", "contact", "region", "address", "registrationNumber"], id: \.self) { key in
                            TextField(L10n.lookup(labels[key] ?? key), text: value(key))
                        }
                        TextField(L10n.text("寺院简介"), text: value("description"), axis: .vertical).lineLimit(3...8)
                    }.disabled(!editable)
                    affiliation
                    materials
                }
                if !history.isEmpty {
                    Section(L10n.text("申请记录")) {
                        ForEach(history.indices, id: \.self) { index in
                            let row = history[index]
                            let action = row["action"] as? String ?? ""
                            let title = ["save":"保存草稿", "submit":"提交审核", "approved":"审核通过", "rejected":"退回补充"][action] ?? action
                            VStack(alignment: .leading, spacing: 5) {
                                LabeledContent(L10n.lookup(title), value: row["at"] as? String ?? "")
                                if let note = row["note"] as? String, !note.isEmpty { Text(note).font(.caption) }
                            }
                        }
                    }
                }
                Section {
                    if !error.isEmpty { Text(L10n.lookup(error)).foregroundStyle(.red) }
                    if !feedback.isEmpty { Text(L10n.lookup(feedback)).foregroundStyle(Color("Jade")) }
                    if editable {
                        Button(L10n.text("保存草稿")) { perform { try await save(submit: false) } }
                        Button(L10n.text("提交审核")) { confirmSubmission = true }.buttonStyle(.borderedProminent)
                    }
                    Button(L10n.text("刷新进度")) { perform { try await load(); await loadCatalog() } }
                    Button(L10n.text("退出并返回登录"), role: .destructive) { confirmExit = true }
                }
            }
            .formStyle(.grouped)
            .disabled(busy)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: 740)
            .background(Color("Paper"))
            .navigationTitle(L10n.text("寺院入驻"))
            .confirmationDialog(L10n.text("提交审核后，审核期间将不能继续编辑。"), isPresented: $confirmSubmission, titleVisibility: .visible) {
                Button(L10n.text("提交审核")) { perform { try await save(submit: true) } }
            }
            .confirmationDialog(L10n.text("退出并返回登录"), isPresented: $confirmExit, titleVisibility: .visible) {
                Button(L10n.text("退出登录"), role: .destructive) { Task { await session.logout() } }
            }
            .fileImporter(isPresented: $chooseFile, allowedContentTypes: Evidence.readableContentTypes) { result in
                perform { try await upload(result.get()) }
            }
            .sheet(item: $preview) { EvidencePreview(evidence: $0) }
            .task {
                perform {
                    try await load()
                    await loadCatalog()
                }
            }
        }
    }

    private func value(_ key: String) -> Binding<String> {
        Binding(get: { fields[key] ?? "" }, set: { fields[key] = $0 })
    }

    private var affiliation: some View {
        Section(L10n.text("标准宗派 / 信俗")) {
            Picker(L10n.text("主信仰"), selection: value("belief")) {
                Text(L10n.text("请选择主信仰")).tag("")
                ForEach(beliefs, id: \.0) { code, title in Text(L10n.lookup(title)).tag(code) }
                if !belief.isEmpty && !beliefs.contains(where: { $0.0 == belief }) {
                    Text(belief).tag(belief)
                }
            }.disabled(!editable)
            if !catalogError.isEmpty {
                Text(catalogError).foregroundStyle(.red)
                Button(L10n.text("重试")) { Task { await loadCatalog() } }
            }
            let choices = tags.filter { ($0.belief == belief && !belief.isEmpty) || selected.contains($0.id) }
            ForEach(choices) { tag in
                Toggle(L10n.lookup(tag.title), isOn: choice(tag.id))
                    .disabled(!editable || (!selected.contains(tag.id) && (!tag.enabled || selected.count >= 12)))
            }
            if !incompatible.isEmpty && catalogError.isEmpty {
                Text(L10n.text("已有选择与当前主信仰或有效目录不一致。请明确核对后调整，不会自动清空。"))
                    .font(.footnote).foregroundStyle(.orange)
                ForEach(selected.filter { code in !tags.contains { $0.id == code } }, id: \.self) { code in
                    Toggle(code, isOn: choice(code)).disabled(!editable)
                }
            }
            TextField(L10n.text("宗派补充说明（可选）"), text: value("sect")).disabled(!editable)
        }
    }

    private func choice(_ code: String) -> Binding<Bool> {
        Binding(get: { selected.contains(code) }, set: { include in
            if include { selected.append(code) } else { selected.removeAll { $0 == code } }
        })
    }

    private var materials: some View {
        Section(L10n.text("证明材料")) {
            ForEach(evidence.indices, id: \.self) { index in
                HStack {
                    Button(L10n.text("查看材料 ") + String(index + 1)) {
                        perform { try await download(evidence[index]) }
                    }
                    Spacer()
                    if editable { Button(L10n.text("移除"), role: .destructive) { evidence.remove(at: index) } }
                }.buttonStyle(.borderless)
            }
            if editable {
                Button(L10n.text("上传材料"), systemImage: "paperclip") { chooseFile = true }.disabled(evidence.count >= 8)
                Text(L10n.text("请提供机构登记证明、经办人身份证明及管理授权。"))
                Text(L10n.text("支持 PDF、PNG、JPEG，每份不超过 5MB，最多 8 份；仅本人及平台审核人员可访问。"))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func perform(_ task: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        error = ""
        feedback = ""
        Task {
            defer { busy = false }
            do { try await task() }
            catch { self.error = error.localizedDescription }
        }
    }

    private func loadCatalog() async {
        do {
            let data = try await session.object("GET", "/beliefs/directory-tags")
            guard let rows = data["list"] as? [[String: Any]] else { throw AdminIssue("标准宗派目录加载失败，请重试") }
            tags = rows.compactMap(TempleTag.init)
            catalogError = ""
        } catch { catalogError = error.localizedDescription }
    }

    private func load() async throws {
        let data = try await session.object("GET", "/auth/onboarding/application")
        try await update(data)
    }

    private func update(_ data: [String: Any]) async throws {
        guard let profile = data["profile"] as? [String: Any], let id = data["id"] as? Int,
              let version = data["revision"] as? Int, let state = data["status"] as? String else {
            throw AdminIssue("入驻申请资料不完整")
        }
        revision = version
        status = state
        review = data["reviewNote"] as? String ?? ""
        fields = profile.compactMapValues { $0 as? String }
        if belief == "taoism" { fields["belief"] = "daoism" }
        selected = profile["traditionCodes"] as? [String] ?? []
        evidence = profile["evidenceIds"] as? [String] ?? []
        let events = try await session.object("GET", "/auth/onboarding/history", query: ["id": String(id)])
        history = events["list"] as? [[String: Any]] ?? []
    }

    private func save(submit: Bool) async throws {
        let limits = ["name":64, "legalName":64, "contact":64, "region":64, "address":255, "registrationNumber":100, "description":512, "sect":32]
        for (key, limit) in limits where (fields[key]?.unicodeScalars.count ?? 0) > limit {
            throw AdminIssue("\(labels[key] ?? key)最多 \(limit) 个字符")
        }
        if submit {
            for key in ["name", "legalName", "contact", "region", "address", "registrationNumber"]
                where (fields[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw AdminIssue("请填写" + (labels[key] ?? "申请资料"))
            }
            guard beliefs.contains(where: { $0.0 == belief }) else { throw AdminIssue("请选择主信仰") }
            guard !selected.isEmpty, selected.count <= 12, incompatible.isEmpty, catalogError.isEmpty else {
                throw AdminIssue("请核对所选宗派或信俗，至少选择一项")
            }
            guard !evidence.isEmpty else { throw AdminIssue("请上传证明材料") }
        }
        var profile: [String: Any] = fields
        profile["traditionCodes"] = selected
        profile["evidenceIds"] = evidence
        let result = try await session.object("POST", "/auth/onboarding/application", body: [
            "profile": profile, "revision": revision, "submit": submit
        ])
        feedback = submit ? "申请已提交" : "草稿已保存"
        try await update(result)
    }

    private func upload(_ url: URL) async throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey])
        guard let size = info.fileSize, size <= 5 * 1024 * 1024, size > 0 else { throw AdminIssue("每份材料不能超过 5MB") }
        guard let type = info.contentType, Evidence.readableContentTypes.contains(type) else { throw AdminIssue("仅支持 PDF、PNG、JPEG") }
        let result = try await session.uploadFile(url, endpoint: "/auth/onboarding/evidence")
        guard let id = result["id"] as? String else { throw AdminIssue("材料上传失败") }
        evidence.append(id)
        feedback = "材料已上传，请保存草稿或提交申请"
    }

    private func download(_ id: String) async throws {
        var parts = URLComponents()
        parts.queryItems = [URLQueryItem(name: "id", value: id)]
        let request = session.authorizedRequest("/auth/onboarding/evidence?" + (parts.percentEncodedQuery ?? ""))
        let (data, response) = try await session.send(request)
        guard let mime = response.mimeType, let type = UTType(mimeType: mime), Evidence.readableContentTypes.contains(type) else {
            throw AdminIssue("无法读取材料")
        }
        preview = Evidence(data: data, type: type)
    }
}
