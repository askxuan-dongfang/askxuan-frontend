import Foundation
import Combine

/// A trial stays with the logged-in workspace across section changes. Only the
/// test ID and the data used for that trial can be resumed or sent for comparison.
@MainActor final class AgentDraft: ObservableObject {
    @Published private(set) var workspace: AdminRecord = [:]
    @Published private(set) var fields: AdminRecord = [:]
    @Published private(set) var models = [AdminRecord]()
    @Published private(set) var bases = [AdminRecord]()
    @Published private(set) var busy = false
    @Published private(set) var saved = false
    @Published var error = ""
    @Published var question = ""
    @Published var inputs = [String:String]()
    @Published var customInputs: String?
    @Published var photo: String?
    @Published private(set) var skill = ""
    @Published private(set) var kind = "classic"
    @Published private(set) var result: AdminRecord = [:]
    @Published private(set) var live: AdminRecord = [:]
    @Published private(set) var processing = false
    @Published private(set) var trialError = ""
    @Published private(set) var supplements = [AdminRecord]()
    @Published private(set) var evaluation = AdminRecord()
    @Published private(set) var history = [AdminRecord]()
    @Published private(set) var evaluating = false
    @Published private(set) var evaluationError = ""
    private var baseline = AdminRecord()
    private var submitted: Submission?
    private var trialTask: Task<Void,Never>?
    private var evaluationTask: Task<Void,Never>?
    private(set) var comparing = false
    let root = "/ai/admin/agent"

    private struct Submission {
        var body: AdminRecord
        let configuration: AdminRecord
    }

    var revision: Int { workspace["revision"] as? Int ?? 0 }
    var catalog: [AdminRecord] { workspace["catalog"] as? [AdminRecord] ?? [] }
    var enabled: [String] {
        rows("skills").filter { $0["enabled"] as? Bool == true }.map { $0.firstText("code") }
    }
    var topics: [AdminRecord] { workspace["topicCatalog"] as? [AdminRecord] ?? [] }
    var trialStatus: String { result.firstText("status") }
    var pending: Bool { trialStatus == "awaiting_input" }
    var running: Bool { Self.inProgress(result) || Self.inProgress(live) }
    var locked: Bool { pending || processing || running }
    var dirty: Bool { !changes.isEmpty }
    var needsPreview: Bool { dirty || workspace["draftSaved"] as? Bool != true }
    var changes: [String] {
        let groups = [
            ("人设与模型",["name","instruction","model","maxOutputTokens"]),
            ("对话策略",["conversationPolicy"]),
            ("知识与记忆",["knowledgeEnabled","memoryEnabled","webSearchEnabled","knowledgeBaseIds","retrieval"]),
            ("技能与工具",["skills","platformCapabilities"]),
            ("专题报告",["topics"]),("安全与内容限制",["blockedTerms"]),("评测用例",["evaluation"])
        ]
        return groups.compactMap { name,keys in
            keys.contains { !Self.equal(fields[$0],baseline[$0]) } ? L10n.lookup(name) : nil
        }
    }
    static func equal(_ lhs:Any?,_ rhs:Any?) -> Bool {
        let a = (lhs ?? NSNull()) as AnyObject
        return (a as? NSObject)?.isEqual(rhs ?? NSNull()) == true
    }

    func rows(_ key:String) -> [AdminRecord] { fields[key] as? [AdminRecord] ?? [] }
    func skillName(_ code:String) -> String {
        catalog.first { $0.firstText("code") == code }?.firstText("name") ?? code
    }

