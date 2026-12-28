import SwiftUI

/// 商品导航由后台分类驱动；排序与库存过滤在服务端分页前完成。
struct ShopView: View {
    @State private var catalog = CustomerCatalog()
    @Namespace private var categorySelection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var viewModel: ShopViewModel
    private let loadsRemoteData: Bool
    init(viewModel: ShopViewModel? = nil, loadsRemoteData: Bool = true) {
        _viewModel = StateObject(wrappedValue: viewModel ?? ShopViewModel())
        self.loadsRemoteData = loadsRemoteData
    }
    @StateObject private var cart = ShopCartStore.shared
    var body: some View {
        ScrollViewReader { _ in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 8) {
                        searchBar
                        NavigationLink { ShopCartView() } label: {
                            Image(systemName: "cart").font(.system(size: 22)).frame(width: 44, height: 44)
                                .overlay(alignment: .topTrailing) {
                                    if cart.itemCount > 0 {
                                        Text(cart.itemCount > 99 ? "99+" : "\(cart.itemCount)")
                                            .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                                            .padding(.horizontal, 5).padding(.vertical, 2)
                                            .background(Color.brandDefault, in: Capsule()).foregroundStyle(.white)
                                    }
                                }
                        }
                        .accessibilityLabel(L10n.text("购物车，\(cart.itemCount)件商品"))
                        .accessibilityIdentifier("shop-cart")
                    }.foregroundStyle(Color.accentDefault)
                    HStack(spacing: 8) {
                        NavigationLink { PointsView() } label: { pathway("积分商城", icon: "gift") }
                        NavigationLink { DiyBraceletView() } label: { pathway("DIY 定制", icon: "sparkles") }
                        NavigationLink { ShopOrderListView() } label: { pathway("我的订单", icon: "list.bullet.rectangle") }
                    }.buttonStyle(CardPressButtonStyle())
                    VStack(alignment: .leading, spacing: 15) {
                        HStack {
                            Text(L10n.text("全部商品")).font(AppTypography.reading.weight(.semibold))
                            Spacer()
                            Text(L10n.lookup(viewModel.isLoading ? L10n.text("寻找好物…") : L10n.text("\(viewModel.total) 件好物"))).font(AppTypography.caption).foregroundStyle(Color.textTertiary)
                        }.id("catalog")
                        categoryFilter
                        if let message = viewModel.categoryError { Button(L10n.lookup(message)) { Task { await viewModel.loadCategories() } }.font(AppTypography.caption) }
                        HStack {
                            Picker(L10n.text("商品排序"), selection: $viewModel.sort) {
                                Text(L10n.text("最新商品")).tag("newest"); Text(L10n.text("价格从低到高")).tag("price_asc"); Text(L10n.text("价格从高到低")).tag("price_desc")
                            }.tint(Color.accentDefault).onChange(of: viewModel.sort) { _, _ in viewModel.search() }
                            Spacer()
                            Toggle(L10n.text("只看有货"), isOn: $viewModel.inStock).font(AppTypography.caption).fixedSize().tint(Color.accentDefault)
                                .onChange(of: viewModel.inStock) { _, _ in viewModel.search() }
                        }
                        if let message = viewModel.errorMessage {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(L10n.lookup(message)).font(AppTypography.supporting)
                                Button(L10n.text("重新加载")) { Task { if viewModel.products.isEmpty { await viewModel.load() } else { await viewModel.loadMore() } } }
                            }.foregroundStyle(Color.accentDefault).padding(16).frame(maxWidth: .infinity, alignment: .leading).appCardSurface()
                        }
                        if viewModel.isLoading {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                                ForEach(0..<4) { _ in DFLoadingCard() }
                            }
                            .accessibilityElement(children: .ignore).accessibilityLabel(L10n.text("正在加载商品"))
                        }
                        else if viewModel.products.isEmpty && viewModel.errorMessage == nil {
                            VStack(spacing: 12) { Text(L10n.text("这次还没有找到")).font(AppTypography.title(20)); Text(L10n.text("换个关键词，或看看其他分类。")).font(AppTypography.supporting); Button(L10n.text("查看全部好物")) { viewModel.reset() } }.frame(maxWidth: .infinity).padding(.vertical, 42)
                        } else {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) { ForEach(viewModel.products) { productCard($0) } }
                            if viewModel.hasMore {
                                Button { Task { await viewModel.loadMore() } } label: { Text(L10n.lookup(viewModel.isLoadingMore ? L10n.text("正在加载…") : L10n.text("再看看 · 已展示 \(viewModel.products.count) / \(viewModel.total)"))).font(AppTypography.supporting).frame(maxWidth: .infinity).padding(16) }.disabled(viewModel.isLoadingMore)
                            }
                        }
                    }
                }.padding(18).padding(.bottom, AppSpacing.navBottom)
            }.softScrollEdge(.bottom).scrollDismissesKeyboard(.interactively)
        }.background(Color.bgPrimary).foregroundStyle(Color.textPrimary)
            .toolbar(.hidden, for: .navigationBar)
            .boardVisit(.shop)
            .customerCatalog($catalog, keys: loadsRemoteData ? viewModel.products.map { .init(.product, $0.id) } : [])
            .task { if loadsRemoteData { if viewModel.products.isEmpty { await viewModel.load() }; await viewModel.loadCategories() } }
            .refreshable { if loadsRemoteData { await viewModel.load(); await viewModel.loadCategories() } }
    }
    private var categoryFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                ForEach(viewModel.shopCategories) { cat in
                    Button { viewModel.selectCategory(cat.id) } label: {
                        Text(L10n.lookup(cat.name)).font(AppTypography.supporting).padding(.horizontal, 15).padding(.vertical, 11)
                            .background {
                                Capsule().fill(Color.bgSecondary)
                                if viewModel.selectedCategoryId == cat.id {
                                    Capsule().fill(Color.accentDefault.opacity(0.16))
                                        .matchedGeometryEffect(id: "category", in: categorySelection)
                                }
                            }
                            .overlay(Capsule().stroke(viewModel.selectedCategoryId == cat.id ? Color.accentDefault : Color.clear))
                            .contentShape(Capsule())
                    }.accessibilityAddTraits(viewModel.selectedCategoryId == cat.id ? .isSelected : [])
                }
            }
            .animation(reduceMotion ? nil : AppMotion.selection, value: viewModel.selectedCategoryId)
        }.buttonStyle(CardPressButtonStyle()).foregroundStyle(Color.accentDefault)
    }
    private func pathway(_ title: String, icon: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(Color.accentDefault)
                .frame(width: 46, height: 46).background(Color.accentDefault.opacity(0.12), in: RoundedRectangle(cornerRadius: AppRadius.md))
            Text(L10n.lookup(title)).font(AppTypography.caption).foregroundStyle(Color.textSecondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 6)
    }
    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.textTertiary)
            TextField(L10n.text("搜索商品名称"), text: $viewModel.keyword).frame(minWidth: 0).submitLabel(.search).onSubmit { viewModel.search() }.accessibilityIdentifier("shop-search")
            if !viewModel.keyword.isEmpty { Button { viewModel.keyword = ""; viewModel.search() } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel(L10n.text("清除搜索")) }
            Button(L10n.text("搜索")) { viewModel.search() }.tint(Color.accentDefault).fixedSize().frame(minWidth: 40, minHeight: 44)
        }.font(AppTypography.body).padding(.horizontal, 12)
            .background(Color.bgSecondary, in: RoundedRectangle(cornerRadius: AppRadius.md))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.md)
                    .strokeBorder(Color.borderStrong, lineWidth: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
    private func productCard(_ product: ShopProduct) -> some View {
        NavigationLink { ShopProductDetailView(product: product) } label: {
            VStack(alignment: .leading, spacing: 0) {
                GeometryReader { geometry in
                    RemoteImage(urlString: product.mainImage, placeholderIcon: "bag", contentMode: .fill)
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                }.aspectRatio(1, contentMode: .fit)
                    .overlay(alignment: .topLeading) {
                        if product.stock <= 0 { badge("暂时售罄") }
                        else if product.isExperience == true { badge("体验商品") }
                        else if let tag = product.tags?.split(whereSeparator: { $0 == "," || $0 == "，" }).first { badge(String(tag)) }
                    }
                VStack(alignment: .leading, spacing: 8) {
                    Text(catalog.text(.init(.product, product.id), product.name)).font(AppTypography.body.weight(.medium)).lineLimit(2).frame(minHeight: 38, alignment: .top)
                    Text(L10n.lookup(product.priceText)).appNumericFont(21, weight: .semibold).foregroundStyle(Color.brandDefault).monospacedDigit()
                }.padding(13).frame(maxWidth: .infinity, alignment: .leading)
            }.appCardSurface()
        }.buttonStyle(CardPressButtonStyle())
    }
    private func badge(_ text: String) -> some View { Text(L10n.lookup(text)).font(AppTypography.micro).padding(7).background(Color.bgPrimary.opacity(0.85)).clipShape(Capsule()).padding(8) }
}

