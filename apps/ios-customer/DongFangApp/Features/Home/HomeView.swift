//
//  HomeView.swift
//  DongFangApp
//
//  首页：
//  广告 + 找寺庙 / 找师傅 + 心愿横滑 + DIY 与广场 + 积分 + 热门推荐。
//

import SwiftUI

struct HomeView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .headline) private var entryTitleLineHeight: CGFloat = 25
    @StateObject private var viewModel = HomeViewModel()
    @EnvironmentObject private var authStore: AuthStore
    @State private var currentBanner: Int = 0
    @State private var touchingBanner = false
    @State private var catalog = CustomerCatalog()
    private var catalogKeys: [CustomerCatalog.Key] {
        let temples = viewModel.hotTemples.map { CustomerCatalog.Key(.temple, $0.id) }
        let masters = viewModel.hotMasters.map { CustomerCatalog.Key(.master, $0.id) }
        return temples + masters + viewModel.featuredDesigns.map { CustomerCatalog.Key(.design, $0.id) }
    }
    private var banners: [HomePromotion] { viewModel.banners.isEmpty ? HomePromotion.features : viewModel.banners }
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private let pageInset: CGFloat = 16
    private let columnSpacing: CGFloat = 12
    private let sectionSpacing: CGFloat = 28
    private let sectionTitleSpacing: CGFloat = 12
    private let contentCardMinHeight: CGFloat = 88

    var body: some View {
        GeometryReader { geometry in
            let viewportWidth = geometry.size.width

            ScrollView(showsIndicators: false) {
                VStack(spacing: sectionSpacing) {
                    bannerSection
                    if authStore.isLoggedIn {
                        HomeContinuation(user: authStore.userId).id(authStore.sessionID)
                    }
                    entryCardsSection(width: viewportWidth)
                    if viewModel.isLoading && viewModel.intentionEntries.isEmpty { ProgressView(L10n.text("正在加载首页")) }
                    if let error = viewModel.errorMessage {
                        HStack { Text(L10n.lookup(L10n.text("部分内容加载失败：") + error)).font(AppTypography.caption); Spacer(); Button(L10n.text("重试")) { Task { await viewModel.load() } } }.padding(16).appCardSurface().padding(.horizontal, pageInset)
                    }
                    if !viewModel.intentionEntries.isEmpty { intentionSection(width: viewportWidth) }
                    diySection
                    pointsSection
                    hotTemplesSection(width: viewportWidth)
                    hotMastersSection(width: viewportWidth)
                    NavigationLink { NativeHomeCourtyard() } label: {
                        Label(L10n.text("庭院导览"), systemImage: "building.columns")
                            .font(AppTypography.body).frame(maxWidth: .infinity, minHeight: 48)
                    }.buttonStyle(.bordered).padding(.horizontal, pageInset)
                    Color.clear.frame(height: AppSpacing.navBottom + 32)
                }
                .padding(.top, AppSpacing.sm)
                .frame(width: viewportWidth, alignment: .top)
            }
            .scrollClipDisabled(false)
            .softScrollEdge(.bottom)
            .background(Color.bgPrimary)
            .toolbar(.hidden, for: .navigationBar)
            .navigationBarHidden(true)
            .navigationBarBackButtonHidden(true)
            .safeAreaInset(edge: .top, spacing: 0) {
                headerSection
                    .frame(width: viewportWidth)
                    .background(Color.bgPrimary)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(Color.borderDivider)
                            .frame(height: 0.5)
                    }
            }
        }
        .task { await viewModel.load() }
        .customerCatalog($catalog, keys: catalogKeys)
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                await viewModel.refreshPromotions()
            }
        }
        .refreshable { await viewModel.load() }
        .navigationDestination(for: HomePromotion.self) { NativePromotionDestination(promotion: $0) }
        .navigationDestination(for: Temple.self) { temple in
            TempleDetailView(templeId: temple.id, templeName: temple.name)
        }
        .navigationDestination(for: Master.self) { master in
            MasterProfileView(masterId: master.id)
        }
        .navigationDestination(for: HomeRoute.self) { route in
            switch route {
            case .templeList:  TempleListView()
            case .masterList:  MasterListView()
            case .service(let type):
                serviceDestination(for: type)
            case .diyBracelet:
                DiyBraceletView()
            case .booking(let master):
                // 预约法师需要登录
                if authStore.isLoggedIn {
                    BookingView(master: master)
                } else {
                    LoginRequiredView(
                        icon: "calendar.badge.plus",
                        title: L10n.text("登录后预约法师"),
                        subtitle: L10n.text("在线预约，法师确认"),
                        isPresented: .constant(false)
                    )
                }
            case .belief(let entry):
                BeliefTopicView(entry: entry)
            case .templeBelief(let code):
                TempleListView(initialBeliefCode: code)
            case .masterBelief(let code):
                MasterListView(initialBeliefCode: code)
            case .intention(let entry):
                IntentionHubView(entry: entry)
            }
        }
    }

    // MARK: - 顶部品牌 + 搜索
    private var headerSection: some View {
        HStack(spacing: 8) {
            Image("brand-logo")
                .resizable()
                .scaledToFit()
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)

            Text(L10n.text("问玄东方"))
                .font(AppTypography.wordmark)
                .foregroundStyle(Color.accentDefault)
                .lineLimit(1)

            Spacer()

            NavigationLink { ShifangView() } label: {
                Label(L10n.text("在线祈福"), systemImage: "mountain.2")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(Color.accentDefault)
                    .padding(.horizontal, 10).frame(minHeight: 34)
                    .background(Color.accentDefault.opacity(0.09), in: Capsule())
                    .frame(minHeight: 44)
            }.buttonStyle(CardPressButtonStyle()).accessibilityIdentifier("home-shifang")
            NavigationLink { NativeGlobalSearchView() } label: {
                Image(systemName: "magnifyingglass")
                    .font(AppTypography.reading.weight(.medium))
                    .foregroundStyle(Color.accentDefault)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(CardPressButtonStyle())
            .accessibilityLabel(L10n.text("全站搜索"))
            .accessibilityIdentifier("home-global-search")
        }
        .padding(.horizontal, pageInset)
        .frame(height: 52)
    }

    // MARK: - 后台推荐，原生分页与导航
    private var bannerSection: some View {
        TabView(selection: $currentBanner) {
            ForEach(Array(banners.enumerated()), id: \.element.id) { index, banner in
                NavigationLink(value: banner) {
                    GeometryReader { geometry in
                    ZStack(alignment: .bottomLeading) {
                        RemoteImage(urlString: banner.imageUrl, placeholderIcon: "photo")
                            .frame(width: geometry.size.width, height: 184).clipped()
                        LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .top, endPoint: .bottom)
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L10n.text("精选推荐")).font(AppTypography.title(12, weight: .regular)).tracking(2)
                            Text(L10n.lookup(banner.title)).font(AppTypography.page).lineLimit(2)
                            Label(L10n.text("查看详情"), systemImage: "arrow.up.right").font(AppTypography.title(12, weight: .regular))
                        }.foregroundStyle(.white).padding(20).padding(.bottom, banners.count > 1 ? 12 : 0)
                    }.frame(width: geometry.size.width, height: 184).clipShape(RoundedRectangle(cornerRadius: AppRadius.lg, style: .continuous))
                    }.frame(height: 184)
                }.buttonStyle(CardPressButtonStyle())
                    .boardEntry(BoardAnalytics.board(for: banner.route), placement: .banner, enabled: banner.id > 0 && index == currentBanner)
                    .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: banners.count > 1 ? .automatic : .never))
        .frame(height: 184).padding(.horizontal, pageInset)
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in touchingBanner = true }
            .onEnded { _ in touchingBanner = false })
        .onChange(of: banners.count) { _, count in
            if currentBanner >= count { currentBanner = 0 }
        }
        .task(id: "\(currentBanner)-\(touchingBanner)-\(phase)-\(voiceOver)-\(reduceMotion)-\(banners.count)") {
            guard !touchingBanner, !voiceOver, !reduceMotion, phase == .active, banners.count > 1 else { return }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            guard banners.count > 1 else { return }
            withAnimation(AppMotion.reveal) { currentBanner = (currentBanner + 1) % banners.count }
        }
    }

    private func entryCardsSection(width: CGFloat) -> some View {
        let cardWidth = columnWidth(in: width)
        return HStack(spacing: columnSpacing) {
            NavigationLink(value: HomeRoute.templeList) {
                entryCard(photo: "temple-card-lingyinsi", title: "找寺庙", detail: "访寺院，了解文化与服务", width: cardWidth)
            }.boardEntry(.wish).accessibilityIdentifier("home-temples")
            NavigationLink(value: HomeRoute.masterList) {
                entryCard(photo: "master-profile-bg", title: "找师傅", detail: "按心愿，寻找合适的师傅", width: cardWidth)
            }.boardEntry(.wish).accessibilityIdentifier("home-masters")
        }
        .fixedSize(horizontal: false, vertical: true)
        .buttonStyle(CardPressButtonStyle())
        .padding(.horizontal, pageInset)
    }

    private func entryCard(photo: String, title: String, detail: String, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(photo)
                .resizable().scaledToFill()
                .frame(width: width, height: 75)
                .clipped().accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.lookup(title)).font(AppTypography.section).foregroundStyle(Color.textPrimary)
                Text(L10n.lookup(detail)).font(AppTypography.caption).foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
        }
        .frame(width: width, alignment: .leading)
        .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? max(184, entryTitleLineHeight * 3 + 84) : 164, maxHeight: .infinity, alignment: .topLeading)
        .appCardSurface()
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func columnWidth(in viewportWidth: CGFloat) -> CGFloat {
        max(0, (viewportWidth - pageInset * 2 - columnSpacing) / 2)
    }

    private func intentionSection(width: CGFloat) -> some View {
        let regularCardWidth = max(0, (width - pageInset * 2 - columnSpacing * 3) / 4)
        let cardWidth = dynamicTypeSize.isAccessibilitySize ? max(116, regularCardWidth) : regularCardWidth
        return VStack(alignment: .leading, spacing: sectionTitleSpacing) {
            Text(L10n.text("按心愿办")).font(AppTypography.section).foregroundStyle(Color.textPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: columnSpacing) {
                    ForEach(viewModel.intentionEntries) { entry in
                        NavigationLink(value: HomeRoute.intention(entry)) { intentionItem(entry, width: cardWidth) }
                            .buttonStyle(CardPressButtonStyle())
                            .boardEntry(.wish)
                            .accessibilityIdentifier("home-intention-" + entry.id)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("home-intention-entries")
        }
        .padding(.horizontal, pageInset)
    }

    private func intentionItem(_ entry: IntentionEntry, width: CGFloat) -> some View {
        VStack(spacing: 6) {
            IntentionLineIcon(code: entry.id)
                .frame(width: 24, height: 24).foregroundStyle(Color.accentDefault)
            Text(L10n.lookup(entry.title)).font(AppTypography.title(14, weight: .regular))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.textPrimary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 8).padding(.vertical, 12)
        .frame(width: width)
        .frame(minHeight: contentCardMinHeight, maxHeight: .infinity)
        .appCardSurface()
        .contentShape(RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var diySection: some View {
        VStack(alignment: .leading, spacing: sectionTitleSpacing) {
            let headingLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            headingLayout {
                Text(L10n.text("DIY 手串")).font(AppTypography.section).foregroundStyle(Color.textPrimary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                HStack(spacing: 16) {
                    NavigationLink {
                        DiyBraceletView(initialSection: .plaza)
                    } label: {
                        Text(L10n.text("设计广场")).fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
                    }
                    .boardEntry(.diy)
                    .accessibilityIdentifier("home-diy-plaza")
                    NavigationLink {
                        DiyMyDesignsView().requireAuth(title: L10n.text("登录后查看我的设计"), subtitle: L10n.text("登录后同步和管理你的手串设计"))
                    } label: {
                        Text(L10n.text("我的设计")).fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
                    }
                    .boardEntry(.diy)
                    .accessibilityIdentifier("home-diy-mine")
                }
                .font(AppTypography.caption).foregroundStyle(Color.accentDefault)
                .buttonStyle(CardPressButtonStyle())
            }
            NavigationLink { DiyDesignView() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "circle.dotted")
                        .font(.system(size: 32)).foregroundStyle(Color.accentDefault).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) {
                                Text(L10n.text("开始设计")).font(AppTypography.control)
                                creatorRewardLabel
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                Text(L10n.text("开始设计")).font(AppTypography.control)
                                creatorRewardLabel
                            }
                        }
                        Text(L10n.text("发布原创设计，被采用成交可获奖励"))
                            .font(AppTypography.caption).foregroundStyle(Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(AppTypography.body).foregroundStyle(Color.accentDefault)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: contentCardMinHeight, alignment: .leading)
                .appCardSurface()
                .contentShape(RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
            }
            .buttonStyle(CardPressButtonStyle())
            .boardEntry(.diy)
            .accessibilityIdentifier("home-diy")

            if !viewModel.featuredDesigns.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(L10n.text("广场精选")).font(AppTypography.body).foregroundStyle(Color.textPrimary)
                    Spacer(minLength: 0)
                }
                .padding(.top, 4)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: columnSpacing) {
                        ForEach(viewModel.featuredDesigns) { design in
                            NavigationLink { DiyDetailView(designId: design.id) } label: {
                                designPreview(slots: DiyDesignPreview.slots(from: design.designData))
                            }
                            .buttonStyle(CardPressButtonStyle())
                            .accessibilityLabel(Text(verbatim: design.name))
                            .accessibilityIdentifier("home-diy-design-\(design.id)")
                        }
                        NavigationLink { DiyBraceletView(initialSection: .plaza) } label: {
                            VStack(spacing: 10) {
                                Image(systemName: "chevron.right").font(AppTypography.card).accessibilityHidden(true)
                                Text(L10n.text("逛设计广场")).font(AppTypography.caption)
                                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            }
                            .foregroundStyle(Color.accentDefault)
                            .padding(8)
                            .frame(width: dynamicTypeSize.isAccessibilitySize ? 160 : 104)
                            .frame(minHeight: 104)
                            .appCardSurface()
                        }
                        .buttonStyle(CardPressButtonStyle())
                        .accessibilityIdentifier("home-diy-plaza-more")
                    }
                }
                .accessibilityIdentifier("home-diy-designs")
            }
        }
        .padding(.horizontal, pageInset)
    }

    private var creatorRewardLabel: some View {
        Text(L10n.text("创作返利")).font(AppTypography.caption).foregroundStyle(Color.accentDefault)
    }

    private func designPreview(slots: [DiyBeadSlot]) -> some View {
        DiyMiniBracelet(slots: slots, fallbackCount: 0)
            .frame(width: 104, height: 104)
            .appCardSurface()
    }

    private var pointsSection: some View {
        VStack(alignment: .leading, spacing: sectionTitleSpacing) {
            Text(L10n.text("积分中心")).font(AppTypography.section).foregroundStyle(Color.textPrimary)
            HStack(spacing: columnSpacing) {
                // Display names follow the explicitly confirmed homepage mapping.
                pointsEntry(title: "商城", detail: "积分转盘", icon: "circle.dotted", mode: 0, identifier: "home-points-wheel")
                pointsEntry(title: "转盘", detail: "积分商城", icon: "bag", mode: 1, identifier: "home-points-mall")
                pointsEntry(title: "乐购", detail: "奖池", icon: "star", mode: 2, identifier: "home-points-pool")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, pageInset)
    }

    private func pointsEntry(title: String, detail: String, icon: String, mode: Int, identifier: String) -> some View {
        NavigationLink { PointsView(initialMode: mode).requireAuth(title: L10n.text("登录后使用积分中心")) } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 24)).foregroundStyle(Color.accentDefault).accessibilityHidden(true)
                Text(L10n.lookup(title)).font(AppTypography.title(16)).foregroundStyle(Color.textPrimary)
                Text(L10n.lookup(detail)).font(AppTypography.micro).foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8).padding(.vertical, 7)
            .frame(maxWidth: .infinity, minHeight: contentCardMinHeight, maxHeight: .infinity)
            .appCardSurface()
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous))
        }
        .buttonStyle(CardPressButtonStyle())
        .boardEntry(.points)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - 热门推荐，使用相同栏宽、留白与圆角背景
    private func hotTemplesSection(width: CGFloat) -> some View {
        let cardWidth = columnWidth(in: width)
        return VStack(alignment: .leading, spacing: sectionTitleSpacing) {
            NavigationLink(value: HomeRoute.templeList) { recommendationHeading("热门寺院") }
                .buttonStyle(CardPressButtonStyle())
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: columnSpacing) {
                    if viewModel.isLoading && viewModel.hotTemples.isEmpty {
                        ForEach(0..<3) { _ in DFLoadingCard().frame(width: cardWidth) }
                    }
                    ForEach(viewModel.hotTemples) { temple in
                        NavigationLink(value: temple) { templeCard(temple, width: cardWidth) }
                            .buttonStyle(CardPressButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, pageInset)
    }

    private func templeCard(_ temple: Temple, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                RemoteImage(urlString: temple.coverImage, placeholderIcon: "building.columns")
                    .frame(width: width, height: width * 0.62).clipped()
                Text(L10n.lookup(temple.type))
                    .font(AppTypography.micro.weight(.medium)).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Color.brandDefault.opacity(0.85), in: Capsule()).padding(8)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text(catalog.text(.init(.temple, temple.id), temple.name)).font(AppTypography.title(16)).foregroundStyle(Color.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    Text("★ \(temple.ratingText)").font(AppTypography.micro).foregroundStyle(Color.accentDefault)
                }
                Label(temple.region, systemImage: "mappin.circle")
                    .font(AppTypography.micro).foregroundStyle(Color.textSecondary).lineLimit(1)
                HStack(spacing: 4) {
                    Text(verbatim: temple.serviceTagsText).font(AppTypography.micro)
                        .foregroundStyle(Color.textSecondary).lineLimit(1)
                    Spacer(minLength: 0)
                    if let countText = temple.serviceCountText {
                        Text(L10n.lookup(countText)).font(AppTypography.micro).foregroundStyle(Color.brandDefault)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                .padding(.top, 6)
                .overlay(alignment: .top) { Rectangle().fill(Color.borderDivider).frame(height: 1) }
            }
            .padding(12).frame(maxWidth: .infinity, minHeight: 102, alignment: .topLeading)
        }
        .frame(width: width).appCardSurface()
    }

    private func hotMastersSection(width: CGFloat) -> some View {
        let cardWidth = columnWidth(in: width)
        return VStack(alignment: .leading, spacing: sectionTitleSpacing) {
            NavigationLink(value: HomeRoute.masterList) { recommendationHeading("热门师傅") }
                .buttonStyle(CardPressButtonStyle())
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: columnSpacing) {
                    if viewModel.isLoading && viewModel.hotMasters.isEmpty {
                        ForEach(0..<3) { _ in DFLoadingCard(avatar: true).frame(width: cardWidth) }
                    }
                    ForEach(viewModel.hotMasters) { master in
                        NavigationLink(value: master) { masterCard(master, width: cardWidth) }
                            .buttonStyle(CardPressButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, pageInset)
    }

    private func masterCard(_ master: Master, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            RemoteImage(urlString: master.avatar, placeholderIcon: "person.crop.rectangle")
                .frame(width: width, height: width * 0.62).clipped()
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text(catalog.text(.init(.master, master.id), master.dharmaName)).font(AppTypography.title(16)).foregroundStyle(Color.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    Text("★ " + master.ratingText).font(AppTypography.micro).foregroundStyle(Color.accentDefault)
                }
                Text(verbatim: [master.sect, master.templeName].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(AppTypography.micro).foregroundStyle(Color.textSecondary).lineLimit(1)
                HStack(spacing: 4) {
                    Text(catalog.text(.init(.master, master.id), master.specialtiesText, field: "specialties")).font(AppTypography.micro)
                        .foregroundStyle(Color.textSecondary).lineLimit(1)
                    Spacer(minLength: 0)
                    if let price = master.startPriceText {
                        Text(L10n.lookup(price)).font(AppTypography.micro).foregroundStyle(Color.brandDefault)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                .padding(.top, 6)
                .overlay(alignment: .top) { Rectangle().fill(Color.borderDivider).frame(height: 1) }
            }
            .padding(12).frame(maxWidth: .infinity, minHeight: 102, alignment: .topLeading)
        }
        .frame(width: width).appCardSurface()
    }

    private func recommendationHeading(_ title: String) -> some View {
        HStack {
            Text(L10n.lookup(title)).font(AppTypography.section).foregroundStyle(Color.textPrimary)
            Spacer()
            HStack(spacing: 2) {
                Text(L10n.text("更多"))
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }.font(AppTypography.caption).foregroundStyle(Color.accentDefault)
        }
        .frame(minHeight: 28)
        .contentShape(Rectangle())
    }

    // MARK: - 服务路由
    @ViewBuilder
    private func serviceDestination(for type: ServiceType) -> some View {
        switch type {
        case .blessing:     ServiceBlessingView()
        case .consecration: ServiceConsecrationView()
        case .incense:      ServiceIncenseView()
        case .lamp:         ServiceLampView()
        case .rite:         ServiceRiteView()
        case .taisui:       ServiceTaisuiView()
        case .vow:          ServiceVowView()
        case .love, .wealth, .career, .fengshui, .health, .study:
            ServiceContainerView(serviceType: type)
        case .diy:          DiyBraceletView()
        }
    }
}

struct IntentionHubView: View {
    let entry: IntentionEntry
    @State private var page = WishCatalogPage()
    @State private var catalog = CustomerCatalog()
    @State private var mode: String
    @State private var result: WishAvailability?
    @State private var showAll = false
    @State private var preview = false
    @State private var retry = 0
    @State private var loading = false
    @State private var issue: String?

    init(entry: IntentionEntry, mode: String? = nil) {
        self.entry = entry
        _mode = State(initialValue: mode == "onsite" || mode == "proxy" ? (mode ?? "") : "")
    }

    private var title: String { page.tags.first { $0.code == entry.id }?.name ?? entry.title }
    private var catalogKeys: [CustomerCatalog.Key] {
        let rows = (result?.offers.map(\.resource) ?? []) + (showAll ? page.resources : [])
        return rows.flatMap(\.catalogKeys)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                heading
                Text(L10n.text("近期可办理")).font(.headline).accessibilityAddTraits(.isHeader)
                Picker(L10n.text("办理方式"), selection: $mode) {
                    Text(L10n.text("不限方式")).tag("")
                    Text(L10n.text("到场")).tag("onsite")
                    Text(L10n.text("代办")).tag("proxy")
                }.pickerStyle(.segmented)
                appointments
                HStack {
                    Button(showAll ? L10n.text("收起服务") : L10n.text("查看全部服务")) {
                        AppMotion.perform { showAll.toggle() }
                    }.accessibilityValue(showAll ? L10n.text("已展开") : L10n.text("已收起"))
                    Spacer()
                    Button(L10n.text("体验预约")) { preview = true }
                    Spacer()
                    NavigationLink(L10n.text("预约记录")) {
                        OrderListView(initialStatus: "booking").requireAuth(title: L10n.text("登录后查看预约"))
                    }
                }.font(.subheadline).frame(minHeight: 44)
                if showAll { serviceList }
                else if let issue, page.resources.isEmpty { retryPage(issue) }
            }.padding(18).frame(maxWidth: 720)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("按心愿办"))
        .toolbar(.visible, for: .navigationBar)
        .boardVisit(.wish)
        .task(id: entry.id) { if page.page == 0 { await nextPage() } }
        .task(id: "\(entry.id)-\(mode)-\(retry)") {
            result = nil
            let requested = mode
            let response = await WishAvailability.load(code: entry.id, mode: requested)
            if !Task.isCancelled && requested == mode { result = response }
        }
        .customerCatalog($catalog, keys: catalogKeys)
        .sheet(isPresented: $preview) { WishBookingPreview(title: title, mode: mode).appSheetSurface() }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L10n.lookup(title), systemImage: "leaf").font(.title2.weight(.semibold))
                .foregroundStyle(Color.accentDefault).accessibilityAddTraits(.isHeader)
            if entry.id == "peace" {
                DisclosureGroup(L10n.text("祈福和供灯怎么选？")) {
                    Text(L10n.text("祈福是按仪轨为心愿祈愿，供灯是供奉灯盏。具体安排以承办方说明为准。"))
                        .font(.subheadline).foregroundStyle(Color.textSecondary).padding(.top, 8)
                    HStack {
                        NavigationLink(L10n.text("了解祈福")) { ServiceBlessingView() }
                        Spacer()
                        NavigationLink(L10n.text("了解供灯")) { ServiceLampView() }
                    }.frame(minHeight: 44)
                }
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).appCardSurface()
    }

    @ViewBuilder private var appointments: some View {
        if let result {
            ForEach(result.offers) { offer in
                let item = offer.resource
                NavigationLink {
                    ServiceLanding(code: item.serviceCode ?? "", title: offer.serviceName, templeID: item.templeCode,
                                   templeName: item.providerName, date: offer.date, slot: offer.slot.slotCode, mode: mode)
                } label: { offerRow(offer) }
                .buttonStyle(CardPressButtonStyle())
            }
            if result.incomplete {
                HStack {
                    Text(L10n.text("部分场次暂未核验")).foregroundStyle(Color.stateWarning)
                    Spacer()
                    Button(L10n.text("重试")) { retry += 1 }
                }.frame(minHeight: 44)
            } else if result.offers.isEmpty {
                Text(!mode.isEmpty && result.unspecified ?
                     L10n.text("近期场次尚未注明办理方式，可切换至不限方式查看。") :
                     L10n.text("暂无已核验的近期场次。可查看服务详情，向承办方确认时间。"))
                    .foregroundStyle(Color.textSecondary)
            }
        } else { ProgressView(L10n.text("正在核验近期场次…")).frame(minHeight: 60) }
    }

    private func offerRow(_ offer: WishOffer) -> some View {
        let item = offer.resource
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(catalog.text(.init(.service, item.sourceId), offer.serviceName)).font(.headline)
                Spacer()
                Text(WishOffer.price(offer.fee)).monospacedDigit().foregroundStyle(Color.brandDefault)
            }
            Label(offer.date + " · " + offer.slot.timeRange, systemImage: "calendar")
                .font(.subheadline).foregroundStyle(Color.textPrimary)
            HStack {
                Text(catalog.text(.init(.temple, item.templeCode ?? ""), item.providerName))
                Spacer()
                Text(L10n.lookup(offer.slot.modeLabel))
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }.font(.footnote).foregroundStyle(Color.textSecondary)
        }.padding(16).appCardSurface()
    }

    @ViewBuilder private var serviceList: some View {
        Text(L10n.text("相关寺院服务与大师服务")).font(.headline)
        ForEach(page.resources) { item in
            NavigationLink { destination(for: item) } label: { resourceRow(item) }
                .buttonStyle(CardPressButtonStyle())
        }
        if loading { ProgressView() }
        else if let issue { retryPage(issue) }
        else if page.more {
            Button(L10n.text("加载更多")) { Task { await nextPage() } }
                .frame(maxWidth: .infinity, minHeight: 44)
        } else {
            Text(L10n.text("已显示全部 \(page.resources.count) 项服务"))
                .font(.footnote).foregroundStyle(Color.textSecondary)
        }
    }

    private func retryPage(_ message: String) -> some View {
        VStack(alignment: .leading) {
            Text(message).foregroundStyle(Color.stateError)
            Button(L10n.text("重试加载")) { Task { await nextPage() } }.disabled(loading)
        }
    }

    private func nextPage() async {
        guard !loading, page.more else { return }
        loading = true; issue = nil
        defer { loading = false }
        do {
            let data: IntentionHubResponse = try await APIClient.shared.request(
                .intentionHub(code: entry.id, page: page.page + 1, size: 30))
            try Task.checkCancellation()
            try page.append(data)
        } catch { if !Task.isCancelled { issue = error.localizedDescription } }
    }

    private func resourceRow(_ item: IntentionResource) -> some View {
        HStack(spacing: 12) {
            Group {
                if item.resourceType == "master" {
                    RemoteImage(urlString: item.image, placeholderIcon: "person.circle.fill")
                        .frame(width: 72, height: 72)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.accentDefault, lineWidth: 2))
                } else {
                    RemoteImage(urlString: item.image, placeholderIcon: "building.columns")
                        .frame(width: 86, height: 86)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.lookup(resourceTypeLabel(item)) + (item.title.contains("（演示）") ? L10n.text(" · 演示资料") : ""))
                    .font(AppTypography.micro.weight(.semibold)).foregroundStyle(Color.accentDefault)
                Text(item.localizedTitle(catalog)).font(AppTypography.body.weight(.semibold)).foregroundStyle(Color.textPrimary).lineLimit(2)
                Text(item.resourceType == "service" ? catalog.text(.init(.temple, item.templeCode ?? ""), item.subtitle, field: "description") : L10n.lookup(item.subtitle)).font(AppTypography.caption).foregroundStyle(Color.textSecondary).lineLimit(1)
                Text(WishOffer.price(item.price)).font(AppTypography.body.weight(.semibold)).foregroundStyle(Color.brandDefault)
            }
            Spacer()
            Image(systemName: "chevron.right").font(AppTypography.caption).foregroundStyle(Color.textTertiary)
        }
        .padding(10).background(Color.bgSecondary)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func resourceTypeLabel(_ item: IntentionResource) -> String {
        guard item.resourceType == "master" else { return "寺院服务" }
        return item.templeCode?.isEmpty == false ? "寺院师傅服务" : "师傅直约服务"
    }

    @ViewBuilder
    private func destination(for item: IntentionResource) -> some View {
        if item.resourceType == "master", let id = item.masterCode, !id.isEmpty {
            MasterProfileView(masterId: id, initialServiceCode: item.serviceCode)
        } else if let code = item.serviceCode, !code.isEmpty {
            ServiceLanding(code: code, title: item.title, templeID: item.templeCode)
        } else { ServicesView() }
    }
}

