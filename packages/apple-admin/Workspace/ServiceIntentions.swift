import SwiftUI

struct IntentionBinding: Identifiable {
    let kind, businessID, name, serviceCode, serviceName, mode: String
    let tags: Set<String>
    let rawID: Any
    var id: String { [kind,businessID,serviceCode].joined(separator:":") }
    static let choices = [("peace","求平安"),("wealth","求财运"),("love","求姻缘"),("career","求事业"),
                          ("study","求学业"),("taisui","化太岁"),("rite","做法事")]
    init(_ row: AdminRecord) {
        kind = row.firstText("kind")
        rawID = row["id"] ?? ""
        businessID = row.firstText("id")
        name = row.firstText("name")
        serviceCode = row.firstText("serviceCode")
        serviceName = row.firstText("serviceName")
        mode = row.firstText("mode")
        tags = Set(row.firstText("tags").split(separator:",").map(String.init))
    }
    func body(_ selected:Set<String>, inherit:Bool) -> AdminRecord {
        ["kind":kind,"id":rawID,"serviceCode":serviceCode,"mode":inherit ? "inherit" : "custom",
         "tags":inherit ? [] : selected.sorted()]
    }
}

struct ServiceIntentions: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var bindings = [IntentionBinding]()
    @State private var providers = false
    @State private var keyword = ""
    @State private var page = 0
    @State private var editing: IntentionBinding?
    @State private var busy = false
    @State private var error = ""
    @State private var revision = 0
    @Environment(\.accessibilityReduceMotion) private var reduced
    private let endpoint = "/admin/platform/intentions/bindings"
    private var matches: [IntentionBinding] {
        bindings.filter { row in
            (row.kind != "rule") == providers && (keyword.isEmpty ||
                [row.name,row.businessID,row.serviceCode,row.serviceName].joined(separator:" ").localizedCaseInsensitiveContains(keyword))
        }
    }
    var body: some View {
        let all = matches
        VStack(spacing:0) {
            VStack {
                Picker(L10n.text("分类"),selection:$providers) {
                    Text(L10n.text("标准服务规则")).tag(false)
                    Text(L10n.text("提供者服务")).tag(true)
                }.pickerStyle(.segmented).labelsHidden()
                TextField(L10n.text("搜索名称、编码或服务"),text:$keyword).textFieldStyle(.roundedBorder).controlSize(.large)
            }.padding(.horizontal,16).padding(.vertical,8)
            List {
                if busy { ProgressView() }
                if !error.isEmpty {
                    Text(error).foregroundStyle(.red)
                    Button(L10n.text("重新加载")) { revision += 1 }
                }
                if all.isEmpty && !busy && error.isEmpty { ContentUnavailableView.search(text:keyword) }
                ForEach(Array(all.dropFirst(page*20).prefix(20))) { row in
                    Button { editing = row } label: {
                        HStack {
                            VStack(alignment:.leading,spacing:6) {
                                Text(providers && !row.name.isEmpty ? row.name : row.serviceName).font(.headline)
                                Text([row.serviceCode,providers ? row.serviceName : "",providers ? AdminDisplay.value(row.mode,"intentMode") : ""]
                                    .filter { !$0.isEmpty }.joined(separator:" · ")).foregroundStyle(.secondary)
                                let linked = IntentionBinding.choices.filter { row.tags.contains($0.0) }.map { L10n.lookup($0.1) }
                                Text(linked.isEmpty ? L10n.text("未关联") : linked.joined(separator:"、"))
                                    .font(.callout).foregroundStyle(Color("Jade"))
                            }
                            Spacer()
                            Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical,7).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.scrollContentBackground(.hidden)
            if all.count > 20 {
                HStack(spacing:18) {
                    Button(L10n.text("上一页")) { page -= 1 }.disabled(page == 0)
                    Text("\(page+1) / \((all.count+19)/20)").monospacedDigit()
                    Button(L10n.text("下一页")) { page += 1 }.disabled((page+1)*20 >= all.count)
                }.padding(.vertical,10)
            }
        }
        .onChange(of:providers) { _,_ in page = 0 }
        .onChange(of:keyword) { _,_ in page = 0 }
        .task(id:[navigation.revision,revision]) {
            busy = true
            defer { if !Task.isCancelled { busy = false } }
            do {
                let response = try await session.object("GET",endpoint)
                guard let list = response["list"] as? [AdminRecord] else { throw AdminIssue("服务返回的数据不完整") }
                try Task.checkCancellation()
                error = ""
                bindings = list.map(IntentionBinding.init)
                page = min(page,max(0,(matches.count-1)/20))
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
        .sheet(item:$editing) { item in
            BindingEditor(item:item) { tags,inherit in
                _ = try await session.request("PUT",endpoint,body:item.body(tags,inherit:inherit))
                withAnimation(reduced ? nil : .snappy) { revision += 1 }
            }
        }
    }
}

private struct BindingEditor: View {
    let item: IntentionBinding
    let save: (Set<String>,Bool) async throws -> Void
    @State private var selected: Set<String>
    @State private var saving = false
    @State private var confirm = false
    @State private var discard = false
    @State private var message = ""
    @Environment(\.dismiss) private var dismiss
    init(item:IntentionBinding,save:@escaping (Set<String>,Bool) async throws -> Void) {
        self.item = item
        self.save = save
        _selected = State(initialValue:item.tags)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(item.name).font(.headline)
                    LabeledContent(item.serviceCode,value:item.serviceName)
                }
                Section {
                    ForEach(IntentionBinding.choices,id:\.0) { code,title in
                        Toggle(L10n.lookup(title),isOn:Binding(get:{ selected.contains(code) },set:{ on in
                            if on { selected.insert(code) } else { selected.remove(code) }
                        }))
                    }
                } footer: {
                    Text(L10n.text("手动配置为空时，服务不会出现在心愿页。"))
                }
                if item.kind != "rule" && item.mode == "custom" {
                    Button(L10n.text("恢复默认"),role:.destructive) { confirm = true }
                }
                if saving { ProgressView() }
                if !message.isEmpty { Text(message).foregroundStyle(.red) }
            }.formStyle(.grouped)
            .navigationTitle(L10n.text("心愿与服务关联"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button(L10n.text("取消")) { if item.tags == selected { dismiss() } else { discard = true } }
                }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("保存")) { submit(false) }
                }
            }
            .disabled(saving)
            .interactiveDismissDisabled(saving || item.tags != selected)
            .confirmationDialog(L10n.text("恢复标准服务规则？"),isPresented:$confirm,titleVisibility:.visible) {
                Button(L10n.text("恢复默认"),role:.destructive) { submit(true) }
            }
            .confirmationDialog(L10n.text("放弃未保存修改？"),isPresented:$discard,titleVisibility:.visible) {
                Button(L10n.text("放弃修改"),role:.destructive) { dismiss() }
            }
        }.managementSheet()
    }
    private func submit(_ inherit:Bool) {
        guard !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            do { try await save(selected,inherit); dismiss() }
            catch { message = error.localizedDescription }
        }
    }
}
