import SwiftUI

private struct IdentityCaptcha: Decodable {
  let id: String
  let image: String
}
private struct IdentityOptions: Decodable {
  let emailEnabled: Bool
  let emailLogin: Bool?
  let smsEnabled: Bool
  let agreementVersion: String
}
private struct IdentityNotice: Decodable {
  let retryAfter: Int?
  let message: String?
  let success: Bool?
}
private struct IdentityLogin: Decodable {
  let accessToken: String
  let refreshToken: String?
  let userInfo: IdentityUser?
  let imToken: String?
}
private struct IdentityUser: Decodable {
  let firstLogin: Bool?
  let userId: Int64?
  let nickname: String?
  let avatar: String?
  let mobile: String?
}

struct LoginView: View {
  @EnvironmentObject private var authStore: AuthStore
  @Environment(\.dismiss) private var dismiss
  @AppStorage(AppTheme.storageKey) private var themeValue = AppTheme.system.rawValue
  @State private var mode = "login"
  @State private var sendingCode = false
  @State private var account = ""
  @State private var email = ""
  @State private var username = ""
  @State private var password = ""
  @State private var code = ""
  @State private var human = ""
  @State private var agreed = false
  @State private var busy = false
  @State private var captcha: IdentityCaptcha?
  @State private var captchaGeneration = UUID()
  @State private var options: IdentityOptions?
  @State private var message = ""
  @State private var failure = ""
  @State private var retryAt = Date.distantPast
  @State private var legal: String?
  init(register: Bool = false) {
    _mode = State(initialValue: register ? "register" : "login")
  }
  private let master = false
  private var proof: [String: String] { ["captchaId": captcha?.id ?? "", "captchaCode": human] }
  var body: some View {
    GeometryReader { geometry in
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HStack(spacing: 12) {
          Image("brand-logo").resizable().scaledToFit().frame(width: 44, height: 44)
            .accessibilityHidden(true)
          Text(mode == "emailCode" ? L10n.text("邮箱验证码登录") : mode == "reset" ? L10n.text("找回密码") : L10n.text("问玄东方"))
            .font(AppTypography.title(24)).foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
        }
        if !master && (mode == "login" || mode == "register") {
          Picker(L10n.text("认证方式"), selection: $mode) {
            Text(L10n.text("账号登录")).tag("login")
            Text(L10n.text("邮箱注册")).tag("register")
          }.pickerStyle(.segmented).disabled(busy)
        }
        AccountEntryFields(mode: mode, account: $account, email: $email, username: $username,
                           password: $password, human: $human, code: $code,
                           captcha: captcha?.image, retryAt: retryAt, emailEnabled: options?.emailEnabled == true,
                           reload: { Task { await reloadCaptcha() } }, send: { Task { await sendCode() } })
          .disabled(busy)
        if mode == "register" {
          Toggle(L10n.text("我已阅读并同意"), isOn: $agreed).disabled(busy)
          HStack {
            Button(L10n.text("用户协议")) { legal = "用户协议" }
            Button(L10n.text("隐私政策")) { legal = "隐私政策" }
          }.frame(minHeight: 44).disabled(busy)
        }
        if !failure.isEmpty {
          Label(L10n.lookup(failure), systemImage: "exclamationmark.circle").font(.callout).foregroundStyle(Color.stateError).accessibilityLabel(L10n.lookup(L10n.text("错误：") + failure))
        }
        if !message.isEmpty {
          Label(L10n.lookup(message), systemImage: "checkmark.circle").font(.callout).foregroundStyle(Color.brandDefault)
        }
        if options == nil && !failure.isEmpty {
          Button(L10n.text("重试")) { Task { await loadOptions(); await reloadCaptcha() } }.frame(minHeight: 48)
        }
        if mode != "login" && options?.emailEnabled == false {
          Text(L10n.text("邮箱验证暂未开放，请稍后重试。工作账户可联系管理员。")).font(.callout)
        }
        Button {
          Task { await submit() }
        } label: {
          HStack {
            Spacer()
            if busy && !sendingCode { ProgressView() }
            Text(L10n.lookup(busy && !sendingCode ? L10n.text("正在处理…") : (mode == "login" || mode == "emailCode") ? L10n.text("登录") : mode == "register" ? L10n.text("注册") : L10n.text("重置密码")))
            Spacer()
          }.frame(minHeight: 36)
        }.buttonStyle(.borderedProminent).tint(Color.brandDefault).disabled(
          busy || captcha == nil || (mode != "login" && options?.emailEnabled != true))
          .accessibilityIdentifier("login-submit")
        if mode == "login" && options?.emailLogin == true {
          Button(L10n.text("邮箱验证码登录")) { mode = "emailCode" }
            .frame(minHeight: 44).disabled(busy)
            .accessibilityIdentifier("login-email-code")
        }
        Button(L10n.lookup(mode == "login" ? L10n.text("忘记密码") : L10n.text("返回登录"))) { mode = mode == "login" ? "reset" : "login" }
          .frame(minHeight: 44).disabled(busy)
          .accessibilityIdentifier("login-recovery")
        if master { Text(L10n.text("工作账户由管理员开通；未绑定验证邮箱请联系管理员。")).font(.caption).foregroundStyle(.secondary) }
        Spacer(minLength: 12)
        loginPreferences
      }.padding(24).frame(maxWidth: 480)
        .frame(minHeight: geometry.size.height, alignment: .top)
        .frame(maxWidth: .infinity)
    }.scrollDismissesKeyboard(.interactively)
    }.background(Color.bgPrimary).task {
      if authStore.loginReason == .resetPassword { mode = "reset" }
      if authStore.loginReason == .passwordChanged { message = "密码已更新，请重新登录" }
      authStore.loginReason = nil
      if options == nil { await loadOptions() }
      if captcha == nil { await reloadCaptcha() }
    }
    .onChange(of: mode) { previous, _ in
      if previous == "login" && account.contains("@") { email = account }
      agreed = false
      password = ""
      code = ""
      failure = ""
      if mode != "login" { message = "" }
      Task { await reloadCaptcha() }
    }
    .sheet(isPresented: Binding(get: { legal != nil }, set: { if !$0 { legal = nil } })) {
      NavigationStack {
        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            Text(
              L10n.lookup(legal == "用户协议" ? L10n.text("请使用本人可访问的邮箱注册并妥善保管密码。请勿冒用他人身份、滥用验证码或发布违法内容。注册账户用于保存个人资料、收藏、设计和服务记录。具体服务内容、价格及履约条件以相应页面和订单约定为准。") : L10n.text("账户系统处理邮箱、用户名和密码哈希，用于身份验证、账户找回和保护账户。密码不以明文保存。验证码限时有效、验证后失效；发送频次和登录尝试记录用于防止滥用。注册成功时记录同意的协议版本。"))
            )
          }.padding()
        }.workspaceTitle(L10n.lookup(legal ?? L10n.text("账户说明"))).toolbar { Button(L10n.text("完成")) { legal = nil } }
      }.appSheetSurface()
    }
  }
  private var loginPreferences: some View {
    VStack(spacing: 12) {
      Divider().overlay(Color.borderDivider)
      NavigationLink { LanguageSettingsView() } label: {
        HStack(spacing: 12) {
          Label(L10n.text("语言"), systemImage: "character.bubble")
          Spacer()
          Text(verbatim: L10n.store.preference.title)
          Image(systemName: "chevron.right").font(.caption)
        }.frame(minHeight: 44)
      }.accessibilityIdentifier("login-language")
      NavigationLink { AppearanceSettingsView() } label: {
        HStack(spacing: 12) {
          Label(L10n.text("外观"), systemImage: "circle.lefthalf.filled")
          Spacer()
          Text(L10n.lookup((AppTheme(rawValue: themeValue) ?? .system).title))
          Image(systemName: "chevron.right").font(.caption)
        }.frame(minHeight: 44)
      }.accessibilityIdentifier("login-appearance")
    }
    .font(AppTypography.body)
    .foregroundStyle(Color.textSecondary)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("login-preferences")
  }
  private func loadOptions() async {
    do {
      failure = ""
      options = try await APIClient.shared.request(.accountAuth(path: "options", body: nil))
    } catch { failure = error.localizedDescription }
  }
  private func reloadCaptcha() async {
    let generation = UUID()
    captchaGeneration = generation
    if failure == "验证码加载失败，请重试" { failure = "" }
    human = ""
    captcha = nil
    do {
      let result: IdentityCaptcha = try await APIClient.shared.request(
        .accountAuth(path: "captcha", body: nil))
      guard captchaGeneration == generation else { return }
      captcha = result
    } catch { if captchaGeneration == generation { failure = "验证码加载失败，请重试" } }
  }
  private func sendCode() async {
    guard !busy else { return }
    sendingCode = true
    message = ""
    busy = true
    failure = ""
    defer { busy = false; sendingCode = false }
    do {
      var body = proof
      body.merge([
        "email": email, "purpose": mode == "emailCode" ? "login" : mode == "register" ? "register" : "reset",
        "domain": master ? "admin" : "user",
      ]) { _, new in new }
      let result: IdentityNotice = try await APIClient.shared.request(
        .accountAuth(path: "email/code", body: body))
      retryAt = Date().addingTimeInterval(Double(result.retryAfter ?? 60))
      message = result.message ?? "请检查邮箱"
    } catch { failure = error.localizedDescription }
    await reloadCaptcha()
  }
  private func submit() async {
    guard !busy else { return }
    failure = ""
    message = ""
    guard human.count == 5 else {
      failure = "请输入五位图片验证码"
      return
    }
    if mode == "register" && !agreed {
      failure = "请阅读并同意用户协议和隐私政策"
      return
    }
    if mode == "register" && !LoginAccount.validUsername(username) {
      failure = "用户名需为 4–32 位英文字母或数字，以字母开头"
      return
    }
    if mode != "login" && mode != "emailCode" && !(12...128).contains(password.count) {
      failure = "密码需为 12–128 个字符"
      return
    }
    busy = true
    defer { busy = false }
    do {
      var body = proof
      body.merge([
        "account": account, "password": password, "email": email, "username": username.lowercased(),
        "code": code, "domain": master ? "admin" : "user",
        "agreementVersion": options?.agreementVersion ?? "",
      ]) { _, new in new }
      if mode == "emailCode" {
        var emailProof = proof
        emailProof["email"] = email
        emailProof["code"] = code
        let result: IdentityLogin = try await APIClient.shared.request(.accountAuth(path: "email/login", body: emailProof))
        try await accept(result)
        dismiss()
      } else if mode == "register" {
        body["registrationMode"] = "loginRequired"
        let _: IdentityNotice = try await APIClient.shared.request(.accountAuth(path: "email/register", body: body))
        account = username.lowercased()
        agreed = false
        message = "注册成功，请用用户名或邮箱登录"
        mode = "login"
      } else if mode == "reset" {
        let _: IdentityNotice = try await APIClient.shared.request(
          .accountAuth(path: "password/reset", body: body))
        account = email
        mode = "login"
        password = ""
        message = "密码已更新，请重新登录"
      } else {
        let result: IdentityLogin = try await APIClient.shared.request(
          .accountAuth(
            path: "login",
            body: body))
        try await accept(result)
        dismiss()
      }
    } catch { failure = error.localizedDescription; await reloadCaptcha() }
  }
  private func accept(_ result: IdentityLogin) async throws {
    guard let id = result.userInfo?.userId else {
      throw NSError(
        domain: "Identity", code: 1, userInfo: [NSLocalizedDescriptionKey: "登录响应缺少账户信息"])
    }
    authStore.didLogin(
      accessToken: result.accessToken, refreshToken: result.refreshToken, userId: String(id),
      nickname: result.userInfo?.nickname, avatar: result.userInfo?.avatar,
      mobile: result.userInfo?.mobile, imToken: result.imToken, promptNickname: result.userInfo?.firstLogin == true)
    if let im = result.imToken {
      OpenIMManager.shared.login(userID: "u_" + String(id), token: im) { _, _ in }
    }
    await NativeChatNotifications.shared.refresh()
  }
}
