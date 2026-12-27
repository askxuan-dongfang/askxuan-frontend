import SwiftUI
import UniformTypeIdentifiers

extension Dictionary where Key == String, Value == Any {
    func firstText(_ keys: String...) -> String {
        for key in keys {
            if let value = self[key] as? String, !value.isEmpty { return value }
            if let value = self[key] as? NSNumber { return value.stringValue }
        }
        return ""
    }

    var recordTitle: String {
        firstText("dharmaName","name","title","nickname","userName","username","serviceName","templeName",
                  "masterName","productName","orderNo","settlementNo","withdrawalNo","paymentNo","taskNo","returnNo","paymentNo","filename","businessName",
                  "activityName","question","text","content","action","word","board","file_name","displayName","label","code","number","id")
    }
    var identifier: String { firstText("id","userId","code","key","bookingId","orderNo","filename","requestId") }
}

enum AdminDisplay {
    static let labels: [String:String] = [
        "refundStatus":"退款状态","actualAmount":"实际金额","refundedCents":"已退","settlementNo":"结算单号","withdrawalNo":"提现单号",
        "commissionAmount":"抽成金额","commissionRate":"抽成费率","settleAmount":"应结金额","categoryName":"分类名称",
        "periodStart":"结算开始","periodEnd":"结算结束","minAmount":"最低消费","receivedCount":"已领取","dispute":"争议","checkedAt":"上次核对",
        "applicantName":"申请人","certUrls":"资质资料","credentialUrls":"认证资料","operatorName":"操作人","handleResult":"处理结论",
        "targetIdText":"对象编号","reporterId":"举报人","handlerId":"处理人","evidenceUrls":"证据","recipient":"收款方","simulated":"模拟",
        "expectInvalid":"预期拒绝无效输入","excludes":"排除词","contains":"必含词","minChars":"最少字数","results":"用例结果",
        "preview":"草稿预览","checks":"判断结果","passed":"通过","engine":"执行引擎","providerRevision":"服务配置版本",
        "clarification":"待补充资料","clarificationSkillCode":"补充技能","recommendations":"推荐内容","catalog":"技能目录",
        "activeVersion":"线上版本","runId":"运行编号","debugId":"试答编号","resolution":"处理说明","rollout":"发布设置",
        "entry":"入口转化","revisit":"回访","repurchase":"复购","campaignRepeat":"活动复参","askAgain":"再次提问","placement":"入口",
        "visit":"访问","request":"发起","paid":"支付","fulfilled":"履约","design":"设计","save":"保存","product":"商品","cart":"购物车",
        "ask":"提问","participate":"参与","matched":"达成","dwellMs":"停留时长（毫秒）","dwellSamples":"时长样本","aiLatencyMs":"响应时间（毫秒）",
        "platformStatus":"平台状态","shelfStatus":"上下架状态","authStatus":"认证状态","recommended":"推荐","mode":"模式","serviceTags":"服务标签",
        "consultEnabled":"开启咨询","consultFee":"咨询价格","consultValidHours":"有效时长（小时）","consultResponseMinutes":"响应时间（分钟）",
        "onboardingStatus":"入驻状态","isRead":"已读","chargeAmount":"服务额","settlementAmount":"结算额","pendingWithdrawal":"待提现",
        "target":"目标","masterReply":"师傅回复","growthLevel":"成长等级","skillName":"技能","modelId":"模型编号","promptTokens":"输入词元",
        "completionTokens":"输出词元","latencyMs":"耗时（毫秒）","events":"事件","runNo":"运行编号","stage":"阶段","toolAttempts":"工具调用次数",
        "kbId":"知识库","source":"出处","docId":"文档编号","locator":"位置","citations":"引用","fileName":"文件","policy":"策略","cases":"用例",
        "name":"名称","title":"标题","id":"编号","code":"编码","sort":"排序","status":"状态","remark":"备注","note":"说明",
        "type":"类型","kind":"类别","enabled":"启用","total":"总计","date":"日期","time":"时间","data":"资料","info":"详情",
        "createdAt":"创建时间","updatedAt":"更新时间","createTime":"创建时间","updateTime":"更新时间","startTime":"开始时间",
        "endTime":"结束时间","publishTime":"发布时间","description":"介绍","content":"内容","reason":"原因","url":"文件",
        "images":"图片","imageUrl":"图片","image":"图片","mainImage":"主图","avatar":"头像","coverImage":"封面","logoUrl":"标志",
        "masterCode":"师傅编码","templeCode":"寺院编码","templeName":"寺院","templeId":"寺院编号","masterId":"师傅编号",
        "masterName":"师傅","dharmaName":"法名","layName":"姓名","beliefCode":"主信仰","sect":"宗派","traditionCodes":"宗派与信俗",
        "bio":"简介","position":"职务","specialties":"擅长领域","rating":"评分","reviewCount":"评价数","serviceCount":"服务数",
        "services":"服务项目","serviceCode":"服务编码","serviceId":"服务编号","serviceName":"服务","price":"价格","timeSlots":"时段",
        "slots":"可选时段","intentMode":"心愿模式","intentTags":"心愿标签","location":"位置","address":"地址","region":"地区",
        "regionCode":"地区编码","regionName":"地区标签","regionInherited":"跟随所属寺院","manageBy":"管理方",
        "participationMode":"参与方式","regionStatus":"地区状态","templeRegionName":"所属寺院地区",
        "province":"省","city":"市","district":"区县","contact":"联系人","phone":"电话","contactPhone":"联系电话","openingHours":"开放时间",
        "bookingId":"预约编号","bookingNo":"预约单号","bookingDate":"预约日期","timeSlot":"服务时间","meritMoney":"随喜金额",
        "serviceFee":"服务费","totalFee":"合计","paymentStatus":"支付状态","paymentNo":"支付单号","paymentTime":"支付时间",
        "assignTime":"分配时间","taskNo":"任务编号","diyOrderNo":"定制单号","completeTime":"完成时间","certificateUrls":"凭证",
        "followup":"跟进","sourceId":"来源编号","sourceKind":"来源类型","operatorId":"操作人","operatorRole":"操作岗位",
        "action":"操作","userId":"用户编号","userInfo":"用户资料","username":"用户名","nickname":"昵称","email":"邮箱",
        "mobile":"手机","account":"账号","emailVerified":"邮箱已验证","roles":"岗位","permissions":"权限","loginAllowed":"允许登录",
        "profile":"申请资料","accountStatus":"账号状态","template":"模板","summary":"概览","question":"问题","answer":"答复","text":"正文",
        "orderNo":"订单号","orderId":"订单编号","orderType":"订单类型","items":"明细","skuId":"规格编号","productName":"商品",
        "productId":"商品编号","categoryId":"分类编号","category":"分类","stock":"库存","quantity":"数量","unitPrice":"单价","unit":"单位",
        "spec":"规格","marketPrice":"市场价","freightTemplateId":"运费模板","tags":"标签","skus":"商品规格","sales":"销量",
        "totalAmount":"订单金额","discountAmount":"优惠金额","payAmount":"实付金额","freightAmount":"运费","receiver":"收件人",
        "trackingNo":"运单号","expressCompany":"快递公司","shippingAddress":"收货地址","returnNo":"退货单号","refundAmount":"退款金额",
        "materialName":"材料","materialFee":"材料费","blessFee":"加持费","shape":"形状","diameterMm":"直径（毫米）","colorHex":"颜色",
        "materialType":"材质","designId":"设计编号","amount":"金额","amountCents":"金额","statusText":"状态说明","paymentChannel":"支付渠道",
        "confirmedCents":"已确认","pendingCents":"待确认","recordedPaidCents":"已记账","netCents":"净额","grossCents":"总额",
        "commissionCents":"佣金","withdrawals":"提现申请","settlements":"结算单","orderCount":"订单数","totalOrders":"订单总数",
        "totalIncome":"总收入","totalSales":"累计销售额","todaySales":"今日销售额","todayOrders":"今日订单","pendingShip":"待发货",
        "pendingWithdraw":"待提现","commissionIncome":"平台佣金","templeIncome":"寺院收入","masterIncome":"师傅收入","shopIncome":"商城收入",
        "pendingCount":"待审核","approvedCount":"已通过","rejectedCount":"已退回","refundRate":"退款率","avgOrderValue":"客单价",
        "rate":"比例","rateBps":"费率（基点）","channel":"渠道","applicantType":"申请人类型","settleType":"结算类型","settleNo":"结算单号",
        "totalSpent":"累计消费","count":"数量","targetType":"对象类型","targetId":"对象编号","bizType":"业务类型","bizId":"业务编号",
        "targetAudience":"面向人群","titleTemplate":"标题模板","contentTemplate":"正文模板","word":"词条","value":"数值","revision":"修订号",
        "auditRemark":"审核意见","priceCents":"价格","pointsPrice":"所需积分","totalCount":"发放总量","reviewStatus":"审核状态",
        "linkType":"链接类型","linkValue":"链接目标","filename":"文件名","sizeBytes":"文件大小","files":"文件","level":"等级","parentId":"上级编号",
        "startedAt":"开始时间","finishedAt":"结束时间","actorId":"操作人","actorRoles":"操作岗位","result":"结果","method":"请求方法",
        "requestId":"请求编号","durationMs":"耗时（毫秒）","httpStatus":"响应状态","businessCode":"业务码","resultText":"结果",
        "model":"模型","tokens":"词元数","prompt":"提示词","skillCode":"技能","instruction":"指令","version":"版本",
        "error":"错误","errorMessage":"异常信息","knowledgeBaseIds":"知识库","tools":"工具","skills":"技能","chapters":"章节",
        "feedback":"反馈","role":"角色","message":"消息","comments":"评论","records":"记录","receipts":"回执","logs":"进度记录",
        "evidence":"证明材料","list":"记录","contentType":"内容类型","modelName":"模型名",
        "site":"场地","zone":"分区","capacity":"容纳人数","closed":"已关闭","lights":"供灯","wishes":"心愿","rooms":"场地","halls":"殿堂",
        "salesTrend":"销售趋势","trend":"趋势","topProducts":"热销商品","boards":"板块","visits":"访问量","participants":"参与人数",
        "points":"积分","completed":"已完成","pending":"待确认","confirmed":"已确认","cancelled":"已取消","active":"生效中",
        "board":"业务板块","users":"用户数","visitors":"访客数","usage":"使用情况","multiDay":"多日访问",
        "business":"业务","funnel":"转化","keyUsers":"核心用户","lastUsed":"最近使用","days":"天数","paymentTimeText":"支付时间",
        "totalSettlement":"总结算","totalWithdrawal":"总提现","todayIncome":"今日收入","todayBookings":"今日预约","pendingReview":"待审核",
        "skillCodes":"技能编码","toolCodes":"工具编码","requiredFields":"必填字段","retrieval":"检索","candidateCount":"候选数","resultCount":"结果数",
        "rerankModel":"重排模型","rerankRequired":"强制重排","graphEnabled":"启用图谱","userName":"用户名称","errorCount":"异常数量",
        "parse_status":"解析状态","file_name":"文件名","readCount":"阅读数","viewCount":"查看次数","provider":"供应商","baseUrl":"服务地址",
        "language":"语言","maxInputChars":"最大输入长度","contextWindow":"上下文长度","unmetered":"未计量次数","modelAttempts":"模型调用次数",
        "inputRate":"输入费率","outputRate":"输出费率","defaultModel":"默认模型","webSearchProvider":"搜索服务","warningPercent":"预警比例",
        "totalUsers":"用户总数","totalBookings":"预约总数","success":"成功","submittedAt":"提交时间","validUntil":"有效期",
        "maxOutputTokens":"最大输出","dailyLimit":"每日限额","freeDaily":"每日免费次数","budgetCents":"预算","costMicros":"成本（微元）"
    ]
    static let values: [String:String] = [
        "limited_discount":"限时折扣","festival":"节日活动","temple_event":"寺院法会","category":"品类券","new_user":"新人券",
        "full_reduce":"满减券","discount":"折扣券","customer_home":"信众首页","ad_landing":"站内功能页","by_piece":"按件","by_weight":"按重量",
        "aggregate":"聚合页","product":"商品","service":"服务","activity":"营销活动","reward":"积分活动","ai":"AI 问事","diy":"DIY 手串",
        "web":"外部网址","in_return":"法物寄回","return_shipping":"退货运输中","awaiting_blessing":"待加持","handled":"已处理",
        "certified":"已认证","legacy":"历史订单","closed":"已关闭","partially_refunded":"部分退款","processing":"处理中","settled":"已结算",
        "han_buddhism":"汉传佛教","theravada_buddhism":"南传佛教","tibetan_buddhism":"藏传佛教","daoism":"道教","taoism":"道教","folk":"民间信仰",
        "onsite":"到场","proxy":"代办","running":"执行中","passed":"已通过","queued":"排队中","awaiting_input":"待补充资料","expired":"已过期",
        "citation":"引用有问题","incorrect":"计算或事实有误","irrelevant":"没有回答问题","unclear":"解释不清楚","safety":"内容不合适","other":"其他问题",
        "pending":"待确认","pending_review":"待审核","pending_payment":"待支付","confirmed":"已确认","in_progress":"进行中",
        "pending_receipt":"待确认回执","reviewed":"已评价","cancelled":"已取消","completed":"已完成","approved":"已通过",
        "unassigned":"未分配","dispatched":"待分配","assigned":"已分配","accepted":"已接单","rejected":"已退回","returned":"已退回",
        "enabled":"启用","disabled":"停用","on_sale":"已上架","off_sale":"已下架","on_shelf":"已上架","off_shelf":"已下架","paid":"已支付","unpaid":"未支付",
        "success":"成功","failed":"失败","unknown":"待确认","received":"已签收","pending_ship":"待发货","shipped":"已发货",
        "refunded":"已退款","refunding":"退款中","making":"制作中","first_pass":"初审通过","submitted":"待审核","in_making":"制作中","awaiting_shipment":"待发货","return_received":"退货已收","return_shipped":"退货在途","inherit":"沿用默认","custom":"自定义","open":"待解决","resolved":"已解决","draft":"草稿","published":"已发布",
        "offline":"已下线","banned":"已封禁","active":"生效中","normal":"正常","public":"公开","private":"私密","hidden":"隐藏",
        "master":"师傅","customer":"用户","temple":"寺院","temple_admin":"寺院管理员","all":"全部","in_app":"站内信",
        "available":"可预约","off":"休息","mock":"模拟支付","accounting_only":"仅记账","sandbox":"模拟","system":"系统",
        "refund_pending":"退款处理中","receipt_revision":"回执待补充","overdue":"服务逾期","schedule_conflict":"排班冲突",
        "unhandled":"待跟进","following":"跟进中","escalated":"已提请平台协助","pending_reviewing":"待审核","locked":"已锁定"
    ]
    static func label(_ key: String) -> String { L10n.lookup(labels[key] ?? key) }
    static func value(_ raw: Any?, _ key: String) -> String {
        if let n = raw as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return L10n.lookup(n.boolValue ? "是" : "否") }
            if ["refundRate","commissionRate","rate"].contains(key) { return n.doubleValue.formatted(.percent.precision(.fractionLength(0...2))) }
            if key.hasSuffix("Cents") {
                return (n.decimalValue / 100).formatted(.currency(code:"CNY").locale(Locale(identifier:"zh_CN")))
            }
            if ["avgOrderValue","settleAmount","commissionAmount","totalAmount","payAmount","price","unitPrice","totalFee","amount","commissionIncome","totalIncome","masterIncome","templeIncome","shopIncome","todaySales","totalSales","marketPrice","serviceFee","refundAmount","freightAmount","todayIncome","totalSettlement","totalWithdrawal"].contains(key) {
                return n.decimalValue.formatted(.currency(code:"CNY").locale(Locale(identifier:"zh_CN")))
            }
            if key == "sizeBytes" { return ByteCountFormatter.string(fromByteCount:n.int64Value,countStyle:.file) }
            return n.stringValue
        }
        if let s = raw as? String {
            if key == "board" { return L10n.lookup(["wish":"心愿服务","diy":"手串设计","shop":"商城","ai":"问玄","points":"积分活动"][s] ?? s) }
            if ["status","paymentStatus","kind","type","targetAudience","role","followup","reason","channel","platformStatus","shelfStatus","manageBy","beliefCode","intentMode","participationMode"].contains(key) {
                return values[s].map(L10n.lookup) ?? s
            }
            return s
        }
        if let array = raw as? [String] { return array.joined(separator:"、") }
        return ""
    }

    static func visible(_ key: String) -> Bool {
        let k = key.lowercased()
        return !["accesstoken","refreshtoken","token","authorization","password","passwordhash","apikey","secret",
                 "rawdata","secretkey","signature","credential","privatekey","renderassets"].contains(k)
          && !k.hasSuffix("password") && !k.hasSuffix("apikey")
    }
}

