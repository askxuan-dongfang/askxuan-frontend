import SwiftUI

/// Only structured, known service recommendations may open a native screen.
/// A malformed card is discarded without losing the rest of the conversation.
struct AiRecommendation: Decodable {
    enum Destination {
        case temple(String), master(String), product(Int64), diy, design(Int64), editor(Plan), topic(String)
        case service(temple: String, code: String, date: String?, slot: String?)
    }

    struct Plan: Decodable {
        let wristSizeMm: Int
        let budgetCents: Int64?
        let materialIds: [Int64]
        let cordId: Int64
        let estimateCents: Int64

        var valid: Bool {
            (140...200).contains(wristSizeMm) && (3...60).contains(materialIds.count)
                && materialIds.allSatisfy { $0 > 0 && $0 != cordId }
                && cordId > 0 && estimateCents >= 0
                && (budgetCents.map { $0 > 0 && estimateCents <= $0 } ?? true)
        }

        struct Layout {
            let beads: [DiyBeadSlot]
            let cord: Material
            let cents: Int64
        }

        func prepare(_ catalog: [Material]) -> Layout? {
            var live: [Int64: Material] = [:]
            for material in catalog where material.status == "on_shelf" && material.stock > 0
                && material.unitPrice >= 0 && material.unitPrice <= 1_000_000_000 {
                live[material.id] = material
            }
            guard let cord = live[cordId], cord.category == "cord" else { return nil }
            var cents = Int64((cord.unitPrice * 100).rounded())
            var counts: [Int64: Int] = [:]
            var beads: [DiyBeadSlot] = []
            for id in materialIds {
                counts[id, default: 0] += 1
                guard let item = live[id], item.category == "main_bead", item.shape == "round",
                      (item.diameterMm ?? 0) > 0, counts[id, default: 0] <= item.stock else { return nil }
                beads.append(DiyBeadSlot(material: item, position: beads.count))
                cents += Int64((item.unitPrice * 100).rounded())
            }
            if let budgetCents, cents > budgetCents { return nil }
            let wrist = Double(wristSizeMm)
            let layout = DiyPhysicalLayout(slots: beads, wrist: wrist, allowance: 8)
            guard layout.innerMm.isFinite, DiyFitFeedback(innerMm: layout.innerMm, wristMm: wrist,
                    allowanceMm: 8, hasBeads: true).state == .good else { return nil }
            return Layout(beads: beads, cord: cord, cents: cents)
        }
    }

    let title: String
    let detail: String
    let destination: Destination?
    private enum CodingKeys: CodingKey { case kind, id, title, detail, templeId, serviceCode, date, slotCode, diy }

