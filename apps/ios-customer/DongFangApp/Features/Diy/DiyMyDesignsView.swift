//
//  DiyMyDesignsView.swift
//  DongFangApp
//
//  我的设计列表：我保存过的全部设计（草稿/审核中/已公开）以及已下单的设计，
//  每条含完整设计数据与发布状态，点击直接进入编辑器。
//

import SwiftUI

struct DiyMyDesignsView: View {
    @State private var designs: [MyDesignItem] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedFilter = "all"
    @StateObject private var editorModel = DiyViewModel()
    @State private var showEditor = false
    @State private var page = 1
    @State private var more = false
    @State private var publicationDesign: MyDesignItem?
    @State private var publishesSelection = false
    @State private var busyDesignId: Int64?

    var body: some View {
        VStack(spacing: 0) {
            DFTopNavBar("我的设计", showsBackButton: true) { EmptyView() } trailing: {
                NavigationLink { DiyDesignView() } label: {
                    Image(systemName: "plus").frame(width: 44, height: 44)
                }.accessibilityLabel(L10n.text("开始新设计"))
            }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    DiyStudioIntro(identifier: "diy-my-designs-intro")
                    if !designs.isEmpty {
                        Picker(L10n.text("作品筛选"), selection: $selectedFilter) {
                            Text(L10n.text("全部")).tag("all")
                            Text(L10n.text("已发布")).tag("public")
                            Text(L10n.text("已下单")).tag("ordered")
                        }.pickerStyle(.segmented)
                    }
                    if isLoading && designs.isEmpty {
                        ProgressView(L10n.text("正在加载作品")).tint(Color.accentDefault)
                            .frame(maxWidth: .infinity, minHeight: 180)
                    } else if filteredDesigns.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: errorMessage == nil ? "square.stack" : "wifi.exclamationmark")
                                .font(.largeTitle).foregroundStyle(Color.accentDefault)
                            Text(L10n.lookup(errorMessage == nil ? (designs.isEmpty ? L10n.text("第一件作品，等你开始") : L10n.text("暂无符合筛选的作品")) : L10n.text("作品加载失败")))
                                .font(.headline).foregroundStyle(Color.textPrimary)
                            Text(L10n.lookup(errorMessage ?? L10n.text("保存搭配后，就能在这里继续编辑和分享。")))
                                .font(.subheadline).foregroundStyle(Color.textSecondary).multilineTextAlignment(.center)
                            if errorMessage != nil {
                                Button(L10n.text("重新加载")) { Task { await load() } }.frame(minHeight: 44)
                            }
                        }.frame(maxWidth: .infinity, minHeight: 220).padding(16)
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(filteredDesigns) { design in
                                VStack(spacing: 0) {
                                    Button { openEditor(design) } label: { designRow(design) }.buttonStyle(.plain)
                                        .accessibilityIdentifier("diy-my-design-\(design.id)")
                                    HStack {
                                        Button(L10n.text("继续编辑")) { openEditor(design) }
                                            .accessibilityIdentifier("diy-edit-design-\(design.id)")
                                        NavigationLink {
                                            DiyDetailView(designId: design.id, mine: true)
                                        } label: {
                                            Image(systemName: "eye").frame(width: 44, height: 44)
                                        }.accessibilityLabel(L10n.text("作品详情"))
                                        Spacer()
                                        if design.status == "public" {
                                            Button(L10n.text("下架")) { confirmPublication(design, published: false) }
                                                .accessibilityIdentifier("diy-unpublish-design-\(design.id)")
                                        }
                                        if design.status == "public", design.draftChanged != true {
                                            Button(L10n.text("编辑标签")) { confirmPublication(design, published: true) }
                                                .accessibilityIdentifier("diy-tags-\(design.id)")
                                        } else {
                                            Button(L10n.lookup(design.status == "public" ? "发布新定稿" : "发布到广场")) {
                                                confirmPublication(design, published: true)
                                            }.disabled(!design.canPublish)
                                                .accessibilityIdentifier("diy-publish-design-\(design.id)")
                                        }
                                    }.font(.subheadline).foregroundStyle(Color.accentDefault)
                                        .frame(minHeight: 44).padding(.horizontal, 16)
                                    if design.status != "public" || design.draftChanged == true {
                                        Text(L10n.lookup(design.publicationMessage))
                                            .font(AppTypography.caption).foregroundStyle(Color.textSecondary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.horizontal, 16).padding(.bottom, 12)
                                            .accessibilityIdentifier("diy-publication-reason-\(design.id)")
                                        if !design.canPublish {
                                            publicationNextStep(design)
                                                .font(AppTypography.caption).foregroundStyle(Color.accentDefault)
                                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                                .padding(.horizontal, 16).padding(.bottom, 8)
                                        }
                                    }
                                }.appCardSurface()
                                    .disabled(busyDesignId != nil)
                            }
                        }
                        if let errorMessage {
                            Text(L10n.lookup(errorMessage)).font(.caption).foregroundStyle(Color.textSecondary)
                            Button(L10n.text("重新加载")) { Task { await load() } }.frame(minHeight: 44)
                        }
                    }
                    if more {
                        Button(L10n.text("浏览更多作品")) { Task { await load(append: true) } }
                            .frame(maxWidth: .infinity, minHeight: 44).disabled(isLoading)
                    }
                }
                .padding(16).padding(.bottom, AppSpacing.navBottom)
            }
            .refreshable { await load() }
        }
        .background(Color.bgPrimary)
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .boardVisit(.diy)
        .sheet(isPresented: $showEditor, onDismiss: { Task { await load() } }) { NavigationStack { DiyDesignView(viewModel: editorModel) } }
        .sheet(item: $publicationDesign, onDismiss: { Task { await load() } }) { item in
            DiyPublicationSheet(item: item, publish: publishesSelection)
        }
        .alert(L10n.text("提示"), isPresented: Binding(get: { errorMessage != nil && !designs.isEmpty }, set: { if !$0 { errorMessage = nil } })) {
            Button(L10n.text("好的"), role: .cancel) {}
        } message: { Text(L10n.lookup(errorMessage ?? "")) }

    }

    private func openEditor(_ design: MyDesignItem) {
        guard busyDesignId == nil else { return }
        busyDesignId = design.id
        Task {
            await editorModel.loadDesign(id: design.id, checkAvailability: false)
            busyDesignId = nil
            if editorModel.currentDesign?.id == design.id && editorModel.isDesignOwner { showEditor = true }
            else { errorMessage = editorModel.errorMessage ?? L10n.text("暂时无法打开作品") }
        }
    }
    private func confirmPublication(_ design: MyDesignItem, published: Bool) {
        publishesSelection = published
        publicationDesign = design
    }

    @ViewBuilder
    private func publicationNextStep(_ design: MyDesignItem) -> some View {
        switch design.publicationEligibility?.reason {
        case "order_required", "design_changed", "snapshot_unavailable":
            Button(L10n.text("去定制")) { openEditor(design) }
        case "payment_required", "confirmation_required", "order_inactive":
            NavigationLink { OrderListView(initialStatus: "diy") } label: { Text(L10n.text("查看订单进度")) }
        default:
            Button(L10n.text("重新加载")) { Task { await load() } }
        }
    }

    private var filteredDesigns: [MyDesignItem] {
        designs.filter { selectedFilter == "all" || (selectedFilter == "ordered" ? $0.hasOrder : $0.status == "public") }
    }

    private func load(append: Bool = false) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        do {
            let next = append ? page + 1 : 1
            let resp: PageResponse<MyDesignItem> = try await APIClient.shared.request(.diyMyDesigns(page: next, size: 50))
            var seen = Set(append ? designs.map(\.id) : [])
            designs = (append ? designs : []) + resp.list.filter { seen.insert($0.id).inserted }
            page = next
            more = !resp.list.isEmpty && next * resp.size < resp.total
        } catch {
            if (error as? APIError)?.isCancellation == true || error is CancellationError { return }
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - 行视图
    private func designRow(_ design: MyDesignItem) -> some View {
        HStack(spacing: 14) {
            DiyMiniBracelet(slots: DiyDesignPreview.slots(from: design.designData), fallbackCount: 0)
                .frame(width: 78, height: 84)
                .background(Color.bgTertiary.opacity(0.6), in: RoundedRectangle(cornerRadius: AppRadius.md))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.lookup(design.name))
                    .font(AppTypography.body.weight(.semibold))
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)

                VStack(alignment: .leading, spacing: 6) {
                    statusBadge(design.status)
                    if design.draftChanged == true {
                        Text(L10n.text("草稿已修改")).font(AppTypography.micro).foregroundStyle(Color.textSecondary)
                    }
                    if design.hasOrder {
                        orderBadge(design.orderStatus)
                    }
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                Text("¥\(design.totalPrice, specifier: "%.2f")")
                    .font(AppTypography.body.weight(.semibold))
                    .foregroundStyle(Color.accentLight)
                if let time = design.updateTime, !time.isEmpty {
                    Text(L10n.lookup(String(time.prefix(10))))
                        .font(AppTypography.micro)
                        .foregroundStyle(Color.textTertiary)
                }
            }
        }
        .padding(AppSpacing.md)
        .diySurface()
    }

    private func statusBadge(_ status: String) -> some View {
        let (text, color) = designStatusInfo(status)
        return Text(L10n.lookup(text))
            .font(AppTypography.micro.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(Capsule().stroke(color.opacity(0.5), lineWidth: 1))
    }

    private func orderBadge(_ status: String?) -> some View {
        Text(L10n.text("已下单 · \(orderStatusLabel(status))"))
            .font(AppTypography.micro.weight(.medium))
            .foregroundStyle(Color.stateSuccess)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(Capsule().stroke(Color.stateSuccess.opacity(0.5), lineWidth: 1))
    }

    private func designStatusInfo(_ status: String) -> (String, Color) {
        switch status {
        case "private":        return ("未发布", Color.textTertiary)
        case "public":         return ("已发布", Color.stateSuccess)
        case "pending_review": return ("审核中", Color.stateWarning)
        case "approved":       return ("已通过", Color.stateSuccess)
        case "rejected":       return ("已驳回", Color.stateError)
        default:               return (status, Color.textTertiary)
        }
    }

    private func orderStatusLabel(_ status: String?) -> String {
        switch status {
        case "pending_review":        return "待审核"
        case "in_making":             return "制作中"
        case "awaiting_blessing":     return "待加持"
        case "blessing_in_progress":  return "加持中"
        case "blessing_completed":    return "加持完成"
        case "awaiting_shipment":     return "待发货"
        case "shipped":               return "已发货"
        case "completed":             return "已完成"
        case "cancelled":             return "已取消"
        case "in_return":             return "退换中"
        default:                      return status ?? "已下单"
        }
    }
}

