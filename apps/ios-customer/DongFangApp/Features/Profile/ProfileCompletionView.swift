import SwiftUI

struct ProfileCompletionView: View {
    let onDone: () -> Void
    @EnvironmentObject private var authStore: AuthStore
    @StateObject private var avatar = AvatarDraftState()
    @State private var nickname = ""
    @State private var busy = false
    @State private var error: String?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(L10n.text("首次登录")).font(.caption).foregroundStyle(Color.accentDefault)
                Text(L10n.text("认识一下你")).font(.title2.weight(.semibold)).foregroundStyle(Color.textPrimary)
                Text(L10n.text("已为你随机取了一个昵称。可以直接使用，也能在“我的”里随时修改。"))
                    .font(.callout).foregroundStyle(Color.textSecondary)
                AvatarPhotoField(draft: avatar, disabled: busy)
                AccountInput(title: L10n.text("昵称")) {
                    TextField("", text: $nickname).accessibilityLabel(L10n.text("昵称"))
                        .textContentType(.nickname).accountFieldSurface().disabled(busy)
                }
                if let error { Text(L10n.lookup(error)).font(.callout).foregroundStyle(Color.stateError) }
                Button(L10n.lookup(busy ? L10n.text("正在保存…") : error == nil ? L10n.text("保存并进入") : L10n.text("重试保存"))) { Task { await save() } }
                    .buttonStyle(.borderedProminent).tint(Color.brandDefault).frame(minHeight: 48)
                    .disabled(busy || nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(L10n.text("保留随机昵称"), action: onDone).frame(minHeight: 48).tint(Color.accentDefault).disabled(busy)
            }.padding(24).frame(maxWidth: 480).frame(maxWidth: .infinity)
        }.scrollDismissesKeyboard(.interactively).background(Color.bgPrimary).navigationBarBackButtonHidden(busy)
        .task { nickname = authStore.nickname }
    }
    private func save() async {
        guard !busy else { return }; busy = true; error = nil
        defer { busy = false }
        do {
            let url = try await avatar.resolve()
            let request = UpdateProfileRequest(nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines), avatar: url, gender: nil, birthday: nil, region: nil, bio: nil)
            let profile: UserProfile = try await APIClient.shared.request(.updateProfile(request))
            authStore.updateCachedProfile(nickname: profile.nickname, avatar: profile.avatar, mobile: profile.mobile)
            onDone()
        } catch { self.error = error.localizedDescription }
    }
}
