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
    private static let catalog: [(code: String, name: String)] = [
        ("S001", "祈福"), ("S002", "供灯"), ("S003", "上香"), ("S004", "还愿"),
        ("S005", "超度"), ("S006", "开光"), ("S007", "化太岁"), ("S008", "求姻缘"),
        ("S009", "求财运"), ("S010", "求事业"), ("S011", "求风水"), ("S012", "求健康"),
        ("S013", "求学业")
    ]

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
                    ForEach(Self.catalog, id: \.code) { code, name in
                        HStack(spacing: 10) {
                            Toggle(L10n.lookup(name), isOn: Binding(
                                get: { enabled.contains(code) },
                                set: { on in
                                    if on { enabled.insert(code); if prices[code] == nil { prices[code] = "" } }
                                    else { enabled.remove(code) }
                                }
                            ))
                            if enabled.contains(code) {
                                Text("¥").foregroundStyle(Color.textSecondary)
                                TextField(L10n.text("价格"), text: Binding(get: { prices[code] ?? "" }, set: { prices[code] = $0 }))
                                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                    .monospacedDigit().frame(width: 95, height: 44)
                                    .accessibilityLabel(L10n.lookup(name) + L10n.text("价格"))
                            }
                        }.frame(minHeight: 48)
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
