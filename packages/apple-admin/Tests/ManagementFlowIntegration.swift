// Build as a standalone command against the Debug AskXuanAdmin module.
// Only accepts disposable local profiles. Credentials arrive on stdin, never as process arguments.
import Foundation
@testable import AskXuanAdmin

@main @MainActor
enum ManagementFlowIntegration {
    enum Failure: Error { case wrongFixture, contract, missingAction }
    typealias Command = AskXuanAdmin.Operation
    static let origin = URL(string:"http://127.0.0.1:28080")!
    static var failed = 0
    static let key = String(UUID().uuidString.lowercased().prefix(8))

    static func require(_ condition:Bool) throws {
        if !condition { throw Failure.contract }
    }

    static func check(_ name:String, _ fn:() async throws -> Void) async {
        do { try await fn(); print("PASS",name) }
        catch {
            failed += 1
            print("FAIL",name,(error as? AdminIssue)?.message ?? String(describing:type(of:error)))
        }
    }

    static func main() async throws {
        let input = try JSONDecoder().decode([String:String].self,from:FileHandle.standardInput.readDataToEndOfFile())
        guard let name = input["account"], let password=input["password"],
              name=="applemgmtplatform" || name=="applemgmttemple", CommandLine.arguments.count>1 else {
            throw Failure.wrongFixture
        }
        let platform = name=="applemgmtplatform"
        let mode=CommandLine.arguments[1]
        let gateway = mode == "classic-preview" ? URL(string:"http://127.0.0.1:28580")! : origin
        let session=AdminSession(role:platform ? .platform:.temple,origin:gateway,persistSession:false)
        try await session.login(account:name,password:password,proof:input)
        guard session.roles == (platform ? ["platform_super"] : ["temple_admin"]),
              platform || session.templeID == "T001" else { throw Failure.wrongFixture }
        print("PASS sign in and access",platform ? "admin":"temple")
        if platform,mode=="platform" { await platformActions(session) }
        else if platform,mode=="more" { await more(session) }
        else if platform,["ai-preview","classic-preview"].contains(mode) { await preview(session) }
        else if !platform,mode=="wallet" { await wallet(session) }
        else if platform,mode=="returns" { await afterSale(session) }
        else if platform,mode=="reconcile" { await reconcile(session) }
        else if platform,mode=="application" { await application(session) }
        else if !platform,mode=="profile" { await createProfile(session) }
        else if platform,mode=="master-audit" { await masterAudit(session) }
        else if !platform,mode=="assign" { await assignment(session) }
        else if !platform,mode=="gallery" { await gallery(session) }
        else if !platform,mode=="fulfill" { await fulfill(session) }
        else if !platform,mode=="reply" { await reply(session) }
        else { throw Failure.wrongFixture }
        await session.logout()
        try require(!session.signedIn)
        print("PASS dedicated account signed out")
        if failed>0 { exit(2) }
    }

    static func entry(_ path:String, _ number:Int=0) throws -> Resource {
        let resources=OperationsCatalog.sections(path,templeID:"")
        guard resources.indices.contains(number) else { throw Failure.contract }
        return resources[number]
    }

    @discardableResult
    static func send(_ session:AdminSession, _ command:Command?, values:[String:String]=[:]) async throws -> AdminRecord {
        guard let command else { throw Failure.missingAction }
        let body=try command.payload(values)
        return try await session.request(command.method,command.endpoint,body:body.isEmpty ? nil : body) as? AdminRecord ?? [:]
    }

