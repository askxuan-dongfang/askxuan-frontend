import Foundation

enum OperationCatalog {
    static var masterFields: [InputSpec] {
        [.init("dharmaName"),.init("layName",optional:true),.init("position",optional:true),.init("beliefCode"),
         .init("traditionCodes",.strings),.init("sect",optional:true),.init("type",.text,"师傅类型"),
         .init("specialties",.strings,optional:true),.init("avatar",.picture,optional:true)]
    }
    static var newIndependentMaster:Operation {
        let fields = masterFields.filter { !["avatar","type","sect","beliefCode","traditionCodes"].contains($0.id) }
        return Operation("新增独立师傅","POST","/admin/platform/masters",fields + [
            .init("beliefCode",.pick(TempleContract.beliefs),"主信仰"),
            .init("traditionCodes",.strings),.init("sect",optional:true),
            .init("consultEnabled",.boolean),.init("consultFee",.number),
            .init("consultValidHours",.integer),.init("consultResponseMinutes",.integer)],
            initial:["consultEnabled":true,"consultFee":39,"consultValidHours":72,"consultResponseMinutes":30])
    }
    static var materialFields: [InputSpec] {
        [.init("name"),.init("category",.pick(["main_bead","spacer","pendant","cord"])),.init("spec"),.init("unitPrice",.number),
         .init("unit"),.init("materialType"),.init("shape"),.init("diameterMm",.number),.init("colorHex"),
         .init("textureKey",.text,"纹理编号"),.init("finish",.text,"表面工艺"),.init("translucency",.number,"透光度"),
         .init("fiveElements",.text,"五行",optional:true),.init("image",.picture),.init("stock",.integer)]
    }

    static func inputs(_ path: String) -> [InputSpec] {
        let sort = InputSpec("sort",.integer,optional:true)
        let period: [InputSpec] = [.init("startTime",.dateTime),.init("endTime",.dateTime)]
        switch path {
        case "/admin/temples/images": return [.init("url",.picture,"图片"),.init("type",.text,"图片类型"),sort]
        case "/admin/temples/masters","/admin/platform/masters": return masterFields
        case "/auth/onboarding/managed": return [.init("masterCode"),.init("username"),.init("email")]
        case "/admin/products": return [.init("name"),.init("categoryId",.integer),.init("description",.memo,optional:true),.init("mainImage",.picture),
            .init("price",.number),.init("marketPrice",.number,optional:true),.init("stock",.integer),.init("tags",optional:true),
            .init("freightTemplateId",.integer,optional:true),.init("isExperience",.boolean,"体验商品"),.init("sourceName",.text,"来源",optional:true),
            .init("sourceUrl",.text,"来源链接",optional:true),.init("sourceNote",.text,"来源备注",optional:true)]
        case "/admin/products/categories": return [.init("name"),.init("parentId",.integer),.init("level",.integer),sort]
        case "/admin/diy/blessing-services": return [.init("serviceName"),.init("templeCode"),.init("masterCode"),.init("price",.number),.init("description",.memo,optional:true),.init("status",.pick(OperationsCatalog.published))]
        case "/admin/diy/materials": return materialFields
        case "/admin/logistics/express": return [.init("code"),.init("name"),.init("logoUrl",.picture,optional:true),.init("customerService",.text,"客服电话",optional:true),sort]
        case "/admin/logistics/freight-templates": return [.init("name"),.init("type",.pick(["by_piece","by_weight"])),.init("freeShipping",.switchFlag,"包邮"),.init("config",.memo,"计费配置")]
        case "/admin/points/products": return [.init("name"),.init("category"),.init("description",.memo),.init("image",.picture),.init("pointsPrice",.integer),.init("stock",.integer),.init("status",.pick(["draft","on_sale","off_sale"]))]
        case "/admin/messages/templates": return [.init("code"),.init("titleTemplate"),.init("contentTemplate",.memo),.init("variables",.text,"变量",optional:true),.init("type")]
        case "/admin/messages/push-logs": return [.init("userId"),.init("title"),.init("content",.memo)]
        case "/admin/announcements/list": return [.init("title"),.init("content",.memo),.init("type",.pick(["system","activity","maintenance"])),.init("targetAudience",.pick(["all","customer","master","temple_admin"]))]
        case "/admin/marketing/banners": return [.init("title"),.init("imageUrl",.picture),.init("placement",.pick(["customer_home"]),"展示位置"),.init("linkType",.pick(PromotionChoice.types)),.init("linkValue",optional:true),sort] + period
        case "/admin/marketing/activities": return [.init("name"),.init("type",.pick(["limited_discount","festival","temple_event"])),.init("config",.memo,"活动配置",optional:true)] + period
        case "/admin/marketing/coupons": return [.init("name"),.init("type",.pick(PlatformFilter.coupons),"券种"),.init("value",.number,"面额（元）"),.init("minAmount",.number,"使用门槛",optional:true),.init("totalCount",.integer)] + period
        case "/admin/platform/beliefs": return [.init("code"),.init("name"),.init("summary",.memo,optional:true),.init("description",.memo,optional:true),.init("coverImage",.picture,optional:true),.init("icon",.text,"图标"),sort]
        case "/admin/platform/intentions": return [.init("code"),.init("name"),.init("description",.memo,optional:true),.init("icon",.text,"图标"),.init("landingType",.pick(["aggregate","service"]),"目标类型"),.init("landingValue",.text,"目标",optional:true),.init("actionTitle",.text,"按钮文字",optional:true),sort]
        case "/admin/platform/beliefs/directory-tags": return [.init("code"),.init("group",.pick(["tradition","position","specialty"]),"分组"),.init("name"),.init("value"),.init("beliefCode",optional:true),sort,.init("status",.pick(OperationsCatalog.enabled))]
        case "/admin/platform/regions": return [.init("code"),.init("name"),sort,.init("status",.pick(OperationsCatalog.enabled))]
        case "/admin/audit/sensitive-words": return [.init("word"),.init("category",.pick(PlatformFilter.wordGroups))]
        case "/admin/finance/payout-sandbox": return [.init("amountCents",.yuan,"模拟金额（元）")]
        case "/ai/admin/knowledge-bases": return [.init("name"),.init("description",.memo,optional:true),.init("enabled",.boolean)]
        default: return []
        }
    }

