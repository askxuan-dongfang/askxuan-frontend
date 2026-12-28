import SwiftUI
import UniformTypeIdentifiers
import AVKit
#if os(iOS)
import PhotosUI
import ImageIO
#endif

struct TempleExceptionRow: View {
    @ObservedObject var session: AdminSession
    let row: AdminRecord
    let changed: () -> Void
    @State private var open = false

    var body: some View {
        let booking = row.firstText("sourceKind") == "booking"
        let source = row.firstText("sourceId")
        let path = (booking ? "/bookings/" : "/blessing-tasks/") + source
        let reasons = ["refund_pending":"退款处理中","receipt_revision":"回执待补充","overdue":"服务逾期",
                       "schedule_conflict":"排班与已有预约冲突","blessing_rejected":"法师退回加持任务","blessing_unassigned":"加持任务待分配"]
        VStack(alignment: .leading, spacing: 9) {
            Text(row.firstText("title")).font(.headline)
            let reason = row.firstText("reason")
            Label(L10n.lookup(reasons[reason] ?? reason), systemImage: "exclamationmark.circle").foregroundStyle(.orange)
            let action = row.firstText("followup")
            Text(source + " · " + L10n.lookup(["unhandled":"待跟进","following":"跟进中","escalated":"已提请平台协助"][action] ?? action))
            Text(row.firstText("updatedAt")).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            HStack {
                if session.canOpen(path) {
                    NavigationLink(L10n.lookup(booking ? "处理原订单" : "查看加持任务"), value: path)
                        .buttonStyle(.borderless)
                }
                Spacer()
                Button(L10n.text("跟进记录")) { open = true }.managementTab(selected: false)
            }
        }.padding(.vertical, 6)
        .sheet(isPresented: $open) { TempleNotes(session: session, id: row.identifier, changed: changed) }
    }
}

struct TempleNotes: View {
    @ObservedObject var session: AdminSession
    let id: String
    let changed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [AdminRecord] = []
    @State private var action = "following"
    @State private var note = ""
    @State private var requestID = UUID()
    @State private var error = ""
    @State private var notice = ""
    @State private var busy = false
    private var endpoint: String { TempleList.exceptions.endpoint + "/" + TempleContract.segment(id) }
    private var content: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var writable: Bool { session.roles.contains("temple_admin") && session.can("temple.exceptions.write") }

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent(L10n.text("原单编号"), value: String(id.split(separator: ":").last ?? "")).textSelection(.enabled)
                TempleFeedback(loading: busy, notice: notice, error: error) { Task { await load() } }
                if writable {
                    Section {
                        Picker(L10n.text("处理进展"), selection: $action) {
                            Text(L10n.text("跟进中")).tag("following")
                            Text(L10n.text("提请平台协助")).tag("escalated")
                        }.pickerStyle(.segmented)
                        TextField(L10n.text("跟进说明"), text: $note, axis: .vertical).lineLimit(3...7)
                        Text("\(content.unicodeScalars.count) / 1000").foregroundStyle(.secondary).font(.caption)
                        Button(L10n.text("保存跟进")) { Task { await save() } }
                            .managementTab(selected: true).disabled(content.isEmpty || content.unicodeScalars.count > 1000)
                    }
                }
                Section(L10n.text("历史跟进")) {
                    if rows.isEmpty && !busy && error.isEmpty { Text(L10n.text("尚无跟进记录")).foregroundStyle(.secondary) }
                    ForEach(rows, id: \.identifier) { row in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.lookup(row.firstText("action") == "escalated" ? "已提请平台协助" : "跟进中")).font(.headline)
                            Text(row.firstText("content")).textSelection(.enabled)
                            Text(row.firstText("createdAt") + " · #" + row.firstText("operatorId")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }.formStyle(.grouped).disabled(busy).navigationTitle(L10n.text("跟进记录"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(L10n.text("完成")) { dismiss() }.disabled(busy) }
            }
            .task { await load() }
            .onChange(of: [action, note]) { _, _ in requestID = UUID() }
        }.managementSheet().interactiveDismissDisabled(busy)
    }

    private func load() async {
        busy = true
        defer { busy = false }
        do {
            let response = try await session.object("GET", endpoint)
            rows = try TempleContract.list(response)
            error = ""
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func save() async {
        guard !busy, writable else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await session.request("POST", endpoint + "/notes", body: [
                "requestId": requestID.uuidString.lowercased(), "action": action, "content": content
            ])
            note = ""
            notice = "跟进记录已保存"
            changed()
            await load()
        } catch { self.error = error.localizedDescription; notice = "" }
    }
}

