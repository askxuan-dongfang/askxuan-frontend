export interface WorkspaceItem { path: string; title: string; pending?: boolean; menuSection?: string }
export interface AdminWorkspace { title: string; icon: string; children: WorkspaceItem[]; direct?: boolean }

export const agentCenterSections = [
  { path: '/ai/agent', title: '人设与模型', section: 'config' },
  { path: '/ai/dialogue', title: '对话策略', section: 'dialogue' },
  { path: '/ai/context', title: '知识与记忆', section: 'context' },
  { path: '/ai/tools', title: '技能与工具', section: 'skills' },
  { path: '/ai/topics', title: '专题报告', section: 'topics' },
  { path: '/ai/debug', title: '单次试答', section: 'debug' },
  { path: '/ai/evaluations', title: '批量评测', section: 'evaluation' },
  { path: '/ai/comparison', title: '效果对比', section: 'comparison' },
  { path: '/ai/feedback', title: '问题反馈', section: 'feedback' },
  { path: '/ai/runs', title: '对话与工具', section: 'runs' },
  { path: '/ai/errors', title: '异常分析', section: 'errors' },
  { path: '/ai/consumption', title: '用量与成本', section: 'consumption' },
  { path: '/ai/safety', title: '安全与内容限制', section: 'safety' },
  { path: '/ai/releases', title: '配置历史', section: 'versions' },
] satisfies (WorkspaceItem & { section: string })[]

const aiWorkspaceItems: WorkspaceItem[] = [
  { path: '/ai', title: '智能体工作台' },
  { path: '/ai/tools', title: '技能与工具' },
  { path: '/ai/topics', title: '专题报告' },
  { path: '/ai/knowledge', title: '知识库' },
  { path: '/ai/debug', title: '测试与评测' },
  { path: '/ai/runs', title: '运行监控' },
  { path: '/ai/connections/models', title: '系统设置' },
]

// Paths and permissions belong to the existing router. A pending item creates no route.
export const adminWorkspaces: AdminWorkspace[] = [
  { title: '工作台', icon: 'Odometer', children: [
    { path: '/dashboard', title: '平台总览' }, { path: '/dashboard/boards', title: '板块分析' }, { path: '/commerce/dashboard', title: '现金商城工作台' }
  ] },
  { title: '机构与人员', icon: 'OfficeBuilding', children: [
    { path: '/temple/list', title: '寺院列表' }, { path: '/master/list', title: '法师列表' }, { path: '/user/list', title: '用户列表' }
  ] },
  { title: '服务与履约', icon: 'Van', children: [
    { path: '/services/overview', title: '服务与履约监管' },
    { path: '/services/temple-exceptions', title: '寺院异常监管' }
  ] },
  { title: '商城与 DIY', icon: 'Shop', children: [
    { path: '/commerce', title: '商城与 DIY 监管' }, { path: '/commerce/products', title: '商品管理' },
    { path: '/commerce/categories', title: '商品分类' }, { path: '/commerce/materials', title: 'DIY 材料' },
    { path: '/commerce/services', title: 'DIY 开光服务' }, { path: '/commerce/orders', title: '商城订单' },
    { path: '/commerce/diy-orders', title: 'DIY 订单' }, { path: '/commerce/logistics', title: '物流与运费' },
    { path: '/commerce/returns', title: '退货售后' }, { path: '/commerce/points-mall', title: '积分商城' }
  ] },
  { title: '审核与治理', icon: 'Checked', children: [
    { path: '/onboarding/review', title: '认证与入驻审核' }, { path: '/temple/review', title: '寺院初审与终审' },
    { path: '/master/review', title: '法师资质审核' }, { path: '/audit/comment', title: '广场评论审核' },
    { path: '/audit/design', title: '广场内容审核' }, { path: '/audit/report', title: '举报处理' },
    { path: '/settings/dict', title: '敏感词管理' }
  ] },
  { title: '财务中心', icon: 'Money', children: [
    { path: '/finance/overview', title: '财务概览' }, { path: '/finance/temple', title: '寺院结算' },
    { path: '/finance/master', title: '法师结算' }, { path: '/finance/reconcile', title: '提现审核与收支汇总' },
    { path: '/finance/payout-sandbox', title: '模拟打款测试' },
    { path: '/commerce/creator-rewards', title: '创作奖励与提现' }
  ] },
  { title: '运营中心', icon: 'Promotion', children: [
    { path: '/marketing/garden', title: '问玄·十方' },
    { path: '/marketing/home-display', title: '首页分类展示' },
    { path: '/marketing/notifications', title: '消息与公告' },
    { path: '/marketing/banner', title: '首页活动与广告' }, { path: '/marketing/activity', title: '活动管理' },
    { path: '/commerce/reports', title: '商城经营报表' },
    { path: '/marketing/growth', title: '成长体系' }, { path: '/marketing/rewards', title: '积分活动与奖品' },
    { path: '/marketing/coupon', title: '优惠券管理' },
    { path: '/ai/report-pricing', title: '报告定价' }
  ] },
  { title: 'AI 开发中心', icon: 'Connection', children: aiWorkspaceItems },
  { title: '基础标准', icon: 'Collection', children: [
    { path: '/settings/taxonomy', title: '信仰与心愿标准' },
    { path: '/settings/directory-tags', title: '宗派信俗与资料选项' }, { path: '/settings/regions', title: '地区标签' },
    { path: '/settings/service-intentions', title: '心愿与服务关联' }
  ] },
  { title: '系统与权限', icon: 'Setting', children: [
    { path: '/settings/account', title: '管理账号' }, { path: '/settings/role', title: '角色权限' },
    { path: '/settings/log', title: '操作日志' }, { path: '/settings/backup', title: '数据备份' }
  ] }
]

