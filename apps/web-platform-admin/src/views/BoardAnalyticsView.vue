<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import * as echarts from 'echarts'
import PageHeader from '@/components/PageHeader.vue'
import { boardTitles, getBoardReport, type BoardClient, type BoardName, type BoardRate, type BoardReport, type BoardSummary } from '@/api/boardAnalytics'
import { isAdminSessionExpired } from '@/api/client'
import { withAdminChartTheme, watchAdminCharts } from '../../../../packages/admin-ui/chart-theme'
import { t } from '../../../../packages/localization/language'

const days = ref(7)
const client = ref<BoardClient>('')
const selected = ref<BoardName>('wish')
const report = ref<BoardReport | null>(null)
const current = computed(() => report.value?.boards.find(board => board.board === selected.value))
const loading = ref(false)
const failed = ref(false)
let request = 0

const placements = { home: '首页入口', banner: '首页横幅', navigation: '主导航' }
const keys = { wish: '提交咨询或预约', diy: '保存手串设计', shop: '加购或去结算', ai: '收到 AI 回复', points: '参与活动或兑换' }
const steps = { visit: '进入板块', request: keys.wish, paid: '成功付款', fulfilled: '预约履约完成',
  design: '打开设计工作台', save: keys.diy, product: '查看商品详情', cart: keys.shop, ask: keys.ai, participate: keys.points }
const businessSteps = {
  wish: ['request', 'fulfilled', 'paid'],
  diy: ['paid'],
  shop: ['paid'],
  ai: ['ask', 'paid'],
  points: ['participate'],
} as const
const businessCards = computed(() => {
  const business = report.value?.business
  if (!business) return []
  const totals = new Map(business.rows.map(row => [row.board + '/' + row.action, row]))
  return (Object.keys(boardTitles) as BoardName[]).map(board => ({
    board,
    rows: businessSteps[board].map(action => {
      const stat = totals.get(board + '/' + action)
      return { label: action === 'paid' ? '有效付款' : steps[action], users: stat?.users ?? 0, records: stat?.records ?? 0 }
    }),
  }))
})
const periodUse = (row: BoardSummary) => (row.usage?.users ?? 0) + (row.usage?.visitors ?? 0)

function rate(value: BoardRate | null) {
  return value?.total ? `${(100 * value.matched / value.total).toFixed(1)}%（${value.matched}／${value.total}）` : '—'
}

function duration(ms: number | null | undefined) {
  if (ms == null) return '—'
  const seconds = Math.round(ms / 1000)
  return seconds >= 60 ? `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}` : seconds + ' ' + t('秒')
}

function dailyMean(board: BoardSummary, field: 'users' | 'visitors') {
  const since = report.value?.coverageStart
  const covered = since ? board.trend.filter(day => day.date >= since) : []
  return covered.length ? (covered.reduce((total, day) => total + day[field], 0) / covered.length).toFixed(1) : '—'
}

async function load() {
  const id = ++request
  loading.value = true
  failed.value = false
  report.value = null
  try {
    const result = await getBoardReport(days.value, client.value)
    if (request === id) report.value = result
  } catch (error) {
    if (request === id && !isAdminSessionExpired(error)) failed.value = true
  } finally {
    if (request === id) loading.value = false
  }
}

const chartRef = ref<HTMLElement>()
let chart: echarts.ECharts | undefined
let stopTheme: (() => void) | undefined
function draw() {
  if (!chart || !report.value) return
  const { trend, coverageStart } = report.value
  chart.setOption(withAdminChartTheme({
    aria: { enabled: true, label: { description: t('全站日活趋势') + ' · ' + t('账号') + ' / ' + t('游客') } },
    tooltip: { trigger: 'axis' },
    legend: { data: ['账号', '游客'] },
    grid: { left: 16, right: 18, top: 36, bottom: 12, containLabel: true },
    xAxis: { type: 'category', data: trend.map(day => day.date.slice(5)) },
    yAxis: { type: 'value', minInterval: 1 },
    series: [
      { name: '账号', type: 'line', data: trend.map(day => coverageStart && day.date >= coverageStart ? day.users : null) },
      { name: '游客', type: 'line', data: trend.map(day => coverageStart && day.date >= coverageStart ? day.visitors : null) },
    ],
  }), true)
}

watch([days, client], load, { immediate: true })
watch(chartRef, element => {
  stopTheme?.()
  chart?.dispose()
  chart = undefined
  if (!element) return
  chart = echarts.init(element)
  stopTheme = watchAdminCharts(draw, () => chart?.resize())
  draw()
}, { flush: 'post' })
onBeforeUnmount(() => {
  request++
  stopTheme?.()
  chart?.dispose()
})
</script>