private struct WishBookingPreview: View {
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var choice: String
    @State private var complete = false

    init(title: String, mode: String) {
        self.title = title
        _choice = State(initialValue: mode == "proxy" ? "proxy" : "onsite")
    }

    var body: some View {
        NavigationStack {
            Form {
                if complete {
                    Label(L10n.text("预约体验已完成"), systemImage: "checkmark.circle")
                    Button(L10n.text("完成")) { dismiss() }
                } else {
                    Section {
                        LabeledContent(L10n.lookup(title), value: L10n.text("清和体验院"))
                        LabeledContent(L10n.text("示例费用"), value: "¥18")
                        Text(L10n.text("仅供体验，不占用实际场次，不产生订单或扣款。")).font(.footnote)
                    }
                    Picker(L10n.text("选择体验场次"), selection: $choice) {
                        Text(L10n.text("到场") + " · 10:30–11:30").tag("onsite")
                        Text(L10n.text("代办") + " · 18:00–19:00").tag("proxy")
                    }.pickerStyle(.inline)
                    Button(L10n.text("确认模拟预约")) { AppMotion.perform { complete = true } }
                }
            }.workspaceTitle(L10n.text("体验预约"))
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L10n.text("关闭")) { dismiss() } } }
        }
    }
}

@MainActor
private final class BeliefTopicViewModel: ObservableObject {
    @Published var profile: BeliefProfile?
    @Published var temples: [Temple] = []
    @Published var masters: [Master] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    func load(code: String) async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let profileRequest: BeliefProfile = APIClient.shared.request(.belief(code))
            async let templeRequest: PageResponse<Temple> = APIClient.shared.request(.templesByBelief(code, page: 1, size: 6))
            async let masterRequest: PageResponse<Master> = APIClient.shared.request(.mastersByBelief(code, page: 1, size: 6))
            let (profile, templePage, masterPage) = try await (profileRequest, templeRequest, masterRequest)
            self.profile = profile
            temples = templePage.list
            masters = masterPage.list
        } catch {
            errorMessage = error.localizedDescription
            profile = nil
            temples = []
            masters = []
        }
    }
}

