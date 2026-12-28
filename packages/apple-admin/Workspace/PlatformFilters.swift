import SwiftUI

struct PlatformFilters: View {
    let session: AdminSession
    let fields:[PlatformFilter]
    let applied:([String:String]) -> Void
    @State private var draft:[String:String]
    @State private var catalogs = [String:[AdminRecord]]()
    @State private var message = ""
    @Environment(\.dismiss) private var dismiss
    init(session:AdminSession,fields:[PlatformFilter],current:[String:String],applied:@escaping ([String:String])->Void) {
        self.session=session;self.fields=fields;self.applied=applied
        _draft=State(initialValue:current)
    }
    private func value(_ key:String) -> Binding<String> {
        Binding(get:{draft[key] ?? ""},set:{ input in
            if key=="beliefCode" && draft[key] != input { draft["traditionCode"] = nil }
            draft[key] = input.isEmpty ? nil : input
        })
    }
    private var reversed: Bool {
        guard let start=draft["from"] ?? draft["startTime"],let end=draft["to"] ?? draft["endTime"] else { return false }
        return end < start
    }
    var body: some View {
        NavigationStack {
            Form {
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                ForEach(fields) { field in
                    let key=field.id
                    let name=L10n.lookup(field.label)
                    if ["from","to","startTime","endTime"].contains(key) {
                        let on=Binding(get:{ draft[key] != nil },set:{ draft[key] = $0 ? OperationsCatalog.date() : nil })
                        Toggle(name,isOn:on)
                        if on.wrappedValue {
                            DatePicker(name,selection:Binding(get:{
                                PromotionChoice.time(draft[key] ?? OperationsCatalog.date()) ?? .now
                            },set:{draft[key]=String(PromotionChoice.dateParser().string(from:$0).prefix(10))}),displayedComponents:.date)
                            .environment(\.timeZone,TimeZone(identifier:"Asia/Shanghai")!)
                        }
                    } else if !field.options.isEmpty || catalogs[key] != nil {
                        Picker(name,selection:value(key)) {
                            Text(L10n.text("全部")).tag("")
                            ForEach(field.options,id:\.self) { Text(AdminDisplay.value($0,"type")).tag($0) }
                            ForEach(catalogs[key] ?? [],id:\.identifier) { row in
                                let filter=draft["beliefCode"] ?? ""
                                if key != "traditionCode" || filter.isEmpty || row.firstText("beliefCode")==filter {
                                    Text(row.firstText("name","code")).tag(row.firstText("code"))
                                }
                            }
                        }
                    } else {
                        TextField(name,text:value(key))
                    }
                }
                if reversed { Text(L10n.text("结束日期不能早于开始日期")).foregroundStyle(.red) }
                Button(L10n.text("清空筛选"),role:.destructive) { draft.removeAll() }
            }
            .formStyle(.grouped)
            .navigationTitle(L10n.text("筛选"))
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(L10n.text("取消")) { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(L10n.text("应用")) { applied(draft);dismiss() }.disabled(reversed)
                }
            }
            .task {
                for (key,path) in [("regionCode","/regions"),("beliefCode","/beliefs"),("traditionCode","/beliefs/directory-tags")] where fields.contains(where:{$0.id==key}) {
                    do {
                        let response=try await session.object("GET",path)
                        if let list=response["list"] as? [AdminRecord] {
                            catalogs[key]=list.filter { key != "traditionCode" || $0.firstText("group")=="tradition" }
                        }
                    } catch { if !Task.isCancelled { message=error.localizedDescription } }
                }
            }
        }.managementSheet()
    }
}
