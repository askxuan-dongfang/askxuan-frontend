//
//  PrimaryButton.swift
//  MasterApp
//
//  主/次按钮组件：
//  - PrimaryButton：主题品牌色 + 白色文字 + 圆角 + 至少 48pt 触控高度
//  - SecondaryButton：描边琉璃金 + 透明背景 + 金色文字
//

import SwiftUI

/// 主按钮：与 H5 一致的实色品牌背景 + 白色文字
struct PrimaryButton: View {
    let title: String
    var icon: String? = nil
    var isEnabled: Bool = true
    var isLoading: Bool = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: {
            guard isEnabled, !isLoading else { return }
            action()
        }) {
            ZStack {
                HStack(spacing: 6) {
                    if let icon { Image(systemName: icon) }
                    Text(L10n.lookup(title))
                }
                .opacity(isLoading ? 0 : 1)
                if isLoading {
                    HStack(spacing: 8) {
                        ProgressView().tint(Color.textOnBrand)
                        Text(L10n.text("处理中…"))
                    }
                    .transition(.opacity)
                }
            }
            .font(AppTypography.control)
            .animation(reduceMotion ? nil : AppMotion.selection, value: isLoading)
            .foregroundStyle(Color.textOnBrand)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
            .background(Color.brandDefault)
            .cornerRadius(AppRadius.md)
            .opacity(isEnabled ? 1.0 : 0.5)
        }
        .buttonStyle(CardPressButtonStyle(prominent: true))
        .accessibilityLabel(L10n.lookup(title))
        .accessibilityValue(isLoading ? L10n.text("正在处理") : "")
        .disabled(!isEnabled || isLoading)
    }
}

/// 次按钮：柔和背景 + 金色文字，保留完整点击区域
struct SecondaryButton: View {
    let title: String
    var icon: String? = nil
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: {
            guard isEnabled else { return }
            action()
        }) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(AppTypography.control)
                }
                Text(L10n.lookup(title))
                    .font(AppTypography.control)
            }
            .foregroundStyle(Color.accentDefault)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
            .background(Color.bgTertiary, in: RoundedRectangle(cornerRadius: AppRadius.md))
            .overlay { RoundedRectangle(cornerRadius: AppRadius.md).strokeBorder(Color.borderDefault).allowsHitTesting(false) }
            .opacity(isEnabled ? 1.0 : 0.5)
        }
        .buttonStyle(CardPressButtonStyle())
        .disabled(!isEnabled)
    }
}

/// A secondary action uses a quiet fill while its tint and state remain visible.
struct SecondaryActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = isEnabled && configuration.isPressed
        configuration.label
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(Color.stateError) : AnyShapeStyle(.tint))
            .background(Color.bgTertiary, in: RoundedRectangle(cornerRadius: AppRadius.md))
            .opacity(isEnabled ? (pressed ? 0.82 : 1) : 0.5)
            .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : AppMotion.press, value: pressed)
    }
}

#Preview {
    VStack(spacing: 16) {
        PrimaryButton(title: L10n.text("确认接单")) {}
        PrimaryButton(title: L10n.text("提交"), icon: "checkmark.circle.fill") {}
        PrimaryButton(title: L10n.text("加载中..."), isLoading: true) {}
        PrimaryButton(title: L10n.text("不可用"), isEnabled: false) {}
        SecondaryButton(title: L10n.text("查看详情")) {}
    }
    .padding()
    .background(Color.bgPrimary)
    .preferredColorScheme(.dark)
}
