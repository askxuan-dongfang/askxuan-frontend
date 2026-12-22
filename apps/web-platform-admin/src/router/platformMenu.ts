import type { AdminWorkspace, WorkspaceItem } from '../../../../packages/admin-ui/workspaces'

export type Destination = { path: string; title: string; aliases?: string[] }
export interface PlatformItem extends WorkspaceItem {
  aliases?: string[]
  pages?: Destination[]
  shortcuts?: Destination[]
}
export interface PlatformGroup extends AdminWorkspace {
  children: PlatformItem[]
}

function link(path: string, title: string, ...aliases: string[]): Destination {
  return { path, title, aliases }
}

function section(title: string, ...pages: Destination[]): PlatformItem {
  return { path: pages[0].path, title, pages }
}

// Existing list, edit and review URLs stay authoritative. Only the platform
// administrator uses this directory. Each destination is still checked by the router.
export const platformGroups: PlatformGroup[] = [
  { title: '工作台', icon: 'Odometer', children: [
    link('/dashboard', '平台总览', '待办'),
    section('经营分析', link('/dashboard/boards', '板块分析'), link('/commerce/reports', '商城经营报表', '数据报表', '销售额')),
    link('/commerce', '商城概览', '现金商城工作台', '商城与 DIY 监管', '商城运营中心', '今日工作台'),
  ] },
  { title: '机构与用户', icon: 'OfficeBuilding', children: [
    link('/temple/list', '寺院', '寺院列表', '寺庙'),
    link('/master/list', '法师', '法师列表', '师傅', '大师'),
    link('/user/list', '用户', '用户列表', '信众'),
  ] },
  { title: '订单与履约', icon: 'Van', children: [
    section('服务订单', link('/services/overview', '预约与咨询', '服务与履约监管', '即时咨询', '预约服务'), link('/services/temple-exceptions', '寺院异常', '寺院异常监管', '异常跟进')),
    link('/commerce/orders', '商城订单', '现金订单', '商品订单', '发货'),
    link('/commerce/diy-orders', '手串订单', 'DIY 订单', '手串审核', '手串待审核', '模拟订单自动审核', '定制订单', '制作', '发货'),
    link('/commerce/points-orders', '积分兑换单', '积分订单', '兑换订单', '发货'),
    link('/commerce/returns', '退货售后', '退货列表', '退货退款', '商城售后'),
    link('/commerce/logistics', '物流与运费', '物流管理', '物流追踪', '运单', '快递公司', '运费模板'),
  ] },
  { title: '商品与手串', icon: 'Shop', children: [
    section('商品管理', link('/commerce/products', '商品列表', '现金商品'), link('/commerce/categories', '商品分类', '分类管理')),
    link('/commerce/points-mall', '积分商品', '积分商城', '兑换商品'),
    link('/commerce/materials', '手串材料', 'DIY 材料', '珠子', '材料库存', '素材'),
    link('/commerce/services', '开光服务', 'DIY 开光服务', '加持', '历史附加服务'),
  ] },
  { title: '审核与治理', icon: 'Checked', children: [
    section('入驻与资质', link('/onboarding/review', '认证与入驻审核'), link('/temple/review', '寺院初审与终审', '寺院审核'), link('/master/review', '法师资质审核', '法师审核')),
    section('大师广场', link('/audit/design', '广场内容审核', '帖子', '视频'), link('/audit/comment', '广场评论审核')),
    link('/audit/bracelets', '手串设计广场', '设计广场管理', '作品下架', 'DIY 广场'),
    link('/audit/report', '举报处理', '投诉'),
    link('/settings/dict', '敏感词', '敏感词管理', '违禁词'),
  ] },
  { title: '财务中心', icon: 'Money', children: [
    section('财务概览', link('/finance/overview', '财务概览', '抽成配置', '模拟收支与结算'), link('/finance/summary', '收支汇总'), link('/finance/payout-sandbox', '模拟打款测试', '测试工具')),
    link('/finance/payments', '支付对账与退款', '收支记录', '支付流水', '退款记录'),
    section('结算管理', link('/finance/temple', '寺院结算'), link('/finance/master', '法师结算')),
    link('/finance/reconcile', '提现审核', '提现审核与收支汇总', '法师提现', '提现记录'),
    link('/commerce/creator-rewards', '创作返利', '创作奖励与提现', '创作收益', '创作者提现', '人工打款'),
  ] },
  { title: '运营中心', icon: 'Promotion', children: [
    section('首页管理', link('/marketing/home-display', '首页分类展示'), link('/marketing/banner', '首页活动与广告', '轮播', '广告投放', 'Banner')),
    link('/marketing/activity', '营销活动', '活动管理', '折扣', '节日活动', '寺院法会'),
    link('/marketing/coupon', '优惠券', '优惠券管理', '发券'),
    link('/marketing/rewards', '积分活动', '积分活动与奖品', '奖池', '转盘', '抽奖', '奖品履约'),
    link('/marketing/notifications', '消息与公告', '通知', '发送记录'),
    link('/marketing/garden', '问玄·十方', '在线祈福', '园区', '殿堂', '造像', '共修', '供奉', '祈愿'),
  ] },
  { title: 'AI 开发中心', icon: 'Connection', children: [
    section('智能体配置', link('/ai', '人设与模型', '智能体工作台'), link('/ai/dialogue', '对话策略'), link('/ai/context', '知识与记忆'), link('/ai/safety', '安全与内容限制'), link('/ai/releases', '配置历史', '版本')),
    { ...link('/ai/tools', '技能与工具', 'MCP', '平台业务能力'),
      shortcuts: [link('/ai/tools?tool=search', '联网开关', '联网搜索', '管理联网搜索')] },
    section('专题报告', link('/ai/topics', '报告配置'), link('/ai/report-pricing', '报告定价', '报告价格')),
    link('/ai/knowledge', '知识库', '文档', '检索验证', 'Wiki', '实体图谱'),
    section('测试与评测', link('/ai/debug', '单次试答', '调试'), link('/ai/evaluations', '批量评测'), link('/ai/comparison', '效果对比'), link('/ai/feedback', '问题反馈')),
    section('运行监控', link('/ai/runs', '对话与工具'), link('/ai/errors', '异常分析'), link('/ai/consumption', '用量与成本')),
    section('模型与接入', link('/ai/connections/models', '模型库', '默认用途', '系统设置'), link('/ai/connections/search', '搜索服务', '联网搜索'), link('/ai/connections/quota', '问答额度与积分'), link('/ai/connections/legacy', '连接与运行参数', '原有连接与运行参数')),
  ] },
  { title: '系统设置', icon: 'Setting', children: [
    section('账号与角色', link('/settings/account', '账号管理', '管理账号'), link('/settings/role', '角色权限', '授权')),
    section('业务字典', link('/settings/taxonomy', '信仰与心愿标准'), link('/settings/directory-tags', '资料标签', '宗派信俗与资料选项', '筛选标签', '师傅身份', '擅长领域'), link('/settings/regions', '地区标签')),
    link('/settings/service-intentions', '心愿与服务', '心愿与服务关联', '标准服务规则'),
    link('/settings/log', '操作日志', '审计'),
    link('/settings/backup', '数据备份'),
  ] },
]

const index = new Map<string, PlatformItem>()
for (const group of platformGroups) {
  for (const item of group.children) {
    for (const page of item.pages ?? [item]) index.set(page.path, item)
  }
}

export function platformItem(path: string) {
  const clean = path.replace(/\/$/, '')
  if (clean === '/commerce/dashboard') return index.get('/commerce')
  return index.get(clean === '/ai/agent' ? '/ai' : clean)
}
