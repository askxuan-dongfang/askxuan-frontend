//
//  MasterListView.swift
//  DongFangApp
//
//  法师列表页：顶部导航 + 分类标签 + 左侧分组筛选 + 法师卡片。
//

import SwiftUI

struct MasterListView: View {
    @State private var catalog = CustomerCatalog()
    @State private var searchVisible = false
    @State private var isDirectoryFilterPresented = false
    @FocusState private var searchFocused: Bool
    @StateObject private var viewModel: MasterListViewModel
    @State private var expandedGroups: Set<String> = ["提供服务"]

    init(initialBeliefCode: String? = nil) {
        _viewModel = StateObject(wrappedValue: MasterListViewModel(initialBeliefCode: initialBeliefCode))
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
            // 1. 顶部导航栏
            DFTopNavBar("找师傅") {
                EmptyView()
            } trailing: {
                Button {
                    AppMotion.perform { searchVisible.toggle() }
                    searchFocused = searchVisible
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.accentDefault)
                }
                .buttonStyle(CardPressButtonStyle())
                .accessibilityLabel(L10n.text("搜索"))
            }

            if searchVisible || !viewModel.searchText.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.textTertiary)
                    TextField(L10n.text("搜索名称、标签、服务或地区"), text: $viewModel.searchText)
                        .focused($searchFocused).submitLabel(.search).autocorrectionDisabled()
                        .accessibilityLabel(L10n.text("搜索师傅列表"))
                        .onSubmit { searchFocused = false }
                    if !viewModel.searchText.isEmpty { Button { viewModel.searchText = "" } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel(L10n.text("清除搜索")) }
                    Button(L10n.text("取消")) { viewModel.searchText = ""; searchVisible = false; searchFocused = false }.buttonStyle(.plain)
                }.padding(12).background(Color.bgSecondary, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 16).padding(.vertical, 6)
            }
            if let error = viewModel.errorMessage {
                HStack { Text(L10n.lookup(error)).font(AppTypography.caption); Spacer(); Button(L10n.text("重试")) { Task { await viewModel.load() } } }.padding(12)
            }
            }.directoryFilterDismissArea(isPresented: $isDirectoryFilterPresented)

            DirectoryFilterBar(beliefs: viewModel.beliefOptions, belief: $viewModel.selectedBeliefCode, region: $viewModel.selectedRegionCode, tradition: $viewModel.selectedTraditionCode, isPresented: $isDirectoryFilterPresented)
                .zIndex(1)

            HStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(viewModel.filterGroups, id: \.title) { group in
                            filterGroup(title: group.title, options: group.options)
                        }
                    }
                }
                .frame(width: 80)
                .background(Color.bgSecondary)
                .overlay(Rectangle().fill(Color.borderDivider).frame(width: 1), alignment: .trailing)

                if viewModel.isLoading && viewModel.masters.isEmpty {
                    DFLoadingView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.filteredMasters.isEmpty {
                    VStack { DFEmptyState(icon: "person.2", title: L10n.text("暂无符合条件的师傅"), subtitle: L10n.text("可以换个关键词或清除筛选")); Button(L10n.text("清除筛选")) { viewModel.clearFilters() } }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    masterListContent
                }
            }.directoryFilterDismissArea(isPresented: $isDirectoryFilterPresented)
        }
        .background(Color.bgPrimary)
        .toolbar(.hidden, for: .navigationBar)
        .customerCatalog($catalog, keys: viewModel.filteredMasters.map { .init(.master, $0.id) })
        .task {
            await viewModel.loadIfNeeded()
        }
        .refreshable { await viewModel.load() }
        .scrollDismissesKeyboard(.interactively)
        .boardVisit(.wish)
        .navigationDestination(for: Master.self) { master in
            MasterProfileView(masterId: master.id)
        }
    }

    // MARK: - 法师列表内容
    private var masterListContent: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: AppSpacing.md) {
                ForEach(viewModel.filteredMasters) { master in
                    NavigationLink(value: master) {
                        masterCard(master)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CardPressButtonStyle())
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, AppSpacing.sm)
            .padding(.bottom, AppSpacing.navBottom + 32)
        }
        .softScrollEdge(.bottom)
    }

    // MARK: - 教派标签胶囊
    private func tagPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L10n.lookup(title))
                .font(AppTypography.caption)
                .foregroundStyle(isSelected ? Color.white : Color.textTertiary)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(isSelected ? Color.brandDefault : Color.bgTertiary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 可折叠筛选组
    @ViewBuilder
    private func filterGroup(title: String, options: [ServiceFilterOption]) -> some View {
        let isExpanded = expandedGroups.contains(title)
        VStack(spacing: 0) {
            Button {
                if isExpanded {
                    expandedGroups.remove(title)
                } else {
                    expandedGroups.insert(title)
                }
            } label: {
                HStack(spacing: 2) {
                    Text(L10n.lookup(title))
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(isExpanded ? Color.accentDefault : Color.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8))
                        .foregroundStyle(isExpanded ? Color.accentDefault : Color.textTertiary)
                        .frame(width: 8)
                }
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("master-filter-group-\(title)")

            if isExpanded {
                ForEach(options) { option in
                    filterOption(title: option.name, isSelected: selectedValue(for: title) == option.code) {
                        setSelectedValue(option.code, for: title)
                    }
                    .accessibilityIdentifier("master-filter-option-\(title)-\(option.code.isEmpty ? "all" : option.code)")
                }
            }
        }
    }

    // MARK: - 筛选选项
    private func filterOption(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(isSelected ? Color.brandDefault : Color.clear)
                    .frame(width: 2)
                Text(L10n.lookup(title))
                    .font(AppTypography.caption.weight(isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? Color.brandDefault : Color.textTertiary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 4)
            }
            .background(isSelected ? Color.brandDefault.opacity(0.08) : Color.clear)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 法师卡片（水平布局：头像+信息）
    private func masterCard(_ master: Master) -> some View {
        HStack(spacing: AppSpacing.md) {
            // 头像 + 在线状态
            ZStack(alignment: .bottomTrailing) {
                RemoteImage(urlString: master.avatar, placeholderIcon: "person.circle.fill")
                    .frame(width: 72, height: 72)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.accentDefault, lineWidth: 2))

                Circle()
                    .fill(master.isOnline == true ? Color.stateSuccess : Color.textTertiary)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(Color.bgSecondary, lineWidth: 2))
                    .offset(x: -2, y: -2)
            }

            // 信息区：法号+流派 / 归属 / 真实评分 / 专长 / 可约服务 / 在线状态·价格
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(catalog.text(.init(.master, master.id), master.dharmaName))
                        .font(AppTypography.reading.weight(.semibold))
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)

                    Text("\(master.type)·\(master.sect)")
                        .font(AppTypography.micro.weight(.medium))
                        .foregroundStyle(masterTypeColor(for: master).opacity(0.95))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(masterTypeColor(for: master).opacity(0.12))
                        .clipShape(Capsule())
                        .lineLimit(1)
                }

                // 归属：独立执业大师无寺院
                Text(master.templeName.isEmpty ? L10n.text("平台直管 · 独立执业大师") : L10n.text("\(master.templeName) · \(master.position.isEmpty ? L10n.text("寺院法师") : master.position)"))
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.textTertiary)
                    .lineLimit(1)

                masterRating(master)

                // 专长（大师资料字段）
                HStack(spacing: 6) {
                    Text(L10n.text("专长"))
                        .font(AppTypography.micro)
                        .foregroundStyle(Color.textTertiary)
                    if master.specialties.isEmpty {
                        Text(L10n.text("暂无"))
                            .font(AppTypography.micro)
                            .foregroundStyle(Color.textTertiary)
                    } else {
                        ForEach(master.specialties.prefix(2), id: \.self) { specialty in
                            Text(L10n.lookup(specialty))
                                .font(AppTypography.micro)
                                .foregroundStyle(Color.brandDefault)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.brandDefault.opacity(0.1))
                                .clipShape(Capsule())
                                .lineLimit(1)
                        }
                    }
                }

                // 可提供服务（大师服务标签，S001-S013 自定价）
                HStack(spacing: 6) {
                    Text(L10n.text("可约"))
                        .font(AppTypography.micro)
                        .foregroundStyle(Color.textTertiary)
                    let services = viewModel.previewServices(master)
                    if !services.isEmpty {
                        ForEach(services) { service in
                            Text(L10n.lookup(service.name))
                                .font(AppTypography.micro)
                                .foregroundStyle(Color.stateSuccess)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.stateSuccess.opacity(0.1))
                                .clipShape(Capsule())
                                .lineLimit(1)
                        }
                    } else {
                        Text(L10n.text("暂未配置"))
                            .font(AppTypography.micro)
                            .foregroundStyle(Color.textTertiary)
                    }
                }

                // 在线状态 + 起价
                HStack {
                    Text(L10n.lookup(master.isOnline == true ? L10n.text("在线") : L10n.text("离线")))
                        .font(AppTypography.micro)
                        .foregroundStyle(master.isOnline == true ? Color.stateSuccess : Color.textTertiary)
                    Spacer()
                    Text(L10n.lookup(masterPriceText(master)))
                        .font(AppTypography.body.weight(.semibold))
                        .foregroundStyle(Color.brandDefault)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bgSecondary)
        .cornerRadius(AppRadius.md)
        .contentShape(Rectangle())
    }

    private func masterRating(_ master: Master) -> some View {
        let state = viewModel.ratingState(for: master)
        let text: String
        let hasRating: Bool
        switch state {
        case .rated(let average, let count):
            let averageText = average.formatted(.number.locale(L10n.store.locale).precision(.fractionLength(1)))
            let countText = count.formatted(.number.locale(L10n.store.locale))
            text = averageText + " · " + L10n.text("\(countText)条评价")
            hasRating = true
        case .unrated:
            text = L10n.text("暂无评分")
            hasRating = false
        case .unavailable:
            text = L10n.text("评分暂不可用")
            hasRating = false
        case .loading:
            text = "—"
            hasRating = false
        }
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "star.fill")
                .foregroundStyle(hasRating ? Color.accentDefault : Color.textTertiary)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(AppTypography.caption)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("评分") + " " + text)
        .accessibilityIdentifier("master-rating-\(master.id)")
    }

    /// 卡片起价：优先大师服务标签最低价，回退咨询费
    private func masterPriceText(_ master: Master) -> String {
        guard let value = viewModel.startingPrice(master) else { return "—" }
        return "¥" + value.formatted(.number.precision(.fractionLength(0...2))) + "起"
    }

    private func masterTypeColor(for master: Master) -> Color {
        if master.type.contains("道") || master.sect.contains("全真") {
            return Color.accentDefault
        }
        if master.sect.contains("藏") {
            return Color(red: 158/255, green: 143/255, blue: 178/255)
        }
        return Color.brandDefault
    }

    // MARK: - 筛选值管理（绑定到 ViewModel）
    private func selectedValue(for group: String) -> String {
        switch group {
        case "提供服务": return viewModel.selectedServiceCode
        case "价格区间": return viewModel.selectedPrice
        default: return "全部"
        }
    }

    private func setSelectedValue(_ value: String, for group: String) {
        switch group {
        case "提供服务": viewModel.selectedServiceCode = value
        case "价格区间": viewModel.selectedPrice = value
        default: break
        }
    }
}

#Preview {
    NavigationStack { MasterListView() }
        .preferredColorScheme(.dark)
}
