<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import {
  request,
  reason,
  confirmAction,
  useWork,
  cash,
  categories,
  csv,
  type Row,
  type Home,
  scopeLabel,
} from './api'
import { ElMessage } from '@/i18n'
const props = defineProps<{ home: Home; page: string }>()
const { busy, error, run } = useWork()
const states: Record<string, string> = {
  pending: '待支付',
  paid: '已支付',
  expired: '已到期',
  failed: '失败',
  cancelled: '取消',
  refunded: '已退款',
  refunding: '退款中',
}
const modes: Record<string, string> = { mock: '模拟', stripe_test: 'Stripe 测试', stripe_live: '实收' }
const result = ref<Row>(),
  room = ref(0),
  pageNo = ref(1),
  days = ref(0),
  no = ref(''),
  state = ref(''),
  category = ref(props.page === '追思纪念' ? 'memory' : '')
const reports = props.page === '收入与对账'
const filter =
  props.page === '退款与异常'
    ? 'exceptions'
    : props.page === '权益与到期'
      ? 'benefits'
      : props.page === '供奉与敬香'
        ? 'offerings'
        : ''
function place(x: Row) {
  const hall = props.home.halls.find((h) => h.site === x.site && h.slot === x.hall)
  return hall
    ? hall.venueTitle + ' · ' + hall.title
    : scopeLabel(x.site, props.home.rooms) + ' · 殿位 ' + (x.hall + 1)
}
async function read() {
  result.value = undefined
  result.value = await request('opsLedger', {
    room: room.value,
    days: days.value,
    state: state.value || filter,
    no: no.value,
    category: category.value,
    page: pageNo.value,
  })
}
function load(p = 1) {
  pageNo.value = p
  run(read)
}
onMounted(() => load())
const sums = computed(() =>
  Object.entries(modes).map(([mode, title]) => {
    const rows = result.value?.totals?.filter((r: Row) => r.mode === mode) || []
    const sum = (k: string) => rows.reduce((n: number, x: Row) => n + Number(x[k]), 0)
    return { mode, title, paid: sum('paid'), received: sum('revenue'), returned: sum('returned') }
  }),
)
function exportCSV() {
  csv('十方按项目对账', [
    ['来源', '场地', '商品', '订单', '已支付', '收款分', '退款分'],
    ...result.value!.totals.map((x: Row) => [
      modes[x.mode],
      place(x),
      x.sku,
      x.quantity,
      x.paid,
      x.revenue,
      x.returned,
    ]),
  ])
}
function operate(row: Row, change: string) {
  run(async () => {
    const label = change === 'refund' ? '申请全额退款' : change === 'hide' ? '停止展示' : '补偿延期'
    const additional = change === 'extend' ? Number(await reason('输入补偿天数（1 至 365）')) : 0
    if (change === 'extend' && (!Number.isInteger(additional) || additional < 1 || additional > 365))
      throw Error('请输入 1 至 365 天')
    const note = await reason(label)
    await confirmAction(
      [modes[row.mode], row.no, row.title, label, additional ? additional + ' 天' : cash(row.cents)].join(' · '),
    )
    await request('opsOrder', {
      change,
      no: row.no,
      reason: note,
      cents: row.cents,
      days: additional,
      site: row.site,
    })
    ElMessage.success('已受理，请以刷新后的订单状态为准')
    await read()
  })
}
</script>
<template>
  <section>
    <div class="sf-tools">
      <h2>{{ page }}</h2>
      <select aria-label="订单分区" v-model.number="room" @change="load()">
        <option :value="0">全部分区</option>
        <option v-for="r in home.rooms" :key="r.site" :value="r.site">{{ r.title }}</option>
      </select>
      <select aria-label="统计期间" v-model.number="days" @change="load()">
        <option :value="0">全部日期</option>
        <option v-for="i in [7, 30, 90, 365]" :value="i" :key="i">近 {{ i }} 天</option>
      </select>
      <select aria-label="项目类型" v-if="page !== '追思纪念'" v-model="category" @change="load()">
        <option value="">全部项目</option>
        <option v-for="(name, key) in categories" :value="key" :key="key">{{ name }}</option>
      </select>
      <select aria-label="订单状态" v-if="!reports" v-model="state" @change="load()">
        <option value="">全部状态</option>
        <option v-for="(name, key) in states" :value="key" :key="key">{{ name }}</option>
      </select>
      <input
        type="search"
        v-model.trim="no"
        aria-label="订单号或支付单号"
        placeholder="订单号或支付单号"
        @keyup.enter="load()"
      /><button class="sf-primary" :disabled="busy" @click="load()">查询</button>
    </div>
    <p v-if="error" role="alert">{{ error }}</p>
    <p v-if="busy" role="status">正在核对订单…</p>
    <template v-if="result">
      <template v-if="reports">
        <div class="sf-totals">
          <div v-for="t in sums" :key="t.mode">
            <small>{{ t.title }}净额</small><strong>{{ cash(t.received - t.returned) }}</strong
            ><small>收款 {{ cash(t.received) }} · 退款 {{ cash(t.returned) }}</small>
          </div>
        </div>
        <div class="sf-tools">
          <button @click="exportCSV">导出核对表</button><router-link to="/finance/payments">支付流水</router-link>
        </div>
        <div class="sf-scroll">
          <table>
            <thead>
              <tr>
                <th>场地及殿堂</th>
                <th>来源</th>
                <th>商品</th>
                <th>付款 / 下单</th>
                <th>收款</th>
                <th>退款</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="x in result.totals" :key="[x.mode, x.site, x.hall, x.sku].join('/')">
                <td>{{ place(x) }}</td>
                <td>{{ modes[x.mode] }}</td>
                <td>{{ x.sku }}</td>
                <td>{{ x.paid }} / {{ x.quantity }}</td>
                <td>{{ cash(x.revenue) }}</td>
                <td>{{ cash(x.returned) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <p class="sf-note">按订单创建日汇总。款项归平台，实收、测试和模拟分列。仅计成功退款。</p>
      </template>
      <template v-else>
        <p class="sf-note">
          当前渠道为{{
            modes[result.mode] || '未开放'
          }}。仅展示订单与权益字段，私人祈愿、回向与追思资料不出现在此处。
        </p>
        <article v-for="x in result.items" :key="x.no" class="sf-line">
          <div>
            <strong>{{ x.title }} · {{ cash(x.cents) }}</strong
            ><small>{{ place(x) }} · {{ x.created }} · {{ x.no }}</small
            ><small v-if="x.expires"
              >到期 {{ x.expires }} ·
              {{ x.visibility === 'public' ? '公开' : x.visibility === 'link' ? '持链接可见' : '仅本人' }}</small
            ><small v-if="x.refund">退款记录 {{ x.refund }}</small>
          </div>
          <span>{{ modes[x.mode] }} · {{ states[x.state] || x.state }}</span>
          <template v-if="x.state === 'paid' && x.mode === result.mode && !x.refund">
            <button v-if="x.expires" :disabled="busy" @click="operate(x, 'extend')">补偿延期</button>
            <button v-if="x.visibility !== 'private'" :disabled="busy" @click="operate(x, 'hide')">停止展示</button>
            <button :disabled="busy" @click="operate(x, 'refund')">申请退款</button>
          </template>
        </article>
        <p v-if="!result.items.length" class="sf-empty">暂无匹配记录</p>
        <div class="sf-tools">
          <button :disabled="pageNo <= 1 || busy" @click="load(pageNo - 1)">上一页</button>第 {{ pageNo }} 页<button
            :disabled="!result.more || busy"
            @click="load(pageNo + 1)"
          >
            下一页
          </button>
        </div>
      </template>
    </template>
  </section>
</template>
