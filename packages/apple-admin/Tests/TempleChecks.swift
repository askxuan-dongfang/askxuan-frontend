import Foundation

// From packages/apple-admin:
// swiftc ../localization/native/AppLanguage.swift Identity/Admin{Directory.generated,Access,Session}.swift \
//   Workspace/{AdminDisplay,ResourceCatalog,TempleContracts}.swift Tests/TempleChecks.swift -o "$TMPDIR/temple-check"
// "$TMPDIR/temple-check"
@main struct TempleChecks {
    static func main() throws {
        var count = 0
        func check(_ condition: Bool, _ name: String) {
            precondition(condition, name)
            count += 1
        }
        let applicant = try AdminAccess(role: .temple, response:["clientId":"temple-admin","roles":["temple_applicant"]], garden:false)
        check(applicant.canOpen("/onboarding") && !applicant.canOpen("/masters/accounts"), "applicant isolation")
        let admin = try AdminAccess(role: .temple, response:["clientId":"temple-admin","roles":["temple_admin"],"templeCode":"local"], garden:false)
        check(admin.groups.count == 7 && admin.groups.flatMap(\.items).count == 16, "web menu")
        check(["/masters/edit","/masters/edit/1","/services/edit/1","/bookings/1","/blessing-tasks/1","/team"].allSatisfy(admin.canOpen), "detail and legacy routes")
        check(!admin.canOpen("/admin/bookings") && !admin.canOpen("/bookings/../settings"), "foreign routes denied")
        let masters = TempleList.masters.query(temple:"local",page:3,size:50,filter:"on_shelf",rating:0,search:"")
        check(masters == ["templeId":"local","page":"3","size":"50","status":"on_shelf"], "master paging")
        let journeys = TempleList.journeys.query(temple:"local",page:1,size:20,filter:"revision",rating:0,search:"  ABC ")
        check(journeys == ["filter":"revision","page":"1","q":"ABC"], "journeys server search")
        let reviews = TempleList.reviews.query(temple:"local",page:1,size:20,filter:"hidden",rating:4,search:"")
        check(reviews == ["targetType":"booking","page":"1","size":"20","status":"hidden","rating":"4"], "review lookup")
        check(TempleContract.exceptionKey("booking"," ABC-9 ") == "booking:ABC-9", "exception source trim")
        check(TempleContract.exceptionKey("blessing","123") == "blessing:123", "task history")
        check(TempleContract.exceptionKey("blessing","123/other") == nil, "bad id")
        check(TempleContract.exceptionKey("other","123") == nil, "wrong domain")
        check(TempleContract.segment("booking:ABC/1") == "booking%3AABC%2F1", "path segment encoding")
        check(TempleContract.pictures("[\"/a.jpg\"]") == ["/a.jpg"], "review image JSON string")
        check(TempleContract.pictures(["/b.jpg"]) == ["/b.jpg"], "booking image array")
        check((try? TempleContract.list([:])) == nil, "incomplete list")
        check(TempleContract.accountChange(["status":"pending"]) == "revoke", "pending account")
        check(TempleContract.accountChange(["status":"activated"]) == "revoke", "active account")
        check(TempleContract.accountChange(["status":"revoked"]) == "restore", "restore")
        check(TempleContract.accountChange(["status":"revoked","platformDisabled":true]) == nil, "platform lock")
        check(TempleContract.accountChange(["status":"unknown"]) == nil, "unknown account state")
        let candidates: [AdminRecord] = [["code":"demo"]]
        let invite = try TempleContract.invite(master:"demo", candidates:candidates, username:"staff_1", email:"test@example.invalid")
        check(invite.firstText("masterCode") == "demo" && invite["password"] == nil, "invite has no initial password")
        check((try? TempleContract.invite(master:"other", candidates:candidates, username:"staff_1", email:"test@example.invalid")) == nil, "candidate restriction")
        for name in ["bad","UPPER","1first",String(repeating:"a",count:33),"user.name"] {
            check((try? TempleContract.invite(master:"demo",candidates:candidates,username:name,email:"test@example.invalid")) == nil, "invalid username")
        }
        let tags = [
            ["code":"one","group":"tradition","status":"enabled","beliefCode":"taoism"],
            ["code":"two","group":"tradition","status":"disabled","beliefCode":"daoism"],
            ["code":"three","group":"tradition","status":"enabled","beliefCode":"folk"],
            ["code":"four","group":"position","status":"enabled","beliefCode":"daoism"]
        ].compactMap(TempleTag.init)
        var draft = TempleMasterDraft(["dharmaName":"法号","layName":"姓名","position":"职位","beliefCode":"taoism","traditionCodes":["one"]])
        let create = try draft.payload(create:true,temple:"T",organization:"测试",catalog:tags)
        check(create.firstText("beliefCode") == "daoism" && create.firstText("type") == "道教", "canonical belief")
        check(create["traditionCodes"] as? [String] == ["one"], "affiliation on create")
        for codes in [[],["one","one"],["two"],["three"],["four"],["unknown"]] {
            draft.codes = codes
            check((try? draft.payload(create:true,temple:"T",organization:"测试",catalog:tags)) == nil, "invalid affiliation")
        }
        let update = try draft.payload(create:false,temple:"T",organization:"测试",catalog:tags)
        check(update["traditionCodes"] == nil && update["beliefCode"] == nil && update["templeId"] == nil, "editing must omit admin-owned affiliations")
        let shifts = try TempleContract.schedule(["10:00-11:00","09:00-10:00"])
        check(shifts == ["09:00-10:00","10:00-11:00"], "adjacent slots allowed")
        for invalid in [["08:00-12:00","10:00-13:00"],["12:00-12:00"],["24:01-25:10"],["99:00"],Array(repeating:"10:00-12:00",count:13)] {
            check((try? TempleContract.schedule(invalid)) == nil, "reject invalid roster")
        }
        var stage = TempleProgressDraft()
        stage.text = "执行中"
        let progress = try stage.payload(receipt:false)
        let replay = try stage.payload(receipt:false)
        check(progress.firstText("id") == replay.firstText("id") && UUID(uuidString: progress.firstText("id")) != nil, "stable retry")
        check((try? stage.payload(receipt:true)) == nil, "short receipt")
        stage.text = "本次服务已经完成"
        check((try? stage.payload(receipt:true)) == nil, "receipt requires files")
        check(stage.requestID.uuidString != progress.firstText("id"), "content changes refresh progress id")
        let before = stage.requestID
        stage.files = [.init(id:"one",name:"a.jpg")]
        check(stage.requestID != before, "attachment changes refresh progress id")
        let receipt = try stage.payload(receipt:true)
        check(receipt["content"] == nil && receipt["id"] == nil && receipt["fileIds"] as? [String] == ["one"], "receipt shape")
        stage.files = (1...9).map { .init(id:String($0),name:"sample.jpg") }
        check((try? stage.payload(receipt:true)) == nil, "reject ninth file")
        stage.files = []
        stage.text = String(repeating:"字",count:2001)
        check((try? stage.payload(receipt:false)) == nil, "stage maximum")
        let wallet: AdminRecord = ["recordMode":"demo","withdrawEnabled":true]
        let entry: AdminRecord = ["id":7,"status":"confirmed"]
        check(TempleContract.canSimulate(mode:"demo",admin:true,wallet:wallet,entry:entry), "demo enabled")
        check(!TempleContract.canSimulate(mode:"accounting_only",admin:true,wallet:wallet,entry:entry), "no accounting payouts")
        check(!TempleContract.canSimulate(mode:"demo",admin:false,wallet:wallet,entry:entry), "role gate")
        check(!TempleContract.canSimulate(mode:"demo",admin:true,wallet:["recordMode":"accounting_only","withdrawEnabled":true],entry:entry), "mode mismatch")
        check(!TempleContract.canSimulate(mode:"demo",admin:true,wallet:wallet,entry:["id":7,"status":"paid"]), "paid settlement")
        let report = try TempleReportData(["revenueStats":["contractCents":10001,"templeCents":9000,"masterCents":1001,"bookingCount":1,"completedCount":1],
                                           "bookingTrend":[["date":"2026-12-01","bookings":1,"contractCents":10001] as AdminRecord],
                                           "masterRanking":[],"serviceDistribution":[]], settlements:false)
        let csv = String(decoding: report.csv(organization:"=x,\"a\"",query:["startTime":"2026-12-01"]),as:UTF8.self)
        check(csv.contains("100.01") && csv.contains("90.00") && csv.contains("10.01"), "exact cents")
        check(csv.contains("\"'=x,\"\"a\"\"\"") && csv.contains("2026-12-01"), "export safety and applied date")
        check((try? TempleReportData(["totalIncome": 0], settlements:false)) == nil, "reject stale booking metrics")
        check((try? TempleReportData(["groups":[["count":1]]], settlements:true)) == nil, "reject incomplete settlement")
        let settlement = try TempleReportData(["groups":[["count":1,"sourceType":"diy_order","status":"paid","grossCents":156,"commissionCents":6,"netCents":150] as AdminRecord]], settlements:true)
        let settlementCSV = String(decoding:settlement.csv(organization:"测试",query:["mode":"demo"]),as:UTF8.self)
        check(settlementCSV.contains("DIY 加持") && settlementCSV.contains("1.50") && settlementCSV.contains("账面已结算"), "group export")
        print("Temple contracts PASS · \(count) checks")
    }
}
