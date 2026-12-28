import XCTest
@testable import DongFangApp

func liveRewardFixture(kind: String = "wheel", participants: Int = 0, prizes: Int = 20, awarded: Int = 0, capacity: Int = 200) -> RewardCampaign {
    RewardCampaign(id: 2, title: "秋日好礼 · 积分幸运转盘", kind: kind, prizeName: "平安香囊礼袋", image: "", description: "一份草木香，送给幸运的你。", rules: "每人每期一次", prizeValue: 3900, budget: 100000, pointsCost: 10, prizeQuantity: prizes, capacity: capacity, participantCount: participants, awardedCount: awarded, startsAt: 1788973900, endsAt: 1790183560, drawnAt: 0, status: "published", phase: "open", poolDigest: "", announcement: "", algorithm: "crypto-rand")
}
func multiRewardFixture() -> RewardCampaign {
    var c = liveRewardFixture()
    c.prizes = [
        RewardPrize(id: 11, name: "平安香囊", kind: "physical", image: "", value: 3900, quantity: 10, awardedCount: 0, platform: "", instructions: "", expiresAt: 0, redemptionUrl: "", probabilityBps: 1250),
        RewardPrize(id: 12, name: "礼品卡 50 元", kind: "code", image: "", value: 5000, quantity: 5, awardedCount: 0, platform: "测试平台", instructions: "复制后前往兑换", expiresAt: 1893456000, redemptionUrl: "https://example.com/redeem", probabilityBps: 250),
        RewardPrize(id: 13, name: "商城兑换券", kind: "link", image: "", value: 1000, quantity: 5, awardedCount: 0, platform: "测试商城", instructions: "打开专属兑换入口", expiresAt: 1893456000, redemptionUrl: "", probabilityBps: 1)
    ]
    return c
}
final class RewardExperienceTests: XCTestCase {
    func testMultiPrizeLandingAndLegacyCompatibility() throws {
        let c = multiRewardFixture()
        var entry = RewardEntry(id: 1, campaignId: 2, createdAt: 1, pointsSpent: 10, code: "TEST", outcome: "won", title: "Test", prizeId: 12, prizeName: "礼品卡 50 元")
        XCTAssertEqual(c.displaySlots.count, 10)
        XCTAssertEqual(c.wheelAngle(for: entry), 180)
        entry.prizeId = 13; XCTAssertEqual(c.wheelAngle(for: entry), 144)
        entry.outcome = "lost"; XCTAssertEqual(c.wheelAngle(for: entry), 108)
        XCTAssertEqual(liveRewardFixture().displayPrizes.count, 1)
        XCTAssertEqual(try JSONDecoder().decode(RewardCampaign.self, from: JSONEncoder().encode(c)).displayPrizes.count, 3)
    }
    func testFixedOddsAndLegacyDecoding() throws {
        let c = multiRewardFixture()
        XCTAssertTrue(c.hasFixedOdds)
        XCTAssertEqual(rewardProbabilityText(c.probability(for: c.displayPrizes[0])), "12.5%")
        XCTAssertEqual(rewardProbabilityText(c.probability(for: c.displayPrizes[2])), "0.01%")
        XCTAssertEqual(rewardProbabilityText(c.noPrizeProbability), "84.99%")
        XCTAssertFalse(liveRewardFixture().hasFixedOdds)
        XCTAssertEqual(try JSONDecoder().decode(RewardCampaign.self, from: JSONEncoder().encode(c)).displayPrizes[0].probabilityBps, 1250)
    }
    func testRedemptionOnlyAcceptsHTTPSWithoutCredentials() {
        XCTAssertNotNil(RewardRedemption(code: "TEST", url: "https://example.com/redeem", platform: "测试平台", instructions: "", expiresAt: 1893456000).safeURL)
        for url in ["javascript:alert(1)", "http://example.com", "https://user:password@example.com"] {
            XCTAssertNil(RewardRedemption(code: "", url: url, platform: "", instructions: "", expiresAt: 0).safeURL)
        }
    }

