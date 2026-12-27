//
//  DiyViewModel.swift
//  DongFangApp
//

import SwiftUI

struct DiyFitFeedback {
    enum State: String { case empty, short, good, long }
    static let toleranceMm: Double = 8
    let innerMm: Double
    let differenceMm: Double
    let state: State

    init(innerMm: Double, wristMm: Double, allowanceMm: Double, hasBeads: Bool) {
        self.innerMm = innerMm
        self.differenceMm = innerMm - wristMm - allowanceMm
        self.state = !hasBeads ? .empty : differenceMm < -Self.toleranceMm ? .short : differenceMm > Self.toleranceMm ? .long : .good
    }

    var label: String {
        switch state {
        case .empty: "未开始"
        case .short: "偏短"
        case .good: "接近合适"
        case .long: "偏长"
        }
    }

    var detail: String {
        switch state {
        case .empty: "先选喜欢的珠子"
        case .short: "还差约 \(Int(ceil(-differenceMm))) mm"
        case .good: "尺寸接近合适"
        case .long: "偏松约 \(Int(ceil(differenceMm))) mm"
        }
    }
}

enum DiyFitState: Equatable {
    case loose(remainingBeads: Int)
    case good
    case tight(excessMm: Double)

    var title: String {
        switch self {
        case .loose(let remaining): return "还可加入约 \(remaining) 颗"
        case .good: return "松紧合适"
        case .tight: return "尺寸偏松"
        }
    }

    var color: Color {
        switch self {
        case .loose: return .stateWarning
        case .good: return .stateSuccess
        case .tight: return .stateError
        }
    }
}

private struct DiyEditorSnapshot {
    let beads: [DiyBeadSlot]
    let cord: Material?
    let wristSizeMm: Int
    let fitAllowanceMm: Double
}

private struct LegacyDiyDesignEnvelope: Decodable {
    let items: [DiyOrderItem]?
    let materials: [DiyOrderItem]?
}

struct DiyGalleryCriteria: Equatable {
    var keyword = ""
    var fiveElement = ""
    var meaning = ""

    var filtered: Bool { !keyword.isEmpty || !fiveElement.isEmpty || !meaning.isEmpty }

    func endpoint(page: Int) -> Endpoint {
        if !filtered { return .diyDesigns(page: page, size: 20) }
        return .diyDesignSearch(page: page, size: 20, keyword: keyword, fiveElement: fiveElement, meaning: meaning)
    }
}

@MainActor
final class DiyViewModel: ObservableObject {
    // MARK: - Data
    @Published var designs: [DiyDesign] = []
    @Published var hasMoreDesigns = false
    @Published private(set) var designTotal = 0
    private var designsPage = 0
    private var galleryCriteria: DiyGalleryCriteria?
    private var galleryRequest = UUID()
    @Published var materials: [Material] = []
    @Published var orders: [DiyOrder] = []
    @Published var addresses: [UserAddress] = []
    @Published var blessingServices: [BlessingService] = []
    @Published var currentDesign: DiyDesign?
    @Published var currentOrder: DiyOrder?
    @Published var currentPayment: PaymentRecord?
    @Published var orderAvailability: DiyOrderAvailability?

    // MARK: - Editor state
    @Published var selectedCategory = "all"
    @Published private(set) var beadSlots: [DiyBeadSlot] = []
    @Published private(set) var selectedBeadId: String?
    @Published private(set) var selectedCord: Material?
    @Published private(set) var wristSizeMm = 160
    @Published private(set) var cartItems: [DiyCartItem] = []
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var draftStateText = "新设计"
    @Published var designName = "我的手串"
    @Published var designDescription = ""
    @Published var fitAllowanceMm: Double = 8

    // MARK: - UI state
    @Published var isLoading = false
    @Published var isSubmitting = false
    @Published var errorMessage: String?
    @Published var successMessage: String?

    let categories: [(code: String, name: String, icon: String)] = [
        ("used",        "正在使用", "checkmark.circle"),
        ("all",         "全部",   "circle.grid.3x3"),
        ("main_bead",   "主珠",   "circle.grid.2x2"),
        ("spacer",      "隔珠",   "circle.grid.cross"),
        ("buddha_head", "佛头",   "circle.fill"),
        ("three_way",   "三通",   "sphere"),
        ("hanging",     "动态挂件", "wind"),
        ("cord",        "绳线",   "line.diagonal")
    ]

