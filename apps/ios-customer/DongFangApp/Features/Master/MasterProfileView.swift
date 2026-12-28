//
//  MasterProfileView.swift
//  DongFangApp
//
//  法师主页：背景区 + 头像 + 简介 + 4 Tab + 底部双按钮。
//

import SwiftUI

struct MasterProfileView: View {
    @State private var catalog = CustomerCatalog()
    let masterId: String
    var initialServiceCode: String? = nil
    var initialAction: String? = nil
    @State private var openedAction = false

    @StateObject private var viewModel = MasterProfileViewModel()
    @EnvironmentObject private var authStore: AuthStore
    @Environment(\.dismiss) private var dismiss
    @State private var showBooking = false
    @State private var selectedServiceCode: String?
    @State private var directBookingDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var isSubmittingDirectBooking = false
    @State private var directBookingMessage = ""
    @State private var showDirectBookingMessage = false
    @State private var showDirectPaySheet = false
    @State private var showLoginPrompt = false
    @State private var paidConversation: ChatConversation?
    @State private var isResolvingConversation = false
    @State private var isPurchasingConsultation = false
    @State private var consultationQuote: ConsultationQuote?
    @State private var consultationQuestion = ""
    @State private var showConsultCheckout = false
    @State private var consultMessage = ""
    @State private var showConsultMessage = false

