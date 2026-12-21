//
//  LoginView.swift
//  MasterApp
//
//  法师登录页（页面 2）。
//  使用管理台账号 + 密码登录（role=master），POST auth/admin/login。
//  登录成功后 JWT 存 Keychain，法师身份从 JWT Claims 解析。
//

import SwiftUI

/// 登录响应（auth-service LoginResp）
struct LoginResponse: Decodable {
  let accessToken: String
  let refreshToken: String?
  let expiresIn: Int64?
  let userInfo: LoginUserInfo?
  let imToken: String?
}

struct LoginUserInfo: Decodable {
  let userId: Int64?
  let nickname: String?
  let avatar: String?
  let mobile: String?
}

struct RefreshResponse: Decodable {
  let accessToken: String
  let expiresIn: Int64?
}

private struct IdentityCaptcha: Decodable {
  let id: String
  let image: String
}
private struct IdentityOptions: Decodable {
  let emailEnabled: Bool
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
  let userId: Int64?
  let nickname: String?
  let avatar: String?
  let mobile: String?
}

struct LoginView: View {
  private enum InputField: Hashable { case account, email, username, password, captcha, emailCode }
  @EnvironmentObject private var authStore: AuthStore
  @Environment(\.dismiss) private var dismiss
  @AppStorage(AppTheme.storageKey) private var themeValue = AppTheme.system.rawValue
  @FocusState private var focusedField: InputField?
  @State private var mode = "login"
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
  private let master = true
  private var proof: [String: String] { ["captchaId": captcha?.id ?? "", "captchaCode": human] }
  var body: some View {
    GeometryReader { geometry in
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        HStack(spacing: 12) {
          Image("brand-logo").resizable().scaledToFit().frame(width: 32, height: 32)
            .accessibilityHidden(true)
          Text(mode == "reset" ? L10n.text("找回密码") : mode == "activate" ? L10n.text("激活寺院分配账号") : L10n.text("师傅工作台"))
            .font(AppTypography.title(30)).foregroundStyle(Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
        }
        if mode != "reset" && mode != "activate" {
          Picker(L10n.text("认证方式"), selection: $mode) {
            Text(L10n.text("账号登录")).tag("login")
            Text(L10n.text("独立大师注册")).tag("register")
          }.pickerStyle(.segmented).disabled(busy)
        }
        Group {
          if mode == "login" {
            TextField(L10n.text("邮箱／用户名"), text: $account).textContentType(.username)
              .focused($focusedField, equals: .account)
          } else {
            TextField(L10n.text("邮箱"), text: $email).keyboardType(.emailAddress).textContentType(.emailAddress)
              .focused($focusedField, equals: .email)
          }
          if mode == "register" {
            TextField(L10n.text("用户名（4–32 位英文字母或数字，字母开头）"), text: $username).textContentType(.username)
              .focused($focusedField, equals: .username)
          }
          SecureField(L10n.lookup(mode == "reset" ? L10n.text("新密码（至少 12 个字符）") : L10n.text("密码")), text: $password).textContentType(
            mode == "login" ? .password : .newPassword)
            .focused($focusedField, equals: .password)
          HStack {
            TextField(L10n.text("图片验证码"), text: $human).keyboardType(.numberPad).accessibilityLabel(L10n.text("图片验证码"))
              .focused($focusedField, equals: .captcha)
            Button {
              Task { await reloadCaptcha() }
            } label: {
              if let raw = captcha?.image.split(separator: ",").last,
                let data = Data(base64Encoded: String(raw)), let image = UIImage(data: data)
              {
                Image(uiImage: image).resizable().scaledToFit().frame(width: 140, height: 48)
              } else {
                Text(L10n.text("加载验证码")).frame(width: 140, height: 48)
              }
            }.accessibilityLabel(L10n.text("更换图片验证码")).disabled(busy)
          }
          if mode != "login" {
            HStack {
              TextField(L10n.text("邮箱验证码"), text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                .focused($focusedField, equals: .emailCode)
              TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = max(0, Int(ceil(retryAt.timeIntervalSince(context.date))))
                Button(L10n.lookup(seconds > 0 ? L10n.text("\(seconds) 秒后重发") : L10n.text("发送验证码"))) { Task { await sendCode() } }
                  .disabled(
                    busy || seconds > 0 || options?.emailEnabled != true || human.count != 5
                  ).frame(minHeight: 44)
              }
            }
            Text(L10n.text("发送后图片会更新，提交前请输入新图片验证码。")).font(.caption).foregroundStyle(.secondary)
          }
        }.textFieldStyle(.roundedBorder).textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        if mode == "register" || mode == "activate" {
          Toggle(L10n.text("我已阅读并同意"), isOn: $agreed)
          HStack {
            Button(L10n.text("用户协议")) { legal = "用户协议" }
            Button(L10n.text("隐私政策")) { legal = "隐私政策" }
          }
        }
        if !failure.isEmpty {
          Text(L10n.lookup(failure)).foregroundStyle(.red).accessibilityLabel(L10n.lookup(L10n.text("错误：") + failure))
        }
        if !message.isEmpty { Text(L10n.lookup(message)).font(.callout).foregroundStyle(.secondary) }
        if mode != "login" && options?.emailEnabled == false {
          Text(L10n.text("邮箱验证暂未开放，请稍后重试。工作账户可联系管理员。")).font(.callout)
        }
        Button {
          Task { await submit() }
        } label: {
          HStack {
            Spacer()
            if busy { ProgressView() }
            Text(L10n.lookup(busy ? L10n.text("正在处理…") : mode == "login" ? L10n.text("登录") : mode == "register" ? L10n.text("注册并登录") : mode == "activate" ? L10n.text("验证邮箱并激活") : L10n.text("重置密码")))
            Spacer()
          }.frame(minHeight: 44)
        }.buttonStyle(.borderedProminent).disabled(
          busy || captcha == nil || (mode != "login" && options?.emailEnabled != true))
          .accessibilityIdentifier("login-submit")
        Button(L10n.lookup(mode == "login" ? L10n.text("忘记密码") : L10n.text("返回登录"))) { mode = mode == "login" ? "reset" : "login" }
          .frame(minHeight: 44).disabled(busy)
          .accessibilityIdentifier("login-recovery")
        Button(L10n.text("寺院分配账号激活")) { mode = "activate" }.disabled(busy)
          .accessibilityIdentifier("login-activation")
        Text(L10n.text("独立大师注册后申请平台认证；纳管大师使用寺院分配邮箱激活账号。")).font(.caption).foregroundStyle(.secondary)
        Spacer(minLength: 12)
        loginPreferences
      }.padding(24).frame(maxWidth: 480)
        .frame(minHeight: geometry.size.height, alignment: .top)
        .frame(maxWidth: .infinity)
    }.scrollDismissesKeyboard(.immediately)
    }.background(Color.bgPrimary).task {
      if authStore.loginReason == .resetPassword { mode = "reset" }
      if authStore.loginReason == .passwordChanged { message = "密码已更新，请重新登录" }
      authStore.loginReason = nil
      await loadOptions()
      await reloadCaptcha()
    }
    .onDisappear { focusedField = nil }
    .onChange(of: mode) { _, _ in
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
        }.navigationTitle(L10n.lookup(legal ?? L10n.text("账户说明"))).toolbar { Button(L10n.text("完成")) { legal = nil } }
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
      options = try await APIClient.shared.request(.accountAuth(path: "options", body: nil))
    } catch { failure = error.localizedDescription }
  }
  private func reloadCaptcha() async {
    let generation = UUID()
    captchaGeneration = generation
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
    busy = true
    failure = ""
    defer { busy = false }
    do {
      var body = proof
      body.merge([
        "email": email, "purpose": mode == "register" ? "master_register" : mode == "activate" ? "activate" : "reset",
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
    if (mode == "register" || mode == "activate") && !agreed {
      failure = "请阅读并同意用户协议和隐私政策"
      return
    }
    if mode == "register" && !LoginAccount.validUsername(username) {
      failure = "用户名需为 4–32 位英文字母或数字，以字母开头"
      return
    }
    if mode != "login" && !(12...128).contains(password.count) {
      failure = "密码需为 12–128 个字符"
      return
    }
    busy = true
    defer { busy = false }
    do {
      var body = proof
      body.merge([
        "kind": "master", "account": account, "password": password, "email": email, "username": username.lowercased(),
        "code": code, "domain": master ? "admin" : "user",
        "agreementVersion": options?.agreementVersion ?? "",
      ]) { _, new in new }
      if mode == "activate" {
        let _: IdentityNotice = try await APIClient.shared.request(.accountAuth(path: "work/activate",body: body))
        mode = "login"; account = email; password = ""; message = "账号已激活，请登录大师端"
      } else if mode == "reset" {
        let _: IdentityNotice = try await APIClient.shared.request(
          .accountAuth(path: "password/reset", body: body))
        mode = "login"
        password = ""
        message = "密码已更新，请重新登录"
      } else {
        let result: IdentityLogin = try await APIClient.shared.request(
          .accountAuth(
            path: mode == "register" ? "work/register" : master ? "admin/login" : "login",
            body: body))
        try await accept(result)
        dismiss()
      }
    } catch { failure = error.localizedDescription }
    await reloadCaptcha()
  }
  private func accept(_ result: IdentityLogin) async throws {
    guard let claims = JWTDecoder.payload(of: result.accessToken),
      let roles = claims["roles"] as? [String],
      roles.contains("master_applicant") || (roles.contains("master") && (claims["masterId"] as? Int ?? 0) > 0)
    else {
      let _: IdentityNotice? = try? await APIClient.shared.request(
        .accountAuth(path: "logout", body: ["accessToken": result.accessToken]))
      throw NSError(
        domain: "AccountAccess", code: 1, userInfo: [NSLocalizedDescriptionKey: "请使用已开通的师傅账户登录"])
    }
    authStore.didLogin(
      token: result.accessToken, refreshToken: result.refreshToken, imToken: result.imToken)
    if authStore.isApplicant { return }
    if let im = result.imToken, let id = authStore.masterId {
      OpenIMManager.shared.login(userID: "m_" + id, token: im) { _, _ in }
    }
    await NativeChatNotifications.shared.refresh()
  }
}

// MARK: - 文本输入辅助组件

struct DFTextField: View {
  let title: String
  @Binding var text: String
  var placeholder: String
  var icon: String? = nil

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(L10n.lookup(title))
        .font(AppTypography.caption)
        .foregroundStyle(.textSecondary)
      HStack(spacing: 8) {
        if let icon {
          Image(systemName: icon)
            .font(AppTypography.body)
            .foregroundStyle(.textTertiary)
        }
        TextField(L10n.lookup(placeholder), text: $text)
          .font(AppTypography.body)
          .foregroundStyle(.textPrimary)
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
      }
      .padding(.horizontal, 12)
      .frame(height: 44)
      .background(Color.bgTertiary)
      .cornerRadius(AppRadius.md)
      .overlay(
        RoundedRectangle(cornerRadius: AppRadius.md)
          .stroke(Color.borderDefault, lineWidth: 1)
      )
    }
  }
}

struct DFSecureField: View {
  let title: String
  @Binding var text: String
  var placeholder: String
  var icon: String? = nil
  @State private var isSecure: Bool = true

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(L10n.lookup(title))
        .font(AppTypography.caption)
        .foregroundStyle(.textSecondary)
      HStack(spacing: 8) {
        if let icon {
          Image(systemName: icon)
            .font(AppTypography.body)
            .foregroundStyle(.textTertiary)
        }
        Group {
          if isSecure {
            SecureField(L10n.lookup(placeholder), text: $text)
          } else {
            TextField(L10n.lookup(placeholder), text: $text)
          }
        }
        .font(AppTypography.body)
        .foregroundStyle(.textPrimary)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)

        Button {
          isSecure = !isSecure
        } label: {
          Image(systemName: isSecure ? "eye.slash" : "eye")
            .font(AppTypography.body)
            .foregroundStyle(.textTertiary)
        }
      }
      .padding(.horizontal, 12)
      .frame(height: 44)
      .background(Color.bgTertiary)
      .cornerRadius(AppRadius.md)
      .overlay(
        RoundedRectangle(cornerRadius: AppRadius.md)
          .stroke(Color.borderDefault, lineWidth: 1)
      )
    }
  }
}
