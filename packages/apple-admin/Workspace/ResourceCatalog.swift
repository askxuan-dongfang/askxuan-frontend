import Foundation

typealias AdminRecord = [String: Any]

struct Resource: Identifiable {
    let title: String
    let endpoint: String
    var query: [String:String]
    var collection: String?
    var detail = false
    var pages = true
    var stateChoices: [String]
    var searchKey: String?
    var readAction: String?
    var scope: String?
    var readOnly: Bool
    var id: String { endpoint + "|" + title }

    init(_ title: String, _ endpoint: String, _ query: [String:String] = [:], list: String? = nil,
         detail: Bool = false, pages: Bool = true, states: [String] = [], search: String? = nil,
         action: String? = nil, scope: String? = nil, readOnly: Bool = false) {
        self.readOnly = readOnly
        self.title = title
        self.endpoint = endpoint
        self.query = query
        self.collection = list
        self.detail = detail
        self.pages = pages
        self.stateChoices = states
        self.searchKey = search
        self.readAction = action
        self.scope = scope
    }

    @MainActor func fetch(_ session: AdminSession, page: Int = 1, term: String = "", status: String = "",filters:[String:String] = [:],size:Int = 20) async throws -> Any {
        var params = query
        if pages { params["page"] = String(page); params["size"] = String(size) }
        if !term.isEmpty, let key = searchKey { params[key] = term }
        if !status.isEmpty { params["status"] = status }
        for (name,value) in filters where !value.isEmpty { params[name] = value }
        if let action = readAction {
            var body: AdminRecord = ["action":action]
            for (key,value) in params { body[key] = Int(value).map { $0 as Any } ?? value }
            return try await session.request("POST", endpoint, body: body)
        }
        return try await session.request("GET", endpoint, query: params)
    }

    func rows(_ data: Any?) -> [AdminRecord] {
        if let direct = data as? [AdminRecord] { return direct }
        guard let object = data as? AdminRecord else { return [] }
        if let collection { return object[collection] as? [AdminRecord] ?? [] }
        for key in ["list", "items", "rows", "records"] {
            if let rows = object[key] as? [AdminRecord] { return rows }
        }
        return []
    }
}

enum OperationsCatalog {
    static let enabled = ["enabled", "disabled"]
    static let published = ["on_shelf","off_shelf"]
    static let review = ["pending","approved","rejected"]
    static let appointments = ["pending_payment","pending","confirmed","in_progress","pending_receipt","completed","reviewed","cancelled"]
    static let orders = ["pending_payment","paid","shipped","completed","cancelled","in_return","refunded"]

