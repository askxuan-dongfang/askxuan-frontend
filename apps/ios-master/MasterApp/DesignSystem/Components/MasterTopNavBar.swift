//
//  MasterTopNavBar.swift
//  MasterApp
//
//  MasterTopNavBar 通用顶部导航栏：返回、标题和页面操作共用一行。
//  对齐 C 端 DFTopNavBar 设计，使用法师端 design tokens。
//  标题字体使用 AppTypography.navigation 语义角色。
//  背景延伸至状态栏（ignoresSafeArea(.top)），内容高度随动态字体扩展。
//

import SwiftUI

struct MasterTopNavBar<Leading: View, Trailing: View>: View {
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
                Image("brand-logo").resizable().scaledToFit()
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
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color.accentDefault)
                .frame(width: 44, height: 44)
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(BackPressButtonStyle())
        .accessibilityLabel(L10n.text("返回"))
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

extension MasterTopNavBar where Leading == EmptyView, Trailing == EmptyView {
    init(_ title: String, showsBackButton: Bool = true) {
        self.init(title, showsBackButton: showsBackButton,
                  leading: { EmptyView() },
                  trailing: { EmptyView() })
    }
}
