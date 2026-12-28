import SwiftUI

struct ProviderLinks: View {
    @ObservedObject var session: AdminSession
    let kind: String
    let id: String
    let record: AdminRecord
    let saved: () -> Void
    @State private var active: ProviderDirectory.Field?

    var body: some View {
        Button { active = .region } label: {
            LabeledContent {
                Text(record.firstText("regionName"))
            } label: {
                Label(L10n.text("设置地区"), systemImage:"mappin.and.ellipse")
            }
        }
        Button { active = .traditions } label: {
            Label(L10n.text("宗派 / 信俗标签"), systemImage:"tag")
        }
        .sheet(item:$active) { field in
            NavigationStack {
                ProviderEditor(session:session, field:field, kind:kind, id:id, record:record, saved:saved)
            }.managementSheet()
        }
    }
}

private struct ProviderEditor: View {
    @ObservedObject var session: AdminSession
    let field: ProviderDirectory.Field
    let kind: String
    let id: String
    let record: AdminRecord
    let saved: () -> Void
    @State private var draft: ProviderDirectory?
    @State private var saving = false
    @State private var loading = false
    @State private var error = ""
    @State private var query = ""
    @State private var discard = false
    @State private var clear = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            if loading { ProgressView() }
            if !error.isEmpty {
                Text(L10n.lookup(error)).foregroundStyle(.red)
                if draft == nil { Button(L10n.text("重新加载")) { Task { await load() } } }
            }
            if let current = draft {
                Section {
                    if field == .region {
                        choice("",current.fallback,selected:current.selected.isEmpty)
                    }
                    ForEach(current.choices.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query) }) { option in
                        let checked = current.selected.contains(option.id)
                        choice(option.id,option.name,selected:checked,historical:option.historical)
                            .disabled(field == .region ? option.historical : (!checked && current.selected.count >= 12))
                    }
                } header: {
                    HStack {
                        Text(record.recordTitle)
                        Spacer()
                        if field == .traditions {
                            Text("\(current.selected.count) / 12").monospacedDigit()
                        }
                    }
                } footer: {
                    if field == .traditions && current.choices.contains(where: { $0.historical && current.selected.contains($0.id) }) {
                        Text(L10n.text("已有历史关联原样保留，不因资料编辑自动更改。"))
                    }
                }
            }
        }
        .disabled(saving)
        .searchable(text:$query)
        .navigationTitle(field.title)
        .toolbar {
            ToolbarItem(placement:.cancellationAction) {
                Button(L10n.text("取消")) { if draft?.dirty == true { discard = true } else { dismiss() } }.disabled(saving)
            }
            ToolbarItem(placement:.confirmationAction) {
                Button(L10n.text("保存")) {
                    if draft?.removal == true { clear = true } else { Task { await save() } }
                }.disabled(saving || draft?.dirty != true)
            }
        }
        .interactiveDismissDisabled(saving || draft?.dirty == true)
        .confirmationDialog(L10n.text("放弃未保存修改？"),isPresented:$discard,titleVisibility:.visible) {
            Button(L10n.text("放弃修改"),role:.destructive) { dismiss() }
        }
        .confirmationDialog(field.title,isPresented:$clear,titleVisibility:.visible) {
            Button(L10n.text("清空并保存"),role:.destructive) { Task { await save() } }
        }
        .task { await load() }
    }

    private func choice(_ code:String, _ title:String, selected:Bool, historical:Bool=false) -> some View {
        Button { draft?.choose(code) } label: {
            HStack {
                Image(systemName:selected ? "checkmark.circle.fill" : "circle").foregroundStyle(selected ? Color("Jade") : .secondary)
                Text(L10n.lookup(title)).foregroundStyle(.primary)
                if historical {
                    Text(L10n.lookup(field == .region ? "（已停用）" : "（历史关联，需核对）")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }.frame(minHeight:36).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func load() async {
        loading = true
        defer { loading = false }
        error = ""
        do {
            let data = try await session.object("GET",field.source)
            guard let list = data["list"] as? [AdminRecord] else { throw AdminIssue("加载失败") }
            var codes: [String] = []
            if field == .traditions {
                let selection = try await session.object("GET",field.source + "/providers/" + kind + "/" + id)
                guard let assigned = selection["codes"] as? [String] else { throw AdminIssue("加载失败") }
                codes = assigned
            }
            draft = ProviderDirectory(field:field,kind:kind,id:id,provider:record,list:list,assignment:codes)
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func save() async {
        guard !saving, let draft, draft.dirty, session.role == .platform, session.roles.contains("platform_super") else { return }
        saving = true
        defer { saving = false }
        do {
            _ = try await session.request("PUT",draft.endpoint,body:draft.body)
            dismiss()
            saved()
        } catch { self.error = error.localizedDescription }
    }
}
