import SwiftUI

struct NativeAnnouncementList: View {
    let role: String
    private struct Notice: Identifiable, Decodable {
        let id: Int64
        let title: String
        let content: String
        let publishTime: String
    }
    private struct Page: Decodable { let list: [Notice]; let total: Int }
    @State private var rows: [Notice] = []
    @State private var page = 0
    @State private var total = 0
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        List {
            ForEach(rows) { row in
                DisclosureGroup {
                    Text(verbatim: row.content).font(AppTypography.body).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: row.title).font(AppTypography.body.weight(.medium))
                        Text(verbatim: row.publishTime).font(.footnote).foregroundStyle(Color.textSecondary)
                    }.padding(.vertical, 6)
                }
                .listRowBackground(Color.bgSecondary)
            }
            if let error {
                Button(L10n.text("重试")) { Task { await load(reset: page == 0) } }
                Text(L10n.lookup(error)).foregroundStyle(Color.stateError)
            } else if rows.count < total && !loading {
                Button(L10n.text("加载更多")) { Task { await load(reset: false) } }
            }
            if loading { ProgressView() }
        }
        .overlay {
            if !loading && error == nil && rows.isEmpty {
                ContentUnavailableView(L10n.text("暂无公告"), systemImage: "megaphone")
            }
        }
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .navigationTitle(L10n.text("系统公告"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .task { await load(reset: true) }
        .refreshable { await load(reset: true) }
    }

    private func load(reset: Bool) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let next = reset ? 1 : page + 1
        do {
            let response: Page = try await ChatNativeAPI.get("announcements/list", query: [
                .init(name: "targetAudience", value: role), .init(name: "includeAll", value: "true"),
                .init(name: "page", value: String(next)), .init(name: "size", value: "20")
            ])
            rows = reset ? response.list : rows + response.list.filter { notice in !rows.contains { $0.id == notice.id } }
            page = next
            total = response.total
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}