    @MainActor static func canEdit(_ section:Resource,_ session:AdminSession) -> Bool {
        guard !section.readOnly else { return false }
        if session.role == .temple { return session.roles.contains("temple_admin") }
        if let scope = section.scope { return session.can("platform.\(scope).write") }
        return session.roles.contains("platform_super")
    }

    @MainActor static func create(_ resource:Resource, session:AdminSession) -> Operation? {
        guard canEdit(resource,session) else { return nil }
        let path = resource.endpoint
        let fields = inputs(path)
        if path == "/admin/platform/masters" { return session.roles.contains("platform_super") ? newIndependentMaster : nil }
        if ["/admin/platform/beliefs","/admin/platform/intentions","/admin/diy/blessing-services"].contains(path) { return nil }
        if path == "/admin/files/backups" { return Operation("创建备份","POST",path,message:"将创建新的数据备份，处理可能需要几分钟。") }
        if path == "/admin/diy/review-policy" {
            guard session.roles.contains("platform_super") else { return nil }
            return Operation("设置模拟订单审核","PUT",path,[.init("enabled",.boolean,"模拟订单自动审核")],
                             destructive:true,message:"开启后新建且通过校验的模拟支付订单可直接进入制作。已有订单及真实订单仍需人工审核。")
        }
        guard !fields.isEmpty else { return nil }
        var label = "新增" + resource.title
        var fixed: AdminRecord = [:]
        var target = path
        var initial = AdminRecord()
        var notes = ""
        switch path {
        case "/admin/temples/masters": fixed = ["templeId":session.templeID,"templeName":session.organization]
        case ShippingPlan.freight: initial = ["config":ShippingPlan.sample]
        case "/admin/marketing/coupons": initial = ["totalCount":100,"minAmount":0]
        case "/admin/platform/regions": initial = ["sort":60]
        case "/admin/finance/payout-sandbox":
            label = "新建模拟测试"
            notes = "使用虚拟收款对象，最高 10000 元，不会发生真实转账。"
            initial = ["amountCents":10000]
            fixed = ["requestId":UUID().uuidString.lowercased()]
        case "/admin/messages/push-logs": label = "发送站内信"; target = "/admin/messages/push"; fixed = ["pushType":"in_app"]
        case "/admin/announcements/list": label = "创建公告"; target = "/admin/announcements/create"
        case "/auth/onboarding/managed": label = "分配账号"
        case "/admin/temples/images": label = "添加图片"
        default: break
        }
        return Operation(label,"POST",target,fields,fixed:fixed,initial:initial,destructive:target == "/admin/messages/push",message:notes)
    }