    func testPoolProbabilityUsesValidParticipants() {
        XCTAssertEqual(liveRewardFixture(kind: "pool", participants: 100, prizes: 1).oddsText, "1.00%")
        XCTAssertEqual(liveRewardFixture(kind: "pool", participants: 2, prizes: 3).oddsText, "100.00%")
        XCTAssertEqual(liveRewardFixture(kind: "pool", participants: 0, prizes: 1).oddsText, "—")
    }
    func testPoolPrizesKeepProgressAndEntriesIndependent() throws {
        var c = liveRewardFixture(kind: "pool", participants: 102, prizes: 2)
        var a = multiRewardFixture().displayPrizes[0]
        a.capacity = 100; a.participantCount = 100; a.drawnAt = 42; a.phase = "drawn"
        var b = multiRewardFixture().displayPrizes[1]
        b.capacity = 200; b.participantCount = 2; b.drawnAt = 0; b.phase = "open"
        a.phase = "open"
        c.prizes = [a, b]
        let products = RewardPoolProduct.catalog([c])
        XCTAssertEqual(products.map(\.prize.id), [b.id, a.id])
        XCTAssertEqual(products.map(\.phase), ["open", "drawn"])
        XCTAssertEqual(c.poolPrize(id: a.id)?.name, a.name)
        XCTAssertNil(c.poolPrize(id: -1))
        XCTAssertNil(c.poolPrize(id: nil), "Old multi-product links must not silently select the first item")
        XCTAssertEqual(liveRewardFixture(kind: "pool").poolPrize(id: nil)?.id, 0)
        let decoded = try JSONDecoder().decode(RewardCampaign.self, from: JSONEncoder().encode(c))
        XCTAssertEqual(decoded.prizes?[0].drawnAt, 42)
        XCTAssertEqual(decoded.prizes?[1].capacity, 200)
        XCTAssertEqual(c.probability(for: a), 10)
        XCTAssertEqual(c.probability(for: b), 100)
        let entry = RewardEntry(id: 1, campaignId: c.id, createdAt: 1, pointsSpent: 10, code: "POOL-A", outcome: "won", title: c.title, prizeId: a.id)
        var d = RewardDetail(campaign: c, mine: entry, winners: [entry], pointsBalance: 20, mineEntries: [entry])
        XCTAssertEqual(d.poolEntry(prizeID: a.id)?.code, "POOL-A")
        XCTAssertNil(d.poolEntry(prizeID: b.id))
        let second = RewardEntry(id: 2, campaignId: c.id, createdAt: 2, pointsSpent: 10, code: "POOL-B", outcome: "pending", title: c.title, prizeId: b.id)
        d.mineEntries?.append(second)
        XCTAssertEqual(d.poolEntry(prizeID: b.id)?.outcome, "pending")
        let legacy = liveRewardFixture(kind: "pool", participants: 9)
        XCTAssertEqual(legacy.displayPrizes.first?.participantCount, 9)
        XCTAssertEqual(legacy.displayPrizes.first?.capacity, legacy.capacity)
    }
    @MainActor func testPoolJoinSendsPrizeAndLegacyJoinOmitsIt() throws {
        let request = try APIClient.shared.buildRequest(.rewardJoin(2, 10, "pool-request-key", prizeId: 12))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(body["prizeId"] as? Int, 12)
        XCTAssertEqual(body["expectedPoints"] as? Int, 10)
        let legacy = try APIClient.shared.buildRequest(.rewardJoin(2, 10, "wheel-request-key"))
        let legacyBody = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(legacy.httpBody)) as? [String: Any])
        XCTAssertNil(legacyBody["prizeId"])
    }
    func testWheelProbabilityUsesRemainingInventory() {
        XCTAssertEqual(liveRewardFixture().oddsText, "10.00%")
        XCTAssertEqual(liveRewardFixture(participants: 100, awarded: 15).oddsText, "5.00%")
        XCTAssertEqual(liveRewardFixture(participants: 100, awarded: 20).oddsText, "0.00%")
        XCTAssertEqual(liveRewardFixture(participants: 200, awarded: 20).oddsText, "—")
    }
    func testServerDetailPreservesBalanceAndResult() throws {
        let campaignData = try JSONEncoder().encode(liveRewardFixture())
        let campaign = try JSONSerialization.jsonObject(with: campaignData)
        let raw: [String: Any] = ["campaign": campaign, "pointsBalance": 5, "mine": ["id": 8, "campaignId": 2, "createdAt": 1789006900, "pointsSpent": 10, "code": "WX-2-8", "outcome": "lost", "title": "本期转盘"], "winners": []]
        let decoded = try JSONDecoder().decode(RewardDetail.self, from: JSONSerialization.data(withJSONObject: raw))
        XCTAssertEqual(decoded.pointsBalance, 5); XCTAssertEqual(decoded.mine?.code, "WX-2-8"); XCTAssertEqual(decoded.mine?.outcome, "lost")
    }
}