private struct BeliefTopicView: View {
    let entry: BeliefEntry
    @StateObject private var viewModel = BeliefTopicViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Image(systemName: entry.iconName)
                        .font(.system(size: 30))
                        .foregroundStyle(Color.accentDefault)
                    Text(L10n.lookup(viewModel.profile?.name ?? entry.title))
                        .font(AppTypography.title(28))
                    Text(L10n.lookup(viewModel.profile?.summary ?? entry.subtitle))
                        .font(AppTypography.body.weight(.semibold))
                        .foregroundStyle(Color.accentDefault)
                    Text(L10n.lookup(viewModel.profile?.description ?? L10n.text("正在读取流派简介")))
                        .font(AppTypography.body)
                        .foregroundStyle(Color.textSecondary)
                        .lineSpacing(5)
                }
                .padding(.horizontal, 20)

                topicSection(title: L10n.text("该流派大师"), more: .masterBelief(entry.id)) {
                    ForEach(viewModel.masters.prefix(4)) { master in
                        NavigationLink(value: master) {
                            HStack(spacing: 12) {
                                RemoteImage(urlString: master.avatar, placeholderIcon: "person.fill")
                                    .frame(width: 52, height: 52).clipShape(Circle())
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.lookup(master.dharmaName)).font(AppTypography.body.weight(.semibold))
                                    Text("\(master.sect) · \(master.templeName)").font(AppTypography.caption).foregroundStyle(Color.textTertiary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Color.textTertiary)
                            }.padding(.vertical, 6)
                        }.buttonStyle(CardPressButtonStyle())
                    }
                }

                topicSection(title: L10n.text("该流派寺庙"), more: .templeBelief(entry.id)) {
                    ForEach(viewModel.temples.prefix(4)) { temple in
                        NavigationLink(value: temple) {
                            HStack(spacing: 12) {
                                RemoteImage(urlString: temple.coverImage, placeholderIcon: "building.columns.fill")
                                    .frame(width: 72, height: 52).clipShape(RoundedRectangle(cornerRadius: 6))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.lookup(temple.name)).font(AppTypography.body.weight(.semibold))
                                    Text("\(temple.region) · \(temple.sect)").font(AppTypography.caption).foregroundStyle(Color.textTertiary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Color.textTertiary)
                            }.padding(.vertical, 6)
                        }.buttonStyle(CardPressButtonStyle())
                    }
                }
            }.padding(.vertical, 20)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.lookup(entry.title))
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if viewModel.isLoading { ProgressView() } }
        .task { await viewModel.load(code: entry.id) }
    }

    private func topicSection<Content: View>(title: String, more: HomeRoute, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.lookup(title)).font(AppTypography.title(19))
                Spacer()
                NavigationLink(value: more) { Text(L10n.text("更多")).font(AppTypography.supporting).foregroundStyle(Color.accentDefault) }
            }
            content()
        }.padding(.horizontal, 20)
    }
}

