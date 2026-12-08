<template>
  <div class="dfx-page dashboard" :class="{ 'is-compact': compact }">
    <PageHeader :title='$t("平台总览")'>
      <template v-if="!compact" #actions>
        <el-button :loading="loading" @click="loadDashboard">{{ $t("刷新数据") }}</el-button>
      </template>
    </PageHeader>

    <div v-if="!compact && loadIssueCount" class="ax-page-feedback" :class="{ 'is-error': loadIssueCount === 5 }" role="status">
      <div class="ax-page-feedback__copy">
        <div class="ax-page-feedback__title">{{ $t((loadIssueCount === 5 ? $t('平台数据暂时无法加载') : $t('部分指标加载失败'))) }}</div>
        <div class="ax-page-feedback__description">{{ $t("失败模块：") }}{{ failedModules.map(name => $t(name)).join('、') }}{{ $t("。失败数据不会以 0 冒充真实结果，请稍后重试。") }}</div>
      </div>
      <el-button :loading="loading" @click="loadDashboard">{{ $t("重新加载") }}</el-button>
    </div>

    <section v-if="visibleTodos.length" class="dashboard__todo" :class="{ 'dfx-card': !compact }" aria-labelledby="dashboard-todo-title">
      <h2 id="dashboard-todo-title" class="chart-card__title">{{ $t("运营待办") }}</h2>
      <div class="dashboard__todo-grid">
        <router-link v-for="todo in visibleTodos" :key="todo.path" :to="todo.path" class="todo-item">
          <el-icon :size="compact ? 18 : 22" :color="compact ? undefined : todo.color" aria-hidden="true"><component :is="todo.icon" /></el-icon>
          <div class="todo-item__info">
            <div class="todo-item__label">{{ $t(todo.label) }}</div>
            <div v-if="!compact" class="todo-item__count">{{ $t(todo.count) }}</div>
          </div>
          <el-icon class="todo-item__chevron" aria-hidden="true"><ArrowRight /></el-icon>
        </router-link>
      </div>
    </section>

    <section v-if="compact && visibleShortcuts.length" class="dashboard__shortcuts" aria-labelledby="dashboard-shortcuts-title">
      <h2 id="dashboard-shortcuts-title">{{ $t("常用入口") }}</h2>
      <div class="dashboard__shortcut-grid">
        <router-link v-for="item in visibleShortcuts" :key="item.path" :to="item.path" class="shortcut-item">
          <el-icon :size="18" aria-hidden="true"><component :is="item.icon" /></el-icon>
          {{ $t(item.label) }}
        </router-link>
      </div>
    </section>

    <template v-if="!compact">
      <div class="dashboard__cards">
        <StatCard :label='$t("平台总收入（元）")' :value="stats.totalIncome" icon="Money" icon-color="#C8A96E" prefix="¥" />
        <StatCard :label='`${$t("结算单")} · ${$t("平台抽成（元）")}`' :value="stats.commissionIncome" icon="Coin" icon-color="#D4A843" prefix="¥" />
        <StatCard :label='$t("寺院资料")' :value="stats.templeCount" icon="OfficeBuilding" icon-color="#C45A3C" :suffix='$t(" 家")' />
        <StatCard :label='$t("法师资料")' :value="stats.masterCount" icon="Avatar" icon-color="#B5453A" :suffix='$t(" 位")' />
        <StatCard :label='$t("注册用户")' :value="stats.userCount" icon="User" icon-color="#5B8C5A" :suffix='$t(" 人")' />
        <StatCard :label='$t("待审核数")' :value="stats.pendingCount" icon="Bell" icon-color="#D4735A" :suffix='$t(" 项")' />
      </div>
      <div class="dashboard__charts">
        <div class="dfx-card chart-card">
          <div class="chart-card__title">{{ $t("结算明细") }}</div>
          <div v-if="overview" ref="pieRef" class="chart-card__body"></div>
          <div v-else class="chart-card__state">{{ $t("收入数据未加载") }}</div>
        </div>
        <div class="dfx-card chart-card">
          <div class="chart-card__title">{{ $t("审核队列状态") }}</div>
          <div v-if="audit" ref="barRef" class="chart-card__body"></div>
          <div v-else class="chart-card__state">{{ $t("审核数据未加载") }}</div>
        </div>
      </div>
    </template>
  </div>