// Render actual SwiftUI components in the test host, without operating another
// project's Simulator window or making any production activity API request.
import SwiftUI
@MainActor final class RewardNativeRenderTests: XCTestCase {
    func testPoolPrizeListLayouts() async throws {
        var c = liveRewardFixture(kind: "pool", participants: 3, prizes: 2)
        var a = multiRewardFixture().displayPrizes[0]
        a.capacity = 2; a.participantCount = 2; a.drawnAt = 42; a.phase = "drawn"
        var b = multiRewardFixture().displayPrizes[1]
        b.capacity = 5; b.participantCount = 1; b.phase = "open"
        c.prizes = [a, b]
        for width in [320.0, 390.0, 768.0] {
            try await render(NavigationStack { List(RewardPoolProduct.catalog([c])) { RewardPoolProductCard(product: $0) } }, name: "ios-pool-prizes-\(Int(width))", width: width)
        }
    }
    func testNativeActivityLayouts() async throws {
        let detail = RewardDetail(campaign: multiRewardFixture(), mine: nil, winners: [], pointsBalance: 15)
        for width in [320.0, 390.0, 768.0] {
            let wheel = NavigationStack {
                ScrollView {
                    RewardWheelExperience(detail: detail, busy: false, spinning: false, rotation: 0, hasError: false, onJoin: {}, onResult: {}).padding(16)
                }.background(Color.bgPrimary).navigationTitle("幸运转盘").navigationBarTitleDisplayMode(.inline)
            }
            try await render(wheel, name: "ios-wheel-focused-\(Int(width))", width: width)
            let view = NavigationStack {
                ScrollView {
                    VStack(spacing: 18) {
                        Text("积分，让期待发生").font(.title2).foregroundStyle(Color.accentDefault)
                        HStack(spacing: 12) { RewardCategoryEntry(kind: "wheel"); RewardCategoryEntry(kind: "pool") }
                        PointsWalletCard(balance: 15, onRules: {})
                        RewardWheelArt(rotation: 0, spinning: false, cost: 10, prizes: multiRewardFixture().displayPrizes).frame(height: 280)
                        RewardCountdown(endsAt: Int64(Date().timeIntervalSince1970) + 72 * 3600)
                        RewardDeliverySteps(status: "completed")
                    }.padding(16)
                }.background(Color.bgPrimary).navigationTitle("原生活动体验")
            }
            try await render(view, name: "ios-reward-components-\(Int(width))", width: width)
        }
        try await render(RewardPrizeSheet(prize: multiRewardFixture().displayPrizes[1], campaign: multiRewardFixture()), name: "ios-prize-details", width: 390)
        try await render(RewardWheelMotionFixture(), name: "ios-reward-wheel-motion", width: 390, height: 420, expectsMotion: true)
        let entry = RewardEntry(id: 8, campaignId: 2, createdAt: 1000, pointsSpent: 20, code: "WX-2-8", outcome: "won", title: "天然香珠 · 一期一礼")
        try await render(RewardResultSheet(entry: entry), name: "ios-reward-result", width: 390, height: 460)
    }
    private func render<V: View>(_ view: V, name: String, width: Double, height: Double = 844, expectsMotion: Bool = false) async throws {
        let root = view.environmentObject(AuthStore.shared).preferredColorScheme(.dark)
        let controller = UIHostingController(rootView: root)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.rootViewController = controller; window.makeKeyAndVisible()
        controller.view.frame = window.bounds
        controller.view.setNeedsLayout(); controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(350))
        let renderer = UIGraphicsImageRenderer(bounds: controller.view.bounds)
        let image = renderer.image { _ in controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true) }
        XCTAssertEqual(image.size.width, width, accuracy: 1)
        let attachment = XCTAttachment(image: image); attachment.name = name; attachment.lifetime = XCTAttachment.Lifetime.keepAlways; add(attachment)
        if expectsMotion && !UIAccessibility.isReduceMotionEnabled {
            try await Task.sleep(for: .milliseconds(300))
            let next = renderer.image { _ in controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true) }
            XCTAssertNotEqual(image.pngData(), next.pngData(), "The native wheel must move between animation frames")
            let second = XCTAttachment(image: next); second.name = name + "-next-frame"; second.lifetime = XCTAttachment.Lifetime.keepAlways; add(second)
        }
        window.isHidden = true
    }
}

