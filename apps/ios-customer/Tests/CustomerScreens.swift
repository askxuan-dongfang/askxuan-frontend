import SwiftUI
@testable import DongFangApp

/// Isolated acceptance host only. Business content always comes from the customer app.
@MainActor
struct CustomerScreens: View {
    var didRender: (String) -> Void = { _ in }
    let path: String
    let samples: [String: String]
    @State private var naming = AiNamingInput()
    @State private var decision = AiDecisionInput()
    @State private var loaded: (key: String, view: AnyView)?
    @State private var chartSaved = false

    init(path: String, samples: [String: String], didRender: @escaping (String) -> Void = { _ in }) {
        self.didRender = didRender
        self.path = path
        self.samples = samples
    }

    private var sample: String? {
        guard let id = samples[path]?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty else { return nil }
        return id
    }
    private var key: String { path + "|" + (sample ?? "") }
    private var number: Int64? { sample.flatMap(Int64.init).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        Group {
            if let loaded, loaded.key == key {
                loaded.view.id(key).onAppear { didRender(path) }
            } else {
                ProgressView()
            }
        }
        .task(id: key) {
            guard AppConfig.usingLocalFixture, ["127.0.0.1", "localhost"].contains(APIClient.shared.baseURL.host ?? "") else { return }
            chartSaved = false
            let view = await resolve()
            guard !Task.isCancelled else { return }
            loaded = (key, view)
        }
        .navigationDestination(for: AuthRoute.self) { _ in LoginView() }
        .navigationDestination(for: AiNativeRoute.self) { route in
            switch route {
            case .topic(let code): AiReportTopicEntry(code: code)
            case .report(let id): AiReportWorkspace(reportID: id)
            case .example(let code):
                if let item = AiReportCatalog.examples.first(where: { $0.code == code }) {
                    AiReportExampleView(example: item)
                }
            }
        }
        .navigationDestination(isPresented: $chartSaved) { AiDivinationView(initialSection: "命盘") }
    }