</template>

<script setup lang="ts">
import { withAdminChartTheme, watchAdminCharts } from "../../../../packages/admin-ui/chart-theme"

import { ref, reactive, computed, onMounted, onBeforeUnmount, nextTick } from 'vue'
import { useRouter } from 'vue-router'
import { useAuthStore } from '@/stores/auth'
import { canAccessRoute } from '@/router/access'
import * as echarts from 'echarts'
import PageHeader from '@/components/PageHeader.vue'
import StatCard from '@/components/StatCard.vue'
import { getFinanceOverview } from '@/api/finance'
import { getAuditStatistics } from '@/api/audit'
import { getTempleList } from '@/api/temple'
import { getMasterList } from '@/api/master'
import { getUserList } from '@/api/user'
import type { FinanceOverview, AuditStatistics } from '@/types'

const router = useRouter(), auth = useAuthStore()
const compactQuery = window.matchMedia('(max-width: 767px)')
const compact = ref(compactQuery.matches)

const pieRef = ref<HTMLElement>()
const barRef = ref<HTMLElement>()
let pieChart: echarts.ECharts | null = null
let barChart: echarts.ECharts | null = null
const loading = ref(false)
const loadIssueCount = ref(0)
const failedModules = ref<string[]>([])

const stats = reactive<Record<string, number | string>>({
  totalIncome: '—',
  commissionIncome: '—',
  templeCount: '—',
  masterCount: '—',
  userCount: '—',
  pendingCount: '—'
})

const overview = ref<FinanceOverview | null>(null)
const audit = ref<AuditStatistics | null>(null)

const todos = ref<Array<{ path: string; label: string; count: number | string; icon: string; color: string }>>([
  { path: '/temple/review', label: '寺院入驻审核', count: '查看', icon: 'OfficeBuilding', color: '#C45A3C' },
  { path: '/master/review', label: '法师资质审核', count: '查看', icon: 'Avatar', color: '#B5453A' },
  { path: '/audit/comment', label: '广场评论审核', count: '查看', icon: 'ChatDotRound', color: '#D4A843' },
  { path: '/audit/report', label: '举报待处理', count: '查看', icon: 'Warning', color: '#C45A3C' },
  { path: '/finance/reconcile', label: '提现待审核', count: '—', icon: 'Wallet', color: '#C8A96E' }
])
const shortcuts = [
  { path: '/ai', label: 'AI 开发中心', icon: 'Connection' },
  { path: '/temple/list', label: '寺院管理', icon: 'OfficeBuilding' },
  { path: '/master/list', label: '法师管理', icon: 'Avatar' },
  { path: '/user/list', label: '用户管理', icon: 'User' }
]
const visibleTodos = computed(() => todos.value.filter(({ path }) => canAccessRoute(router.resolve(path), auth.roles, auth.access)))
const visibleShortcuts = computed(() => shortcuts.filter(({ path }) => canAccessRoute(router.resolve(path), auth.roles, auth.access)))

function renderPie() {
  if (!pieRef.value) return
  pieChart?.dispose()
  pieChart = echarts.init(pieRef.value)
  const o = overview.value
  pieChart.setOption(withAdminChartTheme({
    tooltip: { trigger: 'item' },
    legend: { bottom: 0, textStyle: { color: '#C5B097' } },
    series: [
      {
        type: 'pie',
        radius: ['45%', '70%'],
        center: ['50%', '45%'],
        avoidLabelOverlap: false,
        itemStyle: { borderColor: '#2A1E1A', borderWidth: 2 },
        label: { show: false },
        data: [
          { value: o?.templeIncome || 0, name: '寺院结算', itemStyle: { color: '#C45A3C' } },
          { value: o?.masterIncome || 0, name: '法师结算', itemStyle: { color: '#C8A96E' } },
          { value: o?.shopIncome || 0, name: '商城结算', itemStyle: { color: '#5B8C5A' } },
          { value: o?.commissionIncome || 0, name: '平台抽成', itemStyle: { color: '#D4A843' } }
        ]
      }
    ]
  }))
}

