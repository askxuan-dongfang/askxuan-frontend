import Foundation

enum TempleList: String, CaseIterable {
    case masters = "/masters", bookings = "/bookings", blessings = "/blessing-tasks"
    case journeys = "/fulfillment", exceptions = "/exceptions", reviews = "/reviews"

    var endpoint: String {
        switch self {
        case .masters, .blessings, .exceptions: return "/admin/temples" + rawValue
        case .bookings, .reviews: return "/admin" + rawValue
        case .journeys: return "/bookings/journeys"
        }
    }

    var filters: [String] {
        switch self {
        case .masters: return OperationsCatalog.published
        case .bookings: return OperationsCatalog.appointments
        case .blessings: return ["dispatched","assigned","accepted","in_progress","completed","rejected"]
        case .journeys: return ["pending","confirmed","in_progress","revision","receipt","archive"]
        case .reviews: return ["normal","hidden"]
        case .exceptions: return []
        }
    }

    var fixedSize: Bool { self == .journeys || self == .exceptions }

    func query(temple: String, page: Int, size: Int, filter: String, rating: Int, search: String) -> [String:String] {
        var result = ["page": String(page)]
        if !fixedSize { result["size"] = String(size) }
        if self == .bookings || self == .masters { result["templeId"] = temple }
        if self == .reviews {
            result["targetType"] = "booking"
            if rating > 0 { result["rating"] = String(rating) }
        }
        if self == .journeys {
            result["filter"] = filter.isEmpty ? "all" : filter
            result["q"] = search.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if !filter.isEmpty {
            result["status"] = filter
        }
        return result
    }
}

enum TempleContract {
    static let accounts = "/auth/onboarding/managed"
    static let ledger = "/finance/records/temple"
    static let gallery = "/admin/temples/images"
    static let profile = "/admin/temples/info"
    static let beliefs = ["han_buddhism", "tibetan_buddhism", "theravada_buddhism", "daoism", "folk"]

    static func segment(_ raw: String) -> String {
        raw.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
    }

    static func list(_ response: AdminRecord) throws -> [AdminRecord] {
        guard let rows = response["list"] as? [AdminRecord] else { throw AdminIssue("列表数据不完整，请刷新") }
        return rows
    }

    static func pictures(_ value: Any?) -> [String] {
        if let array = value as? [String] { return array }
        guard let string = value as? String else { return [] }
        return (try? JSONDecoder().decode([String].self, from: Data(string.utf8))) ?? []
    }

