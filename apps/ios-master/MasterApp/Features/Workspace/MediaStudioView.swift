import SwiftUI
import PhotosUI
import AVKit

@MainActor
final class MediaStudioViewModel: ObservableObject {
    @Published var draft = MasterPostDraft()
    @Published private(set) var original = MasterPostDraft()
    @Published private(set) var previews: [Int64: MediaAsset] = [:]
    @Published private(set) var posts: [MasterCommunityPost] = []
    @Published private(set) var capabilities: LiveCapabilities?
    @Published private(set) var room: LiveRoom?
    @Published private(set) var working = false
    @Published private(set) var loading = true
    @Published private(set) var postsError: String?
    @Published private(set) var capabilityError: String?
    @Published var error: String?
    @Published var notice: String?
    private let api: APIClient

    init(api: APIClient = .shared) { self.api = api }

    var dirty: Bool {
        if original.editingID == nil {
            return !draft.title.isEmpty || !draft.content.isEmpty || !draft.beliefCode.isEmpty ||
                !draft.images.isEmpty || draft.coverID != nil || draft.videoID != nil
        }
        return draft != original
    }

    func reload() async {
        loading = true
        postsError = nil
        capabilityError = nil
        defer { loading = false }
        async let capabilities: LiveCapabilities = api.request(.liveCapabilities)
        await loadPosts()
        do { self.capabilities = try await capabilities }
        catch { if !Task.isCancelled { capabilityError = error.localizedDescription } }
    }

    private func loadPosts() async {
        do {
            let response: MasterCommunityPostList = try await api.request(.masterCommunityPosts(status: nil, page: 1, size: 50))
            posts = response.list
            postsError = nil
        } catch { if !Task.isCancelled { postsError = error.localizedDescription } }
    }

    func edit(_ post: MasterCommunityPost?) async {
        guard !working else { return }
        reset()
        guard let post else { return }
        draft = MasterPostDraft(post)
        original = draft
        await loadPreviews()
    }

    func loadPreviews() async {
        guard !working else { return }
        working = true
        defer { working = false }
        error = nil
        for id in draft.previewIDs where previews[id] == nil {
            do {
                let media: MediaAsset = try await api.request(.mediaDetail(id: id))
                previews[id] = media
            } catch {
                self.error = "部分素材暂不可预览，已保留原素材。"
            }
        }
    }

    private func reset() {
        draft = MasterPostDraft()
        original = draft
        previews = [:]
        error = nil
        notice = nil
    }

    private func run(_ action: () async throws -> Void) async {
        guard !working else { return }
        working = true
        notice = nil
        error = nil
        defer { working = false }
        do { try await action() }
        catch { self.error = error.localizedDescription }
    }

    func uploadImages(_ items: [PhotosPickerItem], cover: Bool = false) async {
        await run {
            guard cover || draft.images.count + items.count <= 9 else { throw MasterMedia.Issue.images }
            for item in items {
                guard let raw = try await item.loadTransferable(type: Data.self) else { throw MasterMedia.Issue.image }
                // The service accepts JPEG, PNG, GIF and WebP. Convert HEIC from the camera roll.
                let bytes: Data
                if raw.dropFirst(4).starts(with: "ftyp".utf8) {
                    guard let jpeg = UIImage(data: raw)?.jpegData(compressionQuality: 0.85) else { throw MasterMedia.Issue.image }
                    bytes = jpeg
                } else { bytes = raw }
                let media = try await api.uploadMedia(bytes)
                previews[media.id] = media
                if cover { draft.coverID = media.id }
                else { draft.images.append(media.id) }
            }
            notice = cover ? "视频封面已上传" : "已上传 \(items.count) 张图片"
        }
    }

    func uploadVideo(_ item: PhotosPickerItem) async {
        await run {
            guard let bytes = try await item.loadTransferable(type: Data.self) else { throw MasterMedia.Issue.video }
            let media = try await api.uploadMedia(bytes, video: true, coverID: draft.coverID)
            previews[media.id] = media
            draft.videoID = media.id
            if media.coverMediaId > 0 { draft.coverID = media.coverMediaId }
            notice = "视频素材上传完成"
        }
    }

    func save(submit: Bool) async {
        await run {
            let body = try draft.request(submit: submit)
            let endpoint = draft.editingID.map { Endpoint.masterCommunityPostUpdate(id: $0, body) } ?? .masterCommunityPostCreate(body)
            let _: MasterCommunityPost = try await api.request(endpoint)
            reset()
            notice = submit ? "已提交审核" : "草稿已保存"
            await loadPosts()
        }
    }

