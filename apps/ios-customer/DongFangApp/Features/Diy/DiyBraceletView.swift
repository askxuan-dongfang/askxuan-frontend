import SwiftUI

struct DiyBraceletView: View {
    enum InitialSection { case workbench, plaza }

    @StateObject private var viewModel = DiyViewModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var catalog = CustomerCatalog()
    @State private var search: String
    @State private var filters: DiyGalleryCriteria
    @State private var showingFilters = false
    @FocusState private var searching: Bool
    private let initialSection: InitialSection

    init(initialSection: InitialSection = .workbench, keyword: String = "", fiveElement: String = "", meaning: String = "") {
        self.initialSection = initialSection
        _search = State(initialValue: keyword)
        let element = DiyDesignTags.elements.first { $0.code == fiveElement }?.code ?? ""
        let purpose = DiyDesignTags.meaningsOptions.first { $0.code == meaning }?.code ?? ""
        _filters = State(initialValue: DiyGalleryCriteria(fiveElement: element, meaning: purpose))
    }

    private var criteria: DiyGalleryCriteria {
        var current = filters
        current.keyword = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return current
    }

    var body: some View {
        VStack(spacing: 0) {
            DFTopNavBar(initialSection == .plaza ? "设计广场" : "东方珠作", showsBackButton: true) { EmptyView() } trailing: {
                NavigationLink { DiyMyDesignsView().requireAuth(title: L10n.text("登录后查看我的设计"), subtitle: L10n.text("登录后同步和管理你的手串设计")) } label: {
                    Image(systemName: "square.stack").frame(width: 44, height: 44)
                }
                .accessibilityLabel(L10n.text("我的设计"))
            }
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        if initialSection == .workbench {
                            workbench
                            HStack(spacing: 12) {
                                NavigationLink { DiyMyDesignsView().requireAuth(title: L10n.text("登录后查看我的设计"), subtitle: L10n.text("登录后同步和管理你的手串设计")) } label: {
                                    quickItem(title: L10n.text("我的设计"), subtitle: L10n.text("保存每一次灵感"), icon: "square.stack")
                                }
                                Button {
                                    AppMotion.perform(AppMotion.reveal) { proxy.scrollTo("inspiration", anchor: .top) }
                                } label: {
                                    quickItem(title: L10n.text("灵感广场"), subtitle: L10n.text("发现心仪的搭配"), icon: "sparkles")
                                }
                            }
                            .buttonStyle(DiyPressButtonStyle())
                        }
                        inspirationSection.id("inspiration")
                        if let error = viewModel.errorMessage {
                            VStack(spacing: 10) {
                                Text(L10n.lookup(viewModel.designs.isEmpty ? "加载失败" : "更多作品暂未加载"))
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.textPrimary)
                                Label(L10n.lookup(error), systemImage: "wifi.exclamationmark")
                                    .font(.caption).foregroundStyle(Color.textSecondary)
                                Button(L10n.text("重新加载")) {
                                    Task { await viewModel.loadDesigns(append: !viewModel.designs.isEmpty, matching: criteria) }
                                }.font(.subheadline).frame(minHeight: 44).disabled(viewModel.isLoading)
                                    .accessibilityIdentifier("diy-gallery-retry")
                            }
                            .padding(16).frame(maxWidth: .infinity).diySurface()
                        }
                        if viewModel.hasMoreDesigns && viewModel.errorMessage == nil {
                            Button { Task { await viewModel.loadDesigns(append: true, matching: criteria) } } label: {
                                HStack(spacing: 8) {
                                    if viewModel.isLoading { ProgressView().tint(Color.accentDefault) }
                                    Text(L10n.lookup(viewModel.isLoading ? L10n.text("加载中…") : L10n.text("发现更多作品")))
                                }.frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .buttonStyle(DiyPressButtonStyle()).disabled(viewModel.isLoading).diySurface()
                            .accessibilityIdentifier("diy-gallery-next")
                        }
                    }
                    .padding(16).padding(.bottom, AppSpacing.navBottom)
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable { await viewModel.loadDesigns(matching: criteria) }
            }
        }
        .foregroundStyle(Color.accentLight)
        .background(Color.bgPrimary)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: criteria) { await viewModel.updateGallery(criteria) }
        .customerCatalog($catalog, keys: viewModel.designs.map { .init(.design, $0.id) })
        .sheet(isPresented: $showingFilters) {
            DiyGalleryFilters(initial: filters) { filters = $0 }
        }
        .boardVisit(.diy)
    }

    private var workbench: some View {
        DiyStudioIntro(identifier: "diy-home-intro")
    }

    private func quickItem(title: String, subtitle: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon).font(.title3).foregroundStyle(Color.accentLight)
                Spacer()
                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(Color.textSecondary)
            }
            Text(L10n.lookup(title)).font(.subheadline.weight(.semibold)).foregroundStyle(Color.textPrimary)
            Text(L10n.lookup(subtitle)).font(.caption).foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16).diySurface()
    }

    private var inspirationSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.text("在这里，遇见灵感")).font(AppTypography.title(22)).foregroundStyle(Color.textPrimary)
                Spacer()
                if !viewModel.designs.isEmpty {
                    Text(L10n.text("\(viewModel.designTotal) 件作品")).font(.caption).foregroundStyle(Color.textSecondary)
                        .monospacedDigit().contentTransition(reduceMotion ? .identity : .numericText())
                }
            }
            gallerySearch
            if viewModel.isLoading && viewModel.designs.isEmpty {
                ProgressView(L10n.text("正在寻找灵感")).tint(Color.accentDefault)
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else if viewModel.designs.isEmpty && viewModel.errorMessage == nil {
                if criteria.filtered {
                    VStack(spacing: 8) {
                        DFEmptyState(icon: "magnifyingglass", title: L10n.text("暂无匹配作品"), subtitle: "")
                        Button(L10n.text("清除筛选")) {
                            search = ""
                            filters = DiyGalleryCriteria()
                            searching = false
                        }.frame(minHeight: 44).accessibilityIdentifier("diy-gallery-reset")
                    }.frame(maxWidth: .infinity)
                } else {
                    DFEmptyState(icon: "sparkles", title: L10n.text("暂无公开作品"), subtitle: "")
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 265 : 147), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(viewModel.designs) { design in
                        NavigationLink { DiyDetailView(designId: design.id) } label: { designCard(design) }.buttonStyle(DiyPressButtonStyle()).accessibilityIdentifier("diy-gallery-design-\(design.id)")
                    }
                }
            }
        }
    }

    private var gallerySearch: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.textSecondary)
                    TextField(L10n.text("搜索作品名称、作者"), text: $search)
                        .focused($searching).submitLabel(.search).onSubmit { searching = false }
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .foregroundStyle(Color.textPrimary).accessibilityIdentifier("diy-gallery-search")
                    if !search.isEmpty {
                        Button { search = "" } label: {
                            Image(systemName: "xmark.circle.fill").frame(width: 36, height: 44)
                        }.accessibilityLabel(L10n.text("清空搜索"))
                    }
                }
                .padding(.leading, 12).frame(minHeight: 46)
                .background(Color.bgTertiary, in: RoundedRectangle(cornerRadius: AppRadius.md))
                Button {
                    searching = false
                    showingFilters = true
                } label: {
                    Label(L10n.text("筛选"), systemImage: filters.filtered ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .font(.subheadline.weight(.semibold)).fixedSize().frame(minHeight: 44)
                }.buttonStyle(DiyPressButtonStyle()).accessibilityIdentifier("diy-gallery-filter")
            }
            if filters.filtered {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let element = DiyDesignTags.elements.first(where: { $0.code == filters.fiveElement }) {
                            activeFilter(element.label) { filters.fiveElement = "" }
                        }
                        if let meaning = DiyDesignTags.meaningsOptions.first(where: { $0.code == filters.meaning }) {
                            activeFilter(meaning.label) { filters.meaning = "" }
                        }
                        Button(L10n.text("重置")) { filters = DiyGalleryCriteria() }
                            .font(.subheadline).frame(minHeight: 44)
                    }
                }.transition(.opacity)
            }
        }.animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: filters)
    }

    private func activeFilter(_ label: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            HStack(spacing: 6) {
                Text(L10n.lookup(label))
                Image(systemName: "xmark").font(.caption2)
            }.font(.subheadline).padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color.accentDefault.opacity(0.12), in: Capsule())
                .frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(DiyPressButtonStyle()).accessibilityLabel(L10n.text("清除筛选") + " " + L10n.lookup(label))
    }

    private func designCard(_ design: DiyDesign) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DiyMiniBracelet(slots: slots(for: design), fallbackCount: 0)
                .frame(height: 152)
                .background(RadialGradient(colors: [Color.bgElevated, Color.bgTertiary], center: .center, startRadius: 0, endRadius: 130))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(catalog.text(.init(.design, design.id), design.name))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.textPrimary).lineLimit(2)
                if !design.tagLabels.isEmpty {
                    Text(design.tagLabels.map { L10n.lookup($0) }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(Color.accentLight).lineLimit(2)
                }
                let author = design.authorName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                Text(author.isEmpty ? L10n.text("创作者") : author)
                    .font(.caption).foregroundStyle(Color.textSecondary).lineLimit(1)
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                layout {
                    Text(AppDateFormatter.moneyText(design.totalPrice)).appNumericFont(14, weight: .semibold)
                        .foregroundStyle(Color.accentLight)
                    if let count = design.useCount {
                        if !typeSize.isAccessibilitySize { Spacer(minLength: 2) }
                        Text("\(count)" + L10n.text(" 次使用")).font(.caption).monospacedDigit().foregroundStyle(Color.textSecondary)
                    }
                }
            }.padding(12)
        }
        .diySurface()
    }

    private func slots(for design: DiyDesign?) -> [DiyBeadSlot] { DiyDesignPreview.slots(from: design?.designData) }
}

