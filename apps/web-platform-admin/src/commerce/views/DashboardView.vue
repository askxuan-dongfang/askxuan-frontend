<script setup lang="ts">
import { withAdminChartTheme, watchAdminCharts } from '../../../../../packages/admin-ui/chart-theme'
import '@/styles/operations-overview.css'
import MobileWorkLinks from '../../../../../packages/admin-ui/components/MobileWorkLinks.vue'
import { usePhoneViewport } from '../../../../../packages/admin-ui/phone-viewport'
// 商城工作台 - 今日订单 / 销售额 / 待发货 / 商品总数
import { computed, ref, watch, onMounted, onBeforeUnmount, nextTick } from 'vue'
import * as echarts from 'echarts'
import { useRouter } from 'vue-router'
import PageHeader from '@/components/PageHeader.vue'
import StatCard from '@/components/StatCard.vue'
import client from '@/api/client'
import { diyOrderApi } from '@/commerce/api/diyOrder'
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
const stockLink = { path: '/commerce/materials', label: '材料库存', icon: 'Box' }
const pointsLink = { path: '/commerce/points-mall', label: '积分商城', icon: 'Present' }
const platform = computed(() => auth.roles.includes('platform_super'))
const pendingReview = ref<number | string>('—')
const pointsPending = ref<number | string>('—')
const allSales = ref('—')
const diyTotal = ref<number | string>('—')
const shippingTasks = computed(() => [
  { path: '/commerce/orders?status=paid', label: platform.value ? '商城待发货' : '待发货订单', icon: 'Box', value: pendingShip.value },
  ...(platform.value ? [
    { path: '/commerce/diy-orders?status=pending_review', label: '手串待审核', icon: 'Brush', value: pendingReview.value },
    { path: '/commerce/points-orders?status=pending', label: '积分兑换待发货', icon: 'Present', value: pointsPending.value },
  ] : [{ path: '/commerce/diy-orders', label: 'DIY 审核与制作', icon: 'Brush' }]),
  { path: '/commerce/returns', label: platform.value ? '退货售后' : '售后处理', icon: 'RefreshLeft' },
  ...(phone.value || platform.value ? [] : [stockLink, pointsLink])
].filter(visible))
const shortcuts = computed(() => [
  { path: '/commerce/products', label: '商品管理', icon: 'Goods' },
  ...(platform.value ? [
    { ...stockLink, label: '手串材料' },
    { ...pointsLink, label: '积分商品' },
    { path: '/commerce/diy-orders', label: '手串订单', icon: 'Brush' },
    { path: '/commerce/orders', label: '商城订单', icon: 'Van' },
  ] : [stockLink, pointsLink]),
  { path: '/commerce/reports', label: '商城经营报表', icon: 'TrendCharts' }
].filter(visible))

