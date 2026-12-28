import SwiftUI

struct AccountInput<Content: View>: View {
    let title: String
    var hint: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Color.textPrimary)
                .accessibilityHidden(true)
            content()
            if let hint {
                Text(hint).font(.footnote).foregroundStyle(Color.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension View {
    func accountFieldSurface() -> some View {
        self.font(.body).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 48)
            .background(Color.bgTertiary, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct AccountPasswordField: View {
    let title: String
    @Binding var password: String
    var current = false
    @State private var visible = false
    @FocusState private var editing: Bool

    var body: some View {
        AccountInput(title: title) {
            HStack(spacing: 4) {
                Group {
                    if visible {
                        TextField("", text: $password)
                    } else {
                        SecureField("", text: $password)
                    }
                }
                .focused($editing)
                .accessibilityLabel(title)
                .textContentType(current ? .password : .newPassword)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                Button {
                    let restoreFocus = editing
                    visible.toggle()
                    if restoreFocus { editing = true }
                } label: {
                    Image(systemName: visible ? "eye.slash" : "eye")
                        .frame(width: 44, height: 48).contentShape(Rectangle())
                        .foregroundStyle(Color.textSecondary)
                }
                .accessibilityLabel(visible ? L10n.text("隐藏密码") : L10n.text("显示密码"))
                .buttonStyle(.plain)
            }.accountFieldSurface()
        }
        .onDisappear { visible = false }
    }
}

struct AccountEntryFields: View {
    enum Field { case account, email, username, password, captcha, emailCode }
    let mode: String
    @Binding var account: String
    @Binding var email: String
    @Binding var username: String
    @Binding var password: String
    @Binding var human: String
    @Binding var code: String
    let captcha: String?
    let retryAt: Date
    let emailEnabled: Bool
    let reload: () -> Void
    let send: () -> Void
    @FocusState private var field: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var requiresPassword: Bool {
        mode == "login" || mode == "register" || mode == "activate" || mode == "reset"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if mode == "login" {
                AccountInput(title: L10n.text("邮箱／用户名")) {
                    TextField("", text: $account).textContentType(.username)
                        .accessibilityLabel(L10n.text("邮箱／用户名")).accountFieldSurface()
                        .focused($field, equals: .account).submitLabel(.next).onSubmit { field = .password }
                }
            } else if mode != "google" {
                AccountInput(title: L10n.text("邮箱")) {
                    TextField("", text: $email).keyboardType(.emailAddress).textContentType(.emailAddress)
                        .accessibilityLabel(L10n.text("邮箱")).accountFieldSurface()
                        .focused($field, equals: .email).submitLabel(.next)
                        .onSubmit { field = mode == "register" ? .username : requiresPassword ? .password : .captcha }
                        .onChange(of: email) { _, _ in code = "" }
                }
            }
            if mode == "register" {
                AccountInput(title: L10n.text("用户名"), hint: L10n.text("4–32 位英文字母或数字，以字母开头，不区分大小写")) {
                    TextField("", text: $username).textContentType(.username).keyboardType(.asciiCapable)
                        .accessibilityLabel(L10n.text("用户名")).accountFieldSurface()
                        .focused($field, equals: .username).submitLabel(.next).onSubmit { field = .password }
                }
            }
            if requiresPassword {
                AccountPasswordField(title: mode == "reset" ? L10n.text("新密码") : L10n.text("密码"),
                                     password: $password, current: mode == "login")
                    .focused($field, equals: .password).submitLabel(.next).onSubmit { field = .captcha }
                    .id(mode)
                if mode != "login" {
                    Text(L10n.text("12–128 个字符，可使用密码管理器生成"))
                        .font(.footnote).foregroundStyle(Color.textSecondary).padding(.top, -10)
                }
            }
            AccountInput(title: L10n.text("图片验证码")) {
                HStack(spacing: 10) {
                    TextField(L10n.text("5 位数字"), text: $human)
                        .keyboardType(.numberPad).accessibilityLabel(L10n.text("图片验证码"))
                        .focused($field, equals: .captcha).accountFieldSurface()
                        .onChange(of: human) { _, value in
                            human = String(value.filter { $0.isASCII && $0.isNumber }.prefix(5))
                            if human.count == 5 {
                                field = mode == "login" || mode == "google" || retryAt == .distantPast ? nil : .emailCode
                            }
                        }
                    Button(action: reload) {
                        Group {
                            if let raw = captcha?.split(separator: ",").last,
                               let data = Data(base64Encoded: String(raw)), let image = UIImage(data: data) {
                                Image(uiImage: image).resizable().scaledToFit()
                            } else {
                                Text(L10n.text("加载验证码")).font(.callout)
                            }
                        }.frame(maxWidth: 132, minHeight: 48, maxHeight: 48)
                            .background(Color.bgTertiary, in: RoundedRectangle(cornerRadius: 10))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }.accessibilityLabel(L10n.text("更换图片验证码"))
                }
            }
            if mode != "login" && mode != "google" {
                AccountInput(title: L10n.text("邮箱验证码")) {
                    HStack(spacing: 10) {
                        TextField(L10n.text("6 位数字"), text: $code)
                            .keyboardType(.numberPad).textContentType(.oneTimeCode)
                            .accessibilityLabel(L10n.text("邮箱验证码")).focused($field, equals: .emailCode)
                            .accountFieldSurface()
                            .onChange(of: code) { _, value in
                                code = String(value.filter { $0.isASCII && $0.isNumber }.prefix(6))
                                if code.count == 6 { field = nil }
                            }
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let seconds = max(0, Int(ceil(retryAt.timeIntervalSince(context.date))))
                            Button(action: send) {
                                Text(seconds > 0 ? L10n.text("\(seconds) 秒后重发") : L10n.text("发送验证码"))
                                    .font(.callout.weight(.medium)).monospacedDigit().frame(maxWidth: 132, minHeight: 48)
                                    .background(Color.brandDefault.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                            }.disabled(seconds > 0 || !emailEnabled || !email.contains("@") || human.count != 5)
                        }
                    }
                }
                if retryAt > .distantPast {
                    Text(L10n.text("发送后图片会更新，提交前请输入新图片验证码。"))
                        .font(.footnote).foregroundStyle(Color.textSecondary)
                }
            }
        }
        .textFieldStyle(.plain)
        .textInputAutocapitalization(.never).autocorrectionDisabled()
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: mode)
        .onChange(of: mode) { _, _ in field = nil }
        .onChange(of: retryAt) { _, _ in field = .captcha }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(L10n.text("完成")) { field = nil }
            }
        }
    }
}


extension View {
    @ViewBuilder
    func accountSubmitStyle() -> some View {
        if #available(iOS 26, *) {
            self.buttonStyle(.glassProminent).tint(Color.brandDefault)
        } else {
            self.buttonStyle(.borderedProminent).tint(Color.brandDefault)
        }
    }
}