struct TempleReview: View {
    @ObservedObject var session: AdminSession
    let row: AdminRecord
    var booking: String = ""
    let changed: () -> Void
    @State private var replying = false
    @State private var reply = ""
    @State private var saved = ""
    @State private var sending = false
    @State private var error = ""
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var existing: String { saved.isEmpty ? row.firstText("masterReply") : saved }
    private var trimmed: String { reply.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if booking.isEmpty {
                Text([row.firstText("serviceName"), row.firstText("masterName")].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.headline)
            }
            HStack {
                Label(L10n.text("\(row.firstText("rating")) 星"), systemImage: "star.fill").foregroundStyle(.orange)
                Text(row.firstText("createTime")).font(.caption).foregroundStyle(.secondary)
                if row.firstText("status") == "hidden" { Text(L10n.text("已隐藏")).font(.caption) }
            }
            Text(row.firstText("content")).textSelection(.enabled)
            let links = TempleContract.pictures(row["images"])
            if !links.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96))]) {
                    ForEach(links.indices, id: \.self) { index in
                        if let url = CommerceImageInput.image(links[index], origin: session.origin) {
                            TemplePicture(url: url, title: "评价图片", height: 95)
                        }
                    }
                }
            }
            if !existing.isEmpty {
                Label(existing, systemImage: "arrowshape.turn.up.left").foregroundStyle(Color("Jade"))
            } else if session.can("temple.reviews.write") {
                if replying {
                    TextField(L10n.text("请输入回复内容"), text: $reply, axis: .vertical)
                        .textFieldStyle(.roundedBorder).lineLimit(2...6).disabled(sending)
                    HStack {
                        Text("\(trimmed.unicodeScalars.count) / 500").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(L10n.text("取消")) { replying = false }.buttonStyle(.borderless).disabled(sending)
                        Button(L10n.text("发送回复")) { Task { await send() } }.managementTab(selected: true)
                            .disabled(sending || !(1...500).contains(trimmed.unicodeScalars.count))
                    }
                    TempleFeedback(loading: sending, error: error)
                } else {
                    Button(L10n.text("回复评价")) { replying = true }.managementTab(selected: false)
                }
            }
            let path = "/bookings/" + row.firstText("targetId")
            if booking.isEmpty && session.canOpen(path) {
                NavigationLink(L10n.text("查看订单与回执"), value: path).buttonStyle(.borderless)
            }
        }.padding(.vertical, 7)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: replying)
    }

    private func send() async {
        guard !sending, existing.isEmpty, session.can("temple.reviews.write") else { return }
        sending = true
        defer { sending = false }
        do {
            if booking.isEmpty {
                let path = TempleList.reviews.endpoint + "/" + TempleContract.segment(row.identifier) + "/reply"
                _ = try await session.request("POST", path, body: ["replierType":"temple_admin","replierId":session.userID,"content":trimmed])
            } else {
                let path = TempleList.bookings.endpoint + "/" + TempleContract.segment(booking) + "/review/reply"
                _ = try await session.request("PUT", path, body: ["masterReply":trimmed])
            }
            saved = trimmed
            replying = false
            changed()
        } catch { self.error = error.localizedDescription }
    }
}

extension AdminSession {
    func templeMasters() async throws -> [AdminRecord] {
        var page = 1
        var rows: [AdminRecord] = []
        while true {
            try Task.checkCancellation()
            let query = ["templeId":templeID, "page":String(page), "size":"100"]
            let response = try await object("GET", TempleList.masters.endpoint, query: query)
            let records = try TempleContract.list(response)
            rows.append(contentsOf: records)
            guard !records.isEmpty, rows.count < (response["total"] as? Int ?? rows.count) else { break }
            page += 1
        }
        return rows
    }
}

