import XCTest
import Foundation
import SceneKit
import Testing
@testable import DongFangApp

struct AppleParityTests {
    @Test func packagedSculpturesAndPublicCatalogueAgree() throws {
        let archive = try #require(ShifangArchive.bundled)
        let places = archive.directory.places
        #expect(Set(places.map(\.region)).count == 7)
        #expect(Set(places.map(\.site)).count == 8)
        #expect(places.count == 22)
        #expect(!archive.lines.isEmpty)
        for place in places {
            let geometry = try #require(ShifangSculpture.mesh(place.model))
            let source = try #require(geometry.sources(for: .color).first)
            #expect(source.usesFloatComponents)
            #expect(source.vectorCount == archive.meshes[place.model]?.count)
            #expect(geometry.boundingBox.max.y > 0.48)
            #expect(geometry.boundingBox.min.y < -0.48)
            #expect(geometry.elements[0].primitiveCount > 10_000)
        }
    }

    @Test func gardenEnvelopeWorksWithoutOptionalMessage() throws {
        let data = Data(#"{"code":0,"data":{"events":[{"id":"a","title":"示例","start":"2026-12-27T12:30","capacity":12,"registered":0}]}}"#.utf8)
        let reply = try JSONDecoder().decode(ShifangAPI.Reply<ShifangAPI.Open>.self, from: data)
        #expect(reply.data?.events.first?.id == "a")
        #expect(reply.message == nil)
    }

    @Test func interactionSamplesReadBackTheOriginalBlocks() {
        #expect(Set(AiChart.studios.map(\.0)) == Set(AiChart.examples.keys))
        #expect(AiChart.examples["liuyao"]?.contains { $0.kind == "hexagram" } == true)
        #expect(AiChart.examples["tarot"]?.contains { $0.kind == "cards" } == true)
        #expect(AiChart.examples["daliuren"]?.contains { $0.items?.count == 12 } == true)
    }

    @Test func lunarCastingUsesBeijingWallTimeAndTwelvePeriods() throws {
        let timestamp = try #require(ISO8601DateFormatter().date(from: "2024-02-09T16:05:00Z"))
        #expect(AiChart.lunarInputs(for: timestamp) == ["lunarMonth":"1", "lunarDay":"1", "hourIndex":"1"])
        #expect(AiChart.lunarInputs(for: timestamp.addingTimeInterval(3600))["hourIndex"] == "2")
    }

    @Test(arguments: [
        ("https://checkout.stripe.com/c/pay/test", true),
        ("https://checkout.stripe.com.example.test/c/pay/test", false),
        ("https://u@checkout.stripe.com/c/pay/test", false),
        ("https://checkout.stripe.com:8443/c/pay/test", false),
        ("http://checkout.stripe.com/c/pay/test", false)
    ])
    func checkoutUsesOnlyExpectedDestination(_ item: (String, Bool)) {
        let pending = CashPayment(id: 12, paymentNo: "P", status: "pending", channel: "stripe", payUrl: item.0, gardenOrderNo: nil)
        #expect((pending.checkoutURL != nil) == item.1)
        let paid = CashPayment(id: 12, paymentNo: "P", status: "success", channel: "stripe", payUrl: item.0, gardenOrderNo: nil)
        #expect(paid.checkoutURL == nil)
    }

    @MainActor
    @Test func adjacentCarvingsUseTheirBailPitchAndSeparateMaterials() throws {
        func pendant(_ name: String, id: Int64) -> DiyBeadSlot {
            let material = Material(id: id, name: name, spec: "18mm", unitPrice: 1, unit: "颗", category: "pendant",
                                    shape: "pendant", diameterMm: 18, image: "", stock: 2, status: "on_shelf")
            return DiyBeadSlot(material: material, position: 0, slotId: String(id))
        }
        let peace = pendant("平安扣", id: 42)
        let gourd = pendant("葫芦", id: 43)
        let first = DiyGeometry.dimensions(peace), second = DiyGeometry.dimensions(gourd)
        #expect(first.pitchMm == 2)
        #expect(abs(first.spacingMm - 16.02) < 0.001)
        #expect(abs(second.spacingMm - 6.84) < 0.001)
        let bracelet = DiyPhysicalLayout(slots: (0..<26).map { $0.isMultiple(of: 2) ? peace : gourd })
        #expect(bracelet.radius < 30)
        #expect(bracelet.angles.allSatisfy { $0.isFinite })
        for kind in ["pendant_peace", "pendant_gourd"] {
            let geometry = try #require(DiyMaterialAppearance.carvedCharm(kind))
            #expect(geometry.elements.count == 2)
            #expect(DiyMaterialAppearance.vertices(of: geometry).allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        }
    }
}

final class AiNativeInteractionTests: XCTestCase {
    func testFivePlateSamplesAndVerifiedPlayback() throws {
        let samples = AiChart.examples
        XCTAssertEqual(Set(samples.keys), Set(["xiaoliuren", "daliuren", "tarot", "meihua", "liuyao"]))
        for (name, blocks) in samples {
            let primary = try XCTUnwrap(PlatePresentation.primary(blocks))
            XCTAssertEqual(blocks[primary].source, name)
        }
        XCTAssertNil(PlatePresentation.primary([]))
        let steps = PlatePresentation.walk(landings: ["速喜", "小吉", "空亡"], counts: [3, 15, 8])
        XCTAssertEqual(steps.count, 26)
        XCTAssertEqual(steps.last?.palace, "空亡")
        let partial = PlatePresentation.walk(landings: ["速喜", "小吉", "空亡"], counts: [3, 1, 8])
        XCTAssertEqual(partial.map(\.count), [0, 0, 0])
        XCTAssertEqual(PlatePresentation.lines("上卦 兑 · 下卦 巽"), [false, true, true, true, true, false])
        XCTAssertEqual(PlatePresentation.lines("尚未计算"), [])
        XCTAssertEqual(PlatePresentation.movingLine("动爻：初六"), 1)
    }

    func testOnlyStructuredRecommendationsOpenAndStaleTimeDisappears() throws {
        let day = AppDateFormatter.day.string(from: try XCTUnwrap(AppDateFormatter.upcomingDates(days: 7).last))
        let json = """
        {"runtime":"harness","modelCalls":1,"toolCalls":0,"recommendations":[
        {"kind":"temple","title":"寺院","id":"a-1"},
        {"kind":"master","title":"师傅","id":"m"},
        {"kind":"product","title":"商品","id":"2"},
        {"kind":"diy","title":"手串","id":"diy"},
        {"kind":"diy_design","title":"款式","id":"3"},
        {"kind":"diy_editor","title":"设计","id":"0123456789abcdef0123456789abcdef","diy":{"wristSizeMm":160,"cordId":2,"materialIds":[1,1,1],"estimateCents":100}},
        {"kind":"topic","title":"专题","id":"bazi_dayun"},
        {"kind":"temple_service","title":"预约","id":"4","templeId":"a-1","serviceCode":"wish","date":"\(day)","slotCode":"AM"},
        {"kind":"temple_service","title":"预约","id":"4","templeId":"a-1","serviceCode":"wish","date":"2001-01-01","slotCode":"AM","detail":"过期"},
        {"kind":"temple","title":"不能打开","id":"../x"}, {"kind":"product","id":"-1","title":"不能打开"},
        {"kind":"topic","id":"bazi","title":" "}, {"kind":"link","id":"https://example.org","title":"无效"}, null
        ]}
        """
        let agent = try JSONDecoder().decode(AiAgentState.self, from: Data(json.utf8))
        let cards = try XCTUnwrap(agent.recommendations)
        let routes = cards.compactMap(\.destination)
        XCTAssertEqual(routes.count, 9)
        guard case .service("a-1", "wish", day, "AM") = routes.dropLast().last,
              case .service("a-1", "wish", nil, nil) = routes.last else {
            return XCTFail("Expected a bookable slot and a fallback without a stale date")
        }
        XCTAssertEqual(cards[8].detail, "")
    }

    func testProposalRechecksPriceInventoryFitAndBudget() throws {
        func bead(_ stock: Int, price: Double = 1) -> Material {
            Material(id: 1, name: "主珠", spec: "8mm", unitPrice: price, unit: "颗",
                     category: "main_bead", shape: "round", diameterMm: 8, image: "", stock: stock, status: "on_shelf")
        }
        let cord = Material(id: 2, name: "线", spec: "", unitPrice: 2.55, unit: "条",
                            category: "cord", image: "", stock: 2, status: "on_shelf")
        let plan = AiRecommendation.Plan(wristSizeMm: 160, budgetCents: 2700,
                                        materialIds: Array(repeating: 1, count: 24), cordId: 2, estimateCents: 2400)
        XCTAssertTrue(plan.valid)
        let preview = try XCTUnwrap(plan.prepare([bead(24), cord]))
        XCTAssertEqual(preview.cents, 2655)
        XCTAssertEqual(preview.beads.count, 24)
        XCTAssertNil(plan.prepare([bead(23), cord]))
        XCTAssertNil(plan.prepare([bead(24, price: 2), cord]))
        XCTAssertNil(plan.prepare([bead(24)]))
        let short = AiRecommendation.Plan(wristSizeMm: 160, budgetCents: nil, materialIds: [1,1,1], cordId: 2, estimateCents: 555)
        XCTAssertNil(short.prepare([bead(24), cord]))
    }

    func testFloorPlanRequiresScaleAndNonCrossingConfirmedRooms() throws {
        typealias Point = AiFloorPlan.Point
        let corners = [Point(x: 0, y: 0), Point(x: 100, y: 0), Point(x: 100, y: 200), Point(x: 0, y: 200)]
        var plan = AiFloorPlan(rooms: [.init(name: "房间", points: corners)])
        XCTAssertFalse(plan.valid)
        plan.metersPerUnit = 0.01
        XCTAssertFalse(plan.valid)
        plan.confirmed = true
        XCTAssertTrue(plan.valid)
        let field = try JSONDecoder().decode(AiSkillField.self, from: Data(#"{"key":"plan","type":"floorplan","label":"户型","required":true}"#.utf8))
        let raw = String(decoding: try JSONEncoder().encode(plan), as: UTF8.self)
        XCTAssertEqual(AiFloorPlan.read(raw), plan)
        XCTAssertTrue(field.valid(in: ["plan": raw]))
        XCTAssertFalse(field.valid(in: ["plan": "{}"]))
        XCTAssertNil(AiFloorPlan.read(String(repeating: " ", count: 20_000) + raw))
        plan.rooms[0].points.swapAt(1, 2)
        XCTAssertFalse(plan.valid)
        plan.rooms[0].points = [corners[0], corners[1], corners[0]]
        XCTAssertFalse(plan.valid)
    }

    func testUsageAndOptionalComparisonRequest() throws {
        var usage = AiChatUsage(dailyRequests: 2, dailyLimit: 2)
        XCTAssertTrue(usage.blocked)
        usage.reportLimit = 2
        usage.reportUsed = 1
        XCTAssertFalse(usage.blocked)
        usage.reportUsed = 2
        usage.pointCredits = 1
        XCTAssertFalse(usage.blocked)
        var question = AiMessageSendRequest(sessionId: "1", userId: "test", content: "问题", inputs: [:], attachments: [])
        let initial = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(question)) as? [String: Any])
        XCTAssertNil(initial["compareReportId"])
        question.compareReportId = 23
        let next = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(question)) as? [String: Any])
        XCTAssertEqual(next["compareReportId"] as? Int, 23)
    }
}
