//
//  BookingView.swift
//  DongFangApp
//
//  预约下单页：选择服务、时间与预约信息。
//  自定义顶部导航 + 法师卡 + 服务选择 + 日期时段 + 备注 + 功德 + 价格汇总 + 底部 CTA。
//

import SwiftUI

struct BookingView: View {
    @State private var catalog = CustomerCatalog()
    @State private var eligibility: BookingEligibility?
    @State private var eligibilityError: String?
    private var needsConsultation: Bool { viewModel.master != nil && eligibility?.eligible != true }
    private var templeKey: CustomerCatalog.Key { .init(.temple, viewModel.templeId) }
    private var keys: [CustomerCatalog.Key] {
        var keys = [templeKey] + viewModel.services.map { CustomerCatalog.Key(.service, $0.id) }
        if let master = viewModel.master { keys.append(.init(.master, master.id)) }
        return keys
    }
    private var blocked: Bool {
        guard CustomerCatalog.english else { return false }
        guard viewModel.master == nil, let service = viewModel.selectedService else { return true }
        return catalog.blocked([templeKey, .init(.service, service.id)])
    }
    @StateObject private var viewModel: BookingViewModel
    @Environment(\.dismiss) private var dismiss

    init(templeId: String, templeName: String, recommendedService: String, date: String?, slot: String?, mode: String = "") {
        _viewModel = StateObject(wrappedValue: BookingViewModel(master: nil, templeId: templeId,
            templeName: templeName, recommended: (recommendedService, date, slot), participationMode: mode))
    }

    init(master: Master) {
        _viewModel = StateObject(wrappedValue: BookingViewModel(master: master, templeId: master.templeId, templeName: master.templeName))
    }