    init(from decoder: Decoder) throws {
        let row = try? decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String { (try? row?.decode(String.self, forKey: key)) ?? "" }
        func path(_ value: String) -> Bool {
            value.range(of: #"^[A-Za-z0-9_][A-Za-z0-9_-]{0,63}\z"#, options: .regularExpression) != nil
        }
        title = text(.title).trimmingCharacters(in: .whitespacesAndNewlines)
        let id = text(.id)
        let message = text(.detail).trimmingCharacters(in: .whitespacesAndNewlines)
        var target: Destination?
        var subtitle = message
        if !id.isEmpty && !title.isEmpty {
            switch text(.kind) {
            case "temple" where path(id): target = .temple(id)
            case "master" where path(id): target = .master(id)
            case "diy" where id == "diy": target = .diy
            case "topic" where id.range(of: #"^[a-z][a-z0-9_-]{0,63}\z"#, options: .regularExpression) != nil:
                target = .topic(id)
            case "product", "diy_design":
                if let value = Int64(id), value > 0, String(value) == id {
                    target = text(.kind) == "product" ? .product(value) : .design(value)
                }
            case "diy_editor":
                if id.range(of: #"^[a-f0-9]{32}\z"#, options: .regularExpression) != nil,
                   let plan = try? row?.decode(Plan.self, forKey: .diy), plan.valid {
                    target = .editor(plan)
                }
            case "temple_service":
                let temple = text(.templeId), service = text(.serviceCode)
                guard path(temple), path(service) else { break }
                let date = text(.date), slot = text(.slotCode)
                let valid = path(slot) && AppDateFormatter.upcomingDates(days: 7).contains { AppDateFormatter.day.string(from: $0) == date }
                if !valid && (!date.isEmpty || !slot.isEmpty) { subtitle = "" }
                target = .service(temple: temple, code: service, date: valid ? date : nil, slot: valid ? slot : nil)
            default: break
            }
        }
        destination = target
        detail = subtitle
    }
}

struct AiRecommendationCard: View {
    let card: AiRecommendation

    var body: some View {
        if let destination = card.destination {
            let action = presentation(destination)
            NavigationLink {
                target(destination)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: action.icon)
                        .font(.title3).frame(width: 28).foregroundStyle(Color.accentDefault)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(card.title).font(.headline).foregroundStyle(Color.textPrimary)
                        if !card.detail.isEmpty { Text(card.detail).font(.footnote).foregroundStyle(.secondary) }
                        if case .editor(let plan) = destination {
                            Text(L10n.text("材料预估 ¥\(CashAPI.money(plan.estimateCents))")).font(.footnote).monospacedDigit()
                        }
                        Text(L10n.lookup(action.label)).font(.subheadline).foregroundStyle(Color.brandDefault)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                .padding(12).background(Color.bgPrimary, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle()).accessibilityElement(children: .combine)
            }
            .buttonStyle(AiExperiencePressStyle())
        }
    }

    private func presentation(_ destination: AiRecommendation.Destination) -> (icon: String, label: String) {
        switch destination {
        case .temple: return ("building.columns", "寺院详情")
        case .master: return ("person.crop.circle", "师傅资料")
        case .product: return ("bag", "商品详情")
        case .diy: return ("circle.hexagongrid", "设计广场")
        case .design: return ("circle.hexagongrid", "作品详情")
        case .editor: return ("circle.hexagongrid", "打开手串方案")
        case .topic: return ("sparkles", "专题解读")
        case .service(_, let code, let date, _):
            let details = date == nil && ServiceType.from(serviceCode: code) != nil
            return ("calendar", details ? "服务详情" : "查看预约")
        }
    }

    @ViewBuilder private func target(_ destination: AiRecommendation.Destination) -> some View {
        switch destination {
        case .temple(let id): TempleDetailView(templeId: id, templeName: card.title)
        case .master(let id): MasterProfileView(masterId: id)
        case .product(let id): NativeDiscoveryDestination(route: "/c/shop/\(id)", title: card.title)
        case .diy: DiyBraceletView(initialSection: .plaza)
        case .design(let id): DiyDetailView(designId: id)
        case .topic(let code): AiReportTopicEntry(code: code)
        case .editor(let plan): AiProposedBracelet(plan: plan, title: card.title)
        case .service(let temple, let service, let date, let slot):
            AiTempleService(temple: temple, code: service, date: date, slot: slot)
        }
    }
}

private struct AiTempleService: View {
    let temple: String
    let code: String
    let date: String?
    let slot: String?
    @State private var name: String?
    @State private var problem: String?
    @State private var attempt = 0

    var body: some View {
        if let name {
            if date == nil, let type = ServiceType.from(serviceCode: code) {
                ServiceContainerView(serviceType: type, templeId: temple, templeName: name)
            } else {
                BookingView(templeId: temple, templeName: name, recommendedService: code, date: date, slot: slot)
                    .requireAuth(title: L10n.text("登录后预约"))
            }
        } else {
            VStack(spacing: 14) {
                if let problem {
                    Text(problem)
                    Button(L10n.text("重新加载")) { attempt += 1 }
                } else { ProgressView() }
            }
            .toolbar(.visible, for: .navigationBar)
            .task(id: attempt) {
                problem = nil
                do {
                    let info: TempleDetail = try await APIClient.shared.request(.templeById(temple))
                    name = info.temple.name
                } catch { if !Task.isCancelled { problem = error.localizedDescription } }
            }
        }
    }
}

private struct AiProposedBracelet: View {
    let plan: AiRecommendation.Plan
    let title: String
    @StateObject private var model = DiyViewModel()
    @State private var layout: AiRecommendation.Plan.Layout?
    @State private var error: String?
    @State private var replace = false
    @State private var edit = false
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let layout {
                    DiyNativeStage3D(slots: layout.beads, wrist: Double(plan.wristSizeMm), allowance: 8)
                        .frame(height: 300)
                    Text(title).font(AppTypography.page)
                    LabeledContent(L10n.text("手围"), value: "\(plan.wristSizeMm) mm")
                    LabeledContent(L10n.text("主珠"), value: L10n.text("\(layout.beads.count) 颗"))
                    LabeledContent(L10n.text("绳线"), value: layout.cord.name)
                    LabeledContent(L10n.text("材料合计"), value: "¥" + CashAPI.money(layout.cents)).monospacedDigit()
                    if layout.cents != plan.estimateCents {
                        Text(L10n.text("价格已变化，原预估 ¥\(CashAPI.money(plan.estimateCents))。请核对当前材料价格。"))
                            .font(.footnote).foregroundStyle(Color.stateWarning)
                    }
                    DFPrimaryButton(title: L10n.text("使用这套方案")) {
                        if model.beadSlots.isEmpty && model.selectedCord == nil { apply(layout) }
                        else { replace = true }
                    }
                    .confirmationDialog(L10n.text("替换本机未完成的手串草稿？"), isPresented: $replace, titleVisibility: .visible) {
                        Button(L10n.text("替换草稿"), role: .destructive) { apply(layout) }
                        Button(L10n.text("取消"), role: .cancel) {}
                    }
                } else if let error {
                    Text(error).foregroundStyle(Color.stateError)
                    Button(L10n.text("重新核对材料")) { attempt += 1 }
                    NavigationLink(L10n.text("自己设计")) { DiyDesignView() }
                } else { ProgressView(L10n.text("正在核对材料、库存和尺寸…")) }
            }.padding(18)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("手串方案"))
        .toolbar(.visible, for: .navigationBar)
        .task(id: attempt) {
            error = nil
            await model.loadMaterials()
            if Task.isCancelled { return }
            layout = plan.prepare(model.materials)
            if layout == nil { error = model.errorMessage ?? L10n.text("材料、价格或尺寸已变化，请重新选择方案。") }
        }
        .navigationDestination(isPresented: $edit) { DiyDesignView(viewModel: model) }
    }

    private func apply(_ layout: AiRecommendation.Plan.Layout) {
        model.applyProposal(beads: layout.beads, cord: layout.cord, wrist: plan.wristSizeMm, name: title)
        edit = true
    }
}

