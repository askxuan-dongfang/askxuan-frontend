// In-process HTTP contract checks. The ephemeral protocol never reaches the network.
import Foundation
import SwiftUI

private final class AgentTransport: URLProtocol {
    static var captured: [(String, String, AdminRecord)] = []
    static var failNext = false
    static var resumed = false
    static var abort = false
    static var mode = "preview"
    override class func canInit(with request:URLRequest) -> Bool { true }
    override class func canonicalRequest(for request:URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        precondition(url.host == "fixture.invalid")
        var raw = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var bytes = [UInt8](repeating:0,count:4096)
            while true {
                let n = stream.read(&bytes,maxLength:bytes.count)
                if n <= 0 { break }
                raw.append(contentsOf:bytes.prefix(n))
            }
        }
        let method = request.httpMethod ?? "GET"
        let path = url.path.replacingOccurrences(of:"/api/v1/ai/admin/agent",with:"")
        let body = (try? JSONSerialization.jsonObject(with:raw)) as? AdminRecord ?? [:]
        Self.captured.append((method,path,body))
        let fields: [AdminRecord] = [
            ["key":"kind","options":[["label":"甲","value":"a"],["label":"乙","value":"b"]]],
            ["key":"date","visibleWhen":["key":"kind","value":"b"]],
        ]
        let config: AdminRecord = ["name":"样例","instruction":"使用合成数据","model":"test","maxOutputTokens":256,
                                    "skills":[["code":"general","enabled":true,"useTool":false],["code":"demo","enabled":true,"useTool":true]],
                                    "topics":[["code":"demo","additionalFields":[["key":"topic_note","label":"额外资料","required":true]]]],
                                    "evaluation":[]]
        var response:Any = NSNull()
        var status = 200
        switch (method,path) {
        case ("GET",""):
            response = ["revision":4,"runtimeMode":"harness","draft":config,"draftSaved":false,"activeVersion":2,
                        "catalog":[["code":"general","name":"常规","inputSchema":["fields":fields]],
                                   ["code":"demo","name":"示例","einoSupported":true,"inputSchema":["fields":fields]]],
                        "topicCatalog":[["code":"demo","title":"专题"]]] as AdminRecord
        case ("PUT",""):
            if Self.failNext { status = 409; Self.failNext = false }
        case ("POST","/debug"):
            if body["useLive"] as? Bool == true {
                response = ["id":"online","source":"live","result":"已发布版本","status":"completed"]
            } else if Self.mode == "retry" {
                response = ["id":"retry","source":"preview","status":"running"]
            } else {
                response = ["id":"draft","source":"preview","status":"awaiting_input","interruptId":"supplement-1",
                            "clarificationFields":[["key":"event","label":"事件","required":true]]] as AdminRecord
            }
        case ("POST","/debug/draft/resume"):
            Self.resumed = true
        case ("POST","/debug/draft/cancel"):
            Self.abort = true
        case ("GET","/debug/draft"):
            response = ["id":"draft","source":"preview","status":Self.abort ? "cancelled" : "completed","result":"测试结果"]
        case ("GET","/debug/retry"):
            if Self.failNext { status = 503; Self.failNext = false }
            else { response = ["id":"retry","source":"preview","status":"completed"] }
        case ("POST","/evaluations"): response = ["id":"batch","status":"running"]
        case ("GET","/evaluations/batch"): response = ["id":"batch","status":"passed","total":1] as AdminRecord
        case ("GET","/evaluations"): response = ["list":[["id":"batch","status":"passed"]]]
        case ("GET","/api/v1/ai/admin/model-library"):
            response = ["list":[["name":"样例","bindings":["chat":"c1","rerank":"r1"]]]] as AdminRecord
        case ("GET","/api/v1/ai/admin/knowledge-bases"):
            response = ["list":[["id":"sample","name":"示例库"]]]
        default: fatalError("Unexpected fixture request: \(method) \(path)")
        }
        let json = try! JSONSerialization.data(withJSONObject:["code":status == 200 ? 0 : 1,"message":"测试重试","data":response])
        client!.urlProtocol(self,didReceive:HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:["Content-Type":"application/json"])!,cacheStoragePolicy:.notAllowed)
        client!.urlProtocol(self,didLoad:json)
        client!.urlProtocolDidFinishLoading(self)
    }
}