    func changeStatus(_ post: MasterCommunityPost) async {
        await run {
            let status = post.status == "approved" ? "off_shelf" : "submit"
            let _: MasterCommunityPost = try await api.request(.masterCommunityPostStatus(id: post.id, status: status))
            if draft.editingID == post.id { reset() }
            notice = status == "submit" ? "已提交审核" : "内容已下架"
            await loadPosts()
        }
    }

    func start(title: String, group: String) async {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = group.trimmingCharacters(in: .whitespacesAndNewlines)
        guard capabilities?.canStart == true, room?.status != "live" else { return }
        guard !title.isEmpty, !group.isEmpty else { error = "请填写直播标题和 OpenIM 群组 ID"; return }
        await run {
            // A binding or start failure leaves a created room. Retry the remaining step in that room.
            if room?.status != "created" {
                let body = LiveRoomCreateRequest(title: title, coverMediaId: draft.coverID, openimGroupId: nil)
                room = try await api.request(.liveRoomCreate(body))
            }
            guard let created = room else { return }
            if created.openimGroupId != group {
                room = try await api.request(.liveRoomBindOpenIM(id: created.id, groupId: group))
            }
            room = try await api.request(.liveRoomStart(id: created.id))
        }
    }

    func close() async {
        guard let current = room, current.status == "live" else { return }
        await run { room = try await api.request(.liveRoomClose(id: current.id)) }
    }
}

struct MediaStudioView: View {
    @StateObject private var model = MediaStudioViewModel()
    @State private var video: PhotosPickerItem?
    @State private var cover: PhotosPickerItem?
    @State private var photos: [PhotosPickerItem] = []
    @State private var liveTitle = "线上开示"
    @State private var groupID = ""
    @State private var nextPost: MasterCommunityPost?
    @State private var confirmDiscard = false
    @State private var statusPost: MasterCommunityPost?
    @AccessibilityFocusState private var editorFocused: Bool

