//
//  TopNavBar.swift
//  DongFangApp
//
//  DFTopNavBar 通用顶部导航栏：返回、标题和页面操作共用一行。
//

import SwiftUI

struct DFTopNavBar<Leading: View, Trailing: View>: View {
    let title: String
    let showsBackButton: Bool
    let leading: Leading
    let trailing: Trailing

    init(_ title: String,
         showsBackButton: Bool = true,
         @ViewBuilder leading: () -> Leading,
         @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.showsBackButton = showsBackButton
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 6) {
            if showsBackButton {
                BackButton()
            } else {
                leading
                Image(title == "东方珠作" ? "brand-atelier" : "brand-logo").resizable().scaledToFit()
                    .frame(width: 26, height: 26)
                    .accessibilityHidden(true)
            }
            Text(L10n.lookup(title))
                .font(AppTypography.navigation)
                .foregroundStyle(Color.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            trailing
                .frame(minWidth: Trailing.self == EmptyView.self ? 0 : 44, minHeight: 44)
                .layoutPriority(1)
        }
        .padding(.leading, showsBackButton ? 6 : AppSpacing.lg)
        .padding(.trailing, AppSpacing.lg)
        .frame(minHeight: max(44, AppSpacing.navTop))
        .liquidGlassBackground(0.9)
        .background(NativeNavigationBridge(isRoot: !showsBackButton).frame(width: 0, height: 0))
    }
}

private struct BackButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        DFBackButton()
    }
}

/// Shared 44-point back control; native NavigationStack gestures remain unchanged.
struct DFBackButton: View {
    var label = "返回"
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color.accentDefault)
                .frame(width: 44, height: 44)
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(BackPressButtonStyle())
        .accessibilityLabel(L10n.lookup(label))
    }
}

private struct BackPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : AppMotion.press, value: configuration.isPressed)
    }
}

extension DFTopNavBar where Leading == EmptyView, Trailing == EmptyView {
    init(_ title: String, showsBackButton: Bool = true) {
        self.init(title, showsBackButton: showsBackButton,
                  leading: { EmptyView() },
                  trailing: { EmptyView() })
    }
}