    static func platformActions(_ session:AdminSession) async {
        func fetch(_ resource:Resource,_ id:String) async throws -> AdminRecord {
            let data=try await resource.fetch(session,size:100)
            guard let row=resource.rows(data).first(where:{$0.identifier==id}) else { throw Failure.contract }
            return row
        }
        func create(_ resource:Resource, _ values:[String:String]) async throws -> String {
            let op=OperationCatalog.create(resource,session:session)
            let row=try await send(session,op,values:values)
            let id = row.identifier
            try require(!id.isEmpty)
            return id
        }
        for (section,label) in [(0,"express"),(1,"freight")] {
            await check(label + " create, edit, disable, enable and compare saved data") {
                let resource=try entry("/commerce/logistics",section)
                let isCompany=section==0
                var form: [String:String] = isCompany
                    ? ["code":"T"+key,"name":"本机快递"+key,"customerService":"01000000000","sort":"22","logoUrl":""]
                    : ["name":"本机运费"+key,"freeShipping":"false","config":ShippingPlan.sample,"type":"by_piece"]
                let id=try await create(resource,form)
                var item=try await fetch(resource,id)
                let edit=OperationCatalog.actions(resource,row:item,session:session).first { !$0.inputs.isEmpty }
                form["name"]! += " 乙"
                if !isCompany { form["freeShipping"]="true" }
                try await send(session,edit,values:form)
                item = try await fetch(resource,id)
                try require(item.firstText("name")==form["name"] && item.firstText("status")=="enabled")
                if !isCompany { try require(item["freeShipping"] as? Int == 1) }
                let base=item
                for state in ["disabled","enabled","disabled"] {
                    let toggle=OperationCatalog.actions(resource,row:item,session:session).first { $0.fixed.firstText("status")==state && $0.inputs.isEmpty }
                    try await send(session,toggle)
                    item=try await fetch(resource,id)
                    try require(item.firstText("status")==state)
                    for k in isCompany ? ["name","code","sort","customerService"] : ["name","type","config","freeShipping"] {
                        try require(item.firstText(k)==base.firstText(k))
                    }
                }
            }
        }
        await check("region create, edit immutable code, disable") {
            let resource=try entry("/settings/regions")
            let code="qa_"+key
            let form=["code":code,"name":"本机地区"+key,"sort":"40","status":"enabled"]
            let command=OperationCatalog.create(resource,session:session)
            try await send(session,command,values:form)
            let item=try await fetch(resource,code)
            let edit=OperationCatalog.actions(resource,row:item,session:session).first
            try require(edit?.inputs.contains(where:{$0.id=="code"})==false)
            try await send(session,edit,values:["name":"本机区域"+key,"sort":"55","status":"disabled"])
            let next=try await fetch(resource,code)
            try require(next.firstText("status")=="disabled" && next.firstText("name")=="本机区域"+key)
        }
        await check("sensitive keyword create, filter by category, delete, verify gone") {
            let resource=try entry("/settings/dict")
            let word="原生检查"+key
            let form=["word":word,"category":"advertising"]
            try await send(session,OperationCatalog.create(resource,session:session),values:form)
            let result=try await resource.fetch(session,term:word,filters:["category":"advertising"])
            guard let row=resource.rows(result).first(where:{$0.firstText("word")==word}) else {throw Failure.contract}
            let remove=OperationCatalog.actions(resource,row:row,session:session).first {$0.method=="DELETE"}
            try await send(session,remove)
            let final=try await resource.fetch(session,term:word,filters:["category":"advertising"])
            try require(!resource.rows(final).contains(where:{$0.firstText("word")==word}))
        }
        await check("coupon create, select type, disable without changing face value") {
            let resource=try entry("/marketing/coupon")
            let form=["name":"本机优惠券"+key,"type":"discount","value":"8.50","minAmount":"5","totalCount":"4",
                      "startTime":OperationsCatalog.date(10)+" 09:00:00","endTime":OperationsCatalog.date(15)+" 21:00:00"]
            let id=try await create(resource,form)
            var item=try await fetch(resource,id)
            try require((item["value"] as? Double)==8.5 && item.firstText("type")=="discount")
            if item.firstText("status")=="enabled" {
                let toggle=OperationCatalog.actions(resource,row:item,session:session).first { $0.fixed.firstText("status")=="disabled" }
                try await send(session,toggle)
            }
            item=try await fetch(resource,id)
            try require(item.firstText("status")=="disabled" && (item["value"] as? Double)==8.5)
        }
        await check("finance report for 30 days and native CSV with range") {
            let resource=try entry("/finance/summary")
            let response=try await resource.fetch(session)
            guard let row=response as? AdminRecord else { throw Failure.contract }
            try require(["totalIncome","totalSettlement","totalWithdrawal","orderCount"].allSatisfy {row[$0] is NSNumber})
            let csv=AdminExport(rows:[row.merging(resource.query) { _,new in new }])
            try require(String(decoding:csv.data,as:UTF8.self).contains(OperationsCatalog.date(-29)))
        }
        await check("payout simulation create, replay, approve, unknown, resolve failed, retry success, verify events") {
            let resource=try entry("/finance/payout-sandbox")
            let create=OperationCatalog.create(resource,session:session)
            let started=try await send(session,create,values:["amountCents":"12.34"])
            let replay=try await send(session,create,values:["amountCents":"12.34"])
            let id=started.identifier
            try require(started["simulated"] as? Bool==true && id.hasPrefix("sandbox_") && replay.identifier==id)
            try require(started["amountCents"] as? Int==1234)
            for (cmd,outcome,next) in [("approve","","approved"),("submit","unknown","unknown"),("resolve","failed","failed"),("retry","success","success")] {
                let detail=try await session.object("GET",resource.endpoint+"/"+id)
                guard let row=detail["record"] as? AdminRecord else { throw Failure.contract }
                let actions=OperationCatalog.actions(resource,row:row,session:session)
                let command=actions.first { $0.fixed.firstText("action")==cmd }
                let updated=try await send(session,command,values:outcome.isEmpty ? [:] : ["outcome":outcome])
                try require(updated.firstText("status")==next)
            }
            let detail=try await session.object("GET",resource.endpoint+"/"+id)
            guard let events=detail["events"] as? [AdminRecord],let terminal=detail["record"] as? AdminRecord else { throw Failure.contract }
            try require(events.count>=7 && terminal["attempt"] as? Int==2 && terminal.firstText("status")=="success")
            try require(OperationCatalog.actions(resource,row:terminal,session:session).isEmpty)
        }
    }

