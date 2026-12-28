//
//  Booking.swift
//  DongFangApp
//
//  预约订单数据模型 + 创建请求体（对齐 booking-service）。
//  completed 等待评价，reviewed 为已评价。
//

import Foundation

struct BookingEligibility: Decodable {
    let masterId: String
    let eligible: Bool
    let requirement: String
}

/// 预约状态枚举（snake_case，与后端对齐）
enum BookingStatus: String, Codable, Hashable, CaseIterable {
	case pendingPayment = "pending_payment"
    case pending      = "pending"
    case confirmed    = "confirmed"
    case pendingReceipt = "pending_receipt"
    case inProgress   = "in_progress"
    case reviewed     = "reviewed"
    case cancelled    = "cancelled"
	case completed    = "completed"
    case unknown

    /// 中文展示文本
    var displayText: String {
        switch self {
		case .pendingPayment: return "待支付"
        case .pending:     return "待确认"
        case .confirmed:   return "已确认"
        case .pendingReceipt: return "待确认回执"
        case .inProgress:  return "进行中"
        case .reviewed:    return "已评价"
        case .cancelled:   return "已取消"
		case .completed:   return "已完成"
        case .unknown:     return "状态更新中"
        }
    }

    /// 是否终态
    var isTerminal: Bool {
        self == .reviewed || self == .cancelled || self == .completed
    }
}

/// 预约订单
struct Booking: Codable, Identifiable, Hashable {
    let id: String
    let userId: String
    let templeId: String
    var templeName: String?
    let masterId: String
    var masterName: String?
    let serviceId: String
    let serviceName: String
    let bookingDate: String
    let timeSlot: String
    let meritMoney: Double
    var meritMoneyTier: String?
    var serviceFee: Double?
    var totalFee: Double?
    var paymentStatus: String?
    var paymentExpireTime: String?
    var paymentNo: String?
    var paymentChannel: String?
    var participationMode: String?
    var paymentChannelText: String? {
        switch paymentChannel {
        case "stripe": "Stripe 银行卡"
        case "mock", "demo_balance": "演示支付"
        case nil, "": nil
        default: "历史支付"
        }
    }
    var paymentStatusText: String? {
        switch paymentStatus {
        case "success": "支付成功"
        case "pending": "待支付"
        case "failed": "支付失败"
        case "refunding": "退款中"
        case "refunded": "已退款"
        case "closed": "已关闭"
        case nil, "": nil
        default: "状态更新中"
        }
    }
    var modeLabel: String? {
        switch participationMode {
        case "onsite": "到场"
        case "proxy": "代办"
        default: nil
        }
    }
    var canCancel: Bool { ["pending_payment", "pending", "confirmed", "in_progress"].contains(status) }
    var hasConversation: Bool { ["success", "refunding", "refunded"].contains(paymentStatus ?? "") }
    let status: String
    let note: String
    let createdAt: String

    /// 解析后的状态枚举
    var statusEnum: BookingStatus {
        BookingStatus(rawValue: status) ?? .unknown
    }

    /// 中文状态文本
    var statusDisplayText: String { statusEnum.displayText }

    enum CodingKeys: String, CodingKey {
        case id, userId, templeId, templeName, masterId, masterName
        case serviceId, serviceName, bookingDate, timeSlot, meritMoney
        case meritMoneyTier, serviceFee, totalFee, status, note, createdAt, paymentStatus, paymentExpireTime
        case paymentNo, paymentChannel, participationMode
    }

    init(id: String, userId: String, templeId: String, templeName: String?,
         masterId: String, masterName: String?, serviceId: String, serviceName: String,
         bookingDate: String, timeSlot: String, meritMoney: Double,
         meritMoneyTier: String?, status: String, note: String, createdAt: String) {
        self.id = id
        self.userId = userId
        self.templeId = templeId
        self.templeName = templeName
        self.masterId = masterId
        self.masterName = masterName
        self.serviceId = serviceId
        self.serviceName = serviceName
        self.bookingDate = bookingDate
        self.timeSlot = timeSlot
        self.meritMoney = meritMoney
        self.meritMoneyTier = meritMoneyTier
        self.status = status
        self.note = note
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.userId = try c.decodeIfPresent(String.self, forKey: .userId) ?? ""
        self.templeId = try c.decodeIfPresent(String.self, forKey: .templeId) ?? ""
        self.templeName = try c.decodeIfPresent(String.self, forKey: .templeName)
        self.masterId = try c.decodeIfPresent(String.self, forKey: .masterId) ?? ""
        self.masterName = try c.decodeIfPresent(String.self, forKey: .masterName)
        self.serviceId = try c.decodeIfPresent(String.self, forKey: .serviceId) ?? ""
        self.serviceName = try c.decodeIfPresent(String.self, forKey: .serviceName) ?? ""
        self.bookingDate = try c.decodeIfPresent(String.self, forKey: .bookingDate) ?? ""
        self.timeSlot = try c.decodeIfPresent(String.self, forKey: .timeSlot) ?? ""
        self.meritMoney = try c.decodeIfPresent(Double.self, forKey: .meritMoney) ?? 0
        self.meritMoneyTier = try c.decodeIfPresent(String.self, forKey: .meritMoneyTier)
        self.serviceFee = try c.decodeIfPresent(Double.self, forKey: .serviceFee)
        paymentStatus = try c.decodeIfPresent(String.self, forKey: .paymentStatus)
        paymentNo = try c.decodeIfPresent(String.self, forKey: .paymentNo)
        paymentChannel = try c.decodeIfPresent(String.self, forKey: .paymentChannel)
        participationMode = try c.decodeIfPresent(String.self, forKey: .participationMode)
        paymentExpireTime = try c.decodeIfPresent(String.self, forKey: .paymentExpireTime)
        self.totalFee = try c.decodeIfPresent(Double.self, forKey: .totalFee)
        self.status = try c.decodeIfPresent(String.self, forKey: .status) ?? "unknown"
        self.note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        self.createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
    }

