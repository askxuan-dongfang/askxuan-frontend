import SwiftUI

private struct StaffAccount: Identifiable, Decodable {
    let id: Int
    let account, name, status: String
    let roleId: Int
    let roleName, roleCode, authzScope: String?
    let templeId, masterId: String?
    let shopId: Int?
    let createTime, lastLoginTime: String?
    let platformDisabled: Bool?

    var held: Bool { platformDisabled == true }
    var statusAction: String { L10n.lookup(held ? "解除平台停用" : "平台停用") }
}

private struct AccountDetails: Decodable {
    struct Identity: Decodable {
        let email, activationStatus, verifiedAt, invitationEmail, credentialState: String?
        let emailVerified, canResetPassword: Bool?
        var label: String {
            if activationStatus == "pending" || credentialState == "pending_activation" { return "待本人激活" }
            if credentialState == "verified_email" && emailVerified == true { return "已验证邮箱" }
            return credentialState == "legacy_password" ? "原有密码账号" : "认证资料待核对"
        }
    }

    struct Subject: Decodable {
        let id, type, name: String
        let status, authStatus, shelfStatus, platformStatus: String?
    }

    let account: StaffAccount
    let identity: Identity
    let bindings: [Subject]
    let blockedReasons: [String]
    let loginAllowed: Bool
}

private struct StaffRole: Identifiable, Decodable {
    let id: Int
    let name, code: String
    let description: String?
    let editable: Bool
}

private struct Capability: Identifiable, Decodable {
    let code, name: String
    let assignable: Bool
    var id: String { code }
}

private struct Assignment: Identifiable, Decodable {
    let id: String
    let name, dharmaName, templeName, authStatus, platformStatus: String?
    var title: String { dharmaName ?? name ?? id }
}

private struct Results<Row: Decodable>: Decodable {
    let list: [Row]
    let total: Int?
}

private extension AdminSession {
    func staffRecord<Value: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> Value {
        let data = try await request("GET", path, query: query)
        guard JSONSerialization.isValidJSONObject(data) else { throw AdminIssue("账号资料不完整") }
        return try JSONDecoder().decode(Value.self, from: JSONSerialization.data(withJSONObject: data))
    }

    func assignments(_ resource: String) async throws -> [Assignment] {
        var rows = [Assignment]()
        var seen = Set<String>()
        var page = 1
        while true {
            let result: Results<Assignment> = try await staffRecord("/admin/platform/" + resource, query: ["page": String(page), "size":"100"])
            for row in result.list {
                guard seen.insert(row.id).inserted else { throw AdminIssue("主体目录分页重复，请重试") }
                rows.append(row)
            }
            if rows.count >= (result.total ?? rows.count) { return rows }
            guard !result.list.isEmpty else { throw AdminIssue("主体目录分页不完整，请重试") }
            page += 1
        }
    }
}

struct AdminUsersView: View {
    @ObservedObject var session: AdminSession
    let path: String
    @EnvironmentObject private var navigation: AdminNavigation
    @State private var keyword = ""
    @State private var subject=[String:String]()
    @State private var appliedLink=false
    @State private var status = ""
    @State private var role = 0
    @State private var page = 1
    @State private var size = 20
    @State private var total = 0
    @State private var accounts = [StaffAccount]()
    @State private var details: AccountDetails?
    @State private var roles = [StaffRole]()
    @State private var permissions = [Capability]()
    @State private var temples = [Assignment]()
    @State private var masters = [Assignment]()
    @State private var editing: Editor?
    @State private var pending: StatusChange?
    @State private var busy = false
    @State private var failure = ""
    @State private var dependencyError = false
    @State private var notice = ""

    private enum Editor: Identifiable {
        case account(StaffAccount?), role(StaffRole?), permissions(StaffRole)
        var id: String {
            switch self {
            case .account(let row): "account-\(row?.id ?? 0)"
            case .role(let row): "role-\(row?.id ?? 0)"
            case .permissions(let row): "permissions-\(row.id)"
            }
        }
    }

    private struct StatusChange: Identifiable {
        let account: StaffAccount
        var revoke = false
        var id: Int { account.id }
        var title: String { revoke ? L10n.text("撤销全部会话") : account.statusAction }
        var explanation: String {
            if revoke { return L10n.text("将使此账号所有已登录端退出。账号状态和密码不变，本人可重新登录。") }
            return account.held ? L10n.text("解除平台停用后，待本人激活或寺院停用状态保留；旧会话不会恢复。") :
                L10n.text("停用后旧会话立即失效，业务资料和订单保留。")
        }
    }

