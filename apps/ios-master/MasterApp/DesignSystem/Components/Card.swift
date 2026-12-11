//
//  Card.swift
//  MasterApp
//
//  法师端通用卡片。
//

import SwiftUI

/// 问玄东方通用卡片
struct MasterCard<Content: View>: View {
    var padding: CGFloat = AppSpacing.md
    var cornerRadius: CGFloat = AppRadius.md
    private let content: Content

    init(padding: CGFloat = AppSpacing.md,
         cornerRadius: CGFloat = AppRadius.md,
         @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .appCardSurface(cornerRadius: cornerRadius)
    }
}

#Preview {
    VStack(spacing: 12) {
        MasterCard {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.text("今日待办"))
                    .font(.cardTitle)
                    .foregroundStyle(.textPrimary)
                Text(L10n.text("3 项待处理预约"))
                    .font(AppTypography.caption)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    .padding()
    .background(Color.bgPrimary)
    .preferredColorScheme(.dark)
}