    static func exceptionKey(_ kind: String, _ raw: String) -> String? {
        let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ["booking","blessing"].contains(kind),
              id.range(of: #"^[A-Za-z0-9_-]{1,64}$"#, options: .regularExpression) != nil else { return nil }
        return kind + ":" + id
    }

    static func accountChange(_ entry: AdminRecord) -> String? {
        switch entry.firstText("status") {
        case "pending", "activated": return "revoke"
        case "revoked": return entry["platformDisabled"] as? Bool == true ? nil : "restore"
        default: return nil
        }
    }

    static func invite(master: String, candidates: [AdminRecord], username: String, email: String) throws -> AdminRecord {
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !master.isEmpty, candidates.contains(where: { $0.firstText("code") == master }) else {
            throw AdminIssue("请选择已认证、尚未分配账号的本寺法师")
        }
        guard name.range(of: #"^[a-z][a-z0-9_]{3,31}$"#, options: .regularExpression) != nil else {
            throw AdminIssue("用户名应为 4–32 位小写字母、数字或下划线，以字母开头")
        }
        guard address.utf8.count <= 254, address.range(of: #"^[^\s@]+@[^\s@]+$"#, options: .regularExpression) != nil else {
            throw AdminIssue("请填写法师本人的有效邮箱")
        }
        return ["masterCode": master, "username": name, "email": address]
    }

    static func canSimulate(mode: String, admin: Bool, wallet: AdminRecord, entry: AdminRecord) -> Bool {
        admin && mode == "demo" && wallet.firstText("recordMode") == "demo" &&
        wallet["withdrawEnabled"] as? Bool == true && ["pending", "confirmed"].contains(entry.firstText("status")) &&
        (entry["id"] as? Int ?? 0) > 0
    }

    static func schedule(_ periods: [String]) throws -> [String] {
        guard periods.count <= 12 else { throw AdminIssue("每天最多安排 12 个时段") }
        let sorted = periods.sorted()
        var last = ""
        for period in sorted {
            let pair = period.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
            guard pair.count == 2, pair.allSatisfy({ $0.range(of: #"^(?:[01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil }),
                  pair[0] < pair[1] else { throw AdminIssue("请检查开始和结束时间") }
            guard pair[0] >= last else { throw AdminIssue("排班时段不能重叠") }
            last = pair[1]
        }
        return sorted
    }
}

struct TempleMasterDraft: Equatable {
    var name = ""
    var layName = ""
    var position = ""
    var avatar = ""
    var sect = ""
    var belief = "han_buddhism"
    var codes: [String] = []
    var specialties: [String] = []

    init() {}
    init(_ row: AdminRecord) {
        name = row.firstText("dharmaName")
        layName = row.firstText("layName")
        position = row.firstText("position")
        avatar = row.firstText("avatar")
        sect = row.firstText("sect")
        belief = row.firstText("beliefCode") == "taoism" ? "daoism" : row.firstText("beliefCode")
        codes = row["traditionCodes"] as? [String] ?? []
        specialties = row["specialties"] as? [String] ?? []
    }

    func payload(create: Bool, temple: String, organization: String, catalog: [TempleTag]) throws -> AdminRecord {
        var result: AdminRecord = ["sect": sect, "avatar": avatar, "specialties": specialties]
        for (key, value) in [("dharmaName",name), ("layName",layName), ("position",position)] {
            let field = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !field.isEmpty else { throw AdminIssue("请填写" + AdminDisplay.label(key)) }
            result[key] = field
        }
        // Existing affiliations can only be changed from the platform directory.
        guard create else { return result }
        guard !temple.isEmpty, TempleContract.beliefs.contains(belief) else { throw AdminIssue("请核对当前机构与主信仰") }
        guard (1...12).contains(codes.count), Set(codes).count == codes.count,
              codes.allSatisfy({ code in catalog.contains { $0.id == code && $0.enabled && $0.belief == belief } }) else {
            throw AdminIssue("请核对所选宗派或信俗，至少选择一项")
        }
        result["templeId"] = temple
        result["templeName"] = organization
        result["beliefCode"] = belief
        result["type"] = AdminDisplay.values[belief] ?? belief
        result["traditionCodes"] = codes
        return result
    }
}

struct TempleProgressDraft {
    struct File: Identifiable, Equatable {
        let id: String
        let name: String
    }
    var text = "" { didSet { if text != oldValue { requestID = UUID() } } }
    var files: [File] = [] { didSet { if files != oldValue { requestID = UUID() } } }
    private(set) var requestID = UUID()

    func payload(receipt: Bool) throws -> AdminRecord {
        let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ((receipt ? 5 : 2)...2000).contains(note.unicodeScalars.count) else {
            throw AdminIssue(receipt ? "请填写 5–2000 字执行说明" : "请填写 2–2000 字进展")
        }
        let ids = files.map(\.id)
        guard ids.count <= 8, !ids.contains(""), Set(ids).count == ids.count else { throw AdminIssue("最多上传 8 个不同的凭证") }
        if receipt {
            guard !ids.isEmpty else { throw AdminIssue("提交回执至少需要 1 个图片或视频凭证") }
            return ["summary": note, "fileIds": ids]
        }
        return ["content": note, "id": requestID.uuidString, "fileIds": ids]
    }
}

struct TempleTag: Identifiable {
    let id: String
    let title: String
    let belief: String
    let enabled: Bool
    init?(_ row: [String: Any]) {
        guard row["group"] as? String == "tradition", let code = row["code"] as? String else { return nil }
        id = code
        title = row["name"] as? String ?? code
        let parent = row["beliefCode"] as? String ?? ""
        belief = parent == "taoism" ? "daoism" : parent
        enabled = row["status"] as? String == "enabled"
    }
}

struct TempleReportData {
    let settlements: Bool
    let stats: AdminRecord
    let trend: [AdminRecord]
    let services: [AdminRecord]
    let ranking: [AdminRecord]
    let groups: [AdminRecord]
    static let sources = ["booking":"预约服务","diy":"DIY 加持","diy_order":"DIY 加持","consultation":"即时咨询","":"历史汇总"]
    static let statuses = ["pending":"待确认结算","confirmed":"已确认结算","paid":"账面已结算"]

    init(_ row: AdminRecord, settlements: Bool) throws {
        self.settlements = settlements
        if settlements {
            guard let groups = row["groups"] as? [AdminRecord],
                  groups.allSatisfy({ entry in ["grossCents","commissionCents","netCents","count"].allSatisfy { entry[$0] is Int } })
            else { throw AdminIssue("结算报表格式不完整") }
            self.groups = groups
            stats = [:]
            trend = []
            services = []
            ranking = []
        } else {
            guard let stats = row["revenueStats"] as? AdminRecord,
                  ["contractCents","templeCents","masterCents","bookingCount","completedCount"].allSatisfy({ stats[$0] is Int }),
                  let trend = row["bookingTrend"] as? [AdminRecord],
                  trend.allSatisfy({ $0["contractCents"] is Int && $0["bookings"] is Int && $0["date"] is String }),
                  let services = row["serviceDistribution"] as? [AdminRecord],
                  services.allSatisfy({ $0["count"] is Int }),
                  let ranking = row["masterRanking"] as? [AdminRecord],
                  ranking.allSatisfy({ $0["masterCents"] is Int })
            else { throw AdminIssue("经营报表返回的数据结构不完整") }
            self.stats = stats
            self.trend = trend
            self.services = services
            self.ranking = ranking
            groups = []
        }
    }

    func csv(organization: String, query: [String:String]) -> Data {
        func yuan(_ row: AdminRecord, _ field: String) -> String {
            guard let value = row[field] as? Int else { return "" }
            let number = value.magnitude
            return (value < 0 ? "-" : "") + String(number / 100) + "." + String(format: "%02d", Int(number % 100))
        }
        func safe(_ field: String) -> String {
            let protect = field.trimmingCharacters(in: .whitespacesAndNewlines).first.map { "=+-@".contains($0) } ?? false
            return "\"" + (protect ? "'" : "") + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var rows = [["寺院",organization],["开始日期",query["startTime"] ?? "全部"],["结束日期",query["endTime"] ?? "全部"]]
        if settlements {
            rows += [["口径","本寺院结算账本，账面已结不代表银行到账"],["账本",query["mode"] ?? ""],
                     ["来源","状态","笔数","寺院分配金额（元）","平台费用（元）","寺院应结金额（元）"]]
            for group in groups {
                let source = group.firstText("sourceType")
                let state = group.firstText("status")
                rows.append([Self.sources[source] ?? source, Self.statuses[state] ?? state, group.firstText("count"),
                             yuan(group, "grossCents"),yuan(group,"commissionCents"),yuan(group,"netCents")])
            }
        } else {
            rows += [["口径","已支付且未取消预约的合同金额，与用户实付和银行到账金额分别统计"],
                     ["预约数",stats.firstText("bookingCount")],["预约合同总额（元）",yuan(stats,"contractCents")],
                     ["寺院服务费与随喜（元）",yuan(stats,"templeCents")],["法师执行费（元）",yuan(stats,"masterCents")],
                     ["已完成数",stats.firstText("completedCount")],[],["创建日期","有效预约数","合同金额（元）"]]
            rows += trend.map { [$0.firstText("date"),$0.firstText("bookings"),yuan($0,"contractCents")] }
        }
        return Data(("\u{FEFF}" + rows.map { $0.map(safe).joined(separator: ",") }.joined(separator: "\r\n")).utf8)
    }
}
