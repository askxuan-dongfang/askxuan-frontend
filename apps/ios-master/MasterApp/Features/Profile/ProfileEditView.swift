//
//  ProfileEditView.swift
//  MasterApp
//
//  资料编辑（页面 13）。
//  PUT admin/masters/profile（bio / specialties / avatar / pricing）。
//

import SwiftUI
import Combine

@MainActor
final class ProfileEditViewModel: ObservableObject {
    @Published var bio: String = ""
    @Published var specialties: [String] = []
    let avatarDraft: AvatarDraftState
    @Published var pricing: String = ""
    @Published var isSaving: Bool = false
    @Published var message: String? = nil

    private let apiClient: APIClient

    init(profile: MasterProfile?, apiClient: APIClient = .shared) {
        self.apiClient = apiClient
        self.bio = profile?.bio ?? ""
        self.specialties = profile?.specialties ?? []
        self.avatarDraft = AvatarDraftState(url: profile?.avatar ?? "")
        self.pricing = profile?.pricing ?? ""
    }

    func save(skillsOnly: Bool) async -> Bool {
        guard !isSaving else { return false }
        defer { isSaving = false }
        isSaving = true
        message = nil
        do {
            var req = MasterProfileUpdateRequest(specialties: specialties)
            if !skillsOnly {
                req.bio = bio
                req.avatar = try await avatarDraft.resolve()
                req.pricing = pricing
            }
            let _: MasterProfile = try await apiClient.request(.masterProfileUpdate(req))
            return true
        } catch let error as APIError {
            message = error.errorDescription
        } catch {
            message = "保存失败：\(error.localizedDescription)"
        }
        return false
    }
}

struct ProfileEditView: View {
    let profile: MasterProfile?
    let editAvatar: Bool
    let skillsOnly: Bool
    @StateObject private var viewModel: ProfileEditViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var avatarChanged = false

    init(profile: MasterProfile?, editAvatar: Bool = false, skillsOnly: Bool = false) {
        self.profile = profile
        self.editAvatar = editAvatar
        self.skillsOnly = skillsOnly
        _viewModel = StateObject(wrappedValue: ProfileEditViewModel(profile: profile))
    }

