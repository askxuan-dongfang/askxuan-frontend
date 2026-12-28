//
//  CalendarView.swift
//  MasterApp
//
//  日程日历（页面 7）。
//  月历视图 + 选中日期的日程时段。GET admin/masters/schedules?date=yyyy-MM-dd。
//

import SwiftUI

/// 法师日程（master-service MasterSchedule）
struct MasterSchedule: Identifiable, Decodable {
    let id: Int64
    let revision: Int64
    let masterCode: String
    let date: String
    let timeSlots: [String]
    let status: String          // available/booked/off
    let createTime: String
}

@MainActor
final class CalendarViewModel: ObservableObject {
    @Published var selectedDate: Date = Date()
    @Published var schedules: [MasterSchedule] = []
    @Published var isLoading: Bool = false
    @Published var isSaving: Bool = false
    @Published var errorMessage: String? = nil
    @Published var successMessage: String? = nil
    @Published var selectedSlots: Set<String> = []

    @Published private(set) var ready = false
    @Published private(set) var configuredDays: Set<String> = []
    private var loadGeneration = 0
    private let apiClient: APIClient
    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    var selectedDateString: String {
        DFDateFormatter.day.string(from: selectedDate)
    }

    /// 选中日期的时段合集
    var timeSlots: [String] {
        schedules.flatMap { $0.timeSlots }.sorted()
    }

    private let templateSlots = ["09:00-12:00", "13:00-17:00"]

    var availableSlots: [String] {
        Array(Set(templateSlots + timeSlots)).sorted()
    }

    var changed: Bool { ready && Set(timeSlots) != selectedSlots }
    var canSave: Bool { changed && !selectedSlots.isEmpty && !isLoading && !isSaving }
    var resting: Bool { !schedules.isEmpty && timeSlots.isEmpty }

    func discard() {
        selectedSlots = Set(timeSlots)
        successMessage = nil
    }

    func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        let requestedDate = selectedDateString
        ready = false
        isLoading = true
        errorMessage = nil
        successMessage = nil
        do {
            let resp: ScheduleListResponse = try await apiClient.request(
                .masterSchedules(date: requestedDate, page: 1, size: 50)
            )
            guard generation == loadGeneration, requestedDate == selectedDateString else { return }
            ready = true
            schedules = resp.list
            selectedSlots = Set(resp.list.flatMap { $0.timeSlots })
            if selectedSlots.isEmpty { configuredDays.remove(requestedDate) }
            else { configuredDays.insert(requestedDate) }
        } catch let error as APIError {
            guard generation == loadGeneration else { return }
            errorMessage = error.errorDescription
            schedules = []
            selectedSlots = []
        } catch {
            guard generation == loadGeneration else { return }
            errorMessage = "加载失败：\(error.localizedDescription)"
            schedules = []
            selectedSlots = []
        }
        if generation == loadGeneration { isLoading = false }
    }

    func selectDate(_ date: Date) async {
        guard !isSaving, DFDateFormatter.day.string(from: date) != selectedDateString else { return }
        selectedDate = date
        await load()
    }

    func toggle(_ slot: String) {
        guard ready, !isSaving else { return }
        successMessage = nil
        if selectedSlots.contains(slot) {
            selectedSlots.remove(slot)
        } else {
            selectedSlots.insert(slot)
        }
    }

    func save(restDay: Bool = false) async {
        guard ready, !isSaving, restDay ? !resting || changed : canSave else { return }
        isSaving = true
        errorMessage = nil
        successMessage = nil
        let slots = restDay ? [] : availableSlots.filter { selectedSlots.contains($0) }
        do {
            let _: ScheduleUpdateResponse = try await apiClient.request(
                .masterScheduleUpdate(date: selectedDateString, timeSlots: slots, status: restDay ? "off" : "available", revision: schedules.first?.revision ?? 0)
            )
            await load()
            if ready { successMessage = restDay ? "已设为休息日" : "日程已保存" }
        } catch let error as APIError {
            ready = false
            errorMessage = error.errorDescription
        } catch {
            ready = false
            errorMessage = "保存失败：\(error.localizedDescription)"
        }
        isSaving = false
    }
}

/// 日程列表响应
struct ScheduleListResponse: Decodable {
    let total: Int64
    let list: [MasterSchedule]
    let page: Int
    let size: Int
}

struct ScheduleUpdateResponse: Decodable {
    let id: Int64
}

