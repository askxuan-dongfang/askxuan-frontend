import type { RouteRecordRaw } from 'vue-router'
import { agentCenterSections } from '@/views/ai/centerNavigation'
const meta = { parent: 'AI 开发中心', roles: ['platform_super'] }
export const agentCenterRoutes: RouteRecordRaw[] = [
  { path: '', name: 'AgentCenter-Home', component: () => import('@/views/ai/AgentOperationsView.vue'), meta: { ...meta, title: '智能体工作台', agentSection: 'config' } },
  ...agentCenterSections.map(item => ({
    path: item.path.slice('/ai/'.length), name: `AgentCenter-${item.path.split('/').pop()}`,
    component: () => import('@/views/ai/AgentOperationsView.vue'),
    meta: { ...meta, title: item.title, agentSection: item.section },
  })),
  { path: 'knowledge', component: () => import('@/views/ai/KnowledgeCenterView.vue'), meta: { ...meta, title: '知识库' } },
  { path: 'connections', component: () => import('@/views/ai/ConnectionsView.vue'), redirect: '/ai/connections/models', meta: { ...meta, title: '系统设置' }, children: [
    { path: 'models', component: () => import('@/views/ai/ModelLibraryView.vue'), meta: { ...meta, title: '模型库' } },
    { path: 'legacy', component: () => import('@/views/settings/SettingsAiView.vue'), props: { section: 'models', embedded: true }, meta: { ...meta, title: '原有连接与运行参数' } },
    { path: 'quota', component: () => import('@/views/ai/QuotaView.vue'), meta: { ...meta, title: '问答额度' } },
    { path: 'search', component: () => import('@/views/settings/SettingsAiView.vue'), props: { section: 'search', embedded: true }, meta: { ...meta, title: '联网搜索' } },
    { path: 'knowledge', redirect: '/ai/connections/models', meta: { ...meta, title: '模型库' } },
  ] },
]