@main @MainActor struct AgentChecks {
    static func main() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AgentTransport.self]
        let session = AdminSession(role:.platform,origin:URL(string:"https://fixture.invalid")!,transport:URLSession(configuration:config))
        let draft = AgentDraft()
        var count = 0
        func check(_ ok:Bool,_ label:String) {
            guard ok else { print("FAIL",label,draft.trialError,draft.error); exit(1) }
            count += 1
        }
        func wait() async throws {
            for _ in 0..<300 {
                if !draft.processing && !draft.evaluating { return }
                try await Task.sleep(for:.milliseconds(20))
            }
            throw AdminIssue("timeout")
        }
        await draft.load(session)
        check(draft.preferredSkill == "general" && draft.skill == "general","initial skill")
        check(draft.needsPreview && !draft.dirty,"server has no saved draft")
        check(draft.kind == "harness","default engine")
        await draft.options(session,includeBases:true)
        check(draft.modelChoices("chat").first?.id == "c1","model choice")
        check(draft.modelChoices("rerank").first?.id == "r1" && draft.bases.count == 1,"rerank and knowledge")
        draft.changeSkill("general",enable:false)
        check(draft.enabled.contains("general"),"general retained")
        draft.select("demo",mode:"report")
        check(draft.modes.contains("eino") && draft.modes.contains("report"),"allowed engines")
        check(draft.visibleInputs.contains { $0.firstText("key") == "topic_note" },"report fields")
        draft.inputs = ["kind":"a","date":"must not send"]
        let report = try draft.trialBody()
        check((report["inputs"] as? [String:String]) == ["kind":"a"],"omit hidden field")
        draft.select("general",mode:"harness")
        draft.question = "合成资料"
        draft.inputs = ["kind":"b","date":"2026-01-02"]
        draft.operate(.start,session:session)
        draft.operate(.start,session:session)
        try await wait()
        let starts = AgentTransport.captured.filter { $0.0 == "POST" && $0.1 == "/debug" }
        check(starts.count == 1 && starts.first?.2["preview"] != nil,"preview, deduplicated")
        check(draft.pending && draft.supplements.count == 1 && !draft.canCompare,"pending clarification")
        draft.inputs["event"] = "示例"
        draft.operate(.resume,session:session)
        try await wait()
        let resume = AgentTransport.captured.first { $0.1.hasSuffix("/resume") }
        check(AgentTransport.resumed && resume?.2.firstText("interruptId") == "supplement-1","resume ID")
        check((resume?.2["inputs"] as? [String:String])?["event"] == "示例","supplement retained")
        check(draft.canCompare && draft.canAddExample && draft.current,"completed preview")
        draft.operate(.compare,session:session)
        try await wait()
        let attempts = AgentTransport.captured.filter { $0.0 == "POST" && $0.1 == "/debug" }
        check(attempts.count == 2 && attempts.last?.2["useLive"] as? Bool == true && attempts.last?.2["preview"] == nil,"only compare once")
        check(AgentDraft.equal(attempts.last?.2["inputs"],draft.inputs),"compare exact inputs")
        check(draft.live.firstText("result") == "已发布版本" && draft.result.firstText("result") == "测试结果","retain both answers")
        draft.question += "不同"
        check(!draft.current && !draft.canCompare && !draft.canAddExample,"stale check")
        draft.operate(.start,session:session)
        try await wait()
        draft.operate(.stop,session:session)
        try await wait()
        check(AgentTransport.abort && draft.trialStatus == "cancelled","stop active run")
        AgentTransport.mode = "retry"
        AgentTransport.failNext = true
        draft.operate(.start,session:session)
        try await wait()
        check(draft.running && !draft.trialError.isEmpty,"poll failed")
        let before = AgentTransport.captured.count
        draft.operate(.refresh,session:session)
        try await wait()
        check(AgentTransport.captured.count == before + 1 && draft.trialStatus == "completed","GET retry only")
        var sample = EvaluationSample(skill:"demo",question:"测试",inputs:["rating":2])
        sample.name = "测试案例"
        let record = try sample.record()
        draft.useCase(record)
        check(draft.customInputs != nil && (try? draft.entered()["rating"] as? Int) == 2,"non-string case exact replay")
        sample.data = "[]"
        check((try? sample.record()) == nil,"case JSON object")
        draft.set("evaluation",[record])
        await draft.evaluate(session)
        try await wait()
        check(draft.history.count == 1 && draft.evaluation.firstText("status") == "passed","evaluation and history")
        check(AgentTransport.captured.first { $0.0 == "POST" && $0.1 == "/evaluations" }?.2["preview"] != nil,"preview incomplete suite")
        draft.changeSkill("demo",enable:false)
        check(draft.rows("evaluation").isEmpty && draft.skill == "general","remove dependent case")
        AgentTransport.failNext = true
        await draft.save(session)
        check(draft.dirty && !draft.error.isEmpty,"save conflict retains edits")
        await draft.load(session,discard:true)
        check(!draft.dirty && draft.enabled.contains("demo"),"discard reload")
        print("Agent studio PASS · \(count) checks with synthetic responses, no external requests.")
    }
}
