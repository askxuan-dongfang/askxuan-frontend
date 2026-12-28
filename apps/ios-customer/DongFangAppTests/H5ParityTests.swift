import Testing
import Foundation
@testable import DongFangApp

struct H5ParityTests {
    @Test(arguments: [("0.01", Int64(1)), ("12.34", Int64(1234)), ("100", Int64(10000))])
    func withdrawalUsesExactCents(_ pair: (String, Int64)) { #expect(CreatorWithdrawalInput.cents(pair.0) == pair.1) }
    @Test(arguments: ["-1", "0", "NaN", "1e2", "1.001", " 1", "92233720368547759", "9,99"])
    func rejectsInvalidWithdrawalAmounts(_ amount: String) { #expect(CreatorWithdrawalInput.cents(amount) == nil) }
    @Test @MainActor func regionAndTraditionIntersectWithBeliefAndService() throws {
        let payload = #"{"id":"1","name":"目录示例","regionCode":"southeast_asia","traditionCodes":["theravada"],"beliefCode":"han_buddhism","serviceCodes":["S001"]}"#
        let temple = try JSONDecoder().decode(Temple.self, from: Data(payload.utf8))
        let model = TempleListViewModel()
        model.temples = [temple]; model.selectedRegionCode = "southeast_asia"
        model.selectedTraditionCode = "theravada"; model.selectedServiceCode = "S001"
        #expect(model.filteredTemples.count == 1)
        model.selectedBeliefCode = "daoism"
        #expect(model.filteredTemples.isEmpty)
        model.selectedBeliefCode = ""; model.selectedRegionCode = "mainland"
        #expect(model.filteredTemples.isEmpty)
    }
    @Test @MainActor func priceFilterUsesEnabledStartingPriceAndH5Boundaries() throws {
        let payload = #"{"id":"1","serviceTags":[{"serviceCode":"S001","price":200,"status":"enabled"},{"serviceCode":"S002","price":10,"status":"disabled"}]}"#
        let master = try JSONDecoder().decode(Master.self, from: Data(payload.utf8))
        let model = MasterListViewModel(); model.masters = [master]
        model.selectedPrice = "200元以下"; #expect(model.filteredMasters.isEmpty)
        model.selectedPrice = "200–500元"; #expect(model.filteredMasters.count == 1)
        model.clearFilters()
        #expect(model.filteredMasters.count == 1)
        #expect(model.startingPrice(master) == 200)
    }
}

@MainActor
struct MasterServiceFilterTests {
    private func master(status: String? = "enabled") -> Master {
        var master = Master(id: "service-match", dharmaName: "目录师傅", layName: "", templeId: "T1",
                            templeName: "目录寺院", position: "客堂法师", beliefCode: "han_buddhism",
                            sect: "禅宗", type: "佛教", authStatus: "approved", specialties: ["禅修"],
                            avatar: "", rating: 5, consultEnabled: false)
        master.regionCode = "taiwan"
        master.traditionCodes = ["chan"]
        master.serviceTags = [MasterServiceTag(serviceCode: "S001", price: 200, status: status)]
        return master
    }

    @Test(arguments: [(nil, true), ("", true), ("enabled", true), ("disabled", false), ("off_shelf", false), ("pending", false)] as [(String?, Bool)])
    func serviceFilterRequiresExactCodeAndAvailableStatus(_ sample: (String?, Bool)) {
        let model = MasterListViewModel()
        model.masters = [master(status: sample.0)]
        model.selectedServiceCode = "S001"
        #expect(model.filteredMasters.count == (sample.1 ? 1 : 0))
        model.selectedServiceCode = "S002"
        #expect(model.filteredMasters.isEmpty)
        model.selectedServiceCode = ""
        #expect(model.filteredMasters.count == 1)
    }

    @Test func unavailableOrMissingServiceCannotMatch() {
        let model = MasterListViewModel()
        var noServices = master()
        noServices.serviceTags = nil
        model.masters = [noServices]
        model.selectedServiceCode = "S001"
        #expect(model.filteredMasters.isEmpty)
        noServices.serviceTags = []
        model.masters = [noServices]
        #expect(model.filteredMasters.isEmpty)
    }

    @Test func previewKeepsSelectedServiceVisibleWithoutChangingPriceOrOriginalOrder() {
        let model = MasterListViewModel()
        var record = master()
        record.serviceTags = [
            MasterServiceTag(serviceCode: "S099", price: 1, status: "disabled"),
            MasterServiceTag(serviceCode: "S002", price: 200, status: "enabled"),
            MasterServiceTag(serviceCode: "S003", price: 300, status: nil),
            MasterServiceTag(serviceCode: "S001", price: 500, status: "")
        ]
        let original = record.serviceTags
        #expect(model.previewServices(record).map(\.code) == ["S002", "S003"])
        model.selectedServiceCode = "S001"
        #expect(model.previewServices(record).map(\.code) == ["S001", "S002"])
        #expect(model.startingPrice(record) == 200)
        #expect(record.serviceTags == original)
        model.selectedServiceCode = "S099"
        #expect(model.previewServices(record).map(\.code) == ["S002", "S003"])
        model.clearFilters()
        #expect(model.previewServices(record).map(\.code) == ["S002", "S003"])
    }

    @Test func serviceIntersectsAllDirectoryConditionsAndClearRestoresResults() {
        let model = MasterListViewModel()
        model.masters = [master()]
        model.selectedServiceCode = "S001"
        model.selectedBeliefCode = "han_buddhism"
        model.selectedTraditionCode = "chan"
        model.selectedRegionCode = "taiwan"
        model.searchText = "禪修 目录"
        model.selectedPrice = "200–500元"
        #expect(model.filteredMasters.map(\.id) == ["service-match"])

        model.selectedBeliefCode = "daoism"
        #expect(model.filteredMasters.isEmpty)
        model.selectedBeliefCode = "han_buddhism"
        model.selectedTraditionCode = "pure_land"
        #expect(model.filteredMasters.isEmpty)
        model.selectedTraditionCode = "chan"
        model.selectedRegionCode = "mainland"
        #expect(model.filteredMasters.isEmpty)
        model.selectedRegionCode = "taiwan"
        model.searchText = "不存在"
        #expect(model.filteredMasters.isEmpty)
        model.searchText = "禪修"
        model.selectedPrice = "200元以下"
        #expect(model.filteredMasters.isEmpty)
        model.selectedServiceCode = "disabled-service"

        model.clearFilters()
        #expect(model.selectedServiceCode.isEmpty)
        #expect(model.selectedBeliefCode.isEmpty)
        #expect(model.selectedTraditionCode.isEmpty)
        #expect(model.selectedRegionCode.isEmpty)
        #expect(model.searchText.isEmpty)
        #expect(model.selectedPrice == "全部")
        #expect(model.filteredMasters.map(\.id) == ["service-match"])
    }

    @Test func catalogNamesUseDistinctCodesAcrossEveryDirectoryPage() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MasterServiceCatalogProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = APIClient(session: session)
        client.configureBaseURL(try #require(URL(string: "https://master-service-filter.invalid/api/v1")))
        let model = MasterListViewModel(apiClient: client)
        await model.load()

        #expect(model.errorMessage == nil)
        #expect(model.masters.map(\.id) == ["catalog-first", "catalog-last"])
        #expect(model.filterGroups.map(\.title) == ["提供服务", "价格区间"])
        #expect(model.serviceOptions.map(\.code) == ["", "CUSTOM-ONE", "CUSTOM-TWO", "CATALOG-ONLY"])
        #expect(model.serviceOptions.map(\.name) == ["全部", "祈福", "祈福", "供灯"])
        model.selectedServiceCode = "CUSTOM-ONE"
        #expect(model.filteredMasters.map(\.id) == ["catalog-first"])
        #expect(model.previewServices(try #require(model.filteredMasters.first)).first?.name == "祈福")
        model.selectedServiceCode = "CUSTOM-TWO"
        #expect(model.filteredMasters.map(\.id) == ["catalog-last"], "An identically named disabled tag on the first record must not match")
        model.selectedServiceCode = "CATALOG-ONLY"
        #expect(model.filteredMasters.isEmpty)
        model.clearFilters()
        #expect(Set(model.filteredMasters.map(\.position)) == ["客堂法师", "独立道长"])
        model.searchText = "祈福 禪修"
        #expect(model.filteredMasters.map(\.id) == ["catalog-first"], "Catalog service names and specialties remain searchable")
    }
}

/// A deterministic public catalog transport. No production endpoint or account is used.
private final class MasterServiceCatalogProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let list: [[String: Any]]
        let page = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "page" }?.value ?? "1"
        switch url.path {
        case "/api/v1/masters":
            let isFirst = page == "1"
            list = [["id": isFirst ? "catalog-first" : "catalog-last",
                     "dharmaName": isFirst ? "首位师傅" : "末页师傅",
                     "position": isFirst ? "客堂法师" : "独立道长",
                     "templeName": isFirst ? "目录寺院" : "",
                     "specialties": isFirst ? ["禅修"] : ["讲解"],
                     "serviceTags": isFirst ? [
                        ["serviceCode": "CUSTOM-ONE", "price": 200, "status": "enabled"],
                        ["serviceCode": "CUSTOM-TWO", "price": 100, "status": "disabled"],
                        ["serviceCode": "UNLISTED", "price": 300, "status": "enabled"]
                     ] : [["serviceCode": "CUSTOM-TWO", "price": 220, "status": ""]]]]
        case "/api/v1/service-types":
            list = [("CUSTOM-ONE", "祈福"), ("CUSTOM-TWO", "祈福"), ("CATALOG-ONLY", "供灯")].map {
                ["code": $0.0, "name": $0.1, "category": "service", "priceRange": ""]
            }
        case "/api/v1/beliefs", "/api/v1/beliefs/directory-tags", "/api/v1/regions":
            list = []
        default:
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        do {
            let data = try JSONSerialization.data(withJSONObject: ["code": 0, "message": "fixture", "data": [
                "list": list, "total": url.path.hasSuffix("/masters") ? 2 : list.count,
                "page": Int(page) ?? 1, "size": url.path.hasSuffix("/masters") ? 1 : 100
            ]])
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
}

struct AccountSettingsTests {
    @Test(arguments: ["Qing1234", "abcd", String(repeating: "a", count: 32)])
    func acceptsUsernames(_ name: String) {
        #expect(LoginAccount.validUsername(name))
    }

    @Test(arguments: ["1234", "abc", "old_name", "中文名称", "abc@123", String(repeating: "a", count: 33)])
    func rejectsNewInvalidUsernames(_ name: String) {
        #expect(!LoginAccount.validUsername(name))
    }

    @Test func separatesAccountSettingsFromPublicAuthentication() {
        for path in ["account", "account/username", "password/change"] {
            let endpoint = Endpoint.accountAuth(path: path, body: nil)
            #expect(endpoint.usesSessionAuthorization)
            #expect(endpoint.shouldAttemptTokenRefresh)
        }
        for path in ["login", "email/register", "password/reset"] {
            let endpoint = Endpoint.accountAuth(path: path, body: [:])
            #expect(!endpoint.usesSessionAuthorization)
            #expect(!endpoint.shouldAttemptTokenRefresh)
        }
    }

    @Test func profileAndUsernameAreSeparate() throws {
        let data = Data(#"{"nickname":"山间听雨","mobile":"","avatar":"","gender":"unknown"}"#.utf8)
        let profile = try JSONDecoder().decode(UserProfile.self, from: data)
        let response = Data(#"{"username":"cloud42","emailVerified":false,"usernameChangeDays":50,"nextUsernameChangeAt":"2027-02-09T12:30:00Z"}"#.utf8)
        let account = try JSONDecoder().decode(LoginAccount.self, from: response)
        #expect(profile.nickname == "山间听雨")
        #expect(account.username == "cloud42")
        #expect(account.emailVerified == false)
        #expect(account.usernameChangeDays == 50)
        let timestamp = try #require(account.nextUsernameChangeAt)
        _ = try Date(timestamp, strategy: .iso8601)
    }
}

struct CourtyardSampleTests {
    @Test func liveInventoryControlsCompositionPriceAndSizing() {
        func part(_ id: Int64, _ name: String, stock: Int = 30) -> Material {
            Material(id: id, name: name, spec: "10 mm", unitPrice: id == 9 ? 2 : 1,
                     unit: "颗", category: id == 10 ? "cord" : "main_bead", shape: "round",
                     diameterMm: 10, image: "", stock: stock, status: "on_shelf")
        }
        let main = CourtyardBracelet.names.enumerated().map { part(Int64($0.offset + 1), $0.element) }
        let cord = part(10, "弹力绳")
        let inventory = main + [part(9, "小叶紫檀圆珠"), cord]
        let samples = CourtyardBracelet.available(in: inventory)
        #expect(samples.count == 4)
        for item in samples {
            let positions = item.beads.filter { $0.materialId == 9 }.map(\.position)
            #expect(positions == [2, 6, 10, 14])
            #expect(item.beads.count == 16)
            #expect(item.price == 21)
        }
        let count = CourtyardBracelet.count(wrist: 160, allowance: 8)
        #expect(count == 20)
        #expect(CourtyardBracelet.available(in: inventory, count: count).first?.price == 26)
        #expect(CourtyardBracelet.available(in: main + [part(9, "小叶紫檀圆珠", stock: 3), cord]).isEmpty)
        #expect(CourtyardBracelet.available(in: Array(inventory.dropLast())).isEmpty)
    }
}

struct WishHubTests {
    func resource(_ service: String, temple: String = "temple", title: String = "甲 · 服务", price: Double = 18.5) -> IntentionResource {
        IntentionResource(resourceType: "service", sourceId: "same-source", title: title, subtitle: "", price: price,
                          image: "", orderTarget: "", templeCode: temple, serviceCode: service, masterCode: nil)
    }

    @Test func pagingKeepsSiblingServicesAndUpdatesAnOverlappingRecord() throws {
        var page = WishCatalogPage()
        let first = resource("S001")
        let second = resource("S002")
        let elsewhere = resource("S001", temple: "other")
        try page.append(.init(tags: [], total: 5, list: [first, second, elsewhere], page: 1, size: 3))
        #expect(page.resources.count == 3 && page.more)
        try page.append(.init(tags: [], total: 5, list: [resource("S001", price: 9.95), resource("S003")], page: 2, size: 3))
        #expect(page.resources.count == 4 && !page.more)
        #expect(page.resources[0].price == 9.95)
        #expect(page.resources[1] == second)
        #expect(page.resources[2] == elsewhere)
        #expect(WishOffer.price(18.09) == "¥18.09")
        #expect(WishOffer.price(18.50) == "¥18.5")
        #expect(WishOffer.price(18) == "¥18")
        #expect(!resource("S001", title: "甲（演示）").realTempleService)
        do {
            try page.append(.init(tags: [], total: 0, list: [], page: 4, size: 0))
            Issue.record("不应接受错误页码与页容量")
        } catch {
            #expect(page.page == 2 && page.resources.count == 4)
        }
    }

    @Test func offersCheckTimeModeAndReturnedAppointmentIdentity() {
        let day = "2030-01-01"
        let now = AppDateFormatter.full.date(from: day + " 09:00:00")!
        func slot(_ hour: String, _ mode: String?, available: Bool = true) -> AvailableBookingSlot {
            AvailableBookingSlot(participationMode: mode, slotCode: hour, label: "", timeRange: hour + "-19:00",
                                 capacity: 2, remaining: available ? 2 : 0, available: available)
        }
        let schedule = BookingAvailabilityResponse(
            templeId: "temple", serviceId: "S001", serviceName: "项目", bookingDate: day, serviceFee: 18.09,
            slots: [slot("18:00", "proxy"), slot("08:00", "onsite"), slot("09:00", "onsite"),
                    slot("09:30", "proxy", available: false), slot("11:30", "onsite"), slot("10:00", nil)])
        for (mode, expected) in [("", "10:00"), ("onsite", "11:30"), ("proxy", "18:00")] {
            var result = WishAvailability()
            result.consider(schedule, for: resource("S001"), date: day, mode: mode, now: now)
            #expect(result.offers.first?.slot.slotCode == expected)
            #expect(result.offers.first?.fee == 18.09)
            #expect(result.unspecified && !result.incomplete)
        }
        var mismatch = WishAvailability()
        mismatch.consider(schedule, for: resource("S002"), date: day, mode: "", now: now)
        mismatch.consider(schedule, for: resource("S001", temple: "other"), date: day, mode: "", now: now)
        mismatch.consider(schedule, for: resource("S001"), date: "2030-01-02", mode: "", now: now)
        #expect(mismatch.incomplete && mismatch.offers.isEmpty)
    }

    @Test func pageAndBookingRequestsUseDifferentQueries() {
        let plain = Endpoint.intentionHub(code: "peace", page: 2, size: 30)
        let appointments = Endpoint.intentionHub(code: "peace", page: 1, size: 100, bookingOnly: true)
        #expect(plain.queryItems?.contains(where: { $0.name == "bookingOnly" }) == false)
        #expect(appointments.queryItems?.contains(where: { $0.name == "bookingOnly" && $0.value == "true" }) == true)
    }
}


struct CustomerOrderFlowTests {
    private func diy(snapshot: Any, pricing: [String: Any]? = nil, payment: String = "pending") throws -> DiyOrder {
        func encoded(_ document: Any) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: document), as: UTF8.self)
        }
        var payload: [String:Any] = [
            "id": 1, "orderNo": "DIY", "designId": 2, "materialFee": 22, "blessFee": 0, "totalFee": 22,
            "status": "pending_review", "paymentStatus": payment, "designSnapshot": try encoded(snapshot)
        ]
        if let pricing { payload["pricingSnapshot"] = try encoded(pricing) }
        return try JSONDecoder().decode(DiyOrder.self, from: JSONSerialization.data(withJSONObject: payload))
    }

    @Test func historicalBeadsGroupByNameAndSpecWithoutBillingTheirOldPrices() throws {
        let content: [String:Any] = [
            "beads": [
                ["materialName": "木珠", "spec": "8 mm", "unitPrice": 200],
                ["materialName": "木珠", "spec": "8 mm", "unitPrice": 100],
                ["materialName": "木珠", "spec": "6 mm", "unitPrice": 100],
                ["unknown": true]
            ],
            "cord": ["materialName": "弹力绳", "quantity": 1]
        ]
        let design = String(decoding: try JSONSerialization.data(withJSONObject: content), as: UTF8.self)
        let order = try diy(snapshot: ["name": "旧款", "designData": design])
        let summary = DiyOrderSummary(order: order)
        #expect(summary.title == "旧款")
        #expect(summary.rows.map(\.quantity) == [2, 1, 1])
        #expect(!summary.priced && summary.rows.allSatisfy { $0.subtotal == nil })
        #expect(order.canPay)
    }

    @Test func pricingTakesPriorityOverDesignWhileLiveItemsTakePriorityOverBoth() throws {
        let historic: [[String:Any]] = [["materialName":"木珠", "quantity":3, "unitPrice":200]]
        let price: [[String:Any]] = [["materialName":"材料", "quantity":2, "unitPrice":11]]
        var order = try diy(snapshot: historic, pricing: ["items":price], payment:"refunding")
        let summary = DiyOrderSummary(order: order)
        #expect(summary.priced && summary.rows.first?.subtotal == 22)
        #expect(!order.canPay && order.statusDisplayText == "退款中")
        order.items = [DiyOrderItem(materialId: 8, materialName: "新用料", spec: "", unitPrice: 22, quantity: 1)]
        #expect(DiyOrderSummary(order: order).rows.first?.name == "新用料")
        let old = try diy(snapshot: historic)
        #expect(DiyOrderSummary(order: old).rows.first?.subtotal == nil)
    }

    @Test func freightIsNeverInferredFromDiscountedPayment() throws {
        var data: [String:Any] = [
            "id": 1, "orderNo":"EXO-local", "userId":"1", "addressId":2, "totalAmount": 40, "payAmount": 20,
            "status":"paid", "createTime":"2026-12-26", "note":"",
            "items":[["id": 1, "productId": 2, "productName":"礼盒", "price":10.05, "quantity":3]]
        ]
        func decode() throws -> ShopOrder {
            try JSONDecoder().decode(ShopOrder.self, from: JSONSerialization.data(withJSONObject: data))
        }
        let unresolved = try decode()
        #expect(unresolved.merchandiseAmount == 30.15 && unresolved.freight == nil)
        data["totalAmount"] = 30.15
        #expect(try decode().freight == 0)
        data["freightAmount"] = 9.85
        #expect(try decode().freight == 9.85)
    }
}

struct CustomerJourneyTests {
    @Test func archiveDatesFiltersAndSearchAreRoleScoped() {
        let archive = JourneyScope(route: "/c/service-progress?filter=archive&from=2026-12-30&to=2026-12-31&q=%E4%B8%8A%E9%A6%99&page=2", provider: false)
        #expect(archive.filter == "archive")
        #expect(archive.query == "上香")
        #expect(archive.page == 2)
        #expect(JourneyScope.key(archive.from) == "2026-12-30")
        #expect(JourneyScope.key(archive.to) == "2026-12-31")
        let provider = JourneyScope(route: "/m/fulfillment?filter=revision&page=0", provider: true)
        #expect(provider.filter == "revision" && provider.page == 1)
        let unsupported = JourneyScope(route: "/c/service-progress?filter=revision&page=10001", provider: false)
        #expect(unsupported.filter == "all" && unsupported.page == 1)
        let invalid = JourneyScope(route: "/c/service-progress?filter=archive&from=2026-02-29&to=2026-1-1", provider: false)
        #expect(invalid.from == nil && invalid.to == nil)
    }