<template>
  <div class="dfx-page board-analytics" v-loading="loading">
    <PageHeader :title="$t('板块分析')">
      <template #actions>
        <el-radio-group v-model="days" :aria-label="$t('统计周期')">
          <el-radio-button :value="7">{{ $t('近 7 天') }}</el-radio-button>
          <el-radio-button :value="30">{{ $t('近 30 天') }}</el-radio-button>
        </el-radio-group>
        <el-select v-model="client" :placeholder="$t('全部终端')" :aria-label="$t('信众端')" class="board-client">
          <el-option :label="$t('全部终端')" value="" />
          <el-option label="H5" value="h5" />
          <el-option label="iOS" value="ios" />
        </el-select>
      </template>
    </PageHeader>

    <div v-if="failed" class="ax-page-feedback is-error" role="alert">
      <div class="ax-page-feedback__title">{{ $t('板块数据加载失败') }}</div>
      <el-button @click="load">{{ $t('重新加载') }}</el-button>
    </div>

    <section v-if="report" class="dfx-card board-section" aria-labelledby="board-trend-title">
      <h2 id="board-trend-title">{{ $t('全站日活趋势') }}</h2>
      <p class="board-note" v-if="report?.coverageStart">{{ $t('北京时间') }} · {{ $t('观测起始日') }} {{ report.coverageStart }}</p>
      <p class="board-note" v-else>{{ $t('等待信众端产生访问记录') }}</p>
      <dl v-if="report.usage && report.coverageStart" class="board-metrics">
        <div><dt>{{ $t('本期活跃账号') }}</dt><dd>{{ report.usage.users }}</dd></div>
        <div><dt>{{ $t('本期游客') }}</dt><dd>{{ report.usage.visitors }}</dd></div>
        <div><dt>{{ $t('多日使用（至少 2 天）') }}</dt><dd>{{ report.usage.multiDay }} {{ $t('人') }}</dd></div>
      </dl>
      <div ref="chartRef" class="board-chart" />
    </section>

    <template v-if="report">
      <section class="dfx-card board-section" :aria-label="$t('五个板块对比')">
        <el-table :data="report.boards" row-key="board" :default-sort="report.usage ? { prop: 'usage', order: 'descending' } : undefined">
          <el-table-column :label="$t('板块')" min-width="158">
            <template #default="{ row }">
              <el-button link type="primary" :aria-pressed="selected === row.board" @click="selected = row.board">
                {{ $t(boardTitles[row.board as BoardName]) }}
              </el-button>
            </template>
          </el-table-column>
          <el-table-column v-if="report.usage" prop="usage" :label="$t('本期使用人数')" min-width="118" align="right" sortable :sort-by="periodUse">
            <template #default="{ row }">{{ report.coverageStart ? periodUse(row) : '—' }}</template>
          </el-table-column>
          <el-table-column :label="$t('日均活跃（账号／游客）')" min-width="150" align="right">
            <template #default="{ row }">{{ dailyMean(row, 'users') }} / {{ dailyMean(row, 'visitors') }}</template>
          </el-table-column>
          <el-table-column :label="$t('入口点击率')" min-width="135" align="right">
            <template #default="{ row }">{{ rate(row.entry) }}</template>
          </el-table-column>
          <el-table-column :label="$t('典型停留')" min-width="98" align="right">
            <template #default="{ row }">{{ duration(row.dwellMs) }}</template>
          </el-table-column>
          <el-table-column :label="$t('关键动作人数')" prop="keyUsers" min-width="120" align="right" sortable />
          <el-table-column :label="$t('7 天复访率')" min-width="132" align="right">
            <template #default="{ row }">{{ rate(row.revisit) }}</template>
          </el-table-column>
          <el-table-column :label="$t('30 天复购率（全端）')" min-width="158" align="right">
            <template #default="{ row }">{{ rate(row.repurchase) }}</template>
          </el-table-column>
        </el-table>
        <p class="board-note">{{ $t('典型停留取单次页面前台停留的中位数') }}</p>
        <p class="board-note">{{ $t('复访首访日期') }} {{ report.revisitFrom }} ~ {{ report.revisitTo }} · {{ $t('复购首购日期') }} {{ report.purchaseFrom }} ~ {{ report.purchaseTo }}</p>
      </section>

      <section v-if="current" class="dfx-card board-section" aria-labelledby="board-detail-title">
        <h2 id="board-detail-title">{{ $t(boardTitles[current.board]) }}</h2>
        <p class="board-note">{{ $t(keys[current.board]) }} {{ current.keyUsers }} {{ $t('人') }}</p>
        <dl v-if="current.usage && report.coverageStart" class="board-metrics">
          <div><dt>{{ $t('使用账号／游客') }}</dt><dd>{{ current.usage.users }} / {{ current.usage.visitors }}</dd></div>
          <div><dt>{{ $t('访问次数') }}</dt><dd>{{ current.visits }}</dd></div>
          <div><dt>{{ $t('多日使用（至少 2 天）') }}</dt><dd>{{ current.usage.multiDay }} {{ $t('人') }}</dd></div>
          <div><dt>{{ $t('停留样本') }}</dt><dd>{{ current.dwellSamples }} {{ $t('次') }}</dd></div>
        </dl>
        <div class="board-detail">
          <div>
            <h3>{{ $t('访问转化') }}</h3>
            <ol class="board-funnel">
              <li v-for="(step, index) in current.funnel" :key="step.action">
                <span>{{ $t(steps[step.action]) }}</span>
                <strong>{{ step.users }} {{ $t('人') }}</strong>
                <small v-if="index">{{ rate({ matched: step.users, total: current.funnel[index - 1].users }) }}</small>
              </li>
            </ol>
            <p class="board-note">{{ $t('同一周期内按步骤先后统计去重人数') }}</p>
            <p v-if="client" class="board-note">{{ $t('业务动作按该端访问后发生的同账号动作统计') }}</p>
          </div>
          <div>
            <h3>{{ $t('入口点击率') }}</h3>
            <dl class="board-rates">
              <div v-for="entry in current.placements" :key="entry.placement">
                <dt>{{ $t(placements[entry.placement]) }}</dt><dd>{{ rate(entry) }}</dd>
              </div>
              <div v-if="current.askAgain"><dt>{{ $t('7 天复问率（全端）') }}</dt><dd>{{ rate(current.askAgain) }}</dd></div>
              <div v-if="current.board === 'ai'"><dt>{{ $t('AI 处理耗时中位数') }}</dt><dd>{{ duration(current.aiLatencyMs) }}</dd></div>
              <div v-if="current.campaignRepeat"><dt>{{ $t('跨期参与率') }}</dt><dd>{{ rate(current.campaignRepeat) }}</dd></div>
            </dl>
          </div>
        </div>
      </section>

      <section v-if="report.business" class="dfx-card board-section" aria-labelledby="board-business-title">
        <h2 id="board-business-title">{{ $t('近 90 天业务记录（全端）') }}</h2>
        <p class="board-note">{{ report.business.from }} ~ {{ report.business.to }}</p>
        <div class="board-business">
          <article v-for="card in businessCards" :key="card.board">
            <h3>{{ $t(boardTitles[card.board]) }}</h3>
            <dl class="board-rates">
              <div v-for="row in card.rows" :key="row.label">
                <dt>{{ $t(row.label) }}</dt>
                <dd>{{ row.users }} {{ $t('人') }} · {{ row.records }} {{ $t('条') }}</dd>
              </div>
            </dl>
          </article>
        </div>
      </section>
    </template>
  </div>