private struct RewardWheelMotionFixture: View {
    @State private var rotation = 0.0
    var body: some View {
        RewardWheelArt(rotation: rotation, spinning: true, cost: 10, prizes: multiRewardFixture().displayPrizes).frame(width: 280, height: 280)
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.bgPrimary)
            .onAppear { withAnimation(.timingCurve(0.12, 0.64, 0.1, 1, duration: 3.7)) { rotation = 2835 } }
    }
}

@MainActor final class AiSessionDeletionTests: XCTestCase {
    private func session(_ id: Int64) -> AiConversation {
        AiConversation(id: id, sessionNo: "test-\(id)", userId: "fixture", skillCode: "general", selectionMode: "explicit", skillVersion: "1", title: "验收会话", status: "active", createdAt: "", updatedAt: "")
    }
    func testDeleteRequestHasNoJSONBodyAndReportCreationKeepsPayload() throws {
        let deletion = try APIClient.shared.buildRequest(.aiSessionDelete(42))
        XCTAssertEqual(deletion.httpMethod, "DELETE"); XCTAssertTrue(deletion.url?.path.hasSuffix("ai/sessions/42") == true)
        XCTAssertNil(deletion.httpBody); XCTAssertNil(deletion.value(forHTTPHeaderField: "Content-Type"))
        let creation = try APIClient.shared.buildRequest(.aiReportCreate(.init(skillCode: "bazi", question: "本地测试", inputs: [:], requestKey: "LOCAL-REPORT")))
        XCTAssertEqual(creation.value(forHTTPHeaderField: "Content-Type"), "application/json"); XCTAssertNotNil(creation.httpBody)
    }
    func testDeletingCurrentClearsConversationAndDraft() async {
        var requested: [Int64] = []
        let model = AiDivinationViewModel(deleteSessionRequest: { requested.append($0) })
        model.sessions = [session(1), session(2)]; model.selectedSessionId = 1; model.input = "草稿"; model.selectedImages = [Data([1])]
        let success = await model.deleteSession(session(1))
        XCTAssertTrue(success); XCTAssertEqual(requested, [1]); XCTAssertNil(model.selectedSessionId); XCTAssertEqual(model.input, ""); XCTAssertTrue(model.selectedImages.isEmpty); XCTAssertEqual(model.sessions.map(\.id), [2])
    }
    func testDeletingOtherPreservesCurrentDraft() async {
        let model = AiDivinationViewModel(deleteSessionRequest: { _ in })
        model.sessions = [session(1), session(2)]; model.selectedSessionId = 1; model.input = "保留的草稿"
        let success = await model.deleteSession(session(2))
        XCTAssertTrue(success); XCTAssertEqual(model.selectedSessionId, 1); XCTAssertEqual(model.input, "保留的草稿"); XCTAssertEqual(model.sessions.map(\.id), [1])
    }
    func testFailedDeletionKeepsSessionAndCanRetry() async {
        var fail = true
        let model = AiDivinationViewModel(deleteSessionRequest: { _ in if fail { throw URLError(.notConnectedToInternet) } })
        model.sessions = [session(1)]; model.selectedSessionId = 1
        let failed = await model.deleteSession(session(1)); XCTAssertFalse(failed); XCTAssertEqual(model.sessions.count, 1); XCTAssertEqual(model.selectedSessionId, 1); XCTAssertNotNil(model.deletionError); XCTAssertFalse(model.deletingSession)
        fail = false
        let success = await model.deleteSession(session(1)); XCTAssertTrue(success); XCTAssertTrue(model.sessions.isEmpty); XCTAssertNil(model.deletionError)
    }
}