    private func resolve() async -> AnyView {
        let client = APIClient.shared
        switch path {
        case "/c": return AnyView(HomeView())
        case "/c/activities/:id":
            if let sample { return AnyView(NativeMarketingActivityView(id: sample)) }
            let items: HomePromotionList? = try? await client.request(.homePromotions)
            if let item = items?.list.first(where: { $0.isVisible && $0.linkType == "activity" }) {
                return AnyView(NativeMarketingActivityView(id: item.linkValue))
            }
            return AnyView(HomeView())
        case "/c/addresses": return AnyView(AddressListView())
        case "/c/ai": return AnyView(AiDivinationView())
        case "/c/ai/charts": return AnyView(AiDivinationView(initialSection: "命盘"))
        case "/c/ai/charts/:method":
            let method = sample ?? "xiaoliuren"
            let skills: AiSkillListResponse? = try? await client.request(.aiSkills)
            let skill = skills?.list.first { $0.code == method }
            let title = skill?.name ?? AiChart.studios.first { $0.0 == method }?.1 ?? method
            return AnyView(AiChartStudio(code: method, title: title, skill: skill) { _ in chartSaved = true })
        case "/c/ai/examples/:code":
            let items = AiReportCatalog.examples
            if let item = items.first(where: { $0.code == (sample ?? "bazi") }) ?? items.first {
                return AnyView(AiReportExampleView(example: item))
            }
            return AnyView(AiDivinationView())
        case "/c/ai/experiences/:kind":
            return AnyView(AiExperienceView(skill: sample == "decision" ? "decision" : "naming", naming: $naming, decision: $decision))
        case "/c/ai/notes": return AnyView(AiNotebookView())
        case "/c/ai/notes/:noteId":
            if let number { return AnyView(AiSavedNoteView(id: number)) }
            let notes: [AiExperienceNote]? = try? await client.request(.aiNotes(1))
            if let note = notes?.first { return AnyView(AiSavedNoteView(id: note.id)) }
            return AnyView(AiNotebookView())
        case "/c/ai/reports": return AnyView(AiReportLibrary(showsDismissButton: false))
        case "/c/ai/reports/:reportId":
            if let number { return AnyView(AiReportWorkspace(reportID: number)) }
            let reports: [AiReport]? = try? await client.request(.aiReports(1))
            if let report = reports?.first { return AnyView(AiReportWorkspace(reportID: report.id)) }
            return AnyView(AiReportLibrary(showsDismissButton: false))
        case "/c/ai/topics/:code": return AnyView(AiReportTopicEntry(code: sample ?? "bazi"))
        case "/c/announcements": return AnyView(NativeAnnouncementList(role: "customer"))
        case "/c/bookings": return AnyView(OrderListView(initialStatus: "booking"))
        case "/c/bookings/:id":
            if let id = await bookingID() { return AnyView(CustomerBookingDetailView(bookingId: id)) }
            return AnyView(OrderListView(initialStatus: "booking"))
        case "/c/chats": return AnyView(ChatView(initialTab: 1))
        case "/c/chats/:id":
            var id = sample
            if id == nil {
                let page: BookingChatListResponse? = try? await client.request(.chats(page: 1, size: 20))
                id = page?.list.first?.conversationId
            }
            if let id { return AnyView(ChatExperienceView(conversationID: id, role: "customer", accountID: AuthStore.shared.userId)) }
            return AnyView(ChatView(initialTab: 1))
        case "/c/community": return AnyView(ChatView(initialTab: 2))
        case "/c/community/:id":
            if let sample { return AnyView(CommunityPostDetailView(postId: sample)) }
            let page: CommunityPostListResponse? = try? await client.request(.communityFeed(type: nil, beliefCode: nil, page: 1, size: 20))
            if let post = page?.list.first { return AnyView(CommunityPostDetailView(postId: post.id)) }
            return AnyView(ChatView(initialTab: 2))
        case "/c/coupons": return AnyView(CouponView())
        case "/c/courtyard": return AnyView(NativeDiscoveryDestination(route: path))
        case "/c/diy": return AnyView(DiyBraceletView())
        case "/c/diy/:id":
            if let sample, sample.hasPrefix("mine:"), let id = Int64(sample.dropFirst(5)), id > 0 {
                return AnyView(NativeDiscoveryDestination(route: "/c/diy/\(id)?view=mine"))
            }
            if let number { return AnyView(DiyDetailView(designId: number)) }
            let page: PageResponse<DiyDesign>? = try? await client.request(.diyDesigns(page: 1, size: 20))
            if let design = page?.list.first { return AnyView(DiyDetailView(designId: design.id)) }
            return AnyView(DiyBraceletView(initialSection: .plaza))
        case "/c/diy/editor":
            if let number { return AnyView(NativeDiscoveryDestination(route: "/c/diy/editor?design=\(number)")) }
            if sample == "try-on" { return AnyView(CourtyardSampleView()) }
            return AnyView(DiyDesignView())
        case "/c/diy/orders": return AnyView(OrderListView(initialStatus: "diy"))
        case "/c/favorites": return AnyView(FavoritesView())
        case "/c/growth": return AnyView(GrowthView())
        case "/c/intentions/:code":
            return AnyView(NativeDiscoveryDestination(route:"/c/intentions/"+(sample ?? "peace")))
        case "/c/intentions/diy": return AnyView(DiyBraceletView())
        case "/c/live/:id":
            if let number, let room: LiveRoom = try? await client.request(.liveRoomById(number)) {
                return AnyView(LiveViewerView(room: room))
            }
            let rooms: LiveRoomListResponse? = try? await client.request(.liveRooms(masterId: nil, limit: 10))
            if let room = rooms?.list.first { return AnyView(LiveViewerView(room: room)) }
            return AnyView(ChatView(initialTab: 2))
        case "/c/login": return AnyView(LoginView())
        case "/c/masters": return AnyView(MasterListView())
        case "/c/masters/:id", "/c/masters/:id/booking", "/c/masters/:id/consult":
            guard let master = await master() else { return AnyView(MasterListView()) }
            if path.hasSuffix("/booking") {
                if master.manageBy == "temple" { return AnyView(BookingView(master: master)) }
                return AnyView(MasterProfileView(masterId: master.id, initialServiceCode: master.offeredServices.first?.serviceCode))
            }
            return AnyView(MasterProfileView(masterId:master.id,initialAction:path.hasSuffix("/consult") ? "consult":nil))
        case "/c/messages": return AnyView(NativeMessageCenterView())
        case "/c/payments/return":
            if let sample { return AnyView(NativePaymentResult(paymentNo: sample)) }
            return AnyView(WalletView())
        case "/c/points": return AnyView(PointsView())
        case "/c/profile": return AnyView(ProfileView())
        case "/c/quiet": return AnyView(ShifangView(reading: false))
        case "/c/records": return AnyView(WalletView())
        case "/c/review/:kind/:id":
            if let sample {
                let parts = sample.split(whereSeparator: { $0 == ":" || $0 == "/" })
                if let raw = parts.last, let id = Int64(raw), id > 0 {
                    let kind = ["diy", "diy_order"].contains(String(parts[0])) ? "diy_order" : "shop_order"
                    return AnyView(NativeOrderReview(kind: kind, orderID: id))
                }
            }
            let completed: PageResponse<ShopOrder>? = try? await client.request(.shopOrders(status: "completed", page: 1, size: 1))
            if let row = completed?.list.first { return AnyView(NativeOrderReview(kind: "shop_order", orderID: row.id)) }
            let diy: PageResponse<DiyOrder>? = try? await client.request(.diyOrders(userId: AuthStore.shared.userId, status: "completed", page: 1, size: 1))
            if let row = diy?.list.first { return AnyView(NativeOrderReview(kind: "diy_order", orderID: row.id)) }
            return AnyView(OrderListView())
        case "/c/reviews": return AnyView(ReviewListView())
        case "/c/rewards": return AnyView(RewardsView())
        case "/c/rewards/:id":
            if let number { return AnyView(RewardDetailView(id: number)) }
            for kind in ["wheel", "pool"] {
                let rows: [RewardCampaign]? = try? await client.request(.rewardCampaigns(1, kind))
                if let item = rows?.first { return AnyView(RewardDetailView(id: item.id)) }
            }
            return AnyView(RewardsView())
        case "/c/search": return AnyView(NativeGlobalSearchView())
        case "/c/service-progress": return AnyView(JourneyCenterView())
        case "/c/service-progress/:id":
            if let id = await bookingID() { return AnyView(JourneyDetailView(bookingId: id)) }
            return AnyView(JourneyCenterView())
        case "/c/services": return AnyView(ServicesView())
        case "/c/services/:type":
            let service = ServiceType.from(serviceCode: sample ?? "S001") ?? ServiceType(rawValue: sample ?? "")
            if let service { return AnyView(ServiceContainerView(serviceType: service)) }
            return AnyView(ServicesView())
        case "/c/shop": return AnyView(ShopView())
        case "/c/shop/:id":
            if let number { return AnyView(NativeDiscoveryDestination(route: "/c/shop/\(number)")) }
            let page: PageResponse<ShopProduct>? = try? await client.request(.products(categoryId: nil, keyword: nil, page: 1, size: 10))
            if let row = page?.list.first { return AnyView(ShopProductDetailView(product: row)) }
            return AnyView(ShopView())
        case "/c/shop/cart": return AnyView(ShopCartView())
        case "/c/shop/orders": return AnyView(ShopOrderListView())
        case "/c/shop/orders/:id":
            if let number { return AnyView(ShopOrderDetailView(orderId: number)) }
            let page: PageResponse<ShopOrder>? = try? await client.request(.shopOrders(status: nil, page: 1, size: 20))
            if let item = page?.list.first { return AnyView(ShopOrderDetailView(orderId: item.id)) }
            return AnyView(ShopOrderListView())
        case "/c/temples": return AnyView(TempleListView())
        case "/c/temples/:id", "/c/temples/:templeId/booking":
            guard let temple = await temple() else { return AnyView(TempleListView()) }
            if path.hasSuffix("/booking") { return AnyView(BookingView(master: nil, templeId: temple.id, templeName: temple.name)) }
            return AnyView(TempleDetailView(templeId: temple.id, templeName: temple.name))
        case "/c/wallet": return AnyView(WalletView())
        case "/yunxiu": return AnyView(ShifangView(reading: false))
        case "/yunxiu/reading": return AnyView(ShifangView(reading: true))
        default: return AnyView(EmptyView())
        }
    }