struct ShopProductDetailView: View {
    @State private var catalog = CustomerCatalog()
    private var productKey: CustomerCatalog.Key { .init(.product, viewModel.product.id) }
    private var blocked: Bool {
        CustomerCatalog.english && (viewModel.product.hasNamedOptions || catalog.blocked([productKey]))
    }
    @StateObject private var viewModel: ShopProductDetailViewModel
    @StateObject private var cart = ShopCartStore.shared
    @State private var selectedSkuId: Int64?
    @State private var selectedImage: String?
    @State private var quantity = 1
    @State private var showCart = false
    @State private var added = false
    @State private var isFavorited = false
    @State private var showSpecs = false
    @State private var purchaseMode = "select"
    @State private var directItems: [ShopCartItem] = []
    @State private var showCheckout = false

    init(product: ShopProduct) {
        _viewModel = StateObject(wrappedValue: ShopProductDetailViewModel(product: product))
    }

    // MARK: - 收藏
    private func syncFavoriteState() async {
        if let resp: ProductFavoritesResponse = try? await APIClient.shared.request(.productFavorites) {
            isFavorited = resp.list.contains { $0.id == viewModel.product.id }
        }
    }

    private func toggleFavorite() {
        let target = !isFavorited
        isFavorited = target
        Task {
            do {
                if target {
                    let _: FavoriteResponse = try await APIClient.shared.request(.productFavorite(viewModel.product.id))
                } else {
                    let _: FavoriteResponse = try await APIClient.shared.request(.productUnfavorite(viewModel.product.id))
                }
            } catch {
                isFavorited = !target
            }
        }
    }

    private var selectedSku: ProductSku? {
        guard let selectedSkuId else { return viewModel.product.skus?.first }
        return viewModel.product.skus?.first { $0.id == selectedSkuId }
    }

    private var availableStock: Int { selectedSku?.stock ?? viewModel.product.stock }
    private var unitPrice: Double { selectedSku?.price ?? viewModel.product.price }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                RemoteImage(urlString: selectedImage ?? imageAsset,
                            placeholderIcon: "bag.fill", contentMode: .fill)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipped()

