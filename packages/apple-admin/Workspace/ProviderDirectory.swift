import Foundation

/// Region assignment and tradition links have independent permissions and writes.
struct ProviderDirectory {
    enum Field: String, Identifiable {
        case region, traditions
        var id: String { rawValue }
        var title: String { L10n.lookup(self == .region ? "设置地区" : "设置宗派 / 信俗标签") }
        var source: String {
            self == .region ? "/admin/platform/regions" : "/admin/platform/beliefs/directory-tags"
        }
    }
    struct Choice: Identifiable {
        let id: String
        let name: String
        let historical: Bool
    }

    let field: Field
    let endpoint: String
    let fallback: String
    let choices: [Choice]
    let initial: [String]
    var selected: [String]
    var dirty: Bool { Set(initial) != Set(selected) }
    var removal: Bool { !initial.isEmpty && selected.isEmpty }

    init(field: Field, kind: String, id: String, provider: AdminRecord, list: [AdminRecord], assignment: [String]) {
        self.field = field
        endpoint = field.source + "/providers/" + kind + "/" + id
        let region = provider.firstText("regionCode")
        let inherit = provider["regionInherited"] as? Bool == true
        fallback = kind == "master" && provider.firstText("manageBy") == "temple" ? "跟随所属寺院" : "未设置"
        let codes = field == .region ? (inherit || region.isEmpty ? [] : [region]) : assignment
        selected = codes
        initial = codes

        func normalized(_ code: String) -> String { code == "taoism" ? "daoism" : code }
        let belief = normalized(provider.firstText("beliefCode"))
        var rows: [Choice] = []
        for entry in list {
            let code = entry.firstText("code")
            guard !code.isEmpty else { continue }
            var historical = entry.firstText("status") != "enabled"
            if field == .traditions {
                guard entry.firstText("group") == "tradition" else { continue }
                if !belief.isEmpty && normalized(entry.firstText("beliefCode")) != belief { historical = true }
                if historical && !codes.contains(code) { continue }
            }
            rows.append(Choice(id: code, name: entry.firstText("name","code"), historical: historical))
        }
        for code in codes where !rows.contains(where: { $0.id == code }) {
            rows.append(Choice(id: code, name: code, historical: true))
        }
        choices = rows
    }

    mutating func choose(_ code: String) {
        if field == .region {
            if code.isEmpty { selected = [] }
            else if choices.contains(where: { $0.id == code && !$0.historical }) { selected = [code] }
        } else if selected.contains(code) {
            selected.removeAll { $0 == code }
        } else if selected.count < 12 && choices.contains(where: { $0.id == code }) {
            selected.append(code)
        }
    }

    var body: AdminRecord {
        if field == .region { return ["regionCode":selected.first ?? ""] }
        return ["codes":selected]
    }
}
