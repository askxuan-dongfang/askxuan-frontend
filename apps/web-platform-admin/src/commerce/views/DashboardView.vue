<script setup lang="ts">
import { withAdminChartTheme, watchAdminCharts } from '../../../../../packages/admin-ui/chart-theme'
import MobileWorkLinks from '../../../../../packages/admin-ui/components/MobileWorkLinks.vue'
import { usePhoneViewport } from '../../../../../packages/admin-ui/phone-viewport'
// 商城工作台 - 今日订单 / 销售额 / 待发货 / 商品总数
import { computed, ref, watch, onMounted, onBeforeUnmount, nextTick } from 'vue'
import * as echarts from 'echarts'
import { useRouter } from 'vue-router'
import PageHeader from '@/components/PageHeader.vue'
import StatCard from '@/components/StatCard.vue'
import { orderApi } from '@/commerce/api/order'
import type { OrderReport } from '@/commerce/api/order'
import { productApi } from '@/commerce/api/product'
import { formatMoney, orderStatusLabel, orderStatusType } from '@/commerce/utils/format'
import type { ShopOrder } from '@/commerce/types'
import { useAuthStore } from '@/stores/auth'
import { canAccessRoute } from '@/router/access'

const router = useRouter()
const auth = useAuthStore()
const phone = usePhoneViewport()
const loading = ref(false)
const loadIssueCount = ref(0)
const failedModules = ref<string[]>([])
const reportLoaded = ref(false)
const ordersLoaded = ref(false)
const pendingShip = ref<number | string>('—')
const visible = ({ path }: { path: string }) => canAccessRoute(router.resolve(path), auth.roles, auth.access)
const shippingTasks = computed(() => [
  { path: '/commerce/orders?status=paid', label: '待发货订单', icon: 'Box', value: pendingShip.value },
  { path: '/commerce/diy-orders', label: 'DIY 审核与制作', icon: 'Brush' },
  { path: '/commerce/returns', label: '售后处理', icon: 'RefreshLeft' }
].filter(visible))
const shortcuts = computed(() => [
  { path: '/commerce/products', label: '商品管理', icon: 'Goods' },
  { path: '/commerce/materials', label: '材料库存', icon: 'Box' },
  { path: '/commerce/points-mall', label: '积分商城', icon: 'Present' },
  { path: '/commerce/reports', label: '商城经营报表', icon: 'TrendCharts' }
].filter(visible))

const stats = ref<Array<{
  label: string
  value: string | number
  change: string
  up: boolean
  icon: string
  color: 'primary' | 'warning' | 'success' | 'accent' | 'info'
}>>([
  { label: '今日订单', value: '—', change: '等待加载', up: true, icon: 'List', color: 'primary' as const },
  { label: '今日销售额', value: '—', change: '等待加载', up: true, icon: 'Money', color: 'success' as const },
  { label: '待发货', value: '—', change: '等待加载', up: false, icon: 'Box', color: 'warning' as const },
  { label: '商品总数', value: '—', change: '等待加载', up: true, icon: 'Goods', color: 'accent' as const }
])

const recentOrders = ref<ShopOrder[]>([])

const trendChartRef = ref<HTMLElement>()
let trendChart: echarts.ECharts | null = null

function buildTrendData(report: OrderReport | null) {
  const today = new Date()
  const map = new Map<string, { sales: number; orders: number }>()
  for (const t of report?.trend || []) {
    map.set(t.date, { sales: t.sales, orders: t.orders })
  }
  const dates: string[] = []
  const sales: number[] = []
  const orders: number[] = []
  for (let i = 6; i >= 0; i--) {
    const d = new Date(today)
    d.setDate(today.getDate() - i)
    const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
    dates.push(`${d.getMonth() + 1}/${d.getDate()}`)
    const point = map.get(key)
    sales.push(point?.sales || 0)
    orders.push(point?.orders || 0)
  }
  return { dates, sales, orders }
}

