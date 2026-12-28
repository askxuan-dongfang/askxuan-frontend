import SwiftUI

private enum AccountMode {
    case login, register, reset
}

struct AdminSignInView: View {
    @ObservedObject var session: AdminSession
    @AppStorage("admin.appearance") private var appearance = "system"
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if session.isApplicant {
            TempleApplicationView(session: session)
        } else {
            GeometryReader { proxy in
                let wide = proxy.size.width >= 800 && !typeSize.isAccessibilitySize
                let layout = wide ? AnyLayout(HStackLayout(spacing: 48)) : AnyLayout(VStackLayout(spacing: 22))
                ScrollView {
                    layout {
                        brand(wide)
                        VStack(alignment: .leading, spacing: 18) {
                            AccountFields(session: session)
                            Divider()
                            preferences
                        }
                        .padding(wide ? 28 : 0)
                        .background {
                            if wide {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .fill(scheme == .dark ? Color.white.opacity(0.05) : Color.white.opacity(0.56))
                            }
                        }
                        .frame(maxWidth: 440)
                    }
                    .frame(maxWidth: wide ? 960 : 440)
                    .padding(.horizontal, wide ? 36 : 20)
                    .padding(.vertical, 28)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: wide ? .center : .top)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .foregroundStyle(Color("Ink"))
            .background(Color("Paper").ignoresSafeArea())
        }
    }