    var body: some View {
        ScrollViewReader { reader in
            Form {
                editor
                posts(reader)
                broadcast
            }
            .scrollContentBackground(.hidden)
            .background(Color.bgPrimary)
            .scrollDismissesKeyboard(.interactively)
            .disabled(model.working)
            .overlay {
                if model.working {
                    ProgressView(L10n.text("正在处理…")).padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: AppRadius.lg))
                }
            }
            .confirmationDialog(L10n.text("放弃尚未保存的修改？"), isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(L10n.text("放弃修改"), role: .destructive) { open(nextPost, reader: reader) }
                Button(L10n.text("继续编辑"), role: .cancel) { nextPost = nil }
            }
            .confirmationDialog(L10n.text("确认下架这篇内容？"), isPresented: Binding(
                get: { statusPost != nil }, set: { if !$0 { statusPost = nil } }
            ), titleVisibility: .visible, presenting: statusPost) { post in
                Button(L10n.text("下架"), role: .destructive) { Task { await model.changeStatus(post) } }
            } message: { post in Text(post.title) }
        }
        .workspaceTitle(L10n.text("内容与直播"))
        .modifier(MasterDraftGuard(changed: model.dirty, saving: model.working))
        .task { await model.reload() }
        .refreshable { await model.reload() }
        .onChange(of: cover) { _, item in
            if let item { cover = nil; Task { await model.uploadImages([item], cover: true) } }
        }
        .onChange(of: video) { _, item in
            if let item { video = nil; Task { await model.uploadVideo(item) } }
        }
        .onChange(of: photos) { _, items in
            if !items.isEmpty { photos = []; Task { await model.uploadImages(items) } }
        }
        .alert(L10n.text("内容与直播"), isPresented: Binding(
            get: { model.error != nil }, set: { if !$0 { model.error = nil } }
        )) { Button(L10n.text("好的")) { model.error = nil } } message: { Text(L10n.lookup(model.error ?? "")) }
        .sensoryFeedback(.success, trigger: model.notice) { _, value in value != nil }
    }

    private var editor: some View {
        Section {
            Picker(L10n.text("类型"), selection: $model.draft.type) {
                Text(L10n.text("短视频")).tag("video")
                Text(L10n.text("图文")).tag("article")
            }
            .pickerStyle(.segmented)
            .id("editor")
            .accessibilityFocused($editorFocused)
            TextField(L10n.text("标题"), text: $model.draft.title)
                .accessibilityIdentifier("studio.title")
            TextField(L10n.text("正文"), text: $model.draft.content, axis: .vertical)
                .lineLimit(2...8)
            Picker(L10n.text("信仰流派"), selection: $model.draft.beliefCode) {
                Text(L10n.text("不限定")).tag("")
                Text(L10n.text("汉传佛教")).tag("han_buddhism")
                Text(L10n.text("藏传佛教")).tag("tibetan_buddhism")
                Text(L10n.text("道教")).tag("daoism")
                Text(L10n.text("民间信仰")).tag("folk")
            }
            if model.draft.type == "video" { videoEditor }
            else { articleEditor }
            if model.draft.previewIDs.contains(where: { model.previews[$0] == nil }) {
                Button(L10n.text("重新加载素材预览")) { Task { await model.loadPreviews() } }
            }
            HStack {
                Button(L10n.text("保存草稿")) { Task { await model.save(submit: false) } }.buttonStyle(.bordered)
                Spacer()
                Button(L10n.text("提交审核")) { Task { await model.save(submit: true) } }.buttonStyle(.borderedProminent)
            }.controlSize(.large)
            if model.draft.editingID != nil || model.dirty {
                Button(L10n.text("取消编辑")) {
                    nextPost = nil
                    if model.dirty { confirmDiscard = true }
                    else { Task { await model.edit(nil) } }
                }
            }
            if let notice = model.notice {
                Label(L10n.lookup(notice), systemImage: "checkmark.circle").foregroundStyle(Color.brandDefault)
                    .accessibilityAddTraits(.isStaticText)
            }
        } header: {
            Text(L10n.lookup(model.draft.editingID == nil ? "发布内容" : "编辑内容"))
        }.listRowBackground(Color.bgSecondary)
    }

    @ViewBuilder private var articleEditor: some View {
        let count = model.draft.images.count
        PhotosPicker(selection: $photos, maxSelectionCount: max(1, 9 - count), selectionBehavior: .ordered, matching: .images) {
            Label(count == 0 ? L10n.text("选择图片（最多 9 张）") : L10n.text("添加图片 \(count)/9"), systemImage: "photo.stack")
                .frame(minHeight: 44)
        }.disabled(count == 9)
        if count > 0 {
            Text(L10n.text("第一张用作封面，每张不超过 8 MB")).font(AppTypography.caption).foregroundStyle(.secondary)
        }
        ForEach(model.draft.images, id: \.self) { id in
            let index = model.draft.images.firstIndex(of: id) ?? 0
            HStack {
                thumbnail(id)
                Text(index == 0 ? L10n.text("封面") : L10n.text("图片 \(index + 1)"))
                    .font(AppTypography.supporting)
                Spacer()
                Button {
                    AppMotion.perform { model.draft.moveEarlier(id) }
                    model.notice = index == 1 ? "已选择封面" : "已移到位置 \(index)"
                } label: {
                    Image(systemName: "arrow.up").frame(width: 44, height: 44)
                }
                .disabled(index == 0)
                .accessibilityLabel(L10n.text("前移图片 \(index + 1)"))
                .accessibilityIdentifier("studio.move.\(id)")
                Button(role: .destructive) {
                    AppMotion.perform { model.draft.images.removeAll { $0 == id } }
                    model.notice = nil
                } label: {
                    Image(systemName: "trash").frame(width: 44, height: 44)
                }.accessibilityLabel(L10n.text("移除图片 \(index + 1)"))
            }.buttonStyle(.borderless)
        }
    }

    @ViewBuilder private var videoEditor: some View {
        let coverTitle = model.draft.coverID == nil ? L10n.text("选择视频封面") : L10n.text("更换视频封面")
        let videoTitle = model.draft.videoID == nil ? L10n.text("上传视频（最多 32 MB）") : L10n.text("更换视频")
        PhotosPicker(selection: $cover, matching: .images) {
            Label(coverTitle, systemImage: "photo")
        }
        if let id = model.draft.coverID {
            HStack {
                thumbnail(id)
                Spacer()
                Button(L10n.text("移除封面"), role: .destructive) { model.draft.coverID = nil }
            }.buttonStyle(.borderless)
        }
        PhotosPicker(selection: $video, matching: .videos) {
            Label(videoTitle, systemImage: "video")
        }
        if let id = model.draft.videoID, let media = model.previews[id] {
            if let url = MasterMedia.url(media.playbackUrl, base: AppConfig.baseURL) {
                StudioVideo(url: url).id(id).frame(height: 220).accessibilityLabel(L10n.text("已上传视频预览"))
            } else {
                Text(L10n.lookup(media.errorMessage.isEmpty ? media.status : media.errorMessage))
            }
        }
    }

    private func thumbnail(_ id: Int64) -> some View {
        let media = model.previews[id]
        let raw = media?.playbackUrl.isEmpty == false ? media?.playbackUrl : media?.coverUrl
        return MasterPhotoGrid(images: [raw ?? ""]).frame(width: 84)
    }

    private func open(_ post: MasterCommunityPost?, reader: ScrollViewProxy) {
        nextPost = nil
        AppMotion.perform { reader.scrollTo("editor", anchor: .top) }
        Task {
            await model.edit(post)
            editorFocused = true
        }
    }

    private func posts(_ reader: ScrollViewProxy) -> some View {
        Section(L10n.text("我的内容")) {
            if model.loading { ProgressView(L10n.text("内容加载中…")) }
            else if let error = model.postsError { retry(error) }
            else if model.posts.isEmpty { Text(L10n.text("暂无内容")).foregroundStyle(.secondary) }
            else {
                ForEach(model.posts) { post in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(post.title).font(AppTypography.body.weight(.semibold))
                            Spacer()
                            Text(L10n.lookup(["draft":"草稿", "pending":"审核中", "approved":"已发布", "rejected":"已驳回", "off_shelf":"已下架"][post.status] ?? post.status))
                                .font(AppTypography.caption).foregroundStyle(post.status == "rejected" ? Color.stateError : Color.brandDefault)
                        }
                        Text(L10n.lookup(post.type == "article" ? "图文" : "短视频") + L10n.text(" · 点赞 \(post.likeCount) · 评论 \(post.commentCount)"))
                            .font(AppTypography.caption).foregroundStyle(.secondary)
                        if post.status == "rejected", let remark = post.auditRemark, !remark.isEmpty {
                            Text(L10n.text("驳回原因：\(remark)")).font(AppTypography.caption).foregroundStyle(Color.stateError)
                        }
                        HStack {
                            if ["draft", "rejected"].contains(post.status) {
                                Button {
                                    if model.dirty { nextPost = post; confirmDiscard = true }
                                    else { open(post, reader: reader) }
                                } label: { Label(L10n.text("编辑"), systemImage: "pencil") }
                                .accessibilityIdentifier("studio.edit.\(post.id)")
                                Button(L10n.text("提交")) { Task { await model.changeStatus(post) } }
                                    .disabled(model.draft.editingID == post.id && model.dirty)
                            } else if post.status == "approved" {
                                Button(L10n.text("下架"), role: .destructive) { statusPost = post }
                            }
                        }.buttonStyle(SecondaryActionButtonStyle())
                    }.padding(.vertical, 4)
                }
            }
        }.listRowBackground(Color.bgSecondary)
    }

    private var broadcast: some View {
        Section(L10n.text("直播")) {
            if let room = model.room {
                Text(L10n.text("房间 \(room.roomNo) · ") + L10n.lookup(["created":"待开播", "live":"直播中", "ended":"已结束"][room.status] ?? room.status))
            }
            if model.room?.status == "live" {
                Button(L10n.text("结束直播"), role: .destructive) { Task { await model.close() } }
            } else if let error = model.capabilityError { retry(error) }
            else if model.loading { ProgressView() }
            else if model.capabilities?.canStart == true {
                TextField(L10n.text("直播标题"), text: $liveTitle).disabled(model.room?.status == "created")
                TextField(L10n.text("OpenIM 群组 ID"), text: $groupID).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button {
                    Task { await model.start(title: liveTitle, group: groupID) }
                } label: {
                    Label(L10n.lookup(model.room?.status == "created" ? "继续开播" : "开始直播"), systemImage: "dot.radiowaves.left.and.right")
                }.disabled(liveTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || groupID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else {
                Label(L10n.text("直播能力未开放"), systemImage: "video.slash").foregroundStyle(.secondary)
                Text(L10n.text("仍可发布图文或视频内容。")).font(AppTypography.caption)
            }
        }.listRowBackground(Color.bgSecondary)
    }

    private func retry(_ message: String) -> some View {
        VStack(alignment: .leading) {
            Text(L10n.lookup(message)).foregroundStyle(Color.stateError)
            Button(L10n.text("重试")) { Task { await model.reload() } }
        }
    }
}

private struct StudioVideo: View {
    @State private var player: AVPlayer
    init(url: URL) { _player = State(initialValue: AVPlayer(url: url)) }
    var body: some View {
        VideoPlayer(player: player).onDisappear { player.pause() }
    }
}