struct CalendarView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var viewModel = CalendarViewModel()

    @Environment(\.dismiss) private var dismiss
    @State private var pending: CalendarIntent?
    @State private var confirmRest = false
    private enum CalendarIntent { case select(Date), reload, leave }
    private let weeks = ["一", "二", "三", "四", "五", "六", "日"]
    private let calendar = Calendar(identifier: .gregorian)

    var body: some View {
        ScrollView {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 32) {
                    month.frame(minWidth: 366, maxWidth: 470)
                    scheduleSection.frame(minWidth: 320, maxWidth: 470)
                }
                VStack(spacing: AppSpacing.md) { month; scheduleSection }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.bottom, AppSpacing.xl)
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("日程管理"), identifier: "calendar.title")
        .toolbar(.visible, for: .navigationBar)
        .navigationBarBackButtonHidden(viewModel.changed || viewModel.isSaving)
        .toolbar {
            if viewModel.changed || viewModel.isSaving {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.text("返回"), systemImage: "chevron.backward") { request(.leave) }
                        .disabled(viewModel.isSaving)
                }
            }
        }
        .task { if !viewModel.ready { await viewModel.load() } }
        .refreshable {
            guard !viewModel.isSaving else { return }
            if viewModel.changed { pending = .reload } else { await viewModel.load() }
        }
        .confirmationDialog(L10n.text("时段修改尚未保存。放弃修改并离开这一天？"),
                            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { intent in
            Button(L10n.text("放弃修改"), role: .destructive) { perform(intent) }
            Button(L10n.text("继续编辑"), role: .cancel) {}
        }
        .confirmationDialog(L10n.text("将 \(viewModel.selectedDateString) 设为休息日？"),
                            isPresented: $confirmRest, titleVisibility: .visible) {
            Button(L10n.text("确认设为休息日"), role: .destructive) { Task { await viewModel.save(restDay: true) } }
            Button(L10n.text("取消"), role: .cancel) {}
        } message: {
            Text(L10n.text("当天将不再接受新的预约，已有订单仍需履约。"))
        }
        .sensoryFeedback(.selection, trigger: viewModel.selectedDateString)
        .sensoryFeedback(.success, trigger: viewModel.successMessage) { _, new in new != nil }
    }

    private var month: some View {
        VStack(spacing: AppSpacing.sm) {
            monthHeader
            weekHeader
            calendarGrid
        }
    }

    private func request(_ intent: CalendarIntent) {
        guard !viewModel.isSaving else { return }
        if case .select(let next) = intent, calendar.isDate(next,inSameDayAs:viewModel.selectedDate) { return }
        if viewModel.changed { pending = intent } else { perform(intent) }
    }

    private func perform(_ intent: CalendarIntent) {
        switch intent {
        case .leave: dismiss()
        case .reload: Task { await viewModel.load() }
        case .select(let next): Task { await viewModel.selectDate(next) }
        }
    }

    private func changeMonth(_ offset: Int) {
        guard let month = calendar.dateInterval(of:.month,for:viewModel.selectedDate)?.start,
              let next = calendar.date(byAdding:.month,value:offset,to:month) else { return }
        request(.select(next))
    }

    // MARK: - 月份头

    private var monthHeader: some View {
        let title = dateFormatter("yyyy年MM月").string(from: viewModel.selectedDate)
        return HStack(spacing: 2) {
            Text(title)
                .font(.pageTitle).lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(.textPrimary)
            Spacer(minLength: 0)
            Button { changeMonth(-1) } label: {
                Image(systemName: "chevron.left").frame(width: 44,height: 44)
            }.accessibilityLabel(L10n.text("上一月"))
            Button(L10n.text("今天")) { request(.select(.now)) }.frame(minHeight: 44)
            Button { changeMonth(1) } label: {
                Image(systemName: "chevron.right").frame(width: 44,height: 44)
            }.accessibilityLabel(L10n.text("下一月"))
            Button { request(.reload) } label: {
                Image(systemName: "arrow.clockwise").frame(width:44,height:44)
            }
            .accessibilityLabel(L10n.text("刷新日程"))
            .accessibilityIdentifier("calendar.reload")
        }
        .disabled(viewModel.isSaving)
        .padding(.top, AppSpacing.sm)
    }

    private var weekHeader: some View {
        HStack(spacing: 0) {
            ForEach(weeks, id: \.self) { w in
                Text(L10n.lookup(w))
                    .font(AppTypography.caption)
                    .foregroundStyle(.textTertiary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - 日历网格

    private var calendarGrid: some View {
        let days = daysInMonth()
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
            ForEach(days, id: \.self) { date in dayCell(date) }
        }
        .animation(reduceMotion ? nil : AppMotion.selection,value:viewModel.selectedDateString)
    }

    private func dayCell(_ date: Date) -> some View {
        let isSelected = calendar.isDate(date, inSameDayAs: viewModel.selectedDate)
        let isToday = calendar.isDateInToday(date)
        let day = calendar.component(.day, from: date)
        let key = DFDateFormatter.day.string(from: date)
        let configured = viewModel.configuredDays.contains(key)
        let neighbor = !calendar.isDate(date,equalTo:viewModel.selectedDate,toGranularity:.month)

        return Button {
            request(.select(date))
        } label: {
            ZStack {
                if isSelected {
                    Circle()
                        .fill(LinearGradient(colors: [.brandDefault, .brandLight],
                                             startPoint: .top, endPoint: .bottom))
                } else if isToday {
                    Circle()
                        .stroke(Color.accentDefault, lineWidth: 1.5)
                }
                Text("\(day)")
                    .font(AppTypography.body.weight(isSelected ? .bold : .regular))
                    .foregroundStyle(isSelected ? Color.textOnBrand : (neighbor ? Color.textTertiary : (isToday ? Color.accentDefault : Color.textPrimary)))
                if configured {
                    Circle().fill(isSelected ? Color.textOnBrand : Color.brandDefault)
                        .frame(width: 4,height: 4).offset(y: 15)
                }
            }
            .frame(height: 44)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(CardPressButtonStyle())
        .disabled(viewModel.isSaving)
        .accessibilityIdentifier("calendar.day.\(key)")
        .accessibilityLabel(key)
        .accessibilityValue(configured ? L10n.text("已设置当天时段") : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func daysInMonth() -> [Date] {
        guard let first = calendar.dateInterval(of: .month, for: viewModel.selectedDate)?.start else { return [] }
        let leading = (calendar.component(.weekday, from: first) + 5) % 7
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0 - leading, to: first) }
    }

    // MARK: - 日程区

    @ViewBuilder
    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack {
                Text(L10n.text("当日时段"))
                    .font(.sectionTitle)
                    .foregroundStyle(.textPrimary)
                Spacer()
                Text(L10n.lookup(DFDateFormatter.dayOnly(viewModel.selectedDateString)))
                    .font(AppTypography.caption)
                    .foregroundStyle(.textTertiary)
            }

            if viewModel.isLoading {
                LoadingView(message: L10n.text("加载日程..."))
                    .frame(maxWidth: .infinity)
            } else {
                Text(L10n.text("与寺院端共用排班。调整仅影响新预约，已有订单仍需履约。"))
                    .font(AppTypography.caption).foregroundStyle(.textSecondary)
                if viewModel.changed {
                    Text(L10n.lookup(viewModel.selectedSlots.isEmpty ? "尚未勾选时段。如需停约，请设置休息日。" : "时段已修改，保存后生效"))
                        .font(AppTypography.caption).foregroundStyle(.accentDefault)
                } else if let success = viewModel.successMessage {
                    Text(L10n.lookup(success)).font(AppTypography.caption).foregroundStyle(.stateSuccess)
                } else if viewModel.ready {
                    Text(L10n.lookup(viewModel.schedules.isEmpty ? "尚未设置日期排班，当前沿用服务时段" : viewModel.resting ? "休息日，当天不接受新预约" : "已设置当天时段"))
                        .font(AppTypography.caption).foregroundStyle(.textSecondary)
                }
                ForEach(viewModel.availableSlots, id: \.self) { slot in
                    Button {
                        viewModel.toggle(slot)
                    } label: {
                        MasterCard(padding: AppSpacing.md) {
                            HStack {
                                Image(systemName: "clock.fill")
                                    .foregroundStyle(.accentDefault)
                                Text(L10n.lookup(slot))
                                    .font(AppTypography.body)
                                    .foregroundStyle(.textPrimary)
                                Spacer()
                                Text(L10n.lookup(viewModel.selectedSlots.contains(slot) ? "已选择" : "未选择"))
                                    .font(.micro)
                                    .foregroundStyle(viewModel.selectedSlots.contains(slot) ? Color.stateSuccess : Color.textTertiary)
                                Image(systemName: viewModel.selectedSlots.contains(slot) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(viewModel.selectedSlots.contains(slot) ? Color.stateSuccess : Color.textTertiary)
                                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                            }
                            .animation(reduceMotion ? nil : AppMotion.selection, value: viewModel.selectedSlots.contains(slot))
                        }
                    }
                    .buttonStyle(CardPressButtonStyle())
                    .accessibilityIdentifier("calendar.slot.\(slot)")
                    .disabled(viewModel.isSaving || !viewModel.ready)
                    .accessibilityAddTraits(viewModel.selectedSlots.contains(slot) ? .isSelected : [])
                }

                HStack(spacing: AppSpacing.md) {
                    Button {
                        confirmRest = true
                    } label: {
                        Text(L10n.text("设置休息日")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryActionButtonStyle())
                    .tint(.textSecondary)
                    .disabled(viewModel.resting && !viewModel.changed)

                    Button {
                        Task { await viewModel.save() }
                    } label: {
                        HStack {
                            if viewModel.isSaving { ProgressView().controlSize(.small) }
                            Text(L10n.text("保存日程"))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .accountSubmitStyle()
                    .disabled(!viewModel.canSave)
                    .accessibilityIdentifier("calendar.save")
                }
                .disabled(viewModel.isSaving || viewModel.isLoading || !viewModel.ready)

                if viewModel.changed {
                    Button(L10n.text("撤销本次修改")) { viewModel.discard() }
                        .frame(minHeight:44).accessibilityIdentifier("calendar.discard")
                }
                if let error = viewModel.errorMessage {
                    Text(L10n.lookup(error)).font(AppTypography.caption).foregroundStyle(.stateError)
                    Button(L10n.text("重新加载")) { request(.reload) }.frame(minHeight:44)
                }
            }
        }
        .padding(.top, AppSpacing.lg)
    }

    // MARK: - 辅助

    private func dateFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.dateFormat = format
        f.locale = L10n.store.locale
        return f
    }
}

#Preview {
    NavigationStack {
        CalendarView()
    }
    .preferredColorScheme(.dark)
}
