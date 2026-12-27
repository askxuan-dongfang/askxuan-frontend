//
//  TempleDetailView.swift
//  DongFangApp
//
//  寺院详情页：Hero 大图 + 信息栏 + 4 Tab 切换 + 底部预约按钮。
//

import SwiftUI

struct TempleDetailView: View {
    @State private var catalog = CustomerCatalog()
    private var templeKey: CustomerCatalog.Key { .init(.temple, templeId) }
    private var title: String { catalog.text(templeKey, viewModel.temple?.name ?? templeName) }
    private var keys: [CustomerCatalog.Key] {
        [templeKey] + viewModel.services.map { .init(.service, $0.id) } + viewModel.masters.map { .init(.master, $0.id) }
    }
    let templeId: String
    let templeName: String

    @StateObject private var viewModel = TempleDetailViewModel()
    @State private var isFavorited: Bool = false
    @Environment(\.dismiss) private var dismiss

    private let tabs = ["基础信息", "公共服务", "大师团队", "文创"]

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    heroSection
                    infoBar
                    if let errorMessage = viewModel.errorMessage, viewModel.temple == nil, !viewModel.isLoading {
                        loadFailurePanel(errorMessage)
                    } else {
                        tabBar
                        tabContent
                        NativePublicReviews(master: false, code: templeId)
                    }
                    Spacer(minLength: 100)
                }
            }
            .ignoresSafeArea(edges: .top)

            if viewModel.isLoading, viewModel.temple == nil {
                ProgressView(L10n.text("正在加载寺院信息"))
                    .tint(Color.brandDefault)
                    .padding(AppSpacing.xl)
                    .background(Color.bgSecondary)
                    .cornerRadius(AppRadius.md)
            }
        }
        .background(Color.bgPrimary)
        .toolbar(.hidden, for: .navigationBar)
        .customerCatalog($catalog, keys: keys)
        .task {
            if viewModel.temple == nil { await viewModel.load(id: templeId) }
            await syncFavoriteState()
        }
        .boardVisit(.wish)
        .navigationDestination(for: Master.self) { master in
            MasterProfileView(masterId: master.id)
        }
        .navigationDestination(for: HomeRoute.self) { route in
            switch route {
            case .booking(let master): BookingView(master: master)
            default: EmptyView()
            }
        }
    }

    // MARK: - Hero
    private var heroSection: some View {
        ZStack(alignment: .top) {
            RemoteImage(urlString: viewModel.temple?.coverImage, placeholderIcon: "building.columns.fill")
                .frame(height: 220)
                .overlay(
                    LinearGradient(colors: [.clear, Color.bgPrimary],
                                   startPoint: .center, endPoint: .bottom)
                        .frame(height: 220)
                )

            HStack {
                DFBackButton()

                Spacer()

                Button {
                    toggleFavorite()
                } label: {
                    Image(systemName: isFavorited ? "bookmark.fill" : "bookmark")
                        .font(AppTypography.reading.weight(.semibold))
                        .foregroundStyle(isFavorited ? Color.brandDefault : Color.accentDefault)
                        .frame(width: 36, height: 36)
                        .background(Color.bgPrimary.opacity(0.6))
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.top, 56)
        }
        .frame(height: 220)
    }

    // MARK: - 收藏
    private func syncFavoriteState() async {
        if let resp: TempleFavoritesResponse = try? await APIClient.shared.request(.templeFavorites) {
            isFavorited = resp.list.contains { $0.id == templeId }
        }
    }

    private func toggleFavorite() {
        let target = !isFavorited
        isFavorited = target
        Task {
            do {
                if target {
                    let _: FavoriteResponse = try await APIClient.shared.request(.templeFavorite(templeId))
                } else {
                    let _: FavoriteResponse = try await APIClient.shared.request(.templeUnfavorite(templeId))
                }
            } catch {
                // 失败回滚状态
                isFavorited = !target
            }
        }
    }

    // MARK: - 信息栏
    private var infoBar: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.title(22))
                .foregroundStyle(Color.accentDefault)

            HStack(spacing: AppSpacing.sm) {
                Text(L10n.lookup(viewModel.temple?.region ?? ""))
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.textTertiary)
                Text("·").font(AppTypography.caption).foregroundStyle(Color.textTertiary)
                Text(L10n.lookup(viewModel.temple?.sect ?? ""))
                    .font(AppTypography.micro.weight(.medium))
                    .foregroundStyle(Color.brandDefault)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Color.brandDefault.opacity(0.15))
                    .clipShape(Capsule())

                Spacer()

                Text("★ \(viewModel.temple?.ratingText ?? "5.0")")
                    .font(AppTypography.supporting.weight(.semibold))
                    .foregroundStyle(Color.accentDefault)
            }

            if let desc = viewModel.temple?.description {
                Text(catalog.text(templeKey, desc, field: "description"))
                    .font(AppTypography.body)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(3)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, AppSpacing.md)
    }

    // MARK: - Tab
    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { index, title in
                let isSelected = viewModel.selectedTab == index
                Button {
                    AppMotion.perform { viewModel.selectedTab = index }
                } label: {
                    VStack(spacing: 6) {
                        Text(L10n.lookup(title))
                            .font(AppTypography.body.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Color.brandDefault : Color.textTertiary)
                        Capsule()
                            .fill(isSelected ? Color.brandDefault : Color.clear)
                            .frame(width: 24, height: 3)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.plain)
            }
        }
        .background(Color.bgPrimary)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.borderDivider).frame(height: 1) }
        .padding(.top, AppSpacing.lg)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch viewModel.selectedTab {
        case 0: basicInfoPanel
        case 1: servicesPanel
        case 2: mastersPanel
        case 3: productsPanel
        default: EmptyView()
        }
    }

    private var basicInfoPanel: some View {
        VStack(spacing: 0) {
            infoRow(label: L10n.text("寺院名称"), value: title)
            infoRow(label: L10n.text("所属地区"), value: viewModel.temple?.region ?? "—")
            infoRow(label: L10n.text("宗教类型"), value: viewModel.temple?.type ?? "—")
            infoRow(label: L10n.text("所属教派"), value: viewModel.temple?.sect ?? "—")
            infoRow(label: L10n.text("详细地址"), value: catalog.text(templeKey, viewModel.temple?.address ?? "—", field: "address"))
            infoRow(label: L10n.text("运营状态"), value: viewModel.temple?.status ?? "正常", isLast: true)

            if !viewModel.images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppSpacing.md) {
                        ForEach(viewModel.images) { image in
                            RemoteImage(urlString: image.url, placeholderIcon: "building.columns.fill")
                                .frame(width: 220, height: 132)
                                .clipShape(RoundedRectangle(cornerRadius: AppRadius.md))
                        }
                    }
                    .padding(.horizontal, AppSpacing.lg)
                }
                .padding(.top, AppSpacing.lg)
            }
        }
    }

    private func loadFailurePanel(_ message: String) -> some View {
        VStack(spacing: AppSpacing.md) {
            DFEmptyState(icon: "exclamationmark.triangle", title: L10n.text("寺院信息加载失败"), subtitle: message)
            Button(L10n.text("重新加载")) {
                Task { await viewModel.load(id: templeId) }
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.brandDefault)
        }
        .padding(.top, AppSpacing.xl)
    }

    private func infoRow(label: String, value: String, isLast: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                Text(L10n.lookup(label)).font(AppTypography.supporting).foregroundStyle(Color.textTertiary)
                Spacer()
                Text(L10n.lookup(value))
                    .font(AppTypography.body)
                    .foregroundStyle(Color.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 220, alignment: .trailing)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, 14)

            if !isLast {
                Rectangle().fill(Color.borderDivider).frame(height: 1).padding(.leading, AppSpacing.lg)
            }
        }
        .background(Color.bgSecondary)
        .cornerRadius(AppRadius.md)
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, AppSpacing.md)
    }

    private var servicesPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(L10n.text("寺院公共服务"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal, AppSpacing.lg)
                .padding(.top, AppSpacing.md)

            if viewModel.services.contains(where: { $0.status == "on_shelf" }) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: AppSpacing.md), count: 2),
                          spacing: AppSpacing.md) {
                    ForEach(viewModel.services.filter { $0.status == "on_shelf" }) { service in
                        serviceGridItem(service)
                    }
                }
                .padding(.horizontal, AppSpacing.lg)
            } else {
                DFEmptyState(icon: "calendar.badge.exclamationmark", title: L10n.text("暂无可预约服务"), subtitle: L10n.text("以寺院实际开通项目为准"))
            }
        }
    }

    private func serviceGridItem(_ service: TempleServiceInfo) -> some View {
        Group {
            if let type = ServiceType.from(serviceCode: service.serviceCode) {
                // 双轨制：寺院公共服务 → 服务页携带寺院上下文（本寺价格 + 本寺法师 + 立即预约）
                NavigationLink {
                    ServiceContainerView(serviceType: type, templeId: templeId, templeName: templeName)
                } label: {
                    serviceCard(service, type: type)
                }
            } else {
                NavigationLink {
                    BookingView(templeId: templeId, templeName: viewModel.temple?.name ?? templeName,
                                recommendedService: service.serviceCode, date: nil, slot: nil)
                        .requireAuth(title: L10n.text("登录后预约服务"))
                } label: { serviceCard(service, type: nil) }
            }
        }
        .buttonStyle(.plain)
    }

    private func serviceCard(_ service: TempleServiceInfo, type: ServiceType?) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            ZStack {
                RoundedRectangle(cornerRadius: AppRadius.md)
                    .fill(Color.brandDefault.opacity(0.12))
                Image(systemName: type?.iconName ?? "hands.and.sparkles")
                    .font(.system(size: 18))
                    .foregroundStyle(Color.brandDefault)
            }
            .frame(width: 36, height: 36)

            Text(catalog.text(.init(.service, service.id), service.serviceName))
                .font(AppTypography.body.weight(.semibold))
                .foregroundStyle(Color.textPrimary)
            Text(L10n.text("立即预约"))
                .font(AppTypography.supporting.weight(.semibold))
                .foregroundStyle(Color.brandDefault)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.lg)
        .background(Color.bgSecondary)
        .cornerRadius(AppRadius.md)
    }

    private var mastersPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(L10n.text("驻寺大师"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal, AppSpacing.lg)
                .padding(.top, AppSpacing.md)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.md) {
                    ForEach(Array(viewModel.masters.prefix(4))) { master in
                        NavigationLink(value: master) {
                            VStack(spacing: 6) {
                                RemoteAvatar(urlString: master.avatar, size: 64)
                                Text(catalog.text(.init(.master, master.id), master.dharmaName))
                                    .font(AppTypography.supporting.weight(.semibold))
                                    .foregroundStyle(Color.textPrimary)
                                    .lineLimit(1)
                                Text(L10n.lookup(master.position))
                                    .font(AppTypography.micro)
                                    .foregroundStyle(Color.brandDefault)
                                    .padding(.horizontal, 8).padding(.vertical, 2)
                                    .background(Color.brandDefault.opacity(0.15))
                                    .clipShape(Capsule())
                                Text(L10n.lookup(master.specialtiesText))
                                    .font(AppTypography.micro)
                                    .foregroundStyle(Color.textTertiary)
                                    .lineLimit(1)
                            }
                            .frame(width: 110)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, AppSpacing.lg)
            }
        }
    }

    private var productsPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(L10n.text("文创法物"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal, AppSpacing.lg)
                .padding(.top, AppSpacing.md)

            NavigationLink {
                ShopView()
            } label: {
                Label(L10n.text("浏览商城法物"), systemImage: "bag")
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.brandDefault)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.lg)
            }
        }
    }
}

#Preview {
    NavigationStack { TempleDetailView(templeId: "T001", templeName: "灵隐寺") }
        .preferredColorScheme(.dark)
}