                if let images = viewModel.product.images, images.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 10) { ForEach(images.sorted(by: { $0.sort < $1.sort })) { image in
                        Button { selectedImage = image.imageUrl } label: { RemoteImage(urlString: image.imageUrl, contentMode: .fit).frame(width: 68, height: 68).clipShape(RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).stroke(selectedImage == image.imageUrl ? Color.accentDefault : Color.clear)) }.accessibilityLabel(L10n.text("查看商品图片 \(image.sort + 1)"))
                    } }.padding(.horizontal, AppSpacing.lg) }
                }
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    if viewModel.product.isExperience == true { experienceNotice() }
                    if blocked { CatalogNotice() }
                    Text(catalog.text(productKey, viewModel.product.name))
                        .font(AppTypography.title(24))
                        .foregroundStyle(.textPrimary)
                    HStack(alignment: .firstTextBaseline) {
                        Text("¥\(unitPrice, specifier: "%.2f")")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(.brandDefault)
                        if let market = viewModel.product.marketPrice, market > unitPrice {
                            Text("¥\(market, specifier: "%.2f")")
                                .font(AppTypography.supporting)
                                .foregroundStyle(.textTertiary)
                                .strikethrough()
                        }
                        Spacer()
                        Text(L10n.lookup(availableStock > 0 ? L10n.text("\(viewModel.product.isExperience == true ? L10n.text("模拟库存") : L10n.text("库存")) \(availableStock)") : L10n.text("暂时缺货")))
                            .font(AppTypography.caption)
                            .foregroundStyle(availableStock > 0 ? Color.textTertiary : Color.stateError)
                    }

                    GrowthCatalogPriceView(items: [.init(itemType: selectedSku == nil ? "shop_product" : "shop_sku", itemId: String(selectedSku?.id ?? viewModel.product.id), quantity: quantity)], experience: viewModel.product.isExperience == true)
                    Button { purchaseMode = "select"; showSpecs = true } label: {
                        HStack(spacing: 12) {
                            Text(L10n.text("选择")).foregroundStyle(Color.textTertiary)
                            Text(L10n.text("\(selectedSku?.specValue ?? L10n.text("默认规格"))，\(quantity) 件")).foregroundStyle(Color.textPrimary)
                            Spacer(); Image(systemName: "chevron.right").foregroundStyle(Color.textTertiary)
                        }.font(AppTypography.body).padding(.vertical, 14)
                    }.buttonStyle(.plain).disabled(!viewModel.verified)

                    Divider().overlay(Color.borderDefault)
                    Text(L10n.text("商品说明"))
                        .font(AppTypography.reading.weight(.semibold))
                        .foregroundStyle(.textPrimary)
                    Text(catalog.text(productKey, viewModel.product.description, field: "description"))
                        .font(AppTypography.body)
                        .foregroundStyle(.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let source = viewModel.product.sourceUrl, let url = URL(string: source), url.scheme == "https" {
                        Divider().overlay(Color.borderDefault)
                        Link(viewModel.product.sourceName ?? L10n.text("查看商品案例来源"), destination: url).font(AppTypography.body).foregroundStyle(Color.accentDefault)
                        Text(L10n.lookup(viewModel.product.sourceNote ?? "")).font(AppTypography.caption).foregroundStyle(Color.textTertiary)
                    }
                    if let message = viewModel.errorMessage {
                        Text(L10n.lookup(message)).font(AppTypography.caption).foregroundStyle(.stateWarning)
                        Button(L10n.text("重新加载商品")) { Task { await viewModel.load() } }
                    }
                }
                .padding(.horizontal, AppSpacing.lg)
                .padding(.bottom, 92)
            }
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("商品详情"))
        .boardVisit(.shop, action: .product)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    toggleFavorite()
                } label: {
                    Image(systemName: isFavorited ? "heart.fill" : "heart")
                        .font(AppTypography.reading.weight(.semibold))
                        .foregroundStyle(isFavorited ? Color.brandDefault : Color.accentDefault)
                }
                .buttonStyle(.plain)
            }
        }
        .customerCatalog($catalog, keys: [productKey])
        .task { await syncFavoriteState() }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: AppSpacing.md) {
                Button { showCart = true } label: {
                    Image(systemName: "cart")
                        .font(.system(size: 20))
                        .foregroundStyle(.accentDefault)
                        .frame(width: 44, height: 44)
                        .background(Color.bgTertiary)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg))
                        .overlay(alignment: .topTrailing) {
                            if cart.itemCount > 0 {
                                Text("\(cart.itemCount)").font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.white).padding(5).background(Color.brandDefault).clipShape(Circle())
                            }
                        }
                }.buttonStyle(.plain)
                Button { purchaseMode = "add"; showSpecs = true } label: {
                    Text(L10n.lookup(added ? L10n.text("已加入") : L10n.text("加入购物车"))).font(AppTypography.supporting.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.accentDefault.opacity(0.22)).foregroundStyle(Color.accentDefault).clipShape(Capsule())
                }.disabled(!canPurchase)
                Button { purchaseMode = "buy"; showSpecs = true } label: {
                    Text(L10n.text("立即购买")).font(AppTypography.supporting.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        .background(Color.brandDefault).foregroundStyle(.white).clipShape(Capsule())
                }.disabled(!canPurchase)

            }
            .padding(.horizontal, AppSpacing.lg).padding(.vertical, AppSpacing.sm)
            .background(.ultraThinMaterial)
        }
        .sheet(isPresented: $showSpecs) { specificationSheet }
        .navigationDestination(isPresented: $showCart) { ShopCartView() }
        .navigationDestination(isPresented: $showCheckout) { ShopCheckoutView(items: directItems, consumesCart: false) }
        .task {
            await viewModel.load()
            selectedSkuId = viewModel.product.skus?.first(where: { $0.stock > 0 })?.id
        }
    }

    private var canPurchase: Bool { !blocked && viewModel.verified && !viewModel.isLoading && availableStock > 0 && viewModel.product.status == "on_shelf" }
    private var specificationSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(L10n.text("选择规格与数量")).font(AppTypography.title(20)); Spacer()
                Button { showSpecs = false } label: { Image(systemName: "xmark.circle.fill").font(.title2) }.accessibilityLabel(L10n.text("关闭规格选择"))
            }
            HStack(spacing: 16) {
                RemoteImage(urlString: imageAsset, placeholderIcon: "bag", contentMode: .fill).frame(width: 80, height: 80).clipped().clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 8) {
                    Text("¥\(unitPrice, specifier: "%.2f")").font(.system(size: 24, weight: .semibold)).foregroundStyle(Color.brandDefault)
                    Text(catalog.text(productKey, viewModel.product.name)).font(AppTypography.body).lineLimit(2)
                    Text(L10n.text("可选 \(availableStock) 件")).font(AppTypography.caption).foregroundStyle(Color.textTertiary)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let skus = viewModel.product.skus, !skus.isEmpty {
                        Text(L10n.text("选择规格"))
                            .font(AppTypography.body.weight(.semibold))
                            .foregroundStyle(.textPrimary)
                        FlowLayout(spacing: AppSpacing.sm) {
                            ForEach(skus) { sku in
                                Button {
                                    selectedSkuId = sku.id
                                    quantity = min(quantity, max(1, sku.stock))
                                } label: {
                                    Text("\(sku.specName) · \(sku.specValue)")
                                        .font(AppTypography.caption)
                                        .foregroundStyle(selectedSku?.id == sku.id ? Color.white : Color.textSecondary)
                                        .padding(.horizontal, 12).padding(.vertical, 8)
                                        .background(selectedSku?.id == sku.id ? Color.brandDefault : Color.bgTertiary)
                                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.sm))
                                }
                                .buttonStyle(.plain)
                                .disabled(sku.stock <= 0)
                                .opacity(sku.stock > 0 ? 1 : 0.4)
                            }
                        }
                    }

                    HStack {
                        Text(L10n.text("数量"))
                            .font(AppTypography.body.weight(.semibold))
                            .foregroundStyle(.textPrimary)
                        Spacer()
                        quantityStepper
                    }

                }
            }
            DFPrimaryButton(title: purchaseMode == "buy" ? L10n.text("确认并去结算") : purchaseMode == "add" ? L10n.text("确认加入购物车") : L10n.text("确定"), isEnabled: canPurchase) {
                if purchaseMode == "add" {
                    cart.add(product: viewModel.product, sku: selectedSku, quantity: quantity)
                    BoardAnalytics.action(.shop, .cart)
                    added = true
                }
                if purchaseMode == "buy" {
                    BoardAnalytics.action(.shop, .cart)
                    directItems = [ShopCartItem(productId: viewModel.product.id, skuId: selectedSku?.id ?? 0,
                        productName: viewModel.product.name, skuSpec: selectedSku.map { "\($0.specName)：\($0.specValue)" } ?? "默认规格",
                        image: viewModel.product.mainImage, unitPrice: unitPrice, quantity: quantity, stock: availableStock, isExperience: viewModel.product.isExperience)]
                    showCheckout = true
                }
                showSpecs = false
            }
        }.padding(22).background(Color.bgSecondary).foregroundStyle(Color.textPrimary)
            .presentationDetents([.medium, .large]).appSheetSurface()
    }

    private var imageAsset: String {
        if viewModel.product.mainImage.hasPrefix("http") || viewModel.product.mainImage.hasPrefix("/catalog-experiences/") { return viewModel.product.mainImage }
        return ImageMapper.productImage(for: viewModel.product.name) ?? viewModel.product.mainImage
    }

    private var quantityStepper: some View {
        HStack(spacing: 0) {
            Button { quantity = max(1, quantity - 1) } label: {
                Image(systemName: "minus").frame(width: 44, height: 44)
            }.disabled(quantity <= 1).accessibilityLabel(L10n.text("减少数量"))
            Text("\(quantity)").frame(minWidth: 42, minHeight: 44).monospacedDigit().appNumericTransition(value: quantity)
            Button { quantity = min(99, min(availableStock, quantity + 1)) } label: {
                Image(systemName: "plus").frame(width: 44, height: 44)
            }.disabled(quantity >= min(99, availableStock)).accessibilityLabel(L10n.text("增加数量"))
        }
        .buttonStyle(CardPressButtonStyle())
        .font(AppTypography.supporting.weight(.semibold)).foregroundStyle(.textPrimary)
        .background(Color.bgTertiary).clipShape(RoundedRectangle(cornerRadius: AppRadius.sm))
    }
}