private struct DiyGalleryFilters: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var pending: DiyGalleryCriteria
    let apply: (DiyGalleryCriteria) -> Void

    init(initial: DiyGalleryCriteria, apply: @escaping (DiyGalleryCriteria) -> Void) {
        _pending = State(initialValue: initial)
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    group("五行", options: DiyDesignTags.elements, selection: $pending.fiveElement)
                    group("寓意", options: DiyDesignTags.meaningsOptions, selection: $pending.meaning)
                }.padding(18)
            }
            .background(Color.bgPrimary)
            .navigationTitle(L10n.text("筛选作品"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.text("取消")) { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 20) {
                    Button(L10n.text("重置")) { pending = DiyGalleryCriteria() }
                        .disabled(!pending.filtered).frame(minHeight: 44)
                    Button {
                        apply(pending)
                        dismiss()
                    } label: {
                        Text(L10n.text("查看作品")).font(.body.weight(.semibold)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(Color.brandDefault, in: Capsule())
                    }.buttonStyle(DiyPressButtonStyle()).accessibilityIdentifier("diy-gallery-apply")
                }.padding(.horizontal, 20).padding(.vertical, 12).liquidGlassBackground()
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func group(_ title: String, options: [(code: String, label: String)], selection: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.lookup(title)).font(.headline).foregroundStyle(Color.textPrimary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                ForEach([(code: "", label: "全部")] + options, id: \.code) { option in
                    let selected = option.code == selection.wrappedValue
                    Button { selection.wrappedValue = option.code } label: {
                        Text(L10n.lookup(option.label)).font(.subheadline.weight(selected ? .semibold : .regular))
                            .multilineTextAlignment(.center).padding(.horizontal, 6).padding(.vertical, 5)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(selected ? Color.white : Color.textPrimary)
                            .background(selected ? Color.brandDefault : Color.bgTertiary, in: RoundedRectangle(cornerRadius: AppRadius.md))
                    }.buttonStyle(DiyPressButtonStyle())
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("diy-gallery-" + title + "-" + option.code)
                }
            }
        }.animation(reduced ? nil : .easeOut(duration: 0.15), value: selection.wrappedValue)
    }
}

