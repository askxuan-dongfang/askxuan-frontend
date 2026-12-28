//
//  BookingViewModel.swift
//  DongFangApp
//
//  预约下单 ViewModel：选服务/选时间/填信息/提交。
//  状态值 snake_case：pending/confirmed/in_progress/reviewed/cancelled
//

import SwiftUI

@MainActor
final class BookingViewModel: ObservableObject {
    /// 预约的法师（nil = 全寺执行，不指定法师）
    let master: Master?
    /// 预约的寺院（法师为空时必填）
    let templeId: String
    let templeName: String
    /// 服务类型上下文：从服务详情页进入时锁定该服务
    let serviceType: ServiceType?

    // MARK: - 表单字段
	@Published var services: [TempleServiceInfo] = []
	@Published var selectedServiceId: String = ""
    @Published var selectedDateIndex: Int = 0
	@Published var availableSlots: [AvailableBookingSlot] = []
	@Published var selectedSlotCode: String = ""
    @Published var selectedMeritTier: MeritTier = .medium
    @Published var customMeritMoney: String = ""
    @Published var note: String = ""

    // MARK: - 状态
    @Published var isLoading: Bool = false
    @Published var isSubmitting: Bool = false
    @Published var isLoadingAvailability: Bool = false
    @Published var errorMessage: String? = nil
	@Published var submittedBooking: CreateBookingResponse? = nil
    @Published var showSuccess: Bool = false

    // MARK: - 选项数据
    let meritTiers: [MeritTier] = MeritTier.allCases

    /// 可选日期（未来 14 天）
    lazy var upcomingDates: [Date] = AppDateFormatter.upcomingDates(days: 14)

    private let apiClient: APIClient
    private let authStore: AuthStore
    private var availabilityGeneration = 0
    private let participationMode: String
    private let recommended: (service: String, date: String?, slot: String?)?
    var needsFreshSelection: Bool {
        !isLoadingAvailability && recommended?.date == AppDateFormatter.day.string(from: selectedDate)
            && selectedSlotCode.isEmpty && recommended?.slot != nil
    }

    init(master: Master?,
         templeId: String,
         templeName: String,
         serviceType: ServiceType? = nil,
         recommended: (service: String, date: String?, slot: String?)? = nil,
         participationMode: String = "",
         apiClient: APIClient = .shared,
         authStore: AuthStore? = nil) {
        self.master = master
        self.templeId = templeId
        self.templeName = templeName
        self.serviceType = serviceType
        self.recommended = recommended
        self.participationMode = ["onsite", "proxy"].contains(participationMode) ? participationMode : ""
        self.apiClient = apiClient
        self.authStore = authStore ?? .shared
        if let date = recommended?.date, let index = upcomingDates.prefix(7).firstIndex(where: { AppDateFormatter.day.string(from: $0) == date }) {
            selectedDateIndex = index
        }
    }

    // MARK: - 计算属性
    var selectedDate: Date {
        upcomingDates[selectedDateIndex]
    }

    var selectedDateText: String {
        let day = AppDateFormatter.day.string(from: selectedDate)
        let label = AppDateFormatter.dayLabel(for: selectedDate)
        return "\(day) \(label)"
    }

    var finalMeritMoney: Double {
        if !customMeritMoney.isEmpty, let v = Double(customMeritMoney), v > 0 {
            return v
        }
        return selectedMeritTier.amount
    }

    var meritMoneyText: String {
        AppDateFormatter.moneyText(finalMeritMoney)
    }

    var canSubmit: Bool {
		!isSubmitting && !isLoadingAvailability && selectedService != nil && selectedSlot != nil
    }

	var selectedService: TempleServiceInfo? { services.first { $0.serviceCode == selectedServiceId } }
	var selectedSlot: AvailableBookingSlot? { availableSlots.first { $0.slotCode == selectedSlotCode && $0.available } }
	var serviceFee: Double { selectedService == nil ? 0 : (availabilityServiceFee ?? selectedService?.price ?? 0) }

	/// 大师执行费：大师已配置该服务标签时按标签价分流，否则为 nil（回退原计价）
	var masterTagFee: Double? {
        guard let code = selectedService?.serviceCode else { return nil }
        return master?.serviceFee(at: templeId, for: code)
	}

	/// 展示总额：标签存在 = 大师执行费 + 寺院服务费 + 功德；否则 = 服务费 + 功德
	var displayTotal: Double {
		let tag = masterTagFee ?? 0
		return tag + serviceFee + finalMeritMoney
	}
	private var availabilityServiceFee: Double?