    private var changed: Bool {
        if viewModel.specialties != (profile?.specialties ?? []) { return true }
        guard !skillsOnly else { return false }
        return avatarChanged || viewModel.bio != (profile?.bio ?? "") || viewModel.pricing != (profile?.pricing ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: AppSpacing.lg) {
                if !skillsOnly {
                    MasterCard(padding: AppSpacing.lg) {
                        AvatarPhotoField(draft: viewModel.avatarDraft, disabled: viewModel.isSaving, initialOpen: editAvatar)
                    }
                    if let profile {
                        MasterCard(padding: AppSpacing.md) {
                            VStack(spacing: 12) {
                                LabeledContent(L10n.text("用户名")) { ProfileUsername() }
                                LabeledContent(L10n.text("法号"), value: profile.dharmaName)
                                LabeledContent(L10n.text("俗名"), value: profile.layName.isEmpty ? L10n.text("未填写") : profile.layName)
                                LabeledContent(L10n.text("职位"), value: profile.position.isEmpty ? L10n.text("未填写") : profile.position)
                                LabeledContent(L10n.text("宗派"), value: profile.sect.isEmpty ? L10n.text("未填写") : profile.sect)
                                LabeledContent(L10n.text("认证状态"), value: L10n.lookup(profile.authStatusText))
                                Text(L10n.text("身份资料由认证记录维护")).font(.caption).foregroundStyle(Color.textSecondary)
                            }.foregroundStyle(Color.textPrimary)
                        }
                    }

                    // 简介
                    MasterCard(padding: AppSpacing.md) {
                        VStack(alignment: .leading, spacing: AppSpacing.md) {
                            HStack(spacing: 6) {
                                Image(systemName: "text.alignleft")
                                    .font(AppTypography.body)
                                    .foregroundStyle(.accentDefault)
                                Text(L10n.text("个人简介"))
                                    .font(.cardTitle)
                                    .foregroundStyle(.textPrimary)
                            }
                            TextEditor(text: $viewModel.bio)
                                .accessibilityLabel(L10n.text("个人简介"))
                                .font(AppTypography.body)
                                .foregroundStyle(.textPrimary)
                                .frame(minHeight: 100)
                                .padding(AppSpacing.sm)
                                .scrollContentBackground(.hidden)
                                .background(Color.bgTertiary, in: RoundedRectangle(cornerRadius: AppRadius.md))
                        }
                    }
                }
                MasterCard(padding: AppSpacing.md) {
                    ProfileSpecialtyPicker(selection: $viewModel.specialties)
                }

                if !skillsOnly {
                    // 定价
                    MasterCard(padding: AppSpacing.md) {
                        VStack(alignment: .leading, spacing: AppSpacing.md) {
                            HStack(spacing: 6) {
                                Image(systemName: "tag")
                                    .font(AppTypography.body)
                                    .foregroundStyle(.accentDefault)
                                Text(L10n.text("定价说明"))
                                    .font(.cardTitle)
                                    .foregroundStyle(.textPrimary)
                            }
                            TextEditor(text: $viewModel.pricing)
                                .accessibilityLabel(L10n.text("定价说明"))
                                .font(AppTypography.body)
                                .foregroundStyle(.textPrimary)
                                .frame(minHeight: 80)
                                .padding(AppSpacing.sm)
                                .background(Color.bgTertiary)
                                .cornerRadius(AppRadius.md)
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppRadius.md)
                                        .stroke(Color.borderDefault, lineWidth: 1)
                                )
                        }
                    }
                }
            }
            .disabled(viewModel.isSaving)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.bottom, AppSpacing.xl)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: AppSpacing.sm) {
                if let msg = viewModel.message {
                    Text(L10n.lookup(msg))
                        .font(AppTypography.caption)
                        .foregroundStyle(Color.stateError)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                PrimaryButton(title: L10n.text("保存资料"), icon: "checkmark.circle.fill",
                              isLoading: viewModel.isSaving) {
                    Task {
                        if await viewModel.save(skillsOnly: skillsOnly) { dismiss() }
                    }
                }
            }
            .disabled(viewModel.isSaving)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
            .background(.regularMaterial)
        }
        .background(Color.bgPrimary)
        .scrollDismissesKeyboard(.interactively)
        .workspaceTitle(L10n.text(skillsOnly ? "专长管理" : "编辑资料"))
        .navigationBarTitleDisplayMode(.inline)

        .modifier(MasterDraftGuard(changed: changed, saving: viewModel.isSaving))
        .onReceive(viewModel.avatarDraft.$image.combineLatest(viewModel.avatarDraft.$url)) { image, url in
            avatarChanged = image != nil || url != (profile?.avatar ?? "")
        }
    }
}

#Preview {
    NavigationStack {
        ProfileEditView(profile: nil)
    }
    .preferredColorScheme(.dark)
}


/// Only intercept Back when the editor contains a draft. Otherwise keep the system swipe gesture.
struct MasterDraftGuard: ViewModifier {
    let changed: Bool
    let saving: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false

    func body(content: Content) -> some View {
        content
            .interactiveDismissDisabled(changed || saving)
            .navigationBarBackButtonHidden(changed || saving)
            .toolbar {
                if changed || saving {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(L10n.text("返回"), systemImage: "chevron.backward") { confirm = true }
                            .disabled(saving)
                    }
                }
            }
            .confirmationDialog(L10n.text("放弃尚未保存的修改？"), isPresented: $confirm, titleVisibility: .visible) {
                Button(L10n.text("放弃修改"), role: .destructive) { dismiss() }
                Button(L10n.text("继续编辑"), role: .cancel) {}
            }
    }
}
