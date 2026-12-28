import Foundation
import SwiftUI

// Only presentation colors depend on UIKit. API methods, bodies, decoding and view models are app code.
extension Color {
    static let stateWarning = Color.orange
    static let stateSuccess = Color.green
    static let brandLight = Color.teal
    static let accentDefault = Color.yellow
    static let accentDark = Color.brown
    static let textTertiary = Color.gray
}

final class APIClient {
    static let shared = APIClient()
    var data = [String: Any]()
    var writes: [Endpoint] = []
    var failOnce = true
    var liveBindFails = true
    var todayFails = true
    var room: [String: Any] = ["id": 18, "roomNo": "TEST", "masterId": "1", "ownerId":"1", "title":"开示", "status":"created", "openimGroupId":"", "pushUrl":"", "watchUrl":""]
    var replyID: Int64 = 1
    var pending: CheckedContinuation<Void, Never>?

    @MainActor func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        var result: Any
        switch endpoint {
        case .masterProfile, .reviewRatings, .masterSchedules, .earningsSummary, .masterCommunityPosts, .liveCapabilities:
            result = data[endpoint.path]!
        case .mediaDetail:
            guard let asset = data[endpoint.path] else { throw URLError(.fileDoesNotExist) }
            result = asset
        case .masterCommunityPostUpdate:
            writes.append(endpoint)
            let page = data["admin/masters/community/posts"] as! [String: Any]
            result = (page["list"] as! [[String: Any]])[0]
        case .liveRoomCreate, .liveRoomBindOpenIM, .liveRoomStart, .liveRoomClose:
            writes.append(endpoint)
            switch endpoint {
            case .liveRoomBindOpenIM(_, let id):
                if liveBindFails { liveBindFails = false; throw URLError(.timedOut) }
                room["openimGroupId"] = id
            case .liveRoomStart: room["status"] = "live"
            case .liveRoomClose: room["status"] = "ended"
            default: break
            }
            result = room
        case .masterBookings(let status, _, let size, let date):
            if size == 1 {
                if status == "cancelled" { throw URLError(.timedOut) }
                result = ["total": date == nil ? 5 : 2]
                break
            }
            if todayFails && date != nil { throw URLError(.timedOut) }
            result = data[endpoint.path]!
        case .masterBookingReview:
            result = data["admin/masters/reviews"]!
        case .masterReviews(let rating, let page, let size):
            if page == 2 && failOnce { failOnce = false; throw URLError(.timedOut) }
            if rating == nil && size != 1 { await withCheckedContinuation { pending = $0 } }
            var values = data[endpoint.path] as! [String: Any]
            let rows = values["list"] as! [[String: Any]]
            values["list"] = rating == 5 ? (page == 1 ? [rows[0]] : [rows[0], rows[2]]) : rows
            values["total"] = 24
            result = values
        case .masterReviewReply:
            writes.append(endpoint)
            result = ["id": replyID]
        case .blessingTasks(let status, _, let size):
            if size == 1 { result = ["total": status == nil ? 3 : 1]; break }
            if status == nil { await withCheckedContinuation { pending = $0 } }
            var values = data[endpoint.path] as! [String: Any]
            var row = (values["list"] as! [[String: Any]])[0]
            row["status"] = status ?? "assigned"
            values["list"] = [row]
            result = values
        case .masterScheduleUpdate(_, _, let status, _):
            writes.append(endpoint)
            if status == "off" {
                var values = data[endpoint.path] as! [String: Any]
                var row = (values["list"] as! [[String: Any]])[0]
                row["timeSlots"] = []
                row["status"] = "off"
                values["list"] = [row]
                data[endpoint.path] = values
            }
            result = ["id": 1]
        default: fatalError("Unexpected endpoint " + endpoint.path)
        }
        return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: result))
    }
}