</template>

<style scoped>
.board-client { width: 125px; }
.board-section { margin-block: 16px; padding: 18px; }
.board-section h2 { margin: 0; font-size: var(--type-size-section); }
.board-section h3 { font-size: var(--type-size-reading); }
.board-note { margin: 8px 0 0; color: var(--admin-text-secondary); font-size: var(--type-size-supporting); }
.board-chart { width: 100%; height: 248px; margin-top: 14px; }
.board-metrics { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(132px, 100%), 1fr)); gap: 14px; margin: 16px 0; }
.board-metrics dt { color: var(--admin-text-secondary); font-size: var(--type-size-supporting); }
.board-metrics dd { margin: 4px 0 0; font-size: var(--type-size-section); font-variant-numeric: tabular-nums; }
.board-detail { display: grid; grid-template-columns: 1fr 1fr; gap: 28px; }
.board-business { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(220px, 100%), 1fr)); gap: 20px; margin-top: 16px; }
.board-funnel, .board-rates { margin: 0; padding: 0; list-style: none; }
.board-funnel li, .board-rates div { display: flex; flex-wrap: wrap; justify-content: space-between; gap: 8px 16px; padding: 9px 0; border-bottom: 1px solid var(--admin-border); }
.board-funnel strong { margin-inline-start: auto; }
.board-rates dd { margin: 0; font-variant-numeric: tabular-nums; }
@media (max-width: 720px) {
  .board-section { padding: 12px; }
  .board-detail { grid-template-columns: 1fr; gap: 8px; }
}
</style>