struct TempleBlessing: View {
    @ObservedObject var session: AdminSession
    let id: String
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var task: AdminRecord = [:]
    @State private var masters: [AdminRecord] = []
    @State private var selected = ""
    @State private var search = ""
    @State private var busy = false
    @State private var error = ""
    @State private var notice = ""
    @State private var confirm = false
    private var endpoint: String { TempleList.blessings.endpoint + "/" + TempleContract.segment(id) }
    private var assignable: Bool {
        session.can("temple.blessings.write") && ["dispatched","rejected"].contains(task.firstText("status"))
    }
    private var filtered: [AdminRecord] {
        masters.filter { search.isEmpty || $0.identifier == selected || ($0.recordTitle + $0.identifier).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        Form {
            TempleFeedback(loading: busy, notice: notice, error: error) { navigation.revision += 1 }
            if !task.isEmpty {
                Section { RecordFields(data: task, excluding: ["certificateUrls"]) }
                if assignable {
                    Section(L10n.text("分配执行法师")) {
                        TextField(L10n.text("查找法师或编号"), text: $search)
                        Picker(L10n.text("执行法师"), selection: $selected) {
                            Text(L10n.text("请选择")).tag("")
                            ForEach(filtered, id: \.identifier) { master in
                                Text(master.recordTitle + " · " + master.identifier).tag(master.identifier)
                            }
                        }
                        Button(L10n.text("确认分配")) { confirm = true }.managementTab(selected: true)
                            .disabled(!masters.contains { $0.identifier == selected })
                    }
                }
                Section(L10n.text("加持凭证")) {
                    let links = TempleContract.pictures(task["certificateUrls"])
                    if links.isEmpty { Text(L10n.text("法师完成加持后上传凭证")).foregroundStyle(.secondary) }
                    ForEach(links.indices, id: \.self) { index in
                        if let url = CommerceImageInput.image(links[index], origin: session.origin) {
                            TemplePicture(url: url, title: "加持凭证", height: 210)
                        }
                    }
                }
            }
        }.formStyle(.grouped).scrollContentBackground(.hidden).disabled(busy)
        .task(id: navigation.revision) { await load() }
        .confirmationDialog(L10n.text("确认分配加持任务？"), isPresented: $confirm, titleVisibility: .visible) {
            Button(L10n.text("确认分配")) { Task { await assign() } }
        } message: { Text(masters.first(where: { $0.identifier == selected })?.recordTitle ?? "") }
    }

    private func load() async {
        busy = true
        defer { if !Task.isCancelled { busy = false } }
        do {
            task = try await session.object("GET", endpoint)
            masters = assignable ? try await session.templeMasters() : []
            selected = masters.first(where: { $0.identifier == task.firstText("masterCode") })?.identifier ?? ""
            error = ""
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func assign() async {
        guard !busy, assignable, masters.contains(where: { $0.identifier == selected }) else { return }
        busy = true
        defer { busy = false }
        do {
            task = try await session.object("PUT", endpoint + "/assign", body: ["masterCode":selected])
            notice = "加持任务已分配"
            error = ""
            navigation.revision += 1
        } catch { self.error = error.localizedDescription }
    }
}

struct TempleBooking: View {
    @ObservedObject var session: AdminSession
    let id: String
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var booking: AdminRecord = [:]
    @State private var records: [AdminRecord] = []
    @State private var receipts: [AdminRecord] = []
    @State private var logs: [AdminRecord] = []
    @State private var review: AdminRecord?
    @State private var busy = false
    @State private var error = ""
    @State private var notice = ""
    @State private var action: Operation?
    @State private var stage = TempleProgressDraft()
    @State private var final = TempleProgressDraft()
    @State private var stageSelected = true
    @State private var preview: Preview?
    @State private var downloading = ""
    private var key: String { TempleContract.segment(id) }
    private var endpoint: String { TempleList.bookings.endpoint + "/" + key }
    private var status: String { booking.firstText("status") }
    private var canFulfill: Bool {
        session.roles.contains("temple_admin") && session.can("temple.bookings.write") &&
            booking.firstText("templeId") == session.templeID
    }
    private struct Preview: Identifiable {
        let id = UUID()
        let name: String
        let data: Data
        let type: String
    }

    var body: some View {
        Form {
            TempleFeedback(loading: busy, notice: notice, error: error) { navigation.revision += 1 }
            if !booking.isEmpty {
                summary
                if status == "in_progress" && canFulfill {
                    Section(L10n.text("记录履约")) {
                        Picker(L10n.text("记录类型"), selection: $stageSelected) {
                            Text(L10n.text("阶段进展")).tag(true)
                            Text(L10n.text("最终回执")).tag(false)
                        }.pickerStyle(.segmented).labelsHidden()
                        TempleComposer(session: session, booking: key, receipt: !stageSelected,
                                       draft: stageSelected ? $stage : $final) { receipt in
                            notice = receipt ? "回执已提交，等待信众确认" : "阶段记录已发布，信众可以查看"
                            navigation.revision += 1
                        }.id(stageSelected)
                    }
                }
                if !records.isEmpty {
                    Section(L10n.text("服务进展")) {
                        ForEach(records, id: \.identifier) { entry in
                            event(entry, title: entry.firstText("kind") == "wish" ? "信众心愿" : "执行记录")
                        }
                    }
                }
                Section(L10n.text("履约回执")) {
                    if receipts.isEmpty && error.isEmpty && !busy {
                        Text(L10n.lookup(["completed","reviewed"].contains(status) ? "此历史订单未留存履约回执。" : "尚未提交回执。"))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(receipts, id: \.identifier) { receipt in event(receipt, title: "回执") }
                }
                if let review, status == "reviewed" {
                    Section(L10n.text("预约评价")) {
                        TempleReview(session: session, row: review, booking: id) { navigation.revision += 1 }
                    }
                }
                if !logs.isEmpty { timeline }
                Section(L10n.text("订单详情")) {
                    RecordFields(data: booking, excluding: ["priceSnapshot","requestId","status","id","serviceName",
                                                            "bookingDate","timeSlot","totalFee","meritMoney","serviceFee","paymentStatus","paymentChannel","masterName","meritMoneyTier","slotCode"])
                }
            }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden).disabled(busy)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: status)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: stageSelected)
        .task(id: navigation.revision) { await load() }
        .refreshable { await load() }
        .sheet(item: $action) { change in
            OperationsEditor(session: session, action: change) { _ in
                notice = "订单状态已更新"
                navigation.revision += 1
            }
        }
        .sheet(item: $preview) { item in TempleAttachment(name: item.name, data: item.data, type: item.type) }
    }

    private var summary: some View {
        Section {
            TempleOrderRow(row: booking)
            LabeledContent(L10n.text("寺院服务费与随喜"), value: AdminDisplay.value(booking["meritMoney"], "amount"))
            LabeledContent(L10n.text("法师执行费"), value: AdminDisplay.value(booking["serviceFee"], "serviceFee"))
            LabeledContent(L10n.text("预约合同总额"), value: AdminDisplay.value(booking["totalFee"], "totalFee"))
            if !booking.firstText("meritMoneyTier").isEmpty {
                LabeledContent(L10n.text("随喜档位"),value:booking.firstText("meritMoneyTier"))
            }
            LabeledContent(L10n.text("支付状态"), value: AdminDisplay.value(booking["paymentStatus"], "paymentStatus"))
            if booking.firstText("masterId").isEmpty {
                LabeledContent(L10n.text("执行法师"), value: L10n.text("全院执行"))
                if ["success", "refunding", "refunded"].contains(booking.firstText("paymentStatus")) {
                    NavigationLink { BookingConversation(session: session, booking: key) } label: {
                        Label(L10n.text("预约沟通"), systemImage: "bubble.left.and.bubble.right")
                    }
                }
            } else {
                LabeledContent(L10n.text("执行法师"), value: booking.firstText("masterName","masterId"))
            }
            if canFulfill {
                if status == "pending" {
                    Button(L10n.text("确认预约")) {
                        action = Operation("确认预约", "PUT", endpoint + "/confirm", [.init("remark", .memo, optional: true)],
                                           initial: booking, message: "确认后进入履约流程，信众端会同步更新。")
                    }.managementTab(selected: true)
                }
                if status == "confirmed" {
                    Button(L10n.text("开始执行")) {
                        action = Operation("开始执行", "PUT", endpoint + "/start",
                                           fixed: ["remark":"寺院开始执行服务"], initial: booking)
                    }.managementTab(selected: true)
                }
                if ["pending_payment","pending","confirmed","in_progress"].contains(status) {
                    Button(L10n.text("取消预约"), role: .destructive) {
                        action = Operation("取消预约", "PUT", endpoint + "/cancel", [.init("remark", .memo, "取消原因")],
                                           initial: booking, destructive: true, message: "将停止履约，信众可见取消原因。")
                    }.buttonStyle(.bordered).tint(.red)
                }
            }
        }
    }

    private var timeline: some View {
        Section(L10n.text("状态流转")) {
            ForEach(logs.indices, id: \.self) { index in
                let row = logs[index]
                VStack(alignment: .leading, spacing: 5) {
                    let previous = AdminDisplay.value(row["fromStatus"], "status")
                    let current = AdminDisplay.value(row["toStatus"], "status")
                    Label(previous.isEmpty ? current : previous + " → " + current, systemImage: "clock")
                        .foregroundStyle(Color("Jade"))
                    let role = row.firstText("operatorType")
                    let actor = L10n.lookup(["temple_admin":"寺院管理员","user":"信众","master":"法师","system":"系统"][role] ?? role)
                    Text(row.firstText("createTime","createdAt") + " · " + actor + " #" + row.firstText("operatorId"))
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    if !row.firstText("remark").isEmpty { Text(row.firstText("remark")) }
                }.padding(.vertical, 6)
            }
        }
    }

    private func event(_ row: AdminRecord, title: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(L10n.lookup(title)).font(.headline)
            Text(row.firstText("createdAt")).font(.caption).foregroundStyle(.secondary)
            Text(row.firstText("summary","content")).textSelection(.enabled)
            ForEach(row["files"] as? [AdminRecord] ?? [], id: \.identifier) { file in
                Button { Task { await download(file) } } label: {
                    HStack {
                        Label(file.firstText("name","id"), systemImage: file.firstText("contentType").hasPrefix("video/") ? "video" : "photo")
                        if downloading == file.identifier { ProgressView().controlSize(.small) }
                    }
                }.buttonStyle(.borderless).disabled(!downloading.isEmpty)
            }
            let digest = row.firstText("digest")
            if !digest.isEmpty {
                DisclosureGroup(L10n.text("回执校验信息")) {
                    Text(digest).font(.caption.monospaced()).textSelection(.enabled)
                    Text(L10n.text("文件 SHA-256 完整性校验")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }.padding(.vertical, 6)
    }

    private func download(_ file: AdminRecord) async {
        downloading = file.identifier
        defer { downloading = "" }
        do {
            let path = "/bookings/" + key + "/receipt-files/" + TempleContract.segment(file.identifier)
            let data = try await session.attachment(path)
            preview = Preview(name: file.firstText("name"), data: data, type: file.firstText("contentType"))
        } catch { self.error = error.localizedDescription }
    }

    private func load() async {
        busy = true
        defer { if !Task.isCancelled { busy = false } }
        var issues: [String] = []
        do {
            let result = try await session.object("GET", endpoint)
            try Task.checkCancellation()
            booking = result
        } catch {
            if !Task.isCancelled { booking = [:]; self.error = error.localizedDescription }
            return
        }
        do {
            let timeline = try await session.object("GET", endpoint + "/status-log")
            try Task.checkCancellation()
            logs = try TempleContract.list(timeline)
        } catch {
            if Task.isCancelled { return }
            logs = []
            issues.append(L10n.text("状态流转") + " · " + error.localizedDescription)
        }
        do {
            let service = try await session.object("GET", "/bookings/" + key + "/fulfillment")
            try Task.checkCancellation()
            records = service["records"] as? [AdminRecord] ?? []
            receipts = service["receipts"] as? [AdminRecord] ?? []
            if logs.isEmpty { logs = service["logs"] as? [AdminRecord] ?? [] }
        } catch {
            if Task.isCancelled { return }
            records = []
            receipts = []
            issues.append(L10n.text("履约记录") + " · " + error.localizedDescription)
        }
        review = nil
        if status == "reviewed" {
            do { review = try await session.object("GET", endpoint + "/review") }
            catch { issues.append(L10n.text("预约评价") + " · " + error.localizedDescription) }
        }
        if !Task.isCancelled { error = issues.joined(separator: "\n") }
    }
}

private struct TempleComposer: View {
    @ObservedObject var session: AdminSession
    let booking: String
    let receipt: Bool
    @Binding var draft: TempleProgressDraft
    let submitted: (Bool) -> Void
    @State private var importing = false
    #if os(iOS)
    @State private var photoItems: [PhotosPickerItem] = []
    @FocusState private var editing: Bool
    #endif
    @State private var busy = false
    @State private var error = ""
    @State private var confirm = false
    private var root: String { "/bookings/" + booking }
    private var types: [UTType] {
        [.jpeg,.png,.webP,.mpeg4Movie] + [UTType(filenameExtension:"webm")].compactMap { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(L10n.lookup(receipt ? "执行说明（5–2000 字）" : "本阶段的执行情况（2–2000 字）"),
                      text: $draft.text, axis: .vertical).lineLimit(3...7)
                .accessibilityIdentifier(receipt ? "temple.receipt.text" : "temple.progress.text")
                #if os(iOS)
                .focused($editing)
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button(L10n.text("完成")) { editing = false }
                    }
                }
                #endif
            Text(L10n.lookup(receipt ? "至少 1 个凭证，最多 8 个。每个图片或视频限 20 MB。" : "可选图片或视频，最多 8 个，每个限 20 MB。"))
                .font(.callout).foregroundStyle(.secondary)
            ForEach(draft.files) { file in
                HStack {
                    Text(file.name).lineLimit(2)
                    Spacer()
                    Button(L10n.text("移除"), role: .destructive) { draft.files.removeAll { $0.id == file.id } }
                        .buttonStyle(.borderless)
                }
            }
            HStack {
                #if os(iOS)
                PhotosPicker(selection: $photoItems, maxSelectionCount: max(1, 8 - draft.files.count),
                             selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .compatible) {
                    Label(L10n.text("选择照片"), systemImage: "photo")
                }
                .accessibilityIdentifier("temple.media.photos")
                .onChange(of: photoItems) { _, items in
                    guard !items.isEmpty else { return }
                    Task { await uploadPhotos(items) }
                }
                #endif
                Button { importing = true } label: {
                    Label(L10n.text("添加图片或视频"), systemImage: "paperclip")
                }.accessibilityIdentifier("temple.media.files")
            }
            .buttonStyle(.bordered).disabled(draft.files.count >= 8)
            TempleFeedback(loading: busy, error: error)
            Button(L10n.lookup(receipt ? "提交回执，等待信众确认" : "发布进展")) {
                if receipt { confirm = true } else { Task { await publish() } }
            }.managementTab(selected: true).disabled((try? draft.payload(receipt: receipt)) == nil)
                .accessibilityIdentifier(receipt ? "temple.receipt.submit" : "temple.progress.submit")
        }.disabled(busy).padding(.vertical, 8)
        .fileImporter(isPresented: $importing, allowedContentTypes: types, allowsMultipleSelection: true) { result in
            if case .success(let files) = result { Task { await upload(files) } }
        }
        .confirmationDialog(L10n.text("确认提交服务回执？"), isPresented: $confirm, titleVisibility: .visible) {
            Button(L10n.text("提交")) { Task { await publish() } }
        }
    }

    #if os(iOS)
    private func uploadPhotos(_ items: [PhotosPickerItem]) async {
        guard !busy else { return }
        busy = true
        editing = false
        error = ""
        defer {
            photoItems = []
            busy = false
        }
        do {
            for item in items {
                guard draft.files.count < 8 else { throw AdminIssue("最多上传 8 个文件") }
                guard let bytes = try await item.loadTransferable(type: Data.self),
                      !bytes.isEmpty, bytes.count <= 20 << 20,
                      let source = CGImageSourceCreateWithData(bytes as CFData, nil),
                      let raw = CGImageSourceGetType(source), let type = UTType(raw as String) else {
                    throw AdminIssue("照片无法读取或超过 20 MB")
                }
                let content: Data
                let ext: String
                if [.png, .jpeg, .webP].contains(type), let suffix = type.preferredFilenameExtension {
                    content = bytes
                    ext = suffix
                } else if let image = UIImage(data: bytes), let jpeg = image.jpegData(compressionQuality: 0.9) {
                    content = jpeg
                    ext = "jpg"
                } else {
                    throw AdminIssue("不支持的图片格式")
                }
                // The API stores the multipart filename. Keep the unique value in the directory only.
                let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
                defer { try? FileManager.default.removeItem(at: directory) }
                let name = L10n.text("服务照片") + " \(draft.files.count + 1)." + ext
                let url = directory.appendingPathComponent(name)
                try content.write(to: url, options: .atomic)
                try await addMedia(url, name: name)
            }
        } catch { self.error = error.localizedDescription }
    }
    #endif

    private func addMedia(_ url: URL, name: String) async throws {
        let info = try url.resourceValues(forKeys: [.fileSizeKey])
        guard let size = info.fileSize, (1...(20 << 20)).contains(size) else { throw AdminIssue("文件为空或超过 20 MB") }
        let result = try await session.uploadFile(url, endpoint: root + "/receipt-files")
        guard !result.identifier.isEmpty else { throw AdminIssue("未收到附件编号") }
        draft.files.append(.init(id: result.identifier, name: name))
    }

    private func upload(_ urls: [URL]) async {
        guard !busy else { return }
        guard urls.count + draft.files.count <= 8 else { error = "最多上传 8 个文件"; return }
        busy = true
        error = ""
        defer { busy = false }
        do {
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                try await addMedia(url, name: url.lastPathComponent)
            }
        } catch { self.error = error.localizedDescription }
    }

    private func publish() async {
        guard !busy, session.roles.contains("temple_admin"), session.can("temple.bookings.write") else { return }
        busy = true
        defer { busy = false }
        do {
            let payload = try draft.payload(receipt: receipt)
            #if os(iOS)
            editing = false
            #endif
            _ = try await session.request("POST", root + (receipt ? "/receipts" : "/progress/update"), body: payload)
            draft = TempleProgressDraft()
            error = ""
            submitted(receipt)
        } catch { self.error = error.localizedDescription }
    }
}

private struct TempleAttachment: View {
    let name: String
    let data: Data
    let type: String
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var temporary: URL?
    @State private var exporting = false
    @State private var error = ""