@MainActor final class AiTopicNativeRenderTests: XCTestCase {
    func testGuidedFieldConditionalValidation() throws {
        let data = Data(#"{"key":"numbers","label":"起卦数字","type":"text","required":false,"helpText":"2–3 个整数","visibleWhen":{"key":"method","value":"number"},"requiredWhen":{"key":"method","value":"number"},"validation":"divination-numbers"}"#.utf8)
        let field = try JSONDecoder().decode(AiSkillField.self, from: data)
        XCTAssertFalse(field.visible(in: ["method":"auto"]))
        XCTAssertTrue(field.valid(in: ["method":"auto"]))
        XCTAssertFalse(field.valid(in: ["method":"number"]))
        XCTAssertFalse(field.valid(in: ["method":"number","numbers":"1 2 3 4"]))
        XCTAssertFalse(field.valid(in: ["method":"number","numbers":"-1 2"]))
        XCTAssertTrue(field.valid(in: ["method":"number","numbers":"12，34 56"]))
        XCTAssertEqual(field.helpText, "2–3 个整数")
    }

    func testProductTypographyRendersChineseAndNumericContent() async throws {
        // Product headings and the brand wordmark use distinct weights.
        XCTAssertEqual(AppTypography.serifName, "AskXuanSerif-Medium")
        XCTAssertNotNil(UIFont(name: "AskXuanSerif-Semibold", size: 18))
        XCTAssertNotNil(UIFont(name: "HelveticaNeue", size: 14))
        for width in [320.0, 390.0, 768.0] {
            let content = VStack(alignment: .leading, spacing: 18) {
                Text("专题解读 · 问玄东方").font(AppTypography.navigation)
                Text("让每一次探索，有迹可循").font(AppTypography.hero)
                Text("我的积分与活动").font(AppTypography.section)
                Text("日常的每一份积累，都有清晰的记录。标题、正文与数字使用各自的文字层级。").font(AppTypography.body)
                Text("¥12,345.67 · 1,024 积分").font(AppTypography.numeric(28))
                Text("继续查看完整内容 →").font(AppTypography.control)
                Text("辅助说明 · 2026/9/10 16:30").font(AppTypography.caption)
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Color.textPrimary).background(Color.bgPrimary)
            try await render(content, name: "ios-product-typography-\(Int(width))", width: width, height: 700)
        }
    }

    func testSevenTopicLayoutsAndStaticArtwork() async throws {
        let codes = ["bazi", "ziwei", "marriage", "fengshui", "liuyao", "qimen", "tarot"]
        let names = ["八字命理", "紫微斗数", "姻缘合盘", "风水布局", "六爻占卜", "奇门遁甲", "塔罗指引"]
        for width in [320.0,390.0,768.0] {
            let view = ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("一事一解，自有章法").font(.system(.title2, design: .serif))
                    LazyVGrid(columns: [GridItem(.flexible()),GridItem(.flexible())], spacing: 12) {
                        ForEach(Array(codes.enumerated()), id: \.offset) { index, code in AiTopicTile(topic: AiTopic(code:code,title:names[index],subtitle:"专题解读",priceCents:990,chapters:[],version:"1")) }
                    }
                }.padding(18)
            }.background(Color(red:0.97,green:0.96,blue:0.93)).preferredColorScheme(.light)
            try await render(view, name:"ios-ai-seven-topics-\(Int(width))", width:width, height:900)
        }
        // cd893596 made these decorative topic motifs static. Test that shipped contract,
        // including distinguishable topics and stable frames, rather than requiring motion.
        var topicImages = Set<Data>()
        for code in codes {
            let data = try await render(AiTopicArtwork(code: code).padding(35).background(.white), name: "ios-ai-topic-static-" + code, width: 390, height: 360, stable: true)
            topicImages.insert(data)
        }
        XCTAssertEqual(topicImages.count, codes.count, "Each topic must retain a distinct decorative motif")
    }
    @discardableResult private func render<V:View>(_ view:V,name:String,width:Double,height:Double,stable:Bool=false) async throws -> Data {
        let controller = UIHostingController(rootView:view)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene:scene);window.frame=CGRect(x:0,y:0,width:width,height:height);window.rootViewController=controller;window.makeKeyAndVisible();controller.view.frame=window.bounds;controller.view.layoutIfNeeded()
        try await Task.sleep(for:.milliseconds(350))
        let renderer=UIGraphicsImageRenderer(bounds:controller.view.bounds)
        let image=renderer.image { _ in controller.view.drawHierarchy(in:controller.view.bounds,afterScreenUpdates:true) }
        XCTAssertEqual(image.size.width,width,accuracy:1)
        XCTAssertEqual(image.size.height,height,accuracy:1)
        let data = try XCTUnwrap(image.pngData())
        XCTAssertFalse(data.isEmpty)
        let attachment=XCTAttachment(image:image);attachment.name=name;attachment.lifetime = .keepAlways;add(attachment)
        if stable {
            try await Task.sleep(for:.milliseconds(550))
            let next=renderer.image { _ in controller.view.drawHierarchy(in:controller.view.bounds,afterScreenUpdates:true) }
            XCTAssertEqual(data,next.pngData(),"Static topic artwork must remain stable between frames")
        }
        window.isHidden=true
        return data
    }
}