    private let apiClient: APIClient
    private let authStore: AuthStore
    private let draftStore: UserDefaults
    private var undoStack: [DiyEditorSnapshot] = []
    private var redoStack: [DiyEditorSnapshot] = []

    init(apiClient: APIClient = .shared,
         authStore: AuthStore? = nil,
         draftStore: UserDefaults = .standard) {
        self.apiClient = apiClient
        self.authStore = authStore ?? .shared
        self.draftStore = draftStore
        restoreLocalDraft()
    }

    // MARK: - Derived state
    var filteredMaterials: [Material] {
        materials.filter { material in
            if selectedCategory == "used" { return count(for: material.id) > 0 }
            guard material.status == "on_shelf" else { return false }
            if material.category == "cord" { return selectedCategory == "all" || selectedCategory == "cord" }
            let suspended = DiyGeometry.isSuspended(DiyBeadSlot(material: material, position: 0, slotId: "catalog"))
            if selectedCategory == "hanging" { return suspended || ["pendant", "tassel"].contains(material.category) }
            return selectedCategory == "all" || (material.category == selectedCategory && !suspended)
        }
    }

    var selectedBead: DiyBeadSlot? {
        beadSlots.first { $0.id == selectedBeadId }
    }

    var totalPrice: Double {
        cartItems.reduce(0) { $0 + $1.subtotal }
    }

    var totalPriceText: String { AppDateFormatter.moneyText(totalPrice) }
    var isCurrentDesignOrderable: Bool { orderAvailability?.orderable == true }
    var availabilityMessage: String? {
        guard let availability = orderAvailability, !availability.orderable else { return nil }
        return availability.issues.map(\.message).joined(separator: "；")
    }
    var totalQuantity: Int { beadSlots.count + (selectedCord == nil ? 0 : 1) }
    var usedLengthMm: Double { beadSlots.reduce(0) { $0 + $1.diameterMm } }

    var fitState: DiyFitState {
        let difference = fitFeedback.differenceMm
        if difference < -DiyFitFeedback.toleranceMm {
            return .loose(remainingBeads: max(1, Int(ceil(abs(difference) / 10))))
        }
        if difference > DiyFitFeedback.toleranceMm {
            return .tight(excessMm: difference)
        }
        return .good
    }

    var fitFeedback: DiyFitFeedback {
        DiyFitFeedback(innerMm: DiyPhysicalLayout(slots: beadSlots, wrist: Double(wristSizeMm), allowance: fitAllowanceMm).innerMm,
                       wristMm: Double(wristSizeMm), allowanceMm: fitAllowanceMm, hasBeads: !beadSlots.isEmpty)
    }

    func count(for materialId: Int64) -> Int {
        beadSlots.filter { $0.materialId == materialId }.count
            + (selectedCord?.id == materialId ? 1 : 0)
    }

    // MARK: - Loading
    func updateGallery(_ criteria: DiyGalleryCriteria) async {
        // Keep the loaded pages when returning from a design detail.
        guard galleryCriteria != criteria || designsPage == 0 else { return }
        let delayed = galleryCriteria != nil && galleryCriteria?.keyword != criteria.keyword && !criteria.keyword.isEmpty
        await loadDesigns(matching: criteria, debounce: delayed)
    }

