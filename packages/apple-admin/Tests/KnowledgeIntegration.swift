import Foundation
@testable import AskXuanAdmin

/// Requires the loopback test gateway, disposable knowledge engine and a dedicated fixture account.
@main @MainActor
enum KnowledgeIntegration {
    static func main() async throws {
        let proof = try JSONDecoder().decode([String:String].self,from:FileHandle.standardInput.readDataToEndOfFile())
        guard proof["account"] == "appleplatform", let password = proof["password"] else { exit(3) }
        let api=AdminSession(role:.platform,origin:URL(string:"http://127.0.0.1:28080")!,persistSession:false)
        var stage = "platform sign-in"
        var success = false
        do {
            try await api.login(account:"appleplatform",password:password,proof:proof)
            guard api.canOpen("/ai/knowledge"), api.roles == ["platform_super"] else { throw AdminIssue("岗位不匹配") }
            stage="model library"
            let library=try await api.object("GET",KnowledgeContract.library)
            guard let embedding=KnowledgeContract.modelOptions(library,role:"embedding").first?.identifier else { throw AdminIssue("缺少本地向量模型") }
            print("PASS model bindings")
            let root=KnowledgeContract.root
            let name="本机专用 · 原生文档回归"
            let note="本地合成材料，禁止向外发布"
            let title="验收园区导览记录"
            let text="模拟园区的松风亭旁设有一座青玉色引路灯。测试导览标记为北岭三号。此段内容只用来核验离线文档解析和原文回读。"
            let source="原生联调手册 · 隔离样本"
            stage="library creation"
            let before=try await api.object("GET",root)
            if !before.kbRows("list").contains(where:{$0.firstText("name")==name}) {
                _=try await api.object("POST",root,body:["name":name,"description":note,"embeddingModel":embedding,"summaryModel":""])
            }
            let next=try await api.object("GET",root)
            guard let item=next.kbRows("list").first(where:{$0.firstText("name")==name}),!item.identifier.isEmpty else { throw AdminIssue("未能回读知识库") }
            print("PASS created and listed dedicated knowledge base")
            let base=root+"/"+item.identifier
            stage="enable library"
            if !item.kbFlag("enabled") {
                _=try await api.request("PUT",base,body:["id":item.identifier,"name":name,"description":note,"enabled":true,"revision":item.kbInt("revision")])
            }
            let active=try await api.object("GET",root)
            guard active.kbRows("list").first(where:{$0.identifier==item.identifier})?.kbFlag("enabled")==true else { throw AdminIssue("知识库状态未同步") }
            print("PASS library revision and enable")
            let path=base+"/documents"
            stage="manual text"
            let docs=try await api.object("GET",path,query:["page":"1"])
            if !docs.kbRows("list").contains(where:{$0.firstText("title","file_name").contains(title)}) {
                _=try await api.request("POST",path,body:["title":title,"content":text,"source":source])
            }
            print("PASS submitted local text with source")
            stage="parse"
            var document=AdminRecord()
            for _ in 0..<45 {
                let page=try await api.object("GET",path,query:["page":"1"])
                if let entry=page.kbRows("list").first(where:{$0.firstText("title","file_name").contains(title)}) {
                    document=entry
                    if ["completed","failed"].contains(entry.firstText("parse_status")) { break }
                }
                try await Task.sleep(for:.seconds(1))
            }
            guard document.firstText("parse_status")=="completed",!document.identifier.isEmpty else { throw AdminIssue("解析尚未完成") }
            print("PASS document parsed")
            stage="read chunks"
            let current=path+"/"+document.identifier
            let chunks=try await api.object("GET",current+"/chunks",query:["page":"1"])
            guard chunks.kbRows("list").contains(where:{$0.firstText("content").contains("北岭三号")}) else { throw AdminIssue("原文不匹配") }
            print("PASS matching source in original chunks")
            stage="review document"
            var policy=document.kbObject("policy")
            guard !policy.isEmpty,policy.firstText("source")==source else { throw AdminIssue("出处不匹配") }
            if !policy.kbFlag("enabled") {
                let prior=try await api.object("POST",base+"/search",body:KnowledgeRetrieval().payload("松风亭 北岭三号"))
                guard prior.kbRows("hits").isEmpty else { throw AdminIssue("未审核文档应不可检索") }
                print("PASS held document excluded")
                policy["enabled"]=true
                _=try await api.request("PUT",current,body:policy)
            }
            print("PASS document review")
            stage="hybrid search"
            let results=try await api.object("POST",base+"/search",body:KnowledgeRetrieval().payload("松风亭 青玉色引路灯 北岭三号"))
            guard let hit=results.kbRows("hits").first(where:{$0.firstText("documentId")==document.identifier}), !hit.firstText("chunkId").isEmpty else { throw AdminIssue("未命中合成资料") }
            print("PASS retrieval returns approved document and chunk")
            stage="open citation"
            let chunk=try await api.object("GET",current+"/chunks/"+hit.firstText("chunkId"))
            guard chunk.firstText("content").contains("北岭三号") else { throw AdminIssue("命中结果无法核对原文") }
            print("PASS citation reopens exact source")
            stage="withdraw document and recheck retrieval"
            let entries=try await api.object("GET",path,query:["page":"1"])
            guard let matching=entries.kbRows("list").first(where:{$0.identifier==document.identifier}) else { throw AdminIssue("文档未找到") }
            var off=matching.kbObject("policy")
            off["enabled"]=false
            _=try await api.request("PUT",current,body:off)
            let excluded=try await api.object("POST",base+"/search",body:KnowledgeRetrieval().payload("松风亭 青玉色引路灯 北岭三号"))
            guard excluded.kbRows("hits").isEmpty else { throw AdminIssue("撤销审核未生效") }
            print("PASS no hit after withdrawing approval")
            success=true
        } catch {
            print("FAIL",stage,(error as? AdminIssue)?.message ?? "request failed")
        }
        await api.logout()
        if !success {exit(1)}
    }
}