@MainActor final class StorefrontNativeTests: XCTestCase {
    func testExperienceMetadataAndRelativeMedia() throws {
        var product = ShopProduct.mockProducts[0]
        product.isExperience = true; product.sourceName = "公开案例"; product.sourceUrl = "https://example.com/item"
        let decoded = try JSONDecoder().decode(ShopProduct.self, from: JSONEncoder().encode(product))
        XCTAssertEqual(decoded.isExperience, true); XCTAssertEqual(decoded.sourceName, "公开案例")
        XCTAssertEqual(resolvedMediaURL("/catalog-experiences/lotus-sandalwood-1.jpg")?.path, "/catalog-experiences/lotus-sandalwood-1.jpg")
        XCTAssertNil(resolvedMediaURL("javascript:alert(1)"))
        let legacy = ShopCartItem(productId: 1, skuId: 11, productName: "旧购物车", skuSpec: "小", image: "", unitPrice: 59, quantity: 1, stock: 10)
        XCTAssertNil(try JSONDecoder().decode(ShopCartItem.self, from: JSONEncoder().encode(legacy)).isExperience)
    }

    func testPurchasedQuantitiesPreserveOtherSelectionsAndLaterAdditions() {
        let first = ShopCartItem(productId: 1, skuId: 11, productName: "小号", skuSpec: "小", image: "", unitPrice: 68.35, quantity: 3, stock: 10)
        let second = ShopCartItem(productId: 1, skuId: 12, productName: "大号", skuSpec: "大", image: "", unitPrice: 78.8, quantity: 1, stock: 10)
        var purchased = first; purchased.quantity = 2
        let remaining = ShopCartStore.remaining([first, second], after: [purchased])
        XCTAssertEqual(remaining.map(\.id), ["1:11", "1:12"])
        XCTAssertEqual(remaining.map(\.quantity), [1, 1])
        XCTAssertEqual(ShopCartStore.remaining([first, second], after: [first]).map(\.id), ["1:12"])
    }

    func testCatalogNavigationAndServerFilters() {
        let child = ProductCategory(id: 8, parentId: 7, name: "线香", level: 2, sort: 0, children: nil)
        let rows = [ProductCategory(id: 7, parentId: 0, name: "草木与香", level: 1, sort: 2, children: [child]), ProductCategory(id: 9, parentId: 0, name: "随身好物", level: 1, sort: 1, children: nil)]
        XCTAssertEqual(ShopViewModel.flatten(rows).map(\.name), ["随身好物", "草木与香", "草木与香 / 线香"])
        let query = Endpoint.products(categoryId: 9, keyword: "香", page: 2, size: 20, sort: "price_asc", inStock: true).queryItems ?? []
        let values = Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(values["sort"], "price_asc"); XCTAssertEqual(values["inStock"], "true"); XCTAssertEqual(values["page"], "2")
    }
    func testNativeStorefrontRender() async throws {
        let model = ShopViewModel()
        model.products = ShopViewModel.previewProducts; model.total = model.products.count
        model.categories = [ProductCategory(id: 1, parentId: 0, name: "随身好物", level: 1, sort: 1, children: nil), ProductCategory(id: 2, parentId: 0, name: "草木与香", level: 1, sort: 2, children: nil)]
        for width in [320.0, 390.0, 768.0] {
            let view = NavigationStack { ShopView(viewModel: model, loadsRemoteData: false) }.environmentObject(AuthStore.shared).preferredColorScheme(.dark)
            let controller = UIHostingController(rootView: view)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let window = UIWindow(windowScene: scene); window.frame = CGRect(x: 0, y: 0, width: width, height: 900)
            window.rootViewController = controller; window.makeKeyAndVisible(); controller.view.frame = window.bounds
            controller.view.setNeedsLayout(); controller.view.layoutIfNeeded(); try await Task.sleep(for: .milliseconds(300))
            let image = UIGraphicsImageRenderer(bounds: controller.view.bounds).image { _ in controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true) }
            XCTAssertEqual(image.size.width, width, accuracy: 1)
            let attachment = XCTAttachment(image: image); attachment.name = "ios-storefront-\(Int(width))"; attachment.lifetime = .keepAlways; add(attachment)
            window.isHidden = true
        }
    }
}