const dailyOrders = ref<number | string>('—')
const dailySales = ref('—')
const productCount = ref<number | string>('—')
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
        barWidth: '40%'
      },
      {
        name: '订单数',
        type: 'line',
        yAxisIndex: 1,
        data: orders,
        lineStyle: { width: 2 },
        symbol: 'circle',
        symbolSize: 5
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
  dailyOrders.value = '—'
  dailySales.value = '—'
  productCount.value = '—'
  recentOrders.value = []
  allSales.value = '—'
  pendingReview.value = pointsPending.value = diyTotal.value = '—'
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
    dailyOrders.value = report.todayOrders
    dailySales.value = formatMoney(report.todaySales)
    pendingShip.value = report.pendingShip
    if (Number.isFinite(report.totalSales)) allSales.value = formatMoney(report.totalSales)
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
      productCount.value = products.total
    } catch {
      failedModules.value.push('商品总数')
    }
  }
  if (platform.value) {
    const [pending, all, points] = await Promise.allSettled([
      diyOrderApi.list({ page: 1, size: 1, status: 'pending_review' }),
      diyOrderApi.list({ page: 1, size: 1 }),
      client.get<{ pendingCount: number }>('/admin/points/report'),
    ])
    if (pending.status === 'fulfilled') pendingReview.value = pending.value.total ?? '—'
    else failedModules.value.push('手串待审核')
    if (all.status === 'fulfilled') diyTotal.value = all.value.total ?? '—'
    else failedModules.value.push('手串订单')
    if (points.status === 'fulfilled') pointsPending.value = points.value.pendingCount ?? '—'
    else failedModules.value.push('积分兑换待发货')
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
  <div class="dashboard operations-overview">
    <PageHeader :title="$t(platform ? '商城概览' : phone ? '商城工作台' : '今日工作台')">
      <template #extra>
        <el-button :loading="loading" @click="loadDashboard">{{ $t("刷新数据") }}</el-button>
      </template>
    </PageHeader>

    <div v-if="loadIssueCount" class="ax-page-feedback" :class="{ 'is-error': loadIssueCount === 3 }" role="status">
      <div class="ax-page-feedback__copy">
        <div class="ax-page-feedback__title">{{ $t((loadIssueCount === 3 ? $t('商城工作台暂时无法加载') : $t('部分商城数据加载失败'))) }}</div>
        <div class="ax-page-feedback__description">{{ $t("失败模块：") }}{{ failedModules.map(name => $t(name)).join('、') }}</div>
      </div>
      <el-button :loading="loading" @click="loadDashboard">{{ $t("重新加载") }}</el-button>
    </div>

    <div class="operations-overview__lead">
      <MobileWorkLinks title="待办事项" :items="shippingTasks" />
      <section class="operations-overview__figures" aria-labelledby="shop-figures">
        <h2 id="shop-figures" class="operations-overview__heading">{{ $t('经营概览') }}</h2>
        <div class="operations-overview__totals">
          <StatCard :label="$t('今日销售额')" :value="dailySales" />
          <StatCard :label="$t('今日订单')" :value="dailyOrders" />
        </div>
        <div v-if="platform" class="operations-overview__totals">
          <StatCard :label="$t('现金商城累计销售额')" :value="allSales" />
          <StatCard :label="$t('手串订单')" :value="diyTotal" />
        </div>
        <div v-if="!phone" class="operations-overview__counts">
          <StatCard :label="$t('商品总数')" :value="productCount" />
        </div>
      </section>
    </div>
    <MobileWorkLinks v-if="platform || phone" class="operations-overview__mobile-links" title="常用入口" :items="shortcuts" compact />

    <template v-if="!phone">
      <section class="chart-card">
        <div class="chart-header">
          <h2>{{ $t("最新订单") }}</h2>
          <el-button text type="primary" @click="router.push('/commerce/orders')">{{ $t(" 查看全部 ") }}<el-icon aria-hidden="true"><ArrowRight /></el-icon>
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
              <el-tag :type="orderStatusType(row.status)" effect="plain" size="small">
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
      </section>

      <section class="chart-card">
        <div class="chart-header">
          <h2>{{ $t("近 7 日销售趋势") }}</h2>
        </div>
        <div v-show="reportLoaded" ref="trendChartRef" class="chart-box"></div>
        <div v-if="!reportLoaded" class="chart-state">{{ $t("趋势数据未加载") }}</div>
      </section>
    </template>
  </div>
</template>

<style scoped>
.chart-card {
  min-width: 0;
  margin-bottom: 28px;
  border-top: 1px solid var(--admin-border-strong);
}
.chart-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  min-height: 54px;
  gap: 12px;
}
.chart-header h2 {
  margin: 0;
  color: var(--admin-text);
  font: var(--type-weight-semibold) var(--type-size-card)/1.5 var(--font-serif);
}
.chart-box { height: 310px; }
.chart-state { min-height: 180px; display: grid; place-items: center; color: var(--admin-text-secondary); }
</style>