    @Test func notebookSupportsHistoricPrivateFields() throws {
        let raw = #"{"id":2,"createdAt":"2026-10-04T15:42:01+08:00","data":{"input":{"skill":"naming","naming":{"purpose":"pen","style":"nature","surname":"","avoid":""}},"result":{"skill":"naming","version":"2026-09-21.1","basis":"依据","summary":"一个名字","nextSteps":[]}}}"#
        let item = try JSONDecoder().decode(AiExperienceNote.self, from: Data(raw.utf8))
        #expect(item.data.favorites.isEmpty && item.data.note.isEmpty)
        #expect(item.displayTime == "2026-10-04 15:42")
    }

    @Test func experienceChecksMatchNamingAndComparisonRules() {
        var request = AiExperienceInput(skill: "naming", naming: .init(surname: "欧阳"))
        #expect(request.validationIssue == nil)
        request.naming?.avoid = "alpha"
        #expect(request.validationIssue != nil)
        request.naming?.avoid = ""
        request.naming?.purpose = "pen"
        #expect(request.validationIssue != nil)
        var decision = AiDecisionInput()
        decision.a = "散步"
        decision.b = "  散步 "
        request = AiExperienceInput(skill: "decision", decision: decision)
        #expect(request.validationIssue != nil)
        request.decision?.b = "读书"
        #expect(request.validationIssue == nil)
        request.decision?.factors = [.init(label: "时间", weight: 0, a: 2, b: 2),
                                     .init(label: "心情", weight: 0, a: 4, b: 5)]
        #expect(request.validationIssue != nil)
        request.decision?.factors[0].weight = 2
        #expect(request.validationIssue == nil)
        request.decision?.factors[1].label = "时间"
        #expect(request.validationIssue != nil)
    }
}

struct CouponTermsTests {
    @Test(arguments: [(0.8, "8折"), (0.85, "8.5折"), (8.5, "8.5折"), (1.0, "1折"), (10.0, "10折")])
    func discountUnits(_ example: (Double, String)) {
        let coupon = UserCoupon(id: 1, couponId: 1, couponNo: "", userId: "1", status: "unused",
                                orderNo: "", useTime: "", createdAt: "", name: "示例", type: "discount",
                                value: example.0, minAmount: 9.99, endTime: "")
        #expect(coupon.valueText == example.1)
        #expect(coupon.minimumText == "9.99")
    }
}