struct AiAnswerFeedback: View {
    let message: AiChatMessage
    @State private var open = false
    @State private var category = ""
    @State private var note = ""
    @State private var error: String?
    @State private var sending = false
    @State private var accepted = false
    private let reasons = [("incorrect","计算或事实有误"), ("citation","引用有问题"), ("irrelevant","没有回答我的问题"),
                           ("unclear","解释不清楚"), ("safety","内容不合适"), ("other","其他问题")]

    var body: some View {
        Button { open = true } label: {
            Label((accepted ? L10n.text("已反馈") : L10n.text("反馈")), systemImage: accepted ? "checkmark" : "flag")
                .font(.footnote).frame(minHeight: 44)
        }.disabled(accepted)
        .sheet(isPresented: $open) {
            NavigationStack {
                Form {
                    Picker(L10n.text("问题类型"), selection: $category) {
                        Text(L10n.text("请选择")).tag("")
                        ForEach(reasons, id: \.0) { Text(L10n.lookup($0.1)).tag($0.0) }
                    }.pickerStyle(.inline)
                    Section(L10n.text("问题说明")) {
                        TextField(L10n.text("选填，请勿填写个人隐私"), text: $note, axis: .vertical).lineLimit(3...6)
                            .onChange(of: note) { _, value in if value.count > 300 { note = String(value.prefix(300)) } }
                        Text(L10n.text("仅提交问题类型、说明和回答编号，不附带对话正文。")).font(.footnote).foregroundStyle(.secondary)
                    }
                    if let error { Text(error).foregroundStyle(Color.stateError) }
                }.disabled(sending)
                .workspaceTitle(L10n.text("反馈这条回答")).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(L10n.text("取消")) { open = false }.disabled(sending) }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.text("提交")) { Task { await submit() } }.disabled(sending || category.isEmpty)
                    }
                }
            }.interactiveDismissDisabled(sending)
        }
    }

    private func submit() async {
        struct Response: Decodable { let accepted: Bool }
        guard !sending, !category.isEmpty else { return }
        sending = true
        defer { sending = false }
        do {
            let body = ["category": category, "note": note.trimmingCharacters(in: .whitespacesAndNewlines)]
            let response: Response = try await CashAPI.request("ai/sessions/\(message.sessionId)/messages/\(message.id)/feedback", body: body)
            guard response.accepted else { throw APIError.serverError(400, L10n.text("反馈未提交，请重试")) }
            accepted = true
            open = false
            note = ""
        } catch { self.error = error.localizedDescription }
    }
}
