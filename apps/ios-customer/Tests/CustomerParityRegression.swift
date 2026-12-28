import Foundation

@main
enum CustomerParityRegression {
    static func main() throws {
        typealias Key = CustomerCatalog.Key
        let decoder = JSONDecoder()
        let campaign = Key(.campaign, 2), prize = Key(.prize, 2)
        let groups = CustomerCatalog.batches((1...101).map { Key(.product, $0) } + [campaign, prize, prize, Key(.product, 0)])
        precondition(groups.map(\.count).sorted() == [1, 1, 1, 50, 50])
        precondition(groups.allSatisfy { Set($0.map(\.kind)).count == 1 })
        precondition(campaign.kind.requiresCustomer && prize.kind.requiresCustomer && CustomerCatalog.Kind.points.requiresCustomer)
        precondition(!CustomerCatalog.Kind.product.requiresCustomer && !CustomerCatalog.Kind.temple.requiresCustomer)
        var catalog = CustomerCatalog()
        func translation(_ title: String, _ revision: String, _ accepted: Bool) throws -> CustomerCatalog.Response {
            let data = try JSONSerialization.data(withJSONObject: ["items": ["2": ["fields": ["title": title], "revision": revision, "transactionReady": accepted]]])
            return try decoder.decode(CustomerCatalog.Response.self, from: data)
        }
        catalog.include(try translation("Campaign", "v1", true), requested: [campaign])
        precondition(catalog.revisions(for: []) == nil && catalog.revisions(for: [campaign, prize]) == nil)
        for invalid in [("Prize", "", true), ("Prize", "   ", true), (" ", "v2", true), ("Prize", "v2", false)] {
            catalog.include(try translation(invalid.0, invalid.1, invalid.2), requested: [prize])
            precondition(catalog.revisions(for: [campaign, prize]) == nil)
        }
        catalog.include(try translation("Prize", "v2", true), requested: [prize])
        precondition(catalog.revisions(for: [campaign, prize, prize]) == ["reward-campaign:2":"v1","reward-prize:2":"v2"])
        print("PASS catalog batches, roles, missing or stale terms, and qualified revisions")

        let master = try decoder.decode(Master.self, from: Data(#"{"id":"test","dharmaName":"示例（演示）","serviceTags":[{"status":"enabled","serviceCode":"S001","price":1},{"status":"disabled","serviceCode":"S002","price":2}]}"#.utf8))
        precondition(master.isDemo && master.authStatus.isEmpty && master.isOnline == nil && master.offeredServices.map(\.serviceCode) == ["S001"])
        let bound = try decoder.decode(Master.self, from: Data(#"{"id":"test","manageBy":"temple","templeId":"t","serviceTags":[{"status":"","serviceCode":"S001","price":3.5},{"status":"enabled","serviceCode":"S001","price":100},{"status":"disabled","serviceCode":"S002","price":1},{"serviceCode":"S003","price":-5}]}"#.utf8))
        precondition(bound.offeredServices.count == 1 && bound.serviceFee(at: "t", for: "S001") == 3.5)
        precondition(bound.serviceFee(at: "other", for: "S001") == nil && bound.serviceFee(at: "t", for: "S002") == nil)
        for status in ["pending_payment", "pending", "confirmed", "in_progress", "pending_receipt", "cancelled", "completed", "reviewed"] {
            let data = try JSONSerialization.data(withJSONObject: ["id":"test","status":status,"paymentStatus":"refunding"])
            let booking = try decoder.decode(Booking.self, from: data)
            precondition(booking.canCancel == ["pending_payment", "pending", "confirmed", "in_progress"].contains(status))
            precondition(booking.hasConversation)
        }
        print("PASS demo identity, service visibility, cancellation and paid conversation rules")

        let paid = try decoder.decode(Booking.self, from: Data(#"{"id":"b","status":"completed","participationMode":"proxy","paymentNo":"test","paymentChannel":"mock","paymentStatus":"success"}"#.utf8))
        precondition(paid.statusEnum == .completed && paid.modeLabel == "代办" && paid.paymentChannelText == "演示支付")
        precondition(paid.paymentNo == "test" && paid.paymentStatusText == "支付成功")
        let old = try decoder.decode(Booking.self, from: Data(#"{"id":"b","paymentChannel":"balance","paymentStatus":"refunded"}"#.utf8))
        precondition(old.statusEnum == .unknown && !old.canCancel && old.paymentChannelText == "历史支付" && old.modeLabel == nil)
        let archived = try decoder.decode(BookingReview.self, from: Data(#"{"id":1,"bookingId":"b","rating":4,"content":"摘要","images":"[\"/image.png\"]"}"#.utf8))
        let current = try decoder.decode(BookingReview.self, from: Data(#"{"id":2,"bookingId":"b","rating":4,"content":"摘要","images":["/image.png"],"masterReply":"收到"}"#.utf8))
        let empty = try decoder.decode(BookingReview.self, from: Data(#"{"id":3,"bookingId":"b","rating":4,"content":"摘要","images":null}"#.utf8))
        precondition(current.masterReply == "收到" && archived.masterReply.isEmpty)
        precondition(archived.images == current.images && current.images.count == 1 && empty.images.isEmpty)
        print("PASS booking channel, mode, historic and current review images and reply")
        let base = URL(string: "https://example.org:8443/api/v1")!
        let path = "/api/v1/media/transfer/1?ref=a%2Bb"
        precondition(remoteMediaAddress(path, baseURL: base)?.absoluteString == "https://example.org:8443" + path)
        precondition(remoteMediaAddress("https://cdn.example.org/asset", baseURL: base)?.host == "cdn.example.org")
        for bad in ["//outside.invalid/p", "/\\outside.invalid", "file:///x", "relative", "data:text/plain,x"] {
            precondition(remoteMediaAddress(bad, baseURL: base) == nil)
        }
        let garden = ShifangLink(URL(string: "askxuan-customer://open/c/quiet?light=1&site=22&hall=0")!)
        precondition(garden?.site == 22 && garden?.hall == 0 && garden?.reading == true)
        precondition(ShifangLink(URL(string: "askxuan-customer://open/yunxiu/reading")!)?.reading == true)
        precondition(ShifangLink(URL(string: "askxuan-customer://open/yunxiu")!)?.reading == false)
        precondition(ShifangLink(URL(string: "askxuan-customer://other/yunxiu")!) == nil)
        func entry(_ path: String) -> ShifangLink? { ShifangLink(URL(string: "askxuan-customer://open/yunxiu?" + path)!) }
        precondition(entry("view=receipts&order=DEMO-1")?.order == "DEMO-1")
        precondition(entry("view=offerings")?.panel == "随喜供养")
        precondition(entry("view=oracle")?.panel == "抽签与掷筊")
        precondition(entry("slip=5")?.slip == 5)
        precondition(entry("view=history")?.panel == "造像史册" && entry("view=bronzes")?.panel == "造像史册")
        precondition(entry("view=voices")?.panel == "祈愿回应")
        precondition(entry("view=listen")?.panel == "诵读")
        precondition(entry("view=wish")?.panel == "许愿与还愿" && entry("view=self")?.panel == "许愿与还愿")
        precondition(entry("tablet=bad")?.panel == nil && entry("shared=example")?.panel == "朋友的寄语")
        precondition(entry("tablet=cd930ec5-b92e-4e45-8b38-fabafeef01dc")?.panel == "供奉陈列")
        print("PASS signed media paths and three native garden entry points")
        print("PASS 10 garden link checks, including read-only panel routing, share and receipt identifiers")
        precondition(CustomerNativeLink(URL(string: "askxuan-customer://open/c/live/15")!)?.route == "/c/live/15")
        for path in ["live/0", "live/room", "live/1/2"] {
            precondition(CustomerNativeLink(URL(string: "askxuan-customer://open/c/" + path)!) == nil)
        }
        let checkout = CustomerNativeLink(URL(string: "askxuan-customer://open/c/shop/orders/22")!)
        precondition(checkout?.route == "/c/shop/orders/22")
        let target = "/c/services/lamp?templeId=demo&date=2030-01-01&slotCode=morning"
        precondition(CustomerNativeLink(URL(string: "askxuan-customer://open" + target)!)?.route == target)
        precondition(CustomerNativeLink(URL(string: "askxuan-customer://open/c/payments/return")!) == nil)
        precondition(CustomerNativeLink(URL(string: "askxuan-customer://open/admin/models")!) == nil)
        let config = try JSONSerialization.data(withJSONObject: ["location": "场地", "description": "说明", "imageUrl": 7])
        let payload = try JSONSerialization.data(withJSONObject: ["name": "活动", "config": String(decoding: config, as: UTF8.self), "startTime": false])
        let activity = try decoder.decode(CustomerMarketingActivity.self, from: payload)
        precondition(activity.location == "场地" && activity.description == "说明" && activity.startTime.isEmpty && activity.imageUrl == nil)
        let invalid = try decoder.decode(CustomerMarketingActivity.self, from: Data(#"{"name":"活动","config":"broken"}"#.utf8))
        precondition(invalid.name == "活动" && invalid.description == nil && invalid.location == nil)
        print("PASS precise native links, reserved payment route and marketing field fallback")
    }
}
