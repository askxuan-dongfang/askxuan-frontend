import SwiftUI

enum LoginReason {
    case resetPassword, passwordChanged
}

struct LoginAccount: Decodable {
    let username: String
    let usernameChangeDays: Int
    let emailVerified: Bool?
    let nextUsernameChangeAt: String?

    static func load() async throws -> LoginAccount {
        try await APIClient.shared.request(.accountAuth(path: "account", body: nil))
    }

    static func validUsername(_ text: String) -> Bool {
        text.range(of: "^[A-Za-z][A-Za-z0-9]{3,31}$", options: .regularExpression) != nil
    }
}

struct ProfileUsername: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var account: LoginAccount?

    var body: some View {
        Group {
            if let account {
                Text(verbatim: "@" + account.username)
                    .font(.subheadline)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(2)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .task(id: auth.sessionID) {
            // Account settings provides the error and retry UI for this optional summary.
            account = try? await LoginAccount.load()
        }
    }
}

struct ProfileQuickActions<Editor: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let editTitle: String
    var enabled = true
    @ViewBuilder let editor: () -> Editor

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            NavigationLink(destination: editor) {
                action(editTitle, icon: "person.crop.circle")
            }.disabled(!enabled)
            NavigationLink { AccountSecurityView() } label: {
                action(L10n.text("账号与安全"), icon: "lock.shield")
            }
        }
        .buttonStyle(CardPressButtonStyle())
    }

    private func action(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.subheadline.weight(.medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.textPrimary)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Color.bgTertiary, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
    }
}

struct AccountSecurityView: View {
    @EnvironmentObject private var auth: AuthStore
    @State private var account: LoginAccount?
    @State private var errorMessage: String?
    @State private var reset = false

    var body: some View {
        Form {
            Section {
                if let account {
                    Label(account.emailVerified == true ? L10n.text("已验证邮箱") : L10n.text("邮箱未验证"), systemImage: "envelope")
                        .foregroundStyle(Color.textSecondary).font(.callout)
                    NavigationLink {
                        RenameView(account: account) { self.account = $0 }
                    } label: {
                        LabeledContent(L10n.text("用户名")) { Text(verbatim: account.username) }
                            .frame(minHeight: 48)
                    }
                } else if let errorMessage {
                    Text(L10n.lookup(errorMessage)).foregroundStyle(Color.stateError)
                    Button(L10n.text("重试")) { Task { await load() } }
                } else {
                    ProgressView()
                }
            }
            Section {
                NavigationLink {
                    PasswordChangeView()
                } label: {
                    Label(L10n.text("修改密码"), systemImage: "lock").frame(minHeight: 48)
                }
                if let account {
                    Button(L10n.text("忘记密码")) { reset = true }.frame(minHeight: 48)
                        .alert(L10n.text("忘记密码"), isPresented: $reset) {
                            if account.emailVerified == true {
                                Button(L10n.text("退出并重置密码")) { auth.logout(requiresLogin: true, reason: .resetPassword) }
                            }
                            Button(L10n.text("取消"), role: .cancel) {}
                        } message: {
                            Text(account.emailVerified == true
                                ? L10n.text("退出当前账号后，用已验证的邮箱接收验证码并重置密码。")
                                : L10n.text("当前账号尚未验证邮箱。记得当前密码可直接修改，忘记密码请联系管理员核验身份。"))
                        }
                }
            }
        }
        .task { if account == nil { await load() } }
        .tint(Color.brandDefault)
        .navigationTitle(L10n.text("账号与安全"))
        .navigationBarTitleDisplayMode(.inline)

    }

    private func load() async {
        errorMessage = nil
        do { account = try await LoginAccount.load() }
        catch { errorMessage = error.localizedDescription }
    }
}

private struct RenameView: View {
    let account: LoginAccount
    let updated: (LoginAccount) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var busy = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            LabeledContent(L10n.text("当前用户名")) { Text(verbatim: account.username) }
            if let time = account.nextUsernameChangeAt, let date = try? Date(time, strategy: .iso8601), date > Date() {
                LabeledContent(L10n.text("下次可修改时间")) { Text(date.formatted(date: .abbreviated, time: .shortened)) }
            } else {
                Section {
                    AccountInput(title: L10n.text("新用户名")) {
                        TextField("", text: $name).accessibilityLabel(L10n.text("新用户名"))
                            .textContentType(.username).keyboardType(.asciiCapable).accountFieldSurface()
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                } footer: {
                    Text(L10n.text("4–32 位英文字母或数字，以字母开头，不区分大小写"))
                    Text(L10n.text("修改后需等待 \(account.usernameChangeDays) 天才能再次修改，昵称保持不变。"))
                }
                if let errorMessage { Text(L10n.lookup(errorMessage)).foregroundStyle(Color.stateError) }
                Button(busy ? L10n.text("保存中…") : L10n.text("确认修改")) { Task { await save() } }
                    .frame(minHeight: 48).disabled(name.isEmpty || name.lowercased() == account.username)
            }
        }
        .disabled(busy)
        .scrollDismissesKeyboard(.interactively)
        .navigationBarBackButtonHidden(busy)
        .navigationTitle(L10n.text("修改用户名"))
    }

    private func save() async {
        guard !busy else { return }
        guard LoginAccount.validUsername(name) else {
            errorMessage = "用户名需为 4–32 位英文字母或数字，以字母开头"
            return
        }
        busy = true
        defer { busy = false }
        do {
            let result: LoginAccount = try await APIClient.shared.request(.accountAuth(path: "account/username", body: ["username": name]))
            updated(result)
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct PasswordChangeView: View {
    private struct Result: Decodable { let success: Bool }
    @EnvironmentObject private var auth: AuthStore
    @State private var current = ""
    @State private var next = ""
    @State private var confirmation = ""
    @State private var busy = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                AccountPasswordField(title: L10n.text("当前密码"), password: $current, current: true)
                AccountPasswordField(title: L10n.text("新密码"), password: $next)
                AccountPasswordField(title: L10n.text("确认新密码"), password: $confirmation)
                if !confirmation.isEmpty && confirmation != next {
                    Text(L10n.text("两次输入的新密码不一致")).font(.footnote).foregroundStyle(Color.stateError)
                }
            } footer: {
                Text(L10n.text("12–128 个字符，可使用密码管理器生成"))
                Text(L10n.text("修改成功后，所有设备都需要重新登录。"))
            }
            if let errorMessage { Text(L10n.lookup(errorMessage)).foregroundStyle(Color.stateError) }
            Button(busy ? L10n.text("保存中…") : L10n.text("确认修改")) { Task { await save() } }
                .frame(minHeight: 48).disabled(current.isEmpty || next.isEmpty || confirmation != next)
        }
        .disabled(busy)
        .scrollDismissesKeyboard(.interactively)
        .navigationBarBackButtonHidden(busy)
        .navigationTitle(L10n.text("修改密码"))
    }

    private func save() async {
        guard !busy else { return }
        guard next == confirmation else { errorMessage = "两次输入的新密码不一致"; return }
        busy = true
        defer { busy = false }
        let session = auth.sessionID
        do {
            let result: Result = try await APIClient.shared.request(.accountAuth(path: "password/change",
                body: ["currentPassword": current, "newPassword": next]))
            guard session == auth.sessionID else { return }
            if result.success { auth.logout(requiresLogin: true, reason: .passwordChanged) }
            else { errorMessage = "密码更新失败，请重新登录后重试" }
        } catch { errorMessage = error.localizedDescription }
    }
}