    private func brand(_ wide: Bool) -> some View {
        let layout = wide ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
                          : AnyLayout(ZStackLayout(alignment: .leading))
        return layout {
            // The same mountain silhouettes as WorkLoginPage.vue, drawn at the current scale.
            Canvas { context, size in
                context.scaleBy(x: size.width / 420, y: size.height / 190)
                context.fill(Path(ellipseIn: CGRect(x: 255, y: 32, width: 74, height: 74)),
                             with: .color(Color(red: 0.92, green: 0.71, blue: 0.42)))
                context.stroke(Path(ellipseIn: CGRect(x: 249, y: 26, width: 86, height: 86)),
                               with: .color(.orange.opacity(0.44)), lineWidth: 1.4)
                for (height, opacity) in [([164,129,142,119,111,62,100,90,104,142,124,148], 0.24),
                                           ([122,111,86,119,150,116,136,119,110,72,124,129], 0.42),
                                           ([95,121,142,158,163,151,140,131,118,120,118,128], 0.74)] {
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: 190))
                    for (i, h) in height.enumerated() {
                        path.addLine(to: CGPoint(x: Double(i) * 420 / Double(height.count - 1), y: Double(h)))
                    }
                    path.addLine(to: CGPoint(x: 420, y: 190))
                    path.closeSubpath()
                    context.fill(path, with: .color(Color("Jade").opacity(opacity)))
                }
            }
            .aspectRatio(420 / 190, contentMode: .fit)
            .frame(maxWidth: wide ? 420 : 216)
            .mask {
                if wide {
                    LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom)
                } else {
                    RadialGradient(colors: [.black.opacity(0.7), .clear], center: UnitPoint(x: 0.7, y: 0.5),
                                   startRadius: 0, endRadius: 65)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityHidden(true)
            HStack(spacing: 12) {
                Image("Brand").resizable().scaledToFit().frame(width: 48, height: 48).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.text("问玄东方")).font(.custom("AskXuanSerif-Semibold", size: wide ? 25 : 21, relativeTo: .title2))
                    Text(session.role == .platform ? L10n.text("统一运营管理台 · 平台与商城") : L10n.text("寺院管理台"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var preferences: some View {
        HStack {
            Menu {
                Picker(L10n.text("外观"), selection: $appearance) {
                    Text(L10n.text("跟随系统")).tag("system")
                    Text(L10n.text("浅色")).tag("light")
                    Text(L10n.text("深色")).tag("dark")
                }
            } label: {
                Label(L10n.lookup(["light": "浅色", "dark": "深色"][appearance] ?? "跟随系统"), systemImage: "circle.lefthalf.filled")
            }
            Spacer()
            Menu {
                Picker(L10n.text("语言"), selection: Binding(get: { L10n.store.preference }, set: { L10n.store.preference = $0 })) {
                    ForEach(LanguagePreference.allCases) { Text($0.title).tag($0) }
                }
            } label: {
                Label(L10n.store.preference.title, systemImage: "globe")
            }
        }
        .controlSize(.large)
    }
}

struct AdminAccountView: View {
    @ObservedObject var session: AdminSession
    @State private var resetting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if resetting {
                    AccountFields(session: session, recovery: true) { resetting = false }
                } else {
                    Label(session.name, systemImage: "person.crop.circle").font(.title2)
                    LabeledContent(L10n.text("登录账号"), value: session.accountName)
                    if !session.organization.isEmpty {
                        LabeledContent(L10n.text("当前机构"), value: session.organization)
                    }
                    if !session.saved {
                        Text(L10n.text("本次会话未存入钥匙串，重启后请重新登录。")).font(.footnote)
                    }
                    Divider()
                    Button(L10n.text("通过邮箱重置密码")) { resetting = true }
                        .controlSize(.large).buttonStyle(.bordered)
                    Text(L10n.text("仅支持已验证邮箱。未绑定邮箱或需要修改工作资料，请联系管理员。"))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(24)
            .frame(maxWidth: 480)
        }
        .navigationTitle(resetting ? L10n.text("重置密码") : L10n.text("我的账号"))
    }
}

private struct AccountFields: View {
    @ObservedObject var session: AdminSession
    var recovery = false
    var cancel: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode = AccountMode.login
    @State private var account = ""
    @State private var password = ""
    @State private var username = ""
    @State private var email = ""
    @State private var code = ""
    @State private var human = ""
    @State private var agreed = false
    @State private var showPassword = false
    @State private var loadingCaptcha = true
    @State private var captchaID = ""
    @State private var picture: Image?
    @State private var captchaGeneration = 0
    @State private var sending = false
    @State private var submitting = false
    @State private var emailEnabled: Bool?
    @State private var agreementVersion = ""
    @State private var retryAt = Date.distantPast
    @State private var error = ""
    @State private var notice = ""
    @FocusState private var captchaFocus: Bool

    private var busy: Bool { submitting || sending }
    private var submitTitle: String {
        switch mode {
        case .login: L10n.text("登录")
        case .register: L10n.text("注册寺院入驻账号")
        case .reset: L10n.text("重置密码")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !recovery {
                if session.role == .temple && mode != .reset {
                    Picker(L10n.text("认证方式"), selection: Binding(get: { mode }, set: change)) {
                        Text(L10n.text("账号登录")).tag(AccountMode.login)
                        Text(L10n.text("申请寺院入驻")).tag(AccountMode.register)
                    }
                    .labelsHidden().pickerStyle(.segmented).controlSize(.large)
                    .accessibilityIdentifier("admin.login.register")
                } else {
                    Text(mode == .login ? L10n.text("账号登录") : L10n.text("找回密码"))
                        .font(.custom("AskXuanSerif-Semibold", size: 20, relativeTo: .title3))
                }
            }
            if mode == .login {
                entry(L10n.text("邮箱／用户名"), text: $account, identifier: "admin.login.account")
                    .textContentType(.username)
            } else {
                entry(mode == .register ? L10n.text("本人邮箱") : L10n.text("已验证邮箱"), text: $email, identifier: "admin.login.email")
                    .textContentType(.emailAddress)
                    #if os(iOS)
                    .keyboardType(.emailAddress)
                    #endif
                    .onChange(of: email) { _, _ in code = ""; notice = "" }
                if mode == .register {
                    entry(L10n.text("用户名"), text: $username, identifier: "admin.login.username").textContentType(.username)
                    hint("4–32 位小写字母、数字或下划线，以字母开头")
                }
            }
            passwordField
            captchaRow
            if mode != .login { emailVerification }
            if mode == .register {
                Toggle(L10n.text("我已阅读并同意"), isOn: $agreed)
                DisclosureGroup(L10n.text("账号协议与隐私说明")) {
                    hint("请使用本人邮箱注册，经办人应获得寺院授权。申请资料仅用于入驻审核，审核通过前不开放寺院业务权限；密码以哈希保存。")
                }
            }
            if !error.isEmpty {
                Text(L10n.lookup(error)).foregroundStyle(.red).font(.callout)
            } else if !notice.isEmpty || !session.notice.isEmpty {
                Text(L10n.lookup(notice.isEmpty ? session.notice : notice)).foregroundStyle(.secondary).font(.callout)
            }
            primary.disabled(picture == nil || (mode != .login && emailEnabled != true))
            if mode != .login {
                Button(recovery ? L10n.text("返回") : L10n.text("返回登录")) {
                    if recovery { cancel?() } else { change(.login) }
                }
                .frame(maxWidth: .infinity, minHeight: 40)
            } else if session.role == .platform {
                hint("平台工作账户由管理员开通。")
            }
        }
        .textFieldStyle(.plain)
        .buttonStyle(.plain)
        .font(.custom("AskXuanSerif-Medium",size:16,relativeTo:.body))
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .autocorrectionDisabled()
        #if os(iOS)
        .textInputAutocapitalization(.never)
        #endif
        .onAppear { if recovery { mode = .reset } }
        .task { await loadOptions() }
        .task(id: captchaGeneration) { await loadCaptcha() }
    }

    private func hint(_ text: String) -> some View {
        Text(L10n.lookup(text)).font(.footnote).foregroundStyle(.secondary)
    }

    private func entry(_ title: String, text: Binding<String>, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
            TextField(title, text: text).labelsHidden().accessibilityIdentifier(identifier).accountField()
        }
    }

    private var passwordField: some View {
        let title = mode == .reset ? L10n.text("新密码") : L10n.text("密码")
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(title)
                Spacer()
                if mode == .login {
                    Button(L10n.text("忘记密码")) { change(.reset) }
                        .foregroundStyle(Color("Jade")).accessibilityIdentifier("admin.login.reset")
                }
            }
            HStack {
                Group {
                    if showPassword { TextField(title, text: $password) }
                    else { SecureField(title, text: $password) }
                }
                .labelsHidden()
                .textContentType(mode == .login ? .password : .newPassword)
                .accessibilityIdentifier("admin.login.password")
                Button {
                    showPassword.toggle()
                } label: {
                    Image(systemName: showPassword ? "eye.slash" : "eye")
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(showPassword ? L10n.text("隐藏密码") : L10n.text("显示密码"))
            }
            .accountField()
            if mode != .login { hint("12–128 个字符，可使用密码管理器生成") }
        }
    }