/// 首页导航路由
enum HomeRoute: Hashable {
    case templeList
    case masterList
    case service(ServiceType)
    case diyBracelet
    case booking(Master)
    case belief(BeliefEntry)
    case templeBelief(String)
    case masterBelief(String)
    case intention(IntentionEntry)
}

#Preview {
    NavigationStack { HomeView() }
}

// Same 24-point artwork as H5, rendered by the native asset catalog.
struct IntentionLineIcon: View {
    let code: String
    var body: some View {
        Image("intention-" + (["diy", "peace", "wealth", "love", "career", "study", "taisui", "rite"].contains(code) ? code : "peace"))
            .resizable().renderingMode(.template).scaledToFit().accessibilityHidden(true)
    }
}

struct HomePromotionList: Decodable { let list: [HomePromotion] }
struct HomePromotion: Decodable, Hashable, Identifiable {
    let id: Int
    let title, placement, imageUrl, linkType, linkValue, status, startTime, endTime: String
    let sort: Int

    static let features = [
        ("按心愿，找寺院", "entry-temple", "/c/temples"),
        ("从一张命盘开始", "ad-landing-hero", "/c/ai"),
        ("配一串自己的珠子", "intention-diy", "/c/diy")
    ].enumerated().map { index, item in
        HomePromotion(id: -index-1, title: item.0, placement: "customer_home", imageUrl: item.1,
                      linkType: "ad_landing", linkValue: item.2, status: "enabled", startTime: "", endTime: "", sort: index)
    }