function renderBar() {
  if (!barRef.value) return
  barChart?.dispose()
  barChart = echarts.init(barRef.value)
  const a = audit.value
  barChart.setOption(withAdminChartTheme({
    tooltip: { trigger: 'axis' },
    grid: { left: 50, right: 20, top: 30, bottom: 30 },
    xAxis: { type: 'category', data: ['待审核', '已通过', '已驳回'], axisLabel: { color: '#C5B097' }, axisLine: { lineStyle: { color: 'rgba(200,169,110,0.2)' } } },
    yAxis: { type: 'value', axisLabel: { color: '#C5B097' }, splitLine: { lineStyle: { color: 'rgba(200,169,110,0.08)' } } },
    series: [
      {
        type: 'bar',
        barWidth: 36,
        data: [
          { value: a?.pendingCount || 0, itemStyle: { color: '#D4A843' } },
          { value: a?.approvedCount || 0, itemStyle: { color: '#5B8C5A' } },
          { value: a?.rejectedCount || 0, itemStyle: { color: '#C45A3C' } }
        ]
      }
    ]
  }))
}

function onResize() {
  pieChart?.resize()
  barChart?.resize()
}

async function loadDashboard() {
  loading.value = true
  loadIssueCount.value = 0
  failedModules.value = []
  overview.value = null
  audit.value = null
  Object.keys(stats).forEach((key) => { stats[key] = '—' })
  todos.value[4].count = '—'
  const [finRes, auditRes, templeRes, masterRes, userRes] = await Promise.allSettled([
    getFinanceOverview(),
    getAuditStatistics({}),
    getTempleList({ page: 1, size: 1 }),
    getMasterList({ page: 1, size: 1 }),
    getUserList({ page: 1, size: 1 })
  ])

  if (finRes.status === 'fulfilled') {
    overview.value = finRes.value
    stats.totalIncome = finRes.value.totalIncome
    stats.commissionIncome = finRes.value.commissionIncome
    todos.value[4].count = finRes.value.pendingWithdraw
  }
  if (auditRes.status === 'fulfilled') {
    audit.value = auditRes.value
    stats.pendingCount = auditRes.value.pendingCount
  }
  if (templeRes.status === 'fulfilled') stats.templeCount = templeRes.value.total
  if (masterRes.status === 'fulfilled') stats.masterCount = masterRes.value.total
  if (userRes.status === 'fulfilled') stats.userCount = userRes.value.total

  const namedResults = [
    ['财务概览', finRes],
    ['审核统计', auditRes],
    ['寺院数量', templeRes],
    ['法师数量', masterRes],
    ['用户数量', userRes]
  ] as const
  failedModules.value = namedResults.filter(([, result]) => result.status === 'rejected').map(([name]) => name)
  loadIssueCount.value = failedModules.value.length

  await nextTick()
  renderPie()
  renderBar()
  loading.value = false
}

function updateLayout() {
  compact.value = compactQuery.matches
  if (compact.value) {
    pieChart?.dispose()
    barChart?.dispose()
    pieChart = barChart = null
  } else if (!loading.value) {
    void loadDashboard()
  }
}

onMounted(() => {
  stopChartWatch = watchAdminCharts(refreshChartAppearance, onResize)
  compactQuery.addEventListener('change', updateLayout)
  updateLayout()
})

onBeforeUnmount(() => {
  compactQuery.removeEventListener('change', updateLayout)
  stopChartWatch?.()
  pieChart?.dispose()
  barChart?.dispose()
})

let stopChartWatch: (() => void) | undefined

function refreshChartAppearance() {
  for (const chart of [pieChart, barChart]) {
    if (chart && !chart.isDisposed()) chart.setOption(withAdminChartTheme(chart.getOption()))
  }
}
</script>

