//
//  BlessingTasksView.swift
//  MasterApp
//
//  加持任务列表（页面 5）。
//  顶部状态筛选，下拉刷新，分页加载。GET admin/masters/blessing-tasks。
//

import SwiftUI

@MainActor
final class BlessingTasksViewModel: ObservableObject {
    @Published private(set) var tasks: [BlessingTask] = []
    @Published var selectedStatus: BlessingTaskStatus? {
        didSet {
            guard selectedStatus != oldValue else { return }
            generation += 1
            tasks = []
            nextPage = nil
            errorMessage = nil
        }
    }
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var nextPage: Int?
    @Published private(set) var counts = [String: Int64]()
    private var generation = 0
    private let apiClient: APIClient

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    func loadCounts(_ statuses: [BlessingTaskStatus?]) async {
        let result = await apiClient.masterStatusCounts(statuses.map {
            ($0?.rawValue ?? "", .blessingTasks(status: $0?.rawValue, page: 1, size: 1))
        })
        if !Task.isCancelled { counts = result }
    }

    func load(page: Int = 1) async {
        guard !Task.isCancelled, page == 1 || (!isLoading && nextPage == page) else { return }
        generation += 1
        let current = generation
        isLoading = true
        errorMessage = nil
        if page == 1 { nextPage = nil }
        defer { if current == generation { isLoading = false } }
        do {
            let response: BlessingTaskListResponse = try await apiClient.request(
                .blessingTasks(status: selectedStatus?.rawValue, page: page, size: 20)
            )
            guard current == generation, !Task.isCancelled else { return }
            var result = page == 1 ? [] : tasks
            var ids = Set(result.map(\.id))
            result.append(contentsOf: response.list.filter { ids.insert($0.id).inserted })
            tasks = result
            counts[selectedStatus?.rawValue ?? ""] = response.total
            nextPage = !response.list.isEmpty && page * 20 < response.total ? page + 1 : nil
        } catch {
            if current == generation && !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }
}

struct BlessingTasksView: View {
    @StateObject private var viewModel = BlessingTasksViewModel()

    private let tabs: [(BlessingTaskStatus?, String)] = [
        (nil, "全部"),
        (.assigned, "待接单"),
        (.accepted, "已接单"),
        (.inProgress, "进行中"),
        (.completed, "已完成"),
        (.rejected, "已拒绝")
    ]

    var body: some View {
        VStack(spacing: 0) {
            MasterStatusPicker(options: tabs, selection: $viewModel.selectedStatus) {
                viewModel.counts[$0?.rawValue ?? ""]
            }
            taskList
        }
        .background(Color.bgPrimary)
        .workspaceTitle(L10n.text("加持任务"))
        .navigationBarTitleDisplayMode(.large)

        .task(id: viewModel.selectedStatus) { await viewModel.load() }
        .task { await viewModel.loadCounts(tabs.map { $0.0 }) }
        .refreshable { await viewModel.load(); await viewModel.loadCounts(tabs.map { $0.0 }) }
    }

    @ViewBuilder
    private var taskList: some View {
        if viewModel.isLoading && viewModel.tasks.isEmpty {
            LoadingView(fullScreen: true)
        } else if viewModel.tasks.isEmpty {
            EmptyState(icon: "sparkles",
                       title: viewModel.errorMessage == nil ? L10n.text("暂无加持任务") : L10n.text("加载失败"),
                       message: viewModel.errorMessage) {
                Task { await viewModel.load() }
            }
        } else {
            ScrollView {
                LazyVStack(spacing: AppSpacing.md) {
                    ForEach(viewModel.tasks) { task in
                        NavigationLink {
                            BlessingTaskDetailView(taskId: task.id)
                        } label: {
                            taskCard(task)
                        }
                        .buttonStyle(CardPressButtonStyle())
                        .onAppear {
                            if task.id == viewModel.tasks.last?.id, viewModel.errorMessage == nil,
                               let next = viewModel.nextPage {
                                Task { await viewModel.load(page: next) }
                            }
                        }
                    }
                    if viewModel.isLoading {
                        LoadingView(message: L10n.text("加载更多..."))
                    } else if let error = viewModel.errorMessage {
                        Text(error).font(.callout).foregroundStyle(Color.stateError)
                        Button(L10n.text("重试")) { Task { await viewModel.load(page: viewModel.nextPage ?? 1) } }
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.xl)
            }
        }
    }

    private func taskCard(_ task: BlessingTask) -> some View {
        MasterCard(padding: AppSpacing.md) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack {
                    Text(task.taskNo)
                        .font(.cardTitle).foregroundStyle(.textPrimary)
                    Spacer()
                    StatusBadge(status: task.status, kind: .blessing)
                }
                Label(L10n.text("DIY 订单：\(task.diyOrderNo)"), systemImage: "bag")
                    .font(AppTypography.supporting)
                    .foregroundStyle(.textSecondary)
                HStack {
                    Label(DFDateFormatter.friendly(task.assignTime), systemImage: "calendar")
                    Spacer()
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .font(AppTypography.caption).foregroundStyle(.textTertiary)
            }
        }
    }
}

#Preview {
    NavigationStack {
        BlessingTasksView()
    }
    .preferredColorScheme(.dark)
}
