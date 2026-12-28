import AVKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct JourneyDetailView: View {
  let bookingId: String
  var focusReceipts = false
  @State private var mountedReceipts = false
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        JourneyRecordPanel(bookingId: bookingId, onReceiptsReady: {
          guard focusReceipts, !mountedReceipts else { return }
          mountedReceipts = true
          proxy.scrollTo("journey.receipts", anchor: .top)
        }).padding(16)
      }.scrollDismissesKeyboard(.interactively)
    }
      .background(Color.bgPrimary).workspaceTitle(L10n.lookup(JourneyHost.provider ? L10n.text("服务履约") : L10n.text("我的服务记录")))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          NavigationLink("订单详情") { JourneyHost.orderDetail(bookingId) }
        }
      }
  }
}
struct JourneyRecordPanel: View {
  let bookingId: String
  var bookingStatus: String? = nil
  var onReceiptsReady: (() -> Void)? = nil
  var onStatusChange: ((String) -> Void)? = nil
  @State private var progress: JourneyProgress?
  @State private var error: String?
  @State private var loadGeneration = 0
  @State private var busy = false
  @State private var advancingStatus: String?
  @State private var wish = ""
  @State private var wishExpanded = false
  @State private var wishID = UUID().uuidString
  @State private var reviewed = false
  @State private var reason = ""
  @State private var completed = false
  @State private var success: String?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      if let error {
        Text(L10n.lookup(error)).foregroundStyle(Color.red).font(.subheadline)
        Button(L10n.text("重新加载")) { Task { await load() } }
      }
      if let progress {
        statusCard(progress)
        if !JourneyHost.provider && bookingStatus == nil && ["completed", "reviewed"].contains(progress.status) {
          NavigationLink {
            JourneyHost.orderDetail(bookingId, requestReview: progress.status == "completed")
          } label: {
            Label(L10n.lookup(progress.status == "completed" ? "评价本次服务" : "查看我的评价"), systemImage: "star.bubble")
              .foregroundStyle(Color.textOnBrand)
              .frame(maxWidth: .infinity, minHeight: 44)
          }.buttonStyle(.borderedProminent).accessibilityIdentifier("journey.review")
        }
        wishCard(progress)
        timelineCard(progress)
        if JourneyHost.provider && progress.status == "in_progress" {
          JourneyComposer(bookingId: bookingId, finalReceipt: false) { await load() }
        }
        receiptsCard(progress).id("journey.receipts").onAppear { onReceiptsReady?() }
        if JourneyHost.provider && progress.status == "in_progress" {
          JourneyComposer(bookingId: bookingId, finalReceipt: true) { await load() }
        }
        if let success {
          Text(L10n.lookup(success)).font(.subheadline).foregroundStyle(Color.accentDefault)
            .accessibilityAddTraits(.updatesFrequently)
        }
      } else if error == nil {
        ProgressView(L10n.text("正在展开服务记录…")).frame(maxWidth: .infinity)
      }
    }.foregroundStyle(Color.textPrimary).tint(Color.brandDefault)
      .task(id: bookingId) {
        await load()
        if let status = progress?.status, let bookingStatus, status != bookingStatus { onStatusChange?(status) }
        while !Task.isCancelled {
          do { try await Task.sleep(for: .seconds(15)) } catch { break }
          if scenePhase == .active && !busy { await load() }
        }
      }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active && !busy { Task { await load() } }
      }
      .onChange(of: bookingStatus) { _, status in
        if let status, status != progress?.status { Task { await load() } }
      }
      .onChange(of: progress?.status) { previous, status in
        if previous != nil, let status, status != bookingStatus { onStatusChange?(status) }
      }
      .confirmationDialog(L10n.lookup(advancingStatus == "pending" ? "确认接下这份预约？" : "确认开始本次服务？"),
                          isPresented: Binding(get: { advancingStatus != nil }, set: { if !$0 { advancingStatus = nil } }),
                          titleVisibility: .visible, presenting: advancingStatus) { expected in
        Button(L10n.lookup(expected == "pending" ? "确认接单" : "开始执行")) {
          Task { await advance(expected) }
        }.accessibilityIdentifier("journey.advance.confirm")
        Button(L10n.text("返回"), role: .cancel) {}
      }
      .sheet(isPresented: $completed) {
        VStack(spacing: 18) {
          Image(systemName: "checkmark.seal").font(.system(size: 56, weight: .light))
            .foregroundStyle(Color.accentDefault)
          Text(L10n.text("这份心意，已有记录")).font(.title2).fontDesign(.serif)
          Text(L10n.text("你已确认本次服务回执，完整记录已归档。")).font(.subheadline).foregroundStyle(Color.textSecondary)
            .multilineTextAlignment(.center)
          Button(L10n.text("留存这份记录")) { completed = false }.buttonStyle(.borderedProminent).foregroundStyle(
            Color.textOnBrand)
        }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.bgPrimary)
          .tint(Color.brandDefault)
          .presentationDetents([.medium]).presentationDragIndicator(.visible)
      }
  }
  private func statusCard(_ progress: JourneyProgress) -> some View {
    JourneyCard {
      HStack {
        Text(L10n.lookup(JourneyText.status(progress.status))).font(.headline)
          .contentTransition(.opacity).accessibilityIdentifier("journey.status")
        Spacer()
        Image(systemName: "leaf.circle").font(.title).foregroundStyle(Color.accentDefault)
          .accessibilityHidden(true)
      }
      JourneySteps(status: progress.status)
      Text(L10n.lookup(statusHint(progress.status))).font(.subheadline).foregroundStyle(Color.textSecondary)
      if JourneyHost.provider && ["pending", "confirmed"].contains(progress.status) {
        Button(L10n.lookup(progress.status == "pending" ? L10n.text("确认接单") : L10n.text("开始执行"))) {
          advancingStatus = progress.status
        }.buttonStyle(.borderedProminent).foregroundStyle(Color.textOnBrand).disabled(busy)
          .accessibilityIdentifier(progress.status == "pending" ? "journey.confirm" : "journey.start")
      }
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: progress.status)
  }

  private func wishCard(_ progress: JourneyProgress) -> some View {
    JourneyCard {
      Label(L10n.lookup(JourneyHost.provider ? L10n.text("信众的心愿") : L10n.text("我的心愿")), systemImage: "leaf").font(.headline)
      if let latest = progress.records.last(where: { $0.kind == "wish" }) {
        Text(latest.content).font(.title3).fontDesign(.serif).lineSpacing(6)
        Text(L10n.lookup(latest.createdAt)).font(.caption).foregroundStyle(Color.textSecondary)
        if progress.records.filter({ $0.kind == "wish" }).count > 1 {
          DisclosureGroup(L10n.text("之前的心愿")) {
            ForEach(progress.records.filter { $0.kind == "wish" && $0.id != latest.id }) {
              row in
              Text(row.content).font(.subheadline)
              Text(L10n.lookup(row.createdAt)).font(.caption2)
            }
          }
        }
      } else {
        Text(L10n.text("本次服务尚未留下心愿。")).font(.subheadline).foregroundStyle(Color.textSecondary)
      }
      if !JourneyHost.provider && ["pending", "confirmed"].contains(progress.status) {
        DisclosureGroup(L10n.lookup(progress.records.contains { $0.kind == "wish" } ? "补充或修改心愿" : "留一句心愿（选填）"), isExpanded: $wishExpanded) {
          TextField(L10n.text("写下心意或希望执行方留意的事项"), text: $wish, axis: .vertical).lineLimit(3...6)
            .textFieldStyle(.roundedBorder).accessibilityIdentifier("journey.wish")
            .onChange(of: wish) { _, value in
              if value.unicodeScalars.count > 300 { wish = String(value.unicodeScalars.prefix(300)) }
              wishID = UUID().uuidString
            }
          Text(L10n.text("\(wish.unicodeScalars.count)/300 · 填写与否不影响服务")).font(.caption)
          Button(L10n.text("记下心愿")) { Task { await publishWish() } }.disabled(
            busy || wish.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count < 2)
            .accessibilityIdentifier("journey.wish.submit")
        }
      }
    }
  }

  private func timelineCard(_ progress: JourneyProgress) -> some View {
    JourneyCard {
      Label(L10n.text("一路的进展"), systemImage: "list.bullet.clipboard").font(.headline)
      ForEach(timeline(progress)) { row in
        HStack(alignment: .top, spacing: 12) {
          Image(systemName: "circle.fill").font(.system(size: 7)).foregroundStyle(
            Color.accentDefault
          ).padding(.top, 6)
          VStack(alignment: .leading, spacing: 7) {
            HStack {
              Text(L10n.lookup(row.title)).font(.subheadline.bold())
              Spacer()
              Text(L10n.lookup(JourneyText.actor(row.actor))).font(.caption2)
            }
            Text(L10n.lookup(row.date)).font(.caption2).foregroundStyle(Color.textSecondary)
            if !row.content.isEmpty { Text(row.content).font(.subheadline) }
            ForEach(row.files) { file in JourneyMediaView(bookingId: bookingId, file: file) }
          }
        }.padding(.vertical, 6)
      }
      if timeline(progress).isEmpty {
        Text(L10n.text("真实执行记录将在这里显示。")).font(.subheadline).foregroundStyle(Color.textSecondary)
      }
    }
  }

  private func receiptsCard(_ progress: JourneyProgress) -> some View {
    JourneyCard {
      Label(L10n.text("服务回执 · \(progress.receipts.count) 份留存"), systemImage: "doc.text.image").font(
        .headline)
      if progress.receipts.isEmpty {
        Text(
          L10n.lookup(["completed", "reviewed"].contains(progress.status) ? L10n.text("此历史订单未留存回执。") : L10n.text("执行方尚未提交最终回执。"))
        ).font(.subheadline).foregroundStyle(Color.textSecondary)
      }
      ForEach(Array(progress.receipts.enumerated()), id: \.element.id) { index, receipt in
        VStack(alignment: .leading, spacing: 12) {
          Text(L10n.text("回执 \(index + 1)")).font(.headline)
          Text("\(receipt.createdAt) · \(JourneyText.actor(receipt.operatorType))").font(
            .caption
          ).foregroundStyle(Color.textSecondary)
          Text(L10n.lookup(receipt.summary)).font(.subheadline)
          ForEach(receipt.files) { file in JourneyMediaView(bookingId: bookingId, file: file) }
          DisclosureGroup(L10n.text("回执校验信息")) {
            Text(L10n.lookup(receipt.digest)).font(.caption2).textSelection(.enabled)
            Text(L10n.text("SHA-256 用于文件完整性校验，非区块链存证，不代表平台已核实服务现场。")).font(.caption2).foregroundStyle(
              Color.textSecondary)
          }
          Divider()
        }
      }
      if !JourneyHost.provider && progress.status == "pending_receipt" {
        Toggle(L10n.text("我已查看回执，确认本次服务已完成。"), isOn: $reviewed).font(.subheadline).accessibilityIdentifier(
          "journey.reviewed")
        Button(L10n.text("回执已核对，确认完成")) { Task { await accept() } }.buttonStyle(.borderedProminent)
          .foregroundStyle(Color.textOnBrand)
          .disabled(busy || !reviewed).accessibilityIdentifier("journey.accept")
        DisclosureGroup(L10n.text("需要补充回执")) {
          TextField(L10n.text("请描述需要补充的内容（至少 5 字）"), text: $reason, axis: .vertical).lineLimit(2...5)
            .textFieldStyle(.roundedBorder).accessibilityIdentifier("journey.revision.reason")
            .onChange(of: reason) { _, v in
              if v.unicodeScalars.count > 200 { reason = String(v.unicodeScalars.prefix(200)) }
            }
          Button(L10n.text("要求补充回执")) {
            Task { await action("request-revision", body: ["remark": reason]) }
          }.disabled(busy || reason.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count < 5)
            .accessibilityIdentifier("journey.revision.submit")
        }
      }
    }
  }
  private struct TimelineRow: Identifiable {
    let id: String
    let title: String
    let order: Int
    let date: String
    let actor: String
    let content: String
    let files: [JourneyMedia]
  }
  private func timeline(_ p: JourneyProgress) -> [TimelineRow] {
    ((p.logs ?? []).map {
      TimelineRow(
        id: "log\($0.id)", title: JourneyText.status($0.toStatus),
        order: ([
          "confirmed": 10, "in_progress": 20, "pending_receipt": 40, "completed": 50,
          "reviewed": 60, "cancelled": 70,
        ][$0.toStatus] ?? 0), date: $0.createTime,
        actor: $0.operatorType,
        content: $0.toStatus == "pending_receipt" ? "执行方提交了服务说明与影像，等待核对。" : $0.remark, files: [])
    }
      + p.records.filter { $0.kind == "update" }.map {
        TimelineRow(
          id: $0.id, title: L10n.text("执行记录"), order: 30, date: $0.createdAt, actor: $0.operatorType,
          content: $0.content,
          files: $0.files)
      }).sorted { a, b in
        if a.date != b.date { return a.date < b.date }
        if a.order != b.order { return a.order < b.order }
        return a.id.localizedStandardCompare(b.id) == .orderedAscending
      }
  }
  private func statusHint(_ status: String) -> String {
    switch status {
    case "pending_payment": return "付款后，预约将送达执行方。"
    case "pending": return "预约已送达，等待执行方接单。"
    case "confirmed": return "已接单，等待按预约安排开始服务。"
    case "in_progress": return "服务正在执行，新的阶段记录会同步在这里。"
    case "pending_receipt": return JourneyHost.provider ? "回执已提交，等待信众查看并确认。" : "请查看执行说明与影像，再确认完成。"
    case "cancelled": return "预约已取消，已有记录保留。"
    case "completed", "reviewed": return "服务记录与回执已留存，可随时回看。"
    default: return "状态更新中"
    }
  }
  @MainActor private func load() async {
    loadGeneration += 1
    let generation = loadGeneration
    do {
      let result = try await JourneyAPI.progress(bookingId)
      try Task.checkCancellation()
      guard generation == loadGeneration else { return }
      if result.receipts.count != progress?.receipts.count { reviewed = false }
      progress = result
      error = nil
    } catch {
      if generation == loadGeneration && !Task.isCancelled { self.error = error.localizedDescription }
    }
  }
  @MainActor private func action(_ name: String, body: [String: Any] = [:]) async {
    guard !busy else { return }
    busy = true
    defer { busy = false }
    error = nil
    do {
      try await JourneyAPI.action(bookingId, name, body: body)
      reason = ""
      reviewed = false
      await load()
    } catch { self.error = error.localizedDescription }
  }
  @MainActor private func publishWish() async {
    guard !busy else { return }
    busy = true
    defer { busy = false }
    error = nil
    do {
      try await JourneyAPI.action(
        bookingId, "progress/wish", body: ["id": wishID, "content": wish, "fileIds": []])
      wish = ""
      wishExpanded = false
      wishID = UUID().uuidString
      success = "心愿已记下，执行方可以查看。"
      await load()
    } catch { self.error = error.localizedDescription }
  }
  @MainActor private func accept() async {
    guard !busy, reviewed, progress?.status == "pending_receipt" else { return }
    busy = true
    defer { busy = false }
    error = nil
    do {
      try await JourneyAPI.action(bookingId, "accept-receipt")
      await load()
      withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { completed = true }
      if !reduceMotion { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    } catch { self.error = error.localizedDescription }
  }
  @MainActor private func advance(_ status: String) async {
    guard !busy, progress?.status == status else { return }
    busy = true
    defer { busy = false }
    error = nil
    do {
      try await JourneyAPI.advance(bookingId, status: status)
      await load()
    } catch { self.error = error.localizedDescription }
  }
}