struct ShopCartView: View {
    @State private var catalog = CustomerCatalog()
    private var blocked: Bool { !selected.isEmpty && catalog.blocked(selected.map { .init(.product, $0.productId) }) }
    @StateObject private var cart = ShopCartStore.shared

    @State private var excluded: Set<String> = []
    @State private var checkoutItems: [ShopCartItem] = []
    @State private var showCheckout = false
    private var selected: [ShopCartItem] { cart.items.filter { !excluded.contains($0.id) } }
    private var selectedTotal: Double { selected.reduce(0) { $0 + $1.subtotal } }
    var body: some View {
        Group {
            if cart.items.isEmpty {
                DFEmptyState(icon: "cart", title: L10n.text("购物车是空的"), subtitle: L10n.text("挑选一件心仪好物吧"))
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: AppSpacing.md) {
                        if blocked { CatalogNotice() }
                        ForEach(cart.items) { item in cartRow(item) }
                    }
                    .padding(AppSpacing.lg).padding(.bottom, 84)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("购物车"))
        .customerCatalog($catalog, keys: cart.items.map { .init(.product, $0.productId) })
        .boardVisit(.shop)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !cart.items.isEmpty {
                HStack(spacing: 12) {
                    Button {
                        excluded = selected.count == cart.items.count ? Set(cart.items.map(\.id)) : []
                    } label: { Label(L10n.text("全选"), systemImage: selected.count == cart.items.count ? "checkmark.circle.fill" : "circle").font(AppTypography.caption) }.tint(Color.accentDefault)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("合计")).font(AppTypography.micro).foregroundStyle(.textTertiary)
                        Text("¥\(selectedTotal, specifier: "%.2f")")
                            .font(.system(size: 20, weight: .semibold)).foregroundStyle(.brandDefault)
                    }
                    Button { checkoutItems = selected; showCheckout = true } label: {
                        Label(L10n.text("去结算 (\(selected.reduce(0) { $0 + $1.quantity }))"), systemImage: "creditcard")
                            .font(AppTypography.body.weight(.semibold)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(Color.brandDefault)
                            .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg))
                    }.disabled(selected.isEmpty || blocked).opacity(selected.isEmpty || blocked ? 0.5 : 1)
                }
                .padding(.horizontal, AppSpacing.lg).padding(.vertical, AppSpacing.sm)
                .background(.ultraThinMaterial)
            }
        }
        .navigationDestination(isPresented: $showCheckout) { ShopCheckoutView(items: checkoutItems) }
    }

    private func cartRow(_ item: ShopCartItem) -> some View {
        HStack(spacing: 10) {
            Button { if excluded.contains(item.id) { excluded.remove(item.id) } else { excluded.insert(item.id) } } label: {
                Image(systemName: excluded.contains(item.id) ? "circle" : "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(Color.accentDefault)
            }.accessibilityLabel(L10n.text("选择\(item.productName)")).accessibilityAddTraits(excluded.contains(item.id) ? [] : .isSelected)

            RemoteImage(urlString: imageAsset(item), placeholderIcon: "bag.fill", contentMode: .fill)
                .frame(width: 60, height: 70).clipped()
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.sm))
            VStack(alignment: .leading, spacing: 5) {
                Text(catalog.text(.init(.product, item.productId), item.productName)).font(AppTypography.body.weight(.semibold)).foregroundStyle(.textPrimary).lineLimit(2)
                Text(L10n.lookup((item.isExperience == true ? L10n.text("体验商品 · ") : "") + item.skuSpec)).font(AppTypography.micro).foregroundStyle(.textTertiary)
                Text("¥\(item.unitPrice, specifier: "%.2f")")
                    .font(AppTypography.body.weight(.semibold)).foregroundStyle(.brandDefault)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing) {
                Button { cart.remove(item) } label: {
                    Image(systemName: "trash").font(AppTypography.supporting).foregroundStyle(.textTertiary)
                }.buttonStyle(.plain)
                Spacer()
                HStack(spacing: 0) {
                    Button { cart.setQuantity(for: item.id, quantity: item.quantity - 1) } label: {
                        Image(systemName: "minus").frame(width: 30, height: 30)
                    }.disabled(item.quantity <= 1)
                    Text("\(item.quantity)").font(AppTypography.caption).frame(width: 30).monospacedDigit()
                    Button { cart.setQuantity(for: item.id, quantity: item.quantity + 1) } label: {
                        Image(systemName: "plus").frame(width: 30, height: 30)
                    }.disabled(item.quantity >= min(99, item.stock))
                }
                .foregroundStyle(.textPrimary).background(Color.bgTertiary)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.sm))
            }
        }
        .padding(AppSpacing.md).appCardSurface()
    }

    private func imageAsset(_ item: ShopCartItem) -> String {
        if item.image.hasPrefix("http") || item.image.hasPrefix("/catalog-experiences/") { return item.image }
        return ImageMapper.productImage(for: item.productName) ?? item.image
    }
}

