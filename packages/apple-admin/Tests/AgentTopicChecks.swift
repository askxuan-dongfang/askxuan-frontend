import Foundation

// cd packages/apple-admin
// swiftc ../localization/native/AppLanguage.swift Identity/Admin{Directory.generated,Access,Session}.swift \
//   Workspace/{AdminDisplay,ResourceCatalog,AgentDraft,AgentTopics}.swift Tests/AgentTopicChecks.swift -o "$TMPDIR/agent-topics"
// "$TMPDIR/agent-topics"
// No upstream server. Exercises the editor through the same load, preview, save,
// reload and reset operations as the native workspace.
private final class TopicTransport: URLProtocol {
    static let main: AdminRecord = [
        "code":"main", "title":"合成专题", "requiredToolCodes":["base"],
        "chapters":["依据","分析","建议"]
    ]
    static let other: AdminRecord = [
        "code":"other", "title":"另一专题", "requiredToolCodes":[String](),
        "chapters":["概述","过程","小结"]
    ]
    static let skills: [AdminRecord] = [
        ["code":"general","enabled":true,"useTool":false],
        ["code":"main","enabled":true,"useTool":false],
        ["code":"base","enabled":true,"useTool":true],
        ["code":"other","enabled":true,"useTool":true],
        ["code":"disabled","enabled":false,"useTool":true],
        ["code":"stopped","enabled":true,"useTool":true],
        ["code":"blocked","enabled":true,"useTool":false],
        ["code":"unsupported","enabled":true,"useTool":true]
    ]
    static var catalog: [AdminRecord] {
        skills.map { skill in
            let code = skill.firstText("code")
            var fields = [AdminRecord]()
            switch code {
            case "main":
                fields = [["key":"subject","label":"主题","required":true],
                          ["key":"date","requiredWhen":["key":"type","value":"dated"]]]
            case "base":
                fields = [["key":"privateToBase","required":true]]
            case "other":
                fields = [["key":"subject","label":"重复资料"],["key":"event","required":true],
                          ["key":"choice","requiredWhen":["key":"event","value":"a"]]]
            default: break
            }
            return ["code":code, "name":code, "sourceStatus":code == "stopped" ? "disabled":"enabled",
                    "toolAvailable":code != "general", "einoSupported":code != "unsupported", "inputSchema":["fields":fields]]
        }
    }
    static var configuration: AdminRecord = ["skills":skills,"knowledgeEnabled":true,
                                             "knowledgeBaseIds":["on","off"],"evaluation":[]]
    static var savedRevision: Int?
    static var version = 14
    static var preview: AdminRecord?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, url.host == "fixture.invalid" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let path = url.path
        let method = request.httpMethod ?? "GET"
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var chunk = [UInt8](repeating:0,count:2048)
            while true {
                let size = stream.read(&chunk, maxLength:2048)
                if size <= 0 { break }
                body.append(contentsOf:chunk.prefix(size))
            }
        }
        let payload = (try? JSONSerialization.jsonObject(with:body)) as? AdminRecord ?? [:]
        let result: AdminRecord
        switch (method,path) {
        case ("GET","/api/v1/ai/admin/agent"):
            result = ["draft":Self.configuration, "revision":Self.version, "draftSaved":true,
                      "catalog":Self.catalog, "topicCatalog":[Self.main,Self.other]]
        case ("GET","/api/v1/ai/admin/model-library"):
            result = ["list":[AdminRecord]()]
        case ("GET","/api/v1/ai/admin/knowledge-bases"):
            result = ["list":[["id":"on","name":"启用知识库","enabled":true] as AdminRecord,
                              ["id":"off","name":"停用知识库","enabled":false] as AdminRecord,
                              ["id":"outside","name":"未绑定知识库","enabled":true] as AdminRecord]]
        case ("POST","/api/v1/ai/admin/agent/debug"):
            Self.preview = payload
            result = ["id":"trial","status":"completed","kind":"report","result":"合成测试","source":"preview"]
        case ("PUT","/api/v1/ai/admin/agent"):
            Self.configuration = payload["config"] as? AdminRecord ?? [:]
            Self.savedRevision = payload["revision"] as? Int
            Self.version += 1
            result = ["success":true]
        default: preconditionFailure("Unrecognized fixture path")
        }
        let bytes = try! JSONSerialization.data(withJSONObject:["code":0,"data":result])
        client?.urlProtocol(self, didReceive:HTTPURLResponse(url:url,statusCode:200,httpVersion:nil,
                                                            headerFields:["Content-Type":"application/json"])!,
                            cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self, didLoad:bytes)
        client?.urlProtocolDidFinishLoading(self)
    }
}

