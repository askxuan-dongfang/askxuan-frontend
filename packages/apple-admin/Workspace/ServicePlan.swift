import Foundation

struct TempleSlot: Identifiable, Equatable {
    let id: String
    var label: String
    var start: String
    var end: String
    var capacity: Int
    var enabled: Bool
    var mode: String

    init(index:Int, record:AdminRecord = [:]) {
        let code = record.firstText("code")
        id = code.isEmpty ? String(format:"slot_%02d",index) : code
        label = record["label"] as? String ?? L10n.text("时段\(index)")
        start = record["startTime"] as? String ?? "09:00"
        end = record["endTime"] as? String ?? "10:00"
        capacity = record["capacity"] as? Int ?? 10
        enabled = record.firstText("status") != "disabled"
        mode = record.firstText("participationMode")
    }

    var range:String { start + "-" + end }

    func record(at index:Int) throws -> AdminRecord {
        let title = label.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !title.isEmpty else { throw AdminIssue("请填写时段名称") }
        guard (1...999).contains(capacity) else { throw AdminIssue("每个时段可预约 1 至 999 人") }
        guard [start,end].allSatisfy({ $0.range(of:#"^(?:[01]\d|2[0-3]):[0-5]\d$"#,options:.regularExpression) != nil }), start < end else {
            throw AdminIssue(title + "的结束时间应晚于开始时间")
        }
        return ["code":id,"label":title,"startTime":start,"endTime":end,"capacity":capacity,
                "participationMode":mode,"sort":index+1,"status":enabled ? "enabled":"disabled"]
    }
}

struct ServicePlan: Equatable {
    var code = ""
    var name = ""
    var price = ""
    var slots:[TempleSlot] = []
    var custom = false
    var tags = Set<String>()
    private var issued = Set<String>()

    init() {}
    init(_ data:AdminRecord) throws {
        code = data.firstText("serviceCode")
        name = data.firstText("serviceName")
        price = data.firstText("price")
        custom = data.firstText("intentMode") != "inherit"
        tags = Set(data["intentTags"] as? [String] ?? [])
        let source = data["slots"] as? [AdminRecord] ?? []
        if source.isEmpty {
            for (i,range) in (data["timeSlots"] as? [String] ?? []).enumerated() {
                let pair = range.split(separator:"-").map(String.init)
                guard pair.count == 2 else { throw AdminIssue("已有时段无法解析，请先核对服务数据") }
                slots.append(TempleSlot(index:i+1,record:["label":range,"startTime":pair[0],"endTime":pair[1]]))
            }
        } else {
            slots = source.enumerated().map { TempleSlot(index:$0.offset+1,record:$0.element) }
        }
        issued = Set(slots.map(\.id))
        guard issued.count == slots.count else { throw AdminIssue("服务时段编号重复") }
    }

    mutating func appendSlot() {
        var index = slots.count+1
        while issued.contains(String(format:"slot_%02d",index)) { index += 1 }
        var next = TempleSlot(index:index)
        if let last = slots.last, let n = Self.clock.firstIndex(of:last.end), n+2 < Self.clock.count {
            next.start = last.end
            next.end = Self.clock[n+2]
        }
        issued.insert(next.id)
        slots.append(next)
    }

    static let clock = (10...46).map { String(format:"%02d:%02d",$0/2,($0%2)*30) }
    func payload(create:Bool) throws -> AdminRecord {
        guard !code.isEmpty else { throw AdminIssue("请选择服务类型") }
        let input = price.trimmingCharacters(in:.whitespacesAndNewlines)
        guard input.range(of:#"^[0-9]+(?:\.[0-9]{1,2})?$"#,options:.regularExpression) != nil,
              let price = Decimal(string:input,locale:Locale(identifier:"en_US_POSIX")),price >= 0 else {
            throw AdminIssue("请填写非负价格，最多保留两位小数")
        }
        var result: AdminRecord = ["price":NSDecimalNumber(decimal:price),"timeSlots":slots.map(\.range),
            "slots":try slots.enumerated().map { try $0.element.record(at:$0.offset) },
            "intentMode":custom ? "custom" : "inherit"]
        if create { result["serviceCode"] = code }
        if custom { result["intentTags"] = tags.sorted() }
        return result
    }
}