/// A fixed brand ornament keeps the discovery header independent of catalogue contents.
struct DiyStudioIntro: View {
    let identifier: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.text("一颗一念，串起心意"))
                    .font(AppTypography.title(22)).foregroundStyle(Color.textPrimary)
                NavigationLink { DiyDesignView() } label: {
                    Label(L10n.text("开始我的设计"), systemImage: "plus")
                        .accessibilityIdentifier("diy-start")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.white)
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(Color.brandDefault, in: RoundedRectangle(cornerRadius: AppRadius.md))
                }.buttonStyle(DiyPressButtonStyle())
            }.frame(maxWidth: .infinity, alignment: .leading)
            DiyIdentityOrnament().frame(width: 112, height: 112)
        }.padding(16).appCardSurface(cornerRadius: AppRadius.lg)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(identifier)
    }
}

struct DiyIdentityOrnament: View {
    var body: some View {
        GeometryReader { geometry in
            let edge = min(geometry.size.width, geometry.size.height)
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let radius = edge * 0.405
            ZStack {
                Circle().stroke(Color.accentDefault.opacity(0.32), lineWidth: 1)
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)
                ForEach(0..<15, id: \.self) { index in
                    let angle = -Double.pi / 2 + Double(index) * Double.pi * 2 / 15 - Double.pi / 15
                    let size = edge * (index == 6 ? 0.11 : 0.16)
                    let colors = index == 6 ? ["F5F1D7", "C6AD6B", "8A713C"] :
                        (index + 1).isMultiple(of: 3) ? ["FFFBDD", "E8DCB0", "CBBB83", "A1925E"] :
                        ["B4C5A3", "799771", "446A51", "2C4E3C"]
                    Circle()
                        .fill(RadialGradient(colors: colors.map { Color(hex: $0) }, center: .init(x: 0.3, y: 0.25), startRadius: 0, endRadius: size * 0.8))
                        .frame(width: size, height: size)
                        .shadow(color: .black.opacity(0.15), radius: 1.5, x: 1, y: 2)
                        .position(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                }
                VStack(spacing: 5) {
                    Text(L10n.text("一珠")).font(AppTypography.title(18)).tracking(3)
                    Text(L10n.text("一心意")).font(AppTypography.title(9)).tracking(2)
                }.foregroundStyle(Color.accentDefault).position(center)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("一珠，一心意"))
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("diy-identity-ornament")
    }
}

struct DiyMiniBracelet: View {
    let slots: [DiyBeadSlot]
    let fallbackCount: Int