struct JourneyComposer: View {
  let bookingId: String
  let finalReceipt: Bool
  let onSaved: () async -> Void
  @State private var content = ""
  @State private var files: [JourneyMedia] = []
  @State private var requestID = UUID().uuidString
  @State private var busy = false
  @State private var error: String?
  @State private var success: String?
  @State private var importing = false
  @State private var selectedPhotos: [PhotosPickerItem] = []
  @FocusState private var writing: Bool
  var body: some View {
    JourneyCard {
      Text(L10n.lookup(finalReceipt ? L10n.text("提交最终回执") : L10n.text("发布阶段记录"))).font(.headline)
      Text(L10n.lookup(finalReceipt ? L10n.text("附上执行说明和现场影像，提交后等待信众确认。") : L10n.text("记录实际执行的步骤，最终回执另行提交。"))).font(.caption)
        .foregroundStyle(Color.textSecondary)
      TextField(L10n.text("执行内容、时间与情况"), text: $content, axis: .vertical).lineLimit(3...8).textFieldStyle(
        .roundedBorder
      ).accessibilityIdentifier(finalReceipt ? "journey.receipt.text" : "journey.progress.text")
        .focused($writing)
        .toolbar {
          if writing {
            ToolbarItemGroup(placement: .keyboard) {
              Spacer()
              Button(L10n.text("完成")) { writing = false }
            }
          }
        }
        .onChange(of: content) { _, v in
          if v.unicodeScalars.count > 2000 { content = String(v.unicodeScalars.prefix(2000)) }
          requestID = UUID().uuidString
        }
      HStack {
        PhotosPicker(
          selection: $selectedPhotos, maxSelectionCount: max(1, 8 - files.count),
          selectionBehavior: .ordered, matching: .any(of: [.images, .videos]),
          preferredItemEncoding: .compatible
        ) {
          Label(L10n.text("照片／视频"), systemImage: "photo")
        }.disabled(busy || files.count >= 8)
          .accessibilityIdentifier(finalReceipt ? "journey.receipt.photo" : "journey.progress.photo")
        Button(L10n.text("选取文件")) { importing = true }.disabled(busy || files.count >= 8)
          .accessibilityIdentifier(finalReceipt ? "journey.receipt.file" : "journey.progress.file")
      }.font(.subheadline).frame(minHeight: 44)
      Text(L10n.text("JPG、PNG、WebP、MP4、WebM · 最多 8 个，每个 20 MB")).font(.caption2).foregroundStyle(
        Color.textSecondary)
      ForEach(files) { file in
        HStack {
          Text(L10n.lookup(file.name)).font(.caption)
          Spacer()
          Button(L10n.text("移除")) {
            files.removeAll { $0.id == file.id }
            requestID = UUID().uuidString
          }.disabled(busy)
        }
      }
      if busy { ProgressView(L10n.text("正在保存…")) }
      if let error { Text(L10n.lookup(error)).font(.caption).foregroundStyle(Color.red) }
      if let success { Text(L10n.lookup(success)).font(.caption).foregroundStyle(Color.accentDefault) }
      Button(L10n.lookup(finalReceipt ? L10n.text("提交回执，等待信众确认") : L10n.text("发布真实进展"))) { Task { await submit() } }.buttonStyle(
        .borderedProminent
      ).foregroundStyle(Color.textOnBrand)
        .disabled(
          busy
            || content.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count
              < (finalReceipt ? 5 : 2)
            || (finalReceipt && files.isEmpty))
        .accessibilityIdentifier(finalReceipt ? "journey.receipt.submit" : "journey.progress.submit")
    }.fileImporter(isPresented: $importing, allowedContentTypes: [.image, .movie]) { result in
      Task {
        busy = true
        defer { busy = false }
        do {
          let url = try result.get()
          let scoped = url.startAccessingSecurityScopedResource()
          defer { if scoped { url.stopAccessingSecurityScopedResource() } }
          let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
          guard size <= 20 * 1024 * 1024 else { throw JourneyFailure(message: L10n.text("每个文件最多 20 MB")) }
          let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? ""
          try await upload(try Data(contentsOf: url), name: url.lastPathComponent, mime: mime)
        } catch { self.error = error.localizedDescription }
      }
    }.onChange(of: selectedPhotos) { _, items in
      guard !items.isEmpty else { return }
      Task {
        writing = false
        busy = true
        defer {
          busy = false
          selectedPhotos = []
        }
        do {
          for item in items {
            guard let data = try await item.loadTransferable(type: Data.self) else {
              throw JourneyFailure(message: L10n.text("未能读取所选文件"))
            }
            let type = item.supportedContentTypes.first
            let number = files.count + 1
            try await upload(data, name: "现场记录\(number).\(type?.preferredFilenameExtension ?? "bin")",
                             mime: type?.preferredMIMEType ?? "")
          }
        } catch { self.error = error.localizedDescription }
      }
    }
  }
  @MainActor private func upload(_ data: Data, name: String, mime: String) async throws {
    guard files.count < 8 else { return }
    error = nil
    guard data.count <= 20 * 1024 * 1024 else { throw JourneyFailure(message: L10n.text("每个文件最多 20 MB")) }
    let uploadData: Data
    let uploadName: String
    let uploadMime: String
    if mime.hasPrefix("image/"), !["image/jpeg", "image/png", "image/webp"].contains(mime),
      let image = UIImage(data: data), let jpg = image.jpegData(compressionQuality: 0.9)
    {
      uploadData = jpg
      uploadName = "现场记录\(files.count + 1).jpg"
      uploadMime = "image/jpeg"
    } else {
      uploadData = data
      uploadName = name
      uploadMime = mime
    }
    files.append(
      try await JourneyAPI.upload(bookingId, data: uploadData, name: uploadName, mime: uploadMime)
    )
    requestID = UUID().uuidString
  }
  @MainActor private func submit() async {
    guard !busy else { return }
    writing = false
    busy = true
    error = nil
    success = nil
    defer { busy = false }
    do {
      let body: [String: Any] =
        finalReceipt
        ? ["summary": content, "fileIds": files.map(\.id)]
        : ["id": requestID, "content": content, "fileIds": files.map(\.id)]
      try await JourneyAPI.action(
        bookingId, finalReceipt ? "receipts" : "progress/update", body: body)
      content = ""
      files = []
      requestID = UUID().uuidString
      success = finalReceipt ? "回执已提交，等待信众确认。" : "阶段记录已发布。"
      await onSaved()
    } catch { self.error = error.localizedDescription }
  }
}

