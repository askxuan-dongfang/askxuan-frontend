<script setup lang="ts">
import { computed, ref, onMounted } from 'vue'
import { request, useWork, type Home, type Row, scopeLabel, cash } from './api'
const props = defineProps<{ home: Home }>()
const emit = defineEmits<{ open: [page: string, site?: number] }>()
const { busy, error, run } = useWork()
const summary = ref<Row>(),
  period = ref(30)
const totals = computed(() =>
  props.home.rooms.reduce(
    (a, r) => ({
      pending: a.pending + (r.pending || 0),
      reported: a.reported + (r.reports || 0),
      waiting: a.waiting + (r.applications || 0),
      feedback: a.feedback + (r.feedback || 0),
    }),
    { pending: 0, reported: 0, waiting: 0, feedback: 0 },
  ),
)
const online = computed(() => props.home.online.reduce((n, r) => n + r.count, 0))
const money = ref<Row[]>([])
const results = computed(() =>
  props.home.rooms.map((room) => {
    const batch: Row[] =
      summary.value?.counts.filter(
        (r: Row) => r.site === room.site && Date.now() - Date.parse(r.day) < period.value * 86400000,
      ) || []
    const count = (kind: string) => batch.filter((r) => r.kind === kind).reduce((n, r) => n + r.n, 0)
    const rows = money.value.filter((o) => o.site === room.site)
    const total = (mode: string) =>
      rows.filter((x) => x.mode === mode).reduce((n, x) => n + x.revenue - x.returned, 0)
    return {
      site: room.site,
      title: room.title,
      visits: count('visits'),
      stay: count('departures') ? Math.round(count('staySeconds') / count('departures')) + ' 秒' : '—',
      wishes: count('心愿'),
      returned: count('fulfilled'),
      replies: count('replies'),
      errors: count('errors'),
      cash: total('stripe_live'),
      mock: total('mock'),
      sales: rows.reduce((s, x) => s + x.paid, 0),
      orders: rows.reduce((s, x) => s + x.quantity, 0),
    }
  }),
)
const salesError = ref(false)
function load() {
  if (props.home.job !== 'owner') return
  run(async () => {
    summary.value = await request('opsMetrics')
    salesError.value = false
    try {
      money.value = (await request('opsLedger', { days: period.value })).totals
    } catch {
      money.value = []
      salesError.value = true
    }
  })
}
onMounted(load)
</script>
<template>
  <section aria-label="十方运营概览">
    <div class="sf-lead">
      <div>
        <small>当前同游</small><strong>{{ online }}</strong
        ><span>人 · {{ home.online.length }} 个房间</span>
      </div>
      <button
        v-if="home.job !== 'events'"
        @click="emit('open', '待审心愿', home.rooms.find((r) => r.pending)?.site)"
      >
        待审心愿 <b>{{ totals.pending }}</b>
      </button>
      <button
        v-if="home.job !== 'events'"
        @click="emit('open', '举报处理', home.rooms.find((r) => r.reports)?.site)"
      >
        待处理举报 <b>{{ totals.reported }}</b>
      </button>
      <button
        v-if="home.job !== 'review'"
        @click="emit('open', '报名名册', home.rooms.find((r) => r.applications)?.site)"
      >
        待确认报名 <b>{{ totals.waiting }}</b>
      </button>
      <button
        v-if="home.job !== 'events'"
        @click="emit('open', '意见反馈', home.rooms.find((r) => r.feedback)?.site)"
      >
        待办反馈 <b>{{ totals.feedback }}</b>
      </button>
    </div>
    <h2>分区运营</h2>
    <div class="sf-scroll sf-zones">
      <table>
        <thead>
          <tr>
            <th>分区</th>
            <th>状态</th>
            <th>同游</th>
            <th>在场明灯</th>
            <th>共建瓦片</th>
            <th>留茶</th>
            <th v-if="home.job !== 'events'">待审 / 举报</th>
            <th v-if="home.job !== 'review'">待确认</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="r in home.rooms" :key="r.site">
            <td>
              <button
                class="sf-link"
                @click="emit('open', home.job === 'events' ? '活动管理' : '待审心愿', r.site)"
              >
                {{ r.title }}
              </button>
            </td>
            <td>{{ r.closed ? '休整' : '开放' }}</td>
            <td data-title="同游">
              {{ home.online.filter((x) => x.site === r.site).reduce((n, x) => n + x.count, 0) }}
            </td>
            <td data-title="灯">{{ r.lights }}</td>
            <td data-title="瓦片">{{ r.tiles }}</td>
            <td data-title="留茶">{{ r.tea }}</td>
            <td data-title="待审 / 举报" v-if="home.job !== 'events'">{{ r.pending }} / {{ r.reports }}</td>
            <td data-title="待确认" v-if="home.job !== 'review'">{{ r.applications }}</td>
          </tr>
        </tbody>
      </table>
    </div>
    <template v-if="home.job === 'owner'">
      <div class="sf-row">
        <h2>游览与转化</h2>
        <select v-model.number="period" :disabled="busy" @change="load" aria-label="统计期限">
          <option v-for="i in [7, 30, 90]" :value="i" :key="i">近 {{ i }} 天</option>
        </select>
      </div>
      <p v-if="error" role="alert">{{ error }}</p>
      <p v-if="salesError" role="alert">未取得订单统计，金额和转化暂不显示。</p>
      <div class="sf-scroll" v-if="summary" :aria-busy="busy">
        <table>
          <thead>
            <tr>
              <th>分区</th>
              <th>入场次数</th>
              <th>平均停留</th>
              <th>许愿 / 还愿</th>
              <th>AI 成功 / 失败</th>
              <th>付款 / 下单</th>
              <th>付款率</th>
              <th>实收净额</th>
              <th>模拟净额</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="r in results" :key="r.site">
              <td>{{ r.title }}</td>
              <td>{{ r.visits }}</td>
              <td>{{ r.stay }}</td>
              <td>{{ r.wishes }} / {{ r.returned }}</td>
              <td>{{ r.replies }} / {{ r.errors }}</td>
              <td>{{ salesError ? '—' : r.sales + ' / ' + r.orders }}</td>
              <td>{{ r.orders ? ((100 * r.sales) / r.orders).toFixed(1) + '%' : '—' }}</td>
              <td>{{ salesError ? '—' : cash(r.cash) }}</td>
              <td>{{ salesError ? '—' : cash(r.mock) }}</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p v-if="summary" class="sf-note">
        入场按连接计，断线重连计新一次。平均停留按已结束的连接统计。自统计启用以来，{{
          summary.returns.total
        }}
        个登录账号入场，{{ summary.returns.again }} 个跨日复访。访客不计入复访。订单按创建日统计，净额扣除成功退款。
      </p>
    </template>
  </section>
</template>
