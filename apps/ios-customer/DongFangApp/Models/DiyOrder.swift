//
//  DiyOrder.swift
//  DongFangApp
//
//  DIY 手串数据模型（对齐 diy-service）：设计 / 订单 / 材料 / 加持任务。
//

import Foundation

/// Wire values and display order match the published gallery.
struct DiyDesignTags: Codable, Hashable {
    static let elements: [(code: String, label: String)] = [
        ("metal", "金"), ("wood", "木"), ("water", "水"),
        ("fire", "火"), ("earth", "土")
    ]
    static let meaningsOptions: [(code: String, label: String)] = [
        ("study", "助力学业"), ("social", "提升人缘"), ("love", "爱情姻缘"),
        ("wealth", "招财守财"), ("peace", "健康平安"), ("protection", "辟邪护身"),
        ("warding", "防小人"), ("career", "事业顺遂"), ("purify", "净化磁场"),
        ("calm", "稳定情绪"), ("sleep", "安神助眠"), ("benefactor", "招贵人"),
        ("communication", "沟通表达"), ("confidence", "自信气场"), ("beauty", "美容养颜"),
        ("vitality", "活力气血")
    ]
    var fiveElements: [String] = []
    var meanings: [String] = []

    var labels: [String] {
        Self.elements.filter { fiveElements.contains($0.code) }.map(\.label)
            + Self.meaningsOptions.filter { meanings.contains($0.code) }.map(\.label)
    }
}

/// DIY 设计
struct DiyDesign: Codable, Identifiable, Hashable {
    var authorName: String? = nil
    var useCount: Int? = nil
    var fiveElements: [String]? = nil
    var meanings: [String]? = nil
    var tags: DiyDesignTags {
        DiyDesignTags(fiveElements: fiveElements ?? [], meanings: meanings ?? [])
    }
    var tagLabels: [String] { tags.labels }
    var revision: Int64? = nil
    var sourceDesignId: Int64? = nil
    var sourcePublicationId: Int64? = nil
    var publicationEligibility: DiyPublicationEligibility? = nil
    var publication: DiyPublication? = nil
    var draftChanged: Bool? = nil
    var description: String? = nil
    let id: Int64
    let designNo: String?
    let userId: String?
    let name: String
    let designData: String?      // JSON: 材料配置
    let totalPrice: Double
    let status: String           // private/public/pending_review/approved/rejected
    let blessServiceCode: String?
    let createTime: String?

    enum CodingKeys: String, CodingKey {
        case authorName, useCount, fiveElements, meanings
        case id, name, status, revision, sourceDesignId, sourcePublicationId, description
        case publicationEligibility, publication, draftChanged
        case designNo, userId, designData, totalPrice, blessServiceCode, createTime
    }
}

/// Publication is authorized by the service after payment and order confirmation.
/// An existing order number alone does not grant permission to publish.
struct DiyPublicationEligibility: Codable, Hashable {
    let canPublish: Bool
    let reason: String
    let message: String
    let orderId: Int64?
    let orderNo: String?
    let designRevision: Int64?

    var localizedMessage: String {
        switch reason {
        case "ready": return L10n.text("订单已付款且款式、用料和价格已确认，可以发布")
        case "order_required": return L10n.text("完成设计并下单，付款且确认款式、用料和价格后可发布")
        case "payment_required": return L10n.text("订单完成付款后才可发布")
        case "confirmation_required": return L10n.text("订单已付款，待确认款式、用料和价格后可发布")
        case "design_changed": return L10n.text("草稿已修改，请为当前款式下单并完成付款与定稿确认后发布新定稿")
        case "order_inactive": return L10n.text("定稿订单已取消、退款或处于售后中，暂不可发布")
        case "snapshot_unavailable": return L10n.text("订单缺少有效定稿快照，请重新下单并确认当前款式")
        case "moderation_required": return L10n.text("作品已被管理端下架，请修改草稿后重新确认发布资格")
        default: return message
        }
    }
}

/// Immutable, confirmed source used by public viewing, copying, and attribution.
struct DiyPublication: Codable, Hashable {
    let id: Int64
    let designRevision: Int64
    let materialFee: Double
    let publishedAt: String
}

/// 可恢复的有序手串设计文档。items 保留给现有服务端下单解析器使用。
struct DiyDesignDocument: Codable, Hashable {
    static let currentVersion = 2

