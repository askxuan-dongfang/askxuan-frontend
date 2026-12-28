import SwiftUI

struct TemplePicture: View {
    let url: URL
    let title: String
    var height: CGFloat = 130
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var catalogPhoto: String? {
        let name = url.deletingPathExtension().lastPathComponent
        guard url.path == "/assets/" + name + ".jpg",
              ["product-xiaoyezitan", "product-xiaoyezitan-2", "product-xingyueputi"].contains(name),
              url.query == nil else { return nil }
        return name
    }

    @ViewBuilder private func preview(large: Bool) -> some View {
        if let catalogPhoto {
            Image(catalogPhoto).resizable().scaledToFit()
        } else {
            AsyncImage(url: url, transaction: Transaction(animation: reduced ? nil : .easeOut(duration: 0.18))) { phase in
                if let image = phase.image { image.resizable().scaledToFit() }
                else if phase.error != nil {
                    if large { ContentUnavailableView(L10n.text("图片无法访问"), systemImage: "photo") }
                    else { Image(systemName: "photo.badge.exclamationmark").accessibilityLabel(L10n.text("图片无法访问")) }
                } else { ProgressView() }
            }
        }
    }

    var body: some View {
        Button { expanded = true } label: {
            preview(large: false)
            .frame(maxWidth: .infinity).frame(height: height)
            .background(Color("Jade").opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain).accessibilityLabel(L10n.lookup(title))
        .sheet(isPresented: $expanded) {
            NavigationStack {
                preview(large: true).padding().navigationTitle(L10n.lookup(title)).toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button(L10n.text("完成")) { expanded = false } }
                }
            }.managementSheet()
        }
    }
}

