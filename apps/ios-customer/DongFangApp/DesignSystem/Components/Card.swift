//
//  Card.swift
//  DongFangApp
//
//  DFCard 通用卡片组件。
//

import SwiftUI

/// 带留白、沿用当前主题纸色与细边的内容卡片。
struct DFCard<Content: View>: View {
    var padding: CGFloat
    var cornerRadius: CGFloat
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