    static func gallery(_ session:AdminSession) async {
        await check("temple image upload, add to gallery, fetch list, remove, verify removed") {
            guard CommandLine.arguments.count==3 else { throw Failure.wrongFixture }
            let file=URL(fileURLWithPath:CommandLine.arguments[2])
            let root=TempleContract.gallery
            let before=try TempleContract.list(try await session.object("GET",root))
            try require(before.filter{$0.firstText("type")=="detail"}.count<9)
            let uploaded=try await session.uploadFile(file,endpoint:"/files/upload")
            let url=uploaded.firstText("url","fileUrl","path")
            try require(!url.isEmpty && CommerceImageInput.image(url,origin:origin) != nil)
            let body:AdminRecord=["url":url,"type":"detail","sort":93]
            _ = try await session.request("POST",root,body:body)
            let rows=try TempleContract.list(try await session.object("GET",root))
            guard let own=rows.first(where:{row in row.firstText("url")==url && !before.contains(where:{$0.identifier==row.identifier})}) else {throw Failure.contract}
            _ = try await session.request("DELETE",root+"/"+TempleContract.segment(own.identifier))
            let after=try TempleContract.list(try await session.object("GET",root))
            try require(after.count==before.count && !after.contains(where:{$0.identifier==own.identifier}))
        }
    }

