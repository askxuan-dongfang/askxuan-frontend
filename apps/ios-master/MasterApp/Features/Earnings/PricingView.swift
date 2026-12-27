//
//  PricingView.swift
//  MasterApp
//
//  定价管理（页面 11）。
//  复用法师资料接口：GET admin/masters/profile，PUT admin/masters/profile（pricing 字段）。
//  提供常用功德金档位快捷设置 + 自定义说明文本。
//

import SwiftUI

@MainActor
final class PricingViewModel: ObservableObject {
    @Published var pricingText: String = "" { didSet { message = nil } }
    @Published var selectedTiers: [String] = []
    @Published private(set) var loaded = false
    @Published var isLoading: Bool = false
    @Published var isSaving: Bool = false
    @Published var message: String? = nil

    private let apiClient: APIClient
    private var originalPricing: String = ""

    /// 预设功德金档位
    let presetTiers: [String] = ["¥99", "¥199", "¥399", "¥699", "¥999", "¥1999"]

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    func load() async {
        isLoading = true
        message = nil
        do {
            let profile: MasterProfile = try await apiClient.request(.masterProfile)
            originalPricing = profile.pricing
            let parts = profile.pricing.components(separatedBy: "\n")
            let prefix = "功德金档位："
            let first = parts.first ?? ""
            let tiers = first.hasPrefix(prefix) ? String(first.dropFirst(prefix.count)).components(separatedBy: " / ") : []
            if !tiers.isEmpty && tiers.allSatisfy(presetTiers.contains) {
                selectedTiers = tiers
                let note = parts.dropFirst().joined(separator: "\n")
                pricingText = note.hasPrefix("说明：") ? String(note.dropFirst(3)) : note
            } else {
                pricingText = profile.pricing
                selectedTiers = []
            }
            loaded = true
        } catch let error as APIError {
            message = error.errorDescription
        } catch {
            message = "加载失败：\(error.localizedDescription)"
        }
        isLoading = false
    }

    func toggleTier(_ tier: String) {
        if selectedTiers.contains(tier) { selectedTiers.removeAll { $0 == tier } }
        else { selectedTiers.append(tier) }
        message = nil
    }

    var serialized: String {
        guard !selectedTiers.isEmpty else { return pricingText }
        return "功德金档位：" + selectedTiers.joined(separator: " / ")
            + (pricingText.isEmpty ? "" : "\n说明：" + pricingText)
    }

    var canSave: Bool { loaded && !isSaving && serialized != originalPricing }

    func save() async {
        guard canSave else { return }
        isSaving = true
        message = nil
        do {
            let req = MasterProfileUpdateRequest(pricing: serialized)
            let _: MasterProfile = try await apiClient.request(.masterProfileUpdate(req))
            originalPricing = serialized
            message = "定价已更新"
        } catch let error as APIError {
            message = error.errorDescription
        } catch {
            message = "保存失败：\(error.localizedDescription)"
        }
        isSaving = false
    }
}

struct PricingView: View {
    @StateObject private var viewModel = PricingViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: AppSpacing.lg) {
                tierSelector.disabled(!viewModel.loaded || viewModel.isSaving)
                pricingEditor.disabled(!viewModel.loaded || viewModel.isSaving)
                if !viewModel.loaded {
                    if viewModel.isLoading { ProgressView() }
                    else { Button(L10n.text("重试")) { Task { await viewModel.load() } } }
                }

                if !viewModel.selectedTiers.isEmpty {
                    Text(viewModel.selectedTiers.joined(separator: " / "))
                        .font(.callout.monospacedDigit()).foregroundStyle(Color.brandDefault)
                }

                PrimaryButton(title: L10n.text("保存说明"), icon: "checkmark.circle.fill",
                              isEnabled: viewModel.canSave,
                              isLoading: viewModel.isSaving) {
                    Task { await viewModel.save() }
                }

                if let msg = viewModel.message {
                    Text(L10n.lookup(msg))
                        .font(AppTypography.caption)
                        .foregroundStyle(msg.contains("已更新") ? .stateSuccess : .stateError)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                tipsCard
                NavigationLink(L10n.text("服务与价格")) { ServiceTagsView() }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.bottom, AppSpacing.xl)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("参考档位与说明"))
        .navigationBarTitleDisplayMode(.large)

        .task { if !viewModel.loaded { await viewModel.load() } }
        .scrollDismissesKeyboard(.interactively)
        .modifier(MasterDraftGuard(changed: viewModel.canSave, saving: viewModel.isSaving))
        .sensoryFeedback(.selection, trigger: viewModel.selectedTiers)
    }

    private var pricingEditor: some View {
        MasterCard(padding: AppSpacing.md) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(spacing: 6) {
                    Image(systemName: "tag.fill")
                        .font(AppTypography.body)
                        .foregroundStyle(.accentDefault)
                    Text(L10n.text("补充说明（选填）"))
                        .font(.cardTitle)
                        .foregroundStyle(.textPrimary)
                }
                TextEditor(text: $viewModel.pricingText)
                    .font(AppTypography.body)
                    .foregroundStyle(.textPrimary)
                    .frame(minHeight: 100)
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

    private var tierSelector: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(L10n.text("参考档位"))
                .font(.sectionTitle)
                .foregroundStyle(.textPrimary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                      spacing: AppSpacing.md) {
                ForEach(viewModel.presetTiers, id: \.self) { tier in
                    let selected = viewModel.selectedTiers.contains(tier)
                    Button {
                        AppMotion.perform { viewModel.toggleTier(tier) }
                    } label: {
                        Text(L10n.lookup(tier))
                            .font(AppTypography.body.weight(selected ? .bold : .regular))
                            .foregroundStyle(selected ? Color.textOnBrand : Color.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                selected
                                ? AnyShapeStyle(LinearGradient(colors: [.brandDefault, .brandLight],
                                                               startPoint: .leading, endPoint: .trailing))
                                : AnyShapeStyle(Color.bgSecondary)
                            )
                            .cornerRadius(AppRadius.md)
                    }
                    .buttonStyle(CardPressButtonStyle())
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var tipsCard: some View {
        MasterCard(padding: AppSpacing.md) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(.accentDefault)
                Text(L10n.text("参考档位只用于个人说明。实际收费请在「服务与价格」中设置。"))
                    .font(AppTypography.caption)
                    .foregroundStyle(.textSecondary)
            }
        }
    }
}

#Preview {
    NavigationStack {
        PricingView()
    }
    .preferredColorScheme(.dark)
}
