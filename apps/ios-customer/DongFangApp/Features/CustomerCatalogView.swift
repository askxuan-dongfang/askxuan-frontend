import SwiftUI

extension CustomerCatalog {
    static var english: Bool { L10n.store.resolved == "en" }
    static var unavailable: String { L10n.text("此项的英文交易说明尚未审核，暂不能使用英文办理。") }

    func text(_ key: Key, _ source: String, field: String = "title") -> String {
        guard Self.english else { return L10n.lookup(source) }
        return items[key]?.text(field) ?? (source.isEmpty ? "" : source + " (Original)")
    }

    func blocked(_ keys: [Key]) -> Bool { Self.english && revisions(for: keys) == nil }
    func checkout(_ keys: [Key]) -> [String: String]? { Self.english ? revisions(for: keys) : nil }
}

struct CatalogNotice: View {
    var body: some View {
        Label(CustomerCatalog.unavailable, systemImage: "info.circle")
            .font(.footnote).foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("catalog.review-required")
    }
}

private struct CatalogQuery: Equatable {
    let keys: [CustomerCatalog.Key]
    let revision: Int
}

extension View {
    /// Keep translations local to the screen. Chinese screens do not read or send a translation revision.
    func customerCatalog(_ catalog: Binding<CustomerCatalog>, keys: [CustomerCatalog.Key], refresh: Int = 0) -> some View {
        let query = CatalogQuery(keys: CustomerCatalog.english ? keys : [], revision: refresh)
        return task(id: query) {
            var next = CustomerCatalog()
            catalog.wrappedValue = next
            for batch in CustomerCatalog.batches(query.keys) {
                guard !Task.isCancelled, let kind = batch.first?.kind else { return }
                // An unavailable translation falls back to the source. It never enables checkout.
                if let response: CustomerCatalog.Response = try? await APIClient.shared.request(.catalogTranslations(kind, batch.map(\.id))) {
                    next.include(response, requested: batch)
                }
            }
            if !Task.isCancelled { catalog.wrappedValue = next }
        }
    }
}

struct CatalogTerms: View {
    let terms: CustomerCatalog.Translation?
    var accepted = false

    var body: some View {
        if let terms, terms.text("description") != nil || terms.text("rules") != nil {
            DisclosureGroup(accepted ? L10n.text("下单时确认的英文说明") : L10n.text("商品说明")) {
                if let description = terms.text("description") { Text(description) }
                if let rules = terms.text("rules") { Text(rules) }
            }.font(.footnote)
        }
    }
}