    var route: String? {
        if ["ai", "diy"].contains(linkType) { return linkValue.isEmpty ? "/c/" + linkType : nil }
        if linkType == "ad_landing" {
            return ["/c/ai", "/c/diy", "/c/shop", "/c/rewards", "/c/temples", "/c/masters", "/c/services"].contains(linkValue) ? linkValue : nil
        }
        let roots = ["temple": "/c/temples/", "master": "/c/masters/", "product": "/c/shop/", "service": "/c/services/", "activity": "/c/activities/", "reward": "/c/rewards/"]
        guard let root = roots[linkType], !linkValue.isEmpty,
              linkValue.range(of: "^[A-Za-z0-9_-]+$", options: .regularExpression) != nil else { return nil }
        return root + linkValue
    }

    var isVisible: Bool {
        guard placement == "customer_home", status == "enabled", route != nil else { return false }
        let image = URL(string: imageUrl)
        guard (imageUrl.hasPrefix("/") && !imageUrl.hasPrefix("//")) || (image?.scheme == "https" && image?.host != nil && image?.user == nil && image?.password == nil),
              !imageUrl.contains("\\"), !imageUrl.contains("\n"), !imageUrl.contains("\r") else { return false }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 8 * 3600)
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.isLenient = false
        func date(_ value: String, end: Bool) -> Date? {
            if value.isEmpty { return end ? .distantFuture : .distantPast }
            return formatter.date(from: value.count == 10 ? value + (end ? " 23:59:59" : " 00:00:00") : value)
        }
        guard let start = date(startTime, end: false), let end = date(endTime, end: true) else { return false }
        return start <= Date() && Date() <= end
    }
}

struct NativePromotionDestination: View {
    let promotion: HomePromotion
    var body: some View {
        NativeDiscoveryDestination(route: promotion.route ?? "", title: promotion.title)
    }
}

struct NativeDiscoveryDestination: View {
    let route: String
    var title: String = "推荐详情"
    @State private var product: ShopProduct?
    @State private var error: String?
    @State private var loading = false
    private var parts: [String] { (URLComponents(string: route)?.path ?? route).split(separator: "/").map(String.init) }
    @State private var intention: IntentionTag?
    private var routeTab: String? { query("tab") }
    private var kind: String { parts.count > 1 ? parts[1] : "" }
    private var identifier: String? { parts.count > 2 ? parts[2] : nil }
    private var child: String? { parts.count > 3 ? parts[3] : nil }
    private func query(_ name: String) -> String? {
        URLComponents(string: route)?.queryItems?.first { $0.name == name }?.value
    }

    var body: some View {
        destination
            .background(Color.bgPrimary)
            .task(id: route) {
                if kind == "shop", identifier.flatMap(Int64.init) != nil { await loadProduct() }
                if kind == "intentions", identifier != "diy" {
                    do {
                        let response: IntentionTagListResponse = try await APIClient.shared.request(.intentionTags)
                        intention = response.list.first { $0.code == identifier }
                        if intention == nil { error = L10n.text("暂无匹配内容") }
                    } catch { self.error = error.localizedDescription }
                }
            }
    }