struct ShopCheckoutView: View {
    @State private var catalog = CustomerCatalog()
    private var productKeys: [CustomerCatalog.Key] { checkoutItems.map { .init(.product, $0.productId) } }
    private var blocked: Bool {
        if let pending = viewModel.pendingRequest { return CustomerCatalog.english && pending.catalogRevisions == nil }
        return catalog.blocked(productKeys)
    }
    @EnvironmentObject private var authStore: AuthStore
    @StateObject private var cart = ShopCartStore.shared
    @StateObject private var viewModel = ShopCheckoutViewModel()
    @State private var showResult = false
    @State private var checkoutItems: [ShopCartItem]
    private let consumesCart: Bool
    private let checkoutOwner: String
    init(items: [ShopCartItem], consumesCart: Bool = true) {
        _checkoutItems = State(initialValue: items)
        self.consumesCart = consumesCart
        self.checkoutOwner = AuthStore.shared.userId
    }
    private var checkoutTotal: Double { checkoutItems.reduce(0) { $0 + $1.subtotal } }

    var body: some View {
        Group {
            if !authStore.isLoggedIn || authStore.userId != checkoutOwner {
                LoginRequiredView(title: L10n.text("登录后结算"), subtitle: L10n.text("订单和收货地址将保存到你的账户"),
                                  isPresented: .constant(false))
            } else {
                checkoutContent
            }
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("确认订单"))
        .boardVisit(.shop)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showResult) {
            if let order = viewModel.completedOrder, let payment = viewModel.payment {
                ShopPaymentResultView(order: order, payment: payment)
            }
        }
        .task { await viewModel.loadAddresses() }
        .customerCatalog($catalog, keys: productKeys, refresh: viewModel.catalogRefresh)
    }

    private var checkoutContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: AppSpacing.md) {
                if checkoutItems.contains(where: { $0.isExperience == true }) { experienceNotice() }
                section(title: L10n.text("收货地址"), icon: "mappin.and.ellipse") {
                    if viewModel.isLoading {
                        ProgressView().tint(.accentDefault).frame(maxWidth: .infinity, minHeight: 70)
                    } else if viewModel.addresses.isEmpty {
                        NavigationLink { AddressListView() } label: {
                            Label(L10n.text("请先添加收货地址"), systemImage: "plus.circle")
                                .font(AppTypography.body.weight(.medium)).foregroundStyle(.accentDefault)
                                .frame(maxWidth: .infinity, minHeight: 64)
                        }
                    } else {
                        Picker(L10n.text("收货地址"), selection: $viewModel.selectedAddressId) {
                            ForEach(viewModel.addresses) { address in
                                Text("\(address.name) · \(address.fullAddress)").tag(Optional(address.id))
                            }
                        }
                        .pickerStyle(.menu).tint(.accentDefault)
                    }
                }

                section(title: L10n.text("商品清单"), icon: "bag") {
                    VStack(spacing: AppSpacing.sm) {
                        if blocked { CatalogNotice() }
                        ForEach(checkoutItems) { item in
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(catalog.text(.init(.product, item.productId), item.productName)).font(AppTypography.supporting.weight(.medium)).foregroundStyle(.textPrimary)
                                    if CustomerCatalog.english { CatalogTerms(terms: catalog.items[.init(.product, item.productId)]) }
                                    Text("\(item.skuSpec) × \(item.quantity)").font(AppTypography.micro).foregroundStyle(.textTertiary)
                                }
                                Spacer()
                                Text("¥\(item.subtotal, specifier: "%.2f")")
                                    .font(AppTypography.supporting.weight(.semibold)).foregroundStyle(.textPrimary)
                            }
                        }
                    }
                }

                section(title: L10n.text("订单备注"), icon: "square.and.pencil") {
                    TextField(L10n.text("选填，给商城留言"), text: $viewModel.note, axis: .vertical)
                        .font(AppTypography.supporting).foregroundStyle(.textPrimary).lineLimit(2...4)
                }

                VStack(spacing: AppSpacing.sm) {
                    HStack { Text(L10n.text("商品金额")); Spacer(); Text("¥\(checkoutTotal, specifier: "%.2f")") }
                    HStack { Text(L10n.text("运费")); Spacer(); Text(L10n.text("以服务端结算为准")) }
                }
                .font(AppTypography.supporting).foregroundStyle(.textSecondary)
                .padding(AppSpacing.md).background(Color.bgSecondary)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg))

                if let error = viewModel.errorMessage {
                    Text(L10n.lookup(error)).font(AppTypography.caption).foregroundStyle(.stateError)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(AppSpacing.lg).padding(.bottom, 84)
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: AppSpacing.md) {
                Text("¥\(checkoutTotal, specifier: "%.2f")")
                    .font(.system(size: 20, weight: .semibold)).foregroundStyle(.brandDefault)
                DFPrimaryButton(title: L10n.text("提交订单并支付"), icon: "creditcard",
                                isEnabled: !blocked && viewModel.selectedAddressId != nil && !checkoutItems.isEmpty,
                                isLoading: viewModel.isSubmitting) {
                    Task {
                        if await viewModel.submit(items: checkoutItems, catalog: catalog) {
                            guard authStore.userId == checkoutOwner else { return }
                            if consumesCart { cart.consume(checkoutItems) }
                            showResult = true
                        }
                    }
                }
            }
            .padding(.horizontal, AppSpacing.lg).padding(.vertical, AppSpacing.sm)
            .background(.ultraThinMaterial)
        }
    }

    private func section<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Label(L10n.lookup(title), systemImage: icon).font(AppTypography.body.weight(.semibold)).foregroundStyle(.textPrimary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.md).appCardSurface()
    }
}

