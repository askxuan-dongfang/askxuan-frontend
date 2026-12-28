// Compile only in a DEBUG test host using @testable import. Never include in MasterApp.
import Foundation
import UIKit
@testable import MasterApp

#if DEBUG && targetEnvironment(simulator)
private final class NoMediaRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
#endif

@MainActor
enum MasterIntegration {
    private enum Check: Error { case wrongEnvironment, login, contract, restore }
    private struct Session: Decodable { let accessToken: String; let refreshToken: String? }
    private struct Announcements: Decodable {
        struct Row: Decodable { let id: Int64; let title: String; let content: String; let publishTime: String }
        let list: [Row]
        let total: Int
    }

    static func run() async throws -> [String] {
        let env = ProcessInfo.processInfo.environment
        let api = APIClient.shared
        guard AppConfig.usingLocalFixture,
              AppConfig.baseURL.absoluteString == "http://127.0.0.1:28080/api/v1",
              api.baseURL == AppConfig.baseURL,
              let path = env["ASKXUAN_INTEGRATION_LOGIN"], path.hasPrefix("/") else { throw Check.wrongEnvironment }
        let login = try JSONDecoder().decode(Session.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        let store = AuthStore.shared
        store.didLogin(token: login.accessToken, refreshToken: login.refreshToken)
        guard store.isLoggedIn, !store.isApplicant, store.masterId != nil else { throw Check.login }
        NativeChatNotifications.shared.configure { AuthStore.shared.chatIdentity }
        guard NativeChatNotifications.shared.identity() != nil else { throw Check.login }
        var rows: [String] = ["PASS /m/login local master session"]
        func test(_ name: String, _ body: () async throws -> String) async {
            do { rows.append("PASS \(name) " + (try await body())) }
            catch APIError.serverError(let code, _) { rows.append("FAIL \(name) code=\(code)") }
            catch APIError.decodingError { rows.append("FAIL \(name) DTO") }
            catch { rows.append("FAIL \(name) \(type(of: error))") }
        }
        await test("/m/login options") {
            let _: IdentityOptions = try await api.request(.accountAuth(path: "options", body: nil))
            return "decoded"
        }
        await test("/m/onboarding directory only") {
            let catalog: WorkTraditionList = try await api.request(.directoryTags)
            return "count=\(catalog.list.count)"
        }
        await test("/m/settings") {
            let _: LoginAccount = try await LoginAccount.load()
            return "account"
        }
        await test("/m/profile") {
            let me: MasterProfile = try await api.request(.masterProfile)
            return "specialties=\(me.specialties.count)"
        }
        await test("/m/service-tags") {
            let result: MasterServiceTagsResponse = try await api.request(.masterServiceTags)
            return "count=\(result.list.count)"
        }
        await test("/m workspace") {
            let model = WorkspaceViewModel()
            await model.load()
            guard model.profile != nil, model.earnings != nil, model.tasksLoaded,
                  model.todayTotal != nil, model.pendingTotal != nil else { throw Check.contract }
            return "pending=\(model.pendingBookings.count) today=\(model.allBookings.count) reviewsLoaded=\(model.reviewsLoaded)"
        }
        var bookingID: String?
        await test("/m/bookings") {
            let page: BookingListResponse = try await api.request(.masterBookings(status: nil, page: 1, size: 20))
            bookingID = page.list.first?.id
            return "count=\(page.list.count)"
        }
        if let bookingID {
            await test("/m/bookings/:id") {
                let detail: Booking = try await api.request(.masterBookingDetail(id: bookingID))
                guard detail.id == bookingID else { throw Check.contract }
                return "decoded"
            }
        } else { rows.append("SKIP /m/bookings/:id empty") }
        await test("/m/fulfillment") {
            let list = try await JourneyAPI.index()
            if let id = list.list.first?.id { bookingID = id }
            return "count=\(list.list.count)"
        }
        if let bookingID {
            await test("/m/fulfillment/:id") {
                let detail = try await JourneyAPI.progress(bookingID)
                return "records=\(detail.records.count) receipts=\(detail.receipts.count)"
            }
        } else { rows.append("SKIP /m/fulfillment/:id empty") }
        await test("/m/calendar") {
            let page: ScheduleListResponse = try await api.request(.masterSchedules(date: nil, page: 1, size: 50))
            if let row = page.list.first {
                let result: ScheduleListResponse = try await api.request(.masterSchedules(date: row.date, page: 1, size: 50))
                guard result.list.contains(where: { $0.id == row.id && $0.revision == row.revision }) else { throw Check.contract }
            }
            return "count=\(page.list.count)"
        }
        var taskID: Int64?
        await test("/m/blessings") {
            let page: BlessingTaskListResponse = try await api.request(.blessingTasks(status: nil, page: 1, size: 20))
            taskID = page.list.first?.id
            return "count=\(page.list.count)"
        }
        if let taskID {
            await test("/m/blessings/:id") {
                let detail: BlessingTask = try await api.request(.blessingTaskDetail(id: taskID))
                guard detail.id == taskID else { throw Check.contract }
                return "certificates=\(detail.certificateUrls.count)"
            }
        } else { rows.append("SKIP /m/blessings/:id empty") }
        await test("/m/announcements") {
            let result: Announcements = try await ChatNativeAPI.get("announcements/list", query: [
                .init(name: "targetAudience", value: "master"), .init(name: "includeAll", value: "true"),
                .init(name: "page", value: "1"), .init(name: "size", value: "20")
            ])
            return "count=\(result.list.count)"
        }
        await test("/m/chats notices") {
            let result: MessageListResponse = try await api.request(.masterMessages(isRead: -1, page: 1, size: 20))
            return "count=\(result.list.count)"
        }
        var thread: String?
        await test("/m/chats") {
            let page: MasterBookingChatListResponse = try await ChatNativeAPI.conversations(page: 1)
            thread = page.list.first?.id
            return "count=\(page.list.count)"
        }
        if let thread {
            await test("/m/chats/:id") {
                let _: ChatThread.Peer = try await ChatNativeAPI.get("chats/\(thread)")
                let result: ChatThread.Window = try await ChatNativeAPI.get("chats/\(thread)/messages", query: [.init(name: "size", value: "50")])
                return "count=\(result.list.count)"
            }
        } else { rows.append("SKIP /m/chats/:id empty") }
        await test("/m/content posts") {
            let page: MasterCommunityPostList = try await api.request(.masterCommunityPosts(status: nil, page: 1, size: 50))
            return "count=\(page.list.count)"
        }
        await test("/m/content capabilities") {
            let _: LiveCapabilities = try await api.request(.liveCapabilities)
            return "decoded"
        }
        #if DEBUG && targetEnvironment(simulator)
        rows += await mediaSubmission()
        #endif
        for mode in ["accounting_only", "demo"] {
            await test("/m/earnings \(mode)") {
                let wallet: ProviderWallet = try await api.request(.providerWallet(page: 1, mode: mode))
                guard wallet.recordMode == mode else { throw Check.contract }
                return "settlements=\(wallet.settlements.count) withdrawals=\(wallet.withdrawals.count)"
            }
        }
        await test("/m/earnings/history") {
            let summary: EarningsSummary = try await api.request(.earningsSummary)
            let page: EarningsDetailResponse = try await api.request(.earningsDetails(serviceType: nil, page: 1, size: 20))
            return "months=\(summary.trend.count) details=\(page.list.count)"
        }
        await test("/m/growth") {
            let rules: [GrowthPolicy] = try await GrowthAPI.request("provider/policies?ownerType=master")
            let bills: [GrowthBill] = try await GrowthAPI.request("provider/bills?ownerType=master")
            return "policies=\(rules.count) bills=\(bills.count)"
        }
        await test("/m/reviews ratings") {
            let result: [MasterRatingSummary] = try await api.request(.reviewRatings)
            return "count=\(result.count)"
        }
        await test("/m/reviews") {
            let result: ReviewListResponse = try await api.request(.masterReviews(rating: nil, page: 1, size: 20))
            return "count=\(result.list.count)"
        }
        // Restore the original guide. The submitted local article stays pending for the platform test.
        let before: MasterProfile = try await api.request(.masterProfile)
        let marker = "本机联调-" + UUID().uuidString
        await test("/m/pricing PUT + GET") {
            let _: MasterProfile = try await api.request(.masterProfileUpdate(.init(pricing: marker)))
            let changed: MasterProfile = try await api.request(.masterProfile)
            guard changed.pricing == marker else { throw Check.contract }
            return "verified"
        }
        let _: MasterProfile = try await api.request(.masterProfileUpdate(.init(pricing: before.pricing)))
        let after: MasterProfile = try await api.request(.masterProfile)
        guard after.pricing == before.pricing else { throw Check.restore }
        rows.append("PASS /m/pricing restore verified")
        return rows
    }

    #if DEBUG && targetEnvironment(simulator)
    private static func mediaSubmission() async -> [String] {
        let base = AppConfig.baseURL
        guard AppConfig.usingLocalFixture, base.absoluteString == "http://127.0.0.1:28080/api/v1",
              AuthStore.shared.chatIdentity?.role == "master" else { return ["FAIL /m/content loopback-only"] }
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration: config, delegate: NoMediaRedirect(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let api = APIClient(session: session)
        // The session wrapper attaches the isolated login. Do not read any production keychain tokens.
        api.tokenProvider = { nil }
        api.refreshTokenProvider = { nil }
        var results: [String] = []
        var step = "bundled image"
        do {
            let icon = Bundle.main.bundleURL.appendingPathComponent("AppIcon60x60@2x.png")
            guard let image = UIImage(contentsOfFile: icon.path) ?? UIImage(named: "brand-logo"),
                  let bytes = image.pngData(), !bytes.isEmpty else { throw Check.contract }

            step = "request media upload"
            let input = try MasterMedia.credential(for: bytes, video: false)
            let ticket: MediaUploadCredential = try await api.request(.mediaUploadCredential(input))
            guard ticket.mediaId > 0, let url = MasterMedia.url(ticket.uploadUrl, base: base),
                  url.scheme == base.scheme, url.host == base.host, url.port == base.port,
                  url.path == "/api/v1/media/transfer/\(ticket.mediaId)" else { throw Check.wrongEnvironment }
            results.append("PASS /m/content upload ticket bytes=\(bytes.count)")
            step = "PUT local media transfer"
            try await api.upload(bytes, to: url, headers: ticket.uploadHeaders)
            results.append("PASS /m/content PUT local media transfer")

            step = "media complete"
            let completed: MediaAsset = try await api.request(.mediaComplete(id: ticket.mediaId, coverMediaId: nil))
            guard completed.id == ticket.mediaId, completed.mediaType == "image", completed.status == "ready",
                  completed.fileSize == Int64(bytes.count) else { throw Check.contract }
            step = "media detail"
            let asset: MediaAsset = try await api.request(.mediaDetail(id: completed.id))
            guard asset.id == completed.id, asset.status == "ready", asset.fileSize == completed.fileSize else { throw Check.contract }
            results.append("PASS /m/content media complete + detail ready")

            step = "create article draft"
            var draft = MasterPostDraft()
            draft.type = "article"
            draft.title = "本机专用 · 大师端图文联调 " + String(UUID().uuidString.prefix(8))
            draft.content = "本机隔离测试草稿，使用随包应用图标。"
            draft.images = [asset.id]
            let created: MasterCommunityPost = try await api.request(.masterCommunityPostCreate(try draft.request(submit: false)))
            guard !created.id.isEmpty, created.status == "draft", created.title == draft.title,
                  created.coverMediaId == asset.id, created.assets.map(\.mediaId) == [asset.id] else { throw Check.contract }
            results.append("PASS /m/content article draft created")
            step = "edit article draft"
            var editor = MasterPostDraft(created)
            editor.content = "本机隔离测试专用。大师端上传并修改图文，待平台审核后核对用户端显示。"
            let edited: MasterCommunityPost = try await api.request(
                .masterCommunityPostUpdate(id: created.id, try editor.request(submit: false)))
            guard edited.id == created.id, edited.status == "draft", edited.content == editor.content,
                  edited.assets.map(\.mediaId) == [asset.id] else { throw Check.contract }
            results.append("PASS /m/content article draft edited")

            step = "submit local review"
            let submitted: MasterCommunityPost = try await api.request(.masterCommunityPostStatus(id: created.id, status: "submit"))
            guard submitted.id == created.id, submitted.status == "pending" else { throw Check.contract }
            step = "read pending article"
            let pending: MasterCommunityPostList = try await api.request(.masterCommunityPosts(status: "pending", page: 1, size: 50))
            guard let row = pending.list.first(where: { $0.id == created.id }),
                  row.status == "pending", row.type == "article", row.title == editor.title,
                  row.content == editor.content, row.coverMediaId == asset.id,
                  row.assets.map(\.mediaId) == [asset.id] else { throw Check.contract }
            results.append("PASS /m/content article submitted + pending readback assets=1")
        } catch APIError.serverError(let code, _) {
            results.append("FAIL /m/content \(step) code=\(code)")
        } catch APIError.decodingError {
            results.append("FAIL /m/content \(step) DTO")
        } catch {
            results.append("FAIL /m/content \(step) \(type(of: error))")
        }
        return results
    }
    #endif
}
