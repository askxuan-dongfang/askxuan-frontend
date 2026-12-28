import Foundation

/// Keys are qualified because different catalogs may use the same numeric ID.
struct CustomerCatalog {
    enum Kind: String, Hashable {
        case product = "shop-product", points = "points-product", campaign = "reward-campaign", prize = "reward-prize"
        case temple, master, service = "temple-service", design = "diy-design", material = "diy-material", belief

        var requiresCustomer: Bool { self == .points || self == .campaign || self == .prize }
    }

    struct Key: Hashable {
        let kind: Kind
        let id: String
        init(_ kind: Kind, _ id: some CustomStringConvertible) {
            self.kind = kind
            self.id = String(describing: id)
        }
        var qualified: String { "\(kind.rawValue):\(id)" }
    }

    typealias Snapshot = [String: Translation]
    struct Translation: Codable, Hashable {
        let fields: [String: String]
        let transactionReady: Bool?
        let revision: String?

        func text(_ field: String) -> String? {
            guard let text = fields[field], !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return text
        }

        var reviewedRevision: String? {
            guard transactionReady == true, text("title") != nil, let revision,
                  !revision.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return revision
        }
    }

    struct Response: Decodable { let items: [String: Translation] }
    private(set) var items: [Key: Translation] = [:]

    static func batches(_ keys: [Key]) -> [[Key]] {
        let valid = Set(keys.filter { !$0.id.isEmpty && $0.id != "0" })
        let groups = Dictionary(grouping: valid, by: \.kind)
        return groups.keys.sorted { $0.rawValue < $1.rawValue }.flatMap { kind -> [[Key]] in
            let group = (groups[kind] ?? []).sorted { $0.id < $1.id }
            return stride(from: 0, to: group.count, by: 50).map { Array(group[$0..<min($0+50, group.count)]) }
        }
    }

    mutating func include(_ response: Response, requested: [Key]) {
        for key in requested { items[key] = response.items[key.id] }
    }

    /// Reject the entire English selection if any term has not been reviewed.
    func revisions(for keys: [Key]) -> [String: String]? {
        guard !keys.isEmpty, Set(keys).count <= 100 else { return nil }
        var revisions = [String: String]()
        for key in keys {
            guard let revision = items[key]?.reviewedRevision else { return nil }
            revisions[key.qualified] = revision
        }
        return revisions
    }
}
