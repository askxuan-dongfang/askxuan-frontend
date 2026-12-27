import Foundation
import SwiftUI

// Only presentation colors depend on UIKit. API methods, bodies, decoding and view models are app code.
extension Color {
    static let stateWarning = Color.orange
    static let stateSuccess = Color.green
    static let brandLight = Color.teal
    static let accentDefault = Color.yellow
    static let textTertiary = Color.gray
}

final class APIClient {
    static let shared = APIClient()
    var data = [String: Any]()
    var writes: [Endpoint] = []
    var failOnce = true
    var replyID: Int64 = 1
    var pending: CheckedContinuation<Void, Never>?

    @MainActor func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        var result: Any
        switch endpoint {
        case .masterProfile, .reviewRatings, .masterSchedules:
            result = data[endpoint.path]!
        case .masterReviews(let rating, let page, _):
            if page == 2 && failOnce { failOnce = false; throw URLError(.timedOut) }
            if rating == nil { await withCheckedContinuation { pending = $0 } }
            var values = data[endpoint.path] as! [String: Any]
            let rows = values["list"] as! [[String: Any]]
            values["list"] = rating == 5 ? (page == 1 ? [rows[0]] : [rows[0], rows[2]]) : rows
            values["total"] = 24
            result = values
        case .masterReviewReply:
            writes.append(endpoint)
            result = ["id": replyID]
        case .blessingTasks(let status, _, _):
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
        print("Passed \(passed) offline master workflow checks")
    }
}