    @MainActor static func actions(_ resource:Resource, row:AdminRecord, session:AdminSession) -> [Operation] {
        guard canEdit(resource,session) else { return [] }
        let path = resource.endpoint
        let id = row.identifier.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? ""
        let target = path + "/" + id
        let state = row.firstText("status","shelfStatus")
        let reason = InputSpec("reason",.memo)
        let remark = InputSpec("remark",.memo,optional:true)
        let content = InputSpec("content",.memo)
        var result: [Operation] = []
        func add(_ title:String, _ endpoint:String, _ fields:[InputSpec] = [], method:String = "PUT",
                 fixed:AdminRecord = [:], danger:Bool = false, message:String = "") {
            result.append(Operation(title,method,endpoint,fields,fixed:fixed,initial:row,destructive:danger,message:message))
        }
        func changeStatus(_ base:String, _ a:String, _ b:String, _ label:String, _ reverse:String) {
            guard [a,b].contains(state) else { return }
            add(state == a ? label : reverse,base+"/status",fixed:["status":state == a ? b : a],danger:true)
        }
        func approve(_ base:String) {
            let afterSale = path == "/admin/orders/returns"
            let instructions = afterSale ? [InputSpec("reason",.memo,"处理说明")] : []
            add("审核通过",base+"/review",instructions,fixed:["action":"approve"],danger:true,
                message:afterSale ? "已发货请填写退货收件人、电话和地址。未发货请注明无需寄回。用户可以看到这段说明。" : "请核对款式、材料明细和金额，通过后将开始制作。")
            add("驳回申请",base+"/review",[reason],fixed:["action":"reject"],danger:true,
                message:afterSale ? "用户可看到驳回原因。如需售后，用户须重新发起申请。" : "驳回将取消订单并发起退款。")
        }
        if !id.isEmpty {
            let editable: Set<String> = ["/admin/temples/masters","/admin/platform/masters",
                "/admin/products","/admin/products/categories","/admin/diy/blessing-services","/admin/diy/materials","/admin/logistics/express",
                "/admin/logistics/freight-templates","/admin/points/products","/admin/messages/templates",
                "/admin/marketing/activities","/admin/marketing/coupons","/admin/marketing/banners",
                "/admin/platform/beliefs","/admin/platform/intentions","/admin/platform/regions","/admin/platform/beliefs/directory-tags","/ai/admin/knowledge-bases"]
            if editable.contains(path) && (path != "/admin/platform/masters" || session.roles.contains("platform_super")) {
                var extra = row.filter { ["version","revision","skus","images","slots","renderAssets"].contains($0.key) }
                let taxonomy = ["/admin/platform/beliefs","/admin/platform/intentions"].contains(path)
                let banner = path == "/admin/marketing/banners"
                if banner { extra["status"] = "draft" }
                if [ShippingPlan.freight, ShippingPlan.express].contains(path) {
                    extra["status"] = state
                }
                var editableFields = inputs(path).filter { (!taxonomy || $0.id != "code") && !(path == "/admin/platform/masters" && ["traditionCodes","type","beliefCode"].contains($0.id)) }
                let pinned = path=="/admin/platform/beliefs/directory-tags" ? ["code","group","value"] :
                    (["/admin/platform/regions","/admin/logistics/express"].contains(path) ? ["code"]:[])
                for key in pinned { extra[key]=row[key] }
                editableFields.removeAll { pinned.contains($0.id) }
                if path == "/admin/platform/masters" { editableFields.append(.init("beliefCode",.pick(TempleContract.beliefs),"主信仰")) }
                add(banner ? "编辑并存为草稿":"编辑",target,editableFields,fixed:extra,
                    danger:banner && state == "enabled",message:banner && state == "enabled" ? "保存后海报会下架，预览确认后可重新发布。" : "")
            }
        }
        switch path {
        case "/admin/temples/info":
            add("编辑寺院信息",path,[.init("name"),.init("region"),.init("type"),.init("beliefCode"),.init("sect"),.init("address"),.init("coverImage",.picture,optional:true),.init("description",.memo,optional:true)],fixed:row.filter{$0.key=="id"})
        case "/admin/temples/images","/admin/audit/sensitive-words":
            add("删除",target,method:"DELETE",danger:true)
        case "/admin/temples/masters":
            changeStatus(target,"on_shelf","off_shelf","下架","上架")
        case "/admin/users":
            changeStatus(target,"normal","banned","封禁","解封")
        case "/admin/platform/masters":
            let banned = row.firstText("platformStatus") == "banned"
            add(banned ? "恢复正常" : "封禁师傅",target+"/status",fixed:["status":banned ? "normal" : "banned"],danger:true)
            add("咨询设置",target+"/consultation",[.init("consultEnabled",.boolean,"开启咨询"),.init("consultFee",.number,"咨询费用"),
                .init("consultValidHours",.integer,"有效小时数"),.init("consultResponseMinutes",.integer,"响应分钟数")])
        case "/admin/platform/temples":
            if let version = row["stateVersion"] ?? row["version"] {
                let onShelf = row.firstText("shelfStatus") == "on_shelf"
                add(onShelf ? "下架寺院" : "上架寺院",target+"/state",fixed:["version":version,"shelfStatus":onShelf ? "off_shelf" : "on_shelf"],danger:true)
                let banned = row.firstText("platformStatus") == "banned"
                add(banned ? "解除限制" : "暂停运营",target+"/state",fixed:["version":version,"platformStatus":banned ? "normal" : "banned"],danger:true)
                let featured = row["recommended"] as? Bool == true
                add(featured ? "取消推荐" : "设为推荐",target+"/state",fixed:["version":version,"recommended":!featured])
            }
        case "/admin/platform/temples/audits","/admin/platform/masters/audits":
            if ["pending","first_pass"].contains(state) {
                let master = path.contains("masters")
                let suffix = master ? "pass" : (state == "pending" ? "first-pass" : "final-pass")
                add(master ? "通过" : (state == "pending" ? "通过初审" : "通过终审"),target+"/"+suffix,[.init("auditRemark",.memo,optional:true)])
                add("驳回",target+"/reject",[.init("auditRemark",.memo)],danger:true)
            }
        case "/auth/onboarding/reviews":
            let base = row.filter { ["id","revision"].contains($0.key) }
            if ["pending","submitted"].contains(state) {
                if let profile=row["profile"] as? AdminRecord,
                   !(profile["traditionCodes"] as? [String] ?? []).isEmpty {
                    add("通过申请","/auth/onboarding/review",[.init("note",.memo,optional:true)],method:"POST",
                        fixed:base.merging(["approve":true]) { _,n in n },danger:true,
                        message:"通过后将建立业务资料，申请人重新登录后即可使用对应工作台。")
                }
                add("退回补充","/auth/onboarding/review",[.init("note",.memo)],method:"POST",fixed:base.merging(["approve":false]) { _,n in n },danger:true)
            }
        case "/auth/onboarding/managed":
            if let key = row["id"] {
                let revoke = state != "revoked"
                add(revoke ? "停用账号" : "恢复账号",path + (revoke ? "/revoke" : "/restore"),method:"POST",fixed:["id":key],danger:true)
            }
        case "/auth/onboarding/managed/candidates":
            add("分配账号","/auth/onboarding/managed",[.init("username"),.init("email")],method:"POST",fixed:["masterCode":row.firstText("masterCode","id","code")])
        case "/admin/bookings":
            if state == "pending" { add("确认预约",target+"/confirm",[remark]) }
            if state == "confirmed" { add("开始履约",target+"/start",[remark]) }
            if ["pending","confirmed"].contains(state) { add("取消预约",target+"/cancel",[.init("remark",.memo,"取消原因")],danger:true) }
            if ["completed","reviewed"].contains(state) { add("回复评价",target+"/review/reply",[.init("masterReply",.memo,"回复内容")]) }
        case "/admin/temples/blessing-tasks":
            if ["dispatched","unassigned","rejected"].contains(state) { add("分配师傅",target+"/assign",[.init("masterCode")]) }
        case "/admin/temples/exceptions":
            add("新增跟进记录",target+"/notes",[.init("action",.pick(["following","escalated"])),content],method:"POST",fixed:["requestId":UUID().uuidString.lowercased()])
        case "/admin/reviews":
            add("回复评价",target+"/reply",[content],method:"POST",fixed:["replierId":session.userID,"replierType":session.role == .temple ? "temple_admin" : "platform_admin"])
        case "/admin/platform/community/posts","/admin/platform/community/comments":
            if state == "pending" {
                add("审核通过",target+"/approve",[remark],fixed:["auditorId":session.userID])
                add("驳回内容",target+"/reject",[.init("remark",.memo)],fixed:["auditorId":session.userID],danger:true)
            }
        case "/admin/audit/reports","/admin/platform/reviews/reports":
            if state == "pending" {
                add("处理举报",target+"/handle",[.init("handleResult",.pick(["handled","rejected"]),"处理结论"),remark],fixed:path.contains("audit") ? ["handlerId":session.userID] : [:], danger:true)
            }
        case ShippingPlan.express, ShippingPlan.freight:
            if OperationsCatalog.enabled.contains(state),
               let body = ShippingPlan.toggle(path, row:row, status:state == "enabled" ? "disabled":"enabled") {
                add(state == "enabled" ? "停用" : "启用",target,fixed:body,danger:true)
            }
        case "/admin/marketing/activities","/admin/marketing/coupons":
            if ["enabled","disabled"].contains(state) {
                add(state == "enabled" ? "停用" : "启用",target,fixed:["status":state == "enabled" ? "disabled" : "enabled"], danger:true)
            }
        case "/admin/marketing/banners":
            if state == "enabled" {
                add("下架海报",target,fixed:["status":"disabled"],danger:true)
            } else if PromotionChoice.valid(row) {
                add("预览并发布",target,fixed:["status":"enabled"],danger:true,message:"确认图片、跳转位置及展示时间后发布到首页。")
            }
        case "/admin/announcements/list":
            let published = state == "published"
            add(published ? "下线公告" : "发布公告","/admin/announcements/\(id)/status",fixed:["status":published ? "offline" : "published"],danger:true)
        case "/admin/products","/admin/diy/materials","/admin/diy/blessing-services":
            if path != "/admin/diy/blessing-services" { changeStatus(target,"on_shelf","off_shelf","下架","上架") }
            if path == "/admin/diy/blessing-services" { add("删除历史服务",target,method:"DELETE",danger:true) }
            if path == "/admin/products" { add("删除商品",target,method:"DELETE",danger:true) }
        case "/admin/products/categories": add("删除分类",target,method:"DELETE",danger:true)
        case "/admin/orders","/admin/diy/orders":
            let diy = path == "/admin/diy/orders"
            if diy && state == "pending_review" && row.firstText("paymentStatus") == "success" { approve(target) }
            if diy && state == "in_making" { add("制作完成",target+"/make-complete",danger:true) }
            if diy ? ["awaiting_shipment","in_return"].contains(state) : state == "paid" {
                add("确认发货",target+"/ship",[.init("expressCompany",.pick(ShippingPlan.carriers)),.init("trackingNo")],danger:true)
            }
        case "/admin/orders/returns":
            if state == "pending_review" { approve(target) }
            if state == "return_shipping" { add("确认收到退货",target+"/receive",danger:true) }
            if state == "return_received" { add("办理退款",target+"/refund",[.init("amount",.number,"退款金额")],danger:true) }
        case "/admin/points/orders":
            if ["pending","pending_ship"].contains(state) {
                add("发货",target+"/ship",[.init("carrier",.text,"快递公司"),.init("trackingNo")],method:"POST",danger:true)
                add("取消兑换",target+"/cancel",method:"POST",danger:true)
            }
        case "/admin/finance/settlements":
            if state == "pending" { add("确认结算",path+"/confirm/"+id,method:"POST",danger:true) }
        case "/admin/finance/withdrawals":
            if state == "pending" {
                add("通过提现",target+"/audit",[remark],fixed:["action":"approve"],danger:true,message:"审核通过仅更新状态，不会实际打款。")
                add("驳回提现",target+"/audit",[.init("remark",.memo)],fixed:["action":"reject"],danger:true)
            }
        case "/admin/finance/commission-config":
            if session.roles.contains("platform_super") {
                add("调整抽成",target,[.init("rate",.number,"费率（0 到 1）"),.init("description",.memo,optional:true)],danger:true)
            }
        case "/payments/reconciliation":
            if row.firstText("channel") == "stripe",state != "closed",let no = row["paymentNo"] as? String { add("核对 Stripe",path,method:"POST",fixed:["paymentNo":no]) }
        case "/admin/files/backups":
            if let file = row["filename"] as? String, let name = file.addingPercentEncoding(withAllowedCharacters:.alphanumerics) {
                add("恢复备份",path+"/"+name+"/restore",[.init("confirm",.text,"确认内容")],method:"POST",danger:true,message:"恢复会覆盖当前数据。请核对恢复范围并输入完整文件名 " + file)
            }
        case "/admin/platform/beliefs","/admin/platform/intentions":
            changeStatus(target,"enabled","disabled","停用","启用")
        case "/admin/diy/designs":
            if state == "public", let version = row["revision"] {
                add("下架设计",target+"/status",fixed:["revision":version,"status":"rejected"],danger:true,
                    message:"下架后，公开链接、复制和新定制将停止。已有副本和订单保留。")
            }
        case "/admin/platform/intentions/bindings":
            add("编辑心愿关联",path,[.init("mode",.pick(["inherit","custom"]),"关联模式"),.init("tags",.strings,"心愿标签",optional:true)],
                fixed:row.filter { ["id","kind","serviceCode"].contains($0.key) })
        case "/admin/diy/reward-policy":
            add("编辑奖励政策",path,[.init("enabled",.boolean),.init("kind",.pick(["cash","coupon","balance"])),
                .init("rateBps",.integer),.init("capCents",.integer,"上限（分）"),.init("waitDays",.integer,"等待天数"),
                .init("minWithdrawCents",.integer,"提现门槛（分）"),.init("couponId",.integer,"优惠券编号",optional:true)],
                fixed:row, danger:true)
            add("执行结算","/admin/diy/rewards/settle",method:"POST",danger:true)
        case "/admin/diy/creator-wallet":
            guard resource.collection == "withdrawals",!id.isEmpty else { break }
            let commands = ["pending":["approve","reject"],"approved":["processing"],"processing":["paid","failed"]]
            let labels = ["approve":"通过审核","reject":"拒绝并释放冻结","processing":"进入人工打款","paid":"登记已打款","failed":"确认未付款并退回冻结"]
            for cmd in commands[state] ?? [] {
                add(labels[cmd] ?? cmd,"/admin/diy/creator-withdrawals/"+id+"/action",
                    [.init("reference",.text,"转账流水",optional:cmd != "paid"),.init("note",.memo,"处理备注",optional:cmd == "approve")],
                    method:"POST",fixed:["action":cmd],danger:true,message:"此项仅登记处理结果，实际银行转账请另行核对。")
            }
        case "/admin/finance/payout-sandbox":
            let record = row["record"] as? AdminRecord ?? row
            let commands = ["pending_review":["approve","reject"],"approved":["submit"],"failed":["retry"],"unknown":["resolve"]]
            let labels = ["approve":"通过模拟审批","reject":"拒绝模拟审批","submit":"提交模拟打款","retry":"重试模拟打款","resolve":"确认模拟结果"]
            for cmd in commands[record.firstText("status")] ?? [] {
                let fields: [InputSpec] = ["approve","reject"].contains(cmd) ? [] : [.init("outcome",.pick(cmd == "resolve" ? ["success","failed"]:["success","failed","unknown"]),"模拟结果")]
                add(labels[cmd] ?? cmd,target+"/actions",fields,method:"POST",fixed:["version":record["version"] ?? 0,"action":cmd,"requestId":UUID().uuidString.lowercased()])
            }
        case "/admin/marketing/rewards/orders":
            if state == "pending" { add("登记奖品发货",target+"/ship",[.init("carrier",.text,"快递公司"),.init("trackingNo")],method:"POST",danger:true) }
        case "/admin/marketing/rewards/campaigns":
            if state == "draft" { add("发布活动",target+"/publish",method:"POST",danger:true,message:"发布后冻结参与积分、奖品、中奖概率、规则和预算。") }
            if ["draft","published"].contains(state) { add("取消活动",target+"/cancel",[reason],method:"POST",danger:true) }
        case "/ai/admin/products":
            if let code = row["code"] as? String, let revision = row["revision"] {
                add("调整报告价格",path+"/"+code,[.init("priceCents",.yuan,"每份价格（元）")],fixed:["revision":revision],danger:true,message:"新报告采用保存后的价格，已生成报告保持原价。")
            }
        case "/ai/admin/agent/feedback":
            if state == "resolved" { add("重新打开",target,fixed:["status":"open","resolution":""]) }
            else { add("标为已解决",target,[.init("resolution",.memo,"处理说明")],fixed:["status":"resolved"]) }
        case "/ai/admin/knowledge-bases":
            add("检索测试",target+"/search",[.init("query",.text,"查询")],method:"POST")
            add("删除知识库",target,method:"DELETE",danger:true)
        default: break
        }
        return result
    }
}