    var orderAmountText: String { String(format: "¥%.2f", totalFee ?? (serviceFee ?? 0) + meritMoney) }

    var meritMoneyText: String {
        meritMoney > 0 ? "¥\(Int(meritMoney))" : "随喜"
    }
}

/// 创建预约请求体（POST /booking）
struct CreateBookingRequest: Codable {
    var manualPayment = true
	let requestId: String
    let templeId: String
    let templeName: String
    let masterId: String
    let masterName: String
    let serviceId: String
    let serviceName: String
    let bookingDate: String
	let slotCode: String
    let timeSlot: String
    let meritMoney: Double
    let meritMoneyTier: String
    let note: String
    let userId: String?

	init(requestId: String, templeId: String, templeName: String, masterId: String, masterName: String,
		 serviceId: String, serviceName: String, bookingDate: String, slotCode: String, timeSlot: String,
         meritMoney: Double, meritMoneyTier: String, note: String, userId: String? = nil) {
		self.requestId = requestId
		self.templeId = templeId
        self.templeName = templeName
        self.masterId = masterId
        self.masterName = masterName
        self.serviceId = serviceId
        self.serviceName = serviceName
        self.bookingDate = bookingDate
		self.slotCode = slotCode
        self.timeSlot = timeSlot
        self.meritMoney = meritMoney
        self.meritMoneyTier = meritMoneyTier
        self.note = note
        self.userId = userId
    }
}

struct CreateBookingResponse: Codable {
	let id: String
	let status: String
	let paymentStatus: String
	let paymentNo: String
	let serviceFee: Double
	let meritMoney: Double
	let totalFee: Double
	let simulated: Bool
}

struct BookingAvailabilityResponse: Codable {
	let templeId: String
	let serviceId: String
	let serviceName: String
	let bookingDate: String
	let serviceFee: Double
	let slots: [AvailableBookingSlot]
}

struct AvailableBookingSlot: Codable, Identifiable, Hashable {
    var participationMode: String? = nil
    var modeLabel: String {
        switch participationMode {
        case "onsite": return "到场"
        case "proxy": return "代办"
        default: return "办理方式待确认"
        }
    }
	let slotCode: String
	let label: String
	let timeRange: String
	let capacity: Int
	let remaining: Int
	let available: Bool

	var id: String { slotCode }
}

struct BookingReviewCreateRequest: Codable {
    let rating: Int
    let content: String
    let images: [String]
}

struct BookingReviewCreateResponse: Codable {
    let reviewId: Int64
}

struct BookingReview: Codable, Identifiable {
    let id: Int64
    let bookingId: String
    let userId: String
    let rating: Int
    let content: String
    let images: [String]
    let masterReply: String
    let createTime: String

    init(from decoder: Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        id = try row.decode(Int64.self, forKey: .id)
        bookingId = try row.decode(String.self, forKey: .bookingId)
        userId = try row.decodeIfPresent(String.self, forKey: .userId) ?? ""
        rating = try row.decode(Int.self, forKey: .rating)
        content = try row.decode(String.self, forKey: .content)
        if let raw = try? row.decode(String.self, forKey: .images) {
            images = (try? JSONDecoder().decode([String].self, from: Data(raw.utf8))) ?? []
        } else {
            images = try row.decodeIfPresent([String].self, forKey: .images) ?? []
        }
        masterReply = try row.decodeIfPresent(String.self, forKey: .masterReply) ?? ""
        createTime = try row.decodeIfPresent(String.self, forKey: .createTime) ?? ""
    }
}

extension Booking {
    static let mockData: [Booking] = [
        Booking(id: "B20260701001", userId: "U001", templeId: "T001",
                templeName: "灵隐寺", masterId: "M001", masterName: "明觉法师（演示）",
                serviceId: "S001", serviceName: "祈福法事",
                bookingDate: "2026-07-05", timeSlot: "09:00-10:00",
                meritMoney: 100, meritMoneyTier: "中额", status: "confirmed",
                note: "为家人祈福", createdAt: "2026-07-01 10:23:00"),
        Booking(id: "B20260701002", userId: "U001", templeId: "T002",
                templeName: "北京白云观", masterId: "M002", masterName: "玄和道长（演示）",
                serviceId: "S005", serviceName: "化太岁法事",
                bookingDate: "2026-07-08", timeSlot: "14:00-15:00",
                meritMoney: 200, meritMoneyTier: "大额", status: "pending",
                note: "本命年化太岁", createdAt: "2026-07-01 11:05:00")
    ]
}