    var body: some View {
        NavigationStack {
            VStack {
                if let player {
                    VideoPlayer(player: player)
                } else if type.hasPrefix("image/") {
                    #if os(iOS)
                    if let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFit() }
                    #else
                    if let image = NSImage(data: data) { Image(nsImage: image).resizable().scaledToFit() }
                    #endif
                }
                if !error.isEmpty { Text(L10n.lookup(error)).foregroundStyle(.red) }
                Button(L10n.text("存储附件")) { exporting = true }.managementTab(selected: false)
            }
            .padding().navigationTitle(name)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L10n.text("完成")) { dismiss() } } }
            .fileExporter(isPresented: $exporting, document: AdminExport(data: data), contentType: .data,
                          defaultFilename: (name as NSString).lastPathComponent) { result in
                if case .failure(let issue) = result { error = issue.localizedDescription }
            }
            .task {
                guard type.hasPrefix("video/") else { return }
                let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    .appendingPathExtension(type == "video/webm" ? "webm" : "mp4")
                do {
                    try data.write(to: path, options: .atomic)
                    temporary = path
                    let asset = AVURLAsset(url: path)
                    guard try await asset.load(.isPlayable) else { throw AdminIssue("系统无法预览该视频，可存储后查看") }
                    player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                } catch { self.error = error.localizedDescription }
            }
            .onDisappear {
                player?.pause()
                player = nil
                if let temporary { try? FileManager.default.removeItem(at: temporary) }
            }
        }.managementSheet()
    }
}
