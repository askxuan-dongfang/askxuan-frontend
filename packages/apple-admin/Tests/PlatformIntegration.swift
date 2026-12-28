// Compile against the DEBUG AskXuanAdmin module. Run only on a new local fixture.
// stdin carries an ephemeral sign-in proof from the isolated auth test setup.
import Foundation
@testable import AskXuanAdmin

@main @MainActor
enum PlatformIntegration {
    enum Failure: Error { case profile, contract, fixture }
    static func main() async throws {
        let login = try JSONDecoder().decode([String:String].self,from:FileHandle.standardInput.readDataToEndOfFile())
        guard let account=login["account"], ["appleplatform","appleshop","applereader","appleempty"].contains(account),
              let password=login["password"] else { throw Failure.fixture }
        let session=AdminSession(role:.platform,origin:URL(string:"http://127.0.0.1:28080")!,persistSession:false)
        try await session.login(account:account,password:password,proof:login)
        var failures=0
        func check(_ label:String,_ fn:() async throws -> Void) async {
            do { try await fn(); print("PASS",label) }
            catch { failures+=1;print("FAIL",label,(error as? AdminIssue)?.message ?? "contract") }
        }
        func require(_ pass:Bool) throws { if !pass { throw Failure.contract } }
        func resource(_ path:String) throws -> Resource {
            guard let item=OperationsCatalog.sections(path,templeID:"").first else { throw Failure.contract }
            return item
        }
        func send(_ op:AskXuanAdmin.Operation,_ values:[String:String]=[:]) async throws -> AdminRecord {
            let payload=try op.payload(values)
            return try await session.request(op.method,op.endpoint,body:payload.isEmpty ? nil:payload) as? AdminRecord ?? [:]
        }
        func collection(_ endpoint:String,query:[String:String]=[:]) async throws -> [AdminRecord] {
            let data=try await session.object("GET",endpoint,query:query)
            guard let rows=data["list"] as? [AdminRecord] else { throw Failure.contract }
            return rows
        }
        await check("login and menu scope") {
            let roles=["appleplatform":"platform_super","appleshop":"shop_admin","applereader":"fixture_reader","appleempty":"fixture_empty"]
            try require(session.roles.first==roles[account])
            if account=="appleempty" {
                try require(session.homePath=="/access-denied" && session.groups.isEmpty)
            } else {
                try require(session.canOpen("/commerce/products"))
            }
            try require(session.canOpen("/settings/account") == (account=="appleplatform"))
            if account=="applereader" {
                let list=try resource("/commerce/products")
                try require(!session.canOpen("/commerce/products/edit/2") && OperationCatalog.create(list,session:session)==nil)
                try require(try await collection(list.endpoint).count>0)
            }
        }
        let extraChecks=CommandLine.arguments.contains("--exercise-local-data")
        if account=="appleplatform" || account=="appleshop" {
            let roots = session.groups.flatMap(\.items).flatMap { [$0] + $0.pages + $0.shortcuts }
            var seen=Set<String>()
            for item in roots where session.canOpen(item.path) {
                for source in OperationsCatalog.sections(item.path,templeID:"") {
                    if source.endpoint == "/admin/files/backups" || !seen.insert(source.id).inserted { continue }
                    await check("GET "+source.endpoint+" "+source.title) {
                        let value=try await source.fetch(session)
                        try require(value is [AdminRecord] || value is AdminRecord)
                    }
                }
            }
            if extraChecks {
                await check("product category create, rename, read and delete") {
                    let list=try resource("/commerce/categories")
                    guard let create=OperationCatalog.create(list,session:session) else {throw Failure.contract}
                    let fields=["name":"本机原生验收"+String(UUID().uuidString.prefix(6)),"level":"1","parentId":"0","sort":"7"]
                    let id=try await send(create,fields).identifier
                    try require(!id.isEmpty)
                    guard let row=try await collection(list.endpoint,query:["size":"100"]).first(where:{$0.identifier==id}) else {throw Failure.contract}
                    let actions=OperationCatalog.actions(list,row:row,session:session)
                    guard let edit=actions.first(where:{$0.method=="PUT"}),let delete=actions.first(where:{$0.method=="DELETE"}) else { throw Failure.contract }
                    var update=fields
                    update["name"] = fields["name"]!+"乙"
                    _=try await send(edit,update)
                    let reread=try await collection(list.endpoint,query:["size":"100"])
                    try require(reread.first(where:{$0.identifier==id})?.firstText("name")==update["name"])
                    _=try await send(delete)
                    try require(try await collection(list.endpoint,query:["size":"100"]).allSatisfy { $0.identifier != id })
                }
            }
        }
        if account=="appleplatform" {
            for path in ["/admin/auth/accounts","/admin/auth/roles","/ai/admin/agent","/ai/admin/agent/feedback?status=open&page=1",
                         "/ai/admin/agent/debug","/ai/admin/agent/evaluations","/ai/admin/agent/runs?page=1","/ai/admin/quota?userId=4",
                         "/ai/admin/provider","/ai/admin/model-library","/ai/admin/products","/finance/records/platform/demo"] {
                await check("GET "+path) {
                    let value=try await session.request("GET",path)
                    try require(value is [AdminRecord] || value is AdminRecord)
                }
            }
            await check("standard taxonomy does not allow edits") {
                let source=try resource("/settings/taxonomy")
                guard let row=try await collection(source.endpoint).first else {throw Failure.contract}
                try require(OperationCatalog.create(source,session:session)==nil && OperationCatalog.actions(source,row:row,session:session).isEmpty)
                let display=try resource("/marketing/home-display")
                try require(!OperationCatalog.actions(display,row:row,session:session).isEmpty)
            }
            await check("deep link validation and terminal form constraints") {
                let link=URL(string:"askxuan-admin://open/admin/commerce/orders?status=paid&page=2&size=50&order=%2F..&secret=skip")!
                try require(AdminRoutes.parameters(link)==["status":"paid","page":"2","size":"50"])
                let invalid=URL(string:"askxuan-temple://open/temple/bookings?size=23&page=-1")!
                try require(AdminRoutes.parameters(invalid).isEmpty)
                let price=InputSpec("priceCents",.yuan)
                try require(try price.decode("9.90") as? Int == 990)
                try require((try? price.decode("20.001")) == nil)
                try require(PromotionChoice.validLink("ad_landing","/c/rewards") && !PromotionChoice.validLink("ad_landing","/c/login"))
                try require(!PromotionChoice.validLink("web","http://example.test") && !PromotionChoice.validLink("web","https://u@example.test"))
            }
            if extraChecks {
                await check("pricing yuan conversion, revision, read and restore") {
                    let source=Resource("报告定价","/ai/admin/products",pages:false)
                    func fetchPrice() async throws -> AdminRecord {
                        let list=try await session.request("GET",source.endpoint) as? [AdminRecord]
                        guard let row=list?.first(where:{$0.firstText("code")=="bazi"}) else { throw Failure.contract }
                        return row
                    }
                    @MainActor func priceAction(_ row:AdminRecord) throws -> AskXuanAdmin.Operation {
                        guard let item=OperationCatalog.actions(source,row:row,session:session).first else { throw Failure.contract }
                        return item
                    }
                    let before=try await fetchPrice()
                    let cents=before.kbInt("priceCents")
                    try require(cents>0)
                    _=try await send(priceAction(before),["priceCents":String(format:"%.2f",Double(cents+1)/100)])
                    let after=try await fetchPrice()
                    try require(after.kbInt("priceCents")==cents+1)
                    _=try await send(priceAction(after),["priceCents":String(format:"%.2f",Double(cents)/100)])
                    try require(try await fetchPrice().kbInt("priceCents")==cents)
                }
                await check("review designated local image post, verify approved asset") {
                    let source=try resource("/audit/design")
                    func matches(_ row:AdminRecord)->Bool { row.firstText("title").hasPrefix("本机专用 · 大师端图文联调") }
                    if let article=try await collection(source.endpoint,query:["status":"pending"]).first(where:matches) {
                        let operations=OperationCatalog.actions(source,row:article,session:session)
                        guard let item=operations.first(where:{$0.endpoint.hasSuffix("/approve")}) else {throw Failure.contract}
                        _=try await send(item,["remark":"本地验收"])
                    }
                    let reviewed=try await collection(source.endpoint,query:["status":"approved"])
                    guard let article=reviewed.first(where:matches) else {throw Failure.contract}
                    try require((article["assets"] as? [AdminRecord])?.count==1)
                }
                await check("temple state version, toggle featured then restore") {
                    let source=try resource("/temple/list")
                    func get() async throws -> AdminRecord {
                        let detail=try await session.object("GET",source.endpoint+"/T001")
                        guard let row=detail["temple"] as? AdminRecord else {throw Failure.contract}
                        return row
                    }
                    @MainActor func toggle(_ row:AdminRecord) async throws {
                        let ops=OperationCatalog.actions(source,row:row,session:session)
                        guard let action=ops.first(where:{$0.fixed["recommended"] != nil}) else {throw Failure.contract}
                        _=try await send(action)
                    }
                    let before=try await get()
                    try await toggle(before)
                    let next=try await get()
                    try require(next.firstText("stateVersion") != before.firstText("stateVersion"))
                    try await toggle(next)
                    try require(try await get().firstText("recommended")==before.firstText("recommended"))
                }
                await check("service intention rule and provider round trip") {
                    let source=try resource("/settings/service-intentions")
                    let all=try await collection(source.endpoint).map(IntentionBinding.init)
                    guard let item=all.first(where:{$0.kind=="rule"}),all.contains(where:{$0.kind != "rule"}) else { throw Failure.contract }
                    _=try await session.request("PUT",source.endpoint,body:item.body(item.tags,inherit:false))
                    let next=try await collection(source.endpoint).map(IntentionBinding.init)
                    try require(next.first(where:{$0.id==item.id})?.tags==item.tags)
                }
                await check("payout simulation only, create and reject, event history") {
                    let resource=try resource("/finance/payout-sandbox")
                    guard let create=OperationCatalog.create(resource,session:session) else { throw Failure.contract }
                    let item=try await send(create,["amountCents":"8.00"])
                    guard item["simulated"] as? Bool==true,!item.identifier.isEmpty else {throw Failure.contract}
                    let steps=OperationCatalog.actions(resource,row:item,session:session)
                    guard let reject=steps.first(where:{$0.fixed.firstText("action")=="reject"}) else {throw Failure.contract}
                    _=try await send(reject)
                    let detail=try await session.object("GET",resource.endpoint+"/"+item.identifier)
                    try require((detail["record"] as? AdminRecord)?.firstText("status")=="rejected")
                    try require((detail["events"] as? [AdminRecord] ?? []).count>=2)
                }
            }
        }
        await session.logout()
        print(session.signedIn ? "FAIL logout":"PASS logout")
        if failures>0 {exit(2)}
    }
}