    private let fallbackColors = ["8F3B3B", "D8C797", "486D57", "315A82", "E6DED0"]

    var body: some View {
        GeometryReader { proxy in
            let shown = Array(slots.prefix(60))
            let layout = DiyPhysicalLayout(slots: shown)
            let projection = DiyCharmProjection(slots: shown, layout: layout)
            let scale = min(proxy.size.width, proxy.size.height) * 0.46 / CGFloat(projection.reach)
            let radius = CGFloat(layout.radius) * scale
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)

            ZStack {
                Ellipse().stroke(Color(hex: "D8C797").opacity(0.7), lineWidth: 1.5)
                    .frame(width: radius * 2, height: radius * 1.72).position(center)
                if shown.isEmpty {
                    ForEach(0..<fallbackCount, id: \.self) { index in
                        let angle = -Double.pi / 2 + Double(index) / Double(fallbackCount) * 2 * .pi
                        Circle().fill(Color(hex: fallbackColors[index % fallbackColors.count]))
                            .frame(width: 20, height: 20)
                            .position(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius * 0.86)
                    }
                } else {
                    ForEach(shown.indices, id: \.self) { index in
                        let angle = layout.angles[index]
                        previewBead(shown[index], part: projection.parts[index], angle: angle, scale: scale)
                            .position(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius * 0.86)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func previewBead(_ slot: DiyBeadSlot, part: DiyCharmProjection.Part, angle: Double, scale: CGFloat) -> some View {
        let size = CGFloat(part.diameter) * scale
        let offset = CGFloat(part.offset) * scale
        return ZStack {
            if offset > 0 {
                let link = max(size * 0.06, offset - size * 0.39)
                let color = Color(hex: "AD7933")
                Ellipse().stroke(color, lineWidth: max(0.7, size * 0.032))
                    .frame(width: size * 0.08, height: size * 0.09)
                Ellipse().stroke(color, lineWidth: max(0.7, size * 0.032))
                    .frame(width: size * 0.10, height: link).offset(y: link * 0.5)
            }
            DiyMaterialBead(name: slot.materialName, category: slot.subtype, size: size, isSelected: false,
                            shape: slot.shape ?? "round", colorHex: slot.colorHex, textureKey: slot.textureKey,
                            finish: slot.finish, translucency: slot.translucency ?? 0, renderAssets: slot.renderAssets,
                            materialId: slot.materialId, materialType: slot.materialType, imageURL: slot.image)
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.24), radius: 2, y: 1.5)
                .offset(y: offset)
        }.rotationEffect(.radians(offset == 0 ? 0 : angle - .pi / 2 + part.turn))
    }
}

#Preview {
    NavigationStack { DiyBraceletView() }
        .preferredColorScheme(.dark)
}


// Shared DIY surfaces keep the native app's warm palette and respect Reduce Motion.
struct DiyPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.55)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : AppMotion.press, value: configuration.isPressed)
    }
}