    private func bookingID() async -> String? {
        if let id = sample ?? samples["/c/bookings/:id"] { return id }
        let page: PageResponse<Booking>? = try? await APIClient.shared.request(.bookings(userId: nil, status: nil, page: 1, size: 10))
        return page?.list.first?.id
    }

    private func master() async -> Master? {
        if let id = sample ?? samples["/c/masters/:id"] { return try? await APIClient.shared.request(.masterById(id)) }
        let page: PageResponse<Master>? = try? await APIClient.shared.request(.masters(
            type: nil, templeId: nil, manageBy: nil, serviceCode: nil, page: 1, size: 20))
        if path.hasSuffix("/booking") {
            return page?.list.first { $0.manageBy == "temple" && !$0.offeredServices.isEmpty } ?? page?.list.first
        }
        return page?.list.first
    }

    private func temple() async -> Temple? {
        if let id = sample ?? samples["/c/temples/:id"] {
            let detail: TempleDetail? = try? await APIClient.shared.request(.templeById(id))
            return detail?.temple
        }
        let page: PageResponse<Temple>? = try? await APIClient.shared.request(.temples(
            sect: nil, type: nil, serviceCode: nil, page: 1, size: 20))
        return page?.list.first { ($0.serviceCount ?? 0) > 0 } ?? page?.list.first
    }
}
