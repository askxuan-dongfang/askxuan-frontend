import SwiftUI

struct TempleServices:View {
    @ObservedObject var session:AdminSession
    @EnvironmentObject private var navigation:AdminNavigation
    @State private var services:[AdminRecord] = []
    @State private var busy = false
    @State private var loaded = false
    @State private var error = ""
    @State private var query = ""
    @State private var editable:Target?
    @State private var toggle:Operation?
    @State private var filter = ""
    private struct Target:Identifiable { let id:String }

    init(session: AdminSession, initial:[String:String] = [:]) {
        self.session = session
        _query = State(initialValue: initial["q"] ?? initial["keyword"] ?? "")
        if let status = initial["status"], OperationsCatalog.published.contains(status) {
            _filter = State(initialValue: status)
        }
    }

    private var matches:[AdminRecord] {
        services.filter { row in
            let active = filter.isEmpty || filter == row.firstText("status")
            return active && (query.isEmpty || [row.firstText("serviceName"),row.firstText("serviceCode")].joined().localizedCaseInsensitiveContains(query))
        }
    }

    var body:some View {
        VStack(spacing:0) {
            HStack {
                TextField(L10n.text("服务名称或编码"),text:$query).textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("temple.services.query")
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName:"xmark.circle.fill") }
                        .buttonStyle(.borderless).accessibilityLabel(L10n.text("清空搜索"))
                }
                Picker(L10n.text("状态"),selection:$filter) {
                    Text(L10n.text("全部")).tag("")
                    Text(L10n.text("已上架")).tag("on_shelf")
                    Text(L10n.text("已下架")).tag("off_shelf")
                }.labelsHidden().fixedSize()
                if session.can("temple.services.write") {
                    Button { editable = Target(id:"") } label: {
                        Label(L10n.text("新增服务"),systemImage:"plus").labelStyle(.iconOnly)
                    }.managementTab(selected:true)
                        .accessibilityIdentifier("service.new")
                }
            }.padding(.horizontal,16).padding(.vertical,10).controlSize(.large)
            List {
                if busy { ProgressView() }
                if !error.isEmpty {
                    Text(error).foregroundStyle(.red)
                    Button(L10n.text("重新加载")) { Task { await load() } }
                }
                if loaded && matches.isEmpty && error.isEmpty {
                    ContentUnavailableView(L10n.text("暂无服务"),systemImage:"calendar.badge.plus")
                }
                ForEach(matches,id:\.identifier) { row in
                    let active = row.firstText("status") == "on_shelf"
                    let slots = row["slots"] as? [AdminRecord] ?? []
                    VStack(alignment:.leading,spacing:8) {
                        EntryRow(record:row)
                        if slots.isEmpty {
                            Text((row["timeSlots"] as? [String] ?? []).joined(separator:" · ")).monospacedDigit()
                        } else {
                            ForEach(slots,id:\.identifier) { slot in
                                HStack {
                                    VStack(alignment:.leading) {
                                        Text(slot.firstText("label")).font(.callout.weight(.medium))
                                        Text(slot.firstText("startTime")+" – "+slot.firstText("endTime")).monospacedDigit()
                                    }
                                    if slot.firstText("status") == "disabled" { Text(L10n.text("已停用")) }
                                    Text(AdminDisplay.value(slot["participationMode"],"type"))
                                    Spacer()
                                    Text(L10n.text("\(slot.firstText("capacity")) 人"))
                                }.font(.callout).foregroundStyle(slot.firstText("status") == "disabled" ? .tertiary : .secondary)
                            }
                        }
                        if session.can("temple.services.write") {
                            HStack {
                                Button(L10n.text("编辑")) { editable = Target(id:row.identifier) }
                                Spacer()
                                CommerceEnglish(session:session,kind:"temple-service",id:row.identifier)
                                Button(L10n.lookup(active ? "下架" : "上架")) {
                                    toggle = Operation(active ? "下架服务":"上架服务","PUT","/admin/temples/services/"+row.identifier+"/status",
                                                       fixed:["status":active ? "off_shelf":"on_shelf"],initial:row,destructive:true)
                                }
                            }.buttonStyle(.borderless).frame(minHeight:40)
                        }
                    }.padding(.vertical,6)
                }
            }.scrollContentBackground(.hidden)
                .refreshable { await load() }
        }
        .task(id:navigation.revision) { await load() }
        .sheet(item:$editable) { target in
            NavigationStack {
                TempleServiceEditor(session:session,id:target.id) { saved in
                    editable = nil
                    if saved { Task { await load() } }
                }
            }.managementSheet()
        }
        .sheet(item:$toggle) { change in
            OperationsEditor(session:session,action:change) { _ in Task { await load() } }
        }
    }

    private func load() async {
        busy = true
        error = ""
        defer { if !Task.isCancelled { busy = false } }
        do {
            let value = try await session.object("GET","/admin/temples/services")
            try Task.checkCancellation()
            services = value["list"] as? [AdminRecord] ?? []
            loaded = true
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

struct TempleServiceEditor:View {
    @ObservedObject var session:AdminSession
    let id:String
    let completed:(Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var plan = ServicePlan()
    @State private var original = ServicePlan()
    @State private var catalog:[AdminRecord] = []
    @State private var already = Set<String>()
    @State private var intentions:[AdminRecord] = []
    @State private var busy = true
    @State private var loaded = false
    @State private var saving = false
    @State private var error = ""
    @State private var discard = false
    @State private var verifyEmpty = false
    @State private var translationFailed = false
    private var create:Bool { id.isEmpty }
    private var endpoint:String { "/admin/temples/services" }
    private var choice:AdminRecord? { catalog.first { $0.firstText("code") == plan.code } }

    var body:some View {
        Form {
            if busy { ProgressView() }
            if !error.isEmpty {
                Text(L10n.lookup(error)).foregroundStyle(.red)
                if !loaded { Button(L10n.text("重新加载")) { Task { await load() } } }
            }
            if loaded {
                Section {
                    if create {
                        Picker(L10n.text("服务类型"),selection:$plan.code) {
                            Text(L10n.text("请选择")).tag("")
                            ForEach(catalog,id:\.identifier) { entry in
                                let code = entry.firstText("code")
                                let name = entry.firstText("name","code")
                                Text(already.contains(code) ? L10n.text("\(name)（已开通）") : name).tag(code).disabled(already.contains(code))
                            }
                        }
                    } else { LabeledContent(L10n.text("服务类型"),value:plan.name.isEmpty ? plan.code : plan.name) }
                    if let choice, !choice.firstText("category").isEmpty {
                        LabeledContent(L10n.text("服务分类"),value:L10n.lookup(choice.firstText("category")))
                    }
                    if !create && session.can("temple.services.write") {
                        CommerceEnglish(session:session,kind:"temple-service",id:TempleContract.segment(id))
                    }
                    if let choice, !choice.firstText("priceRange").isEmpty {
                        LabeledContent(L10n.text("参考价格"),value:choice.firstText("priceRange"))
                    }
                    HStack {
                        Text(L10n.text("价格（元）"))
                        TextField(L10n.text("价格（元）"),text:$plan.price,prompt:Text("0.00"))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("service.price")
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                    }
                }
                Section(L10n.text("开放时段")) {
                    ForEach($plan.slots) { $slot in
                        TempleSlotEditor(slot:$slot) {
                            let id = slot.id
                            withAnimation(reduced ? nil : .snappy) { plan.slots.removeAll { $0.id == id } }
                        }
                    }
                    .onMove { plan.slots.move(fromOffsets:$0,toOffset:$1) }
                    Button { withAnimation(reduced ? nil : .snappy) { plan.appendSlot() } } label: {
                        Label(L10n.text("添加时段"),systemImage:"plus.circle")
                    }.accessibilityIdentifier("service.slot.add")
                }
                Section(L10n.text("关联心愿")) {
                    Picker(L10n.text("关联方式"),selection:$plan.custom) {
                        Text(L10n.text("跟随标准服务")).tag(false)
                        Text(L10n.text("手动设置")).tag(true)
                    }.pickerStyle(.segmented).labelsHidden()
                    if plan.custom {
                        ForEach(intentions,id:\.identifier) { item in
                            let code = item.firstText("code")
                            Toggle(item.firstText("name","code"),isOn:Binding(get:{plan.tags.contains(code)},set:{
                                if $0 { plan.tags.insert(code) } else { plan.tags.remove(code) }
                            }))
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.lookup(create ? "新增服务" : "编辑服务"))
        .disabled(saving)
        .toolbar {
            ToolbarItem(placement:.cancellationAction) {
                Button(L10n.text("取消")) { if plan == original { completed(false) } else { discard = true } }.disabled(saving)
            }
            ToolbarItem(placement:.confirmationAction) {
                Button(L10n.text("保存")) {
                    if plan.slots.isEmpty && !original.slots.isEmpty { verifyEmpty = true }
                    else { Task { await save() } }
                }.disabled(!loaded || saving || plan.code.isEmpty || (create && already.contains(plan.code)))
            }
        }
        .interactiveDismissDisabled(saving || plan != original)
        .confirmationDialog(L10n.text("放弃未保存修改？"),isPresented:$discard,titleVisibility:.visible) {
            Button(L10n.text("放弃修改"),role:.destructive) { completed(false) }
        }
        .confirmationDialog(L10n.text("确认清空所有开放时段？"),isPresented:$verifyEmpty,titleVisibility:.visible) {
            Button(L10n.text("清空并保存"),role:.destructive) { Task { await save() } }
        }
        .alert(L10n.text("中文已保存，英文排队失败。请打开英文管理重试。"), isPresented:$translationFailed) {
            Button(L10n.text("完成")) { completed(true) }
        }
        .task { await load() }
    }
    private func load() async {
        busy = true
        error = ""
        defer { busy = false }
        do {
            let choices = try await session.object("GET","/service-types")
            let tags = try await session.object("GET","/intentions/tags")
            catalog = choices["list"] as? [AdminRecord] ?? []
            intentions = tags["list"] as? [AdminRecord] ?? []
            if create {
                let response = try await session.object("GET",endpoint)
                already = Set((response["list"] as? [AdminRecord] ?? []).map { $0.firstText("serviceCode") })
            } else {
                plan = try await ServicePlan(session.object("GET",endpoint+"/"+TempleContract.segment(id)))
            }
            original = plan
            loaded = true
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    private func save() async {
        guard !saving, session.can("temple.services.write") else { return }
        saving = true
        defer { saving = false }
        do {
            let body = try plan.payload(create:create)
            let saved = try await session.object(create ? "POST":"PUT",create ? endpoint : endpoint+"/"+TempleContract.segment(id),body:body)
            original = plan
            let key = TempleContract.segment(create ? saved.identifier : id)
            if await session.queueEnglish("temple-service",key) { completed(true) }
            else { translationFailed = true }
        } catch { self.error = error.localizedDescription }
    }
}

private struct TempleSlotEditor:View {
    @Binding var slot:TempleSlot
    let remove:() -> Void
    private func clock(_ title:String,_ value:Binding<String>,end:Bool=false) -> some View {
        var choices = Array(end ? ServicePlan.clock.dropFirst() : ServicePlan.clock.dropLast(2))
        if !choices.contains(value.wrappedValue) { choices.append(value.wrappedValue); choices.sort() }
        return Picker(L10n.lookup(title),selection:value) {
            ForEach(choices,id:\.self) { Text($0).tag($0) }
        }.pickerStyle(.menu).monospacedDigit()
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                TextField(L10n.text("时段名称"),text:$slot.label)
                Spacer()
                Toggle(L10n.text("启用时段"),isOn:$slot.enabled).labelsHidden().toggleStyle(.switch)
            }
            HStack {
                clock("开始", $slot.start).labelsHidden()
                Text("–")
                clock("结束",$slot.end,end:true).labelsHidden()
                Spacer()
                Button(role:.destructive,action:remove) { Label(L10n.text("删除时段"),systemImage:"trash") }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            Stepper(L10n.text("名额 \(slot.capacity) 人"),value:$slot.capacity,in:1...999)
            Picker(L10n.text("参与方式"),selection:$slot.mode) {
                Text(L10n.text("未设置")).tag("")
                Text(L10n.text("到场")).tag("onsite")
                Text(L10n.text("代办")).tag("proxy")
            }.pickerStyle(.segmented).labelsHidden()
        }.padding(.vertical,8)
    }
}