    func loadDesigns(append: Bool = false, matching criteria: DiyGalleryCriteria? = nil, debounce: Bool = false) async {
        let requested = criteria ?? galleryCriteria ?? DiyGalleryCriteria()
        if append {
            guard !isLoading, hasMoreDesigns, requested == galleryCriteria else { return }
        } else {
            galleryCriteria = requested
            designsPage = 0
            designTotal = 0
            designs = []
            hasMoreDesigns = false
        }
        let page = designsPage + 1
        let request = UUID()
        galleryRequest = request
        isLoading = true
        errorMessage = nil
        defer { if request == galleryRequest { isLoading = false } }
        do {
            if debounce { try await Task.sleep(for: .milliseconds(240)) }
            guard request == galleryRequest else { return }
            let response: PageResponse<DiyDesign> = try await apiClient.request(requested.endpoint(page: page))
            try Task.checkCancellation()
            guard request == galleryRequest else { return }
            var seen = Set(designs.map(\.id))
            let incoming = response.list.filter { seen.insert($0.id).inserted }
            designs += incoming
            designsPage = page
            designTotal = response.total
            hasMoreDesigns = !response.list.isEmpty && page * response.size < response.total
        } catch {
            guard !Task.isCancelled, request == galleryRequest else { return }
            // A failed append leaves the previous page and its retry cursor intact.
            errorMessage = error.localizedDescription
        }
    }

