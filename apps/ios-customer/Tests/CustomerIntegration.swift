import Foundation
@testable import DongFangApp

/// Run only in an isolated test host configured for the temporary loopback gateway.
/// Returned evidence excludes login material, record contents and user identifiers.
@MainActor
enum CustomerIntegration {
    enum Failure: Error {
        case fixtureRequired, invalidLogin, addressMismatch, unexpectedState, mockUnavailable
    }

    static func run() async throws -> [String] {
        let base = URL(string: "http://127.0.0.1:28080/api/v1")!
        guard AppConfig.usingLocalFixture, AppConfig.baseURL == base, APIClient.shared.baseURL == base,
              let path = ProcessInfo.processInfo.environment["ASKXUAN_INTEGRATION_LOGIN"],
              path.hasPrefix("/") else { throw Failure.fixtureRequired }
        let login = try JSONDecoder().decode(LoginResponse.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        guard let id = login.userInfo?.userId, !login.accessToken.isEmpty else { throw Failure.invalidLogin }
        let user = String(id)
        // Dedicated local host only. Do not rotate, revoke or copy the shared refresh token.
        let client = APIClient(session: URLSession(configuration: .ephemeral))
        client.configureBaseURL(base)
        AuthStore.shared.didLogin(accessToken: login.accessToken, refreshToken: nil, userId: user,
                                  nickname: nil, avatar: nil, mobile: nil)
        if let raw = ProcessInfo.processInfo.environment["ASKXUAN_LOCAL_PUBLISHED_DESIGN"],
           let id = Int64(raw), id > 0 {
            return try await gallery(id, client: client)
        }
        var evidence: [String] = []
        func check<T: Decodable>(_ endpoint: Endpoint, _ type: T.Type, count: ((T) -> Int)? = nil) async -> T? {
            let name = String(endpoint.path.split(separator: "/").first ?? "") + " " + String(describing: type)
            do {
                let value: T = try await client.request(endpoint)
                evidence.append("PASS \(name)" + (count.map { " count=\($0(value))" } ?? ""))
                return value
            } catch APIError.serverError(let code, _) {
                evidence.append("FAIL \(name) business=\(code)")
            } catch APIError.decodingError {
                evidence.append("FAIL \(name) decoding")
            } catch {
                evidence.append("FAIL \(name) network/session")
            }
            return nil
        }

        guard AuthStore.shared.isLoggedIn, AuthStore.shared.userId == user,
              let _ = await check(.userProfile, UserProfile.self) else { throw Failure.invalidLogin }
        let profile = ProfileViewModel()
        await profile.load()
        evidence.append(profile.profile != nil && profile.errorMessage == nil ? "PASS authenticated profile, balance, addresses, bookings and coupons" : "FAIL authenticated profile load")
        _ = await check(.myCoupons(status: nil, page: 1, size: 20), PageResponse<UserCoupon>.self) { $0.list.count }
        let reviews = await check(.reviews(userId: user, page: 1, size: 20), PageResponse<UserReview>.self) { $0.list.count }
        _ = await check(.wallet(mode: "channel", filter: "all", page: 1), CustomerWallet.self) { $0.list.count }
        _ = await check(.wallet(mode: "mock", filter: "all", page: 1), CustomerWallet.self) { $0.list.count }
        _ = await check(.pointsAccount, PointsAccount.self)
        _ = await check(.pointsSearch(1, ""), [PointsProduct].self) { $0.count }
        _ = await check(.pointsOrders(1, status: "pending"), [PointsOrder].self) { $0.count }
        _ = await check(.rewardCampaigns(1, "wheel"), [RewardCampaign].self) { $0.count }
        _ = await check(.rewardEntries(1), [RewardEntry].self) { $0.count }
        _ = await check(.shopOrders(status: nil, page: 1, size: 50), PageResponse<ShopOrder>.self) { $0.list.count }
        _ = await check(.messages(userId: user, isRead: -1, page: 1, size: 20), PageResponse<ChatMessage>.self) { $0.list.count }
        _ = await check(.unreadCount(userId: user), UnreadCountResponse.self)
        _ = await check(.chats(page: 1, size: 20), BookingChatListResponse.self) { $0.list.count }
        let feed = await check(.communityFeed(type: nil, beliefCode: nil, page: 1, size: 20), CommunityPostListResponse.self) { $0.list.count }
        _ = await check(.liveRooms(masterId: nil, limit: 10), LiveRoomListResponse.self) { $0.list.count }
        _ = await check(.aiSkills, AiSkillListResponse.self) { $0.list.count }
        _ = await check(.aiSessions(userId: user, page: 1, size: 20), PageResponse<AiConversation>.self) { $0.list.count }
        _ = await check(.aiTopics, [AiTopic].self) { $0.count }
        _ = await check(.aiNotes(1), [AiExperienceNote].self) { $0.count }
        _ = await check(.aiReports(1), [AiReport].self) { $0.count }
        _ = await check(.serviceTypes, ServiceCatalogResponse.self) { $0.list.count }
        _ = await check(.intentionTags, IntentionTagListResponse.self) { $0.list.count }
        _ = await check(.homePromotions, HomePromotionList.self) { $0.list.count }
        _ = await check(.diyMaterials(category: nil, page: 1, size: 10), PageResponse<Material>.self) { $0.list.count }
        _ = await check(.diyDesigns(page: 1, size: 10), PageResponse<DiyDesign>.self) { $0.list.count }
        _ = await check(.catalogTranslations(.product, ["2"]), CustomerCatalog.Response.self) { $0.items.count }
        _ = await check(.catalogTranslations(.points, ["1"]), CustomerCatalog.Response.self) { $0.items.count }
        let temples = await check(.temples(sect: nil, type: nil, serviceCode: nil, page: 1, size: 6), PageResponse<Temple>.self) { $0.list.count }
        if let temple = temples?.list.first {
            _ = await check(.templeById(temple.id), TempleDetail.self)
            _ = await check(.templeServices(temple.id), TempleServiceListResponse.self) { $0.list.count }
        }
        let masters = await check(.masters(type: nil, templeId: nil, manageBy: nil, serviceCode: nil, page: 1, size: 6), PageResponse<Master>.self) { $0.list.count }
        if let master = masters?.list.first {
            _ = await check(.masterById(master.id), Master.self)
            _ = await check(.bookingEligibility(master.id), BookingEligibility.self)
        }
        let bookings = await check(.bookings(userId: user, status: nil, page: 1, size: 10), PageResponse<Booking>.self) { $0.list.count }
        if let booking = bookings?.list.first { _ = await check(.bookingById(booking.id), Booking.self) }
        _ = await check(.productCategories, ListResponse<ProductCategory>.self) { $0.list.count }
        let products = await check(.products(categoryId: nil, keyword: nil, page: 1, size: 20, inStock: true), PageResponse<ShopProduct>.self) { $0.list.count }

        func exercise(_ name: String, _ action: () async throws -> Void) async {
            do {
                try await action()
                evidence.append("PASS " + name)
            } catch APIError.serverError(let code, _) {
                evidence.append("FAIL \(name) business=\(code)")
            } catch APIError.decodingError {
                evidence.append("FAIL \(name) decoding")
            } catch Failure.mockUnavailable {
                evidence.append("SKIP \(name) mock checkout unavailable")
            } catch {
                evidence.append("FAIL \(name) \(String(describing: type(of: error)))")
            }
        }

        if let booking = bookings?.list.first {
            do {
                let review: BookingReview = try await client.request(.bookingReviewById(booking.id))
                evidence.append(review.bookingId == booking.id ? "PASS booking review detail" : "FAIL booking review reference")
            } catch APIError.serverError(40409, _) where booking.status != "reviewed" {
                evidence.append("PASS booking review empty 40409 for non-reviewed booking")
            } catch {
                evidence.append("FAIL booking review detail")
            }
        }
        if let reviews, !reviews.list.isEmpty {
            evidence.append("PASS review-service list with sample content")
        }
        await exercise("journey index and fulfillment") {
            let index = try await JourneyAPI.index()
            if let first = index.list.first {
                let progress = try await JourneyAPI.progress(first.id)
                guard !progress.status.isEmpty else { throw Failure.unexpectedState }
            } else { throw Failure.unexpectedState }
        }
        await exercise("AI usage") { let _: AiChatUsage = try await CashAPI.request("ai/usage") }
        await exercise("AI naming and decision comparison") {
            let naming = AiExperienceInput(skill: "naming", naming: .init(surname: "林"), decision: nil)
            let result: AiExperienceResult = try await client.request(.aiExperienceRun(naming))
            guard result.candidates?.isEmpty == false else { throw Failure.unexpectedState }
            let decision: AiExperienceResult = try await client.request(.aiExperienceRun(.init(skill: "decision", naming: nil, decision: .init())))
            guard decision.comparison != nil else { throw Failure.unexpectedState }
        }
        await exercise("AI note save/replay/read/delete") { try await noteRoundTrip(client) }
        await exercise("AI chart create/read/list/delete") { try await chartRoundTrip() }
        if let master = masters?.list.first {
            await exercise("community follow/read/unfollow/restore") { try await followRoundTrip(client, master.id) }
        }
        if let post = feed?.list.first {
            _ = await check(.communityPostById(post.id), CommunityPost.self)
            _ = await check(.communityComments(postId: post.id, page: 1, size: 20), CommunityCommentListResponse.self) { $0.list.count }
            await exercise("community like/unlike/restore") { try await likeRoundTrip(client, post) }
        } else { evidence.append("SKIP community post actions empty feed") }

        let before = await check(.addressList, ListResponse<UserAddress>.self, count: { $0.list.count })
        if let before {
            await exercise("address create/read/update/read/delete/restore") { try await addressRoundTrip(client, before: before.list) }
        }
        if let row = products?.list.first, let product = await check(.productById(row.id), ShopProduct.self), let before {
            await exercise("shop add/quantity/reload/remove/restore") { try cartRoundTrip(product) }
            await exercise("shop favorite/read/unfavorite/restore") { try await favoriteRoundTrip(client, product.id) }
            await exercise("shop order submit/replay/cancel/read") {
                try await orderRoundTrip(client, product: product, user: user, prior: before.list, pay: false)
            }
            await exercise("shop mock checkout/status/return/read") {
                try await orderRoundTrip(client, product: product, user: user, prior: before.list, pay: true)
            }
            _ = await check(.wallet(mode: "mock", filter: "all", page: 1), CustomerWallet.self) { $0.list.count }
            _ = await check(.shopOrders(status: "in_return", page: 1, size: 20), PageResponse<ShopOrder>.self) { $0.list.count }
        } else { evidence.append("SKIP shop operations missing stock or address response") }
        return evidence
    }

    /// Optional isolated gallery pass. Supply a test design which has passed the local mock order and review.
    private static func gallery(_ id: Int64, client: APIClient) async throws -> [String] {
        var results = [String]()
        let mine: PageResponse<MyDesignItem> = try await client.request(.diyMyDesigns(page: 1, size: 50))
        guard mine.list.contains(where: { $0.id == id && $0.canPublish && $0.status == "public" }) else { throw Failure.fixtureRequired }
        let beyond: PageResponse<MyDesignItem> = try await client.request(.diyMyDesigns(page: 2, size: 50))
        guard beyond.page == 2, beyond.size == 50 else { throw Failure.unexpectedState }
        results.append("PASS personal designs, page and page size")
        let workspace = DiyViewModel(apiClient: client)
        await workspace.loadDesign(id: id, checkAvailability: false, persistRestoredDraft: false)
        guard workspace.isDesignOwner, let design = workspace.currentDesign, design.status == "public",
              design.draftChanged != true, design.publicationEligibility?.canPublish == true, !workspace.beadSlots.isEmpty,
              !workspace.cartItems.isEmpty else { throw Failure.unexpectedState }
        results.append("PASS owner preview, \(workspace.beadSlots.count) beads, \(workspace.cartItems.count) materials")
        let original = design.tags
        let tags = DiyDesignTags(fiveElements: ["wood", "water"], meanings: ["peace", "sleep"])
        await workspace.setPublication(true, tags: tags)
        guard workspace.errorMessage == nil else { throw Failure.unexpectedState }
        results.append("PASS publish labels with checked revision")
        do {
            let snapshot: DiyDesign = try await client.request(.diyPublishedDesignById(id))
            guard snapshot.tagLabels == tags.labels, snapshot.publication != nil,
                  snapshot.authorName?.isEmpty == false, snapshot.useCount != nil else { throw Failure.unexpectedState }
            results.append("PASS public snapshot, labels, author and use count")
            let gallery = DiyViewModel(apiClient: client)
            await gallery.updateGallery(.init(keyword: design.name, fiveElement: "wood", meaning: "sleep"))
            guard gallery.errorMessage == nil, gallery.designs.contains(where: { $0.id == id }) else { throw Failure.unexpectedState }
            results.append("PASS combined keyword, element and meaning query")
            await gallery.updateGallery(.init(keyword: design.name, fiveElement: "earth", meaning: "study"))
            guard gallery.errorMessage == nil, !gallery.designs.contains(where: { $0.id == id }) else { throw Failure.unexpectedState }
            results.append("PASS nonmatching filters exclude previous results")
        } catch {
            await workspace.setPublication(true, tags: original)
            throw error
        }
        await workspace.setPublication(true, tags: original)
        let restored: DiyDesign = try await client.request(.diyPublishedDesignById(id))
        guard workspace.errorMessage == nil, restored.tagLabels == original.labels else { throw Failure.unexpectedState }
        results.append("PASS restored original labels")
        return results
    }

    private static func noteRoundTrip(_ client: APIClient) async throws {
        struct Deleted: Decodable { let deleted: Bool }
        let input = AiExperienceInput(skill: "decision", naming: nil, decision: AiDecisionInput())
        let request = AiNoteSaveRequest(input: input, favorites: [], note: "隔离测试", requestKey: UUID().uuidString)
        let note: AiExperienceNote = try await client.request(.aiNoteSave(request))
        do {
            let second: AiExperienceNote = try await client.request(.aiNoteSave(request))
            let read: AiExperienceNote = try await client.request(.aiNote(note.id))
            let notes: [AiExperienceNote] = try await client.request(.aiNotes(1))
            guard second.id == note.id, read.data.note == request.note, notes.contains(where: { $0.id == note.id }) else {
                throw Failure.unexpectedState
            }
        } catch {
            let _: Deleted = try await client.request(.aiNoteDelete(note.id))
            throw error
        }
        let deleted: Deleted = try await client.request(.aiNoteDelete(note.id))
        let remaining: [AiExperienceNote] = try await client.request(.aiNotes(1))
        guard deleted.deleted, !remaining.contains(where: { $0.id == note.id }) else { throw Failure.unexpectedState }
    }

    private static func chartRoundTrip() async throws {
        let inputs = ["lunarMonth":"4", "lunarDay":"8", "hourIndex":"6"]
        let chart: AiChart = try await CashAPI.request("ai/charts", body: ["skill":"xiaoliuren", "title":"隔离测试", "inputs":inputs, "requestKey":UUID().uuidString.lowercased()])
        do {
            let saved: AiChart = try await CashAPI.request("ai/charts/\(chart.id)")
            let rows = try await AiChart.page()
            guard rows.contains(where: { $0.id == chart.id }), saved.blocks?.isEmpty == false else { throw Failure.unexpectedState }
        } catch {
            try await AiChart.remove(chart.id)
            throw error
        }
        try await AiChart.remove(chart.id)
        let rows = try await AiChart.page()
        guard !rows.contains(where: { $0.id == chart.id }) else { throw Failure.unexpectedState }
    }

    private static func followRoundTrip(_ client: APIClient, _ id: String) async throws {
        let before: FollowedMastersResponse = try await client.request(.communityMyFollowing)
        guard !before.list.contains(id) else { throw Failure.unexpectedState }
        let follow: CommunityFollowResponse = try await client.request(.communityMasterFollow(id))
        let added: FollowedMastersResponse? = try? await client.request(.communityMyFollowing)
        let undo: CommunityFollowResponse = try await client.request(.communityMasterUnfollow(id))
        let restored: FollowedMastersResponse = try await client.request(.communityMyFollowing)
        guard follow.following, added?.list.contains(id) == true, !undo.following, Set(before.list) == Set(restored.list) else { throw Failure.unexpectedState }
    }

    private static func likeRoundTrip(_ client: APIClient, _ post: CommunityPost) async throws {
        guard !post.liked else { throw Failure.unexpectedState }
        let liked: CommunityLikeResponse = try await client.request(.communityPostLike(post.id))
        let undo: CommunityLikeResponse = try await client.request(.communityPostUnlike(post.id))
        let restored: CommunityPost = try await client.request(.communityPostById(post.id))
        guard liked.liked, !undo.liked, !restored.liked, restored.likeCount == post.likeCount else { throw Failure.unexpectedState }
    }

    private static func favoriteRoundTrip(_ client: APIClient, _ id: Int64) async throws {
        let before: ProductFavoritesResponse = try await client.request(.productFavorites)
        guard !before.list.contains(where: { $0.id == id }) else { throw Failure.unexpectedState }
        let added: FavoriteResponse = try await client.request(.productFavorite(id))
        let list: ProductFavoritesResponse? = try? await client.request(.productFavorites)
        let undo: FavoriteResponse = try await client.request(.productUnfavorite(id))
        let restored: ProductFavoritesResponse = try await client.request(.productFavorites)
        guard added.favorited, list?.list.contains(where: { $0.id == id }) == true, !undo.favorited,
              Set(restored.list.map(\.id)) == Set(before.list.map(\.id)) else { throw Failure.unexpectedState }
    }

    private static func cartRoundTrip(_ product: ShopProduct) throws {
        let cart = ShopCartStore.shared
        let sku = product.skus?.first { $0.stock > 0 }
        let before = cart.items
        guard !before.contains(where: { $0.productId == product.id }) else { throw Failure.unexpectedState }
        cart.add(product: product, sku: sku, quantity: 1)
        guard let item = cart.items.first(where: { $0.productId == product.id }) else { throw Failure.unexpectedState }
        cart.setQuantity(for: item.id, quantity: 2)
        cart.reloadForAccount()
        let saved = cart.items.first { $0.id == item.id }
        cart.remove(item)
        cart.reloadForAccount()
        guard saved?.quantity == min(2, item.stock), cart.items == before else { throw Failure.unexpectedState }
    }

    private static func orderRoundTrip(_ client: APIClient, product: ShopProduct, user: String, prior: [UserAddress], pay: Bool) async throws {
        let draft = AddressCreateRequest(name: "本地测试", phone: "13800000000", province: "测试省", city: "测试市", district: "测试区", detail: "隔离测试地址", isDefault: false)
        let address: AddressCreateResponse = try await client.request(.addressCreate(draft))
        guard address.id > 0, !prior.contains(where: { $0.id == address.id }) else { throw Failure.addressMismatch }
        do {
            let sku = product.skus?.first { $0.stock > 0 }
            let line = ShopOrderItemRequest(productId: product.id, skuId: sku?.id ?? 0, quantity: 1,
                                             productName: product.name, skuSpec: sku?.specValue ?? "", price: sku?.price ?? product.price, image: product.mainImage)
            let request = ShopOrderCreateRequest(requestId: UUID().uuidString.lowercased(), userId: user,
                                                  addressId: address.id, note: "本机隔离测试", items: [line])
            let created: ShopOrderCreateResult = try await client.request(.shopOrderCreate(request))
            let repeated: ShopOrderCreateResult = try await client.request(.shopOrderCreate(request))
            guard repeated.id == created.id else { throw Failure.unexpectedState }
            let order: ShopOrder = try await client.request(.shopOrderById(created.id))
            guard order.status == "pending_payment", order.items?.first?.productId == product.id else { throw Failure.unexpectedState }
            if pay {
                try await mockCheckout(client, order: order)
            } else {
                let cancelled: ShopOrder = try await client.request(.shopOrderCancel(order.id))
                let latest: ShopOrder = try await client.request(.shopOrderById(order.id))
                guard cancelled.status == "cancelled", latest.status == "cancelled" else { throw Failure.unexpectedState }
            }
        } catch {
            let _: AddressDeleteResponse = try await client.request(.addressDelete(address.id))
            throw error
        }
        let _: AddressDeleteResponse = try await client.request(.addressDelete(address.id))
        let after: ListResponse<UserAddress> = try await client.request(.addressList)
        guard Set(after.list) == Set(prior) else { throw Failure.addressMismatch }
    }

    private static func mockCheckout(_ client: APIClient, order: ShopOrder) async throws {
        let quote: CashQuote = try await CashAPI.request("payments/checkout/quote", body: ["orderType":"shop_order", "orderNo":order.orderNo])
        guard quote.mockEnabled, !quote.stripeEnabled, quote.channel == "mock", quote.payment == nil else {
            let _: ShopOrder = try await client.request(.shopOrderCancel(order.id))
            throw Failure.mockUnavailable
        }
        let amount = quote.pricing?.snapshot.selected.payableCents ?? quote.amountCents
        var body: [String: Any] = ["orderType":"shop_order", "orderNo":order.orderNo, "channel":"mock", "expectedCents":amount]
        if let pricing = quote.pricing {
            let offer = pricing.snapshot.selected
            let held: GrowthPriceQuote = try await CashAPI.request("payments/checkout/reserve", body: [
                "orderType":"shop_order", "orderNo":order.orderNo, "quoteId":pricing.quoteId,
                "offerKind":offer.kind, "couponId":offer.couponId, "expectedCents":amount
            ])
            guard held.payableCents == amount else { throw Failure.unexpectedState }
            body["quoteId"] = held.quoteId
        }
        let payment: CashPayment = try await CashAPI.request("payments/checkout", body: body)
        guard payment.status == "success", payment.channel == "mock", payment.checkoutURL == nil else { throw Failure.unexpectedState }
        // The checkout/status endpoint reconciles Stripe only. Simulated receipts use the same
        // payment lookup as the app's ShopCheckoutViewModel, then read the actual business order.
        let receipt: PaymentRecord = try await client.request(.paymentById(payment.id))
        guard receipt.status == "success", receipt.channel == "mock",
              receipt.orderNo == order.orderNo, receipt.paymentNo == payment.paymentNo else { throw Failure.unexpectedState }
        var paid: ShopOrder = try await client.request(.shopOrderById(order.id))
        for _ in 0..<10 where paid.status == "pending_payment" {
            try await Task.sleep(for: .milliseconds(300))
            paid = try await client.request(.shopOrderById(order.id))
        }
        guard paid.status == "paid" else { throw Failure.unexpectedState }
        let created: ShopReturnCreated = try await client.request(.shopReturnCreate(order.id, "本机隔离环境模拟售后"))
        let returns: [ShopReturnRecord] = try await client.request(.shopReturns(order.id))
        let after: ShopOrder = try await client.request(.shopOrderById(order.id))
        guard after.status == "in_return", returns.contains(where: { $0.id == created.id }) else { throw Failure.unexpectedState }
    }

    private static func addressRoundTrip(_ client: APIClient, before: [UserAddress]) async throws {
        let marker = "本机联调-" + UUID().uuidString.prefix(8)
        let draft = AddressCreateRequest(name: "临时联调", phone: "13800000000", province: "测试省", city: "测试市",
                                         district: "测试区", detail: marker, isDefault: false)
        let created: AddressCreateResponse = try await client.request(.addressCreate(draft))
        guard created.id > 0, !before.contains(where: { $0.id == created.id }) else { throw Failure.addressMismatch }
        do {
            let initial: ListResponse<UserAddress> = try await client.request(.addressList)
            guard initial.list.contains(where: { $0.id == created.id && $0.detail == marker }) else { throw Failure.addressMismatch }
            let edit = AddressUpdateRequest(name: draft.name, phone: draft.phone, province: draft.province, city: draft.city,
                                            district: draft.district, detail: marker + "-已改", isDefault: false)
            let updated: UserAddress = try await client.request(.addressUpdate(id: created.id, edit))
            let saved: ListResponse<UserAddress> = try await client.request(.addressList)
            guard updated.id == created.id, saved.list.contains(where: { $0.id == created.id && $0.detail == edit.detail }) else {
                throw Failure.addressMismatch
            }
        } catch {
            let _: AddressDeleteResponse = try await client.request(.addressDelete(created.id))
            throw error
        }
        let deleted: AddressDeleteResponse = try await client.request(.addressDelete(created.id))
        let restored: ListResponse<UserAddress> = try await client.request(.addressList)
        guard deleted.deleted, Set(restored.list) == Set(before) else { throw Failure.addressMismatch }
    }
}
