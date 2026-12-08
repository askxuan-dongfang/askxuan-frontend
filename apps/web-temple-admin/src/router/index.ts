import { ElMessage } from '@/i18n'
import { t as localizeTitle, subscribeLanguage } from '../../../../packages/localization/language'

import { t as uiText } from '../../../../packages/localization/language'
import { createRouter, createWebHistory, type RouteRecordRaw } from 'vue-router'

import { useAuthStore } from '@/stores/auth'
import { templeMenu, activeTempleMenu } from '@/navigation'
import DefaultLayout from '@/layouts/DefaultLayout.vue'

const routes: RouteRecordRaw[] = [
  {
    path: '/login',
    name: 'login',
    component: () => import('@/views/LoginView.vue'),
    meta: { title: '登录', public: true }
  },
  {
    path: '/',
    component: DefaultLayout,
    redirect: '/dashboard',
    // RBAC：仅寺庙管理员（及平台超管）可进入本管理台
    meta: { roles: ['temple_admin', 'platform_super'] },
    children: [
      {path:'exceptions',component:()=>import('@/views/ExceptionsView.vue'),meta:{title:'异常跟进'}},
      {path:'schedules',component:()=>import('@/views/SchedulesView.vue'),meta:{title:'排班日历'}},
      {path:'team',redirect:'/settings'},
      {path:'growth',name:'growth',component:()=>import('@/views/GrowthView.vue'),meta:{title:'成长优惠参与',roles:['temple_admin']}},
      {path:'wallet',name:'wallet',component:()=>import('@/views/WalletView.vue'),meta:{title:'结算记录'}},
      {path:'fulfillment',name:'fulfillment',component:()=>import('@/views/JourneyWorkView.vue'),meta:{title:'履约工作台'}},
      {path:'masters/accounts',name:'master-accounts',component:()=>import('@/views/ManagedAccountsView.vue'),meta:{title:'大师账号分配'}},
      {
        path: 'dashboard',
        name: 'dashboard',
        component: () => import('@/views/DashboardView.vue'),
        meta: { title: '工作台' }
      },
      {
        path: 'temple-info',
        name: 'temple-info',
        component: () => import('@/views/TempleInfoView.vue'),
        meta: { title: '寺院信息' }
      },
      {
        path: 'temple-gallery',
        name: 'temple-gallery',
        component: () => import('@/views/TempleGalleryView.vue'),
        meta: { title: '寺院图册' }
      },
      {
        path: 'masters',
        name: 'master-list',
        component: () => import('@/views/MasterListView.vue'),
        meta: { title: '法师管理' }
      },
      {
        path: 'masters/edit/:id?',
        name: 'master-edit',
        component: () => import('@/views/MasterEditView.vue'),
        meta: { title: '法师编辑' }
      },
      {
        path: 'services',
        name: 'service-list',
        component: () => import('@/views/ServiceListView.vue'),
        meta: { title: '服务管理' }
      },
      {
        path: 'services/edit/:id?',
        name: 'service-edit',
        component: () => import('@/views/ServiceEditView.vue'),
        meta: { title: '服务编辑' }
      },
      {
        path: 'bookings',
        name: 'booking-list',
        component: () => import('@/views/BookingListView.vue'),
        meta: { title: '预约管理' }
      },
      {
        path: 'bookings/:id',
        name: 'booking-detail',
        component: () => import('@/views/BookingDetailView.vue'),
        meta: { title: '预约详情' }
      },
      {
        path: 'blessing-tasks',
        name: 'blessing-task-list',
        component: () => import('@/views/BlessingTaskListView.vue'),
        meta: { title: '加持任务' }
      },
      {
        path: 'blessing-tasks/:id',
        name: 'blessing-task-detail',
        component: () => import('@/views/BlessingTaskDetailView.vue'),
        meta: { title: '加持任务详情' }
      },
      {
        path: 'reviews',
        name: 'review-list',
        component: () => import('@/views/ReviewListView.vue'),
        meta: { title: '评价管理' }
      },
      {
        path: 'report',
        name: 'report',
        component: () => import('@/views/ReportView.vue'),
        meta: { title: '经营统计' }
      },
      {
        path: 'settings',
        name: 'settings',
        component: () => import('@/views/SettingsView.vue'),
        meta: { title: '系统设置' }
      }
    ]
  },
  {path:'/onboarding',name:'onboarding',component:()=>import('@/views/OnboardingView.vue'),meta:{title:'寺院入驻',roles:['temple_applicant','temple_admin']}},
  { path: '/:pathMatch(.*)*', redirect: '/dashboard' }
]

const router = createRouter({
  history: createWebHistory(import.meta.env.BASE_URL),
  routes,
  scrollBehavior(to, from, position) {
    if (window.matchMedia('(max-width: 767px)').matches) {
      if (position) return position
      if (to.path === from.path) return false
    }
    return { top: 0 }
  }
})

router.beforeEach(async (to) => {
  const auth = useAuthStore()
  // 设置标题
  if (to.meta.title) document.title = `${localizeTitle(to.meta.title)} · ${localizeTitle('寺院管理台')}`
  if(auth.isLogin&&auth.roles.includes('temple_applicant')&&to.name!=='onboarding')return {path:'/onboarding'}
  // 公开路由放行
  if (to.meta.public) {
    if (auth.isLogin && to.name === 'login') return { path: '/dashboard' }
    return true
  }
  // 未登录跳登录
  if (!auth.isLogin) {
    return { path: '/login', query: { redirect: to.fullPath } }
  }
  if (to.name !== 'onboarding') {
    try { await auth.syncWorkspace() } catch {
      auth.logout()
      return { path: '/login', query: { redirect: to.fullPath } }
    }
  }
  // RBAC：JWT 解码 roles 与路由 meta.roles 取交集
  const required = to.matched.flatMap((r) => (r.meta.roles as string[] | undefined) || [])
  if (required.length && !required.some((role) => auth.roles.includes(role))) {
    auth.logout()
    ElMessage.error(uiText('当前账号无寺院管理台权限，请使用寺院管理员账号登录'))
    return { path: '/login', query: { redirect: to.fullPath, denied: '1' } }
  }
  let permission = templeMenu.flatMap(group=>group.children).find(item=>item.path===activeTempleMenu(to.path))?.permission
  if (to.path.startsWith('/masters/edit')) permission='temple.people.write'
  if (to.path.startsWith('/services/edit')) permission='temple.services.write'
  if (permission && !auth.can(permission)) { ElMessage.warning(uiText('暂无访问权限')); return {path:'/dashboard'} }
  return true
})

export default router

subscribeLanguage(() => { document.title = `${localizeTitle(router.currentRoute.value.meta.title || '')} · ${localizeTitle('寺院管理台')}` })