    static func date(_ offset: Int = 0) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Shanghai")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date().addingTimeInterval(Double(offset) * 86400))
    }

    static func sections(_ path: String, templeID: String) -> [Resource] {
        let temple = ["templeId":templeID]
        let interval = ["startTime":date(-29), "endTime":date()]
        let booking = Resource("预约订单", "/admin/bookings", temple, detail:true, states:appointments)
        switch path {
        case "/temple-info": return [Resource("寺院资料","/admin/temples/info",pages:false)]
        case "/temple-gallery": return [Resource("寺院图册","/admin/temples/images",pages:false)]
        case "/masters": return [Resource("法师档案","/admin/temples/masters",temple,detail:true,states:published)]
        case "/masters/accounts":
            return [Resource("已分配账号","/auth/onboarding/managed"),Resource("可分配法师","/auth/onboarding/managed/candidates")]
        case "/bookings": return [booking]
        case "/fulfillment":
            return [Resource("履约记录","/bookings/journeys"),booking]
        case "/blessing-tasks":
            return [Resource("加持任务","/admin/temples/blessing-tasks",temple,detail:true,states:["dispatched","assigned","accepted","in_progress","completed","rejected"])]
        case "/exceptions": return [Resource("异常跟进","/admin/temples/exceptions")]
        case "/reviews": return [Resource("评价回复","/admin/reviews",temple,detail:true)]
        case "/growth": return [Resource("参与政策","/payments/growth/provider/policies",pages:false),Resource("优惠账单","/payments/growth/provider/bills",pages:false),Resource("成长规则","/payments/growth/provider/rules")]
        case "/wallet":
            return [Resource("结算记录","/finance/records/temple",list:"settlements"),Resource("提现记录","/finance/records/temple",list:"withdrawals")]
        case "/report":
            return [Resource("预约统计","/admin/bookings/report",temple.merging(interval) { _,new in new },pages:false), Resource("结算统计","/finance/records/temple/report",pages:false)]
        case "/settings": return [Resource("基本信息","/admin/temples/info",pages:false),Resource("大师账号","/auth/onboarding/managed")]
        case "/dashboard/boards": return [Resource("板块分析","/admin/users/analytics/boards",["days":"30"],list:"boards",pages:false)]
        case "/temple/list": return [Resource("寺院","/admin/platform/temples",detail:true,scope:"temples")]
        case "/temple/review": return [Resource("寺院审核","/admin/platform/temples/audits",states:["pending","first_pass","final_pass","rejected"],scope:"temples")]
        case "/master/list": return [Resource("师傅","/admin/platform/masters",detail:true,scope:"masters")]
        case "/master/review": return [Resource("师傅资质","/admin/platform/masters/audits",states:["pending","pass","rejected"],scope:"masters")]
        case "/user/list": return [Resource("用户","/admin/users",detail:true,states:["normal","banned"],search:"keyword",scope:"users")]
        case "/onboarding/review": return [Resource("入驻申请","/auth/onboarding/reviews",["status":"submitted"],states:["submitted","approved","rejected","draft"])]
        case "/services/overview":
            return [Resource("预约服务","/admin/platform/service-orders/bookings",detail:true,states:appointments,search:"q"),
                    Resource("咨询服务","/admin/platform/service-orders/consultations",detail:true,states:["pending_payment","active","completed","expired","refunded","cancelled"],search:"q")]
        case "/services/temple-exceptions": return [Resource("寺院异常监管","/admin/platform/temple-exceptions",search:"templeCode")]
        case "/audit/bracelets":
            return [Resource("手串设计广场","/admin/diy/designs",states:["public","rejected"],search:"keyword",scope:"diy")]
        case "/audit/comment": return [Resource("广场评论","/admin/platform/community/comments",states:review,scope:"moderation")]
        case "/audit/design": return [Resource("广场发布","/admin/platform/community/posts",states:review,scope:"moderation")]
        case "/audit/report": return [Resource("举报处理","/admin/audit/reports",states:["pending","handled","rejected"],scope:"moderation"),
                                       Resource("评价举报","/admin/platform/reviews/reports",scope:"moderation")]
        case "/commerce", "/commerce/dashboard", "/commerce/reports":
            return [Resource("商城经营","/admin/orders/report",interval,pages:false), Resource("积分统计","/admin/points/report",pages:false)]
        case "/commerce/products": return [Resource("商品管理","/admin/products",detail:true,states:published,search:"keyword",scope:"products")]
        case "/commerce/categories": return [Resource("商品分类","/admin/products/categories",scope:"products")]
        case "/commerce/orders": return [Resource("商城订单","/admin/orders",detail:true,states:orders,scope:"orders")]
        case "/commerce/diy-orders": return [Resource("手串订单","/admin/diy/orders",detail:true,states:["pending_payment","pending_review","in_making","awaiting_blessing","blessing_in_progress","blessing_completed","in_return","awaiting_shipment","shipped","completed","rejected","cancelled","refunded"],scope:"diy"),
                                             Resource("审核策略","/admin/diy/review-policy",pages:false,scope:"diy")]
        case "/commerce/returns": return [Resource("退货售后","/admin/orders/returns",detail:true,states:["pending_review","approved","rejected","return_shipping","return_received","refunding","completed","refunded"],scope:"orders")]
        case "/commerce/materials": return [Resource("手串材料","/admin/diy/materials",detail:true,search:"keyword",scope:"diy"), Resource("建模设置","/admin/diy/modeling/config",pages:false,scope:"diy")]
        case "/commerce/services": return [Resource("现行服务","/diy/blessing-services"),Resource("历史服务","/admin/diy/blessing-services",detail:true,scope:"diy")]
        case "/commerce/logistics": return [Resource("快递公司","/admin/logistics/express",states:enabled,search:"name",scope:"logistics"),
                                             Resource("运费模板","/admin/logistics/freight-templates",states:enabled,search:"name",scope:"logistics")]
        case "/commerce/points-mall": return [Resource("积分商品","/admin/points/products",search:"keyword",scope:"points"), Resource("兑换单","/admin/points/orders",scope:"points")]
        case "/commerce/points-orders": return [Resource("积分兑换单","/admin/points/orders",states:["pending","shipped","completed","cancelled"],scope:"points")]
        case "/commerce/creator-rewards": return [Resource("创作奖励","/admin/diy/creator-wallet",list:"rewards"),Resource("提现申请","/admin/diy/creator-wallet",list:"withdrawals"),Resource("奖励政策","/admin/diy/reward-policy",pages:false)]
        case "/finance/overview": return [Resource("财务总览","/admin/finance/overview",interval,pages:false),Resource("抽成设置","/admin/finance/commission-config",pages:false,scope:"finance"),Resource("模拟收支","/finance/records/platform/demo",pages:false)]
        case "/finance/temple", "/finance/master":
            let kind = path.hasSuffix("master") ? "master" : "temple"
            return [Resource("结算单","/admin/finance/settlements",["settleType":kind],detail:true,states:["pending","confirmed","paid"],scope:"finance"),
                    Resource("提现记录","/admin/finance/withdrawals",["applicantType":kind],states:["pending","approved","rejected","processing","success","failed"],scope:"finance")]
        case "/finance/summary": return [Resource("收支汇总","/admin/finance/reports",interval,pages:false,scope:"finance")]
        case "/finance/reconcile": return [Resource("提现审核","/admin/finance/withdrawals",states:["pending","approved","rejected","processing","success","failed"],scope:"finance"),Resource("收支汇总","/admin/finance/reports",interval,pages:false,scope:"finance")]
        case "/finance/payments": return [Resource("支付对账与退款","/payments/reconciliation",list:"items",search:"no")]
        case "/finance/payout-sandbox": return [Resource("模拟打款测试","/admin/finance/payout-sandbox",detail:true,states:["pending_review","approved","rejected","success","failed","unknown"])]
        case "/marketing/activity": return [Resource("营销活动","/admin/marketing/activities",states:enabled,scope:"marketing")]
        case "/marketing/banner": return [Resource("首页推荐","/admin/marketing/banners",["placement":"customer_home"],states:["draft","enabled","disabled"],scope:"marketing")]
        case "/marketing/coupon": return [Resource("优惠券","/admin/marketing/coupons",states:enabled,scope:"marketing")]
        case "/marketing/notifications": return [Resource("系统公告","/admin/announcements/list",scope:"marketing"),
            Resource("站内信","/admin/messages/push-logs",["pushType":"in_app"],scope:"marketing"),Resource("消息模板","/admin/messages/templates",scope:"marketing")]
        case "/marketing/rewards": return [Resource("活动与奖品","/admin/marketing/rewards/campaigns",detail:true,scope:"marketing"), Resource("奖品订单","/admin/marketing/rewards/orders",scope:"marketing")]
        case "/marketing/growth": return [Resource("成长运营","/payments/growth/admin/dashboard",pages:false), Resource("成长规则","/payments/growth/admin/rules")]
        case "/marketing/home-display", "/settings/taxonomy":
            return [Resource("信仰分类","/admin/platform/beliefs",pages:false,readOnly:path == "/settings/taxonomy"),Resource("心愿标签","/admin/platform/intentions",pages:false,readOnly:path == "/settings/taxonomy")]
        case "/settings/directory-tags": return [Resource("宗派与信俗","/admin/platform/beliefs/directory-tags",pages:false)]
        case "/settings/service-intentions": return [Resource("心愿关联","/admin/platform/intentions/bindings",pages:false)]
        case "/settings/regions": return [Resource("地区标签","/admin/platform/regions",pages:false)]
        case "/settings/dict": return [Resource("敏感词","/admin/audit/sensitive-words",search:"keyword",scope:"moderation")]
        case "/settings/log": return [Resource("操作日志","/admin/audit/operations",search:"action",scope:"operations")]
        case "/settings/backup": return [Resource("数据备份","/admin/files/backups",pages:false)]
        default: return []
        }
    }
}