    private let tabs = ["资料", "预约", "内容动态", "咨询"]
    @State private var liveRooms = [LiveRoom]()
    @State private var liveError: String?
    @State private var loadingLive = false
    @State private var eligibility: BookingEligibility?
    @State private var eligibilityError: String?
    @Environment(\.scenePhase) private var phase
    private var eligible: Bool { eligibility?.eligible == true }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    heroSection
                    if let issue = viewModel.errorMessage {
                        Text(issue).foregroundStyle(Color.stateError)
                        Button(L10n.text("重试")) { Task { await viewModel.load(id: masterId) } }
                    }
                    infoSection
                    if CustomerCatalog.english { CatalogNotice().padding(.horizontal) }
                    tabBar
                    tabContent
                    NativePublicReviews(master: true, code: masterId)
                    Spacer(minLength: 100)
                }
            }
            .ignoresSafeArea(edges: .top)

            bottomActionBar
        }
        .background(Color.bgPrimary)
        .secondaryPage()
        .toolbar(.hidden, for: .navigationBar)
        .boardVisit(.wish)
        .customerCatalog($catalog, keys: [.init(.master, masterId)])
        .task {
            if viewModel.master == nil {
                await viewModel.load(id: masterId)
                if let code = initialServiceCode, viewModel.master?.offeredServices.contains(where: { $0.serviceCode == code }) == true {
                    selectedServiceCode = code; viewModel.selectedTab = 1
                }
            }
            if !openedAction && viewModel.master != nil {
                openedAction = true
                if initialAction == "booking" { viewModel.selectedTab = 1 }
                if initialAction == "consult" {
                    if authStore.isLoggedIn { await openPaidConversation() }
                    else { showLoginPrompt = true }
                }
            }
        }
        .task(id: "\(authStore.sessionID)-\(phase)-\(paidConversation?.id ?? "")") {
            guard phase == .active, paidConversation == nil else { return }
            await refreshEligibility()
        }
        .sheet(isPresented: $showBooking) {
            if let master = viewModel.master {
                NavigationStack { BookingView(master: master) }
            }
        }
        .sheet(isPresented: $showLoginPrompt) {
            NavigationStack {
                LoginView()
                    .environmentObject(authStore)
            }
        }
        .sheet(item: $paidConversation) { conversation in
            NavigationStack {
                ChatDetailView(conversation: conversation, viewModel: ChatViewModel())
            }
        }
        .sheet(isPresented: $showConsultCheckout) {
            consultationCheckout
                .appSheetSurface()
        }
        .alert(L10n.text("咨询提示"), isPresented: $showConsultMessage) {
            Button(L10n.text("我知道了"), role: .cancel) {}
        } message: {
            Text(L10n.lookup(consultMessage))
        }
    }

    // MARK: - 背景 + 头像
    private var heroSection: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [Color.brandDark.opacity(0.6), Color.bgPrimary],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 240)

            HStack {
                DFBackButton()
                Spacer()
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.top, 56)

            VStack(spacing: 8) {
                RemoteAvatar(urlString: viewModel.master?.avatar, size: 80)
                    .padding(.top, 140)

                Text(catalog.text(.init(.master, masterId), viewModel.master?.dharmaName ?? L10n.text("法师")))
                    .font(AppTypography.title(20))
                    .foregroundStyle(Color.accentDefault)

                if let master = viewModel.master {
                    HStack(spacing: 6) {
                        Text(L10n.lookup(master.position))
                            .font(AppTypography.micro.weight(.medium))
                            .foregroundStyle(Color.brandDefault)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Color.brandDefault.opacity(0.15))
                            .clipShape(Capsule())
                        Text(master.templeName)
                            .font(AppTypography.caption)
                            .foregroundStyle(Color.textTertiary)
                    }
                }
            }
        }
        .frame(height: 240)
    }

    // MARK: - 简介
    private var infoSection: some View {
        VStack(spacing: AppSpacing.md) {
            HStack(spacing: AppSpacing.xl) {
                statItem(icon: "star.fill",
                         value: viewModel.master?.ratingText ?? "—",
                         label: L10n.text("评分"), color: .accentDefault)
                if let online = viewModel.master?.isOnline {
                    statItem(icon: "person.badge.clock", value: online ? "在线" : "离线",
                             label: L10n.text("状态"), color: online ? .stateSuccess : .textTertiary)
                }
                statItem(icon: "yensign.circle.fill",
                         value: viewModel.master?.consultFeeText ?? "—",
                         label: L10n.text("咨询费"), color: .brandDefault)
            }
            .padding(.vertical, AppSpacing.md)

            if let master = viewModel.master, !master.specialties.isEmpty {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Text(L10n.text("擅长领域"))
                        .font(AppTypography.supporting.weight(.semibold))
                        .foregroundStyle(Color.textTertiary)
                    FlowLayout(spacing: 8) {
                        ForEach(master.specialties, id: \.self) { specialty in
                            Text(L10n.lookup(specialty))
                                .font(AppTypography.caption)
                                .foregroundStyle(Color.accentDefault)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(Color.accentDefault.opacity(0.1))
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(.horizontal, AppSpacing.lg)
                .padding(.top, AppSpacing.sm)
            }
        }
    }

    private func statItem(icon: String, value: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(AppTypography.caption)
                Text(L10n.lookup(value)).font(AppTypography.body.weight(.semibold))
            }
            .foregroundStyle(color)
            Text(L10n.lookup(label))
                .font(AppTypography.micro)
                .foregroundStyle(Color.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Tab
    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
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
                        .frame(width: 70)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .background(Color.bgPrimary)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.borderDivider).frame(height: 1) }
        .padding(.top, AppSpacing.lg)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch viewModel.selectedTab {
        case 0: qualificationPanel
        case 1: bookingPanel
        case 2: activityPanel
        case 3: consultPanel
        default: EmptyView()
        }
    }

    @ViewBuilder private var qualificationPanel: some View {
        if let master = viewModel.master {
            VStack(alignment: .leading, spacing: 14) {
                if let region = master.regionName, !region.isEmpty { LabeledContent(L10n.text("地区"), value: region) }
                if !master.sect.isEmpty { LabeledContent(L10n.text("流派"), value: master.sect) }
                if master.isDemo {
                    Label(L10n.text("本页为虚构演示资料，身份、专长和价格均为示例，不代表真实人物资质或服务承诺。"), systemImage: "info.circle")
                        .foregroundStyle(Color.textSecondary)
                } else if !master.authStatus.isEmpty {
                    LabeledContent(L10n.text("认证状态"), value: master.authStatus == "approved" ? L10n.text("已认证") : master.authStatus)
                }
                if let notice = master.mediaNotice, !notice.isEmpty { Text(notice).font(.footnote) }
                if let photos = master.images, !photos.isEmpty {
                    Text(L10n.text("形象与环境")).font(.headline)
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(Array(photos.enumerated()), id: \.offset) { _, photo in
                                VStack(alignment: .leading) {
                                    RemoteImage(urlString: photo.url, contentMode: .fit)
                                        .frame(width: 260, height: 184).clipShape(.rect(cornerRadius: 12))
                                        .accessibilityLabel(photo.caption.isEmpty ? photo.kind : photo.caption)
                                    if !photo.caption.isEmpty { Text(photo.caption).font(.footnote) }
                                }.frame(width: 260)
                            }
                        }.scrollTargetLayout()
                    }.scrollTargetBehavior(.viewAligned)
                }
            }.padding(16).appCardSurface().padding()
        }
    }

    private func refreshEligibility() async {
        eligibility = nil
        eligibilityError = nil
        guard authStore.isLoggedIn else { return }
        do {
            let value: BookingEligibility = try await APIClient.shared.request(.bookingEligibility(masterId))
            if !Task.isCancelled { eligibility = value }
        } catch { if !Task.isCancelled { eligibilityError = error.localizedDescription } }
    }

    private var bookingPanel: some View {
        Group {
            if viewModel.master?.manageBy == "platform" {
                directBookingPanel
            } else {
                templeServicePanel
            }
        }
    }

    /// 独立执业大师直约面板：大师服务标签 → 先付费咨询 → 预约服务
    private var directBookingPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(L10n.text("大师服务标签"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal, AppSpacing.lg)
                .padding(.top, AppSpacing.md)

            if let tags = viewModel.master?.offeredServices, !tags.isEmpty {
                ForEach(tags, id: \.self) { tag in
                    serviceTagRow(tag)
                }

                DatePicker(L10n.text("预约日期"), selection: $directBookingDate, in: Date()..., displayedComponents: .date)
                    .padding(.horizontal, AppSpacing.lg)

                if let eligibilityError {
                    Text(eligibilityError).foregroundStyle(Color.stateError)
                    Button(L10n.text("重试")) { Task { await refreshEligibility() } }
                } else if !eligible {
                    Text(eligibility?.requirement ?? L10n.text("请先完成该师傅的付费咨询"))
                        .font(.footnote).foregroundStyle(Color.textSecondary).padding(.horizontal)
                }

                DFPrimaryButton(title: isSubmittingDirectBooking ? L10n.text("提交中…") : L10n.text("预约服务"), icon: "calendar.badge.plus") {
                    showDirectPaySheet = true
                }
                .disabled(!eligible || CustomerCatalog.english || isSubmittingDirectBooking || selectedServiceCode == nil)
                .padding(.horizontal, AppSpacing.lg)
                .padding(.bottom, AppSpacing.lg)
            } else {
                DFEmptyState(icon: "tag", title: L10n.text("暂无服务标签"), subtitle: L10n.text("该大师暂未配置可预约服务"))
            }
        }
        .alert(L10n.text("预约提示"), isPresented: $showDirectBookingMessage) {
            Button(L10n.text("知道了"), role: .cancel) {}
        } message: {
            Text(L10n.lookup(directBookingMessage))
        }
        .sheet(isPresented: $showDirectPaySheet) {
            directPaySheet
                .appSheetSurface()
        }
    }

    // MARK: - 直约支付确认
    private var directPaySheet: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            HStack {
                Text(L10n.text("预约确认"))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                Button {
                    showDirectPaySheet = false
                } label: {
                    Image(systemName: "xmark")
                        .font(AppTypography.body.weight(.semibold))
                        .foregroundStyle(Color.textTertiary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, AppSpacing.lg)

            VStack(alignment: .leading, spacing: 10) {
                payRow("服务项目", selectedDirectTagName)
                payRow("大师", viewModel.master?.dharmaName ?? "")
                payRow("预约日期", directBookingDateText)
                payRow("服务费用", String(format: "¥%.2f", selectedDirectTagPrice))
            }
            .padding(AppSpacing.md)
            .background(Color.bgSecondary)
            .cornerRadius(AppRadius.lg)

            Text(L10n.text("订单提交后可确认实付金额与支付方式。完成支付后等待师傅确认。"))
                .font(AppTypography.caption)
                .foregroundStyle(Color.textTertiary)

            DFPrimaryButton(title: isSubmittingDirectBooking ? L10n.text("提交中…") : L10n.text("确认预约并支付 ¥\(selectedDirectTagPrice, specifier: "%.2f")"), icon: "creditcard") {
                submitDirectBooking()
                showDirectPaySheet = false
            }
            .disabled(!eligible || CustomerCatalog.english || isSubmittingDirectBooking)

            Spacer()
        }
        .padding(AppSpacing.lg)
        }
    }

    private func payRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(L10n.lookup(label))
                .font(AppTypography.body)
                .foregroundStyle(Color.textTertiary)
            Spacer()
            Text(L10n.lookup(value))
                .font(AppTypography.body.weight(.medium))
                .foregroundStyle(Color.textPrimary)
        }
    }

    private var selectedDirectTag: MasterServiceTag? {
        viewModel.master?.offeredServices.first { $0.serviceCode == selectedServiceCode }
    }
    private var selectedDirectTagName: String {
        guard let code = selectedDirectTag?.serviceCode else { return "未选择" }
        return ServiceType.from(serviceCode: code)?.rawValue ?? code
    }
    private var selectedDirectTagPrice: Double {
        selectedDirectTag?.price ?? 0
    }
    private var directBookingDateText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: directBookingDate)
    }

    private func serviceTagRow(_ tag: MasterServiceTag) -> some View {
        let isSelected = selectedServiceCode == tag.serviceCode
        let iconName = ServiceType.from(serviceCode: tag.serviceCode)?.iconName ?? "sparkles"
        let title = ServiceType.from(serviceCode: tag.serviceCode)?.rawValue ?? tag.serviceCode
        return Button {
            selectedServiceCode = tag.serviceCode
        } label: {
            HStack(spacing: AppSpacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppRadius.md)
                        .fill(Color.brandDefault.opacity(0.12))
                    Image(systemName: iconName)
                        .font(AppTypography.reading)
                        .foregroundStyle(Color.brandDefault)
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.lookup(title))
                        .font(AppTypography.body.weight(.semibold))
                        .foregroundStyle(Color.textPrimary)
                    Text(L10n.lookup(String(format: "¥%.2f", tag.price)))
                        .font(AppTypography.caption)
                        .foregroundStyle(Color.brandDefault)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? Color.brandDefault : Color.textTertiary)
            }
            .padding(AppSpacing.md)
            .background(Color.bgSecondary)
            .cornerRadius(AppRadius.lg)
            .overlay(RoundedRectangle(cornerRadius: AppRadius.lg).stroke(isSelected ? Color.brandDefault : Color.clear, lineWidth: 1))
            .padding(.horizontal, AppSpacing.lg)
        }
        .buttonStyle(.plain)
    }

    private var templeServicePanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(L10n.text("可预约服务"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal, AppSpacing.lg)
                .padding(.top, AppSpacing.md)

            if viewModel.services.isEmpty { Text(L10n.text("该师傅暂未开放可预约服务")).foregroundStyle(.secondary).padding(.horizontal) }
            ForEach(viewModel.services) { service in
                if let type = ServiceType.from(serviceCode: service.serviceCode), let master = viewModel.master,
                   let fee = master.serviceFee(at: master.templeId, for: service.serviceCode) {
                    NavigationLink {
                        BookingView(master: master, templeId: master.templeId, templeName: master.templeName, serviceType: type)
                    } label: {
                        HStack(spacing: AppSpacing.md) {
                            ZStack {
                                RoundedRectangle(cornerRadius: AppRadius.md)
                                    .fill(Color.brandDefault.opacity(0.12))
                                Image(systemName: type.iconName)
                                    .font(AppTypography.reading)
                                    .foregroundStyle(Color.brandDefault)
                            }
                            .frame(width: 40, height: 40)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.lookup(service.serviceName))
                                    .font(AppTypography.body.weight(.semibold))
                                    .foregroundStyle(Color.textPrimary)
                                Text(String(format: "¥%.2f + ¥%.2f = ¥%.2f", service.price, fee, service.price + fee))
                                    .accessibilityLabel(L10n.text("寺院服务费 \(service.price, specifier: "%.2f")，师傅执行费 \(fee, specifier: "%.2f")"))
                                    .font(.footnote).monospacedDigit()
                                Text(L10n.lookup(type.subtitle))
                                    .font(AppTypography.caption)
                                    .foregroundStyle(Color.textTertiary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(AppTypography.caption)
                                .foregroundStyle(Color.textTertiary)
                        }
                        .padding(AppSpacing.md)
                        .background(Color.bgSecondary)
                        .cornerRadius(AppRadius.lg)
                        .padding(.horizontal, AppSpacing.lg)
                    }
                    .buttonStyle(CardPressButtonStyle())
                    .disabled(!eligible || CustomerCatalog.english)
                }
            }
            if !eligible { Text(eligibility?.requirement ?? L10n.text("请先完成该师傅的付费咨询")).font(.footnote).padding(.horizontal) }
        }
    }

    private var activityPanel: some View {
        VStack(spacing: 12) {
            if !authStore.isLoggedIn {
                Button(L10n.text("登录后查看内容动态")) { showLoginPrompt = true }
            } else if loadingLive {
                ProgressView(L10n.text("加载内容动态…"))
            } else if let liveError {
                Text(liveError).foregroundStyle(Color.stateError)
                Button(L10n.text("重新加载")) { Task { await loadLive() } }
            } else if liveRooms.isEmpty {
                ContentUnavailableView(L10n.text("暂无内容动态"), systemImage: "video")
            } else {
                ForEach(liveRooms) { room in
                    NavigationLink { LiveViewerView(room: room) } label: {
                        Label(room.title, systemImage: "video").frame(maxWidth: .infinity, alignment: .leading)
                            .padding().appCardSurface()
                    }.buttonStyle(CardPressButtonStyle())
                }
            }
        }.padding().task(id: authStore.sessionID) { await loadLive() }
    }

    private func loadLive() async {
        guard authStore.isLoggedIn else { return }
        loadingLive = true
        defer { loadingLive = false }
        do {
            let rooms: LiveRoomListResponse = try await APIClient.shared.request(.liveRooms(masterId: masterId, limit: 10))
            if !Task.isCancelled { liveRooms = rooms.list; liveError = nil }
        } catch { if !Task.isCancelled { liveError = error.localizedDescription } }
    }

    private var consultPanel: some View {
        VStack(spacing: AppSpacing.md) {
            Text(L10n.text("在线咨询"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)
                .padding(.top, AppSpacing.md)
            Text(L10n.text("法师将为您解答佛学疑问、指引修行方向。"))
                .font(AppTypography.body)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, AppSpacing.xl)
            Text(L10n.text("即时咨询单独付费，不要求先预约服务；预约法事、祈福等服务需另行下单。"))
                .font(AppTypography.caption)
                .foregroundStyle(Color.textTertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, AppSpacing.xl)
        }
        .frame(maxWidth: .infinity)
    }

    private func submitDirectBooking() {
        guard eligible, !CustomerCatalog.english, let master = viewModel.master, master.manageBy == "platform", let code = selectedDirectTag?.serviceCode else { return }
        isSubmittingDirectBooking = true
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let request = DirectBookingRequest(
            serviceCode: code,
            bookingDate: formatter.string(from: directBookingDate),
            requestId: UUID().uuidString,
            note: nil)
        Task {
            defer { isSubmittingDirectBooking = false }
            do {
                let resp: DirectBookingResponse = try await APIClient.shared.request(.masterBooking(master.id, request))
                let pay = resp.paymentStatus == "success" ? "支付成功，等待确认" : "等待支付，可到服务订单继续支付"
                directBookingMessage = "预约单号 \(resp.id)，\(pay)"
            } catch {
                directBookingMessage = error.localizedDescription
            }
            showDirectBookingMessage = true
        }
    }

    // MARK: - 底部操作栏
    private var bottomActionBar: some View {
        HStack(spacing: AppSpacing.md) {
            DFSecondaryButton(title: consultationButtonTitle) {
                if authStore.isLoggedIn {
                    guard !isResolvingConversation else { return }
                    Task { await openPaidConversation() }
                } else {
                    showLoginPrompt = true
                }
            }
            // 双轨制：独立执业大师的预约入口在「预约」Tab 直约面板内（避免底部重复按钮）；
            // 寺庙绑定大师保留底部按钮进入寺院服务预约下单页。
            if eligible && viewModel.master?.manageBy == "temple" && !viewModel.services.isEmpty && !CustomerCatalog.english {
                DFPrimaryButton(title: L10n.text("预约服务")) {
                    if authStore.isLoggedIn {
                        showBooking = true
                    } else {
                        showLoginPrompt = true
                    }
                }
            }
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.vertical, AppSpacing.md)
        .background(
            Color.bgPrimary.opacity(0.95)
                .background(.ultraThinMaterial)
                .ignoresSafeArea(edges: .bottom)
        )
        .overlay(alignment: .top) { Rectangle().fill(Color.borderDivider).frame(height: 1) }
    }

    @MainActor
    private func openPaidConversation() async {
        isResolvingConversation = true
        defer { isResolvingConversation = false }
        do {
            let response: BookingChatListResponse = try await APIClient.shared.request(.chats(page: 1, size: 100))
            if let conversation = response.list.first(where: { $0.masterId == masterId && $0.canChat }) {
                paidConversation = conversation
            } else {
                guard !CustomerCatalog.english else {
                    consultMessage = CustomerCatalog.unavailable
                    showConsultMessage = true
                    return
                }
                let quote: ConsultationQuote = try await APIClient.shared.request(.consultationQuote(masterId: masterId))
                guard quote.enabled else {
                    consultMessage = "该法师暂未开通即时咨询，可先预约寺院服务。"
                    showConsultMessage = true
                    return
                }
                consultationQuote = quote
                showConsultCheckout = true
            }
        } catch {
            consultMessage = error.localizedDescription
            showConsultMessage = true
        }
    }

    private var consultationButtonTitle: String {
        if isResolvingConversation { return "查询中..." }
        if eligible { return L10n.text("继续咨询") }
        if let fee = viewModel.master?.consultFeeText { return "立即咨询 \(fee)" }
        return "立即咨询"
    }

    private var consultationCheckout: some View {
        NavigationStack {
            ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let quote = consultationQuote {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        Text(L10n.text("向\(quote.masterName)发起即时咨询"))
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Color.textPrimary)
                        Text(L10n.text("文字咨询有效 \(quote.validHours) 小时，法师承诺尽量在 \(quote.responseMinutes) 分钟内响应。预约服务不包含在本订单中。"))
                            .font(AppTypography.supporting)
                            .foregroundStyle(Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    TextField(L10n.text("简要描述想咨询的问题（可选）"), text: $consultationQuestion, axis: .vertical)
                        .lineLimit(2...4)
                        .padding(AppSpacing.md)
                        .background(Color.bgSecondary)
                        .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(Color.borderDefault))

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L10n.text("即时咨询费"))
                                .font(AppTypography.caption)
                                .foregroundStyle(Color.textTertiary)
                            Text(L10n.text("款项先进入平台总账，再按规则结算"))
                                .font(AppTypography.micro)
                                .foregroundStyle(Color.textTertiary)
                        }
                        Spacer()
                        Text("¥\(Int(quote.consultFee))")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(Color.brandDefault)
                    }

                    GrowthCatalogPriceView(items: [.init(itemType: "consultation", itemId: masterId)])
                    Button {
                        Task { await purchaseConsultation() }
                    } label: {
                        HStack {
                            if isPurchasingConsultation { ProgressView().tint(.white) }
                            Text(L10n.lookup(isPurchasingConsultation ? L10n.text("支付中...") : L10n.text("确认支付并开始咨询")))
                                .font(AppTypography.body.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.brandDefault)
                        .cornerRadius(AppRadius.md)
                    }
                    .buttonStyle(.plain)
                    .disabled(isPurchasingConsultation)
                }
                Spacer(minLength: 0)
            }
            .padding(AppSpacing.lg)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.bgPrimary.ignoresSafeArea())
            .workspaceTitle(L10n.text("确认咨询"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.text("取消")) { showConsultCheckout = false }
                }
            }
        }
    }

    @MainActor
    private func purchaseConsultation() async {
        guard !CustomerCatalog.english, consultationQuote != nil, !isPurchasingConsultation else { return }
        isPurchasingConsultation = true
        defer { isPurchasingConsultation = false }
        do {
            let request = ConsultationCreateRequest(requestId: UUID().uuidString,
                                                    masterId: masterId,
                                                    question: consultationQuestion)
            let order: ConsultationOrder = try await APIClient.shared.request(.consultationCreate(request))
            guard order.paymentStatus == "success", order.status == "active" else {
                consultMessage = "支付尚未完成，请稍后重试。"
                showConsultMessage = true
                return
            }
            let response: BookingChatListResponse = try await APIClient.shared.request(.chats(page: 1, size: 100))
            guard let conversation = response.list.first(where: { $0.id == order.conversationId }) else {
                consultMessage = "咨询已支付成功，会话正在创建，请到“对话”列表刷新。"
                showConsultMessage = true
                showConsultCheckout = false
                return
            }
            showConsultCheckout = false
            try? await Task.sleep(for: .milliseconds(250))
            paidConversation = conversation
        } catch {
            consultMessage = error.localizedDescription
            showConsultMessage = true
        }
    }
}

/// 简单的流式布局（标签自动换行）
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var totalHeight: CGFloat = 0
        var lineWidth: CGFloat = 0
        var lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if lineWidth + size.width > maxWidth {
                totalHeight += lineHeight + spacing
                lineWidth = size.width
                lineHeight = size.height
            } else {
                lineWidth += size.width + spacing
                lineHeight = max(lineHeight, size.height)
            }
        }
        totalHeight += lineHeight
        return CGSize(width: maxWidth == .infinity ? lineWidth : maxWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = bounds.minX
        var y: CGFloat = bounds.minY
        var lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.minX + maxWidth {
                x = bounds.minX
                y += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

#Preview {
    NavigationStack { MasterProfileView(masterId: "M001") }
        .preferredColorScheme(.dark)
}
