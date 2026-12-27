import XCTest
import SwiftUI
import PDFKit
@testable import DongFangApp

final class AiReportContractTests: XCTestCase {
    func testBothCalendarsAndServerNumericConstraints() throws {
        let decoder = JSONDecoder()
        let date = try decoder.decode(AiSkillField.self, from: Data(#"{"key":"partnerBirthDate","label":"对方生日","type":"date","required":true}"#.utf8))
        XCTAssertTrue(date.valid(in: ["partnerCalendarType":"lunar", "partnerBirthDate":"1990-02-30"]))
        XCTAssertFalse(date.valid(in: ["partnerCalendarType":"solar", "partnerBirthDate":"1990-02-30"]))
        XCTAssertFalse(date.valid(in: ["partnerBirthDate":"1800-01-01"]))
        let number = try decoder.decode(AiSkillField.self, from: Data(#"{"key":"year","label":"年份","type":"number","required":true,"min":1900,"max":2100,"validation":"integer"}"#.utf8))
        XCTAssertTrue(number.valid(in: ["year":"2026"]))
        for value in ["1899", "2101", "2026.5", "nan", ""] { XCTAssertFalse(number.valid(in: ["year":value])) }
        let pillar = try decoder.decode(AiSkillField.self, from: Data(#"{"key":"pillar","label":"四柱","type":"text","required":true,"validation":"pillar"}"#.utf8))
        XCTAssertTrue(pillar.valid(in: ["pillar":"甲子"]))
        XCTAssertFalse(pillar.valid(in: ["pillar":"甲丑"]))
        let numbers = try decoder.decode(AiSkillField.self, from: Data(#"{"key":"numbers","label":"起卦数字","type":"text","required":true,"validation":"triple-numbers"}"#.utf8))
        XCTAssertTrue(numbers.valid(in: ["numbers":"1 2 3"]))
        XCTAssertFalse(numbers.valid(in: ["numbers":"1 2"]))
        let hidden = try decoder.decode(AiSkillField.self, from: Data(#"{"key":"leap","label":"闰月","type":"select","required":true,"visibleWhen":{"key":"calendar","value":"lunar"}}"#.utf8))
        XCTAssertTrue(hidden.valid(in: ["calendar":"solar"]))
    }
    func testHarnessClarificationDecodesConfirmedScalarValues() throws {
        let data = Data(#"{"runtime":"harness","modelCalls":2,"toolCalls":1,"clarification":{"skillCode":"bazi_dayun","question":"请确认资料","fields":[],"values":{"year":2026,"longitude":120.5,"name":"合成测试","missing":null}},"context":{"window":1048576,"outputBudget":16384,"estimatedInputTokens":12000,"droppedMessages":0,"summaryIncluded":false}}"#.utf8)
        let agent = try JSONDecoder().decode(AiAgentState.self, from: data)
        XCTAssertEqual(agent.clarification?.values["year"], "2026")
        XCTAssertEqual(agent.clarification?.values["longitude"], "120.5")
        XCTAssertNil(agent.clarification?.values["missing"])
        XCTAssertEqual(agent.context?.window, 1048576)
    }
    func testOldAndLockedReportsDoNotRequireGraphs() throws {
        let json = #"{"id":1,"reportNo":"TEST","skillCode":"bazi","title":"测试","version":"1","question":"测试","chapters":[],"priceCents":100,"pointsPrice":10,"status":"ready","summary":"摘要","content":"","errorMessage":"","unlocked":false,"createdAt":"2026-09-29"}"#
        let old = try JSONDecoder().decode(AiReport.self, from: Data(json.utf8))
        XCTAssertNil(old.document)
        let locked = try JSONDecoder().decode(AiReport.self, from: Data(json.dropLast().appending(",\"document\":{\"version\":0,\"runtime\":\"\",\"modelCalls\":0,\"toolCalls\":0,\"blocks\":null}}").utf8))
        XCTAssertNil(locked.document?.blocks)
    }
    func testWalletPricesDecodeWithoutPointsAndPreserveConfiguredCents() throws {
        for cents in [990, 1290, 10001] {
            let topicJSON = "{\"code\":\"bazi\",\"title\":\"专题\",\"subtitle\":\"摘要\",\"priceCents\":\(cents),\"chapters\":[],\"version\":\"1\"}"
            let topic = try JSONDecoder().decode(AiTopic.self, from: Data(topicJSON.utf8))
            XCTAssertEqual(topic.priceCents, Int64(cents))
            let reportJSON = "{\"id\":1,\"reportNo\":\"LOCAL\",\"skillCode\":\"bazi\",\"title\":\"专题\",\"version\":\"1\",\"question\":\"\",\"chapters\":[],\"priceCents\":\(cents),\"status\":\"ready\",\"summary\":\"免费摘要\",\"content\":\"\",\"errorMessage\":\"\",\"unlocked\":false,\"createdAt\":\"\"}"
            let report = try JSONDecoder().decode(AiReport.self, from: Data(reportJSON.utf8))
            XCTAssertEqual(report.priceCents, Int64(cents))
            XCTAssertFalse(report.unlocked)
            XCTAssertEqual(CashAPI.money(report.priceCents), String(format: "%.2f", Double(cents) / 100))
        }
    }
    func testCheckoutRespectsMutuallyExclusiveProviderFlags() throws {
        let data = Data(#"{"amountCents":990,"stripeEnabled":false,"mockEnabled":true,"experience":false}"#.utf8)
        let quote = try JSONDecoder().decode(CashQuote.self, from: data)
        XCTAssertEqual(quote.channel, "mock")
        let mixed = Data(#"{"amountCents":990,"stripeEnabled":true,"mockEnabled":true,"experience":false}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(CashQuote.self, from: mixed).channel)
    }
    func testTraceAndCancelContractsRemainAuthenticated() {
        XCTAssertEqual(Endpoint.aiTrace(12, 34).path, "ai/sessions/12/messages/34/trace")
        XCTAssertEqual(Endpoint.aiCancelMessage(12, 34).path, "ai/sessions/12/messages/34/cancel")
        XCTAssertTrue(Endpoint.aiTrace(12, 34).usesSessionAuthorization)
        XCTAssertTrue(Endpoint.aiCancelMessage(12, 34).usesSessionAuthorization)
    }
}

@MainActor final class AiReportRenderTests: XCTestCase {
    func testAllTwelveH5ExamplesDecodeAndEveryGraphKindRenders() throws {
        XCTAssertEqual(AiReportCatalog.examples.map(\.code), AiReportCatalog.order)
        let blocks = AiReportCatalog.examples.flatMap { $0.document?.blocks ?? [] }
        XCTAssertTrue(Set(["pillars", "elements", "timeline", "palaces", "hexagram", "cards", "pairs", "table"]).isSubset(of: Set(blocks.map(\.kind))))
        for kind in Set(blocks.map(\.kind)).sorted() {
            let block = try XCTUnwrap(blocks.first { $0.kind == kind })
            for (width, scheme) in [(320.0, ColorScheme.dark), (390.0, ColorScheme.light)] {
                let view = AiReportBlockView(block: block, expanded: kind != "pillars").padding(16).frame(width: width).fixedSize(horizontal: false, vertical: true).background(Color.bgPrimary).environment(\.colorScheme, scheme)
                let image = try XCTUnwrap(ImageRenderer(content: view).uiImage, kind)
                XCTAssertEqual(image.size.width, width)
                XCTAssertGreaterThan(try XCTUnwrap(image.pngData()).count, 1000)
                let attachment = XCTAttachment(image: image); attachment.name = "report-\(kind)-\(Int(width))"; attachment.lifetime = .keepAlways; add(attachment)
            }
        }
        let block = try XCTUnwrap(blocks.first)
        XCTAssertNotNil(ImageRenderer(content: AiReportBlockView(block: block).frame(width: 320).environment(\.dynamicTypeSize, .accessibility3)).uiImage)
    }
    func testPDFExportsUnlockedFullReportAndRejectsLockedContent() throws {
        let sample = try XCTUnwrap(AiReportCatalog.examples.first { $0.code == "bazi" })
        let report = AiReport(id: 900001, reportNo: "LOCAL-SYNTHETIC", skillCode: sample.code, title: sample.title, version: "1", question: "合成测试", chapters: [], priceCents: 0, status: "ready", summary: sample.summary, content: sample.content, errorMessage: "", unlocked: true, createdAt: "2026-09-29", document: sample.document)
        let url = try AiReportPDF.export(report)
        defer { try? FileManager.default.removeItem(at: url) }
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertGreaterThan(pdf.pageCount, 2)
        XCTAssertTrue(pdf.string?.contains("LOCAL-SYNTHETIC") == true)
        XCTAssertGreaterThan(try Data(contentsOf: url).count, 10000)
        let attachment = XCTAttachment(contentsOfFile: url); attachment.name = "report-full-chart-export.pdf"; attachment.lifetime = .keepAlways; add(attachment)
        let locked = AiReport(id: 900002, reportNo: "LOCKED", skillCode: "bazi", title: "锁定", version: "1", question: "", chapters: [], priceCents: 1, status: "ready", summary: "摘要", content: "", errorMessage: "", unlocked: false, createdAt: "")
        XCTAssertThrowsError(try AiReportPDF.export(locked))
    }
}


import Testing
struct ReportListPresentationTests {
    @Test func usesSummaryAndHidesGeneratedPrompt() {
        let report = AiReport(id: 1, reportNo: "LOCAL", skillCode: "bazi", title: "八字排盘", version: "1", question: "请围绕八字排盘生成一份完整专题报告，梳理主要依据与可行建议。", chapters: [], priceCents: 0, status: "ready", summary: "## 摘要\n**实际内容**", content: "", errorMessage: "", unlocked: false, createdAt: "2026-10-15")
        #expect(report.listPreview == "摘要 实际内容")
        #expect(report.listStatus == "已生成")
        let empty = AiReport(id: 2, reportNo: "LOCAL", skillCode: "bazi", title: "八字排盘", version: "1", question: report.question, chapters: [], priceCents: 0, status: "ready", summary: "", content: "", errorMessage: "", unlocked: false, createdAt: "2026-10-15")
        #expect(empty.listPreview == "打开查看报告内容")
        #expect(empty.listStatus == "查看报告")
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