    @ViewBuilder private var destination: some View {
        switch kind {
        case "temples", "masters", "services", "intentions": serviceLink
        case "shop", "diy", "rewards", "points", "activities": commerceLink
        case "ai": aiLink
        case "login":
            if AuthStore.shared.isLoggedIn { ProfileView() } else { LoginView() }
        case "live":
            if let id = identifier.flatMap(Int64.init), id > 0 {
                LiveViewerView(roomID: id).requireAuth(title: L10n.text("请先登录"))
            } else { ChatView(initialTab: 2) }
        case "courtyard": NativeHomeCourtyard(anchor: URLComponents(string: route)?.fragment)
        case "quiet": ShifangView()
        case "search": NativeGlobalSearchView()
        case "community":
            if let identifier { CommunityPostDetailView(postId: identifier).requireAuth(title: L10n.text("登录后查看内容动态")) }
            else { ChatView(initialTab: 2).requireAuth(title: L10n.text("登录后查看内容动态")) }
        case "growth":
            if routeTab == "rules" { GrowthView(initialTab: "rules", publicRead: true) }
            else { GrowthView(initialTab: routeTab ?? "overview").requireAuth(title: L10n.text("登录后查看我的成长")) }
        case "profile" where query("panel") != "coupons": ProfileView()
        default: accountLink.requireAuth(title: L10n.text("请先登录"))
        }
    }

    @ViewBuilder private var accountLink: some View {
        switch kind {
        case "profile", "coupons": CouponView()
        case "announcements": NativeAnnouncementList(role: "customer")
        case "messages": NativeMessageCenterView()
        case "addresses": AddressListView()
        case "favorites": FavoritesView()
        case "reviews": ReviewListView()
        case "review":
            if let id = child.flatMap(Int64.init), let identifier, ["shop","diy"].contains(identifier) {
                NativeOrderReview(kind: identifier + "_order", orderID: id)
            } else { ReviewListView() }
        case "records", "wallet":
            if query("panel") == "creator" { CreatorWalletView() } else { WalletView() }
        case "bookings":
            if let identifier {
                CustomerBookingDetailView(bookingId: identifier, requestReview: URLComponents(string: route)?.fragment == "review")
                    .requireAuth(title: L10n.text("登录后查看预约"))
            }
            else { OrderListView(initialStatus: "booking") }
        case "service-progress":
            if let identifier {
                JourneyDetailView(bookingId: identifier, focusReceipts: URLComponents(string: route)?.fragment == "receipts")
            } else { JourneyCenterView(route: route) }
        case "chats":
            if let identifier { ChatExperienceView(conversationID: identifier, role: "customer", accountID: AuthStore.shared.userId) }
            else { ChatView(initialTab: routeTab == "plaza" ? 2 : 1) }
        default: DFEmptyState(icon: "link", title: L10n.text("推荐已更新"), subtitle: L10n.text("请返回首页刷新后查看"))
        }
    }

    @ViewBuilder private var serviceLink: some View {
        switch kind {
        case "temples":
            if let identifier, child == "booking" {
                BookingView(templeId: identifier, templeName: query("templeName") ?? "",
                            recommendedService: query("serviceCode") ?? query("serviceId") ?? "",
                            date: query("date"), slot: query("slotCode"), mode: query("mode") ?? "")
                    .requireAuth(title: L10n.text("登录后预约服务"))
            } else if let identifier { TempleDetailView(templeId: identifier, templeName: title) }
            else { TempleListView(initialBeliefCode: query("beliefCode")) }
        case "masters":
            if let identifier { MasterProfileView(masterId: identifier, initialServiceCode: query("serviceCode"), initialAction: child) }
            else { MasterListView(initialBeliefCode: query("beliefCode")) }
        case "intentions":
            if identifier == "diy" { DiyBraceletView() }
            else if let intention { IntentionHubView(entry: IntentionEntry(tag: intention), mode: query("mode")) }
            else if let error { ContentUnavailableView(error, systemImage: "leaf") }
            else { ProgressView() }
        default:
            if let identifier {
                ServiceLanding(code: identifier, title: title, templeID: query("templeId"),
                               templeName: query("templeName") ?? "", date: query("date"), slot: query("slotCode"), mode: query("mode") ?? "")
            } else { ServicesView() }
        }
    }

    @ViewBuilder private var commerceLink: some View {
        switch kind {
        case "diy":
            if let id = identifier.flatMap(Int64.init) {
                if query("view") == "mine" {
                    DiyDetailView(designId: id, mine: true).requireAuth(title: L10n.text("登录后查看我的设计"))
                } else { DiyDetailView(designId: id) }
            }
            else if identifier == "orders" { OrderListView(initialStatus: "diy").requireAuth(title: L10n.text("登录后查看定制订单")) }
            else if identifier == "editor" {
                if let id = query("design").flatMap(Int64.init), id > 0 {
                    DiyOwnedEditor(designID: id).requireAuth(title: L10n.text("登录后查看我的设计"))
                } else if let id = query("sample").flatMap(Int64.init) { CourtyardSampleView(sampleID: id) }
                else { DiyDesignView() }
            } else if routeTab == "mine" { DiyMyDesignsView().requireAuth(title: L10n.text("登录后查看我的设计")) }
            else {
                let filtered = ["q", "fiveElement", "meaning"].contains { query($0) != nil }
                DiyBraceletView(initialSection: routeTab == "plaza" || filtered ? .plaza : .workbench,
                                keyword: query("q") ?? "", fiveElement: query("fiveElement") ?? "", meaning: query("meaning") ?? "")
            }
        case "shop":
            if identifier == "cart" { ShopCartView() }
            else if identifier == "orders" {
                Group {
                    if let id = child.flatMap(Int64.init) { ShopOrderDetailView(orderId: id) }
                    else { ShopOrderListView() }
                }.requireAuth(title: L10n.text("登录后查看订单"))
            } else if identifier == nil { VStack(spacing: 0) { DFTopNavBar("商城"); ShopView() } }
            else if let product { ShopProductDetailView(product: product) }
            else if let error { ContentUnavailableView(error, systemImage: "bag") }
            else if identifier.flatMap(Int64.init) != nil { ProgressView() }
            else { ShopView() }
        case "activities":
            if let identifier { NativeMarketingActivityView(id: identifier) }
        case "points":
            Group {
                if let index = ["ledger", "orders", "entries", "draws", "prizes"].firstIndex(of: routeTab ?? "") {
                    PointsHistoryView(initialTab: index)
                } else { PointsView(initialMode: ["wheel", "mall", "pool"].firstIndex(of: routeTab ?? "") ?? 0) }
            }.requireAuth(title: L10n.text("登录后使用积分中心"))
        default:
            Group {
                if let id = identifier.flatMap(Int64.init) {
                    RewardDetailView(id: id, prizeID: query("prize").map { Int64($0) ?? -1 })
                } else { RewardsView(initialTab: ["pool","wheel","entries","orders","draws"].firstIndex(of: routeTab ?? "") ?? 1) }
            }.requireAuth(title: L10n.text("登录后使用积分中心"))
        }
    }