struct TempleProfile: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var original: AdminRecord = [:]
    @State private var form: AdminRecord = [:]
    @State private var beliefs: [AdminRecord] = []
    @State private var busy = false
    @State private var error = ""
    @State private var notice = ""
    @State private var discard = false
    private let keys = ["id","name","region","type","beliefCode","sect","address","coverImage","description"]
    private var dirty: Bool { keys.contains { form.firstText($0) != original.firstText($0) } }
    private var editable: Bool { session.can("temple.profile.write") }

    var body: some View {
        Form {
            TempleFeedback(loading: busy, notice: notice, error: error) { refresh() }
            if !original.isEmpty {
                Section {
                    TextField(L10n.text("寺院名称"), text: $form.text("name"))
                    TextField(L10n.text("所在地区"), text: $form.text("region"))
                    TextField(L10n.text("详细地址"), text: $form.text("address"), axis: .vertical)
                    Picker(L10n.text("一级流派"), selection: $form.text("beliefCode")) {
                        Text(L10n.text("请选择")).tag("")
                        ForEach(beliefs, id: \.identifier) { row in
                            Text(L10n.lookup(row.firstText("name"))).tag(row.firstText("code"))
                        }
                        let existing = form.firstText("beliefCode")
                        if !existing.isEmpty && !beliefs.contains(where: { $0.firstText("code") == existing }) {
                            Text(AdminDisplay.value(existing, "beliefCode")).tag(existing)
                        }
                    }
                    TextField(L10n.text("具体宗派"), text: $form.text("sect"))
                    TextField(L10n.text("类型"), text: $form.text("type"))
                    TextField(L10n.text("寺院简介"), text: $form.text("description"), axis: .vertical).lineLimit(3...7)
                    let count = form.firstText("description").unicodeScalars.count
                    Text("\(count) / 500").font(.caption).foregroundStyle(count > 500 ? Color.red : .secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }.disabled(!editable)
                Section(L10n.text("封面图片")) {
                    if editable { CommerceImageInput(session: session, label: "封面图片", value: $form.text("coverImage")) }
                    if let url = CommerceImageInput.image(form.firstText("coverImage"), origin: session.origin) {
                        TemplePicture(url: url, title: "封面图片", height: 180)
                    }
                }
                Section(L10n.text("机构状态")) {
                    let auth = original.firstText("authStatus")
                    LabeledContent(L10n.text("认证状态"), value: L10n.lookup(["certified":"已认证", "pending":"待审核",
                        "legacy_unknown":"历史认证待核对"][auth] ?? (auth.isEmpty ? "状态资料待同步，请刷新" : auth)))
                    LabeledContent(L10n.text("上架状态"), value: AdminDisplay.value(original["shelfStatus"], "shelfStatus"))
                    LabeledContent(L10n.text("平台状态"), value: AdminDisplay.value(original["platformStatus"], "platformStatus"))
                    LabeledContent(L10n.text("寺院评分"), value: original.firstText("rating"))
                    if original.firstText("shelfStatus") == "off_shelf" {
                        Text(L10n.text("已下架，暂停新预约。已有订单仍需处理，修改资料不会自动上架。")).font(.callout)
                    }
                }
                if editable {
                    if let problem { Text(L10n.lookup(problem)).foregroundStyle(.red) }
                    Button(L10n.text("保存修改")) { Task { await save() } }
                        .managementTab(selected: true).disabled(!dirty || problem != nil)
                        .accessibilityIdentifier("temple.profile.save")
                    CommerceEnglish(session: session, kind: "temple", id: TempleContract.segment(original.identifier))
                }
            }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden).disabled(busy)
        .task(id: navigation.revision) { if dirty { discard = true } else { await load() } }
        .confirmationDialog(L10n.text("放弃修改并重新加载？"), isPresented: $discard, titleVisibility: .visible) {
            Button(L10n.text("重新加载"), role: .destructive) { Task { await load() } }
        }
    }

    private var problem: String? {
        if ["name","beliefCode","sect"].contains(where: { form.firstText($0).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return "请填写名称、一级流派和具体宗派"
        }
        if form.firstText("description").unicodeScalars.count > 500 { return "寺院简介最多 500 字" }
        if ["region","type","address","coverImage","description"].contains(where: {
            !original.firstText($0).isEmpty && form.firstText($0).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) { return "已有地区、类型、地址、封面和简介仅支持替换，暂不能清空" }
        return nil
    }

    private func refresh() {
        if dirty { discard = true } else { Task { await load() } }
    }

    private func load() async {
        busy = true
        defer { if !Task.isCancelled { busy = false } }
        do {
            let row = try await session.object("GET", TempleContract.profile)
            let catalog = try await session.object("GET", "/beliefs")
            try Task.checkCancellation()
            beliefs = try TempleContract.list(catalog)
            original = row
            form = row
            error = ""
            notice = ""
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func save() async {
        guard !busy, editable, problem == nil else { return }
        busy = true
        defer { busy = false }
        do {
            let payload = Dictionary(uniqueKeysWithValues: keys.map { ($0, form.firstText($0)) })
            let saved = try await session.object("PUT", TempleContract.profile, body: payload)
            original = saved
            form = saved
            error = ""
            notice = await session.queueEnglish("temple", TempleContract.segment(saved.identifier))
                ? "寺院信息已保存" : "中文已保存，英文排队失败。请打开英文管理重试。"
        } catch { self.error = error.localizedDescription; notice = "" }
    }
}

struct TempleGallery: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var rows: [AdminRecord] = []
    @State private var url = ""
    @State private var kind = "detail"
    @State private var sort = 0
    @State private var confirm: String?
    @State private var adding = false
    @State private var ready = false
    @State private var busy = false
    @State private var error = ""
    @State private var saveError = ""
    @State private var notice = ""
    private var editable: Bool { session.can("temple.profile.write") }
    private let labels = ["detail":"详情图","hero":"头图","cover":"封面"]
    private func remaining(_ type: String) -> Int {
        (type == "detail" ? 9 : 1) - rows.filter { $0.firstText("type") == type }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TempleFeedback(loading: busy, notice: notice, error: error) { navigation.revision += 1 }
                if editable && ready {
                    Button {
                        url = ""
                        kind = ["detail","hero","cover"].first { remaining($0) > 0 } ?? "detail"
                        sort = min(99, rows.count + 1)
                        saveError = ""
                        adding = true
                    } label: { Label(L10n.text("上传图片"), systemImage: "photo.badge.plus") }
                        .managementTab(selected: true).disabled(busy || !labels.keys.contains { remaining($0) > 0 })
                    Text(L10n.text("封面、头图各 1 张，详情图最多 9 张。")).font(.callout).foregroundStyle(.secondary)
                }
                if ready && rows.isEmpty { ContentUnavailableView(L10n.text("暂无图册图片"), systemImage: "photo.on.rectangle") }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 16)], spacing: 20) {
                    ForEach(rows, id: \.identifier) { row in
                        let name = labels[row.firstText("type")] ?? row.firstText("type")
                        VStack {
                            if let link = CommerceImageInput.image(row.firstText("url"), origin: session.origin) {
                                TemplePicture(url: link, title: name, height: 165)
                            } else { Text(L10n.text("图片无法访问")) }
                            HStack {
                                Text(L10n.lookup(name)).font(.headline)
                                Text(L10n.text("排序 \(row.firstText("sort"))")).foregroundStyle(.secondary)
                                Spacer()
                                if editable {
                                    Button(role: .destructive) { confirm = row.identifier } label: {
                                        Label(L10n.text("删除图片"), systemImage: "trash")
                                    }.labelStyle(.iconOnly).managementTab(selected: false).disabled(busy)
                                }
                            }.frame(minHeight: 44)
                        }
                    }
                }
            }.padding(18)
        }
        .task(id: navigation.revision) { await load() }.refreshable { await load() }
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: rows.map(\.identifier))
        .confirmationDialog(L10n.text("删除后信众将不再看到这张图片，确认继续？"),
                            isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible, presenting: confirm) { id in
            Button(L10n.text("删除图片"), role: .destructive) { Task { await save(removing: id) } }
        }
        .sheet(isPresented: $adding) {
            NavigationStack {
                Form {
                    CommerceImageInput(session: session, label: "图片", value: $url)
                    Picker(L10n.text("展示类型"), selection: $kind) {
                        ForEach(["detail","hero","cover"], id: \.self) { type in
                            Text(L10n.lookup(labels[type] ?? type)).tag(type).disabled(remaining(type) < 1)
                        }
                    }
                    Stepper(L10n.text("排序 \(sort)"), value: $sort, in: 0...99)
                    TempleFeedback(loading: busy, error: saveError)
                }
                .formStyle(.grouped).disabled(busy).navigationTitle(L10n.text("上传寺院图片"))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(L10n.text("取消")) { adding = false }.disabled(busy) }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.text("加入图册")) { Task { await save() } }
                            .disabled(busy || remaining(kind) < 1 || CommerceImageInput.image(url, origin: session.origin) == nil)
                    }
                }
            }.managementSheet().interactiveDismissDisabled(busy)
        }
    }

    private func load() async {
        busy = true
        defer { if !Task.isCancelled { busy = false } }
        do {
            let data = try await session.object("GET", TempleContract.gallery)
            try Task.checkCancellation()
            rows = try TempleContract.list(data)
            ready = true
            error = ""
        } catch { if !Task.isCancelled { self.error = error.localizedDescription; ready = false } }
    }

    private func save(removing id: String? = nil) async {
        guard editable, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            if let id {
                _ = try await session.request("DELETE", TempleContract.gallery + "/" + TempleContract.segment(id))
                notice = "图片已删除"
            } else {
                _ = try await session.request("POST", TempleContract.gallery, body: ["url":url, "type":kind, "sort":sort] as AdminRecord)
                adding = false
                notice = "图片已加入寺院图册"
            }
            await load()
        } catch {
            if adding { saveError = error.localizedDescription }
            else { self.error = error.localizedDescription }
        }
    }
}