    private var captchaRow: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L10n.text("图片验证码"))
            HStack(spacing: 12) {
                TextField(L10n.text("5 位数字"), text: $human)
                    .labelsHidden().accessibilityIdentifier("admin.login.captcha")
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .focused($captchaFocus)
                    .onSubmit { if mode == .login { submit() } }
                    .accountField()
                Button(action: refresh) {
                    Group {
                        if let picture { picture.resizable().scaledToFit() }
                        else if loadingCaptcha { ProgressView().controlSize(.small) }
                        else { Label(L10n.text("重试"), systemImage: "arrow.clockwise") }
                    }
                    .frame(width: 132, height: 44)
                    .contentShape(Rectangle())
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .accessibilityLabel(L10n.text("更换图片验证码"))
                .accessibilityIdentifier("admin.login.refresh")
            }
            if !loadingCaptcha && picture == nil { hint("验证码加载失败") }
        }
    }

    @ViewBuilder private var emailVerification: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L10n.text("邮箱验证码"))
            HStack {
                TextField(L10n.text("6 位数字"), text: $code)
                    .labelsHidden().textContentType(.oneTimeCode)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .accessibilityIdentifier("admin.login.emailCode").onSubmit { submit() }.accountField()
                TimelineView(.periodic(from: .now, by: 1)) { tick in
                    let remaining = max(0, Int(ceil(retryAt.timeIntervalSince(tick.date))))
                    Button(remaining > 0 ? "\(remaining)" + L10n.text(" 秒后重发") : L10n.text("发送验证码")) { submit(send: true) }
                        .foregroundStyle(Color("Jade")).frame(minWidth: 102, minHeight: 44)
                        .disabled(remaining > 0 || emailEnabled != true || picture == nil)
                        .accessibilityIdentifier("admin.login.send")
                }
            }
            if retryAt > .now { hint("发送后图片验证码会更新；提交前请输入新图片中的数字") }
            if emailEnabled == false { hint("邮件找回暂未开放，请联系管理员。") }
            if emailEnabled == nil {
                Button(L10n.text("重试")) { Task { await loadOptions() } }
            }
        }
    }

    private var submitButton: some View {
        Button(action: { submit() }) {
            HStack {
                if submitting { ProgressView().controlSize(.small) }
                Text(submitTitle).fontWeight(.semibold).foregroundStyle(Color("Paper"))
            }.frame(maxWidth: .infinity, minHeight: 34)
        }
        .controlSize(.large)
        .accessibilityIdentifier("admin.login.submit")
        .keyboardShortcut(.defaultAction)
    }

    @ViewBuilder private var primary: some View {
        if #available(iOS 26, macOS 26, *) { submitButton.buttonStyle(.glassProminent) }
        else { submitButton.buttonStyle(.borderedProminent) }
    }

    private func refresh() {
        human = ""
        picture = nil
        loadingCaptcha = true
        captchaGeneration += 1
    }

    private func change(_ next: AccountMode) {
        if next == mode || busy { return }
        if mode == .login && account.contains("@") { email = account }
        password = ""
        code = ""
        error = ""
        notice = ""
        showPassword = false
        agreed = false
        withAnimation(reduceMotion ? nil : .snappy) { mode = next }
        refresh()
    }

    private func loadOptions() async {
        do {
            let options = try await session.object("GET", "/auth/options")
            emailEnabled = options["emailEnabled"] as? Bool ?? false
            agreementVersion = options["agreementVersion"] as? String ?? ""
        } catch {
            if !Task.isCancelled { emailEnabled = nil }
        }
    }

    private func loadCaptcha() async {
        let generation = captchaGeneration
        do {
            let result = try await session.object("GET", "/auth/captcha")
            guard generation == captchaGeneration, !Task.isCancelled else { return }
            guard let id = result["id"] as? String, let encoded = result["image"] as? String,
                  let png = encoded.split(separator: ",").last,
                  let data = Data(base64Encoded: String(png)) else { throw AdminIssue("验证码加载失败") }
            #if os(iOS)
            picture = UIImage(data: data).map(Image.init(uiImage:))
            #else
            picture = NSImage(data: data).map(Image.init(nsImage:))
            #endif
            captchaID = id
        } catch {
            if generation != captchaGeneration || Task.isCancelled { return }
            picture = nil
        }
        loadingCaptcha = false
    }

    private func submit(send: Bool = false) {
        guard !busy, picture != nil else { return }
        error = ""
        notice = ""
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let login = account.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode != .login && (mail.count > 254 || mail.range(of: #"^[^\s@]+@[^\s@]+$"#, options: .regularExpression) == nil) {
            error = "请输入正确的邮箱地址"; return
        }
        if !send {
            if mode == .login && (login.isEmpty || login.count > 254) { error = "请输入邮箱或用户名"; return }
            if password.count > 128 || password.count < (mode == .login ? 1 : 12) { error = mode == .login ? "请输入密码" : "12–128 个字符，可使用密码管理器生成"; return }
            if mode == .register && username.range(of: "^[a-z][a-z0-9_]{3,31}$", options: .regularExpression) == nil {
                error = "4–32 位小写字母、数字或下划线，以字母开头"; return
            }
            if mode == .register && !agreed { error = "请阅读并同意账号协议"; return }
            if mode != .login && code.range(of: "^[0-9]{6}$", options: .regularExpression) == nil { error = "请输入邮箱验证码"; return }
        }
        guard human.range(of: "^[0-9]{5}$", options: .regularExpression) != nil else {
            error = "请输入图片验证码"; captchaFocus = true; return
        }
        let proof = ["captchaId": captchaID, "captchaCode": human]
        sending = send
        submitting = !send
        Task {
            defer { sending = false; submitting = false }
            do {
                if send {
                    let result = try await session.object("POST", "/auth/email/code", body: [
                        "domain": "admin", "purpose": mode == .register ? "temple_register" : "reset",
                        "email": mail, "captchaId": captchaID, "captchaCode": human
                    ])
                    notice = result["message"] as? String ?? ""
                    retryAt = Date().addingTimeInterval(result["retryAfter"] as? TimeInterval ?? 60)
                    captchaFocus = true
                } else if mode == .login {
                    try await session.login(account: login, password: password, proof: proof)
                    return
                } else {
                    var body = proof
                    body["email"] = mail
                    body["code"] = code
                    body["password"] = password
                    let result: String
                    if mode == .register {
                        body["username"] = username
                        body["agreementVersion"] = agreementVersion
                        body["kind"] = "temple"
                        let registered = try await session.object("POST", "/auth/work/register", body: body)
                        if let token = registered["accessToken"] as? String { await session.revoke(token) }
                        result = "账号已创建，请登录后填写寺院入驻资料"
                    } else {
                        body["domain"] = "admin"
                        _ = try await session.request("POST", "/auth/password/reset", body: body)
                        if recovery { await session.logout(); return }
                        result = "密码已更新，请重新登录"
                    }
                    account = mail
                    submitting = false
                    change(.login)
                    notice = result
                    return
                }
            } catch {
                self.error = error.localizedDescription
            }
            refresh()
        }
    }
}

private extension View {
    func accountField() -> some View {
        self.frame(minHeight: 44)
            .padding(.horizontal, 12)
            .background(Color("Jade").opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}