<style scoped>
.dashboard__cards {
  display: grid;
  grid-template-columns: repeat(6, 1fr);
  gap: 16px;
  margin-bottom: 20px;
}
.dashboard__todo {
  margin-bottom: 20px;
  padding: 18px 20px;
}
.dashboard__charts {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 16px;
  margin-bottom: 20px;
}
.chart-card {
  padding: 18px 20px;
}
.chart-card__title {
  font-family: var(--font-serif);
  font-size: var(--type-size-card);
  font-weight: var(--type-weight-semibold);
  color: var(--color-text-primary);
  margin-bottom: 12px;
  padding-left: 10px;
  border-left: 3px solid var(--color-accent);
}
.chart-card__body {
  height: 280px;
}
.chart-card__state {
  height: 280px;
  display: grid;
  place-items: center;
  color: var(--admin-text-tertiary);
  background: var(--admin-surface-muted);
  border-radius: 8px;
}
.dashboard__todo-grid {
  display: grid;
  grid-template-columns: repeat(5, 1fr);
  gap: 14px;
  margin-top: 4px;
}
.todo-item {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 16px;
  background: var(--color-bg-tertiary);
  border: 0;
  border-radius: var(--radius-md);
  text-decoration: none;
  transition: border-color var(--admin-transition), transform var(--admin-transition);
}
.todo-item:hover {
  border-color: var(--color-accent);
  transform: translateY(-2px);
}
.todo-item__label {
  font-size: var(--type-size-caption);
  color: var(--color-text-tertiary);
}
.todo-item__count {
  font-family: var(--font-sans);
  font-variant-numeric: tabular-nums;
  font-size: var(--type-size-page);
  font-weight: var(--type-weight-semibold);
  color: var(--color-text-primary);
  margin-top: 4px;
}
.todo-item__chevron { display: none; }

@media (max-width: 1199px) {
  .dashboard__cards {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }
  .dashboard__todo-grid {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }
}

@media (max-width: 767px) {
  .dashboard.is-compact :deep(.aui-page-header) { border: 0; padding-bottom: 0; margin-bottom: 22px; }
  .dashboard.is-compact :deep(.aui-page-header__title) { font-family: var(--font-sans); font-size: 26px; }
  .dashboard.is-compact :deep(.aui-page-header__title > svg) { display: none; }
  .dashboard__todo { padding: 0; margin-bottom: 26px; }
  .dashboard__todo h2, .dashboard__shortcuts h2 {
    border: 0;
    margin: 0 0 8px;
    padding: 0;
    font: 650 15px/1.4 var(--font-sans);
    color: var(--admin-text);
  }
  .dashboard__todo-grid {
    grid-template-columns: minmax(0, 1fr);
    gap: 0;
    margin: 0;
    border-block: 1px solid var(--admin-border);
  }
  .todo-item {
    min-height: 50px;
    padding: 8px 3px;
    gap: 12px;
    color: var(--admin-text-secondary);
    background: transparent;
    border-radius: 0;
  }
  .todo-item + .todo-item { border-top: 1px solid var(--admin-border); }
  .todo-item:hover { transform: none; border-color: var(--admin-border); }
  .todo-item__info { flex: 1; min-width: 0; }
  .todo-item__label { color: var(--admin-text); font-size: 15px; }
  .todo-item__chevron { display: inline-flex; color: var(--admin-text-secondary); flex: none; }
  .dashboard__shortcut-grid {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    column-gap: 16px;
  }
  .shortcut-item {
    display: flex;
    align-items: center;
    gap: 9px;
    min-height: 50px;
    padding: 8px 3px;
    border-block-start: 1px solid var(--admin-border);
    color: var(--admin-text);
    font-size: 14px;
    text-decoration: none;
  }
  .shortcut-item .el-icon { flex: none; color: var(--admin-text-secondary); }
  .shortcut-item:hover { color: var(--admin-primary); }
}
</style>