    @ViewBuilder private var aiLink: some View {
        switch identifier {
        case "topics": if let child { AiReportTopicEntry(code: child) }
        case "examples":
            if let sample = AiReportCatalog.examples.first(where: { $0.code == child }) { AiReportExampleView(example: sample) }
            else { NativeQuestionPortal(section: "探索") }
        case "reports":
            if let id = child.flatMap(Int64.init) { AiReportWorkspace(reportID: id).requireAuth(title: L10n.text("登录后查看报告")) }
            else { NativeQuestionPortal(section: "我的报告") }
        case "notes":
            Group {
                if let id = child.flatMap(Int64.init) { AiSavedNoteView(id: id) } else { AiNotebookView() }
            }.requireAuth(title: L10n.text("请先登录"))
        case "charts":
            if let child, AiChart.studios.contains(where: { $0.0 == child }) { LinkedChart(code: child) }
            else { NativeQuestionPortal(section: "命盘") }
        case "experiences":
            if let child, ["naming", "decision"].contains(child) { LinkedExperience(skill: child) }
            else { NativeQuestionPortal(section: "探索") }
        default:
            let session = query("session").flatMap(Int64.init)
            NativeQuestionPortal(section: session != nil || query("view") == "chat" ? "问 AI" : "探索", sessionID: session)
        }
    }
    private func loadProduct() async {
        guard let id = identifier.flatMap(Int64.init) else { error = "商品编号无效"; return }
        loading = true; defer { loading = false }
        do { product = try await APIClient.shared.request(.productById(id)); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

private struct LinkedExperience: View {
    let skill: String
    @State private var naming = AiNamingInput()
    @State private var decision = AiDecisionInput()

    var body: some View {
        AiExperienceView(skill: skill, naming: $naming, decision: $decision)
    }
}

private struct LinkedChart: View {
    let code: String
    @State private var catalog: AiSkillListResponse?
    @State private var loaded = false
    @State private var saved = false

    var body: some View {
        Group {
            if loaded {
                let skill = catalog?.list.first { $0.code == code }
                AiChartStudio(code: code, title: skill?.name ?? AiChart.studios.first { $0.0 == code }?.1 ?? code,
                              skill: skill) { _ in saved = true }
            } else {
                ProgressView()
            }
        }
        .task(id: code) {
            catalog = try? await APIClient.shared.request(.aiSkills)
            if !Task.isCancelled { loaded = true }
        }
        .navigationDestination(isPresented: $saved) { NativeQuestionPortal(section: "命盘") }
    }
}

struct NativeMarketingActivityView: View {
    let id: String
    typealias Activity = CustomerMarketingActivity
    @State private var activity: Activity?
    @State private var error: String?
    var body: some View {
        VStack(spacing: 0) {
            DFTopNavBar("活动详情")
            if let activity {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let image = activity.imageUrl { RemoteImage(urlString: image, placeholderIcon: "photo").frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 16)) }
                        Text(L10n.lookup(activity.name)).font(AppTypography.title(28))
                        Text(L10n.text("活动时间（北京时间）\n\(activity.startTime.isEmpty ? L10n.text("即日起") : activity.startTime) — \(activity.endTime.isEmpty ? L10n.text("长期有效") : activity.endTime)")).font(AppTypography.supporting).foregroundStyle(Color.textSecondary)
                        if let location = activity.location { Text(L10n.lookup(L10n.text("活动地点：") + location)) }
                        Text(L10n.lookup(activity.description ?? L10n.text("活动具体安排请以主办方公布的信息为准。"))).lineSpacing(6)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                }
            } else if let error { ContentUnavailableView { Label(L10n.text("活动暂时无法加载"), systemImage: "wifi.exclamationmark") } description: { Text(L10n.lookup(error)) } actions: { Button(L10n.text("重试")) { Task { await load() } } } }
            else { Spacer(); ProgressView(); Spacer() }
        }.background(Color.bgPrimary).toolbar(.hidden, for: .navigationBar).task { await load() }
    }
    private func load() async {
        error = nil
        do { activity = try await APIClient.shared.request(.marketingActivity(id)) }
        catch { self.error = error.localizedDescription }
    }
}


struct NativeGlobalSearchView: View {
    @StateObject private var model = NativeGlobalSearchModel()
    @State private var text = ""
    @FocusState private var inputFocused: Bool
    var body: some View {
        VStack(spacing: 0) {
            DFTopNavBar("全站搜索")
            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.textSecondary)
                    TextField(L10n.text("搜索功能、名称、服务或内容"), text: $text)
                        .focused($inputFocused).submitLabel(.search)
                        .onSubmit(submit).accessibilityIdentifier("global-search-input")
                    if !text.isEmpty {
                        Button { text = ""; model.submit(""); inputFocused = true } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel(L10n.text("清除搜索"))
                    }
                }.padding(12).appCardSurface()
                Button(L10n.text("搜索"), action: submit).frame(minHeight: 44)
                    .disabled(NativePublicSearch.tokens(text).isEmpty).accessibilityIdentifier("global-search-submit")
            }.padding(.horizontal, 16).padding(.vertical, 12)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if model.query.isEmpty {
                        Text(L10n.text("搜索全站功能与公开内容"))
                            .foregroundStyle(Color.textSecondary).frame(maxWidth: .infinity).padding(.top, 52)
                    } else {
                        ForEach(NativeSearchCategory.allCases) { category in
                            if let section = model.sections[category] { results(category, section: section) }
                        }
                    }
                }.padding(16).padding(.bottom, 24)
            }.scrollDismissesKeyboard(.interactively)
        }.background(Color.bgPrimary).toolbar(.hidden, for: .navigationBar)
            .onDisappear { model.cancel() }
    }
    private func submit() { inputFocused = false; model.submit(text) }
    private func results(_ category: NativeSearchCategory, section: NativeSearchSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.lookup(category.title)).font(.headline)
                Spacer()
                if !section.loading, section.error == nil { Text("\(section.results.count)").font(.caption).foregroundStyle(Color.textSecondary) }
            }
            if section.loading {
                HStack { ProgressView(); Text(L10n.text("搜索中…")).foregroundStyle(Color.textSecondary) }.padding(.vertical, 10)
            } else if let error = section.error {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.text("本类内容加载失败")).foregroundStyle(Color.stateWarning)
                    Text(L10n.lookup(error)).font(.caption).foregroundStyle(Color.textSecondary)
                    Button(L10n.text("重试")) { model.retry(category) }.frame(minHeight: 44)
                        .accessibilityIdentifier("global-retry-" + category.rawValue)
                }
            } else if section.results.isEmpty {
                Text(L10n.text("暂无匹配结果")).font(.subheadline).foregroundStyle(Color.textSecondary).padding(.vertical, 8)
            } else {
                ForEach(section.results.prefix(section.visibleCount)) { result in
                    NavigationLink { NativeGlobalSearchDestination(result: result) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(verbatim: category == .functions || category == .services ? L10n.lookup(result.title) : result.title)
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Color.textPrimary).lineLimit(2)
                            if !result.summary.isEmpty {
                                Text(verbatim: category == .services ? L10n.lookup(result.summary) : String(result.summary.prefix(120))).font(.caption).foregroundStyle(Color.textSecondary).lineLimit(1)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                    }.buttonStyle(.plain).accessibilityIdentifier("global-result-" + category.rawValue + "-" + result.id)
                    Divider()
                }
                if section.results.count > section.visibleCount {
                    Button(L10n.text("显示更多")) { model.showMore(category) }.frame(minHeight: 44)
                        .accessibilityIdentifier("global-more-" + category.rawValue)
                }
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("global-category-" + category.rawValue)
    }
}

private struct NativeGlobalSearchDestination: View {
    let result: NativeSearchResult
    private var path: String { URLComponents(string: result.route)?.path ?? result.route }
    private var parts: [String] { path.split(separator: "/").map(String.init) }
    private var tab: String? { URLComponents(string: result.route)?.queryItems?.first(where: { $0.name == "tab" })?.value }
    var body: some View {
        Group {
            if let intention = result.intention {
                IntentionHubView(entry: IntentionEntry(tag: intention))
            } else {
                switch path {
                case "/yunxiu", "/c/quiet": ShifangView()
                case "/yunxiu/reading": ShifangView(reading: true)
                case "/c/points": NativeDiscoveryDestination(route: result.route)
                case "/c/growth":
                    if tab == "rules" { GrowthView(initialTab: "rules", publicRead: true) }
                    else { GrowthView(initialTab: tab ?? "overview").requireAuth(title: L10n.text("登录后查看我的成长")) }
                case "/c/bookings": OrderListView(initialStatus: "booking").requireAuth(title: L10n.text("登录后查看预约"))
                case "/c/shop/orders": OrderListView(initialStatus: "shop").requireAuth(title: L10n.text("登录后查看订单"))
                case "/c/diy/orders": OrderListView(initialStatus: "diy").requireAuth(title: L10n.text("登录后查看定制订单"))
                case "/c/addresses": AddressListView().requireAuth(title: L10n.text("登录后管理收货地址"))
                case "/c/favorites": FavoritesView().requireAuth(title: L10n.text("登录后查看收藏"))
                case "/c/wallet": WalletView().requireAuth(title: L10n.text("登录后查看钱包"))
                case "/c/chats": VStack(spacing: 0) { DFTopNavBar(tab == "plaza" ? "大师广场" : "对话"); ChatView(initialTab: tab == "plaza" ? 2 : 1) }
                case "/c/diy" where tab == "mine": DiyMyDesignsView().requireAuth(title: L10n.text("登录后查看我的设计"))
                default:
                    if parts.count == 4, parts[1] == "diy", parts[2] == "designs", let id = Int64(parts[3]) {
                        DiyDetailView(designId: id)
                    } else if parts.count == 4, parts[1] == "community", parts[2] == "posts" {
                        CommunityPostDetailView(postId: parts[3])
                    } else { NativeDiscoveryDestination(route: result.route, title: result.title) }
                }
            }
        }
    }
}