struct JourneyMediaView: View {
  let bookingId: String
  let file: JourneyMedia
  @State private var image: UIImage?
  @State private var player: AVPlayer?
  @State private var temporaryURL: URL?
  @State private var error: String?
  @State private var loading = false
  @State private var task: Task<Void, Never>?
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let image {
        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 320).clipShape(
          RoundedRectangle(cornerRadius: 12)
        ).accessibilityLabel(L10n.lookup(file.name))
      } else if let player {
        VideoPlayer(player: player).frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 12))
      } else {
        Button {
          task = Task { await load() }
        } label: {
          Label(
            L10n.lookup(loading ? L10n.text("正在读取…") : L10n.text("查看\(file.contentType.hasPrefix("video/") ? L10n.text("视频") : L10n.text("图片")) · \(file.name)")),
            systemImage: file.contentType.hasPrefix("video/") ? "play.rectangle" : "photo")
        }.font(.subheadline).disabled(loading)
          .accessibilityIdentifier("journey.media.\(file.id)")
      }
      if let error { Text(L10n.lookup(error)).font(.caption).foregroundStyle(Color.red) }
    }.onDisappear {
      task?.cancel()
      player?.pause()
      player = nil
      image = nil
      if let temporaryURL { try? FileManager.default.removeItem(at: temporaryURL) }
      temporaryURL = nil
    }
  }
  @MainActor private func load() async {
    loading = true
    error = nil
    defer { loading = false }
    do {
      let data = try await JourneyAPI.media(bookingId, file: file)
      try Task.checkCancellation()
      if file.contentType.hasPrefix("video/") {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
          .appendingPathExtension(file.contentType == "video/webm" ? "webm" : "mp4")
        try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        temporaryURL = url
        player = AVPlayer(url: url)
      } else {
        guard let decoded = UIImage(data: data) else { throw JourneyFailure(message: L10n.text("无法显示此图片")) }
        image = decoded
      }
    } catch is CancellationError {} catch { self.error = error.localizedDescription }
  }
}
