//
//  ServiceTagsView.swift
//  MasterApp
//
//  我的服务标签：从平台 13 类固定目录（S001-S013）中选择我提供的服务并定价。
//  两类大师通用；独立执业大师标签即其上架服务。
//

import SwiftUI

struct ServiceTagsView: View {
    // 固定目录（与统一数据字典一致）
    private static let catalog: [(code: String, name: String, detail: String)] = [
        ("S001", "祈福", "为信众祈福消灾，保佑平安"),
        ("S002", "供灯", "佛前供灯续明，破除无明"),
        ("S003", "上香", "敬香供养，心诚则灵"),
        ("S004", "还愿", "还愿酬神，圆满誓约"),
        ("S005", "超度", "超度亡灵，往生净土"),
        ("S006", "开光", "为法器饰品开光，增强灵性"),
        ("S007", "化太岁", "化解太岁，趋吉避凶"),
        ("S008", "求姻缘", "姻缘测算与祈福"),
        ("S009", "求财运", "招财纳福"),
        ("S010", "求事业", "事业顺遂，贵人扶持"),
        ("S011", "求风水", "风水调理，家宅安宁"),
        ("S012", "求健康", "消灾祛病，身心康泰"),
        ("S013", "求学业", "学业有成，金榜题名")
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var prices: [String: String] = [:]
    @State private var original: [String: String]?
    @State private var enabled = Set<String>()
    @State private var saving = false
    @State private var loading = false
    @State private var error: String?
    @State private var saved = false

    private var current: [String: String] { prices.filter { enabled.contains($0.key) } }
    private var changed: Bool { original != nil && original != current }
    private var tags: [MasterServiceTagPayload] {
        enabled.sorted().compactMap { code in
            guard let text = prices[code], let value = Double(text), value.isFinite, value >= 0 else { return nil }
            return MasterServiceTagPayload(serviceCode: code, price: value)
        }
    }

    var body: some View {
        List {
            if loading { ProgressView(L10n.text("正在加载服务与价格")) }
            if let error {
                Text(L10n.lookup(error)).foregroundStyle(Color.stateError)
                if original == nil { Button(L10n.text("重试")) { Task { await load() } } }
            }
            if original != nil {
                Section {
                    ForEach(Self.catalog, id: \.code) { code, name, detail in
                        let layout = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                            : AnyLayout(HStackLayout(spacing: 10))
                        layout {
                            Toggle(isOn: Binding(
                                get: { enabled.contains(code) },
                                set: { on in
                                    if on { enabled.insert(code); if prices[code] == nil { prices[code] = "" } }
                                    else { enabled.remove(code) }
                                }
                            )) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.lookup(name)).font(.headline)
                                    Text(L10n.lookup(detail)).font(.caption).foregroundStyle(Color.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }.accessibilityIdentifier("master.service.\(code)")
                            if enabled.contains(code) {
                                HStack(spacing: 4) {
                                    Text("¥").foregroundStyle(Color.textSecondary)
                                    TextField(L10n.text("价格"), text: Binding(get: { prices[code] ?? "" }, set: { prices[code] = $0 }))
                                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                        .monospacedDigit().frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 88, minHeight: 44)
                                        .accessibilityLabel(L10n.lookup(name) + L10n.text("价格"))
                                        .accessibilityIdentifier("master.price.\(code)")
                                }.transition(.opacity)
                            }
                        }.frame(minHeight: 48)
                            .animation(reduceMotion ? nil : AppMotion.selection, value: enabled.contains(code))
                    }
                } footer: {
                    Text(L10n.lookup(tags.count == enabled.count ? "关闭服务开关并保存，即可下架该服务。" : "请为每项已开启的服务填写不小于零的有效价格。"))
                        .foregroundStyle(tags.count == enabled.count ? Color.textSecondary : Color.stateError)
                }
                .disabled(saving)
                .listRowBackground(Color.bgSecondary)
            }
        }
        .scrollContentBackground(.hidden).background(Color.bgPrimary)
        .workspaceTitle(L10n.text("服务与价格")).navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if #available(iOS 27.0, *) {
                ToolbarItem(placement: .topBarPinnedTrailing) { saveButton }.visibilityPriority(.high)
            } else {
                ToolbarItem(placement: .confirmationAction) { saveButton }
            }
        }
        .alert(L10n.text("服务与价格已保存"), isPresented: $saved) { Button(L10n.text("完成")) {} }
        .task { if original == nil { await load() } }
        .scrollDismissesKeyboard(.interactively)
        .modifier(MasterDraftGuard(changed: changed, saving: saving))
        .sensoryFeedback(.success, trigger: saved) { _, value in value }
    }

    private var saveButton: some View {
        Button(L10n.text("保存")) { Task { await save() } }
            .disabled(!changed || saving || loading || tags.count != enabled.count)
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            let response: MasterServiceTagsResponse = try await APIClient.shared.request(.masterServiceTags)
            for item in response.list { prices[item.serviceCode] = NSDecimalNumber(value: item.price).stringValue }
            original = prices
            enabled = Set(prices.keys)
        } catch { self.error = error.localizedDescription }
    }

    private func save() async {
        guard changed, !saving, !loading, tags.count == enabled.count else { return }
        saving = true
        defer { saving = false }
        do {
            let _: MasterServiceTagsResponse = try await APIClient.shared.request(
                .masterServiceTagsUpdate(MasterServiceTagsUpdateRequest(tags: tags)))
            original = current
            error = nil
            saved = true
        } catch { self.error = error.localizedDescription }
    }
}