    func loadMaterials() async {
        isLoading = true
        errorMessage = nil
        do {
            var catalog = [Material]()
            var ids = Set<Int64>()
            var page = 1
            while true {
                let response: PageResponse<Material> = try await apiClient.request(
                    .diyMaterials(category: nil, page: page, size: 100))
                try Task.checkCancellation()
                let batch = response.list.filter { ids.insert($0.id).inserted }
                guard !batch.isEmpty else { break }
                catalog += batch
                if catalog.count >= response.total { break }
                page += 1
            }
            materials = catalog
            syncCartItems()
        } catch {
            materials = []
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func loadDesign(id: Int64, checkAvailability: Bool = true, persistRestoredDraft: Bool = true, published: Bool = false) async {
        isLoading = true
        errorMessage = nil
        do {
            async let designRequest: DiyDesign = apiClient.request(published ? .diyPublishedDesignById(id) : .diyDesignById(id))
            async let materialRequest: PageResponse<Material> = apiClient.request(
                .diyMaterials(category: nil, page: 1, size: 100))
            let (design, materialResponse) = try await (designRequest, materialRequest)
            materials = materialResponse.list
            orderAvailability = nil
            currentDesign = design
            designDescription = design.description ?? ""
            designName = design.name
            if let data = design.designData {
                restoreDesignData(data, persist: persistRestoredDraft)
            }
            if checkAvailability { _ = await refreshOrderAvailability(designId: id, items: nil) }
        } catch {
            currentDesign = nil
            orderAvailability = nil
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    @discardableResult
    func refreshOrderAvailability(designId: Int64, items: [DiyOrderItem]?) async -> Bool {
        do {
            let result: DiyOrderAvailability = try await apiClient.request(
                .diyOrderAvailability(DiyOrderAvailabilityRequest(designId: designId, items: items)))
            orderAvailability = result
            if !result.orderable {
                errorMessage = result.issues.map(\.message).joined(separator: "；")
            }
            return result.orderable
        } catch {
            orderAvailability = nil
            errorMessage = "无法校验材料状态：\(error.localizedDescription)"
            return false
        }
    }

    func loadOrder(id: Int64) async {
        isLoading = true
        errorMessage = nil
        do {
            currentOrder = try await apiClient.request(.diyOrderById(id))
        } catch {
            currentOrder = nil
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func loadOrders() async {
        isLoading = true
        errorMessage = nil
        do {
            let response: PageResponse<DiyOrder> = try await apiClient.request(
                .diyOrders(userId: authStore.userId, status: nil, page: 1, size: 20))
            orders = response.list
        } catch {
            orders = []
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func loadCheckoutOptions() async {
        guard authStore.isLoggedIn else {
            addresses = []
            blessingServices = []
            errorMessage = "请先登录后下单"
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let addressResponse: ListResponse<UserAddress> = apiClient.request(.addressList)
            async let serviceResponse = loadConsecrationServices()
            let (addressResult, serviceResult) = try await (addressResponse, serviceResponse)
            addresses = addressResult.list
            blessingServices = serviceResult
        } catch {
            addresses = []
            blessingServices = []
            errorMessage = error.localizedDescription
        }
    }

    private func loadConsecrationServices() async throws -> [BlessingService] {
        var services: [BlessingService] = []
        var page = 1
        while true {
            let response: PageResponse<BlessingService> = try await apiClient.request(.diyBlessingServices(page: page, size: 100))
            services.append(contentsOf: response.list)
            if response.list.isEmpty || services.count >= response.total { break }
            page += 1
        }
        return services.filter(\.isConsecration)
    }

    private func refreshConsecrations(after error: Error) async {
        if case APIError.serverError(let code, _) = error, code == 40908 || code == 40909 {
            blessingServices = (try? await loadConsecrationServices()) ?? []
        }
    }

    // MARK: - Editor operations
    func selectCategory(_ category: String) {
        selectedCategory = category
    }

    func selectBead(_ id: String?) {
        selectedBeadId = id
    }

    func addToCart(_ material: Material) {
        if material.category == "cord" {
            setCord(material)
        } else {
            addBead(material)
        }
    }

    func addBead(_ material: Material) {
        guard beadSlots.count < 60 else {
            errorMessage = "一条手串最多配置 60 颗珠子"
            return
        }
        guard count(for: material.id) < material.stock else {
            errorMessage = "\(material.name)库存不足"
            return
        }
        recordMutation()
        let bead = DiyBeadSlot(material: material, position: beadSlots.count)
        let insertion = selectedBeadId.flatMap { id in beadSlots.firstIndex { $0.id == id } }.map { $0 + 1 } ?? beadSlots.count
        beadSlots.insert(bead, at: insertion)
        selectedBeadId = bead.id
        finishMutation()
    }

    func setCord(_ material: Material) {
        guard selectedCord?.id != material.id else { return }
        recordMutation()
        selectedCord = material
        finishMutation()
    }

    @discardableResult
    func replaceBead(id: String, with material: Material) -> Bool {
        guard let index = beadSlots.firstIndex(where: { $0.id == id }), material.category != "cord" else { return false }
        guard material.status == "on_shelf" else { errorMessage = "该材料已不可用，请重新选择"; return false }
        let otherCount = count(for: material.id) - (beadSlots[index].materialId == material.id ? 1 : 0)
        guard otherCount < material.stock else { errorMessage = "\(material.name)库存不足"; return false }
        recordMutation()
        beadSlots[index] = DiyBeadSlot(material: material, position: index, slotId: id)
        selectedBeadId = id
        finishMutation()
        return true
    }

    func duplicateSelectedBead() {
        guard let selectedBeadId,
              let index = beadSlots.firstIndex(where: { $0.id == selectedBeadId }),
              beadSlots.count < 60 else { return }
        let source = beadSlots[index]
        guard let material = materials.first(where: { $0.id == source.materialId && $0.spec == source.spec && $0.status == "on_shelf" }) else {
            errorMessage = "该材料已不可用，请重新选择"
            return
        }
        guard count(for: material.id) < material.stock else {
            errorMessage = "\(material.name)库存不足"
            return
        }
        recordMutation()
        let copy = DiyBeadSlot(material: source.materialSnapshot, position: index + 1)
        beadSlots.insert(copy, at: index + 1)
        self.selectedBeadId = copy.id
        finishMutation()
    }

    func removeSelectedBead() {
        guard let selectedBeadId else { return }
        removeBead(id: selectedBeadId)
    }

    func removeBead(id: String) {
        guard let index = beadSlots.firstIndex(where: { $0.id == id }) else { return }
        recordMutation()
        beadSlots.remove(at: index)
        selectedBeadId = beadSlots.indices.contains(index)
            ? beadSlots[index].id
            : beadSlots.last?.id
        finishMutation()
    }

    func moveBead(id: String, to targetIndex: Int) {
        guard let sourceIndex = beadSlots.firstIndex(where: { $0.id == id }),
              beadSlots.count > 1 else { return }
        let destination = min(max(0, targetIndex), beadSlots.count - 1)
        guard sourceIndex != destination else { return }
        recordMutation()
        let bead = beadSlots.remove(at: sourceIndex)
        beadSlots.insert(bead, at: destination)
        selectedBeadId = id
        finishMutation()
    }

    func setWristSize(_ value: Int) {
        guard value != wristSizeMm, (140...200).contains(value) else { return }
        recordMutation()
        wristSizeMm = value
        finishMutation()
    }

    func setFitAllowance(_ value: Double) {
        guard value != fitAllowanceMm, (0...30).contains(value) else { return }
        recordMutation()
        fitAllowanceMm = value
        finishMutation()
    }

    func removeFromCart(_ item: DiyCartItem) {
        recordMutation()
        if item.material.category == "cord" {
            selectedCord = nil
        } else {
            beadSlots.removeAll { $0.materialId == item.material.id }
            if selectedBeadId.map({ id in beadSlots.contains { $0.id == id } }) != true {
                selectedBeadId = beadSlots.first?.id
            }
        }
        finishMutation()
    }

    func changeQuantity(_ item: DiyCartItem, delta: Int) {
        if delta > 0 {
            addToCart(item.material)
        } else if let bead = beadSlots.last(where: { $0.materialId == item.material.id }) {
            removeBead(id: bead.id)
        }
    }

    func clearCart() {
        guard !beadSlots.isEmpty || selectedCord != nil else { return }
        recordMutation()
        beadSlots.removeAll()
        selectedCord = nil
        selectedBeadId = nil
        finishMutation()
    }

    func undo() {
        guard let snapshot = undoStack.popLast() else { return }
        redoStack.append(currentSnapshot())
        apply(snapshot)
        updateHistoryState()
        persistDraft(stateText: "已撤销")
    }

    func redo() {
        guard let snapshot = redoStack.popLast() else { return }
        undoStack.append(currentSnapshot())
        apply(snapshot)
        updateHistoryState()
        persistDraft(stateText: "已重做")
    }

    // MARK: - Design document
    // The proposal has already been checked against the live catalog. Only
    // apply it after the user explicitly accepts replacing any existing draft.
    func applyProposal(beads: [DiyBeadSlot], cord: Material, wrist: Int, name: String, allowance: Double = 8) {
        recordMutation()
        currentDesign = nil
        designName = String(name.prefix(40))
        designDescription = ""
        apply(DiyEditorSnapshot(beads: beads, cord: cord, wristSizeMm: wrist, fitAllowanceMm: allowance))
        finishMutation()
    }

    func designDocument() -> DiyDesignDocument {
        let orderedBeads = beadSlots.enumerated().map { index, bead -> DiyBeadSlot in
            var value = bead
            value.position = index
            return value
        }
        let cordItem = cartItems.first(where: { $0.material.category == "cord" }).map(makeOrderItem)
        return DiyDesignDocument(
            wristSizeMm: wristSizeMm,
            fitAllowanceMm: fitAllowanceMm,
            beads: orderedBeads,
            cord: cordItem,
            items: cartItems.map(makeOrderItem)
        )
    }

    func restoreDesignData(_ raw: String, persist: Bool = true) {
        guard let data = raw.data(using: .utf8) else { return }
        let decoder = JSONDecoder()
        if let document = try? decoder.decode(DiyDesignDocument.self, from: data),
           document.version == DiyDesignDocument.currentVersion {
            fitAllowanceMm = document.fitAllowanceMm
            apply(document)
            if persist { persistDraft(stateText: "已恢复设计") }
            return
        }

        let legacyItems: [DiyOrderItem]?
        if let direct = try? decoder.decode([DiyOrderItem].self, from: data) {
            legacyItems = direct
        } else if let wrapped = try? decoder.decode(LegacyDiyDesignEnvelope.self, from: data) {
            legacyItems = wrapped.items ?? wrapped.materials
        } else {
            legacyItems = nil
        }
        guard let legacyItems else { return }
        applyLegacyItems(legacyItems)
        if persist { persistDraft(stateText: "旧设计已转换") }
    }

    var isDesignOwner: Bool { currentDesign?.userId == authStore.userId }
    func copyCurrentDesign() async -> Bool {
        guard let currentDesign, !isSubmitting else { return false }
        isSubmitting = true; defer { isSubmitting = false }
        do {
            let copy: DiyDesign = try await apiClient.request(.diyDesignCopy(currentDesign.id))
            self.currentDesign = copy; designName = copy.name; designDescription = copy.description ?? ""
            if let raw = copy.designData { restoreDesignData(raw) }
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }
    func setPublication(_ published: Bool, tags: DiyDesignTags? = nil) async {
        guard let design = currentDesign, !isSubmitting else { return }
        guard !published || design.publicationEligibility?.canPublish == true else {
            errorMessage = design.publicationEligibility?.localizedMessage ?? L10n.text("发布资格暂不可用，请刷新后重试")
            return
        }
        errorMessage = nil
        isSubmitting = true; defer { isSubmitting = false }
        do {
            let request = DiyDesignStatusRequest(revision: design.revision ?? 1, status: published ? "public" : "private",
                                                 tags: published ? tags : nil)
            currentDesign = try await apiClient.request(.diyDesignStatus(design.id, request))
            successMessage = published ? "作品已发布，可分享与复制" : "作品已转为私密"
        } catch { errorMessage = error.localizedDescription }
    }

    // MARK: - Saving and checkout
    func saveDesign() async -> Bool {
        guard authStore.isLoggedIn else { errorMessage = "请登录后同步设计，当前搭配已保留在本机"; return false }
        guard !beadSlots.isEmpty else {
            errorMessage = "请至少选择一颗珠子"
            return false
        }
        guard let designData = encodeDesignData() else {
            errorMessage = "设计数据生成失败"
            return false
        }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        var request = DiyDesignSaveRequest(
            userId: authStore.userId,
            name: designName,
            designData: designData,
            totalPrice: totalPrice,
            blessServiceCode: nil
        )

        if currentDesign?.userId == authStore.userId {
            request.id = currentDesign?.id; request.revision = currentDesign?.revision
        }
        request.description = designDescription
        do {
            let response: DiyDesignSaveResponse = try await apiClient.request(.diyDesignSave(request))
            currentDesign = try await apiClient.request(.diyDesignById(response.id))
            successMessage = "设计已保存"
            persistDraft(stateText: "设计已同步")
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func checkoutKey(designId: Int64, addressId: Int64, blessing: String?, fromDesign: Bool) -> String {
        let selection = fromDesign ? [] : cartItems.map(makeOrderItem).map {
            [String($0.materialId), $0.spec, String($0.quantity), $0.subtype ?? ""]
        }
        let fields = [[authStore.userId, String(designId), String(addressId), blessing ?? "", fromDesign ? "square" : "cart"]] + selection
        return "diy.checkout." + Data(fields.flatMap { row in row.map { "\($0.utf8.count):\($0)" } }.joined().utf8).base64EncodedString()
    }

    func hasPendingCheckout(designId: Int64, addressId: Int64, blessing: String?, fromDesign: Bool) -> Bool {
        draftStore.data(forKey: checkoutKey(designId: designId, addressId: addressId, blessing: blessing, fromDesign: fromDesign)) != nil
    }

    func createOrder(designId: Int64, addressId: Int64, blessServiceCode: String?, expectedBlessFee: Double) async -> DiyOrder? {
        await checkout(designId: designId, addressId: addressId, blessing: blessServiceCode, fee: expectedBlessFee, fromDesign: false)
    }

    func createOrderFromDesign(designId: Int64, addressId: Int64, blessServiceCode: String?, expectedBlessFee: Double) async -> DiyOrder? {
        await checkout(designId: designId, addressId: addressId, blessing: blessServiceCode, fee: expectedBlessFee, fromDesign: true)
    }

    private func checkout(designId: Int64, addressId: Int64, blessing: String?, fee: Double, fromDesign: Bool) async -> DiyOrder? {
        guard !isSubmitting else { return nil }
        isSubmitting = true
        defer { isSubmitting = false }
        errorMessage = nil
        let key = checkoutKey(designId: designId, addressId: addressId, blessing: blessing, fromDesign: fromDesign)
        do {
            let request: DiyOrderCreateRequest
            if let saved = draftStore.data(forKey: key) {
                request = try JSONDecoder().decode(DiyOrderCreateRequest.self, from: saved)
            } else {
                let items = fromDesign ? [] : cartItems.map(makeOrderItem)
                guard await refreshOrderAvailability(designId: designId, items: fromDesign ? nil : items) else { return nil }
                request = DiyOrderCreateRequest(userId: authStore.userId, designId: designId, items: items,
                    blessServiceCode: blessing, addressId: addressId, expectedBlessFee: fee, requestId: UUID().uuidString)
                draftStore.set(try JSONEncoder().encode(request), forKey: key)
            }
            let endpoint: Endpoint = fromDesign
                ? .diyOrderCreateFromDesign(designId, DiyDesignOrderCreateRequest(userId: request.userId, blessServiceCode: request.blessServiceCode,
                      addressId: request.addressId, expectedBlessFee: request.expectedBlessFee, requestId: request.requestId))
                : .diyOrderCreate(request)
            let order: DiyOrder = try await apiClient.request(endpoint)
            draftStore.set(key, forKey: "diy.checkout.order." + order.orderNo)
            currentOrder = order
            successMessage = "订单已创建"
            return order
        } catch {
            if case let APIError.serverError(code, _) = error, code == 40908 || code == 40909 { draftStore.removeObject(forKey: key) }
            await refreshConsecrations(after: error)
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func createPayment(for order: DiyOrder) async -> PaymentCreateResult? {
        guard !isSubmitting else { return nil }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }
        do {
            return try await CashCheckout.pay("diy_order", order.orderNo)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func loadPayment(id: Int64) async -> PaymentRecord? {
        do {
            let payment: PaymentRecord = try await apiClient.request(.paymentById(id))
            if payment.status == "success", let key = draftStore.string(forKey: "diy.checkout.order." + payment.orderNo) {
                draftStore.removeObject(forKey: key)
                draftStore.removeObject(forKey: "diy.checkout.order." + payment.orderNo)
            }
            currentPayment = payment
            return payment
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: - Private editor helpers
    private var draftKey: String {
        "askxuan.diy.document.v2.\(authStore.userId.isEmpty ? "guest" : authStore.userId)"
    }

    private func recordMutation() {
        undoStack.append(currentSnapshot())
        if undoStack.count > 50 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    private func finishMutation() {
        normalizePositions()
        syncCartItems()
        updateHistoryState()
        persistDraft(stateText: "草稿已自动保存")
    }

    private func currentSnapshot() -> DiyEditorSnapshot {
        DiyEditorSnapshot(beads: beadSlots, cord: selectedCord, wristSizeMm: wristSizeMm, fitAllowanceMm: fitAllowanceMm)
    }

    private func apply(_ snapshot: DiyEditorSnapshot) {
        beadSlots = snapshot.beads
        selectedCord = snapshot.cord
        wristSizeMm = snapshot.wristSizeMm
        fitAllowanceMm = snapshot.fitAllowanceMm
        selectedBeadId = beadSlots.first?.id
        normalizePositions()
        syncCartItems()
    }

    private func apply(_ document: DiyDesignDocument) {
        fitAllowanceMm = min(max(document.fitAllowanceMm, 0), 30)
        beadSlots = Array(document.beads.prefix(60)).sorted { $0.position < $1.position }
        wristSizeMm = min(max(document.wristSizeMm, 140), 200)
        let cordItem = document.cord ?? document.items.first { $0.subtype == "cord" }
        selectedCord = cordItem.map(material(from:))
        selectedBeadId = beadSlots.first?.id
        undoStack.removeAll()
        redoStack.removeAll()
        normalizePositions()
        syncCartItems()
        updateHistoryState()
    }

    private func applyLegacyItems(_ items: [DiyOrderItem]) {
        beadSlots.removeAll()
        selectedCord = nil
        for item in items where item.quantity > 0 {
            if item.subtype == "cord" {
                selectedCord = material(from: item)
                continue
            }
            for _ in 0..<min(item.quantity, max(0, 60 - beadSlots.count)) {
                beadSlots.append(DiyBeadSlot(item: item, position: beadSlots.count))
            }
        }
        selectedBeadId = beadSlots.first?.id
        undoStack.removeAll()
        redoStack.removeAll()
        normalizePositions()
        syncCartItems()
        updateHistoryState()
    }

    private func normalizePositions() {
        for index in beadSlots.indices {
            beadSlots[index].position = index
        }
    }

    private func syncCartItems() {
        var order: [String] = []
        var grouped: [String: DiyCartItem] = [:]
        for bead in beadSlots {
            let key = "\(bead.materialId)|\(bead.skuId ?? 0)|\(bead.spec)"
            if grouped[key] == nil {
                order.append(key)
                let liveMaterial = materials.first { $0.id == bead.materialId && $0.spec == bead.spec }
                grouped[key] = DiyCartItem(material: liveMaterial ?? bead.materialSnapshot, quantity: 1)
            } else {
                grouped[key]?.quantity += 1
            }
        }
        cartItems = order.compactMap { grouped[$0] }
        if let selectedCord {
            cartItems.append(DiyCartItem(material: selectedCord, quantity: 1))
        }
    }

    private func updateHistoryState() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    private func makeOrderItem(_ cartItem: DiyCartItem) -> DiyOrderItem {
        DiyOrderItem(
            materialId: cartItem.material.id,
            materialName: cartItem.material.name,
            spec: cartItem.material.spec,
            unitPrice: cartItem.material.unitPrice,
            quantity: cartItem.quantity,
            subtype: cartItem.material.category
        )
    }

    private func material(from item: DiyOrderItem) -> Material {
        Material(
            id: item.materialId,
            name: item.materialName,
            spec: item.spec,
            unitPrice: item.unitPrice,
            unit: item.subtype == "cord" ? "条" : "颗",
            category: item.subtype ?? "main_bead",
            fiveElements: nil,
            image: "",
            stock: max(item.quantity, 1),
            status: "on_shelf"
        )
    }

    private func encodeDesignData() -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(designDocument()).asString()
    }

    private func persistDraft(stateText: String) {
        guard let data = try? JSONEncoder().encode(designDocument()) else { return }
        draftStore.set(data, forKey: draftKey)
        draftStateText = stateText
    }

    private func restoreLocalDraft() {
        guard let data = draftStore.data(forKey: draftKey),
              let document = try? JSONDecoder().decode(DiyDesignDocument.self, from: data),
              document.version == DiyDesignDocument.currentVersion else { return }
        apply(document)
        draftStateText = "已恢复本机草稿"
    }
}

struct DiyCartItem: Identifiable, Hashable {
    let id = UUID()
    let material: Material
    var quantity: Int

    var subtotal: Double { material.unitPrice * Double(quantity) }
    var subtotalText: String { AppDateFormatter.moneyText(subtotal) }
}

private extension Data {
    func asString() -> String? {
        String(data: self, encoding: .utf8)
    }
}

/// Keep the public samples in sync with web-h5/src/features/diy/samples.ts.
struct CourtyardBracelet: Identifiable {
    static let names = ["蜜蜡", "青金石", "岫玉", "星月菩提"]
    let main: Material
    let cord: Material
    let beads: [DiyBeadSlot]
    let price: Double
    var id: Int64 { main.id }

    static func count(wrist: Int, allowance: Double) -> Int {
        Int(((Double(wrist) + allowance) / 10 + Double.pi).rounded())
    }

    static func available(in inventory: [Material], count: Int = 16) -> [Self] {
        guard (1...60).contains(count) else { return [] }
        let stock = inventory.filter { $0.status == "on_shelf" && $0.stock > 0 && $0.unitPrice.isFinite && $0.unitPrice >= 0 }
        func round(_ name: String) -> Material? {
            stock.first { $0.category == "main_bead" && $0.name == name && $0.shape == "round" && $0.diameterMm == 10 }
        }
        guard let accent = round("小叶紫檀圆珠"), let cord = stock.first(where: { $0.category == "cord" && $0.name == "弹力绳" }) else { return [] }
        let accents = (count + 1) / 4
        guard accent.stock >= accents else { return [] }
        return names.compactMap { name in
            guard let main = round(name), main.stock >= count - accents else { return nil }
            let slots = (0..<count).map { index in
                let material = index % 4 == 2 ? accent : main
                return DiyBeadSlot(material: material, position: index, slotId: "sample-\(material.id)-\(index)")
            }
            let total = cord.unitPrice + Double(accents) * accent.unitPrice + Double(count - accents) * main.unitPrice
            return Self(main: main, cord: cord, beads: slots, price: total)
        }
    }
}
