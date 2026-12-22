<template>
  <div class="dfx-page dashboard operations-overview" :aria-busy="loading">
    <PageHeader :title='$t("平台总览")'>
      <template v-if="!compact" #actions>
        <el-button :loading="loading" @click="loadDashboard">{{ $t("刷新数据") }}</el-button>
      </template>
    </PageHeader>

    <div v-if="!compact && loadIssueCount" class="ax-page-feedback" :class="{ 'is-error': loadIssueCount === 5 }" role="status">
      <div class="ax-page-feedback__copy">
        <div class="ax-page-feedback__title">{{ $t((loadIssueCount === 5 ? $t('平台数据暂时无法加载') : $t('部分指标加载失败'))) }}</div>
        <div class="ax-page-feedback__description">{{ $t("失败模块：") }}{{ failedModules.map(name => $t(name)).join('、') }}</div>
      </div>
      <el-button :loading="loading" @click="loadDashboard">{{ $t("重新加载") }}</el-button>
    </div>

    <div class="operations-overview__lead">
      <MobileWorkLinks title="运营待办" :items="visibleTodos" />
      <section v-if="!compact" class="operations-overview__figures" aria-labelledby="platform-figures">
        <h2 id="platform-figures" class="operations-overview__heading">{{ $t('经营概览') }}</h2>
        <div class="operations-overview__totals">
          <StatCard :label="$t('平台总收入（元）')" :value="stats.totalIncome" prefix="¥" />
          <StatCard :label="`${$t('结算单')} · ${$t('平台抽成（元）')}`" :value="stats.commissionIncome" prefix="¥" />
        </div>
        <div class="operations-overview__counts">
          <StatCard :label="$t('寺院资料')" :value="stats.templeCount" :suffix="$t(' 家')" />
          <StatCard :label="$t('法师资料')" :value="stats.masterCount" :suffix="$t(' 位')" />
          <StatCard :label="$t('注册用户')" :value="stats.userCount" :suffix="$t(' 人')" />
          <StatCard :label="$t('待审核数')" :value="stats.pendingCount" :suffix="$t(' 项')" />
        </div>
      </section>
    </div>
    <MobileWorkLinks v-if="compact || !auth.roles.includes('platform_super')" class="operations-overview__mobile-links" title="常用入口" :items="visibleShortcuts" compact />

    <template v-if="!compact">
      <div class="dashboard__charts">
        <section class="chart-card">
          <h2 class="chart-card__title">{{ $t("结算明细") }}</h2>
          <div v-if="loading && !overview" class="chart-card__state">{{ $t("加载中") }}</div>
          <div v-else-if="overview && !hasIncome" class="chart-card__state">{{ $t("暂无数据") }}</div>
          <div v-else-if="overview" ref="pieRef" class="chart-card__body"></div>
          <div v-else class="chart-card__state">{{ $t("收入数据未加载") }}</div>
        </section>
        <section class="chart-card">
          <h2 class="chart-card__title">{{ $t("审核队列状态") }}</h2>
          <div v-if="loading && !audit" class="chart-card__state">{{ $t("加载中") }}</div>
          <div v-else-if="audit && !hasReviews" class="chart-card__state">{{ $t("暂无数据") }}</div>
          <div v-else-if="audit" ref="barRef" class="chart-card__body"></div>
          <div v-else class="chart-card__state">{{ $t("审核数据未加载") }}</div>
        </section>
      </div>
    </template>
  </div>
</template>

<script setup lang="ts">
import '@/styles/operations-overview.css'
import MobileWorkLinks from '../../../../packages/admin-ui/components/MobileWorkLinks.vue'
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

const todos = ref<Array<{ path: string; label: string; value?: number | string; icon: string; group: string }>>([
  { path: '/temple/review', label: '寺院入驻审核', group: '审核', icon: 'OfficeBuilding' },
  { path: '/master/review', label: '法师资质审核', group: '审核', icon: 'Avatar' },
  { path: '/audit/comment', label: '广场评论审核', group: '内容', icon: 'ChatDotRound' },
  { path: '/audit/report', label: '举报待处理', group: '内容', icon: 'Warning' },
  { path: '/finance/reconcile', label: '提现待审核', value: '—', group: '结算', icon: 'Wallet' }
])
const shortcuts = [
  { path: '/ai', label: 'AI 开发中心', icon: 'Connection' },
  { path: '/temple/list', label: '寺院管理', icon: 'OfficeBuilding' },
  { path: '/master/list', label: '法师管理', icon: 'Avatar' },
  { path: '/user/list', label: '用户管理', icon: 'User' }
]
const visibleTodos = computed(() => todos.value.filter(({ path }) => canAccessRoute(router.resolve(path), auth.roles, auth.access)))
const visibleShortcuts = computed(() => shortcuts.filter(({ path }) => canAccessRoute(router.resolve(path), auth.roles, auth.access)))

const hasIncome = computed(() => {
  const data = overview.value
  return data && [data.templeIncome, data.masterIncome, data.shopIncome, data.commissionIncome].some(value => Number(value) > 0)
})

const hasReviews = computed(() => {
  const data = audit.value
  return data && [data.pendingCount, data.approvedCount, data.rejectedCount].some(value => Number(value) > 0)
})

function renderPie() {
  if (!pieRef.value) return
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
  pieChart?.dispose()
  barChart?.dispose()
  pieChart = barChart = null
  overview.value = null
  audit.value = null
  Object.keys(stats).forEach((key) => { stats[key] = '—' })
  todos.value[4].value = '—'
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
    todos.value[4].value = finRes.value.pendingWithdraw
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
.dashboard__charts {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: clamp(18px, 3vw, 42px);
}
.chart-card { min-width: 0; border-top: 1px solid var(--admin-border-strong); }
.chart-card__title {
  margin: 0;
  padding-block: 16px 8px;
  color: var(--admin-text);
  font: var(--type-weight-semibold) var(--type-size-card)/1.5 var(--font-serif);
}
.chart-card__body { height: 266px; }
.chart-card__state {
  min-height: 104px;
  display: grid;
  place-items: center;
  color: var(--admin-text-secondary);
}
@media (max-width: 959px) {
  .dashboard__charts { grid-template-columns: 1fr; }
}
</style>