function initTrendChart() {
  if (!trendChartRef.value) return
  trendChart = echarts.init(trendChartRef.value)
  const { dates, sales, orders } = buildTrendData(null)
  trendChart.setOption(withAdminChartTheme({
    tooltip: { trigger: 'axis' },
    legend: { data: ['销售额', '订单数'], textStyle: { color: '#6A5A4A' } },
    grid: { left: 50, right: 50, top: 40, bottom: 30 },
    xAxis: {
      type: 'category',
      data: dates,
      axisLine: { lineStyle: { color: '#E8E0D8' } },
      axisLabel: { color: '#9A8A7A' }
    },
    yAxis: [
      {
        type: 'value',
        name: '销售额',
        axisLine: { show: false },
        axisTick: { show: false },
        splitLine: { lineStyle: { color: '#F0EBE5' } },
        axisLabel: { color: '#9A8A7A' }
      },
      {
        type: 'value',
        name: '订单数',
        axisLine: { show: false },
        axisTick: { show: false },
        splitLine: { show: false },
        axisLabel: { color: '#9A8A7A' }
      }
    ],
    series: [
      {
        name: '销售额',
        type: 'bar',
        data: sales,
        itemStyle: {
          color: new echarts.graphic.LinearGradient(0, 0, 0, 1, [
            { offset: 0, color: '#C45A3C' },
            { offset: 1, color: 'rgba(196, 90, 60, 0.3)' }
          ]),
          borderRadius: [4, 4, 0, 0]
        },
        barWidth: '40%'
      },
      {
        name: '订单数',
        type: 'line',
        yAxisIndex: 1,
        smooth: true,
        data: orders,
        itemStyle: { color: '#C8A96E' },
        lineStyle: { width: 3, color: '#C8A96E' },
        symbol: 'circle',
        symbolSize: 8
      }
    ]
  }))
}

function handleResize() {
  trendChart?.resize()
}

async function loadDashboard() {
  loading.value = true
  loadIssueCount.value = 0
  failedModules.value = []
  reportLoaded.value = false
  ordersLoaded.value = false
  pendingShip.value = '—'
  stats.value.forEach((item) => { item.value = '—'; item.change = '等待加载' })
  recentOrders.value = []
  try {
    const report = await orderApi.report()
    if (
      !Number.isFinite(report.todayOrders) ||
      !Number.isFinite(report.todaySales) ||
      !Number.isFinite(report.pendingShip) ||
      !Array.isArray(report.trend) ||
      !Array.isArray(report.topProducts)
    ) {
      throw new Error('经营报表返回的数据结构不完整')
    }
    reportLoaded.value = true
    stats.value[0].value = report.todayOrders
    stats.value[0].change = '今日'
    stats.value[1].value = formatMoney(report.todaySales)
    stats.value[1].change = '今日'
    stats.value[2].value = report.pendingShip
    pendingShip.value = report.pendingShip
    // 趋势图按真实数据重绘
    await nextTick()
    if (!trendChart) initTrendChart()
    const { dates, sales, orders } = buildTrendData(report)
    trendChart?.setOption(withAdminChartTheme({
      xAxis: { data: dates },
      series: [{ data: sales }, { data: orders }]
    }))
  } catch {
    failedModules.value.push('经营报表')
  }

  if (!phone.value) {
    try {
      const list = await orderApi.list({ page: 1, size: 5 })
      recentOrders.value = list.list || []
      ordersLoaded.value = true
    } catch {
      failedModules.value.push('最新订单')
    }

    try {
      const products = await productApi.list({ page: 1, size: 1 })
      stats.value[3].value = products.total
    } catch {
      failedModules.value.push('商品总数')
    }
  }
  loadIssueCount.value = failedModules.value.length
  loading.value = false
}

onMounted(async () => {
  stopChartWatch = watchAdminCharts(refreshChartAppearance, handleResize)
  await loadDashboard()
})

watch(phone, compact => {
  if (compact) {
    trendChart?.dispose()
    trendChart = null
  } else {
    void loadDashboard()
  }
})

onBeforeUnmount(() => {
  stopChartWatch?.()
  trendChart?.dispose()
})