struct ShopPaymentResultView: View {
    let order: ShopOrder
    let payment: PaymentRecord

    private var succeeded: Bool { payment.status == "success" }

    var body: some View {
        VStack(spacing: AppSpacing.xl) {
            Spacer()
            Image(systemName: succeeded ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 68)).foregroundStyle(succeeded ? Color.stateSuccess : Color.stateWarning)
            VStack(spacing: AppSpacing.sm) {
                Text(L10n.lookup(succeeded ? L10n.text("支付成功") : L10n.text("支付结果待确认")))
                    .font(.system(size: 24, weight: .semibold)).foregroundStyle(.textPrimary)
                Text(L10n.lookup(order.isExperience ? L10n.text("体验订单已记录，支付和物流均为模拟，不实际扣款、发货或发放消费积分。") : (succeeded ? L10n.text("订单已支付，可在商城订单中查看履约进度。") : L10n.text("支付单已创建，可稍后在订单中查询结果。"))))
                    .font(AppTypography.supporting).foregroundStyle(.textSecondary).multilineTextAlignment(.center)
            }
            VStack(spacing: AppSpacing.sm) {
                resultRow("订单号", order.orderNo)
                resultRow("支付单号", payment.paymentNo)
                resultRow("实付金额", "¥\(String(format: "%.2f", payment.amount))")
                resultRow("支付渠道", CashPayment.channelTitle(payment.channel))
            }
            .padding(AppSpacing.lg).background(Color.bgSecondary)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg))
            NavigationLink { ShopOrderDetailView(orderId: order.id, paid: succeeded) } label: {
                Label(L10n.text("查看商城订单"), systemImage: "doc.text")
                    .font(AppTypography.body.weight(.semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 44).background(Color.brandDefault)
                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.lg))
            }
            Spacer()
        }
        .padding(.horizontal, AppSpacing.xl).background(Color.bgPrimary)
        .workspaceTitle(L10n.text("支付结果")).navigationBarTitleDisplayMode(.inline)
    }

    private func resultRow(_ label: String, _ value: String) -> some View {
        HStack { Text(L10n.lookup(label)).foregroundStyle(.textTertiary); Spacer(); Text(L10n.lookup(value)).foregroundStyle(.textPrimary) }
            .font(AppTypography.supporting)
    }
}

struct ShopOrderListView: View {
    @StateObject private var viewModel = ShopOrderListViewModel()
    @State private var selectedStatus: String? = nil
    private let statuses: [(String?, String)] = [(nil, "全部"), ("pending_payment", "待付款"), ("paid", "待发货"), ("shipped", "待收货"), ("completed", "已完成"), ("in_return", "售后中"), ("cancelled", "已取消")]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.sm) {
                    ForEach(Array(statuses.enumerated()), id: \.offset) { _, item in
                        Button {
                            AppMotion.perform { selectedStatus = item.0 }
                        } label: {
                            Text(L10n.lookup(item.1)).font(AppTypography.caption.weight(selectedStatus == item.0 ? .semibold : .regular))
                                .foregroundStyle(selectedStatus == item.0 ? Color.white : Color.textSecondary)
                                .padding(.horizontal, 13).padding(.vertical, 8)
                                .background(selectedStatus == item.0 ? Color.brandDefault : Color.bgTertiary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(CardPressButtonStyle())
                        .accessibilityAddTraits(selectedStatus == item.0 ? .isSelected : [])
                    }
                }.padding(.horizontal, AppSpacing.lg).padding(.vertical, AppSpacing.md)
            }
            Group {
                if viewModel.isLoading && viewModel.orders.isEmpty { DFLoadingView() }
                else if viewModel.orders.isEmpty { DFEmptyState(icon: "doc.text", title: L10n.text("暂无商城订单"), subtitle: viewModel.errorMessage ?? L10n.text("去商城逛逛吧")) }
                else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: AppSpacing.md) {
                            ForEach(viewModel.orders) { order in
                                NavigationLink { ShopOrderDetailView(orderId: order.id) } label: { orderCard(order) }.buttonStyle(.plain)
                                    .accessibilityIdentifier("customer.shop.order.\(order.id)")
                            }
                        }.padding(.horizontal, AppSpacing.lg).padding(.bottom, AppSpacing.xl)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.bgPrimary).workspaceTitle(L10n.text("商城订单")).navigationBarTitleDisplayMode(.inline)
        .task(id: selectedStatus) { await viewModel.load(status: selectedStatus) }.refreshable { await viewModel.load(status: selectedStatus) }
    }

    private func orderCard(_ order: ShopOrder) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Text(L10n.lookup(order.orderNo)).font(AppTypography.micro).foregroundStyle(.textTertiary)
                Spacer(); Text(L10n.lookup(order.statusText)).font(AppTypography.caption.weight(.medium)).foregroundStyle(.stateWarning)
            }
            if order.isExperience { Text(L10n.text("体验订单 · 模拟流程")).font(AppTypography.caption).foregroundStyle(Color.accentDefault) }
            Text(order.items?.first?.productName ?? L10n.text("商城订单"))
                .font(AppTypography.body.weight(.semibold)).foregroundStyle(.textPrimary)
            HStack {
                Text(L10n.lookup(order.createTime)).font(AppTypography.micro).foregroundStyle(.textTertiary)
                Spacer(); Text("¥\(order.payAmount, specifier: "%.2f")").font(AppTypography.reading.weight(.semibold)).foregroundStyle(.brandDefault)
            }
        }
        .padding(AppSpacing.md).appCardSurface()
    }
}