    static func validateOrder(_ session:AdminSession) async throws -> (String,AdminRecord) {
        guard CommandLine.arguments.count>=3,CommandLine.arguments[2].range(of:#"^B[0-9]{12,30}$"#,options:.regularExpression) != nil else {throw Failure.wrongFixture}
        let id=CommandLine.arguments[2]
        let row=try await session.object("GET",TempleList.bookings.endpoint+"/"+id)
        guard row.identifier==id,row.firstText("masterId").isEmpty,row.firstText("paymentStatus")=="success",
              row.firstText("templeId")=="T001" else { throw Failure.wrongFixture }
        return (id,row)
    }

    static func fulfill(_ session:AdminSession) async {
        await check("whole-temple booking state and progress") {
            let (id,row)=try await validateOrder(session)
            let root=TempleList.bookings.endpoint+"/"+id
            var status=row.firstText("status")
            for (before,step,after) in [("pending","confirm","confirmed"),("confirmed","start","in_progress")] where status==before {
                _ = try await session.request("PUT",root+"/"+step,body:["remark":"本机履约检查"])
                let current=try await session.object("GET",root)
                status=current.firstText("status")
                try require(status==after)
                print("PASS booking",step,after)
            }
            try require(status=="in_progress")
            var draft=TempleProgressDraft()
            draft.text="本机阶段进度核验"+key
            let request=try draft.payload(receipt:false)
            for _ in 0...1 { _ = try await session.request("POST","/bookings/"+id+"/progress/update",body:request) }
            let service=try await session.object("GET","/bookings/"+id+"/fulfillment")
            let matches=(service["records"] as? [AdminRecord] ?? []).filter { $0.firstText("content")==draft.text }
            try require(matches.count==1)
            print("PASS progress replay idempotent")
        }
        await check("whole-temple consultation and text replay") {
            let (id,_)=try await validateOrder(session)
            let path="/chats/"+id
            let room=try await session.object("GET",path)
            try require(room["canChat"] as? Bool==true)
            let msg=["clientMessageId":UUID().uuidString,"content":"仅在本机核对全院沟通"]
            let first=try await session.object("POST",path+"/messages",body:msg)
            let again=try await session.object("POST",path+"/messages",body:msg)
            try require(first.identifier==again.identifier && !first.identifier.isEmpty)
            let page=try await session.object("GET",path+"/messages",query:["size":"100"])
            try require((page["list"] as? [AdminRecord] ?? []).contains(where:{$0.identifier==first.identifier}))
        }
        await check("receipt upload, publish, read back status and attachment") {
            let (id,row)=try await validateOrder(session)
            guard row.firstText("status")=="in_progress", CommandLine.arguments.count==4 else {throw Failure.wrongFixture}
            let file=URL(fileURLWithPath:CommandLine.arguments[3])
            let path="/bookings/"+id
            let record=try await session.uploadFile(file,endpoint:path+"/receipt-files")
            try require(!record.identifier.isEmpty)
            var receipt=TempleProgressDraft()
            receipt.text="本机验收，已完成服务并附图片凭证。"
            receipt.files=[.init(id:record.identifier,name:file.lastPathComponent)]
            _ = try await session.request("POST",path+"/receipts",body:receipt.payload(receipt:true))
            let service=try await session.object("GET",path+"/fulfillment")
            try require(service.firstText("status")=="pending_receipt")
            let receipts=service["receipts"] as? [AdminRecord] ?? []
            let files=receipts.flatMap { ($0["files"] as? [AdminRecord]) ?? [] }
            try require(files.contains(where:{$0.identifier==record.identifier}))
            let bytes=try await session.attachment(path+"/receipt-files/"+record.identifier)
            try require(!bytes.isEmpty)
        }
    }

    static func reply(_ session:AdminSession) async {
        await check("booking review reply and readback") {
            let (id,row)=try await validateOrder(session)
            guard row.firstText("status")=="reviewed" else {throw Failure.wrongFixture}
            let path=TempleList.bookings.endpoint+"/"+id+"/review"
            let before=try await session.object("GET",path)
            guard before.firstText("masterReply").isEmpty else {throw Failure.wrongFixture}
            let text="感谢反馈，这是本机验收回复。"
            _ = try await session.request("PUT",path+"/reply",body:["masterReply":text])
            let after=try await session.object("GET",path)
            try require(after.firstText("masterReply")==text)
        }
    }

    static func reconcile(_ session:AdminSession) async {
        await check("platform mock receipt, order lookup, payment number lookup and no Stripe action") {
            guard CommandLine.arguments.count==3 else { throw Failure.wrongFixture }
            let booking=CommandLine.arguments[2]
            let source=try entry("/finance/payments")
            let byNo=try await source.fetch(session,term:booking)
            guard let row=source.rows(byNo).first(where:{$0.firstText("orderNo")==booking}) else {throw Failure.contract}
            let no=row.firstText("paymentNo")
            try require(row.firstText("channel")=="mock" && !no.isEmpty && row.firstText("status")=="success")
            try require(OperationCatalog.actions(source,row:row,session:session).isEmpty)
            let byReceipt=try await source.fetch(session,term:no)
            let match=source.rows(byReceipt)
            try require(match.count==1 && match[0].firstText("orderNo")==booking && match[0].firstText("paymentNo")==no)
            let order=try await session.object("GET","/admin/platform/service-orders/bookings/"+booking)
            try require(order.firstText("id")==booking && order.firstText("status")=="reviewed")
            let total=order["totalFee"] as? NSNumber
            let cents=row["amountCents"] as? Int
            try require(total != nil && cents==NSDecimalNumber(decimal:(total?.decimalValue ?? 0)*100).intValue)
            let data=try await session.object("GET","/admin/platform/service-orders/bookings/"+booking+"/fulfillment")
            let receipts=data["receipts"] as? [AdminRecord] ?? []
            try require(receipts.count==2)
        }
        await check("usage reports return all five boards, seven and thirty day windows") {
            for period in ["7","30"] {
                for scope in ["","ios","h5"] {
                    let data=try await session.object("GET","/admin/users/analytics/boards",query:["days":period,"client":scope])
                    let boards=data["boards"] as? [AdminRecord] ?? []
                    try require(Set(boards.map{$0.firstText("board")})==Set(["wish","shop","diy","ai","points"]))
                    try require((data["trend"] as? [AdminRecord])?.count==Int(period))
                }
            }
        }
    }

    static func application(_ session:AdminSession) async {
        for kind in ["temple","master"] {
            await check("onboarding "+kind+" proof, history, approval and readback") {
                guard CommandLine.arguments.count==4, let id=Int(CommandLine.arguments[kind=="temple" ? 2:3]) else { throw Failure.wrongFixture }
                let source=try entry("/onboarding/review")
                func row(_ state:String) async throws -> AdminRecord? {
                    let result=try await source.fetch(session,status:state)
                    return source.rows(result).first { $0.firstText("kind")==kind && $0["id"] as? Int==id }
                }
                if let submitted=try await row("submitted") {
                    guard let profile=submitted["profile"] as? AdminRecord,
                          profile.firstText("name").hasPrefix("本机验收"), profile.firstText("contact")=="仅本地测试",
                          let evidence=profile["evidenceIds"] as? [String], !evidence.isEmpty else {throw Failure.wrongFixture}
                    for asset in evidence {
                        let data=try await session.attachment("/auth/onboarding/evidence?id="+TempleContract.segment(asset))
                        try require(data.starts(with:Data("%PDF".utf8)))
                    }
                    print("PASS locked local evidence preview",kind)
                    let action=OperationCatalog.actions(source,row:submitted,session:session).first { $0.fixed["approve"] as? Bool==true }
                    let result=try await send(session,action,values:["note":"本机测试资料核对通过"])
                    try require(result["success"] as? Bool==true)
                }
                guard let approved=try await row("approved"), !approved.firstText("entityCode").isEmpty else {throw Failure.contract}
                let history=try await session.object("GET","/auth/onboarding/history",query:["id":String(id)])
                try require((history["list"] as? [AdminRecord] ?? []).count>=3)
                try require(OperationCatalog.actions(source,row:approved,session:session).isEmpty)
            }
        }
    }

    static func createProfile(_ session:AdminSession) async {
        await check("create independent temple-owned master for audit") {
            let tags=try TempleContract.list(try await session.object("GET","/beliefs/directory-tags")).compactMap(TempleTag.init)
            guard let tag=tags.first(where:{$0.belief=="han_buddhism" && $0.enabled}) else {throw Failure.wrongFixture}
            var draft=TempleMasterDraft()
            draft.name="本机指派"+key
            draft.layName="本机合成人员"
            draft.position="本机岗位"
            draft.codes=[tag.id]
            let body=try draft.payload(create:true,temple:session.templeID,organization:session.organization,catalog:tags)
            let response=try await session.object("POST",TempleList.masters.endpoint,body:body)
            let code=response.identifier
            try require(!code.isEmpty && code != "M001")
            let detail=try await session.object("GET",TempleList.masters.endpoint+"/"+code)
            try require(detail.firstText("dharmaName")==draft.name)
            print("FIXTURE",code)
        }
    }

    static func masterAudit(_ session:AdminSession) async {
        await check("audit the new temple-owned master and confirm certification") {
            guard CommandLine.arguments.count==3 else {throw Failure.wrongFixture}
            let code=CommandLine.arguments[2]
            let source=try entry("/master/review")
            let profile=try await session.object("GET","/admin/platform/masters/"+TempleContract.segment(code))
            guard profile.firstText("dharmaName").hasPrefix("本机指派") && profile.firstText("templeId")=="T001" else {throw Failure.wrongFixture}
            let pending=try await source.fetch(session,status:"pending")
            if let row=source.rows(pending).first(where:{ $0.firstText("masterCode")==code }) {
                let approve=OperationCatalog.actions(source,row:row,session:session).first { $0.endpoint.hasSuffix("/pass") }
                _ = try await send(session,approve,values:["auditRemark":"本机专用测试法师审核"])
            }
            let verified=try await source.fetch(session,status:"pass")
            try require(source.rows(verified).contains(where:{$0.firstText("masterCode")==code && $0.firstText("status")=="pass"}))
            let detail=try await session.object("GET","/admin/platform/masters/"+TempleContract.segment(code))
            try require(["已认证","certified"].contains(detail.firstText("authStatus")))
        }
    }

    static func assignment(_ session:AdminSession) async {
        await check("eligible master invitation, exclusion, disable and restore") {
            guard CommandLine.arguments.count==3 else {throw Failure.wrongFixture}
            let code=CommandLine.arguments[2]
            let path=TempleContract.accounts
            func list(_ suffix:String) async throws -> [AdminRecord] {
                try TempleContract.list(try await session.object("GET",path+suffix))
            }
            let candidates=try await list("/candidates")
            if let owner=candidates.first(where:{$0.firstText("code")==code}) {
                guard owner.firstText("name").hasPrefix("本机指派") else { throw Failure.wrongFixture }
                let name="apple_local_"+key
                let payload=try TempleContract.invite(master:code,candidates:candidates,username:name,email:name+"@local.askxuan.test")
                _ = try await session.request("POST",path,body:payload)
                print("PASS assigned to dedicated candidate")
            }
            guard var invitation=try await list("").first(where:{$0.firstText("masterCode")==code}),
                  invitation.firstText("username").hasPrefix("apple_local_"), let id=invitation["id"] as? Int else {throw Failure.wrongFixture}
            try require(try await !list("/candidates").contains(where:{$0.firstText("code")==code}))
            let status=invitation.firstText("status")
            try require(["pending","activated"].contains(status))
            for action in ["revoke","restore"] {
                guard TempleContract.accountChange(invitation)==action else {throw Failure.missingAction}
                _ = try await session.request("POST",path+"/"+action,body:["id":id])
                guard let updated=try await list("").first(where:{$0["id"] as? Int==id}) else {throw Failure.contract}
                try require(updated.firstText("status")==((action=="revoke") ? "revoked":status))
                invitation=updated
            }
        }
    }

    static func more(_ session:AdminSession) async {
        await check("delegated read role, account, session invalidation, disable, restore, disable") {
            let roles="/admin/auth/roles"
            let accounts="/admin/auth/accounts"
            let code="qa_reader_"+key
            let username="qa_member_"+key
            _=try await session.request("POST",roles,body:["name":"本机商品观察岗"+key,"description":"临时只读岗位","code":code])
            let found=try await session.object("GET",roles)
            guard let role=(found["list"] as? [AdminRecord])?.first(where:{$0.firstText("code")==code}),
                  let roleID=role["id"] as? Int else {throw Failure.contract}
            let permissions=roles+"/"+String(roleID)+"/permissions"
            let state=try await session.object("GET",permissions)
            guard state["editable"] as? Bool==true,let rev=state["revision"] as? Int else {throw Failure.contract}
            let desired=["platform.products.read"]
            _=try await session.request("PUT",permissions,body:["permissionCodes":desired,"revision":rev] as AdminRecord)
            let saved=try await session.object("GET",permissions)
            try require(saved["permissionCodes"] as? [String]==desired)
            let body:AdminRecord=["account":username,"password":"Q1a" + UUID().uuidString,"name":"本机只读验收","roleId":roleID,"shopId":0,"templeId":"","masterId":""]
            _=try await session.request("POST",accounts,body:body)
            let list=try await session.object("GET",accounts,query:["keyword":username,"page":"1","size":"20"])
            guard let row=(list["list"] as? [AdminRecord])?.first(where:{$0.firstText("account")==username}),
                  let id=row["id"] as? Int else {throw Failure.contract}
            let endpoint=accounts+"/"+String(id)
            _=try await session.request("POST",endpoint+"/revoke-sessions")
            for status in ["disabled","enabled","disabled"] {
                _=try await session.request("PUT",endpoint+"/status",body:["status":status])
                let result=try await session.object("GET",endpoint)
                let updated=result["account"] as? AdminRecord ?? result
                try require(updated.firstText("status")==status)
            }
            let metadata=try await session.object("GET",permissions)
            guard let revision=metadata["revision"] as? Int else {throw Failure.contract}
            _=try await session.request("PUT",permissions,body:["permissionCodes":[String](),"revision":revision] as AdminRecord)
            let verified=try await session.object("GET",permissions)
            try require((verified["permissionCodes"] as? [String])?.isEmpty==true)
        }
        await check("marketing activity, publish, filter, deactivate, verify configuration") {
            let source=try entry("/marketing/activity")
            let name="本机验证活动"+key
            let values=["name":name,"type":"festival","startTime":OperationsCatalog.date(11)+" 10:30:00",
                        "endTime":OperationsCatalog.date(14)+" 11:00:00","config":#"{"description":"节日测试"}"#]
            let created=try await send(session,OperationCatalog.create(source,session:session),values:values)
            let id=created.identifier
            try require(!id.isEmpty)
            for desired in ["disabled","enabled","disabled"] {
                let data=try await source.fetch(session,filters:["type":"festival"],size:100)
                guard let row=source.rows(data).first(where:{$0.identifier==id && $0.firstText("name")==name}) else {throw Failure.contract}
                if row.firstText("status") != desired {
                    let action=OperationCatalog.actions(source,row:row,session:session).first { $0.fixed.firstText("status")==desired }
                    try await send(session,action)
                }
            }
            let result=try await source.fetch(session,status:"disabled",filters:["type":"festival"],size:100)
            try require(source.rows(result).contains(where:{$0.identifier==id && $0.firstText("config").contains("节日测试")}))
        }
    }

    static func preview(_ session: AdminSession) async {
        await check("AI draft trial and one-case preview evaluation with local mock provider") {
            let draft=AgentDraft()
            defer { draft.stopMonitoring() }
            await draft.load(session)
            if !draft.error.isEmpty { throw AdminIssue(draft.error) }
            try require(draft.enabled.contains("general"))
            print("PASS loaded local draft, general enabled")
            let revision=draft.revision
            let original=draft.fields.firstText("name")
            draft.set("name","本机试答"+key)
            draft.select("general",mode:"classic")
            draft.question="请介绍寺院开放日的参访礼仪。"
            try require(draft.needsPreview && draft.dirty)
            draft.operate(.start,session:session)
            for _ in 0..<200 {
                if !draft.processing {break}
                try await Task.sleep(for:.milliseconds(120))
            }
            if !draft.trialError.isEmpty {throw AdminIssue(draft.trialError)}
            print("CHECK draft",draft.trialStatus,draft.result.firstText("source"))
            try require(draft.trialStatus=="completed" && draft.result.firstText("source")=="preview")
            print("PASS temporary AI draft trial completed with mock provider")
            var sample=EvaluationSample(skill:"general",question:draft.question)
            sample.name="本机验证"+key
            draft.set("evaluation",[try sample.record()])
            await draft.evaluate(session)
            for _ in 0..<250 {
                if !draft.evaluating {break}
                try await Task.sleep(for:.milliseconds(120))
            }
            if !draft.evaluationError.isEmpty {throw AdminIssue(draft.evaluationError)}
            let final=draft.evaluation
            let current=try await session.object("GET","/ai/admin/agent")
            try require(current["revision"] as? Int==revision && (current["draft"] as? AdminRecord)?.firstText("name")==original)
            print("PASS server configuration unchanged after evaluation")
            let results=final["results"] as? [AdminRecord] ?? []
            print("CHECK evaluation",final.firstText("engine"),final.firstText("status"),"cases",final.firstText("total"))
            try require(!draft.evaluating && final.firstText("status")=="passed" && final["preview"] as? Bool==true)
            try require(results.count==1 && results[0]["passed"] as? Bool==true)
        }
    }

    static func wallet(_ session:AdminSession) async {
        await check("temple mock ledger payout, replay and status readback") {
            let (booking,record)=try await validateOrder(session)
            guard record.firstText("paymentChannel")=="mock" && record.firstText("status")=="reviewed" else {throw Failure.wrongFixture}
            func read() async throws -> AdminRecord {
                try await session.object("GET",TempleContract.ledger,query:["mode":"demo","page":"1"])
            }
            let ledger=try await read()
            guard let row=(ledger["settlements"] as? [AdminRecord])?.first(where:{$0.firstText("sourceNo")==booking}),
                  row.firstText("channel")=="mock", row.firstText("paymentStatus")=="success", let id=row["id"] as? Int,
                  TempleContract.canSimulate(mode:"demo",admin:true,wallet:ledger,entry:row) else {throw Failure.wrongFixture}
            for _ in 0...1 {
                let outcome=try await session.object("POST",TempleContract.ledger+"/simulate-payout",body:["settlementId":id])
                try require(outcome.firstText("mode")=="demo" && outcome.firstText("status")=="success")
            }
            let result=try await read()
            guard let updated=(result["settlements"] as? [AdminRecord])?.first(where:{$0.firstText("sourceNo")==booking}),
                  updated.firstText("status")=="paid" else {throw Failure.contract}
            try require(!TempleContract.canSimulate(mode:"demo",admin:true,wallet:result,entry:updated))
            let payments=(result["withdrawals"] as? [AdminRecord] ?? []).filter {$0.firstText("number")=="DEMO-WD-"+String(id)}
            try require(payments.count==1 && payments[0].firstText("status")=="success" && payments[0].firstText("amountCents")==updated.firstText("netCents"))
        }
    }

    static func afterSale(_ session:AdminSession) async {
        await check("mock shop order review and refund request") {
            guard CommandLine.arguments.count==5,let order=Int(CommandLine.arguments[2]),
                  let id=Int(CommandLine.arguments[3]),CommandLine.arguments[4].hasPrefix("仅本机退货") else {throw Failure.wrongFixture}
            let source=try entry("/commerce/returns")
            let detail=source.endpoint+"/"+String(id)
            var sale=try await session.object("GET",detail)
            guard sale.firstText("reason")==CommandLine.arguments[4],sale["orderId"] as? Int==order else {throw Failure.wrongFixture}
            let original=try await session.object("GET","/admin/orders/"+String(order))
            let ledger=try entry("/finance/payments")
            let results=try await ledger.fetch(session,term:original.firstText("orderNo"))
            guard ledger.rows(results).contains(where:{$0.firstText("channel")=="mock" && $0.firstText("status")=="success"}) else {throw Failure.wrongFixture}
            if sale.firstText("status")=="pending_review" {
                let review=OperationCatalog.actions(source,row:sale,session:session).first { $0.fixed.firstText("action")=="approve" }
                try await send(session,review,values:["reason":"仅本机验证，无需寄回"])
                sale=try await session.object("GET",detail)
                try require(sale.firstText("reviewNote")=="仅本机验证，无需寄回")
                print("PASS approval instructions returned to buyer")
            }
            guard sale.firstText("status")=="return_received",let money=sale["refundAmount"] as? NSNumber else {throw Failure.contract}
            let refund=OperationCatalog.actions(source,row:sale,session:session).first { $0.endpoint.hasSuffix("/refund") }
            try await send(session,refund,values:["amount":String(format:"%.2f",money.doubleValue)])
            let updated=try await session.object("GET",detail)
            try require(["refunding","completed"].contains(updated.firstText("status")))
        }
    }
}
