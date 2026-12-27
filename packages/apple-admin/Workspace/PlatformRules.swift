import Foundation

enum PromotionChoice {
    static let types = ["temple","master","product","service","activity","reward","ai","diy","web","ad_landing"]
    static let landings = ["/c/ai","/c/diy","/c/shop","/c/rewards","/c/temples","/c/masters","/c/services"]
    static func validLink(_ kind:String,_ value:String) -> Bool {
        switch kind {
        case "ai","diy": return value.isEmpty
        case "ad_landing": return landings.contains(value)
        case "web":
            guard value.hasPrefix("https://"),value.range(of:#"[\x00-\x20\x7f\\]"#,options:.regularExpression) == nil,
                  let url = URL(string:value),url.host?.isEmpty == false,url.user == nil,url.password == nil else { return false }
            return true
        default:
            return types.contains(kind) && value.range(of:"^[A-Za-z0-9_-]+$",options:.regularExpression) != nil
        }
    }
    static func dateParser() -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier:"en_US_POSIX")
        f.timeZone = TimeZone(identifier:"Asia/Shanghai")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }
    static func time(_ value:String,end:Bool=false) -> Date? {
        if value.isEmpty { return end ? .distantFuture : .distantPast }
        return dateParser().date(from:value.count == 10 ? value+(end ? " 23:59:59":" 00:00:00") : value)
    }
    static func valid(_ row:AdminRecord,now:Date = .now) -> Bool {
        guard validLink(row.firstText("linkType"),row.firstText("linkValue")),
              let start=time(row.firstText("startTime")),let end=time(row.firstText("endTime"),end:true),
              end > start,end >= now else { return false }
        let image=row.firstText("imageUrl")
        return (image.hasPrefix("/") && !image.hasPrefix("//") && !image.contains("\\") && !image.contains("\n") && !image.contains("\r")) || validLink("web",image)
    }
}

struct PlatformFilter:Identifiable {
    let id:String
    let label:String
    let options:[String]
    init(_ id:String,_ label:String,_ options:[String] = []) {
        self.id=id;self.label=label;self.options=options
    }
    static func fields(_ path:String) -> [Self] {
        let directory:[Self] = [.init("regionCode","地区"),.init("beliefCode","主信仰"),.init("traditionCode","宗派或信俗"),.init("sect","宗派"),.init("type","类型")]
        switch path {
        case "/admin/platform/masters": return directory + [.init("templeId","寺院编号"),.init("authStatus","认证状态",["待审核","已认证","已驳回"]),.init("shelfStatus","上下架状态",OperationsCatalog.published),.init("platformStatus","平台状态",["normal","banned"])]
        case "/admin/platform/temples": return directory + [.init("region","所在地")]
        case "/admin/platform/temples/audits": return [.init("templeCode","寺院编码")]
        case "/admin/platform/service-orders/bookings","/admin/platform/service-orders/consultations":
            return [.init("templeId","寺院编号"),.init("masterId","师傅编号"),.init("paymentStatus","支付状态",["pending","success","failed","refunding","refunded"]),.init("from","开始日期"),.init("to","结束日期")]
        case "/admin/audit/operations":
            return [.init("actorId","操作人编号"),.init("method","请求方法",["GET","POST","PUT","PATCH","DELETE"]),.init("targetType","目标类型"),.init("result","操作结果",["success","failed"]),.init("startTime","开始日期"),.init("endTime","结束日期")]
        case "/admin/marketing/coupons": return [.init("type","优惠券类型",["full_reduce","discount","new_user","category"])]
        case "/admin/marketing/activities": return [.init("type","活动类型",["limited_discount","festival","temple_event"])]
        case "/admin/logistics/express": return [.init("code","快递编码")]
        case "/admin/logistics/freight-templates": return [.init("type","计费方式",["by_weight","by_piece"])]
        case "/admin/finance/withdrawals": return [.init("applicantType","申请人类型",["temple","master","shop"])]
        case "/admin/finance/commission-config": return [.init("bizType","业务类型")]
        case "/admin/audit/sensitive-words": return [.init("category","分类")]
        case "/admin/audit/reports": return [.init("targetType","举报对象")]
        case "/admin/announcements/list": return [.init("targetAudience","接收对象",["all","customer","master","temple_admin"])]
        case "/admin/messages/templates": return [.init("type","消息类型")]
        case "/admin/platform/community/posts": return [.init("type","内容类型"),.init("userId","发布人编号")]
        default: return []
        }
    }
}
