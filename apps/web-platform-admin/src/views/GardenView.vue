<script setup lang="ts">
import { computed, inject, ref, onMounted, onBeforeUnmount, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { type Home, request, useWork, jobName } from './shifang/api'
import Overview from './shifang/Overview.vue'
import Catalog from './shifang/Catalog.vue'
import WorkQueue from './shifang/WorkQueue.vue'
import Ledger from './shifang/Ledger.vue'
import Voices from './shifang/Voices.vue'
import Governance from './shifang/Governance.vue'
import './shifang/studio.css'
const inBar = inject('adminPageBar', false)
const router = useRouter(),
  route = useRoute()
const groups = [
  ['运营概览', '运营概览', '在线房间'],
  ['场地与造像', '国家与地区', '寺院与场地', '殿堂', '造像', '3D 资源', '分区与维护'],
  ['祈福与供奉', '心愿与还愿', '明灯', '供奉与敬香', '追思纪念', '共建记录'],
  ['商品与订单', '商品与定价', '订单管理', '权益与到期', '退款与异常', '收入与对账'],
  ['活动与修行', '活动管理', '报名名册', '共修小组', '修行记录', '聆听时段', '修行奖励'],
  ['AI 与语音', '各殿回应', '统一风格', '试答与效果'],
  ['内容与治理', '公告与推荐', '待审心愿', '举报处理', '公开内容', '意见反馈'],
  ['基础配置', '分区主页', '多语言内容', '运营授权', '发布与回退', '操作日志', '历史归档'],
]
const home = ref<Home>()
const { busy, error, run } = useWork()
const job = computed(() => home.value?.job)
const permitted = computed(() =>
  groups
    .map(([group, ...items]) => [
      group,
      ...items.filter(
        (page) =>
          job.value === 'owner' ||
          page === '运营概览' ||
          (job.value !== 'review' && ['活动管理', '报名名册', '共修小组'].includes(page)) ||
          (job.value !== 'events' && ['待审心愿', '举报处理', '公开内容', '意见反馈'].includes(page)),
      ),
    ])
    .filter((g) => g.length > 1),
)
const page = computed(() =>
  permitted.value.some((g) => g.slice(1).includes(String(route.query.work)))
    ? String(route.query.work)
    : '运营概览',
)
const group = computed(() => permitted.value.find((g) => g.slice(1).includes(page.value))!)
const site = computed(
  () =>
    home.value?.rooms.find((r) => r.site === Number(route.query.site))?.site || home.value?.rooms[0]?.site || 21,
)
const directory = computed(() =>
  [
    '国家与地区',
    '寺院与场地',
    '殿堂',
    '造像',
    '3D 资源',
    '分区与维护',
    '商品与定价',
    '聆听时段',
    '修行奖励',
    '公告与推荐',
    '多语言内容',
    '发布与回退',
  ].includes(page.value),
)
const queue = computed(() =>
  [
    '待审心愿',
    '举报处理',
    '公开内容',
    '心愿与还愿',
    '明灯',
    '活动管理',
    '报名名册',
    '意见反馈',
    '共修小组',
    '分区主页',
    '历史归档',
  ].includes(page.value),
)
const open = (work: string, room?: number) =>
  router.push({ path: '/marketing/garden', query: { work, site: String(room || site.value) } })
const nav = ref<HTMLElement>()
watch(
  page,
  () => nav.value?.querySelector('[aria-current=page]')?.scrollIntoView({ block: 'nearest', inline: 'nearest' }),
  { flush: 'post' },
)
function refresh() {
  return run(async () => {
    home.value = await request<Home>('opsHome')
  })
}
let timer: ReturnType<typeof setInterval>
onMounted(() => {
  refresh()
  timer = setInterval(() => {
    if (!document.hidden && ['在线房间', '运营概览'].includes(page.value)) refresh()
  }, 30000)
})
onBeforeUnmount(() => clearInterval(timer))
</script>
<template>
  <div class="sf-console">
    <header class="sf-header">
      <div>
        <Teleport v-if="inBar" defer to="#admin-page-heading"><h1>{{ $t('问玄·十方') }}</h1></Teleport>
        <h1 v-else>{{ $t('问玄·十方') }}</h1>
        <small v-if="home"
          >{{ jobName[home.job] }}　·　{{ home.maintenance ? '维护中' : '已发布' }} v{{ home.version }}</small
        >
      </div>
      <div class="sf-tools">
        <select
          v-if="
            home &&
            page !== '历史归档' &&
            ((!directory && queue) || (group[0] === 'AI 与语音' && page !== '统一风格'))
          "
          aria-label="当前分区"
          :value="site"
          @change="open(page, Number(($event.target as HTMLSelectElement).value))"
        >
          <option v-for="r in home.rooms" :value="r.site" :key="r.site">
            {{ r.title }}{{ r.closed ? ' · 休整' : '' }}
          </option>
        </select>
        <button v-if="!home || ['运营概览', '在线房间'].includes(page)" :disabled="busy" @click="refresh">
          刷新
        </button>
      </div>
    </header>
    <p v-if="error" role="alert">{{ error }}</p>
    <template v-if="home">
      <nav class="sf-groups" aria-label="十方管理" ref="nav">
        <button
          v-for="g in permitted"
          :key="g[0]"
          :aria-current="group[0] === g[0] ? 'page' : undefined"
          @click="open(g[1])"
        >
          {{ g[0] }}
        </button>
      </nav>
      <div class="sf-workspace">
        <nav class="sf-local" aria-label="当前工作" v-if="group.length > 2">
          <button v-for="name in group.slice(1)" :key="name" :aria-pressed="name === page" @click="open(name)">
            {{ name === '运营概览' ? '数据总览' : name }}
          </button>
        </nav>
        <div class="sf-work-content">
          <Overview v-if="page === '运营概览'" :home="home" @open="open" />
          <Catalog v-else-if="directory" :home="home" :page="page" @open="open" @changed="refresh" />
          <WorkQueue v-else-if="queue" :key="page + site" :home="home" :page="page" :site="site" @changed="refresh" />
          <Voices v-else-if="group[0] === 'AI 与语音'" :key="page + site" :page="page" :site="site" :home="home" />
          <Ledger
            v-else-if="group[0] === '商品与订单' || ['供奉与敬香', '追思纪念'].includes(page)"
            :key="page"
            :home="home"
            :page="page"
          />
          <Governance v-else :home="home" :page="page" :key="page" @changed="refresh" />
        </div>
      </div>
    </template>
    <p v-else-if="busy" role="status">正在读取十方工作台…</p>
  </div>
</template>