/// Load the author's revision before showing the confirmation. Keep that revision until the user refreshes.
private struct DiyPublicationSheet: View {
    let item: MyDesignItem
    let publish: Bool
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = DiyViewModel()
    @State private var tags = DiyDesignTags()
    @State private var loadedTags = false

    private var ready: Bool {
        model.isDesignOwner && model.currentDesign?.id == item.id && model.errorMessage == nil
            && (!publish || model.currentDesign?.publicationEligibility?.canPublish == true)
    }

    private var title: String {
        if !publish { return L10n.text("下架作品") }
        if item.status != "public" { return L10n.text("发布到广场") }
        return item.draftChanged == true ? L10n.text("发布新定稿") : L10n.text("编辑发布标签")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if model.isLoading {
                        ProgressView(L10n.text("正在核验发布资格…"))
                    } else if let failure = model.errorMessage {
                        Label(L10n.lookup(failure), systemImage: "exclamationmark.circle").foregroundStyle(.red)
                    } else if let design = model.currentDesign {
                        Text(design.name).font(.headline)
                        if !publish {
                            Text(L10n.text("下架后，其他人将无法查看或复制作品，已有副本与订单不受影响。"))
                        } else if let result = design.publicationEligibility {
                            Text(result.localizedMessage)
                        } else {
                            Text(L10n.text("发布资格暂不可用，请刷新后重试"))
                        }
                    }
                    if !ready && !model.isLoading {
                        Button(L10n.text("刷新资格")) { Task { await refresh() } }
                    }
                }
                if publish && loadedTags {
                    options(L10n.text("五行"), choices: DiyDesignTags.elements, selected: $tags.fiveElements)
                    options(L10n.text("寓意"), choices: DiyDesignTags.meaningsOptions, selected: $tags.meanings)
                }
            }
            .disabled(model.isSubmitting)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("取消")) { dismiss() }.disabled(model.isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.lookup(!publish ? "确认下架" : item.status == "public" ? "确认更新" : "确认发布"),
                           role: publish ? nil : .destructive) {
                        Task {
                            await model.setPublication(publish, tags: tags)
                            if model.errorMessage == nil { dismiss() }
                        }
                    }.disabled(!ready || model.isLoading || model.isSubmitting)
                }
            }
            .task { await refresh() }
            .interactiveDismissDisabled(model.isSubmitting)
        }
    }

    private func refresh() async {
        await model.loadDesign(id: item.id, checkAvailability: false, persistRestoredDraft: false)
        if let design = model.currentDesign, !loadedTags {
            tags = design.tags
            loadedTags = true
        }
    }

    private func options(_ name: String, choices: [(code: String, label: String)], selected: Binding<[String]>) -> some View {
        Section(name + L10n.text(" · 选填，可多选")) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 108))], spacing: 8) {
                ForEach(choices, id: \.code) { choice in
                    let active = selected.wrappedValue.contains(choice.code)
                    Button {
                        AppMotion.perform {
                            if active { selected.wrappedValue.removeAll { $0 == choice.code } }
                            else { selected.wrappedValue.append(choice.code) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: active ? "checkmark.circle.fill" : "circle")
                                .contentTransition(.symbolEffect(.replace))
                            Text(L10n.lookup(choice.label))
                        }.font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(active ? Color.accentDefault : Color.textSecondary)
                            .background(active ? Color.accentDefault.opacity(0.1) : Color.clear, in: Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
    }
}

struct DiyOwnedEditor: View {
    let designID: Int64
    @StateObject private var model = DiyViewModel()

    var body: some View {
        Group {
            if model.isDesignOwner, model.currentDesign?.id == designID {
                DiyDesignView(viewModel: model)
            } else if model.isLoading {
                ProgressView(L10n.text("正在展开作品"))
            } else {
                ContentUnavailableView {
                    Label(L10n.text("暂时无法打开作品"), systemImage: "lock")
                } actions: {
                    Button(L10n.text("重新加载")) { Task { await load() } }
                }
            }
        }.task(id: designID) { await load() }
    }

    private func load() async {
        await model.loadDesign(id: designID, checkAvailability: false, persistRestoredDraft: false)
    }
}
