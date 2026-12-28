import Foundation

@main struct DirectoryChecks {
    static func main() throws {
        var count = 0
        func check(_ condition: Bool, _ message: String) {
            precondition(condition, message)
            count += 1
        }
        var plan = try ServicePlan(["serviceCode":"S004","price":88.5,"timeSlots":["08:15-09:00","10:00-11:00"],
                                    "intentMode":"inherit","intentTags":["ignored"]])
        check(plan.slots.map(\.id) == ["slot_01","slot_02"],"legacy ranges")
        check(plan.slots.first?.start == "08:15","preserve irregular time")
        let edit = try plan.payload(create:false)
        check(edit["serviceCode"] == nil && edit["intentTags"] == nil,"omit identity and inherited tags on update")
        check(edit["price"] as? NSDecimalNumber == NSDecimalNumber(string:"88.50"),"decimal price")
        plan.slots.removeFirst()
        plan.appendSlot()
        check(plan.slots.last?.id == "slot_03" && plan.slots.last?.range == "11:00-12:00","no slot code reuse")
        plan.slots[0].enabled = false
        plan.slots[0].mode = "proxy"
        plan.slots[1].mode = "onsite"
        plan.slots.reverse()
        plan.custom = true
        plan.tags = ["b","a","b"]
        let create = try plan.payload(create:true)
        check(create.firstText("serviceCode") == "S004" && create["intentTags"] as? [String] == ["a","b"],"custom creation")
        check(create["timeSlots"] as? [String] == ["11:00-12:00","10:00-11:00"],"order")
        let slots = create["slots"] as! [AdminRecord]
        check(slots[1].firstText("code") == "slot_02" && slots[1].firstText("sort") == "2","stable code after reorder")
        check(slots[1].firstText("status") == "disabled" && slots[1].firstText("participationMode") == "proxy","availability")
        let replay = try ServicePlan(create)
        check(replay.slots == plan.slots && replay.tags == plan.tags,"structured roundtrip")
        check(JSONSerialization.isValidJSONObject(create),"JSON encoding")
        for price in ["-1","3.244","12e2","","1,2","0."] {
            var invalid = plan
            invalid.price = price
            check((try? invalid.payload(create:true)) == nil,"reject invalid price")
        }
        plan.price = "0"
        plan.slots[1].capacity = 0
        check((try? plan.payload(create:true)) == nil,"reject zero capacity")
        plan.slots[1].capacity = 1
        plan.slots[1].start = plan.slots[1].end
        check((try? plan.payload(create:false)) == nil,"reject zero duration")
        plan.slots = []
        plan.tags = []
        let empty = try plan.payload(create:false)
        check(empty["intentTags"] as? [String] == [] && empty["timeSlots"] as? [String] == [],"explicit clear")
        check((try? ServicePlan(["slots":[["code":"1"],["code":"1"]]])) == nil,"reject duplicate server codes")
        print("Temple service plans PASS · \(count) checks.")
        count = 0

        var region = ProviderDirectory(field:.region,kind:"master",id:"m1",
            provider:["manageBy":"temple","regionInherited":true,"regionCode":"hz"],
            list:[["code":"hz","status":"enabled"],["code":"old","status":"disabled"]],assignment:[])
        check(region.endpoint == "/admin/platform/regions/providers/master/m1","region assignment")
        check(region.selected.isEmpty && region.fallback == "跟随所属寺院","inherited region")
        region.choose("old")
        check(!region.dirty,"cannot choose disabled region")
        region.choose("hz")
        check(region.body["regionCode"] as? String == "hz" && region.dirty,"explicit override")
        region.choose("")
        check(region.body["regionCode"] as? String == "" && !region.dirty,"restore inheritance")
        var tags: [AdminRecord] = (1...14).map { ["group":"tradition","code":"d\($0)","beliefCode":"daoism","status":"enabled"] }
        tags.append(contentsOf:[["group":"tradition","code":"cross","beliefCode":"folk","status":"enabled"],
                                ["group":"tradition","code":"other","beliefCode":"folk","status":"enabled"],
                                ["group":"position","code":"position","beliefCode":"daoism","status":"enabled"]])
        var directory = ProviderDirectory(field:.traditions,kind:"temple",id:"t1",
            provider:["beliefCode":"taoism"],list:tags,assignment:["cross","missing"])
        check(directory.endpoint == "/admin/platform/beliefs/directory-tags/providers/temple/t1","tag assignment")
        check(directory.choices.filter(\.historical).map(\.id) == ["cross","missing"],"preserve historical tags")
        check(directory.choices.count == 16,"normalize belief and omit other groups")
        directory.choose("other")
        check(!directory.dirty,"reject unlisted values")
        for i in 1...14 { directory.choose("d\(i)") }
        check(directory.selected.count == 12 && directory.selected.contains("missing"),"limit and preserve")
        for code in directory.selected { directory.choose(code) }
        check(directory.removal && directory.body["codes"] as? [String] == [],"clear links")
        print("Platform directory PASS · \(count) checks.")
    }
}