struct ShopReturnRecord: Decodable, Identifiable {
    let id: Int64
    let returnNo: String
    let status: String
    let reason: String
    let refundAmount: Double
    let carrier, trackingNo, reviewNote: String

    var statusText: String {
        ["pending_review":"等待商家审核", "approved":"审核通过，请寄回商品", "return_shipping":"商品寄回中",
         "return_received":"商家已收货，等待退款", "refunding":"退款处理中", "completed":"退款已完成",
         "rejected":"申请已拒绝"][status] ?? status
    }
}
struct ShopReturnCreated: Decodable { let id: Int64; let returnNo: String }

struct ShopOrderDetailView: View {
    private enum Action { case pay, cancel, receive, requestReturn, ship(Int64) }

    let orderId: Int64
    @State private var order: ShopOrder?
    @State private var returns: [ShopReturnRecord]?
    @State private var errorMessage: String?
    @State private var busy = false
    @State private var reason = ""
    @State private var carrier = ""
    @State private var tracking = ""
    @State private var confirmCancel = false
    @State private var confirmReceipt = false
    @State private var paymentConfirmed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(orderId: Int64, paid: Bool = false) {
        self.orderId = orderId
        _paymentConfirmed = State(initialValue: paid)
    }

    private var awaitingSync: Bool { paymentConfirmed && order?.status == "pending_payment" }
    private var cleanReason: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanCarrier: String { carrier.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanTracking: String { tracking.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            if let order {
                if order.isExperience { Section { experienceNotice() } }
                overview(order)
                itemRows(order)
                actions(order)
                if let returns {
                    if ["paid", "shipped", "completed"].contains(order.status),
                       !returns.contains(where: { $0.status != "rejected" }) {
                        returnForm
                    }
                    ForEach(returns) { record in afterSale(record) }
                }
            } else if !busy { Text(L10n.text("订单详情尚未加载")) }
            if busy { ProgressView() }
            if let errorMessage { Text(L10n.lookup(errorMessage)).foregroundStyle(.red) }
            Button(L10n.text("刷新订单进度")) { Task { await load() } }
                .disabled(busy).accessibilityIdentifier("customer.shop.reload")
        }
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .workspaceTitle(L10n.text("订单详情")).navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .task { await load() }.refreshable { await load() }
        .task(id: awaitingSync) {
            guard awaitingSync else { return }
            for _ in 0..<10 {
                do {
                    try await Task.sleep(for: .milliseconds(1200))
                    guard awaitingSync else { return }
                    if busy { continue }
                    let latest: ShopOrder = try await APIClient.shared.request(.shopOrderById(orderId))
                    guard !Task.isCancelled, awaitingSync else { return }
                    order = latest
                    if latest.status != "pending_payment" { return }
                } catch is CancellationError { return }
                catch { if !Task.isCancelled { errorMessage = error.localizedDescription }; return }
            }
        }
        .confirmationDialog(L10n.text("取消这笔订单？"), isPresented: $confirmCancel, titleVisibility: .visible) {
            Button(L10n.text("确认取消"), role: .destructive) { Task { await act(.cancel) } }
            Button(L10n.text("返回"), role: .cancel) {}
        }
        .alert(order?.isExperience == true ? L10n.text("完成模拟收货？") : L10n.text("确认已收到商品？"),
               isPresented: $confirmReceipt) {
            Button(L10n.text("返回"), role: .cancel) {}
            Button(L10n.text("确认收货")) { Task { await act(.receive) } }
        }
    }

    private func amount(_ value: Double) -> String { String(format: "¥%.2f", value) }