extension View {
    func diySurface(highlighted: Bool = false) -> some View {
        appCardSurface()
            .overlay {
                if highlighted {
                    RoundedRectangle(cornerRadius: AppRadius.md, style: .continuous)
                        .strokeBorder(Color.accentDefault.opacity(0.65), lineWidth: 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

struct DiyPreviewModePicker: View {
    @Binding var show3D: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            mode("2D 搭配", icon: "circle.dotted", is3D: false)
            mode("3D 环视", icon: "cube.transparent", is3D: true)
        }
        .padding(4)
        .background(Color.bgPrimary.opacity(0.6), in: Capsule())
    }

    private func mode(_ title: String, icon: String, is3D: Bool) -> some View {
        Button {
            AppMotion.perform { show3D = is3D }
        } label: {
            Label(L10n.lookup(title), systemImage: icon)
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(show3D == is3D ? Color.accentLight : Color.textSecondary)
                .background(show3D == is3D ? Color.bgElevated : Color.clear, in: Capsule())
        }
        .buttonStyle(DiyPressButtonStyle())
        .accessibilityAddTraits(show3D == is3D ? .isSelected : [])
        .accessibilityIdentifier(is3D ? "diy-mode-3d" : "diy-mode-2d")
    }
}

enum DiyDesignPreview {
    static func slots(from raw: String?) -> [DiyBeadSlot] {
        guard let raw, let document = DiyDesignDocument.restored(from: raw) else { return [] }
        return document.beads.sorted { $0.position < $1.position }
    }
}

struct CourtyardSampleView: View {
    var sampleID: Int64? = nil
    @StateObject private var editor = DiyViewModel()
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @State private var selected: Int64?
    @State private var wrist = 160
    @State private var allowance = 8.0
    @State private var resize = false
    @State private var confirming = false
    @State private var editing = false
    @State private var samples = [CourtyardBracelet]()
    @State private var loaded = false

    private var original: CourtyardBracelet? { samples.first { $0.id == selected } }
    private var preview: CourtyardBracelet? {
        guard resize else { return original }
        let count = CourtyardBracelet.count(wrist: wrist, allowance: allowance)
        return CourtyardBracelet.available(in: editor.materials, count: count).first { $0.id == selected }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !loaded || editor.isLoading {
                    ProgressView(L10n.text("正在加载材质…")).frame(maxWidth: .infinity, minHeight: 240)
                } else if samples.isEmpty {
                    ContentUnavailableView {
                        Label(L10n.text("样款材料暂不可用"), systemImage: "circle.dotted")
                    } description: {
                        if let error = editor.errorMessage { Text(error) }
                    } actions: {
                        Button(L10n.text("重试")) { Task { await load() } }
                    }
                } else {
                    if let sample = preview {
                        previewStage(sample)
                    } else if original != nil {
                        Text(L10n.text("当前尺寸的材料库存不足，请调整手围或更换样款。")).foregroundStyle(Color.stateWarning)
                    } else {
                        Text(L10n.text("该样款暂不可用，请选择其他款式。")).foregroundStyle(Color.stateWarning)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(samples) { sample in
                                Button(L10n.lookup(sample.main.name)) { AppMotion.perform { selected = sample.id } }
                                    .buttonStyle(.bordered)
                                    .tint(sample.id == selected ? Color.accentDefault : Color.secondary)
                                    .frame(minHeight: 44)
                                    .accessibilityAddTraits(selected == sample.id ? .isSelected : [])
                            }
                        }
                    }
                    Toggle(L10n.text("按手围试戴"), isOn: $resize)
                    if resize {
                        Stepper(L10n.text("手围") + " · \(wrist) mm", value: $wrist, in: 140...200, step: 5)
                        Picker(L10n.text("佩戴松量"), selection: $allowance) {
                            ForEach([0.0, 5, 8, 12], id: \.self) { Text("+\(Int($0)) mm").tag($0) }
                        }.pickerStyle(.segmented)
                        Text(L10n.text("天然材质、配件和穿绳方式会影响实物尺寸。")).font(.footnote).foregroundStyle(.secondary)
                    }
                    DFPrimaryButton(title: L10n.text("用这款开始设计"), isEnabled: preview != nil) {
                        if !editor.beadSlots.isEmpty || editor.selectedCord != nil { confirming = true }
                        else { openSample() }
                    }
                    DisclosureGroup(L10n.text("查看定制方式")) {
                        Text(L10n.text("确认样式后，可查看可选加持项目与办理安排。")).padding(.vertical, 8)
                        Text(L10n.text("分享作品，符合规则的同款成交可获返利。"))
                    }
                }
                if !editor.beadSlots.isEmpty {
                    NavigationLink(L10n.text("继续上次修改") + " · \(editor.beadSlots.count) 颗") { DiyDesignView(viewModel: editor) }
                }
                NavigationLink(L10n.text("自由设计")) { DiyDesignView() }
                NavigationLink(L10n.text("设计广场")) { DiyBraceletView(initialSection: .plaza) }
                NavigationLink(L10n.text("创作收益")) {
                    CreatorWalletView().requireAuth(title: L10n.text("登录后查看创作收益"))
                }
            }.padding(18).frame(maxWidth: 680)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("手串样款")).toolbar(.visible, for: .navigationBar)
        .boardVisit(.diy)
        .task { if !loaded { await load() } }
        .refreshable { await load() }
        .confirmationDialog(L10n.text("用样款替换当前本机草稿？"), isPresented: $confirming, titleVisibility: .visible) {
            Button(L10n.text("替换并开始设计"), role: .destructive) { openSample() }
            Button(L10n.text("取消"), role: .cancel) {}
        }
        .navigationDestination(isPresented: $editing) { DiyDesignView(viewModel: editor) }
    }