    let version: Int
    var wristSizeMm: Int
    var fitAllowanceMm: Double
    var beads: [DiyBeadSlot]
    var cord: DiyOrderItem?
    var items: [DiyOrderItem]

    init(wristSizeMm: Int, fitAllowanceMm: Double = 5,
         beads: [DiyBeadSlot], cord: DiyOrderItem? = nil, items: [DiyOrderItem]) {
        self.version = Self.currentVersion
        self.wristSizeMm = wristSizeMm
        self.fitAllowanceMm = fitAllowanceMm
        self.beads = beads
        self.cord = cord
        self.items = items
    }
}

extension DiyDesignDocument {
    /// Web designs may omit display defaults. Keep authored slot order and model data
    /// instead of falling back to the grouped purchase items.
    static func restored(from raw: String) -> Self? {
        let bytes = Data(raw.utf8)
        let decoder = JSONDecoder()
        if let document = try? decoder.decode(Self.self, from: bytes), document.version == currentVersion,
           Set(document.beads.map(\.slotId)).count == document.beads.count,
           document.beads.allSatisfy({ !$0.slotId.isEmpty }) { return document }
        guard let source = try? JSONSerialization.jsonObject(with: bytes) else { return nil }
        let envelope = source as? [String: Any]
        if let version = envelope?["version"] as? Int, version > currentVersion { return nil }
        let original = envelope?["beads"] as? [[String: Any]]
        guard let rows = original ?? (source as? [[String: Any]])
            ?? (envelope?["items"] as? [[String: Any]]) ?? (envelope?["materials"] as? [[String: Any]]) else { return nil }

        var keys = Set<String>()
        var beads = [[String: Any]]()
        var cord = envelope?["cord"] as? [String: Any]
        for (index, row) in rows.enumerated() {
            if row["subtype"] as? String == "cord" { cord = row; continue }
            let quantity = original == nil ? (row["quantity"] as? Int ?? 1) : 1
            guard quantity > 0, beads.count < 60 else { continue }
            let spec = row["spec"] as? String ?? ""
            let diameter = Double(spec.lowercased().replacingOccurrences(of: "mm", with: "")
                .replacingOccurrences(of: "毫米", with: "").trimmingCharacters(in: .whitespaces)) ?? 10
            for _ in 0..<min(quantity, 60 - beads.count) {
                var value = row
                var key = row["slotId"] as? String ?? ""
                if key.isEmpty || keys.contains(key) {
                    key = "restored-\(index)-\(beads.count)"
                    while keys.contains(key) { key += "-" }
                }
                keys.insert(key)
                value["slotId"] = key
                value["position"] = original == nil ? beads.count : (row["position"] as? Int ?? index)
                value["image"] = row["image"] as? String ?? ""
                value["subtype"] = row["subtype"] as? String ?? "main_bead"
                value["diameterMm"] = row["diameterMm"] as? Double ?? ((4...30).contains(diameter) ? diameter : 10)
                beads.append(value)
            }
        }
        guard let bytes = try? JSONSerialization.data(withJSONObject: beads),
              let slots = try? decoder.decode([DiyBeadSlot].self, from: bytes) else { return nil }
        if cord == nil { cord = (envelope?["items"] as? [[String: Any]])?.first { $0["subtype"] as? String == "cord" } }
        var selectedCord: DiyOrderItem?
        if let cord, let bytes = try? JSONSerialization.data(withJSONObject: cord) {
            selectedCord = try? decoder.decode(DiyOrderItem.self, from: bytes)
        }
        return Self(wristSizeMm: envelope?["wristSizeMm"] as? Int ?? 160,
                    fitAllowanceMm: envelope?["fitAllowanceMm"] as? Double ?? 8,
                    beads: slots, cord: selectedCord, items: [])
    }
}

/// 一颗珠子的不可变材料快照与可变珠位。
struct DiyBeadSlot: Codable, Identifiable, Hashable {
    var renderAssets: String? = nil
    let slotId: String
    var position: Int
    let materialId: Int64
    let skuId: Int64?
    let materialName: String
    let spec: String
    let unitPrice: Double
    let subtype: String
    let image: String
    let diameterMm: Double
    let materialType: String?
    let shape: String?
    let colorHex: String?
    let textureKey: String?
    let finish: String?
    let translucency: Double?

    var id: String { slotId }

