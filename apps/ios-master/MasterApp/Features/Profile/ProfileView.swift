//
//  ProfileView.swift
//  MasterApp
//
//  法师主页（页面 12）：资料展示 + 功能入口。
//  GET admin/masters/profile
//

import SwiftUI

@MainActor
final class ProfileViewModel: ObservableObject {
    @Published var profile: MasterProfile?
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil

    private let apiClient: APIClient

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let profile: MasterProfile = try await apiClient.request(.masterProfile)
            self.profile = profile
        } catch let error as APIError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = "加载失败：\(error.localizedDescription)"
        }
        isLoading = false
    }
}

private struct ProfileMenuItem {
    let icon: String
    let label: String
    let iconColor: Color
    let iconBgColor: Color
    let extra: String?
}

struct ProfileView: View {
    /// 从工作台「个人主页」push 进入时为 true（Tab 根页面为 false，无需返回）
    var showsBackButton: Bool = false

    @StateObject private var viewModel = ProfileViewModel()
    @State private var confirmingLogout = false

    private let menuItems: [ProfileMenuItem] = [
        ProfileMenuItem(icon: "star.fill", label: L10n.text("专长管理"),
                     iconColor: Color(hex: "5B7AAA"),
                     iconBgColor: Color(hex: "5B7AAA").opacity(0.12),
                     extra: nil),
        ProfileMenuItem(icon: "tag.fill", label: L10n.text("服务与价格"),
                     iconColor: Color(hex: "7A8FA6"),
                     iconBgColor: Color(hex: "7A8FA6").opacity(0.12),
                     extra: nil),
        ProfileMenuItem(icon: "yensign", label: L10n.text("参考档位与说明"),
                     iconColor: .brandDefault,
                     iconBgColor: Color.brandDefault.opacity(0.12),
                     extra: nil),
        ProfileMenuItem(icon: "creditcard.fill", label: L10n.text("我的收支记录"),
                     iconColor: .stateWarning,
                     iconBgColor: Color.stateWarning.opacity(0.12),
                     extra: nil),
        ProfileMenuItem(icon: "bubble.left.fill", label: L10n.text("评价管理"),
                     iconColor: .stateSuccess,
                     iconBgColor: Color.stateSuccess.opacity(0.12),
                     extra: nil),
        ProfileMenuItem(icon: "gearshape.fill", label: L10n.text("设置"),
                     iconColor: .textTertiary,
                     iconBgColor: Color.textTertiary.opacity(0.15),
                     extra: nil)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                profileCard
                VStack(spacing: 0) {
                    NavigationLink { MediaStudioView() } label: {
                        Label(L10n.text("内容与直播"), systemImage: "video.badge.waveform")
                            .frame(maxWidth: .infinity, alignment: .leading).padding(AppSpacing.lg).contentShape(Rectangle())
                    }
                    Divider().padding(.leading, AppSpacing.lg)
                    NavigationLink { GrowthProviderView().id(AuthStore.shared.sessionID) } label: {
                        Label(L10n.text("成长优惠参与"), systemImage: "leaf")
                            .frame(maxWidth: .infinity, alignment: .leading).padding(AppSpacing.lg).contentShape(Rectangle())
                    }
                }
                .buttonStyle(CardPressButtonStyle())
                .appCardSurface()
                .padding(.horizontal, AppSpacing.lg)
                .padding(.top, AppSpacing.lg)
                menuGroup
                Button(L10n.text("退出登录"), role: .destructive) { confirmingLogout = true }
                    .frame(minHeight: 48).padding(.top, 12)
                    .confirmationDialog(L10n.text("确认退出登录？"), isPresented: $confirmingLogout, titleVisibility: .visible) {
                        Button(L10n.text("退出登录"), role: .destructive) { AuthStore.shared.logout() }
                        Button(L10n.text("取消"), role: .cancel) {}
                    }
            }
            .padding(.bottom, 70)
        }
        .softScrollEdge(.bottom)
        .background(Color.bgPrimary)
        .toolbar(showsBackButton ? .visible : .hidden, for: .navigationBar)
        .workspaceTitle(L10n.lookup(showsBackButton ? L10n.text("个人主页") : ""))
        .task { await viewModel.load() }
        .refreshable { await viewModel.load() }
    }

    // MARK: - 法师资料卡片

    private var profileCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: AppSpacing.lg) {
                AvatarPhotoButton(url: viewModel.profile?.avatar ?? "", size: 68) { url in
                    let updated: MasterProfile = try await APIClient.shared.request(.masterProfileUpdate(MasterProfileUpdateRequest(avatar: url)))
                    viewModel.profile = updated
                }
                .disabled(viewModel.profile == nil)

                VStack(alignment: .leading, spacing: 5) {
                    Text(viewModel.profile?.dharmaName ?? L10n.text("法师资料"))
                        .font(.pageTitle).foregroundStyle(Color.textPrimary)
                    ProfileUsername()
                    if let profile = viewModel.profile {
                        Text([L10n.text(profile.manageBy == "platform" ? "独立执业" : profile.templeId.isEmpty ? "未关联寺院" : "寺院纳管"), profile.position]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(AppTypography.caption).foregroundStyle(Color.textSecondary)
                        Label(L10n.lookup(profile.authStatusText), systemImage: "person.text.rectangle")
                            .font(AppTypography.caption).foregroundStyle(Color.accentDefault)
                    } else if viewModel.isLoading {
                        ProgressView()
                    }
                }
                Spacer(minLength: 0)
            }
            if let message = viewModel.errorMessage {
                Text(L10n.lookup(message)).font(.footnote).foregroundStyle(Color.stateError)
                Button(L10n.text("重试")) { Task { await viewModel.load() } }.frame(minHeight: 44)
            }
            ProfileQuickActions(editTitle: L10n.text("个人资料"), enabled: viewModel.profile != nil) {
                ProfileEditView(profile: viewModel.profile)
            }
            .padding(.top, AppSpacing.lg)
        }
        .padding(AppSpacing.lg)
        .appCardSurface(cornerRadius: AppRadius.lg)
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, AppSpacing.lg)
    }

    // MARK: - 菜单列表

    private var menuGroup: some View {
        VStack(spacing: 0) {
            ForEach(menuItems.indices, id: \.self) { index in
                let item = menuItems[index]
                menuRow(item, isLast: index == menuItems.count - 1, index: index)
                    .disabled(index == 0 && viewModel.profile == nil)
            }
        }
        .appCardSurface()
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, AppSpacing.lg)
    }

    private func menuRow(_ item: ProfileMenuItem, isLast: Bool, index: Int) -> some View {
        NavigationLink {
            menuDestination(for: index)
        } label: {
            HStack(spacing: AppSpacing.md) {
                // 图标
                Image(systemName: item.icon)
                    .font(.system(size: 18))
                    .foregroundStyle(item.iconColor)
                    .frame(width: 36, height: 36)
                    .background(item.iconBgColor)
                    .cornerRadius(AppRadius.md)

                // 标签
                Text(L10n.lookup(item.label))
                    .font(AppTypography.body.weight(.medium))
                    .foregroundStyle(.textPrimary)

                Spacer()

                // 额外信息
                if let extra = item.extra {
                    Text(L10n.lookup(extra))
                        .font(AppTypography.caption)
                        .foregroundStyle(.textTertiary)
                        .padding(.trailing, AppSpacing.sm)
                }

                // 箭头
                Image(systemName: "chevron.right")
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(.textTertiary)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, 14)
            .background(Color.bgSecondary)
            .overlay(alignment: .bottom) {
                if !isLast {
                    Rectangle()
                        .fill(Color.borderDefault)
                        .frame(height: 1)
                        .padding(.leading, 60)
                }
            }
        }
        .buttonStyle(CardPressButtonStyle())
    }

    // MARK: - 菜单导航目标

    @ViewBuilder
    private func menuDestination(for index: Int) -> some View {
        switch index {
        case 0:
            ProfileEditView(profile: viewModel.profile, skillsOnly: true)
        case 1:
            ServiceTagsView()
        case 2:
            PricingView()
        case 3:
            EarningsView()
        case 4:
            ReviewsView()
        case 5:
            SettingsView()
        default:
            EmptyView()
        }
    }
}

#Preview {
    NavigationStack {
        ProfileView()
    }
    .preferredColorScheme(.dark)
}
