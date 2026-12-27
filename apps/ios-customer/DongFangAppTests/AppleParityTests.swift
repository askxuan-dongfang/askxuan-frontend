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