    private func previewStage(_ sample: CourtyardBracelet) -> some View {
        let layout = DiyPhysicalLayout(slots: sample.beads, wrist: Double(wrist), allowance: allowance)
        return VStack(alignment: .leading, spacing: 10) {
            DiyNativeStage3D(slots: sample.beads, wrist: Double(wrist), allowance: allowance,
                             darkSurface: scheme == .dark, cordColor: sample.cord.colorHex)
                .frame(height: 268).clipShape(.rect(cornerRadius: 18))
                .accessibilityLabel(L10n.lookup(sample.main.name) + " · \(sample.beads.count) 颗")
            HStack {
                Text(L10n.lookup(sample.main.name)).font(.headline)
                Spacer()
                Text(String(format: "¥%.2f", sample.price)).monospacedDigit()
                    .appNumericTransition(value: sample.price)
            }
            Text(L10n.text("\(sample.beads.count) 颗") + " · " + L10n.lookup(String(format: "内围预估 %.1f cm", layout.innerMm / 10)))
                .font(.subheadline).foregroundStyle(.secondary)
        }.animation(reduced ? nil : AppMotion.selection, value: sample.id)
    }

    private func load() async {
        await editor.loadMaterials()
        guard !Task.isCancelled else { return }
        samples = CourtyardBracelet.available(in: editor.materials)
        if selected == nil { selected = sampleID ?? samples.first?.id }
        loaded = true
    }

    private func openSample() {
        guard let preview else { return }
        editor.applyProposal(beads: preview.beads, cord: preview.cord, wrist: wrist, name: preview.main.name, allowance: allowance)
        editing = true
    }
}