struct EntryRow: View {
    let record: AdminRecord
    var body: some View {
        let rawState = record.firstText("status","paymentStatus","reviewStatus","followup")
        let state = rawState == "pending_review" && record["paymentStatus"] != nil && record.firstText("paymentStatus") != "success" ? "pending_payment" : rawState
        let subtitle = record.firstText("orderNo","masterName","templeName","category","type","username","email","summary","reason","content")
        let time = record.firstText("bookingDate","createdAt","createTime","updatedAt","publishTime","date","time")
        let amount = ["payAmount","totalFee","price","unitPrice","settleAmount","amountCents","totalAmount","priceCents","amount"].first { record[$0] is NSNumber }
        HStack(alignment:.center,spacing:12) {
            let link = record.firstText("mainImage","coverImage","image","avatar","imageUrl","url")
            if link.hasPrefix("https://"), let url = URL(string:link), url.query == nil {
                AsyncImage(url:url) { image in image.resizable().scaledToFill() } placeholder: { Color("Jade").opacity(0.08) }
                    .frame(width:54,height:54).clipShape(RoundedRectangle(cornerRadius:10))
            }
            VStack(alignment:.leading,spacing:5) {
                Text(record.recordTitle.isEmpty ? (subtitle.isEmpty ? time : subtitle) : record.recordTitle)
                    .font(.headline).lineLimit(2)
                if !subtitle.isEmpty && subtitle != record.recordTitle {
                    Text(AdminDisplay.value(subtitle,"type")).foregroundStyle(.secondary).lineLimit(2)
                }
                if !record.firstText("paymentNo").isEmpty && record["channel"] != nil {
                    let mode = record.firstText("channel") == "mock" ? "模拟收支" : (record["live"] as? Bool == true ? "Stripe":"Stripe 测试")
                    Label(L10n.lookup(mode),systemImage:"creditcard").font(.caption).foregroundStyle(.secondary)
                }
                if let cents = record["amountCents"] as? Int, let refunded = record["refundedCents"] as? Int, refunded > 0 {
                    Text(L10n.text("已退 \(AdminDisplay.value(refunded,"refundedCents")) · 净收 \(AdminDisplay.value(cents-refunded,"netCents"))")).font(.caption)
                }
                if !record.firstText("dispute").isEmpty { Label(L10n.text("需复核"),systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                if !time.isEmpty && time != record.recordTitle {
                    Text(time).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer(minLength:4)
            VStack(alignment:.trailing,spacing:6) {
                if let amount { Text(AdminDisplay.value(record[amount],amount)).font(.headline).monospacedDigit() }
                if !state.isEmpty {
                    Text(AdminDisplay.value(state,"status")).font(.caption.weight(.medium))
                        .foregroundStyle(["rejected","failed","cancelled","banned"].contains(state) ? Color.red : Color("Jade"))
                }
            }
        }
        .padding(.vertical,7).frame(minHeight:52)
    }
}

struct RecordFields: View {
    let data: AdminRecord
    var excluding: Set<String> = []
    var body: some View {
        let keys = data.keys.filter { key in
            !excluding.contains(key) && AdminDisplay.visible(key) && !(data[key] is NSNull)
        }.sorted { AdminDisplay.label($0) < AdminDisplay.label($1) }
        ForEach(keys,id:\.self) { key in
            if let nested = data[key] as? AdminRecord, !nested.isEmpty {
                DisclosureGroup(AdminDisplay.label(key)) { AnyView(RecordFields(data:nested)) }
            } else if let nested = data[key] as? [AdminRecord], !nested.isEmpty {
                DisclosureGroup(AdminDisplay.label(key) + " · \(nested.count)") {
                    ForEach(nested.indices,id:\.self) { index in
                        DisclosureGroup(nested[index].recordTitle.isEmpty ? "\(index+1)" : nested[index].recordTitle) {
                            AnyView(RecordFields(data:nested[index]))
                        }
                    }
                }
            } else {
                let text = AdminDisplay.value(data[key],key)
                if !text.isEmpty {
                    LabeledContent(AdminDisplay.label(key)) {
                        Text(text).foregroundStyle(.primary).multilineTextAlignment(.trailing)
                            .textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                    }.padding(.vertical,3)
                }
            }
        }
    }
}

struct AdminExport: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText,.data] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
    init(rows: [AdminRecord]) {
        let keys = Set(rows.flatMap(\.keys)).filter(AdminDisplay.visible).sorted()
        func quote(_ value: String) -> String {
            let safe = value.first.map { "=+-@\t\r".contains($0) } == true ? "'" + value : value
            return "\"" + safe.replacingOccurrences(of:"\"",with:"\"\"") + "\""
        }
        let headings = keys.map { quote(AdminDisplay.label($0)) }.joined(separator:",")
        let lines = rows.map { row in keys.map { quote(AdminDisplay.value(row[$0],$0)) }.joined(separator:",") }
        data = Data(("\u{FEFF}" + ([headings] + lines).joined(separator:"\r\n")).utf8)
    }
}