    init(material: Material, position: Int, slotId: String = UUID().uuidString) {
        self.slotId = slotId
        self.position = position
        self.materialId = material.id
        self.skuId = nil
        self.materialName = material.name
        self.spec = material.spec
        self.unitPrice = material.unitPrice
        self.subtype = material.category
        self.image = material.image
        self.diameterMm = material.resolvedDiameterMm
        self.materialType = material.materialType
        self.shape = material.shape
        self.colorHex = material.colorHex
        self.textureKey = material.textureKey
        self.finish = material.finish
        self.translucency = material.translucency
        self.renderAssets = material.renderAssets
    }

    init(item: DiyOrderItem, position: Int, slotId: String = UUID().uuidString) {
        self.slotId = slotId
        self.position = position
        self.materialId = item.materialId
        self.skuId = item.skuId
        self.materialName = item.materialName
        self.spec = item.spec
        self.unitPrice = item.unitPrice
        self.subtype = item.subtype ?? "main_bead"
        self.image = ""
        self.materialType = nil
        self.shape = nil
        self.colorHex = nil
        self.textureKey = nil
        self.finish = nil
        self.translucency = nil
        self.diameterMm = Material(
            id: item.materialId,
            name: item.materialName,
            spec: item.spec,
            unitPrice: item.unitPrice,
            unit: "颗",
            category: item.subtype ?? "main_bead",
            fiveElements: nil,
            image: "",
            stock: item.quantity,
            status: "on_shelf"
        ).resolvedDiameterMm
    }

    var materialSnapshot: Material {
        Material(
            id: materialId,
            name: materialName,
            spec: spec,
            unitPrice: unitPrice,
            unit: subtype == "cord" ? "条" : "颗",
            category: subtype,
            fiveElements: nil,
            materialType: materialType,
            shape: shape,
            diameterMm: diameterMm,
            colorHex: colorHex,
            textureKey: textureKey,
            finish: finish,
            translucency: translucency, renderAssets: renderAssets,
            image: image,
            stock: 1,
            status: "on_shelf"
        )
    }
}

/// Older orders have only a design snapshot. Its historical prices are not payable amounts.
struct DiyOrderSummary {
    struct Row: Equatable {
        let name: String
        let spec: String
        var quantity: Int?
        let subtotal: Double?
    }

    let title: String
    let rows: [Row]
    let priced: Bool

    init(order: DiyOrder) {
        let snapshot = Self.document(order.designSnapshot)
        let top = snapshot as? [String: Any]
        title = Self.text(top?["name"])
        var lines = (order.items ?? []).compactMap { item -> Row? in
            let name = Self.text(item.materialName)
            guard !name.isEmpty else { return nil }
            return Row(name: name, spec: item.spec, quantity: item.quantity,
                       subtotal: item.unitPrice * Double(item.quantity))
        }
        if lines.isEmpty, let pricing = Self.document(order.pricingSnapshot) as? [String: Any] {
            lines = Self.materials(pricing["items"], priced: true)
        }
        priced = !lines.isEmpty
        if lines.isEmpty {
            let design = Self.document(top?["designData"]) ?? snapshot
            let record = design as? [String: Any]
            lines = Self.materials(record?["items"] ?? design)
            if lines.isEmpty {
                for bead in Self.materials(record?["beads"]) {
                    if let index = lines.firstIndex(where: { $0.name == bead.name && $0.spec == bead.spec }) {
                        lines[index].quantity = (lines[index].quantity ?? 0) + 1
                    } else {
                        lines.append(Row(name: bead.name, spec: bead.spec, quantity: 1, subtotal: nil))
                    }
                }
                if let cord = record?["cord"] { lines += Self.materials([cord]) }
            }
        }
        rows = lines
    }

    private static func document(_ value: Any?) -> Any? {
        guard let raw = value as? String else { return value }
        return try? JSONSerialization.jsonObject(with: Data(raw.utf8))
    }