// Reuse the platform catalog. The shell still checks every leaf against the router.
const commerceGroups = [
  { title: '工作台', icon: 'Odometer', pages: ['dashboard'] },
  { title: '订单中心', icon: 'Van', pages: ['orders', 'diy-orders', 'returns', 'logistics'] },
  { title: '商品', icon: 'Shop', pages: ['products', 'categories', 'points-mall'] },
  { title: '手串定制', icon: 'Brush', pages: ['materials', 'services'] },
  { title: '经营报表', icon: 'TrendCharts', pages: ['reports'] },
]
const entries = new Map(adminWorkspaces.flatMap(group => group.children.map(item => [item.path, item] as const)))
export const shopWorkspaces: AdminWorkspace[] = commerceGroups.map(({ title, icon, pages }) => ({
  title, icon, direct: pages.length === 1, children: pages.map(page => entries.get('/commerce/' + page)!),
}))

export function activeWorkspacePath(path: string): string {
  path = path.replace(/\/$/, '')
  if (path.startsWith('/ai/')) {
    if (path === '/ai/report-pricing') return path
    if (['/ai/evaluations', '/ai/comparison', '/ai/feedback'].includes(path)) return '/ai/debug'
    if (['/ai/errors', '/ai/consumption'].includes(path)) return '/ai/runs'
    if (['/ai/connections', '/ai/releases', '/ai/safety'].includes(path) || path.startsWith('/ai/connections/')) return '/ai/connections/models'
    return aiWorkspaceItems.some(item => item.path === path) ? path : '/ai'
  }
  if (path.startsWith('/temple/detail/')) return '/temple/list'
  if (path.startsWith('/master/detail/') || path === '/master/create') return '/master/list'
  if (path.startsWith('/user/detail/')) return '/user/list'
  if (path.startsWith('/settings/accounts/')) return '/settings/account'
  const shop = path.match(/^\/commerce\/(products|materials|services|orders|diy-orders|returns)\//)
  return shop ? `/commerce/${shop[1]}` : path
}

export function workspaceForPath(path: string) {
  const active = activeWorkspacePath(path)
  return adminWorkspaces.find(group => group.children.some(item => !item.pending && item.path === active))
}

export function workspaceItemForPath(path: string) {
  const active = activeWorkspacePath(path)
  return workspaceForPath(path)?.children.find(item => !item.pending && item.path === active)
}
