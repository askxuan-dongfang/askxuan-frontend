import SwiftUI
import PhotosUI

/// One native conversation view, shared by the two iOS apps and notification deep links.
struct ChatExperienceView: View {
    @StateObject private var thread: ChatThread
    @StateObject private var recorder = ThreadRecorder()
    @StateObject private var calls: ChatCallController
    @State private var picked: PhotosPickerItem?
    @State private var files = false
    @State private var photos = false
    @State private var atBottom = true
    @State private var hasNew = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var typing: Bool

    init(conversationID: String, role: String, accountID: String) {
        _thread = StateObject(wrappedValue: ChatThread(id: conversationID, role: role, account: accountID))
        _calls = StateObject(wrappedValue: ChatCallController(thread: conversationID, identity: (role == "master" ? "m_" : "u_") + accountID))
    }

    var body: some View {
        VStack(spacing: 0) {
            if let peer = thread.peer, !peer.serviceName.isEmpty {
                Text(peer.serviceName).lineLimit(1).font(.footnote).foregroundStyle(Color.textSecondary)
                    .padding(.vertical, 6)
            }
            history
            if let error = thread.error ?? calls.error {
                HStack {
                    Text(L10n.lookup(error)).font(.footnote).foregroundStyle(Color.stateError)
                    Spacer()
                    Button(L10n.text("重试")) {
                        calls.error = nil
                        Task { await thread.retryLast() }
                    }
                }.padding(.horizontal).padding(.vertical, 6)
            }
            if let peer = thread.peer {
                if peer.canChat { composer }
                else {
                    Label(L10n.text("本次咨询已结束，仍可查看历史记录"), systemImage: "lock")
                        .font(.footnote).foregroundStyle(Color.textSecondary).padding()
                }
            }
        }
        .background(Color.bgPrimary)
        .navigationTitle(thread.peer?.peerName ?? L10n.text("私聊"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if calls.enabled && !calls.presented && thread.peer?.canChat == true {
                if #available(iOS 27.0, *) {
                    ToolbarItem(placement: .topBarPinnedTrailing) {
                        Menu(L10n.text("通话"), systemImage: "phone") { callButtons }
                    }.visibilityPriority(.high)
                } else {
                    ToolbarItemGroup(placement: .topBarTrailing) { callButtons }
                }
            }
        }
        .task(id: phase) {
            guard phase == .active else { thread.save(); return }
            await thread.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { await thread.refresh(silent: true) }
            }
        }
        .task { await calls.monitor() }
        .overlay { if calls.presented { ChatCallPanel(calls: calls, peer: thread.peer?.peerName ?? "") } }
        .onChange(of: calls.presented) { _, active in
            if active { typing = false; recorder.cancel() }
        }
        .onAppear { NativeChatNotifications.shared.openConversation = thread.id }
        .onDisappear {
            if NativeChatNotifications.shared.openConversation == thread.id {
                NativeChatNotifications.shared.openConversation = nil
            }
            calls.finish(leaving: true)
            recorder.cancel()
            thread.save()
        }
        .sensoryFeedback(.success, trigger: thread.sentID)
    }

    @ViewBuilder private var callButtons: some View {
        Button(L10n.text("语音通话"), systemImage: "phone") { beginCall(video: false) }
        Button(L10n.text("视频通话"), systemImage: "video") { beginCall(video: true) }
    }

    private func beginCall(video: Bool) {
        typing = false
        recorder.cancel()
        Task { await calls.start(video: video) }
    }

    private var history: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if thread.hasEarlier {
                        Button(L10n.text("查看更早消息")) {
                            let anchor = thread.messages.first?.id
                            Task {
                                await thread.refresh(earlier: true)
                                if let anchor { scroll.scrollTo(anchor, anchor: .top) }
                            }
                        }.disabled(thread.fetchingEarlier)
                    }
                    ForEach(thread.messages) { message in bubble(message).id(message.id) }
                    Color.clear.frame(height: 1).id("end")
                        .onAppear { atBottom = true; hasNew = false }
                        .onDisappear { atBottom = false }
                        .task(id: thread.messages.last?.id) {
                            if let last = thread.messages.last { await thread.markRead(last.id) }
                        }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .overlay {
                if thread.initialLoad { ProgressView() }
                else if thread.messages.isEmpty && thread.error == nil {
                    ContentUnavailableView(L10n.text("还没有消息"), systemImage: "bubble.left.and.bubble.right")
                }
            }
            .overlay(alignment: .bottom) {
                if hasNew {
                    Button(L10n.text("查看新消息"), systemImage: "arrow.down") {
                        scroll.scrollTo("end", anchor: .bottom)
                    }.buttonStyle(.borderedProminent).padding()
                }
            }
            .onChange(of: thread.messages.last?.id) { old, _ in
                if old == nil || atBottom || thread.messages.last?.senderType == thread.role {
                    withAnimation(reduceMotion || old == nil ? nil : .snappy) { scroll.scrollTo("end", anchor: .bottom) }
                } else { hasNew = true }
            }
            .refreshable { await thread.refresh() }
        }
    }

    private func bubble(_ message: ThreadMessage) -> some View {
        let own = message.senderType == thread.role
        return HStack {
            if own { Spacer(minLength: 36) }
            VStack(alignment: own ? .trailing : .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 7) {
                    if let media = message.attachment {
                        ChatAttachmentView(attachment: media, thread: thread.id)
                    }
                    if message.attachment == nil || !message.content.hasPrefix("[") {
                        Text(verbatim: message.content).font(AppTypography.body).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 11)
                .foregroundStyle(own ? Color.textOnBrand : Color.textPrimary)
                .background(own ? Color.brandDefault : Color.bgSecondary,
                            in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                HStack(spacing: 5) {
                    Text(verbatim: String(message.createTime.prefix(16))).monospacedDigit()
                    if own {
                        Text(L10n.lookup(message.read == true || message.id <= thread.peerRead ? "已读" : "已发送"))
                    }
                }.font(.caption2).foregroundStyle(Color.textTertiary)
            }
            if !own { Spacer(minLength: 36) }
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let media = thread.attachment {
                HStack {
                    Label(media.name, systemImage: "paperclip").lineLimit(1)
                    Spacer()
                    Button(L10n.text("移除"), systemImage: "xmark.circle") {
                        thread.attachment = nil
                        thread.save()
                    }.disabled(thread.sending)
                }.font(.footnote)
            }
            if let start = recorder.started {
                HStack {
                    Button(L10n.text("取消"), role: .cancel) { recorder.cancel() }
                    Spacer()
                    Image(systemName: "waveform").foregroundStyle(Color.stateError)
                    Text(start, style: .timer).monospacedDigit().frame(width: 74)
                    Spacer()
                    Button(L10n.text("完成")) {
                        Task {
                            do { await thread.prepare(try recorder.finish()) }
                            catch { thread.error = error.localizedDescription }
                        }
                    }
                }.frame(minHeight: 44)
            } else {
                HStack(alignment: .bottom, spacing: 4) {
                    Menu {
                        Button(L10n.text("照片或视频"), systemImage: "photo") { photos = true }
                        Button(L10n.text("选择文件"), systemImage: "doc") { files = true }
                        Button(L10n.text("录制语音"), systemImage: "waveform") {
                            typing = false
                            Task {
                                do { try await recorder.start() }
                                catch { thread.error = error.localizedDescription }
                            }
                        }
                    } label: {
                        Image(systemName: "plus.circle").font(.title2).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(L10n.text("添加附件")).disabled(thread.sending)
                    TextField(L10n.text("输入消息"), text: $thread.draft, axis: .vertical)
                        .focused($typing).lineLimit(1...5).padding(.horizontal, 12).padding(.vertical, 9)
                        .frame(minHeight: 44).background(Color.bgSecondary, in: RoundedRectangle(cornerRadius: 20))
                        .accessibilityIdentifier("chat.composer")
                    Button {
                        Task { await thread.send() }
                    } label: {
                        Group {
                            if thread.sending { ProgressView() }
                            else { Image(systemName: "arrow.up.circle.fill").font(.system(size: 34)) }
                        }.frame(width: 44, height: 44)
                    }.accessibilityLabel(L10n.text("发送")).accessibilityIdentifier("chat.send").disabled(!thread.canSend)
                }
                if thread.draft.unicodeScalars.count > 2000 {
                    Text(L10n.text("每条消息最多 2000 字")).font(.footnote).foregroundStyle(Color.stateError)
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.bar)
        .photosPicker(isPresented: $photos, selection: $picked, matching: .any(of: [.images, .videos]))
        .fileImporter(isPresented: $files, allowedContentTypes: [.data]) { result in
            Task {
                do { await thread.prepare(try ChatUpload.document(result.get())) }
                catch { if (error as? CocoaError)?.code != .userCancelled { thread.error = error.localizedDescription } }
            }
        }
        .task(id: picked) {
            guard let picked else { return }
            defer { self.picked = nil }
            do { await thread.prepare(try await ChatUpload.photo(picked)) }
            catch { if !Task.isCancelled { thread.error = error.localizedDescription } }
        }
    }
}