@main @MainActor struct AgentTopicChecks {
    static func main() async throws {
        var count = 0
        func check(_ passes: Bool, _ name: String) {
            precondition(passes, name)
            count += 1
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TopicTransport.self]
        let session = AdminSession(role:.platform, origin:URL(string:"https://fixture.invalid")!,
                                   transport:URLSession(configuration:config), persistSession:false)
        let draft = AgentDraft()
        await draft.load(session)
        await draft.options(session, includeBases:true)
        check(draft.topics.count == 2 && draft.rows("topics").isEmpty, "show defaults even without overrides")
        let scope = AgentTopicScope(topic:TopicTransport.main, config:draft.fields, catalog:draft.catalog, bases:draft.bases)
        check(scope.enabled, "enabled topic")
        check(scope.bases.map(\.id) == ["on"], "only enabled bound bases")
        check(scope.skills.map(\.id) == ["general","base","other","blocked","unsupported"], "exclude main, stopped and inactive skills")
        check(scope.tools.map(\.id) == ["base","other"], "only enabled supported tools")
        check(scope.tools.first?.required == true, "core locked")
        var unavailable = draft.fields
        unavailable["skills"] = TopicTransport.skills.filter { $0.firstText("code") != "base" }
        let missing = AgentTopicScope(topic:TopicTransport.main, config:unavailable, catalog:draft.catalog, bases:draft.bases)
        check(!missing.enabled, "main depends on core")
        var plan = AgentTopicPlan(scope:scope, policy:nil)
        check(plan.chapters == ["依据","分析","建议"], "default chapters")
        check(plan.knowledge == ["on"], "inherit enabled bases")
        check(plan.tools == ["base"], "inherit required calculators")
        plan.selectTool("base", selected:false, scope:scope)
        check(plan.tools == ["base"], "core cannot be removed")
        plan.selectTool("unsupported", selected:true, scope:scope)
        check(plan.tools == ["base"], "cannot add unsupported tool")
        plan.selectTool("other", selected:true, scope:scope)
        plan.selectTool("other", selected:true, scope:scope)
        check(plan.tools == ["base","other"], "do not duplicate optional tools")
        let fields = scope.fields(for:plan.tools)
        check(fields.map(\.id) == ["subject","date","event","choice"], "skip duplicate keys and hidden core schema")
        check(fields.first?.name == "主题" && fields.first?.required == true, "main schema wins")
        check(fields.filter(\.conditional).map(\.id) == ["date"], "only main conditional rules inherited")
        check(fields.first(where: { $0.id == "event" })?.required == false, "optional tool fields default optional")
        plan.required = ["date","event"]
        plan.selectTool("other", selected:false, scope:scope)
        check(plan.required == ["date"], "drop stale required fields, preserve main")
        plan.selectTool("other", selected:true, scope:scope)
        plan.required = ["event"]
        plan.skills = ["general"]
        plan.addField()
        check(plan.problem(in:scope) != nil, "new input must have a label")
        plan.extras[0].label = "  合成说明  "
        plan.extras[0].required = true
        let customKey = plan.extras[0].id
        check(customKey.range(of:#"^topic_[a-z0-9]{32}$"#,options:.regularExpression) != nil, "key matches server contract")
        let valid = try plan.record(in:scope)
        check((valid["additionalFields"] as? [AdminRecord])?.first?.firstText("label") == "合成说明", "trim label")
        check(JSONSerialization.isValidJSONObject(valid), "valid serialized policy")
        var invalid = plan
        invalid.extras[0].label = String(repeating:"字",count:51)
        check((try? invalid.record(in:scope)) == nil, "overlong extra label")
        invalid = plan
        for _ in 1...15 { invalid.addField() }
        check(invalid.extras.count == 12, "extra field limit")
        invalid = plan
        invalid.extras.append(plan.extras[0])
        check((try? invalid.record(in:scope)) == nil, "repeated key")
        invalid = plan
        invalid.skills.append("main")
        check((try? invalid.record(in:scope)) == nil, "exclude topic skill")
        invalid = plan
        invalid.knowledge = ["off"]
        check((try? invalid.record(in:scope)) == nil, "inactive knowledge")
        invalid = plan
        invalid.required.append("removed")
        check((try? invalid.record(in:scope)) == nil, "invalid form key")
        for outline in ["甲\n乙", "甲\n乙\n乙", "甲\n乙\n#丙",
                        "甲\n乙\n" + String(repeating:"字",count:61), (1...13).map(String.init).joined(separator:"\n")] {
            invalid = plan
            invalid.outline = outline
            check((try? invalid.record(in:scope)) == nil, "reject bad chapters")
        }
        plan.outline = " 一 \n二\n\n三 "
        check(plan.chapters == ["一","二","三"], "normalize whitespace")
        try draft.configureTopic(scope, plan:plan)
        check(draft.dirty && draft.rows("topics").count == 1, "new topic marks workspace dirty")
        try draft.configureTopic(scope, plan:nil)
        check(!draft.dirty, "undo creation returns to clean server defaults")
        try draft.configureTopic(scope, plan:plan)
        try draft.configureTopic(scope, plan:plan)
        check(draft.rows("topics").count == 1, "upsert topic by code")
        draft.select("main",mode:"report")
        check(draft.allInputs.first { $0.firstText("key") == "event" }?["required"] as? Bool == true, "tool field promoted")
        check(draft.allInputs.last?.firstText("key") == customKey, "custom field included in trial")
        draft.inputs[customKey] = "合成值"
        draft.inputs["subject"] = "合成主题"
        draft.inputs["event"] = "合成事件"
        draft.operate(.start, session:session)
        for _ in 0..<100 {
            if !draft.processing { break }
            try await Task.sleep(for:.milliseconds(15))
        }
        let request = TopicTransport.preview ?? [:]
        check(request.firstText("skillCode") == "main" && request.firstText("kind") == "report", "report preview context")
        check((request["inputs"] as? AdminRecord)?.firstText(customKey) == "合成值", "preview includes custom input")
        check((request["preview"] as? AdminRecord)?["topics"] is [AdminRecord], "preview carries unsaved topics")
        let other = AgentTopicScope(topic:TopicTransport.other,config:draft.fields,catalog:draft.catalog,bases:draft.bases)
        try draft.configureTopic(other, plan:AgentTopicPlan(scope:other,policy:nil))
        await draft.save(session)
        check(TopicTransport.savedRevision == 14 && draft.revision == 15 && !draft.dirty, "revisioned save and reload")
        check(draft.rows("topics").count == 2, "two saved policies")
        try draft.configureTopic(scope, plan:nil)
        check(draft.rows("topics").map { $0.firstText("code") } == ["other"], "reset only selected topic")
        await draft.save(session)
        check(draft.revision == 16 && draft.rows("topics").count == 1 && !draft.dirty, "persist reset")
        print("Agent topic editor PASS · \(count) checks · offline URLProtocol")
    }
}