@main struct MasterWorkflowRegression {
    @MainActor static func main() async throws {
        var passed = 0
        func check(_ condition: Bool, _ name: String) {
            precondition(condition, name)
            passed += 1
            print("✓ " + name)
        }
        func body(_ endpoint: Endpoint) throws -> [String: Any] {
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(endpoint.body!)) as! [String: Any]
        }
        let api = APIClient.shared
        let fixture = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        api.data = try JSONSerialization.jsonObject(with: fixture) as! [String: Any]
        let calendar = CalendarViewModel()
        await calendar.load()
        check(calendar.ready && !calendar.changed, "existing schedule loaded")
        calendar.toggle("09:00-12:00")
        await calendar.save()
        check(calendar.changed && !calendar.canSave && api.writes.isEmpty, "empty draft does not close the day")
        calendar.discard()
        check(!calendar.changed && !calendar.selectedSlots.isEmpty, "discard restores saved slots")
        calendar.toggle("13:00-17:00")
        await calendar.save()
        let first = api.writes.last!
        let payload = try body(first)
        check(first.httpMethod == .PUT && first.path == "admin/masters/schedules", "save schedule endpoint")
        check(payload["revision"] as? Int == 3 && payload["status"] as? String == "available"
              && payload["timeSlots"] as? [String] == ["09:00-12:00", "13:00-17:00"], "revision and ordered slots sent")
        await calendar.save(restDay: true)
        check(calendar.resting, "explicit rest day")
        await calendar.save(restDay: true)
        check(api.writes.count == 2, "already resting cannot be re-submitted")
        let byBooking = Endpoint.masterBookingReview("1")
        let scope = Dictionary(uniqueKeysWithValues: (byBooking.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        check(byBooking.path == "admin/reviews" && byBooking.httpMethod == .GET && scope["targetType"] == "booking"
              && scope["targetId"] == "1" && scope["status"] == "normal", "booking review uses the scoped query")
        let linked = ReviewsViewModel(bookingID: "1")
        await linked.load()
        check(linked.reviews.map(\.id) == [1] && linked.nextPage == nil, "linked review excludes unrelated bookings")
        let noMatch = ReviewsViewModel(bookingID: "other")
        await noMatch.load()
        check(noMatch.reviews.isEmpty, "missing review does not fall back to an unrelated order")
        let reviews = ReviewsViewModel()
        await reviews.loadSummary()
        check(reviews.summary?.average == 4.67 && reviews.summary?.count == 3, "master summary independent of page average")
        let old = Task { await reviews.load() }
        while api.pending == nil { await Task.yield() }
        reviews.ratingFilter = 5
        await reviews.load()
        api.pending?.resume()
        api.pending = nil
        await old.value
        check(reviews.reviews.map(\.id) == [1], "late result cannot replace new rating filter")
        await reviews.load(page: 2)
        check(reviews.nextPage == 2 && reviews.errorMessage != nil, "failed next page is retryable")
        await reviews.load(page: 2)
        check(reviews.reviews.map(\.id) == [1, 3] && reviews.nextPage == nil, "retry merges duplicate pages")
        for rejected in ["  ", String(repeating: "字", count: 501)] {
            do { try await reviews.reply(to: reviews.reviews.first!, content: rejected); fatalError("Invalid reply sent") }
            catch { check(api.writes.count == 2, "reject blank or over-limit reply") }
        }
        api.replyID = 4
        do { try await reviews.reply(to: reviews.reviews.first!, content: "谢谢"); fatalError("Wrong review confirmed") }
        catch { check(reviews.reviews[0].masterReply?.isEmpty != false, "ignore mismatched reply confirmation") }
        api.replyID = 1
        try await reviews.reply(to: reviews.reviews.first!, content: "  谢谢 ")
        let written = api.writes.last!
        check(written.httpMethod == .POST && written.path == "admin/reviews/1/reply", "reply endpoint")
        let reply = try body(written)
        check(reply["replierType"] as? String == "master" && reply["replierId"] as? String == "" &&
              reply["content"] as? String == "谢谢" && reviews.reviews.first?.masterReply == "谢谢", "server-resolved identity and reply")
        let tasks = BlessingTasksViewModel()
        let stale = Task { await tasks.load() }
        while api.pending == nil { await Task.yield() }
        tasks.selectedStatus = .accepted
        await tasks.load()
        api.pending?.resume()
        await stale.value
        check(tasks.tasks.first?.canStart == true && tasks.tasks.first?.canAccept == false, "late task list cannot overwrite new status")
        tasks.selectedStatus = .unknown
        await tasks.load()
        check(tasks.tasks.first?.canAccept == false, "unknown status cannot be accepted")
        let service = Endpoint.masterServiceTagsUpdate(.init(tags: [.init(serviceCode: "S001", price: 88.5)]))
        check(service.httpMethod == .PUT && service.path == "admin/masters/service-tags", "service tag update uses PUT")
        let serviceTags = try body(service)["tags"] as! [[String: Any]]
        check(serviceTags.first?["price"] as? Double == 88.5, "service price retains fractional value")
        await tasks.loadCounts([nil, .assigned, .completed])
        check(tasks.counts[""] == 3 && tasks.counts["assigned"] == 1, "blessing totals for unselected tabs")
        let bookings = BookingsViewModel(date: "2026-12-28")
        await bookings.loadCounts([nil, .pending, .cancelled])
        check(bookings.counts[""] == 2 && bookings.counts["pending"] == 2 && bookings.counts["cancelled"] == nil,
              "failed count is not zero and other booking totals remain available")
        bookings.filter.date = nil
        check(bookings.counts.isEmpty, "date change clears obsolete totals")
        await bookings.loadCounts([nil, .pending])
        check(bookings.counts[""] == 5, "booking counts use the current date filter")
        let workspace = WorkspaceViewModel()
        await workspace.load()
        check(workspace.todayTotal == nil && workspace.pendingTotal == 1 && workspace.profile != nil,
              "unavailable today query does not erase pending bookings or profile")
        api.todayFails = false
        await workspace.load()
        check(workspace.todayTotal == 1 && workspace.tasksLoaded, "workspace refresh recovers partial failure")
        let base = URL(string: "https://local.invalid:8443/api/v1")!
        check(MasterMedia.url("/api/v1/media/transfer/2?x=a%2Fb&y=2", base: base)?.absoluteString ==
              "https://local.invalid:8443/api/v1/media/transfer/2?x=a%2Fb&y=2", "relative media path preserves origin, port and encoded query")
        check(MasterMedia.url("//example.org/a", base: base) == nil && MasterMedia.url("file:///tmp/1", base: base) == nil, "ignore non-web media")
        let mov = try MasterMedia.credential(for: Data("0000ftypqt  ".utf8), video: true)
        let mp4 = try MasterMedia.credential(for: Data("0000ftypisom".utf8), video: true)
        check(mov.contentType == "video/quicktime" && mp4.contentType == "video/mp4", "distinguish MOV and MP4 for media service inspection")
        let png = try MasterMedia.credential(for: Data([137,80,78,71,13,10,26,10]), video: false)
        check(png.contentType == "image/png", "PNG is never mislabeled as JPEG")
        check((try? MasterMedia.credential(for: Data(repeating: 0, count: (8 << 20) + 1), video: false)) == nil,
              "reject images above the service limit")
        let studio = MediaStudioViewModel()
        await studio.reload()
        await studio.edit(studio.posts[0])
        check(studio.draft.images == [7,8] && studio.error != nil && studio.previews.count == 1, "partial preview failure retains both draft assets in server order")
        studio.draft.moveEarlier(8)
        var post = try studio.draft.request(submit: false)
        check(post.coverMediaId == 8 && post.assets.map(\.mediaId) == [8,7] && post.assets.map(\.sort) == [0,1],
              "move image to cover and serialize contiguous order")
        studio.draft.type = "video"
        check((try? studio.draft.request(submit: true)) == nil, "a video cannot fall back to a previous image list")
        studio.draft.type = "article"
        studio.draft.title = String(repeating: "字", count: 121)
        check((try? studio.draft.request(submit: true)) == nil, "reject over-limit title")
        studio.draft.title = "  练习  "
        studio.draft.images.removeFirst()
        post = try studio.draft.request(submit: false)
        check(post.title == "练习" && post.coverMediaId == 7 && post.assets.count == 1, "removing cover promotes the next image")
        await studio.save(submit: false)
        check(api.writes.last?.httpMethod == .PUT && api.writes.last?.path == "admin/masters/community/posts/POST-1" && !studio.dirty,
              "existing post update uses PUT and clears dirty state")
        let previousWrites = api.writes.count
        await studio.start(title: "  ", group: "a")
        check(api.writes.count == previousWrites, "reject empty live title")
        await studio.start(title: "开示", group: " grp ")
        check(studio.room?.status == "created" && studio.error != nil, "failed binding retains created room")
        await studio.start(title: "开示", group: " grp ")
        await studio.start(title: "开示", group: " grp ")
        check(studio.room?.status == "live" && studio.room?.openimGroupId == "grp" &&
              api.writes.filter { $0.path == "live/rooms" }.count == 1, "retry resumes binding and cannot start twice")
        await studio.close()
        check(studio.room?.status == "ended", "close a live room")
        check(Endpoint.providerWallet(page: 1).path == "finance/records/master" &&
              Endpoint.simulateWalletPayout(settlementId: 1).path == "finance/records/master/simulate-payout", "finance routes match the gateway")
        print("Passed \(passed) offline master workflow checks")
    }
}