    private static func text(_ value: Any?) -> String {
        (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func materials(_ value: Any?, priced: Bool = false) -> [Row] {
        guard let list = value as? [Any] else { return [] }
        return list.compactMap { raw in
            guard let item = raw as? [String: Any] else { return nil }
            let name = text(item["materialName"])
            guard !name.isEmpty else { return nil }
            let count = item["quantity"] as? Int
            var total: Double?
            if priced, let price = item["unitPrice"] as? Double, let count {
                total = price * Double(count)
            }
            return Row(name: name, spec: text(item["spec"]), quantity: count, subtotal: total)
        }
    }
}

/// DIY 订单
struct DiyOrder: Codable, Identifiable, Hashable {
    var logistics:DiyOrderLogistics? = nil
    let id: Int64
    let orderNo: String
    let userId: String?
    let designId: Int64
    let materialFee: Double
    let blessFee: Double
    let totalFee: Double
    let status: String
    let paymentStatus: String?
    let addressId: Int64?
    let source: String?
    let creatorId: String?
    let creatorShareRate: Double?
    let originalMaterialFee: Double?
    let priceChanged: Bool?
    let designSnapshot: String?
    let pricingSnapshot: String?
    var items: [DiyOrderItem]?
    var blessingTask: BlessingTask?
    let createTime: String?

    enum CodingKeys: String, CodingKey {
        case id, orderNo, userId, designId, materialFee, blessFee
        case totalFee, status, paymentStatus, addressId, source, creatorId, creatorShareRate
        case originalMaterialFee, priceChanged, designSnapshot, pricingSnapshot
        case items, blessingTask, createTime, logistics
    }

    var consecrationService: BlessingService? {
        struct Snapshot: Decodable { let consecration: BlessingService? }
        guard let data = pricingSnapshot?.data(using: .utf8),
              let service = try? JSONDecoder().decode(Snapshot.self, from: data).consecration,
              service.sourceServiceCode == "S006" else { return nil }
        return service
    }

    var totalFeeText: String { String(format: "¥%.2f", totalFee) }
    var canPay: Bool { status == "pending_review" && paymentStatus == "pending" }
    var statusDisplayText: String {
        if canPay { return "待付款" }
        if status == "pending_review" {
            switch paymentStatus {
            case "refunding": return "退款中"
            case "refunded": return "已退款"
            case "closed", "failed": return "支付未完成"
            default: return "待审核"
            }
        }
        switch status {
        case "pending": return "待付款"
        case "paid":           return "已付款"
        case "making", "in_making": return "制作中"
        case "awaiting_blessing": return "待开光"
        case "blessing", "blessing_in_progress": return "开光中"
        case "awaiting_shipment": return "待发货"
        case "blessing_completed": return "开光完成"
        case "shipped":        return "已发货"
        case "completed":      return "已完成"
        case "cancelled":      return "已取消"
        case "in_return":      return "售后中"
        default:               return status
        }
    }
}

/// DIY 订单明细项
struct DiyOrderItem: Codable, Identifiable, Hashable {
    let id: Int64?
    let orderId: Int64?
    let materialId: Int64
    let skuId: Int64?
    let materialName: String
    let spec: String
    let unitPrice: Double
    let quantity: Int
    let subtype: String?

    enum CodingKeys: String, CodingKey {
        case id, orderId, materialId, skuId, materialName, spec
        case unitPrice, quantity, subtype
    }

    init(materialId: Int64, skuId: Int64? = nil, materialName: String, spec: String,
         unitPrice: Double, quantity: Int, subtype: String? = nil) {
        self.id = nil
        self.orderId = nil
        self.materialId = materialId
        self.skuId = skuId
        self.materialName = materialName
        self.spec = spec
        self.unitPrice = unitPrice
        self.quantity = quantity
        self.subtype = subtype
    }
}

struct DiyOrderAvailabilityIssue: Codable, Hashable, Identifiable {
    let materialId: Int64
    let materialName: String
    let spec: String
    let quantity: Int
    let reason: String
    let message: String

    var id: String { "\(materialId)|\(spec)" }
}

struct DiyOrderAvailability: Codable, Hashable {
    let orderable: Bool
    let materialFee: Double
    let originalMaterialFee: Double
    let priceChanged: Bool
    let issues: [DiyOrderAvailabilityIssue]
}

/// 材料
struct Material: Codable, Identifiable, Hashable {
    var renderAssets: String? = nil
    let id: Int64
    let name: String
    let spec: String
    let unitPrice: Double
    let unit: String
    let category: String         // main_bead/spacer/buddha_head/pendant/tassel/three_way/cord
    let fiveElements: String?
    let materialType: String?
    let shape: String?
    let diameterMm: Double?
    let colorHex: String?
    let textureKey: String?
    let finish: String?
    let translucency: Double?
    let image: String
    let stock: Int
    let status: String

    init(id: Int64, name: String, spec: String, unitPrice: Double, unit: String,
         category: String, fiveElements: String? = nil, materialType: String? = nil,
         shape: String? = nil, diameterMm: Double? = nil, colorHex: String? = nil,
         textureKey: String? = nil, finish: String? = nil, translucency: Double? = nil, renderAssets: String? = nil,
         image: String, stock: Int, status: String) {
        self.id = id
        self.name = name
        self.spec = spec
        self.unitPrice = unitPrice
        self.unit = unit
        self.category = category
        self.fiveElements = fiveElements
        self.materialType = materialType
        self.shape = shape
        self.diameterMm = diameterMm
        self.colorHex = colorHex
        self.textureKey = textureKey
        self.finish = finish
        self.translucency = translucency
        self.renderAssets = renderAssets
        self.image = image
        self.stock = stock
        self.status = status
    }

    var priceText: String { "¥\(String(format: "%.2f", unitPrice))/\(unit)" }

    var resolvedDiameterMm: Double {
        if let diameterMm, diameterMm > 0 { return diameterMm }
        let numeric = spec
            .replacingOccurrences(of: "毫米", with: "")
            .replacingOccurrences(of: "mm", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = Double(numeric), (4...30).contains(value) {
            return value
        }
        switch category {
        case "spacer": return 8
        case "buddha_head", "three_way": return 12
        case "pendant", "tassel": return 14
        case "cord": return 0
        default: return 10
        }
    }

    var categoryDisplay: String {
        switch category {
        case "main_bead":   return "主珠"
        case "spacer":      return "隔珠"
        case "buddha_head": return "佛头"
        case "pendant":     return "吊坠"
        case "tassel":      return "流苏"
        case "three_way":   return "三通"
        case "cord":        return "绳子"
        default:            return category
        }
    }
}

/// 加持任务
struct BlessingTask: Codable, Identifiable, Hashable {
    let id: Int64
    let taskNo: String?
    let diyOrderNo: String?
    let templeCode: String?
    let masterCode: String?
    let status: String            // dispatched/assigned/accepted/in_progress/completed/rejected
    let certificateUrls: [String]?
    let assignTime: String?
    let completeTime: String?
}

// MARK: - 请求体

struct DiyDesignSaveRequest: Codable {
    var id: Int64? = nil
    var revision: Int64? = nil
    var description: String? = nil
    let userId: String
    let name: String
    let designData: String
    let totalPrice: Double
    let blessServiceCode: String?
}

struct DiyDesignSaveResponse: Codable {
    var revision: Int64? = nil
    let id: Int64
}

struct DiyOrderCreateRequest: Codable {
    let userId: String
    let designId: Int64
    let items: [DiyOrderItem]
    let blessServiceCode: String?
    let addressId: Int64
    var expectedBlessFee: Double? = nil
    var requestId: String? = nil
}

struct DiyOrderAvailabilityRequest: Codable {
    let designId: Int64
    let items: [DiyOrderItem]?
}

struct PaymentCreateResult: Codable {
    let id: Int64
    let paymentNo: String
    let payUrl: String?
}

struct PaymentRecord: Codable, Identifiable {
    let id: Int64
    let paymentNo: String
    let orderType: String
    let orderNo: String
    let amount: Double
    let channel: String
    let status: String
    let tradeNo: String?
    let createTime: String
}

extension DiyDesign {
    static let mockDesigns: [DiyDesign] = [
        DiyDesign(id: 1, designNo: "D20260701001", userId: "U001",
                  name: "平安祈福手串", designData: "", totalPrice: 388,
                  status: "public", blessServiceCode: nil, createTime: "2026-07-01"),
        DiyDesign(id: 2, designNo: "D20260701002", userId: "U001",
                  name: "本命年化太岁手串", designData: "", totalPrice: 666,
                  status: "public", blessServiceCode: nil, createTime: "2026-07-01")
    ]
}

struct DiyOrderLogistics:Codable,Hashable {let expressCompany:String;let trackingNo:String;let shipTime:String}

struct DiyDesignStatusRequest: Codable {
    let revision: Int64
    let status: String
    var tags: DiyDesignTags? = nil
}
struct DiyImageCrop: Codable, Hashable { let x, y, width, height, imageWidth, imageHeight: Double }
struct DiyMaterialStudio: Codable, Hashable {
    struct Model: Codable, Hashable {
        let jobId, glbUrl, usdzUrl: String
    }
    let version: Int
    let part, motion, source, templateId: String
    let dimensionsMm, rotation, mount: [Double]
    let connectorMm, rigidFraction: Double
    let photos: [String]
    let model: Model?
    let previewConfirmed: Bool

    var isValid: Bool {
        version == 1 && ((part == "bead" && motion == "fixed") || (part == "hanging" && ["rigid", "flexible"].contains(motion)))
            && ["template", "generated"].contains(source)
            && dimensionsMm.count == 3 && dimensionsMm.allSatisfy { $0.isFinite && (0.5...120).contains($0) }
            && rotation.count == 3 && rotation.allSatisfy { $0.isFinite && (-180...180).contains($0) }
            && mount.count == 3 && mount.allSatisfy { $0.isFinite && (-0.5...0.5).contains($0) }
            && (part != "hanging" || mount[2] < 0.5)
            && connectorMm.isFinite && (part == "bead" ? connectorMm == 0 : (1...30).contains(connectorMm))
            && rigidFraction.isFinite && (0.1...0.9).contains(rigidFraction) && photos.count <= 4
            && (source == "template" || (templateId == "custom" && model != nil))
    }
}

struct DiyRenderAssets: Codable, Hashable {
    var studio: DiyMaterialStudio? = nil
    var imageCrop: DiyImageCrop?
    var attribution: String?
    var beadImageUrl: String?
    var albedoMapUrl: String?
    var normalMapUrl: String?
    var roughnessMapUrl: String?
    var source: String?
    static func parse(_ raw: String?) -> DiyRenderAssets? {
        guard let data = raw?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
    static func url(_ raw: String?) -> URL? {
        guard let raw, !raw.isEmpty, !raw.hasPrefix("//"), !raw.contains("\\"), !raw.contains("\r"), !raw.contains("\n") else { return nil }
        if raw.hasPrefix("/") { return URL(string: raw, relativeTo: AppConfig.baseURL)?.absoluteURL }
        guard let url = URL(string: raw), url.scheme == "https", url.user == nil else { return nil }
        return url
    }
}

// Geometric packing shared in principle with the H5 studio: preserve bead
// diameters and chord distances, distribute any remaining cord evenly.
struct DiyPhysicalLayout {
    let radius: Double
    let angles: [Double]
    let innerMm: Double
    init(slots: [DiyBeadSlot], wrist: Double = 160, allowance: Double = 8) {
        let physical = slots.map(DiyGeometry.dimensions)
        // The cord only touches a pendant at its bail. Its body hangs underneath.
        let suspended = slots.map(DiyGeometry.isSuspended)
        let widths = physical.enumerated().map { i, size in
            suspended[i] ? size.pitchMm : max(size.pitchMm, size.spacingMm)
        }
        let totalPitch = physical.reduce(0) { $0 + $1.pitchMm }
        let mean = totalPitch > 0 ? physical.reduce(0) { $0 + $1.radialMm * $1.pitchMm } / totalPitch : 10
        var r = (wrist + allowance) / (Double.pi * 2) + mean / 2
        let chords = widths.indices.map { (widths[$0] + widths[($0 + 1) % widths.count]) / 2 }
        if slots.count > 2 {
            var low = (chords.max() ?? 10) / 2 + 0.01
            var high = max(r, widths.reduce(0, +))
            for _ in 0..<40 {
                let mid = (low + high) / 2
                let sum = chords.reduce(0) { $0 + 2 * asin(min(1, $1 / (2 * mid))) }
                if sum > Double.pi * 2 { low = mid } else { high = mid }
            }
            r = max(r, high)
        }
        let steps = chords.map { 2 * asin(min(1, $0 / (2 * r))) }
        let slack = max(0, Double.pi * 2 - steps.reduce(0, +))
        let clearance = steps.indices.map { i -> Double in
            let next = (i + 1) % slots.count
            guard suspended[i] && suspended[next] else { return 0 }
            let width = (physical[i].spacingMm + physical[next].spacingMm) / 2
            let needed = 2 * asin(min(1, width / (2 * r))) - steps[i]
            return min(3 * slack / Double(slots.count), max(0, needed))
        }
        let requested = clearance.reduce(0, +)
        let share = requested > 0 ? min(1, slack / requested) : 0
        let gap = slots.isEmpty ? 0 : max(0, slack - requested) / Double(slots.count)
        var angle = -Double.pi / 2
        var result: [Double] = []
        for i in steps.indices {
            result.append(angle)
            angle += steps[i] + clearance[i] * share + gap
        }
        radius = r; angles = result; innerMm = max(0, totalPitch - Double.pi * mean)
    }
}