struct TempleMasterEditor: View {
    @ObservedObject var session: AdminSession
    let id: String
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var draft = TempleMasterDraft()
    @State private var original = TempleMasterDraft()
    @State private var catalog: [TempleTag] = []
    @State private var skill = ""
    @State private var ready = false
    @State private var saving = false
    @State private var error = ""
    @State private var tagError = ""
    @State private var discard = false
    @State private var translationFailed = false
    private var create: Bool { id.isEmpty }
    private var dirty: Bool { draft != original || !skill.isEmpty }
    private var choices: [TempleTag] { catalog.filter { $0.belief == draft.belief || draft.codes.contains($0.id) } }
    private var conflict: Bool {
        draft.codes.contains { code in !catalog.contains { $0.id == code && $0.enabled && $0.belief == draft.belief } }
    }

    var body: some View {
        Form {
            if !ready || !error.isEmpty {
                TempleFeedback(loading: !ready && error.isEmpty, error: error, retry: ready ? nil : { Task { await load() } })
            }
            if ready {
                Section {
                    TextField(L10n.text("法号"), text: $draft.name)
                    TextField(L10n.text("俗名"), text: $draft.layName)
                    TextField(L10n.text("职位"), text: $draft.position)
                    CommerceImageInput(session: session, label: "头像", value: $draft.avatar)
                    if !create { CommerceEnglish(session: session, kind: "master", id: TempleContract.segment(id)) }
                }
                affiliation
                Section(L10n.text("擅长领域")) {
                    ForEach(draft.specialties, id: \.self) { item in
                        HStack {
                            Text(item)
                            Spacer()
                            Button(role: .destructive) { draft.specialties.removeAll { $0 == item } } label: {
                                Label(L10n.text("移除"), systemImage: "minus.circle")
                            }.buttonStyle(.borderless).labelStyle(.iconOnly)
                        }
                    }
                    HStack {
                        TextField(L10n.text("添加擅长领域"), text: $skill).onSubmit { addSkill() }
                        Button(L10n.text("添加")) { addSkill() }.buttonStyle(.bordered).disabled(skill.isEmpty)
                    }
                }
            }
        }
        .formStyle(.grouped).disabled(saving)
        .navigationTitle(L10n.lookup(create ? "新增法师" : "编辑法师"))
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: draft.specialties)
        .interactiveDismissDisabled(dirty || saving)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(L10n.text("取消")) { if dirty { discard = true } else { close() } }.disabled(saving)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(L10n.text("保存")) { Task { await save() } }
                    .disabled(saving || !ready || (create && (conflict || draft.codes.isEmpty || !tagError.isEmpty)))
                    .accessibilityIdentifier("temple.master.save")
            }
        }
        .task { if !ready { await load() } }
        .confirmationDialog(L10n.text("放弃未保存修改？"), isPresented: $discard, titleVisibility: .visible) {
            Button(L10n.text("放弃修改"), role: .destructive, action: close)
        }
        .alert(L10n.text("中文已保存，英文排队失败。请打开英文管理重试。"), isPresented: $translationFailed) {
            Button(L10n.text("完成"), action: close)
        }
    }

    private var affiliation: some View {
        Section {
            if create {
                Picker(L10n.text("主信仰"), selection: $draft.belief) {
                    ForEach(TempleContract.beliefs, id: \.self) { belief in
                        Text(AdminDisplay.value(belief, "beliefCode")).tag(belief)
                    }
                }
                ForEach(choices) { item in
                    let selected = draft.codes.contains(item.id)
                    Toggle(L10n.lookup(item.title), isOn: Binding(get: { draft.codes.contains(item.id) }, set: { enabled in
                        if enabled { draft.codes.append(item.id) } else { draft.codes.removeAll { $0 == item.id } }
                    })).disabled(!selected && (!item.enabled || draft.codes.count >= 12))
                }
                if conflict { Text(L10n.text("已有选择与当前主信仰或有效目录不一致。请核对后调整。")).foregroundStyle(.orange) }
            } else {
                LabeledContent(L10n.text("主信仰"), value: AdminDisplay.value(draft.belief, "beliefCode"))
                ForEach(draft.codes, id: \.self) { code in
                    Text(L10n.lookup(catalog.first { $0.id == code }?.title ?? code))
                }
                Text(L10n.text("标准宗派和信俗关联由平台维护。")).font(.callout).foregroundStyle(.secondary)
            }
            if !tagError.isEmpty { TempleFeedback(error: tagError) { Task { await loadTags() } } }
            TextField(L10n.text("宗派补充说明（可选）"), text: $draft.sect)
        } header: {
            Text(L10n.text("标准宗派 / 信俗"))
            if create { Text("\(draft.codes.count) / 12").monospacedDigit() }
        }
    }

    private func addSkill() {
        let value = skill.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty && !draft.specialties.contains(value) { draft.specialties.append(value) }
        skill = ""
    }

    private func loadTags() async {
        do {
            let response = try await session.object("GET", "/beliefs/directory-tags")
            catalog = try TempleContract.list(response).compactMap(TempleTag.init)
            tagError = ""
        } catch { if !Task.isCancelled { tagError = error.localizedDescription } }
    }

    private func load() async {
        error = ""
        do {
            if !create {
                let row = try await session.object("GET", TempleList.masters.endpoint + "/" + TempleContract.segment(id))
                draft = TempleMasterDraft(row)
            }
            original = draft
            await loadTags()
            ready = true
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func save() async {
        guard !saving, session.can("temple.people.write") else { return }
        saving = true
        defer { saving = false }
        do {
            addSkill()
            let body = try draft.payload(create: create, temple: session.templeID, organization: session.organization, catalog: catalog)
            let path = TempleList.masters.endpoint + (create ? "" : "/" + TempleContract.segment(id))
            let saved = try await session.object(create ? "POST" : "PUT", path, body: body)
            original = draft
            let key = TempleContract.segment(create ? saved.identifier : id)
            if await session.queueEnglish("master", key) { close() }
            else { translationFailed = true }
        } catch { self.error = error.localizedDescription }
    }
}

struct TempleAccounts: View {
    @ObservedObject var session: AdminSession
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var accounts: [AdminRecord] = []
    @State private var candidates: [AdminRecord] = []
    @State private var master = ""
    @State private var username = ""
    @State private var email = ""
    @State private var search = ""
    @State private var busy = false
    @State private var ready = false
    @State private var notice = ""
    @State private var error = ""
    @State private var selected: AdminRecord?
    private var canManage: Bool { session.roles.contains("temple_admin") && session.can("temple.team.manage") }
    private var filtered: [AdminRecord] {
        candidates.filter { $0.firstText("code") == master || search.isEmpty ||
            [$0.firstText("name"), $0.firstText("code")].joined().localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        if canManage {
            Form {
                TempleFeedback(loading: busy, notice: notice, error: error) { navigation.revision += 1 }
                if ready {
                    Section {
                        if candidates.isEmpty {
                            Text(L10n.text("暂无已认证且未分配账号的法师")).foregroundStyle(.secondary)
                        } else {
                            TextField(L10n.text("查找法师或编号"), text: $search)
                            Picker(L10n.text("选择本寺法师"), selection: $master) {
                                Text(L10n.text("请选择")).tag("")
                                ForEach(filtered, id: \.identifier) { item in
                                    Text(item.firstText("name") + " · " + item.firstText("code")).tag(item.firstText("code"))
                                }
                            }
                            TextField(L10n.text("本人邮箱"), text: $email).autocorrectionDisabled()
                                #if os(iOS)
                                .keyboardType(.emailAddress).textInputAutocapitalization(.never)
                                #endif
                            TextField(L10n.text("登录用户名"), text: $username).autocorrectionDisabled()
                                #if os(iOS)
                                .textInputAutocapitalization(.never)
                                #endif
                            Button(L10n.text("分配账号")) { Task { await save() } }
                                .managementTab(selected: true).disabled(master.isEmpty || username.isEmpty || email.isEmpty)
                                .accessibilityIdentifier("temple.account.assign")
                        }
                    } footer: {
                        Text(L10n.text("用户名为 4–32 位小写字母、数字或下划线，以字母开头。法师本人需验证邮箱并设置密码。"))
                    }
                    Section(L10n.text("已分配账号")) {
                        if accounts.isEmpty { Text(L10n.text("暂无记录")).foregroundStyle(.secondary) }
                        ForEach(accounts, id: \.identifier) { item in account(item) }
                    }
                }
            }
            .formStyle(.grouped).scrollContentBackground(.hidden).disabled(busy)
            .task(id: navigation.revision) { await load() }
            .confirmationDialog(L10n.text("确认变更法师账号？"),
                                isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
                                titleVisibility: .visible, presenting: selected) { row in
                let restore = row.firstText("status") == "revoked"
                Button(L10n.lookup(restore ? "恢复账号" : "停用账号"), role: restore ? nil : .destructive) {
                    Task { await save(change: row) }
                }
            } message: { row in
                Text(row.firstText("username") + "\n" + L10n.lookup(row.firstText("status") == "revoked"
                   ? "恢复后，已激活账号可重新登录。未激活账号仍需本人验证邮箱并设置密码。"
                   : "停用后，已有登录会话将失效。法师档案和订单会保留。"))
            }
        } else {
            ContentUnavailableView(L10n.text("仅寺院管理员可分配账号"), systemImage: "lock")
        }
    }

    private func account(_ row: AdminRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(row.firstText("username")).font(.headline)
                Spacer()
                let status = row.firstText("status")
                Text(L10n.lookup(["pending":"待本人激活","activated":"已激活","revoked":"已停用"][status] ?? status))
                    .foregroundStyle(.secondary)
            }
            LabeledContent(L10n.text("法师编号"), value: row.firstText("masterCode"))
            LabeledContent(L10n.text("激活邮箱"), value: row.firstText("email"))
            LabeledContent(L10n.text("账号状态"), value: AdminDisplay.value(row["accountStatus"], "status"))
            if row["platformDisabled"] as? Bool == true {
                Text(L10n.text("平台已停用，请联系平台核对。")).foregroundStyle(.orange)
            }
            if let action = TempleContract.accountChange(row) {
                Button(L10n.lookup(action == "restore" ? "恢复账号" : "停用账号"),
                       role: action == "restore" ? nil : .destructive) { selected = row }.buttonStyle(.bordered)
            }
        }.padding(.vertical, 7)
    }

    private func load() async {
        busy = true
        defer { if !Task.isCancelled { busy = false } }
        do {
            let response = try await session.object("GET", TempleContract.accounts)
            let available = try await session.object("GET", TempleContract.accounts + "/candidates")
            try Task.checkCancellation()
            accounts = try TempleContract.list(response)
            candidates = try TempleContract.list(available)
            if !candidates.contains(where: { $0.firstText("code") == master }) { master = "" }
            ready = true
            error = ""
        } catch { if !Task.isCancelled { ready = false; self.error = error.localizedDescription } }
    }

    private func save(change: AdminRecord? = nil) async {
        guard !busy, canManage else { return }
        busy = true
        notice = ""
        defer { busy = false }
        do {
            if let change, let action = TempleContract.accountChange(change), let id = change["id"] as? Int {
                _ = try await session.request("POST", TempleContract.accounts + "/" + action, body: ["id":id])
                notice = action == "restore" ? "账号已恢复" : "账号已停用"
            } else if change == nil {
                let body = try TempleContract.invite(master: master, candidates: candidates, username: username, email: email)
                _ = try await session.request("POST", TempleContract.accounts, body: body)
                master = ""
                username = ""
                email = ""
                search = ""
                notice = "已分配账号。请通知本人前往大师端，选择“寺院分配账号激活”，验证邮箱并设置密码。"
            }
            await load()
        } catch { self.error = error.localizedDescription }
    }
}