    var body: some View {
        List {
            if !failure.isEmpty {
                Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                Button(L10n.text("重新加载")) { Task { await reload() } }
            } else if !notice.isEmpty {
                Label(notice, systemImage: "checkmark.circle").foregroundStyle(Color("Jade"))
            }
            if dependencyError {
                Label(L10n.text("部分账号关联信息加载失败"), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                Button(L10n.text("重试")) { Task { await reload() } }
            }
            if path == "/settings/role" { roleList }
            else if path == "/settings/account" { accountList }
            else if let details { accountDetail(details) }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .background(Color("Paper"))
        .overlay { if busy { ProgressView() } }
        .disabled(busy)
        .refreshable { await reload() }
        .task(id: navigation.revision) {
            if path=="/settings/account" && !appliedLink {
                let input=navigation.parameters(for:path)
                subject=input.filter { ["masterId","templeId"].contains($0.key) }
                keyword=input["keyword"] ?? ""
                appliedLink=true
            }
            await reload()
        }
        .sheet(item: $editing) { editor in
            NavigationStack {
                switch editor {
                case .account(let row):
                    AccountEditor(session: session, roles: roles, temples: temples, masters: masters, row: row, completion: saved)
                case .role(let row):
                    RoleEditor(session: session, row: row, completion: saved)
                case .permissions(let row):
                    AuthorizationEditor(session: session, role: row, catalog: permissions, completion: saved)
                }
            }.managementSheet()
        }
        .alert(pending?.title ?? "", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), presenting: pending) { change in
            Button(change.title, role: change.account.held && !change.revoke ? nil : .destructive) { apply(change) }
            Button(L10n.text("取消"), role: .cancel) {}
        } message: { change in
            Text(change.account.account + "\n" + change.explanation)
        }
    }

    @ViewBuilder private var roleList: some View {
        Section {
            Text(L10n.text("自定义角色默认无权限；授权变更后原会话立即失效"))
                .foregroundStyle(.secondary).font(.callout)
            Button(L10n.text("新建角色"), systemImage: "plus") { editing = .role(nil) }.managementTab(selected: true)
        }
        ForEach(roles) { item in
            VStack(alignment: .leading, spacing: 9) {
                LabeledContent(L10n.lookup(item.name), value: item.code).font(.headline)
                Text(item.editable ? L10n.text("自定义平台权限") : L10n.text("内置固定权限")).font(.callout)
                if let summary = item.description, !summary.isEmpty { Text(summary).foregroundStyle(.secondary) }
                HStack {
                    Button(L10n.text("编辑说明")) { editing = .role(item) }
                    Button(item.editable ? L10n.text("分配权限") : L10n.text("查看范围")) { editing = .permissions(item) }
                }.buttonStyle(.bordered)
            }.padding(.vertical, 6)
        }
    }

    @ViewBuilder private var accountList: some View {
        if !subject.isEmpty {
            LabeledContent(subject.values.sorted().joined(separator:" · ")) {
                Button(L10n.text("查看全部账号")) { subject=[:];search() }
            }
        }
        Section {
            HStack {
                TextField(L10n.text("账号或姓名"), text: $keyword).textFieldStyle(.roundedBorder).onSubmit(search)
                Button(L10n.text("查询"), systemImage: "magnifyingglass", action: search).buttonStyle(.bordered)
            }
            Picker(L10n.text("账号状态"), selection: $status) {
                Text(L10n.text("全部")).tag("")
                Text(L10n.text("已启用")).tag("enabled")
                Text(L10n.text("已停用")).tag("disabled")
            }.onChange(of: status) { search() }
            Picker(L10n.text("角色"), selection: $role) {
                Text(L10n.text("全部")).tag(0)
                ForEach(roles) { item in Text(L10n.lookup(item.name)).tag(item.id) }
            }.onChange(of: role) { search() }
            HStack {
                Button(L10n.text("新建账号"), systemImage: "plus") { editing = .account(nil) }
                    .managementTab(selected: true).disabled(roles.isEmpty)
                Spacer()
                Button(L10n.text("重置")) { keyword = ""; status = ""; role = 0; search() }
                    .buttonStyle(.bordered)
            }
        }
        Section(L10n.text("账号列表") + " · \(total)") {
            if accounts.isEmpty && !busy && failure.isEmpty {
                ContentUnavailableView(L10n.text("暂无账号"), systemImage: "person.crop.circle")
            }
            ForEach(accounts) { row in
                HStack {
                    NavigationLink(value: "/settings/accounts/\(row.id)") {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(row.name.isEmpty ? row.account : row.name).font(.headline)
                            Text(row.account + " · " + L10n.lookup(row.roleName ?? roles.first { $0.id == row.roleId }?.name ?? ""))
                            Text(bindingName(row)).foregroundStyle(.secondary)
                            Text(row.held ? L10n.text("平台停用") : L10n.lookup(row.status == "enabled" ? "已启用" : "已停用"))
                                .foregroundStyle(row.held ? .orange : Color("Jade"))
                            Text(row.lastLoginTime?.isEmpty == false ? L10n.text("最近登录 ") + (row.lastLoginTime ?? "") : L10n.text("尚未登录"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .font(.callout).padding(.vertical, 6)
                    }
                    Menu {
                        Button(L10n.text("编辑")) { editing = .account(row) }.disabled(roles.isEmpty)
                        Button(row.statusAction, role: row.held ? nil : .destructive) { pending = StatusChange(account: row) }
                    } label: { Label(L10n.text("操作"), systemImage: "ellipsis.circle") }
                    .menuStyle(.borderlessButton).fixedSize()
                }
            }
        }
        if total > 0 {
            HStack {
                Button(L10n.text("上一页")) { page -= 1; loadPage() }.disabled(page <= 1)
                Spacer()
                Text("\(page) / \((total + size - 1) / size)").monospacedDigit()
                Spacer()
                Button(L10n.text("下一页")) { page += 1; loadPage() }.disabled(page * size >= total)
            }.buttonStyle(.borderless)
            Picker(L10n.text("每页条数"), selection: $size) {
                ForEach([10, 20, 50, 100], id: \.self) { Text(String($0)).tag($0) }
            }.onChange(of: size) { search() }
        }
    }

    private func bindingName(_ row: StaffAccount) -> String {
        if let id = row.masterId, !id.isEmpty { return masters.first { $0.id == id }?.title ?? id }
        if let id = row.templeId, !id.isEmpty { return temples.first { $0.id == id }?.title ?? id }
        if let id = row.shopId, id > 0 { return L10n.text("商铺") + " \(id)" }
        return roles.first { $0.id == row.roleId }?.editable == true ? L10n.text("按角色分配的平台权限") : L10n.text("全平台")
    }

    @ViewBuilder private func accountDetail(_ detail: AccountDetails) -> some View {
        let row = detail.account
        Section(row.name) {
            LabeledContent(L10n.text("登录账号"), value: "\(row.account) · #\(row.id)")
            LabeledContent(L10n.text("角色"), value: L10n.lookup(row.roleName ?? row.roleCode ?? "未设置"))
            LabeledContent(L10n.text("权限范围"), value: L10n.lookup(["platform":"平台管理", "temple":"寺院管理", "master":"大师工作台", "shop":"商城运营", "applicant":"入驻申请"][row.authzScope ?? ""] ?? "权限范围待核对"))
            LabeledContent(L10n.text("注册时间"), value: row.createTime ?? "—")
            LabeledContent(L10n.text("最近登录"), value: row.lastLoginTime ?? "—")
            Label(detail.loginAllowed ? L10n.text("允许登录") : L10n.text("当前不可登录"),
                  systemImage: detail.loginAllowed ? "checkmark.circle" : "lock")
            ForEach(detail.blockedReasons, id: \.self) { Text(L10n.lookup($0)).foregroundStyle(.secondary) }
            Button(L10n.text("编辑角色与归属")) { editing = .account(row) }.disabled(roles.isEmpty)
            Button(row.statusAction, role: row.held ? nil : .destructive) { pending = StatusChange(account: row) }
            Button(L10n.text("撤销全部会话"), role: .destructive) { pending = StatusChange(account: row, revoke: true) }
        }
        let identity = detail.identity
        Section(L10n.text("认证与激活")) {
            LabeledContent(L10n.text("凭据状态"), value: L10n.lookup(identity.label))
            LabeledContent(L10n.text("本人邮箱"), value: identity.email.flatMap { $0.isEmpty ? nil : $0 } ?? L10n.text("未绑定"))
            if let at = identity.verifiedAt, !at.isEmpty { LabeledContent(L10n.text("验证时间"), value: at) }
            if let invitation = identity.invitationEmail, !invitation.isEmpty { LabeledContent(L10n.text("邀请邮箱"), value: invitation) }
            if let state = identity.activationStatus, let title = ["pending":"待本人激活", "activated":"已激活", "revoked":"已停用"][state] {
                LabeledContent(L10n.text("激活状态"), value: L10n.lookup(title))
            }
            Text(L10n.lookup(identity.activationStatus == "pending" ? "由本人前往大师端激活，验证邀请邮箱并设置密码。" :
                identity.canResetPassword == true && identity.emailVerified == true ? "本人可在登录页通过已验证邮箱找回密码。" :
                    "未绑定已验证邮箱，当前不能通过邮箱找回；请由平台核验本人身份。"))
                .font(.footnote).foregroundStyle(.secondary)
        }
        Section(L10n.text("业务身份关联")) {
            if detail.bindings.isEmpty { Text(L10n.text("此账号按平台角色工作，没有寺院、大师或商铺归属。")) }
            ForEach(detail.bindings.indices, id: \.self) { index in
                let item = detail.bindings[index]
                VStack(alignment: .leading, spacing: 6) {
                    Text((item.name.isEmpty ? item.id : item.name) + " · " + L10n.lookup(["temple":"寺院", "master":"大师", "shop":"商铺"][item.type] ?? item.type))
                    Text([item.status, item.authStatus, item.shelfStatus, item.platformStatus].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                    if item.type == "temple" || item.type == "master" {
                        NavigationLink(L10n.text("查看主体"), value: "/\(item.type)/detail/\(item.id)")
                    }
                }
            }
        }
    }

    private func search() { page = 1; loadPage() }
    private func loadPage() { Task { await reload(dependencies: false) } }

    private func reload(dependencies: Bool = true) async {
        guard !busy else { return }
        busy = true
        failure = ""
        defer { busy = false }
        do {
            if path == "/settings/role" {
                let rows: Results<StaffRole> = try await session.staffRecord("/admin/auth/roles")
                let grants: Results<Capability> = try await session.staffRecord("/admin/auth/permissions")
                roles = rows.list
                permissions = grants.list
                return
            }
            if path == "/settings/account" {
                let query = ["page": String(page), "size": String(size), "keyword": keyword,
                             "status": status, "roleId": role == 0 ? "" : String(role)].filter { !$0.value.isEmpty }
                let rows: Results<StaffAccount> = try await session.staffRecord("/admin/auth/accounts", query:query.merging(subject){ _,last in last })
                accounts = rows.list
                total = rows.total ?? accounts.count
            } else {
                guard let last = path.split(separator: "/").last, let id = Int(last), id > 0 else { throw AdminIssue("账号编号无效") }
                details = try await session.staffRecord("/admin/auth/accounts/\(id)")
            }
            if dependencies {
                let records: Results<StaffRole>? = try? await session.staffRecord("/admin/auth/roles")
                let organizations = try? await session.assignments("temples")
                let tutors = try? await session.assignments("masters")
                dependencyError = records == nil || organizations == nil || tutors == nil
                roles = records?.list ?? []
                temples = organizations ?? []
                masters = tutors ?? []
            }
        } catch {
            failure = error.localizedDescription
        }
    }

    private func saved(_ message: String) {
        editing = nil
        notice = L10n.lookup(message)
        Task { await reload() }
    }

    private func apply(_ change: StatusChange) {
        guard !busy else { return }
        let endpoint = "/admin/auth/accounts/\(change.id)"
        busy = true
        Task {
            do {
                if change.revoke {
                    _ = try await session.request("POST", endpoint + "/revoke-sessions")
                } else {
                    _ = try await session.request("PUT", endpoint + "/status", body: ["status": change.account.held ? "enabled" : "disabled"])
                }
                busy = false
                saved(change.revoke ? "旧会话已撤销" : "账号状态已更新")
            } catch {
                busy = false
                failure = error.localizedDescription
            }
        }
    }
}

private struct AccountEditor: View {
    @ObservedObject var session: AdminSession
    let roles: [StaffRole]
    let temples: [Assignment]
    let masters: [Assignment]
    let row: StaffAccount?
    let completion: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var account = ""
    @State private var password = ""
    @State private var name = ""
    @State private var role = 0
    @State private var subject = ""
    @State private var search = ""
    @State private var saving = false
    @State private var failure = ""

    private var code: String { roles.first { $0.id == role }?.code ?? "" }

    var body: some View {
        Form {
            Section {
                TextField(L10n.text("登录账号"), text: $account).disabled(row != nil)
                    .textContentType(.username).autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                if row == nil {
                    SecureField(L10n.text("初始密码"), text: $password).textContentType(.newPassword)
                }
                TextField(L10n.text("显示名称"), text: $name)
                Picker(L10n.text("角色"), selection: Binding(get: { role }, set: { role = $0; search = ""; subject = "" })) {
                    Text(L10n.text("请选择角色")).tag(0)
                    ForEach(roles) { Text(L10n.lookup($0.name)).tag($0.id) }
                }
            }
            if code == "shop_admin" {
                TextField(L10n.text("所属商铺"), text: $subject)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
            } else if code == "temple_admin" || code == "master" {
                let choices = code == "master" ? masters : temples
                Section(code == "master" ? L10n.text("所属法师") : L10n.text("所属寺院")) {
                    TextField(L10n.text("搜索"), text: $search)
                    ForEach(choices.filter { search.isEmpty || ($0.title + $0.id).localizedCaseInsensitiveContains(search) }) { item in
                        Button {
                            subject = item.id
                        } label: {
                            HStack {
                                Text(item.title + " · " + item.id)
                                if let temple = item.templeName, !temple.isEmpty { Text(temple).foregroundStyle(.secondary) }
                                Spacer()
                                if item.id == subject { Image(systemName: "checkmark") }
                            }.frame(minHeight: 34)
                        }
                        .disabled(code == "master" && (item.authStatus != "已认证" || item.platformStatus != "normal"))
                    }
                    if choices.isEmpty { Text(L10n.text("暂无可选项")).foregroundStyle(.secondary) }
                }
            }
            if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
        }
        .formStyle(.grouped)
        .disabled(saving)
        .navigationTitle(row == nil ? L10n.text("新建账号") : L10n.text("编辑账号"))
        .interactiveDismissDisabled(saving)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(saving) }
            ToolbarItem(placement: .confirmationAction) { Button(L10n.text("保存"), action: save).disabled(saving) }
        }
        .onAppear {
            guard let row else { return }
            account = row.account
            name = row.name
            role = row.roleId
            if code == "master" { subject = row.masterId ?? "" }
            if code == "temple_admin" { subject = row.templeId ?? "" }
            if code == "shop_admin" { subject = row.shopId.map(String.init) ?? "" }
        }
    }

    private func save() {
        guard !saving, !code.isEmpty, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              row != nil || (!account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty),
              code != "shop_admin" || (Int(subject) ?? 0) > 0,
              !["temple_admin","master"].contains(code) || !subject.isEmpty else {
            failure = L10n.text("请填写当前角色所需的完整信息")
            return
        }
        var payload: [String: Any] = ["name": name, "roleId": role,
                                    "templeId": code == "temple_admin" ? subject : "",
                                    "masterId": code == "master" ? subject : "",
                                    "shopId": code == "shop_admin" ? (Int(subject) ?? 0) : 0]
        if row == nil { payload["account"] = account; payload["password"] = password }
        saving = true
        Task {
            do {
                let path = "/admin/auth/accounts" + (row.map { "/\($0.id)" } ?? "")
                _ = try await session.request(row == nil ? "POST" : "PUT", path, body: payload)
                password = ""
                completion(row == nil ? "账号已创建" : "账号已更新")
            } catch {
                saving = false
                failure = error.localizedDescription
            }
        }
    }
}

private struct RoleEditor: View {
    @ObservedObject var session: AdminSession
    let row: StaffRole?
    let completion: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var code = ""
    @State private var summary = ""
    @State private var failure = ""
    @State private var saving = false

    var body: some View {
        Form {
            TextField(L10n.text("角色名称"), text: $name)
            TextField(L10n.text("角色编码"), text: $code)
                .disabled(row != nil).autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
            TextField(L10n.text("描述"), text: $summary, axis: .vertical).lineLimit(3...6)
            if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
        }
        .formStyle(.grouped)
        .disabled(saving)
        .interactiveDismissDisabled(saving)
        .navigationTitle(row == nil ? L10n.text("新建角色") : L10n.text("编辑角色"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(L10n.text("取消")) { dismiss() }.disabled(saving) }
            ToolbarItem(placement: .confirmationAction) { Button(L10n.text("保存"), action: save).disabled(saving) }
        }
        .onAppear {
            guard let row else { return }
            name = row.name
            code = row.code
            summary = row.description ?? ""
        }
    }

    private func save() {
        guard !saving, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 64, summary.count <= 255,
              row != nil || code.range(of: "^[a-z][a-z0-9_]{2,49}$", options: .regularExpression) != nil else {
            failure = L10n.text("请填写名称及有效的英文小写角色编码")
            return
        }
        var payload = ["name": name, "description": summary]
        if row == nil { payload["code"] = code }
        saving = true
        Task {
            do {
                let endpoint = "/admin/auth/roles" + (row.map { "/\($0.id)" } ?? "")
                _ = try await session.request(row == nil ? "POST" : "PUT", endpoint, body: payload)
                completion("角色已保存")
            } catch {
                saving = false
                failure = error.localizedDescription
            }
        }
    }
}

private struct AuthorizationEditor: View {
    @ObservedObject var session: AdminSession
    let role: StaffRole
    let catalog: [Capability]
    let completion: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var codes = Set<String>()
    @State private var revision = 0
    @State private var editable = false
    @State private var busy = false
    @State private var confirm = false
    @State private var failure = ""
    private var endpoint: String { "/admin/auth/roles/\(role.id)/permissions" }
    private var missingRead: Bool {
        codes.contains { $0.hasSuffix(".write") && !codes.contains(String($0.dropLast(6)) + ".read") }
    }

    var body: some View {
        Form {
            Section {
                if !failure.isEmpty {
                    Text(failure).foregroundStyle(.red)
                } else if editable {
                    Text(L10n.text("管理权限须同时具有对应查看权限。保存后该角色的账号需要重新登录。"))
                        .foregroundStyle(missingRead ? .orange : .secondary)
                } else if !busy {
                    Text(L10n.text("内置角色保留原有业务范围，不通过平台权限矩阵修改；敏感模块仅超级管理员可用。"))
                }
                Button(L10n.text("重新加载")) { Task { await load() } }
            }
            Section {
                ForEach(catalog) { item in
                    Toggle(isOn: Binding(get: { codes.contains(item.id) }, set: { enabled in
                        if enabled { codes.insert(item.id) } else { codes.remove(item.id) }
                    })) {
                        VStack(alignment: .leading) {
                            Text(L10n.lookup(item.name))
                            Text(item.id).font(.caption).foregroundStyle(.secondary)
                        }
                    }.disabled(!editable || !item.assignable || !failure.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .navigationTitle(L10n.text("角色权限") + " · " + role.name)
        .overlay { if busy { ProgressView() } }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(L10n.text("关闭")) { dismiss() }.disabled(busy) }
            if editable {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.text("保存")) { confirm = true }
                        .disabled(busy || missingRead || !failure.isEmpty)
                }
            }
        }
        .confirmationDialog(L10n.text("保存后该角色的账号需要重新登录。"), isPresented: $confirm, titleVisibility: .visible) {
            Button(L10n.text("保存")) { Task { await submit() } }
        }
        .task { await load() }
    }

    private func load() async {
        guard !busy else { return }
        failure = ""
        busy = true
        defer { busy = false }
        do {
            let response = try await session.object("GET", endpoint)
            guard let revision = response["revision"] as? Int, let permissions = response["permissionCodes"] as? [String],
                  let canEdit = response["editable"] as? Bool else { throw AdminIssue("权限加载失败") }
            self.revision = revision
            codes = Set(permissions)
            editable = canEdit && role.editable
        } catch { failure = error.localizedDescription }
    }

    private func submit() async {
        guard editable, !busy, !missingRead, failure.isEmpty else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await session.request("PUT", endpoint, body: ["revision": revision, "permissionCodes": codes.sorted()])
            completion("权限已保存，该角色原会话已失效")
        } catch {
            failure = error.localizedDescription + " " + L10n.text("若版本冲突，请重新加载后检查并提交")
        }
    }
}