    func load(_ session:AdminSession, discard:Bool = false) async {
        guard !busy else { return }
        busy = true
        error = ""
        defer { busy = false }
        do {
            let data = try await session.object("GET",root)
            guard var config = data["draft"] as? AdminRecord else { throw AdminIssue("未能读取智能体配置") }
            try Task.checkCancellation()
            if dirty && !discard {
                if revision != data["revision"] as? Int {
                    throw AdminIssue("服务器已有新版本。当前修改已保留，请核对后再重新加载。")
                }
                workspace = data
                return
            }
            var retrieval = config["retrieval"] as? AdminRecord ?? [:]
            if retrieval["candidateCount"] as? Int ?? 0 == 0 { retrieval["candidateCount"] = 12 }
            if retrieval["resultCount"] as? Int ?? 0 == 0 { retrieval["resultCount"] = 5 }
            config["retrieval"] = retrieval
            config["evaluation"] = config["evaluation"] as? [AdminRecord] ?? []
            if !(data["platformCatalog"] is [AdminRecord]) { config.removeValue(forKey:"platformCapabilities") }
            let initial = workspace.isEmpty
            baseline = config
            fields = config
            workspace = data
            if initial { kind = data.firstText("runtimeMode") == "harness" ? "harness" : "classic" }
            if !locked && !enabled.contains(skill) { select(preferredSkill) }
            if discard { saved = false }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    func options(_ session:AdminSession, includeBases:Bool) async {
        do {
            let library = try await session.object("GET","/ai/admin/model-library")
            models = library["list"] as? [AdminRecord] ?? []
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        if includeBases && !Task.isCancelled {
            do {
                let data = try await session.object("GET","/ai/admin/knowledge-bases")
                bases = data["list"] as? [AdminRecord] ?? []
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
    func modelChoices(_ role:String) -> [(id:String,name:String)] {
        models.compactMap { item in
            guard let bindings = item["bindings"] as? [String:String],
                  let id = bindings[role], !id.isEmpty else { return nil }
            return (id,[item.firstText("name","model"),item.firstText("provider")].filter { !$0.isEmpty }.joined(separator:" · "))
        }
    }

    func set(_ key:String,_ value:Any) {
        fields[key] = value
        saved = false
        error = ""
    }

    func save(_ session: AdminSession) async {
        guard !busy, !locked, dirty else { return }
        busy = true
        error = ""
        do {
            _ = try await session.request("PUT",root,body:["revision":revision,"config":fields])
            saved = true
            baseline = fields
            busy = false
            await load(session)
            if !error.isEmpty { error = "保存已成功，请重新加载核对生效配置。" }
        } catch { self.error = error.localizedDescription; busy = false }
    }

    var preferredSkill:String { enabled.contains("general") ? "general" : enabled.first ?? "" }
    func select(_ code:String, mode:String? = nil) {
        guard !locked else { return }
        if let mode { kind = mode }
        skill = code
        if !modes.contains(kind) { kind = workspace.firstText("runtimeMode") == "harness" ? "harness" : "classic" }
        photo = nil
        inputs = [:]
        supplements = []
        customInputs = nil
        submitted = nil
        result = [:]
        live = [:]
        trialError = ""
        for field in allInputs {
            if let value = field["defaultValue"] as? String { inputs[field.firstText("key")] = value }
        }
    }

    func addSkill(_ info:AdminRecord) {
        let code = info.firstText("code")
        guard !code.isEmpty, info.firstText("sourceStatus") != "disabled",
              !rows("skills").contains(where: { $0.firstText("code") == code }) else { return }
        let prompt = info["defaultPrompt"] as? String ?? "你是\(skillName(code))助手。仅解释实际工具结果，资料不足时补问。"
        let use = info["toolAvailable"] as? Bool == true && info["einoSupported"] as? Bool == true
        set("skills",rows("skills") + [["code":code,"prompt":prompt,"enabled":true,"useTool":use]])
    }

    func changeSkill(_ code:String, enable:Bool, remove:Bool = false) {
        var skills = rows("skills")
        guard code != "general" || (enable && !remove),
              let index = skills.firstIndex(where:{ $0.firstText("code") == code }) else { return }
        if enable && catalog.contains(where:{ $0.firstText("code") == code && $0.firstText("sourceStatus") == "disabled" }) {
            error = "源技能已停用，当前无法启用"
            return
        }
        if remove { skills.remove(at:index) } else { skills[index]["enabled"] = enable }
        set("skills",skills)
        if !enable || remove {
            set("evaluation",rows("evaluation").filter { $0.firstText("skillCode") != code })
            if code == skill { select(preferredSkill) }
        }
    }

    var modes:[String] {
        var available = ["harness","classic"]
        if topics.contains(where: { $0.firstText("code") == skill }) { available.append("report") }
        if rows("skills").contains(where: { $0.firstText("code") == skill && $0["useTool"] as? Bool == true }),
           catalog.contains(where: { $0.firstText("code") == skill && $0["einoSupported"] as? Bool == true }) { available.append("eino") }
        return available
    }

    var allInputs:[AdminRecord] {
        let report = kind == "report"
        let policy = rows("topics").first { $0.firstText("code") == skill }
        let mandatory = topics.first { $0.firstText("code") == skill }?["requiredToolCodes"] as? [String] ?? []
        let tools = (policy?["toolCodes"] as? [String] ?? []).filter { !mandatory.contains($0) }
        let required = policy?["requiredFields"] as? [String] ?? []
        var inputs = [AdminRecord]()
        for code in [skill] + (report ? tools : []) {
            let schema = catalog.first { $0.firstText("code") == code }?["inputSchema"] as? AdminRecord
            for var field in schema?["fields"] as? [AdminRecord] ?? [] {
                let key = field.firstText("key")
                guard !key.isEmpty, !inputs.contains(where: { $0.firstText("key") == key }) else { continue }
                if report {
                    field["required"] = (code == skill && field["required"] as? Bool == true) || required.contains(key)
                    if code != skill { field.removeValue(forKey:"requiredWhen") }
                }
                inputs.append(field)
            }
        }
        let extras = report ? (policy?["additionalFields"] as? [AdminRecord] ?? []) : []
        for field in extras + supplements where !field.firstText("key").isEmpty {
            if let i = inputs.firstIndex(where: { $0.firstText("key") == field.firstText("key") }) { inputs[i] = field }
            else { inputs.append(field) }
        }
        return inputs
    }

    func matches(_ rule:Any?) -> Bool {
        guard let rule = rule as? AdminRecord, let key = rule["key"] as? String else { return false }
        return inputs[key] == rule.firstText("value")
    }

    var visibleInputs:[AdminRecord] {
        allInputs.filter { !($0["visibleWhen"] is AdminRecord) || matches($0["visibleWhen"]) }
    }

    func entered() throws -> AdminRecord {
        if let customInputs {
            guard let data = try? JSONSerialization.jsonObject(with:Data(customInputs.utf8)) as? AdminRecord else {
                throw AdminIssue("请填写有效的资料对象")
            }
            return data
        }
        var values:AdminRecord = [:]
        for field in visibleInputs {
            let key = field.firstText("key")
            let value = (inputs[key] ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
            if !value.isEmpty { values[key] = value }
        }
        return values
    }

    static func inProgress(_ run:AdminRecord) -> Bool {
        ["running","pending","queued"].contains(run.firstText("status"))
    }
    var current:Bool {
        guard let submission = submitted, let actual = try? entered() else { return false }
        let body = submission.body
        return body["revision"] as? Int == revision && body.firstText("skillCode") == skill &&
            body.firstText("kind") == kind && body.firstText("question") == question.trimmingCharacters(in:.whitespacesAndNewlines) &&
            (body["image"] as? String) == photo && Self.equal(body["inputs"],actual) && Self.equal(submission.configuration,fields)
    }
    var canCompare:Bool {
        current && !locked && trialStatus == "completed" && result.firstText("source") == "preview" &&
        (workspace["activeVersion"] as? Int ?? 0) > 0
    }
    var canAddExample:Bool {
        current && !locked && trialStatus == "completed" && result.firstText("clarification").isEmpty &&
        kind != "report" && rows("evaluation").count < 100
    }

    func trialBody() throws -> AdminRecord {
        let content = question.trimmingCharacters(in:.whitespacesAndNewlines)
        guard enabled.contains(skill) else { throw AdminIssue("请选择已启用的技能") }
        guard !content.isEmpty || kind == "report" else { throw AdminIssue("请填写测试问题") }
        var body:AdminRecord = ["skillCode":skill,"question":content,"revision":revision,"kind":kind,"inputs":try entered()]
        if let photo, kind == "report" && skill == "face_palm" { body["image"] = photo }
        return body
    }

    enum Action { case start, compare, resume, refresh, stop }

    func operate(_ action:Action, session:AdminSession) {
        if action == .compare && !canCompare { return }
        if action == .stop || action == .refresh {
            guard pending || running else { return }
            trialTask?.cancel()
        } else if processing || busy { return }
        trialError = ""
        processing = true
        trialTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            defer { if !Task.isCancelled { self.processing = false } }
            do { try await self.perform(action,session) }
            catch { if !Task.isCancelled { self.trialError = error.localizedDescription } }
        }
    }

    private func perform(_ action:Action, _ session:AdminSession) async throws {
        let endpoint = root + "/debug"
        switch action {
        case .start:
            guard !pending && !running else { return }
            let body = try trialBody()
            var request = body
            if needsPreview { request["preview"] = fields }
            let snapshot = Submission(body:body,configuration:fields)
            let response = try await session.object("POST",endpoint,body:request)
            try Task.checkCancellation()
            submitted = snapshot
            live = [:]
            comparing = false
            receive(response)
        case .compare:
            guard let submission = submitted, current, trialStatus == "completed",
                  result.firstText("source") == "preview", (workspace["activeVersion"] as? Int ?? 0) > 0 else { return }
            var request = submission.body
            request["useLive"] = true
            let response = try await session.object("POST",endpoint,body:request)
            try Task.checkCancellation()
            comparing = true
            receive(response)
        case .resume:
            guard pending, !result.identifier.isEmpty, !result.firstText("interruptId").isEmpty else { return }
            let values = try entered()
            _ = try await session.request("POST",endpoint+"/"+result.identifier+"/resume",
                                          body:["interruptId":result.firstText("interruptId"),"inputs":values])
            try Task.checkCancellation()
            submitted?.body["inputs"] = values
            result["status"] = "running"
            comparing = false
        case .stop, .refresh:
            let id = (comparing ? live : result).identifier
            guard !id.isEmpty else { return }
            if action == .stop { _ = try await session.request("POST",endpoint+"/"+id+"/cancel") }
            let response = try await session.object("GET",endpoint+"/"+id)
            try Task.checkCancellation()
            receive(response)
        }
        var remaining = 120
        while running {
            let id = (comparing ? live : result).identifier
            guard !id.isEmpty, remaining > 0 else { throw AdminIssue("任务仍在处理，可重新获取状态，无需再次提交。") }
            remaining -= 1
            try await Task.sleep(for:.milliseconds(600))
            let response = try await session.object("GET",endpoint+"/"+id)
            try Task.checkCancellation()
            receive(response)
        }
        if comparing && live.firstText("status") == "awaiting_input" {
            _ = try await session.request("POST",endpoint+"/"+live.identifier+"/cancel")
            live["status"] = "cancelled"
            live["error"] = "线上版本需要更多资料，请补充后再对照。"
        }
    }

    private func receive(_ response: AdminRecord) {
        if comparing { live = response; return }
        result = response
        for field in response["clarificationFields"] as? [AdminRecord] ?? [] {
            let key = field.firstText("key")
            if let index = supplements.firstIndex(where:{ $0.firstText("key") == key }) { supplements[index] = field }
            else { supplements.append(field) }
        }
    }

    func useCase(_ row:AdminRecord) {
        guard !locked else { return }
        select(row.firstText("skillCode"),mode:workspace.firstText("runtimeMode") == "harness" ? "harness" : "classic")
        question = row.firstText("question")
        let data = row["inputs"] as? AdminRecord ?? [:]
        if let text = data as? [String:String], Set(text.keys).isSubset(of:allInputs.map { $0.firstText("key") }) {
            inputs = text
            if let value = try? entered(), Self.equal(value,data) { return }
        }
        customInputs = Self.pretty(data)
    }

    nonisolated static func pretty(_ data:AdminRecord) -> String {
        guard let json = try? JSONSerialization.data(withJSONObject:data,options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]) else { return "{}" }
        return String(decoding:json,as:UTF8.self)
    }

    func stopMonitoring() {
        trialTask?.cancel()
        evaluationTask?.cancel()
    }

    func evaluationHistory(_ session:AdminSession) async {
        do {
            let page = try await session.object("GET",root+"/evaluations")
            try Task.checkCancellation()
            history = page["list"] as? [AdminRecord] ?? []
            if !evaluating, let active = history.first(where:Self.inProgress) { monitor(active,session) }
        } catch { if !Task.isCancelled { evaluationError = error.localizedDescription } }
    }

    func evaluate(_ session:AdminSession) async {
        guard !evaluating && !busy && !rows("evaluation").isEmpty else { return }
        evaluating = true
        evaluationError = ""
        var body:AdminRecord = ["revision":revision]
        let covered = rows("evaluation").filter { $0["expectInvalid"] as? Bool != true }.map { $0.firstText("skillCode") }
        if needsPreview || !Set(enabled).isSubset(of:covered) { body["preview"] = fields }
        do {
            let item = try await session.object("POST",root+"/evaluations",body:body)
            monitor(item,session)
        } catch { evaluating = false; evaluationError = error.localizedDescription }
    }

    func monitor(_ item:AdminRecord,_ session:AdminSession) {
        evaluationTask?.cancel()
        evaluation = item
        evaluating = true
        evaluationError = ""
        evaluationTask = Task {
            defer { if !Task.isCancelled { self.evaluating = false } }
            do {
                var polls = 0
                repeat {
                    if polls > 0 { try await Task.sleep(for:.milliseconds(1500)) }
                    let data = try await session.object("GET",root+"/evaluations/"+item.identifier)
                    try Task.checkCancellation()
                    self.evaluation = data
                    polls += 1
                } while Self.inProgress(evaluation) && polls < 160
                if Self.inProgress(evaluation) { throw AdminIssue("评测仍在执行，请重新获取状态。") }
                let page = try await session.object("GET",root+"/evaluations")
                self.history = page["list"] as? [AdminRecord] ?? []
            } catch { if !Task.isCancelled { self.evaluationError = error.localizedDescription } }
        }
    }
}

struct EvaluationSample: Identifiable {
    let id: String
    var name: String
    var skill: String
    var question: String
    var data: String
    var minimum: Int
    var includes: String
    var excludes: String
    var invalid: Bool

    init(skill:String,question:String = "",inputs:AdminRecord = [:]) {
        id = UUID().uuidString
        name = ""
        self.skill = skill
        self.question = question
        data = AgentDraft.pretty(inputs)
        minimum = 20
        includes = ""
        excludes = ""
        invalid = false
    }

    init(_ row:AdminRecord) {
        id = row.firstText("id")
        name = row.firstText("name")
        skill = row.firstText("skillCode")
        question = row.firstText("question")
        data = AgentDraft.pretty(row["inputs"] as? AdminRecord ?? [:])
        minimum = row["minChars"] as? Int ?? 20
        includes = (row["contains"] as? [String] ?? []).joined(separator:"\n")
        excludes = (row["excludes"] as? [String] ?? []).joined(separator:"\n")
        invalid = row["expectInvalid"] as? Bool == true
    }

    func record() throws -> AdminRecord {
        let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
        let topic = question.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !title.isEmpty, !skill.isEmpty, !topic.isEmpty else { throw AdminIssue("请填写名称、技能和问题") }
        guard let inputs = try? JSONSerialization.jsonObject(with:Data(data.utf8)) as? AdminRecord else {
            throw AdminIssue("测试资料需要是 JSON 对象，例如 {}")
        }
        guard invalid || minimum >= 20 else { throw AdminIssue("正常回答至少检查 20 字") }
        func terms(_ value:String) throws -> [String] {
            let items = value.split(separator:"\n").map { $0.trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
            guard items.count <= 12, items.allSatisfy({ $0.utf8.count <= 200 }) else {
                throw AdminIssue("每组不超过 12 条断言，每条最多 200 字节")
            }
            return items
        }
        return ["id":id,"name":title,"skillCode":skill,"question":topic,"inputs":inputs,
                "minChars":minimum,"contains":try terms(includes),"excludes":try terms(excludes),"expectInvalid":invalid]
    }
}
