import Foundation

/// The caller owns the local test database and the authenticated session.
/// Never run against a shared environment or a provisioned customer tenant.
@MainActor enum TempleIntegration {
    static func run(_ session: AdminSession) async throws -> [String] {
        guard session.origin.scheme == "http", session.origin.host == "127.0.0.1", session.origin.port == 28080,
              session.role == .temple, session.roles == ["temple_admin"], session.templeID == "T001" else {
            throw AdminIssue("寺院联调仅允许本次本地隔离测试环境")
        }
        var report: [String] = []
        func check(_ label: String, _ exercise: () async throws -> Void) async {
            do { try await exercise(); report.append("PASS " + label) }
            catch { report.append("FAIL " + label + " " + String(describing: type(of: error))) }
        }
        func require(_ pass: Bool) throws { if !pass { throw AdminIssue("联调回读不一致") } }
        func list(_ path: String, _ query: [String:String] = [:]) async throws -> [AdminRecord] {
            let result = try await session.object("GET", path, query: query)
            return try TempleContract.list(result)
        }
        for kind in TempleList.allCases {
            await check("GET " + kind.endpoint) {
                let query = kind.query(temple: session.templeID, page: 1, size: 20, filter: "", rating: 0, search: "")
                let rows = try await list(kind.endpoint, query)
                if let row = rows.first {
                    let key = TempleContract.segment(row.identifier)
                    if kind == .bookings || kind == .blessings || kind == .masters {
                        let detail = try await session.object("GET", kind.endpoint + "/" + key)
                        try require(detail.identifier == row.identifier)
                    }
                    if kind == .bookings {
                        _ = try await list(kind.endpoint + "/" + key + "/status-log")
                        let progress = try await session.object("GET", "/bookings/" + key + "/fulfillment")
                        try require(progress["receipts"] is [AdminRecord] && progress["records"] is [AdminRecord])
                    }
                    if kind == .exceptions { _ = try await list(kind.endpoint + "/" + key) }
                }
            }
        }
        for path in [TempleContract.accounts, TempleContract.accounts + "/candidates", TempleContract.gallery,
                     "/beliefs","/beliefs/directory-tags","/intentions/tags","/service-types"] {
            await check("GET " + path) { _ = try await list(path) }
        }
        await check("GET temple profile") {
            let row = try await session.object("GET", TempleContract.profile)
            try require(row.identifier == session.templeID)
        }
        await check("GET booking report") {
            let row = try await session.object("GET", "/admin/bookings/report", query:["templeId":session.templeID])
            try require((row["revenueStats"] as? AdminRecord)?["contractCents"] is Int)
        }
        for suffix in ["","/report"] {
            await check("GET " + TempleContract.ledger + suffix) {
                let result = try await session.object("GET", TempleContract.ledger + suffix, query: ["mode":"accounting_only"])
                try require(result.firstText("recordMode") == "accounting_only")
                try require(result[suffix.isEmpty ? "settlements" : "groups"] is [AdminRecord])
            }
        }
        await check("POST service, PUT price/slot, GET readback and off-shelf") {
            let root = "/admin/temples/services"
            let catalog = try await list("/service-types")
            let existing = Set(try await list(root).map { $0.firstText("serviceCode") })
            guard let item = catalog.first(where: { !existing.contains($0.firstText("code")) }) else {
                throw AdminIssue("隔离库无可新建服务")
            }
            var draft = ServicePlan()
            draft.code = item.firstText("code")
            draft.price = "28.35"
            draft.appendSlot()
            draft.slots[0].mode = "onsite"
            let created = try await session.object("POST", root, body: draft.payload(create: true))
            try require(!created.identifier.isEmpty)
            let path = root + "/" + TempleContract.segment(created.identifier)
            _ = try await session.request("PUT", path + "/status", body: ["status":"off_shelf"])
            draft.price = "36.28"
            draft.slots[0].capacity = 7
            draft.slots[0].mode = "proxy"
            draft.custom = true
            draft.tags = ["peace"]
            _ = try await session.request("PUT", path, body: draft.payload(create: false))
            let read = try await session.object("GET", path)
            let checked = try ServicePlan(read)
            try require(checked.code == draft.code && checked.slots == draft.slots && checked.tags == draft.tags)
            try require(read.firstText("status") == "off_shelf" && Decimal(string: checked.price) == Decimal(string:"36.28"))
        }
        var createdMaster = ""
        await check("POST master, PUT specialties, GET affiliation readback") {
            let tags = try await list("/beliefs/directory-tags").compactMap(TempleTag.init)
            guard let tag = tags.first(where: { $0.belief == "han_buddhism" && $0.enabled }) else { throw AdminIssue("测试目录为空") }
            var draft = TempleMasterDraft()
            draft.name = "联调法师"
            draft.layName = "测试"
            draft.position = "测试岗位"
            draft.codes = [tag.id]
            let root = TempleList.masters.endpoint
            let payload = try draft.payload(create: true, temple: session.templeID, organization: session.organization, catalog: tags)
            let created = try await session.object("POST", root, body: payload)
            try require(!created.identifier.isEmpty && created.identifier != "M001")
            createdMaster = created.identifier
            let path = root + "/" + TempleContract.segment(createdMaster)
            draft.specialties = ["测试项目"]
            let edited = try draft.payload(create: false, temple: session.templeID, organization: session.organization, catalog: tags)
            _ = try await session.request("PUT", path, body: edited)
            let result = try await session.object("GET", path)
            let checked = TempleMasterDraft(result)
            try require(checked.codes == draft.codes && checked.specialties == draft.specialties)
        }
        if !createdMaster.isEmpty {
            await check("PUT new master schedule, GET version, PUT off, GET readback") {
                let path = "/admin/temples/schedules"
                let query = ["masterCode":createdMaster,"date":"2030-05-12"]
                let current = try await list(path, query)
                try require(current.isEmpty)
                let periods = try TempleContract.schedule(["14:30-15:30","09:00-11:00"])
                var payload: AdminRecord = query
                payload["revision"] = 0
                payload["status"] = "available"
                payload["timeSlots"] = periods
                _ = try await session.request("PUT", path, body: payload)
                let working = try await list(path, query)
                guard let version = working.first?["revision"] as? Int, version > 0 else { throw AdminIssue("缺失排班版本") }
                try require(working.first?["timeSlots"] as? [String] == periods)
                payload["revision"] = version
                payload["status"] = "off"
                payload["timeSlots"] = [String]()
                _ = try await session.request("PUT", path, body: payload)
                let off = try await list(path, query)
                try require(off.first?.firstText("status") == "off" && (off.first?["revision"] as? Int ?? 0) > version)
            }
        }
        return report
    }
}
