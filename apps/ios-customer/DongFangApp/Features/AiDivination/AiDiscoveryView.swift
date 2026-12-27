import SwiftUI

struct AiDiscoveryView: View {
    @ObservedObject var viewModel: AiDivinationViewModel
    let openChat: () -> Void
    private var hasDraft: Bool {
        !viewModel.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !viewModel.selectedImages.isEmpty
    }
    @ObservedObject private var auth = AuthStore.shared
    @State private var naming = AiNamingInput()
    @State private var decision = AiDecisionInput()
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(L10n.text("专题解读")).font(AppTypography.title(28)).accessibilityAddTraits(.isHeader)
                if let example = AiReportCatalog.examples.first(where: { $0.code == "bazi" }),
                   let pillars = example.document?.blocks?.first(where: { $0.kind == "pillars" })?.items {
                    NavigationLink(value: AiNativeRoute.example(example.code)) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(L10n.text("示例报告")).font(.caption).foregroundStyle(Color.accentDefault)
                                Text(L10n.lookup(example.title)).font(AppTypography.title(20))
                            }
                            Spacer(minLength: 4)
                            ForEach(pillars, id: \.label) { pillar in
                                VStack(spacing: 5) {
                                    Text(L10n.lookup(pillar.label)).font(.caption2).foregroundStyle(Color.textSecondary)
                                    Text(L10n.lookup(pillar.value)).font(AppTypography.title(17))
                                }
                            }
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 12).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(L10n.text("先看一份示例报告"))
                }
                AiTopicEntrances()
                if auth.isLoggedIn {
                    HStack(spacing: 12) {
                        NavigationLink(L10n.text("姓名灵感")) {
                            AiExperienceView(skill: "naming", naming: $naming, decision: $decision)
                        }
                        Spacer()
                        NavigationLink(L10n.text("两难梳理")) {
                            AiExperienceView(skill: "decision", naming: $naming, decision: $decision)
                        }
                        Spacer()
                        NavigationLink(L10n.text("我的手记")) {
                            AiNotebookView().toolbar(.visible, for: .navigationBar)
                        }
                    }
                    .frame(minHeight: 44)
                    .font(AppTypography.body).tint(Color.accentDefault)
                    DisclosureGroup(L10n.text("也可以直接问 AI")) {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField(L10n.text("说说你关心的事"), text: $viewModel.input, axis: .vertical)
                                .lineLimit(2...5).font(.body).disabled(viewModel.isSending)
                                .accessibilityIdentifier("ai-discovery-question")
                            chatButton
                        }.padding(.vertical, 12)
                    }
                    if let recent = viewModel.sessions.first {
                        Button { openChat(); Task { await viewModel.selectSession(recent.id) } } label: {
                            Label(L10n.lookup(L10n.text("继续上次：") + recent.title), systemImage: "clock.arrow.circlepath")
                                .font(.subheadline).frame(minHeight: 44).lineLimit(2)
                        }.buttonStyle(AiExperiencePressStyle())
                    }
                }
            }.padding(18).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.scrollDismissesKeyboard(.interactively).background(Color.bgPrimary)
    }
    private var chatButton: some View {
        Button(action: openChat) {
            HStack { Text(L10n.lookup(hasDraft || viewModel.isSending ? L10n.text("继续问事") : L10n.text("进入对话"))); Image(systemName: "arrow.up.right") }
                .font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(minHeight: 44)
                .foregroundStyle(.white).background(Color.brandDefault, in: RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
        }.buttonStyle(AiExperiencePressStyle()).accessibilityIdentifier("ai-open-chat")
    }

}

