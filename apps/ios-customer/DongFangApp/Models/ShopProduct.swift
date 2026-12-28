//
//  ShopProduct.swift
//  DongFangApp
//
//  商城商品数据模型（对齐 product-service）。
//

import Foundation

/// 商品
struct ShopProduct: Codable, Identifiable, Hashable {
    let id: Int64
    let productNo: String?
    let name: String
    let categoryId: Int64?
    var categoryName: String?
    let description: String
    let mainImage: String
    let status: String          // draft/on_shelf/off_shelf
    let price: Double
    let marketPrice: Double?
    let stock: Int
    let tags: String?
    var skus: [ProductSku]?
    var images: [ProductImage]?
    let createTime: String?
    let updateTime: String?
    var isExperience: Bool? = nil
    var sourceName: String? = nil
    var sourceUrl: String? = nil
    var sourceNote: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, description, mainImage, status, price, stock, tags, skus, images
        case productNo, categoryId, categoryName, marketPrice, createTime, updateTime
        case isExperience, sourceName, sourceUrl, sourceNote
    }

    var hasNamedOptions: Bool {
        skus?.contains { !$0.specName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !$0.specValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } == true
    }

    var priceText: String { "¥\(String(format: "%.2f", price))" }
    var marketPriceText: String? {
        guard let mp = marketPrice, mp > price else { return nil }
        return "¥\(String(format: "%.2f", mp))"
    }
}

/// 商品 SKU
struct ProductSku: Codable, Identifiable, Hashable {
    let id: Int64
    let productId: Int64?
    let specName: String
    let specValue: String
    let price: Double
    let stock: Int
    let skuNo: String?
}

/// 商品图片
struct ProductImage: Codable, Identifiable, Hashable {
    let id: Int64
    let productId: Int64?
    let imageUrl: String
    let sort: Int
    let type: String            // main/detail
}

/// 商品分类
struct ProductCategory: Codable, Identifiable, Hashable {
    let id: Int64
    let parentId: Int64?
    let name: String
    let level: Int
    let sort: Int?
    var children: [ProductCategory]?
}

// MARK: - Cart and order contracts

struct ShopCartItem: Codable, Identifiable, Hashable {
    var id: String { "\(productId):\(skuId)" }
    let productId: Int64
    let skuId: Int64
    let productName: String
    let skuSpec: String
    let image: String
    let unitPrice: Double
    var quantity: Int
    let stock: Int

    var isExperience: Bool? = nil

    var subtotal: Double { unitPrice * Double(quantity) }
}

struct ShopOrderItemRequest: Codable {
    let productId: Int64
    let skuId: Int64
    let quantity: Int
    // Compatibility snapshots. The server recalculates these fields.
    let productName: String
    let skuSpec: String
    let price: Double
    let image: String
}

struct ShopOrderCreateRequest: Codable {
    let requestId: String
    let userId: String
    let addressId: Int64
    let note: String
    let items: [ShopOrderItemRequest]
    var catalogRevisions: [String: String]? = nil
}

struct ShopOrderCreateResult: Codable {
    let id: Int64
    let orderNo: String
    let totalAmount: Double?
    let payAmount: Double?
}

struct ShopOrder: Codable, Identifiable, Hashable {
    let id: Int64
    let orderNo: String
    let userId: String
    let totalAmount: Double
    let payAmount: Double
    let status: String
    let addressId: Int64
    let note: String
    let items: [ShopOrderItem]?
    var catalogSnapshot: CustomerCatalog.Snapshot? = nil
    var paymentExpireTime: String? = nil
    var freightAmount: Double? = nil
    let logistics: ShopOrderLogistics?
    let createTime: String

    var isExperience: Bool { orderNo.hasPrefix("EXO-") }
    var merchandiseAmount: Double? {
        guard let items, !items.isEmpty else { return nil }
        return items.reduce(0) { $0 + ($1.price * 100).rounded() * Double($1.quantity) } / 100
    }

    var freight: Double? {
        if let freightAmount { return freightAmount }
        guard let merchandiseAmount, (merchandiseAmount * 100).rounded() == (totalAmount * 100).rounded() else { return nil }
        return 0
    }

    var statusText: String {
        switch status {
        case "pending_payment": return "待付款"
        case "paid": return "待发货"
        case "shipped": return "待收货"
        case "completed": return "已完成"
        case "cancelled": return "已取消"
        case "in_return": return "售后中"
        default: return status
        }
    }
}

struct ShopOrderItem: Codable, Identifiable, Hashable {
    let id: Int64
    let orderId: Int64?
    let productId: Int64
    let skuId: Int64?
    let productName: String
    let skuSpec: String?
    let price: Double
    let quantity: Int
    let image: String?
}

struct ShopOrderLogistics: Codable, Hashable {
    let id: Int64
    let orderId: Int64
    let expressCompany: String
    let trackingNo: String
    let shipTime: String
}

extension ShopProduct {
    static let mockProducts: [ShopProduct] = [
        ShopProduct(id: 1, productNo: "P001", name: "天然星月菩提手串",
                    categoryId: 1, categoryName: "手串",
                    description: L10n.text("精选天然星月菩提子，配南红玛瑙隔珠，法师开光加持。"),
                    mainImage: "", status: "on_shelf", price: 388, marketPrice: 588,
                    stock: 100, tags: "开光,菩提", skus: nil, images: nil,
                    createTime: "2026-06-01", updateTime: "2026-06-01"),
        ShopProduct(id: 2, productNo: "P002", name: "檀香线香礼盒",
                    categoryId: 2, categoryName: "香品",
                    description: L10n.text("老山檀香线香，礼盒装，适合居家供养。"),
                    mainImage: "", status: "on_shelf", price: 168, marketPrice: 268,
                    stock: 200, tags: "檀香,供养", skus: nil, images: nil,
                    createTime: "2026-06-01", updateTime: "2026-06-01"),
        ShopProduct(id: 3, productNo: "P003", name: "黄铜莲花酥油灯",
                    categoryId: 3, categoryName: "供灯",
                    description: L10n.text("黄铜莲花灯盏，配酥油灯芯，供灯专用。"),
                    mainImage: "", status: "on_shelf", price: 88, marketPrice: 128,
                    stock: 300, tags: "供灯", skus: nil, images: nil,
                    createTime: "2026-06-01", updateTime: "2026-06-01"),
        ShopProduct(id: 4, productNo: "P004", name: "和田玉平安扣",
                    categoryId: 1, categoryName: "挂件",
                    description: L10n.text("和田玉平安扣，寓意平安吉祥，开光加持。"),
                    mainImage: "", status: "on_shelf", price: 1280, marketPrice: 1880,
                    stock: 30, tags: "开光,和田玉", skus: nil, images: nil,
                    createTime: "2026-06-01", updateTime: "2026-06-01")
    ]
}