let stopChartWatch: (() => void) | undefined

function refreshChartAppearance() {
  for (const chart of [trendChart]) {
    if (chart && !chart.isDisposed()) chart.setOption(withAdminChartTheme(chart.getOption()))
  }
}
</script>

<template>
  <div class="dashboard">
    <PageHeader :title="$t(phone ? '商城工作台' : '今日工作台')">
      <template #extra>
        <el-button :loading="loading" @click="loadDashboard">{{ $t("刷新数据") }}</el-button>
      </template>
    </PageHeader>

    <div v-if="loadIssueCount" class="ax-page-feedback" :class="{ 'is-error': loadIssueCount === 3 }" role="status">
      <div class="ax-page-feedback__copy">
        <div class="ax-page-feedback__title">{{ $t((loadIssueCount === 3 ? $t('商城工作台暂时无法加载') : $t('部分商城数据加载失败'))) }}</div>
        <div class="ax-page-feedback__description">{{ $t("失败模块：") }}{{ $t(failedModules.join('、')) }}{{ $t("。未取得的数据保持“—”，不会将接口失败显示为 0。") }}</div>
      </div>
      <el-button :loading="loading" @click="loadDashboard">{{ $t("重新加载") }}</el-button>
    </div>

    <MobileWorkLinks v-if="phone" title="待办事项" :items="shippingTasks" />
    <MobileWorkLinks v-if="phone" title="常用入口" :items="shortcuts" compact />

    <template v-if="!phone">
    <div class="ax-task-grid fulfillment-links">
      <router-link class="ax-task-card" to="/commerce/orders?status=paid">
        <span class="ax-task-card__icon"><el-icon><Box /></el-icon></span>
        <span class="ax-task-card__copy"><span class="ax-task-card__label">{{ $t("待发货订单") }}</span><span class="ax-task-card__meta">{{ $t("进入订单履约列表") }}</span></span>
        <strong class="ax-task-card__value">{{ $t(pendingShip) }}</strong>
      </router-link>
      <router-link class="ax-task-card" to="/commerce/diy-orders">
        <span class="ax-task-card__icon"><el-icon><Brush /></el-icon></span>
        <span class="ax-task-card__copy"><span class="ax-task-card__label">{{ $t("DIY 审核与制作") }}</span><span class="ax-task-card__meta">{{ $t("查看当前制作节点") }}</span></span>
      </router-link>
      <router-link class="ax-task-card" to="/commerce/returns">
        <span class="ax-task-card__icon"><el-icon><RefreshLeft /></el-icon></span>
        <span class="ax-task-card__copy"><span class="ax-task-card__label">{{ $t("售后处理") }}</span><span class="ax-task-card__meta">{{ $t("退货、退款与异常单") }}</span></span>
      </router-link>
      <router-link class="ax-task-card" to="/commerce/materials">
        <span class="ax-task-card__icon"><el-icon><Warning /></el-icon></span>
        <span class="ax-task-card__copy"><span class="ax-task-card__label">{{ $t("材料库存") }}</span><span class="ax-task-card__meta">{{ $t("检查上下架与库存状态") }}</span></span>
      </router-link>
      <router-link class="ax-task-card" to="/commerce/points-mall">
        <span class="ax-task-card__icon"><el-icon><Present /></el-icon></span>
        <span class="ax-task-card__copy"><span class="ax-task-card__label">{{ $t("积分商城") }}</span><span class="ax-task-card__meta">{{ $t("独立商品、兑换与发货") }}</span></span>
      </router-link>
    </div>

    <!-- 指标卡片 -->
    <div class="stat-grid">
      <StatCard
        v-for="item in stats"
        :key="item.label"
        :label="$t(item.label)"
        :value="item.value"
        :change="item.change"
        :up="item.up"
        :color="item.color"
        :icon="item.icon"
      />
    </div>

    <!-- 销售趋势 -->
    <div class="df-card chart-card">
      <div class="chart-header">
        <h3>{{ $t("近 7 日销售趋势") }}</h3>
        <el-tag size="small" type="info" effect="plain">{{ $t("本周") }}</el-tag>
      </div>
      <div v-if="reportLoaded" ref="trendChartRef" class="chart-box"></div>
      <div v-else class="chart-state">{{ $t("趋势数据未加载") }}</div>
    </div>

    <!-- 近期订单 -->
    <div class="df-card chart-card">
      <div class="chart-header">
        <h3>{{ $t("最新订单") }}</h3>
        <el-button text type="primary" @click="router.push('/commerce/orders')">{{ $t(" 查看全部 ") }}<el-icon><ArrowRight /></el-icon>
        </el-button>
      </div>
      <el-table :data="recentOrders" style="width: 100%" :empty-text="ordersLoaded ? '暂无订单数据' : '订单列表加载失败'">
        <el-table-column :label='$t("订单号")' prop="orderNo" width="200" />
        <el-table-column :label='$t("用户")' prop="userId" width="160" />
        <el-table-column :label='$t("支付金额")' width="140">
          <template #default="{ row }">
            <span class="font-semibold">{{ $t(formatMoney(row.payAmount)) }}</span>
          </template>
        </el-table-column>
        <el-table-column :label='$t("状态")' width="120">
          <template #default="{ row }">
            <el-tag :type="orderStatusType(row.status)" effect="light" round size="small">
              {{ $t(orderStatusLabel(row.status)) }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column :label='$t("下单时间")' prop="createTime" min-width="180" />
        <el-table-column :label='$t("操作")' width="100" fixed="right">
          <template #default="{ row }">
            <el-button text type="primary" size="small" @click="router.push(`/commerce/orders/${row.id}`)">{{ $t("详情") }}</el-button>
          </template>
        </el-table-column>
      </el-table>
    </div>
    </template>
  </div>
</template>

<style scoped>
.fulfillment-links {
  grid-template-columns: repeat(5, minmax(0, 1fr));
  gap: 0;
  border: 1px solid var(--admin-border);
  border-radius: var(--radius);
  background: var(--admin-surface);
  box-shadow: var(--admin-shadow-sm);
  overflow: hidden;
}
.fulfillment-links .ax-task-card {
  padding: 14px 16px;
  gap: 10px;
  border: 0;
  border-radius: 0;
  background: transparent;
  box-shadow: none;
}
.fulfillment-links .ax-task-card + .ax-task-card { border-inline-start: 1px solid var(--admin-border); }
.fulfillment-links .ax-task-card:hover { background: var(--admin-surface-hover); transform: none; }
.fulfillment-links .ax-task-card:focus-visible { outline: 2px solid var(--admin-primary); outline-offset: -2px; }
.fulfillment-links .ax-task-card__icon { width: 24px; height: 24px; flex-basis: 24px; background: transparent; }
@media (max-width: 1359px) {
  .fulfillment-links { grid-template-columns: repeat(3, minmax(0, 1fr)); }
  .fulfillment-links .ax-task-card:nth-child(3n + 1) { border-inline-start: 0; }
  .fulfillment-links .ax-task-card:nth-child(n + 4) { border-top: 1px solid var(--admin-border); }
}
.stat-grid {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 20px;
  margin-bottom: 24px;
}
.dashboard .chart-card {
  padding: 0;
  overflow: hidden;
  margin-bottom: 24px;
}
.chart-header {
  padding: 13px 18px;
  background: color-mix(in srgb, var(--admin-surface-muted) 36%, var(--admin-surface));
  border-bottom: 1px solid var(--border);
  display: flex;
  align-items: center;
  justify-content: space-between;
}
.chart-header h3 {
  font-size: var(--type-size-control);
  font-weight: var(--type-weight-semibold);
  color: var(--text-dark);
  margin: 0;
}
.chart-box {
  height: 340px;
  padding: 12px;
}
.chart-state {
  height: 240px;
  display: grid;
  place-items: center;
  color: var(--text-light);
}

@media (max-width: 1200px) {
  .stat-grid {
    grid-template-columns: repeat(2, 1fr);
  }
}

</style>