// Alternative courtyard entry. Reuse native destinations, including their account gates.
private struct NativeHomeCourtyard: View {
    var anchor: String? = nil
    @State private var delegated = false
    @State private var wishTags = [IntentionTag]()
    @State private var question = ""
    @EnvironmentObject private var auth: AuthStore
    var body: some View {
        ScrollViewReader { reader in
        List {
            Section(L10n.text("问事")) {
                TextField(L10n.text("输入问题"), text: $question, axis: .vertical).lineLimit(1...4)
                NavigationLink(L10n.text("问 AI")) {
                    NativeQuestionPortal(section: "问 AI", draft: question)
                }.disabled(question.count > 200)
                NavigationLink(L10n.text("专题解读")) { NativeQuestionPortal(section: "探索") }
                NavigationLink(L10n.text("师傅咨询")) { MasterListView() }
            }.id("courtyard-ask")
            Section(L10n.text("手串定制")) {
                NavigationLink { CourtyardSampleView() } label: {
                    Label(L10n.text("挑选样款与试戴"), systemImage: "circle.dotted")
                        .font(.headline).frame(minHeight: 44)
                }
                NavigationLink(L10n.text("自由设计")) { DiyDesignView() }
                NavigationLink(L10n.text("创作收益")) { CreatorWalletView().requireAuth(title: L10n.text("登录后查看创作收益")) }
                NavigationLink(L10n.text("设计广场")) { DiyBraceletView(initialSection: .plaza) }
                NavigationLink(L10n.text("我的设计")) {
                    DiyMyDesignsView().requireAuth(title: L10n.text("登录后查看我的设计"))
                }
            }.id("courtyard-gift")
            Section(L10n.text("寺院服务")) {
                Picker(L10n.text("办理方式"), selection: $delegated) {
                    Text(L10n.text("到场")).tag(false)
                    Text(L10n.text("代办")).tag(true)
                }.pickerStyle(.segmented)
                Text(delegated ? L10n.text("由确认接单的寺院安排执行。") : L10n.text("按预约时段到场办理。"))
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach(wishTags) { tag in
                    NavigationLink(L10n.lookup(tag.name)) {
                        IntentionHubView(entry: IntentionEntry(tag: tag), mode: delegated ? "proxy" : "onsite")
                    }
                }
                if delegated { NavigationLink(L10n.text("委托代办")) { ServicesView() } }
                else { NavigationLink(L10n.text("到寺预约")) { TempleListView() } }
                NavigationLink(L10n.text("我的预约")) { OrderListView(initialStatus: "booking").requireAuth(title: L10n.text("请先登录")) }
            }.id("courtyard-wish")
            Section(L10n.text("在线祈福")) {
                NavigationLink(L10n.text("殿堂导览")) { ShifangView(reading: false) }
                NavigationLink(L10n.text("轻量阅读")) { ShifangView(reading: true) }
            }.id("courtyard-park")
            Section(L10n.text("法物流通处")) {
                NavigationLink(L10n.text("商城")) { VStack(spacing: 0) { DFTopNavBar("商城"); ShopView() } }
                NavigationLink(L10n.text("我的订单")) {
                    ShopOrderListView().requireAuth(title: L10n.text("登录后查看订单"))
                }
            }.id("courtyard-shop")
            Section(L10n.text("积分活动")) {
                ForEach(Array(["积分转盘","积分商城","积分奖池"].enumerated()), id: \.offset) { mode, title in
                    NavigationLink(L10n.lookup(title)) {
                        PointsView(initialMode: mode).requireAuth(title: L10n.text("登录后使用积分中心"))
                    }
                }
            }.id("courtyard-points")
            if auth.isLoggedIn {
                Section {
                    NavigationLink(L10n.text("积分记录")) { PointsHistoryView() }
                    NavigationLink(L10n.text("收支记录")) { WalletView() }
                }
            }
        }
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .workspaceTitle(L10n.text("庭院导览")).toolbar(.visible, for: .navigationBar)
        .task {
            if let response: IntentionTagListResponse = try? await APIClient.shared.request(.intentionTags) {
                wishTags = response.list.filter { $0.landingType != "diy" }
            }
        }
        .task(id: anchor) { if let anchor { await Task.yield(); reader.scrollTo(anchor, anchor: .top) } }
        }
    }
}

private struct NativeQuestionPortal: View {
    let section: String
    var draft = ""
    var sessionID: Int64? = nil
    var body: some View {
        VStack(spacing: 0) {
            DFTopNavBar("问玄")
            AiDivinationView(initialSection: section, initialQuestion: draft, initialSessionID: sessionID)
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: AiNativeRoute.self) { route in
            switch route {
            case .topic(let code): AiReportTopicEntry(code: code)
            case .example(let code):
                if let sample = AiReportCatalog.examples.first(where: { $0.code == code }) { AiReportExampleView(example: sample) }
            case .report(let id): AiReportWorkspace(reportID: id).requireAuth(title: L10n.text("登录后查看报告"))
            }
        }
    }
}

/// The next actionable item is account-specific. Keep the information off the guest home.
private struct HomeContinuation: View {
    enum Target {
        case receipt(String), report(Int64), conversation(Int64)
        var label: String {
            switch self {
            case .receipt: return L10n.text("查看待确认回执")
            case .report: return L10n.text("继续阅读报告")
            case .conversation: return L10n.text("继续上次对话")
            }
        }
    }

    let user: String
    @State private var target: Target?

    var body: some View {
        Group {
            if let target {
                NavigationLink {
                    switch target {
                    case .receipt(let id): CustomerBookingDetailView(bookingId: id)
                    case .report(let id): AiReportWorkspace(reportID: id)
                    case .conversation(let id): NativeQuestionPortal(section: "问 AI", sessionID: id)
                    }
                } label: {
                    HStack {
                        Label(target.label, systemImage: "arrow.uturn.forward.circle")
                        Spacer()
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }.frame(minHeight: 48).padding(.horizontal).appCardSurface()
                }.buttonStyle(CardPressButtonStyle()).padding(.horizontal)
            }
        }
        .task(id: user) { await load() }
    }

    private func load() async {
        let bookings: PageResponse<Booking>? = try? await APIClient.shared.request(.bookings(userId: user, status: "pending_receipt", page: 1, size: 1))
        guard !Task.isCancelled else { return }
        if let pending = bookings?.list.first(where: { $0.status == "pending_receipt" }) {
            target = .receipt(pending.id)
            return
        }
        async let reports: [AiReport]? = try? APIClient.shared.request(.aiReports(1))
        async let conversations: PageResponse<AiConversation>? = try? APIClient.shared.request(.aiSessions(userId: user, page: 1, size: 1))
        let report = await reports?.first { !["failed","generating"].contains($0.status) }
        let conversation = await conversations?.list.first
        guard !Task.isCancelled else { return }
        if let report, report.createdAt >= (conversation?.updatedAt ?? "") { target = .report(report.id) }
        else { target = conversation.map { .conversation($0.id) } }
    }
}
