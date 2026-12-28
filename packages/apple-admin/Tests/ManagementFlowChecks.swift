// Compile as a standalone test using the extracted production models in Tests/README.md.
import Foundation

@main @MainActor enum ManagementFlowChecks {
    static func main() throws {
        var count=0
        func check(_ value: Bool, _ label:String) {
            precondition(value,label)
            count += 1
        }

        let link=URL(string:"askxuan-temple://open/temple/reviews?rating=5&page=2&size=50&status=normal&q=%E5%A4%A7%E5%B8%88&token=ignore")!
        check(AdminRoutes.parameters(link)==["rating":"5","page":"2","size":"50","status":"normal","q":"大师"],"rating and search")
        check(AdminRoutes.parameters(URL(string:"askxuan-temple://open/temple/bookings?rating=6&page=-10&size=35&masterId=bad%2Fcode")!).isEmpty,"invalid filter values")
        let work=AdminRoutes.parameters(URL(string:"askxuan-admin://open/admin/marketing/garden?work=%E6%98%8E%E7%81%AF&site=21")!)
        check(work==["work":"明灯","site":"21"],"work and site")
        check(AdminRoutes.parameters(URL(string:"askxuan-admin://open/admin/ai/tools?tool=search")!)["tool"]=="search","search tools")
        check(AdminRoutes.parameters(URL(string:"askxuan-admin://open/admin/finance/reconcile?applicantType=master")!)["applicantType"]=="master","withdrawal type")
        check(AdminRoutes.canonical("/team",role:.temple)=="/settings","temple old path")
        check(AdminRoutes.canonical("/ai/connections/knowledge",role:.platform)=="/ai/connections/models","model settings alias")
        let status=OperationsCatalog.sections("/commerce/diy-orders",templeID:"")[0].stateChoices
        check(["awaiting_blessing","blessing_in_progress","blessing_completed"].allSatisfy(status.contains),"DIY order states")
        let states=OperationsCatalog.sections("/commerce/returns",templeID:"")[0].stateChoices
        check(["return_received","refunding","completed"].allSatisfy(states.contains),"return states")
        check(!OperationsCatalog.sections("/finance/summary",templeID:"")[0].pages,"aggregate is not paged")
        check(OperationsCatalog.sections("/master/review",templeID:"")[0].stateChoices.contains("pass"),"certified master status")
        check(OperationsCatalog.sections("/temple/review",templeID:"")[0].stateChoices.contains("final_pass"),"final temple status")
        check(AdminDisplay.value("mock","paymentChannel")=="模拟支付","mock payment channel")
        check(AdminDisplay.value("success","paymentStatus")=="已支付","paid label")
        check(AdminDisplay.paymentLabel(["paymentChannel":"mock"])?.contains("无真实资金")==true,"simulated balance note")
        check(AdminDisplay.paymentLabel(["channel":"stripe","live":false])=="Stripe 测试","test stripe")
        check(AdminDisplay.visible("paymentNo") && AdminDisplay.visible("receiptNo"),"preserve useful numbers")
        check(!AdminDisplay.visible("slotCode") && !AdminDisplay.visible("designSnapshot") && !AdminDisplay.visible("requestId"),"hide technical metadata")
        check(AdminDisplay.label("meritMoneyTier")=="随喜档位","tier label")
        let carrier:AdminRecord=["id":5,"name":"测试","code":"EX","customerService":"000","sort":4,"logoUrl":"","status":"enabled"]
        let changed=ShippingPlan.toggle(ShippingPlan.express,row:carrier,status:"disabled")!
        check(changed["name"] as? String=="测试" && changed["sort"] as? Int==4 && changed["status"] as? String=="disabled","express full update")
        check(changed["code"]==nil && changed["id"]==nil,"no immutable carrier fields")
        check(ShippingPlan.toggle(ShippingPlan.express,row:["id":4],status:"disabled")==nil,"incomplete carrier")
        let charge:AdminRecord=["name":"本机测试","type":"by_piece","freeShipping":0,"config":ShippingPlan.sample]
        let update=ShippingPlan.toggle(ShippingPlan.freight,row:charge,status:"disabled")!
        check(update["freeShipping"] as? Int==0 && update.firstText("config")==ShippingPlan.sample,"preserve charge")
        try ShippingPlan.validate(update)
        let nested=charge.merging(["config":#"{"default":{"first":1,"firstFee":9.5,"next":2,"nextFee":1},"regions":{"浙江":{"first":1,"firstFee":2,"next":5,"nextFee":0.1}}}"#]) { _,v in v }
        try ShippingPlan.validate(nested)
        for text in ["broken","{}","[]",#"{"first":1,"firstFee":2,"next":0,"nextFee":1}"#,
                     #"{"first":1,"firstFee":-0.01,"next":1,"nextFee":0}"#,
                     #"{"first":1,"firstFee":1,"next":2,"nextFee":1,"regions":{"浙江":{}}}"#] {
            let entry=charge.merging(["config":text]) { _,v in v }
            check((try? ShippingPlan.validate(entry))==nil,"invalid charge")
        }
        let flag=InputSpec("freeShipping",.switchFlag)
        check(try flag.decode("true") as? Int==1,"free delivery")
        check(try flag.decode("false") as? Int==0,"charged delivery")
        let company=InputSpec("expressCompany",.pick(ShippingPlan.carriers))
        check(try company.decode("顺丰速运") as? String=="顺丰速运","carrier")
        check((try? company.decode("假"))==nil,"unsupported carrier")
        let bank="6222123456789100"
        check(AdminDisplay.value(bank,"bankCard")=="6222 **** **** 9100","masked bank account")
        let csv=AdminExport(rows:[["bankCard":bank,"status":"pending"]])
        check(!String(decoding:csv.data,as:UTF8.self).contains(bank),"masked export")
        let sandbox=Operation("sandbox","POST","/admin/finance/payout-sandbox",OperationCatalog.inputs("/admin/finance/payout-sandbox"))
        let body=try sandbox.payload(["amountCents":"12.34"])
        check(body["amountCents"] as? Int==1234,"yuan in cents")
        for invalid in ["0.0001","0","-2","10000.01"] {
            check((try? sandbox.payload(["amountCents":invalid])) == nil,"invalid sandbox amount")
        }
        let request=SandboxRequest.reusing(nil,body:body)
        check(SandboxRequest.reusing(request,body:body).id==request.id,"same command retry")
        check(SandboxRequest.reusing(request,body:["amountCents":321]).id != request.id,"changed amount")
        let command=SandboxRequest.reusing(nil,body:["outcome":"failed"])
        check(SandboxRequest.reusing(command,body:["outcome":"unknown"]).id != command.id,"changed outcome")
        let refund=Operation("refund","PUT","/admin/orders/returns/1/refund",[.init("amount",.number)],initial:["refundAmount":25.3])
        check(try refund.payload(["amount":"25.30"])["amount"] as? Double==25.3,"approved refund amount")
        for invalid in ["0","NaN","25.31","1.234"] {
            check((try? refund.payload(["amount":invalid]))==nil,"refund limit")
        }
        let region=Operation("region","POST","/admin/platform/regions",OperationCatalog.inputs("/admin/platform/regions"))
        let valid=["code":"hz_a","status":"enabled","sort":"42","name":"地区甲"]
        _ = try region.payload(valid)
        check((try? region.payload(valid.merging(["code":"-Z"]) { _,v in v }))==nil,"invalid region")
        check((try? region.payload(valid.merging(["sort":"10000"]) { _,v in v }))==nil,"region sort")
        let dates=[["date":"2026-12-21","users":43],["date":"2026-12-22","users":2],["date":"2026-12-23","users":3]] as [AdminRecord]
        let observed=BoardMetrics.days(dates,from:"2026-12-22")
        check(BoardMetrics.periods==[7,30],"supported periods")
        check(BoardMetrics.days(dates,from:"").isEmpty,"no samples")
        check(BoardMetrics.mean(observed,key:"users")=="2.5","daily mean over covered period")
        check(BoardMetrics.mean([],key:"users")=="—","empty period")
        check(BoardMetrics.rate(["matched":2,"total":0])=="—","no denominator")
        check(BoardMetrics.rate(["matched":2,"total":3]).contains("2／3"),"visible denominator")
        check(BoardMetrics.duration(nil)=="—" && BoardMetrics.duration(124500)=="2:05","seconds and minutes")
        let nestedDesign = #"{"designData":"{\"version\":2,\"beads\":[{\"position\":0,\"materialId\":7}]}"}"#
        check(try BraceletSnapshot.order(nestedDesign).beads.count==1,"nested order snapshot")
        check(try BraceletSnapshot.order(#"[{"materialId":7,"quantity":3}]"#).beads.count==3,"legacy order")
        check((try? BraceletSnapshot.order("{}"))==nil,"malformed snapshot")
        print("PASS",count,"management workflow checks")
    }
}