    private func overview(_ order: ShopOrder) -> some View {
        Section(L10n.text("订单进度")) {
            Text(L10n.lookup(awaitingSync ? "已支付，订单同步中" : order.statusText))
                .font(AppTypography.section).foregroundStyle(Color.accentDefault)
                .contentTransition(.opacity).animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: order.status)
                .accessibilityIdentifier("customer.shop.status")
            Text(order.orderNo).font(AppTypography.caption).textSelection(.enabled)
            if !order.createTime.isEmpty {
                LabeledContent(L10n.text("下单时间"), value: String(order.createTime.prefix(16)).replacingOccurrences(of: "T", with: " "))
            }
            LabeledContent(L10n.text("商品金额"), value: order.merchandiseAmount.map(amount) ?? "—")
            LabeledContent(L10n.text("运费"), value: order.freight.map(amount) ?? L10n.text("待核对"))
            LabeledContent(L10n.lookup(order.status == "pending_payment" && !awaitingSync ? "应付合计" : "订单金额"),
                           value: amount(order.payAmount)).bold().monospacedDigit()
            if order.status != "pending_payment" { GrowthOrderPriceView(kind: "shop_order", number: order.orderNo) }
            if !order.note.isEmpty { LabeledContent(L10n.text("订单备注"), value: order.note) }
            if let logistics = order.logistics, !logistics.trackingNo.isEmpty {
                Label("\(logistics.expressCompany) · \(logistics.trackingNo)", systemImage: "shippingbox").textSelection(.enabled)
                if !logistics.shipTime.isEmpty { LabeledContent(L10n.text("发货时间"), value: logistics.shipTime) }
            }
        }
    }

    private func itemRows(_ order: ShopOrder) -> some View {
        Section(L10n.text("商品清单")) {
            ForEach(order.items ?? []) { item in
                let terms = CustomerCatalog.english ? order.catalogSnapshot?["shop-product:\(item.productId)"] : nil
                HStack(spacing: 12) {
                    if let image = item.image, !image.isEmpty {
                        RemoteImage(urlString: image, placeholderIcon: "bag").frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(terms?.text("title") ?? item.productName)
                        let spec = item.skuSpec.flatMap { $0.isEmpty ? nil : $0 } ?? L10n.text("默认规格")
                        Text("\(spec) · ×\(item.quantity)").font(.caption).foregroundStyle(Color.textSecondary)
                    }
                    Spacer()
                    Text(amount(item.price * Double(item.quantity))).monospacedDigit()
                }
                CatalogTerms(terms: terms, accepted: true)
            }
        }
    }

    @ViewBuilder private func actions(_ order: ShopOrder) -> some View {
        if order.status == "pending_payment" && !paymentConfirmed {
            Section {
                if let deadline = order.paymentExpireTime, !deadline.isEmpty { Text(L10n.text("支付截止时间：\(deadline)")) }
                Button(L10n.text("继续支付")) { Task { await act(.pay) } }.disabled(busy)
                Button(L10n.text("取消订单"), role: .destructive) { confirmCancel = true }.disabled(busy)
            }
        }
        if order.status == "completed" {
            NavigationLink(L10n.text("评价本次体验")) { NativeOrderReview(kind: "shop_order", orderID: order.id) }
        }
        if order.status == "shipped" {
            Button(L10n.text("确认收货")) { confirmReceipt = true }.disabled(busy)
                .accessibilityIdentifier("customer.shop.receive")
        }
    }

    private var returnForm: some View {
        Section(L10n.text("申请售后")) {
            Text(L10n.text("未发货可申请退款。已发货商品审核通过后填写寄回物流。"))
                .font(.footnote).foregroundStyle(Color.textSecondary)
            TextField(L10n.text("填写退货或退款原因"), text: $reason, axis: .vertical)
                .lineLimit(3...5).accessibilityIdentifier("customer.shop.return.reason")
            Text("\(cleanReason.unicodeScalars.count) / 255").font(.caption).monospacedDigit()
                .foregroundStyle(cleanReason.unicodeScalars.count > 255 ? Color.stateError : Color.textSecondary)
            Button(L10n.text("提交售后申请")) { Task { await act(.requestReturn) } }
                .disabled(!(1...255).contains(cleanReason.unicodeScalars.count))
                .accessibilityIdentifier("customer.shop.return.submit")
        }.disabled(busy)
    }

    private func afterSale(_ record: ShopReturnRecord) -> some View {
        Section(L10n.text("售后进度")) {
            Text(L10n.lookup(record.statusText)).font(.headline)
                .accessibilityIdentifier("customer.shop.return.status")
            Text(record.returnNo).font(AppTypography.caption).textSelection(.enabled)
            Text(record.reason)
            LabeledContent(L10n.text("申请金额"), value: amount(record.refundAmount))
            if !record.reviewNote.isEmpty { LabeledContent(L10n.text("审核说明"), value: record.reviewNote) }
            if !record.trackingNo.isEmpty { Text("\(record.carrier) · \(record.trackingNo)").textSelection(.enabled) }
            if record.status == "approved" {
                Text(L10n.text("请先与商家核对退货地址，寄出后填写运单。")).font(.footnote)
                TextField(L10n.text("物流公司"), text: $carrier)
                    .accessibilityIdentifier("customer.shop.return.carrier")
                TextField(L10n.text("运单号"), text: $tracking)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("customer.shop.return.tracking")
                let tooLong = cleanCarrier.unicodeScalars.count > 80 || cleanTracking.utf8.count > 100
                if tooLong { Text(L10n.text("物流公司最多 80 字，运单号最多 100 字节。")).foregroundStyle(Color.stateError) }
                Button(L10n.text("提交寄回物流")) { Task { await act(.ship(record.id)) } }
                    .disabled(cleanCarrier.isEmpty || cleanTracking.isEmpty || tooLong)
                    .accessibilityIdentifier("customer.shop.return.ship")
            }
        }.disabled(busy)
    }

    @MainActor private func reload() async throws {
        let latest: ShopOrder = try await APIClient.shared.request(.shopOrderById(orderId))
        order = latest
        returns = nil
        returns = try await APIClient.shared.request(.shopReturns(orderId))
    }

    @MainActor private func load() async {
        guard !busy else { return }
        busy = true
        errorMessage = nil
        defer { busy = false }
        do { try await reload() }
        catch { if !Task.isCancelled { errorMessage = error.localizedDescription } }
    }

    @MainActor private func act(_ action: Action) async {
        guard !busy, let order else { return }
        busy = true
        errorMessage = nil
        defer { busy = false }
        do {
            switch action {
            case .pay:
                _ = try await CashCheckout.pay("shop_order", order.orderNo)
                paymentConfirmed = true
            case .cancel:
                guard order.status == "pending_payment", !paymentConfirmed else { return }
                self.order = try await APIClient.shared.request(.shopOrderCancel(orderId))
            case .receive:
                self.order = try await APIClient.shared.request(.shopOrderConfirm(orderId))
            case .requestReturn:
                let _: ShopReturnCreated = try await APIClient.shared.request(.shopReturnCreate(orderId, cleanReason))
                reason = ""
                returns = nil
            case .ship(let id):
                let result: PointsActionResult = try await APIClient.shared.request(.shopReturnShip(id, cleanCarrier, cleanTracking))
                guard result.success else { throw APIError.serverError(409, "寄回物流尚未确认，请刷新订单") }
                carrier = ""
                tracking = ""
                returns = nil
            }
            try await reload()
        } catch is CancellationError { }
        catch { errorMessage = error.localizedDescription }
    }
}

private func experienceNotice() -> some View {
    VStack(alignment: .leading, spacing: 6) {
        Label(L10n.text("体验商品 · 模拟流程"), systemImage: "sparkles").font(AppTypography.body.weight(.semibold)).foregroundStyle(Color.accentDefault)
        Text(L10n.text("不实际扣款或发货，不发放消费积分。物流和售后记录仅供体验。")).font(AppTypography.caption).foregroundStyle(Color.textSecondary)
    }.frame(maxWidth: .infinity, alignment: .leading).padding(14).appCardSurface()
}

#Preview {
    NavigationStack { ShopView() }
        .preferredColorScheme(.dark)
}
