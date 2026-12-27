import SwiftUI

/// Public service catalog; authentication is requested at the booking action.
struct ServicesView: View {
    @State private var services: [ServiceCatalogItem] = []
    @State private var loading = false
    @State private var error: String?
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 16)], spacing: 16) {
                ForEach(services) { item in
                    let type = ServiceType.from(serviceCode: item.code)
                        NavigationLink {
                            if type == .diy { DiyBraceletView() }
                            else { ServiceTempleChooser(code: item.code, title: item.name) }
                        } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                Image(systemName: type?.iconName ?? "building.columns").font(.title2).foregroundStyle(Color.accentDefault)
                                Text(L10n.lookup(item.name)).font(AppTypography.navigation).foregroundStyle(Color.textPrimary)
                                Text(L10n.lookup(item.priceRange)).font(.caption).foregroundStyle(Color.textSecondary)
                            }.frame(maxWidth: .infinity, minHeight: 108, alignment: .leading).padding(16).appCardSurface()
                        }.buttonStyle(CardPressButtonStyle())
                }
            }.padding(16)
            if !loading && error == nil && services.isEmpty { ContentUnavailableView(L10n.text("暂无可预约服务"), systemImage: "calendar") }
            if loading { ProgressView(L10n.text("正在加载服务")) }
            if let error { ContentUnavailableView { Label(L10n.text("服务暂不可用"), systemImage: "wifi.exclamationmark") } description: { Text(L10n.lookup(error)) } actions: { Button(L10n.text("重试")) { Task { await load() } } } }
        }.background(Color.bgPrimary).workspaceTitle(L10n.text("预约服务")).navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .boardVisit(.wish)
            .task { await load() }.refreshable { await load() }
    }
    @MainActor private func load() async {
        loading = true; defer { loading = false }
        do { let result: ServiceCatalogResponse = try await APIClient.shared.request(.serviceTypes); guard !Task.isCancelled else { return }; services = result.list; error = nil }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

/// A new catalog code remains bookable even without custom artwork or an enum case.
struct ServiceTempleChooser: View {
    let code: String
    let title: String
    @State private var temples = [Temple]()
    @State private var next = 1
    @State private var more = false
    @State private var loading = true
    @State private var error: String?
    @State private var catalog = CustomerCatalog()

    var body: some View {
        List {
            Section {
                ForEach(temples) { temple in
                    NavigationLink {
                        ServiceLanding(code: code, title: title, templeID: temple.id, templeName: temple.name)
                    } label: {
                        HStack(spacing: 12) {
                            RemoteImage(urlString: temple.coverImage, placeholderIcon: "building.columns")
                                .frame(width: 64, height: 64).clipShape(.rect(cornerRadius: 12))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(catalog.text(.init(.temple, temple.id), temple.name)).font(.headline)
                                Text(temple.address.isEmpty ? temple.region : temple.address).font(.footnote).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 4)
                    }
                }
                if loading { ProgressView(L10n.text("正在加载寺院")) }
                else if let error {
                    Text(error).foregroundStyle(Color.stateError)
                    Button(L10n.text("重试")) { Task { await load(page: next) } }
                } else if temples.isEmpty {
                    ContentUnavailableView(L10n.text("暂无寺院提供此服务"), systemImage: "building.columns")
                } else if more {
                    Button(L10n.text("加载更多")) { Task { await load(page: next) } }
                }
            } header: { Text(L10n.text("选择办理寺院")) }
        }
        .workspaceTitle(L10n.lookup(title))
        .toolbar(.visible, for: .navigationBar)
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .customerCatalog($catalog, keys: temples.map { .init(.temple, $0.id) })
        .task(id: code) { await load(page: 1) }
        .refreshable { if !loading { await load(page: 1) } }
    }

    private func load(page: Int) async {
        loading = true; error = nil
        defer { loading = false }
        do {
            let data: PageResponse<Temple> = try await APIClient.shared.request(
                .temples(sect: nil, type: nil, serviceCode: code, page: page, size: 20))
            try Task.checkCancellation()
            if page == 1 { temples = [] }
            var seen = Set(temples.map(\.id))
            let batch = data.list.filter { seen.insert($0.id).inserted }
            temples += batch
            next = page + 1
            more = !batch.isEmpty && temples.count < data.total
        } catch { if !Task.isCancelled { self.error = error.localizedDescription; next = page } }
    }
}

struct ServiceLanding: View {
    let code: String
    let title: String
    var templeID: String? = nil
    var templeName = ""
    var date: String? = nil
    var slot: String? = nil
    var mode: String = ""

    var body: some View {
        let type = ServiceType.from(serviceCode: code)
        let resolved = type?.code ?? code
        if resolved.isEmpty { ServicesView() }
        else if type == .diy { DiyBraceletView() }
        else if let templeID, !templeID.isEmpty {
            if let type, date == nil, slot == nil {
                ServiceContainerView(serviceType: type, templeId: templeID, templeName: templeName)
            } else {
                BookingView(templeId: templeID, templeName: templeName, recommendedService: resolved, date: date, slot: slot, mode: mode)
                    .requireAuth(title: L10n.text("登录后预约服务"))
            }
        } else {
            ServiceTempleChooser(code: resolved, title: type?.rawValue ?? title)
        }
    }
}