	func loadServices() async {
		isLoading = true
		defer { isLoading = false }
		do {
			let response: TempleServiceListResponse = try await apiClient.request(.templeServices(templeId))
            var list = response.list.filter { item in
                guard (item.status.isEmpty || item.status == "on_shelf"), item.price.isFinite, item.price >= 0 else { return false }
                return master == nil || master?.serviceFee(at: templeId, for: item.serviceCode) != nil
            }
			// 服务详情页进入时锁定当前服务类型
			if let type = serviceType {
				list = list.filter { ServiceType.from(serviceCode: $0.serviceCode) == type }
			}
            if let recommended, !recommended.service.isEmpty {
                list = list.filter { $0.serviceCode == recommended.service || String($0.id) == recommended.service }
            }
			services = list
			if !services.contains(where: { $0.serviceCode == selectedServiceId }) {
				selectedServiceId = services.first?.serviceCode ?? ""
			}
			await refreshAvailability()
		} catch {
			errorMessage = error.localizedDescription
		}
	}

	func refreshAvailability() async {
		availabilityGeneration += 1
		let generation = availabilityGeneration
		let serviceID = selectedServiceId
		let date = AppDateFormatter.day.string(from: selectedDate)
		availableSlots = []
		selectedSlotCode = ""
		availabilityServiceFee = nil
		guard !serviceID.isEmpty else { isLoadingAvailability = false; return }
		isLoadingAvailability = true
		defer { if generation == availabilityGeneration { isLoadingAvailability = false } }
		do {
			let response: BookingAvailabilityResponse = try await apiClient.request(.bookingAvailability(templeId: templeId, serviceId: serviceID, date: date, masterId: master?.id ?? ""))
			guard generation == availabilityGeneration, serviceID == selectedServiceId,
			      date == AppDateFormatter.day.string(from: selectedDate) else { return }
			availabilityServiceFee = response.serviceFee
            availableSlots = response.slots.filter { slot in
                guard participationMode.isEmpty || slot.participationMode == participationMode else { return false }
                guard let start = AppDateFormatter.full.date(from: date + " " + slot.timeRange.prefix(5) + ":00") else { return true }
                return start > Date()
            }
			if !availableSlots.contains(where: { $0.slotCode == selectedSlotCode && $0.available }) {
                let preferred = recommended?.date == date ? recommended?.slot : nil
                selectedSlotCode = availableSlots.first(where: { $0.available && (preferred == nil || $0.slotCode == preferred) })?.slotCode ?? ""
			}
		} catch {
			guard generation == availabilityGeneration else { return }
			availableSlots = []
			selectedSlotCode = ""
			errorMessage = error.localizedDescription
		}
	}

    // MARK: - 提交
    func submit() async {
        guard canSubmit else { return }
        isSubmitting = true
        errorMessage = nil

        let bookingDate = AppDateFormatter.day.string(from: selectedDate)
		guard let service = selectedService, let slot = selectedSlot else { isSubmitting = false; return }
		let request = CreateBookingRequest(
			requestId: UUID().uuidString,
            templeId: templeId,
            templeName: templeName,
            masterId: master?.id ?? "",
            masterName: master?.dharmaName ?? "",
			serviceId: service.serviceCode,
			serviceName: service.serviceName,
            bookingDate: bookingDate,
			slotCode: slot.slotCode,
			timeSlot: slot.timeRange,
            meritMoney: finalMeritMoney,
            meritMoneyTier: selectedMeritTier.rawValue,
            note: note,
            userId: authStore.userId
        )

        do {
			let booking: CreateBookingResponse = try await apiClient.request(.createBooking(request))
            self.submittedBooking = booking
            self.showSuccess = true
        } catch {
            self.errorMessage = error.localizedDescription
        }
        isSubmitting = false
    }
}

// MARK: - 功德金档位
enum MeritTier: String, CaseIterable, Identifiable {
    case small    = "随喜"
    case medium   = "中额"
    case large    = "大额"
    case jia      = "加增"

    var id: String { rawValue }

    var amount: Double {
        switch self {
        case .small:  return 50
        case .medium: return 100
        case .large:  return 200
        case .jia:    return 500
        }
    }

    var desc: String {
        switch self {
        case .small:  return "¥50 起 · 随喜功德"
        case .medium: return "¥100 · 中额供养"
        case .large:  return "¥200 · 大额供养"
        case .jia:    return "¥500 · 加增供养"
        }
    }
}