struct AiExperiencePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct AiNotebookView: View {
    @State private var notes: [AiExperienceNote] = []
    @State private var page = 1
    @State private var hasMore = false
    @State private var loading = false
    @State private var error = ""
    @State private var deleteTarget: AiExperienceNote?
    @State private var deleting = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack { Text(L10n.text("我的手记")).font(AppTypography.title(26)); Spacer(); NavigationLink("我的报告") { AiReportLibrary() } }
                Text(L10n.text("把有用的发现留给自己，随时回来看看。只有你可以查看这些记录。"))
                    .font(.subheadline).foregroundStyle(Color.textSecondary)
                if !error.isEmpty { Text(L10n.lookup(error)).font(.footnote).foregroundStyle(.red); Button(L10n.text("重试")) { Task { await load(reset: true) } } }
                if notes.isEmpty && !loading && error.isEmpty {
                    ContentUnavailableView(L10n.text("还没有手记"), systemImage: "book.closed", description: Text(L10n.text("在姓名灵感或选择比较中，保存一次自己的发现。")))
                }
                ForEach(notes) { item in
                    HStack(alignment: .top) {
                        NavigationLink { AiSavedNoteView(id: item.id) } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(L10n.lookup(item.title)).font(.headline)
                                Text(L10n.lookup(item.data.result.summary)).font(.subheadline).lineLimit(2)
                                Text(L10n.lookup(item.createdAt.replacingOccurrences(of: "T", with: " ").prefix(16))).font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain)
                        Button { deleteTarget = item } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                            .accessibilityLabel(L10n.lookup(L10n.text("删除") + item.title)).disabled(deleting)
                    }.padding(16).appCardSurface()
                }
                if loading { ProgressView().frame(maxWidth: .infinity) }
                if hasMore { Button(L10n.text("加载更多")) { Task { await load(reset: false) } }.disabled(loading) }
            }.padding(18).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(Color.bgPrimary).task { await load(reset: true) }.refreshable { await load(reset: true) }
            .confirmationDialog(L10n.text("删除这篇手记？"), isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }), titleVisibility: .visible) {
                if let item = deleteTarget { Button(L10n.text("确认删除"), role: .destructive) { Task { await delete(item) } } }
                Button(L10n.text("保留手记"), role: .cancel) { deleteTarget = nil }
            } message: { Text(L10n.text("删除后无法恢复，原专题报告和聊天记录不受影响。")) }
    }
    private func load(reset: Bool) async {
        guard !loading else { return }; loading = true; error = ""
        defer { loading = false }
        let nextPage = reset ? 1 : page + 1
        do {
            let next: [AiExperienceNote] = try await APIClient.shared.request(.aiNotes(nextPage))
            try Task.checkCancellation()
            notes = reset ? next : notes + next.filter { n in !notes.contains { $0.id == n.id } }
            page = nextPage; hasMore = next.count == 20
        } catch is CancellationError {} catch { self.error = error.localizedDescription }
    }
    private func delete(_ item: AiExperienceNote) async {
        deleting = true; defer { deleting = false }
        do {
            struct Deleted: Decodable { let deleted: Bool }
            let _: Deleted = try await APIClient.shared.request(.aiNoteDelete(item.id))
            notes.removeAll { $0.id == item.id }; deleteTarget = nil
        } catch is CancellationError {} catch { self.error = error.localizedDescription }
    }
}

struct AiSavedNoteView: View {
    let id: Int64
    @State private var note: AiExperienceNote?
    @State private var error = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let note {
                    Text(L10n.lookup(note.title)).font(AppTypography.title(27))
                    Text(L10n.lookup(note.createdAt)).font(.caption).foregroundStyle(.secondary)
                    AiExperienceResultView(input: note.data.input, result: note.data.result, favorites: .constant(Set(note.data.favorites)), editable: false)
                    if !note.data.note.isEmpty { Text(L10n.text("当时的想法")).font(.headline); Text(note.data.note).textSelection(.enabled) }
                } else if !error.isEmpty {
                    Text(L10n.lookup(error)).foregroundStyle(.red); Button(L10n.text("重试")) { Task { await load() } }
                } else { ProgressView(L10n.text("正在打开手记…")) }
            }.padding(18).frame(maxWidth: 760).frame(maxWidth: .infinity, alignment: .leading)
        }.background(Color.bgPrimary).workspaceTitle(L10n.text("手记")).navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar).task { await load() }
    }
    private func load() async {
        error = ""
        do { note = try await APIClient.shared.request(.aiNote(id)) }
        catch is CancellationError {} catch { self.error = error.localizedDescription }
    }
}