    /// 寺院直约模式：master 可为 nil（全寺执行）
    init(master: Master?, templeId: String, templeName: String, serviceType: ServiceType? = nil) {
        _viewModel = StateObject(wrappedValue: BookingViewModel(master: master, templeId: templeId, templeName: templeName, serviceType: serviceType))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                topNav
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        masterCard
                        if let master = viewModel.master, needsConsultation {
                            VStack {
                                if let eligibilityError {
                                    Text(eligibilityError).foregroundStyle(Color.stateError)
                                    Button(L10n.text("重试")) { Task { await refreshEligibility() } }
                                } else if let eligibility {
                                    Text(eligibility.requirement).font(.footnote)
                                    NavigationLink(L10n.text("先咨询")) { MasterProfileView(masterId: master.id) }
                                } else { ProgressView() }
                            }.padding()
                        }
                        serviceSection
                        dateTimeSection
                        remarkSection
                        meritSection
                        if blocked { CatalogNotice().padding(.horizontal) }
                        priceSummary
                        if let service = viewModel.selectedService { GrowthCatalogPriceView(items: [.init(itemType: "temple_service", itemId: viewModel.templeId + ":" + service.serviceCode)] + (viewModel.masterTagFee != nil && viewModel.master != nil ? [.init(itemType: "master_service", itemId: viewModel.master!.id + ":" + service.serviceCode)] : [])) }
                        Spacer().frame(height: 24)
                    }
                    .padding(.top, AppSpacing.lg)
                }
            }

        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomCTA }
        .customerCatalog($catalog, keys: keys)
        .task { await refreshEligibility() }
        .background(Color.bgPrimary)
        .toolbar(.hidden, for: .navigationBar)
		.task { await viewModel.loadServices() }
		.onChange(of: viewModel.selectedServiceId) { _, _ in
			Task { await viewModel.refreshAvailability() }
		}
        .boardVisit(.wish)
        .alert(L10n.text("提交失败"), isPresented: .init(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button(L10n.text("好的"), role: .cancel) {}
        } message: {
            Text(L10n.lookup(viewModel.errorMessage ?? ""))
        }
        .alert(L10n.lookup(viewModel.submittedBooking?.paymentStatus == "success" ? L10n.text("预约已支付") : L10n.text("预约待支付")), isPresented: $viewModel.showSuccess) {
            Button(L10n.text("好的")) { dismiss() }
        } message: {
			Text(L10n.lookup(viewModel.submittedBooking?.paymentStatus == "success" ? (viewModel.submittedBooking?.simulated == true ? L10n.text("演示支付完成，预约等待确认。") : L10n.text("支付成功，预约等待确认。")) : L10n.text("订单已保留，请在有效时间内完成支付。")))
        }
    }

    // MARK: - 顶部导航（返回 + 标题）
    private var topNav: some View {
        ZStack {
            Text(L10n.text("预约服务"))
                .font(AppTypography.reading.weight(.semibold))
                .foregroundStyle(Color.accentDefault)
        }
        .frame(height: AppSpacing.navTop)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .leading) {
            DFBackButton()
                .padding(.leading, AppSpacing.lg)
        }
        .background(Color.bgPrimary.opacity(0.92).background(.ultraThinMaterial))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.borderDivider).frame(height: 1)
        }
    }

    // MARK: - 法师信息卡（全寺执行时展示寺院卡）
    private var masterCard: some View {
        Group {
            if let master = viewModel.master {
                HStack(spacing: 12) {
                    RemoteAvatar(urlString: master.avatar, size: 48)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(catalog.text(.init(.master, master.id), master.dharmaName))
                            .font(AppTypography.reading.weight(.semibold))
                            .foregroundStyle(Color.textPrimary)
                        Text("\(master.templeName) · \(master.position)")
                            .font(AppTypography.supporting)
                            .foregroundStyle(Color.textTertiary)

                        HStack(spacing: 8) {
                            if let specialty = master.specialties.first {
                                Text(L10n.lookup(specialty))
                                    .font(AppTypography.caption.weight(.medium))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 2)
                                    .background(Color.brandDefault)
                                    .clipShape(Capsule())
                            }
                            HStack(spacing: 2) {
                                Image(systemName: "star.fill")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(Color.accentDefault)
                                Text(L10n.lookup(master.ratingText))
                                    .font(AppTypography.supporting)
                                    .foregroundStyle(Color.accentDefault)
                            }
                        }
                        .padding(.top, 4)
                    }

                    Spacer()
                }
            } else {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.brandDefault.opacity(0.12))
                            .frame(width: 48, height: 48)
                        Image(systemName: "building.columns")
                            .font(.system(size: 20))
                            .foregroundStyle(Color.brandDefault)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(catalog.text(templeKey, viewModel.templeName.isEmpty ? L10n.text("寺院预约") : viewModel.templeName))
                            .font(AppTypography.reading.weight(.semibold))
                            .foregroundStyle(Color.textPrimary)
                        Text(L10n.text("全寺执行 · 不指定法师"))
                            .font(AppTypography.supporting)
                            .foregroundStyle(Color.textTertiary)
                    }
                    Spacer()
                }
            }
        }
        .padding(16)
        .background(Color.bgSecondary)
        .cornerRadius(AppRadius.lg)
        .padding(.horizontal, AppSpacing.lg)
    }

    // MARK: - 服务选择
    private var serviceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("选择服务项目"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)

            VStack(spacing: 10) {
				ForEach(viewModel.services) { service in
                    serviceCard(service)
                }
				if viewModel.services.isEmpty && !viewModel.isLoading {
					Text(L10n.text("该寺院暂无可预约服务"))
						.font(AppTypography.body)
						.foregroundStyle(Color.textTertiary)
				}
            }
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, 20)
    }

	private func serviceCard(_ service: TempleServiceInfo) -> some View {
		let isSelected = viewModel.selectedServiceId == service.serviceCode

        return Button {
            AppMotion.perform {
				viewModel.selectedServiceId = service.serviceCode
            }
        } label: {
            HStack(spacing: 12) {
                // 单选指示器
                ZStack {
                    Circle()
                        .stroke(isSelected ? Color.brandDefault : Color.textTertiary, lineWidth: 2)
                        .frame(width: 22, height: 22)
                    if isSelected {
                        Circle()
                            .fill(Color.brandDefault)
                            .frame(width: 10, height: 10)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
					Text(catalog.text(.init(.service, service.id), service.serviceName))
                        .font(AppTypography.body.weight(.medium))
                        .foregroundStyle(Color.textPrimary)
					Text(L10n.text("以寺院实时可用时段为准"))
                        .font(AppTypography.supporting)
                        .foregroundStyle(Color.textTertiary)
                }

                Spacer()

                HStack(spacing: 0) {
					Text(price(service.price))
                        .font(AppTypography.body.weight(.semibold))
                        .foregroundStyle(Color.brandDefault)
                    Text(L10n.text("/次"))
                        .font(AppTypography.caption)
                        .foregroundStyle(Color.textTertiary)
                }
            }
            .padding(14)
            .background(isSelected ? Color.brandDefault.opacity(0.08) : Color.bgSecondary)
            .cornerRadius(AppRadius.md)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.md)
                    .stroke(isSelected ? Color.brandDefault : Color.clear, lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 日期 + 时段
    private var dateTimeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("选择预约时间"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)

            // 日期横向滚动（7 天）
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.sm) {
                    ForEach(Array(viewModel.upcomingDates.prefix(7).enumerated()), id: \.offset) { index, date in
                        let isSelected = viewModel.selectedDateIndex == index
                        VStack(spacing: 4) {
                            Text(L10n.lookup(AppDateFormatter.dayLabel(for: date)))
                                .font(AppTypography.caption)
                                .foregroundStyle(isSelected ? Color.textPrimary : Color.textTertiary)
                            Text(L10n.lookup(AppDateFormatter.shortDay.string(from: date)))
                                .font(AppTypography.reading.weight(.semibold))
                                .foregroundStyle(isSelected ? Color.white : Color.textSecondary)
                        }
                        .frame(width: 60)
                        .padding(.vertical, 10)
                        .background(isSelected ? Color.brandDefault : Color.bgSecondary)
                        .cornerRadius(AppRadius.md)
                        .overlay(
                            RoundedRectangle(cornerRadius: AppRadius.md)
                                .stroke(isSelected ? Color.brandDefault : Color.clear, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            AppMotion.perform {
                                viewModel.selectedDateIndex = index
                            }
							Task { await viewModel.refreshAvailability() }
                        }
                    }
                }
            }

            if viewModel.needsFreshSelection {
                Text(L10n.text("推荐时段已不可用，请重新选择日期或时段。"))
                    .font(.footnote).foregroundStyle(Color.stateWarning)
            }
            // 时段网格
			LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) {
				ForEach(viewModel.availableSlots) { slot in
					let isSelected = viewModel.selectedSlotCode == slot.slotCode
                    Button {
                        AppMotion.perform {
							viewModel.selectedSlotCode = slot.slotCode
                        }
                    } label: {
                        VStack(spacing: 4) {
							Image(systemName: slot.timeRange.hasPrefix("0") ? "sun.max" : "clock")
                                .font(.system(size: 18))
                                .foregroundStyle(isSelected ? Color.brandDefault : Color.accentDefault)
							Text(L10n.lookup(slot.modeLabel)).font(.caption).foregroundStyle(Color.textSecondary)
                            Text(L10n.lookup(slot.label))
                                .font(AppTypography.supporting.weight(.medium))
                                .foregroundStyle(isSelected ? Color.textPrimary : Color.textSecondary)
							Text(slot.available ? L10n.text("\(slot.timeRange) · 余\(slot.remaining)") : L10n.lookup(slot.timeRange) + " · " + L10n.text("不可预约"))
                                .font(AppTypography.micro)
                                .foregroundStyle(isSelected ? Color.brandDefault : Color.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(isSelected ? Color.brandDefault.opacity(0.08) : Color.bgSecondary)
                        .cornerRadius(AppRadius.md)
                        .overlay(
                            RoundedRectangle(cornerRadius: AppRadius.md)
                                .stroke(isSelected ? Color.brandDefault : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
					.disabled(!slot.available)
					.opacity(slot.available ? 1 : 0.45)
                }
            }
			if viewModel.isLoadingAvailability {
				ProgressView(L10n.text("正在加载可预约时段"))
			} else if viewModel.availableSlots.isEmpty {
				Text(L10n.text("当日暂无可预约时段"))
					.font(AppTypography.supporting)
					.foregroundStyle(Color.textTertiary)
			}
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, 20)
    }

    // MARK: - 备注
    private var remarkSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("备注说明（选填）"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)

            TextField(L10n.text("请描述您的需求或祈福对象..."), text: $viewModel.note, axis: .vertical)
                .lineLimit(4, reservesSpace: true)
                .font(AppTypography.body)
                .foregroundStyle(Color.textPrimary)
                .padding(12)
                .frame(minHeight: 80)
                .background(Color.bgSecondary)
                .cornerRadius(AppRadius.md)
                .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(Color.borderDefault, lineWidth: 1))
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, 20)
    }

    // MARK: - 随喜功德
    private var meritSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("随喜功德（选填）"))
                .font(.cardTitle)
                .foregroundStyle(Color.textPrimary)

            // 金额快捷按钮
            HStack(spacing: AppSpacing.sm) {
                ForEach(viewModel.meritTiers) { tier in
                    let isSelected = viewModel.selectedMeritTier == tier
                    Button {
                        AppMotion.perform {
                            viewModel.selectedMeritTier = tier
                            viewModel.customMeritMoney = ""
                        }
                    } label: {
                        Text("¥\(Int(tier.amount))")
                            .font(AppTypography.body.weight(.medium))
                            .foregroundStyle(isSelected ? Color.white : Color.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(isSelected ? Color.brandDefault : Color.bgSecondary)
                            .cornerRadius(AppRadius.md)
                            .overlay(
                                RoundedRectangle(cornerRadius: AppRadius.md)
                                    .stroke(isSelected ? Color.brandDefault : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            // 自定义金额
            HStack(spacing: 6) {
                Text("¥")
                    .font(AppTypography.body)
                    .foregroundStyle(Color.textTertiary)
                TextField(L10n.text("自定义金额"), text: $viewModel.customMeritMoney)
                    .keyboardType(.numberPad)
                    .font(AppTypography.body)
                    .foregroundStyle(Color.textPrimary)
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Color.bgSecondary)
            .cornerRadius(AppRadius.md)
            .overlay(RoundedRectangle(cornerRadius: AppRadius.md).stroke(Color.borderDefault, lineWidth: 1))
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, 20)
    }

    // MARK: - 价格汇总
    private func price(_ value: Double) -> String {
        value.formatted(.currency(code: "CNY").locale(Locale(identifier: "zh_CN")))
    }

    private var priceSummary: some View {
		let serviceFee = viewModel.serviceFee
        let merit = viewModel.finalMeritMoney
        let total = viewModel.displayTotal

        return VStack(spacing: 0) {
            if let tag = viewModel.masterTagFee {
                priceRow(label: L10n.text("大师执行费"), value: price(tag), valueColor: Color.textPrimary)
                priceRow(label: L10n.text("寺院服务费"), value: price(serviceFee), valueColor: Color.textPrimary)
                priceRow(label: L10n.text("随喜功德"), value: price(merit), valueColor: Color.accentDefault)
            } else {
                priceRow(label: L10n.text("服务费用"), value: price(serviceFee), valueColor: Color.textPrimary)
                priceRow(label: L10n.text("随喜功德"), value: price(merit), valueColor: Color.accentDefault)
            }

            Rectangle()
                .fill(Color.borderDefault)
                .frame(height: 1)
                .padding(.vertical, 10)

            HStack {
                Text(L10n.text("合计"))
                    .font(AppTypography.body.weight(.semibold))
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                Text(price(total))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.brandDefault)
            }

            HStack(spacing: 2) {
                Image(systemName: "info.circle")
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.textTertiary)
                Text(L10n.text("预约成功后24小时内可免费取消"))
                    .font(AppTypography.caption)
                    .foregroundStyle(Color.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
        }
        .padding(16)
        .background(Color.bgSecondary)
        .cornerRadius(AppRadius.md)
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, 16)
    }

    private func priceRow(label: String, value: String, valueColor: Color) -> some View {
        HStack {
            Text(L10n.lookup(label))
                .font(AppTypography.body)
                .foregroundStyle(Color.textSecondary)
            Spacer()
            Text(L10n.lookup(value))
                .font(AppTypography.body)
                .foregroundStyle(valueColor)
        }
        .padding(.vertical, 6)
    }

    private func refreshEligibility() async {
        guard let master = viewModel.master else { return }
        eligibilityError = nil
        do { eligibility = try await APIClient.shared.request(.bookingEligibility(master.id)) }
        catch { if !Task.isCancelled { eligibilityError = error.localizedDescription } }
    }

    // MARK: - 底部 CTA
    private var bottomCTA: some View {
        VStack(spacing: 0) {
            Button {
                guard !blocked, !needsConsultation, viewModel.canSubmit else { return }
                Task { await viewModel.submit() }
            } label: {
                HStack(spacing: 6) {
                    if viewModel.isSubmitting {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.9)
                    } else {
                        Image(systemName: "creditcard")
                            .font(.system(size: 18))
                    }
                    Text(L10n.text("确认预约并支付") + " ¥" + String(format: "%.2f", Double(viewModel.displayTotal)))
                        .font(AppTypography.reading.weight(.semibold))
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Color.cinnabarDefault)
                .cornerRadius(AppRadius.lg)
                .opacity(viewModel.canSubmit ? 1.0 : 0.6)
            }
            .buttonStyle(.plain)
            .disabled(needsConsultation || blocked || !viewModel.canSubmit)
        }
        .padding(.horizontal, AppSpacing.lg)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(
            Color.bgPrimary.opacity(0.95)
                .background(.ultraThinMaterial)
                .ignoresSafeArea(edges: .bottom)
        )
        .overlay(alignment: .top) {
            Rectangle().fill(Color.borderDefault).frame(height: 1)
        }
    }
}

#Preview {
    NavigationStack {
        BookingView(master: Master.mockData[0])
    }
    .preferredColorScheme(.dark)
}
