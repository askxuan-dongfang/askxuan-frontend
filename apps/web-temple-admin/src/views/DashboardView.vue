<script setup lang="ts">
import { computed, ref, onMounted, watch } from 'vue'
import { useRouter } from 'vue-router'
import { Calendar, Wallet, UserFilled, Refresh, ArrowRight, ChatDotRound, List, OfficeBuilding, Warning } from '@element-plus/icons-vue'
import MobileWorkLinks from '../../../../packages/admin-ui/components/MobileWorkLinks.vue'
import { usePhoneViewport } from '../../../../packages/admin-ui/phone-viewport'
import JourneySummary from '@/components/JourneySummary.vue'
import PageHeader from '@/components/PageHeader.vue'
import StatusTag from '@/components/StatusTag.vue'
import { useAuthStore } from '@/stores/auth'
import { listBookings } from '@/api/booking'
import { listMasters } from '@/api/master'
import { listBlessingTasks } from '@/api/blessing'
import { getTempleReport } from '@/api/report'
import { formatMoney, formatDate, blessingStatusText } from '@/utils/format'
import type { Booking, BlessingTask, TempleReportResp } from '@/types'

const router = useRouter()
const auth = useAuthStore()
const phone = usePhoneViewport()

const loading = ref(false)
const loadIssueCount = ref(0)
const failedModules = ref<string[]>([])
const recentBookings = ref<Booking[]>([])
const pendingBookings = ref<Booking[]>([])
const pendingBlessings = ref<BlessingTask[]>([])
const report = ref<TempleReportResp | null>(null)
const pendingCount = ref<number | string>('—')
const pendingBlessingCount = ref<number | string>('—')
const masterCount = ref<number | string>('—')
const shortcuts = computed(() => [
  { path: '/fulfillment', label: '履约工作台', icon: List, permission: 'temple.bookings.read' },
  { path: '/exceptions', label: '异常跟进', icon: Warning, permission: 'temple.exceptions.read' },
  { path: '/reviews', label: '评价回复', icon: ChatDotRound, permission: 'temple.reviews.read' },
  { path: '/bookings', label: '预约管理', icon: Calendar, permission: 'temple.bookings.read' },
  { path: '/services', label: '服务管理', icon: OfficeBuilding, permission: 'temple.services.read' },
  { path: '/masters', label: '法师管理', icon: UserFilled, permission: 'temple.people.read' },
  { path: '/schedules', label: '排班日历', icon: Calendar, permission: 'temple.schedules.read' },
  { path: '/report', label: '经营统计', icon: Wallet, permission: 'temple.finance.read' }
].filter(item => auth.can(item.permission)))

async function loadAll() {
  loading.value = true
  loadIssueCount.value = 0
  failedModules.value = []
  recentBookings.value = []
  pendingBookings.value = []
  pendingBlessings.value = []
  report.value = null
  pendingCount.value = '—'
  pendingBlessingCount.value = '—'
  masterCount.value = '—'
  const templeId = auth.templeId
  const compact = phone.value
  const permitted = (permission: string, action: () => Promise<unknown>) => auth.can(permission) ? action() : Promise.resolve()
  const results = await Promise.allSettled([
    compact ? undefined : permitted('temple.bookings.read', () => listBookings({ templeId, page: 1, size: 6 }).then((r) => (recentBookings.value = r.list || []))),
    permitted('temple.bookings.read', () => listBookings({ templeId, status: 'pending', page: 1, size: compact ? 1 : 6 }).then(
      (r) => {
        pendingBookings.value = r.list || []
        pendingCount.value = r.total ?? '—'
      }
    )),
    compact ? undefined : permitted('temple.people.read', () => listMasters({ templeId, page: 1, size: 1 }).then((r) => (masterCount.value = r.total || 0))),
    permitted('temple.blessings.read', () => listBlessingTasks({ status: 'dispatched', page: 1, size: compact ? 1 : 5 }).then(
      (r) => {
        pendingBlessings.value = r.list || []
        pendingBlessingCount.value = r.total ?? '—'
      }
    )),
    compact ? undefined : permitted('temple.finance.read', () => getTempleReport({ templeId }).then((r) => {
      if (
        !r?.revenueStats ||
        !Number.isFinite(r.revenueStats.bookingCount) ||
        !Number.isSafeInteger(r.revenueStats.templeCents) ||
        !Array.isArray(r.bookingTrend) ||
        !Array.isArray(r.serviceDistribution) ||
        !Array.isArray(r.masterRanking)
      ) {
        throw new Error('经营报表返回的数据结构不完整')
      }
      report.value = r
    }))
  ])
  const names = ['最近预约', '待确认预约', '在册法师', '待分配加持', '经营报表']
  failedModules.value = results.flatMap((result, index) => result.status === 'rejected' ? [names[index]] : [])
  loadIssueCount.value = failedModules.value.length
  loading.value = false
}

onMounted(loadAll)
watch(phone, loadAll)

function goBooking(id: string) {
  router.push(`/bookings/${id}`)
}
</script>

<template>
  <div class="df-page temple-workspace">
    <PageHeader :title="$t('今日工作台')">
      <span v-if="auth.templeName" class="ax-mobile-only current-temple">{{ auth.templeName }}</span>
      <el-button :icon="Refresh" :loading="loading" @click="loadAll">{{ $t('刷新') }}</el-button>
    </PageHeader>

    <div v-if="loadIssueCount" class="ax-page-feedback" :class="{ 'is-error': loadIssueCount === 5 }" role="status">
      <div class="ax-page-feedback__copy">
        <div class="ax-page-feedback__title">{{ $t(loadIssueCount === 5 ? '寺院工作台暂时无法加载' : '部分工作台数据加载失败') }}</div>
        <div class="ax-page-feedback__description">{{ $t('失败模块：') }}{{ $t(failedModules.join('、')) }}</div>
      </div>
      <el-button :loading="loading" @click="loadAll">{{ $t('重新加载') }}</el-button>
    </div>

    <div class="temple-overview">
      <section v-if="auth.can('temple.bookings.read') || auth.can('temple.blessings.read')" class="temple-register" :aria-label="$t('待办事项')" :aria-busy="loading">
        <h2>{{ $t('待办事项') }}</h2>
        <template v-if="auth.can('temple.bookings.read')">
          <router-link class="temple-queue-heading" to="/bookings?status=pending">
            <span>{{ $t('待确认预约') }}</span><strong>{{ pendingCount }}</strong><el-icon aria-hidden="true"><ArrowRight /></el-icon>
          </router-link>
          <p v-if="failedModules.includes('待确认预约')" class="temple-empty">{{ $t('待确认预约加载失败') }}</p>
          <p v-else-if="!loading && !pendingBookings.length" class="temple-empty">{{ $t('暂无待确认预约') }}</p>
          <router-link v-for="b in pendingBookings" :key="b.id" class="temple-record" :to="'/bookings/' + b.id">
            <span class="temple-record-time"><strong>{{ b.timeSlot }}</strong><small>{{ b.bookingDate }}</small></span>
            <span class="temple-record-subject"><strong>{{ $t(b.serviceName) }}</strong><small>{{ b.masterName }}</small></span>
            <el-icon aria-hidden="true"><ArrowRight /></el-icon>
          </router-link>
        </template>
        <template v-if="auth.can('temple.blessings.read')">
          <router-link class="temple-queue-heading" to="/blessing-tasks?status=dispatched">
            <span>{{ $t('待分配加持') }}</span><strong>{{ pendingBlessingCount }}</strong><el-icon aria-hidden="true"><ArrowRight /></el-icon>
          </router-link>
          <router-link v-for="task in pendingBlessings" :key="task.id" class="temple-record" :to="'/blessing-tasks/' + task.id">
            <span class="temple-record-subject"><strong>{{ task.taskNo }}</strong><small>{{ $t(blessingStatusText(task.status)) }} · {{ formatDate(task.createTime) }}</small></span>
            <el-icon aria-hidden="true"><ArrowRight /></el-icon>
          </router-link>
        </template>
      </section>

      <aside v-if="!phone" class="temple-side">
        <JourneySummary v-if="auth.can('temple.bookings.read')" />
        <div v-if="auth.can('temple.reviews.read') || auth.can('temple.finance.read')" class="temple-side-links">
          <router-link v-if="auth.can('temple.reviews.read')" to="/reviews">{{ $t('评价回复') }}<el-icon aria-hidden="true"><ArrowRight /></el-icon></router-link>
          <router-link v-if="auth.can('temple.finance.read')" to="/report">{{ $t('经营报表') }}<el-icon aria-hidden="true"><ArrowRight /></el-icon></router-link>
        </div>
      </aside>
    </div>
    <MobileWorkLinks v-if="phone" title="常用入口" :items="shortcuts" compact />

    <section v-if="!phone && auth.can('temple.bookings.read')" class="temple-bookings">
      <div class="temple-section-title">
        <h2>{{ $t('最近预约') }}</h2>
        <router-link to="/bookings">{{ $t('查看全部') }}<el-icon aria-hidden="true"><ArrowRight /></el-icon></router-link>
      </div>
      <el-table class="desktop-table" v-loading="loading" :data="recentBookings" size="small">
        <el-table-column prop="serviceName" :label="$t('服务')" min-width="130" show-overflow-tooltip />
        <el-table-column prop="masterName" :label="$t('法师')" min-width="90" />
        <el-table-column prop="bookingDate" :label="$t('日期')" width="110" />
        <el-table-column prop="id" :label="$t('预约号')" min-width="120" show-overflow-tooltip />
        <el-table-column :label="$t('状态')" width="96">
          <template #default="{ row }"><StatusTag :status="row.status" kind="booking" /></template>
        </el-table-column>
        <el-table-column :label="$t('操作')" width="72">
          <template #default="{ row }">
            <el-button link type="primary" size="small" @click="goBooking(row.id)">{{ $t('详情') }}</el-button>
          </template>
        </el-table-column>
      </el-table>
    </section>
    <dl v-if="!phone && (auth.can('temple.finance.read') || auth.can('temple.people.read'))" class="temple-figures" :aria-label="$t('经营概览')">
      <template v-if="auth.can('temple.finance.read')">
        <div><dt>{{ $t('累计预约') }}</dt><dd>{{ report?.revenueStats.bookingCount ?? '—' }}<small v-if="report">{{ $t('单') }}</small></dd></div>
        <div><dt>{{ $t('寺院服务费与随喜') }}</dt><dd>{{ report ? formatMoney(report.revenueStats.templeCents / 100) : '—' }}</dd></div>
      </template>
      <div v-if="auth.can('temple.people.read')"><dt>{{ $t('在册法师') }}</dt><dd>{{ masterCount }}<small v-if="typeof masterCount === 'number'">{{ $t('位') }}</small></dd></div>
    </dl>
  </div>
</template>

<style scoped>
.temple-workspace h2 { margin: 0; color: var(--admin-text); font: 600 var(--type-size-section)/1.45 var(--font-serif); }
.temple-overview { display: grid; grid-template-columns: minmax(0, 1.55fr) minmax(0, 1fr); align-items: start; gap: clamp(22px, 4vw, 64px); margin-block-end: 28px; }
.temple-register { min-width: 0; }
.temple-register h2 { padding-block-end: 10px; }
.temple-queue-heading, .temple-record, .temple-section-title a, .temple-side-links a { display: flex; align-items: center; gap: 10px; min-height: 44px; color: var(--admin-text); text-decoration: none; }
.temple-queue-heading { border-block-start: 1px solid var(--admin-border); font-weight: 600; }
.temple-queue-heading strong { margin-inline-start: auto; color: var(--wx-gold); font: var(--type-figure); font-variant-numeric: tabular-nums; }
.temple-queue-heading .el-icon { flex: none; color: var(--wx-secondary); }
.temple-record > .el-icon, .temple-side-links .el-icon { margin-inline-start: auto; flex: none; color: var(--admin-text-secondary); }
.temple-record { padding-block: 8px 13px; gap: 16px; }
.temple-record + .temple-record { border-block-start: 1px solid var(--admin-border); }
.temple-record-time { flex: none; min-width: 88px; font-variant-numeric: tabular-nums; }
.temple-record-subject { min-width: 0; overflow-wrap: anywhere; }
.temple-record strong, .temple-record small { display: block; }
.temple-record strong { font-weight: 550; }
.temple-record small, .temple-empty { font-size: var(--type-size-caption); color: var(--admin-text-secondary); }
.temple-empty { margin: 0 0 14px; }
.temple-side { border-inline-start: 1px solid var(--admin-border); padding-inline-start: clamp(16px, 2vw, 32px); }
.temple-side:empty { display: none; }
.temple-side-links { display: grid; grid-template-columns: repeat(auto-fit,minmax(110px,1fr)); gap: 0 16px; }
.temple-side-links a { border-block-end: 1px solid var(--admin-border); }
.temple-bookings { margin-block-end: 26px; }
.temple-section-title { display: flex; justify-content: space-between; align-items: center; gap: 12px; margin-bottom: 6px; }
.temple-section-title a { color: var(--admin-primary); font-size: var(--type-size-caption); }
.temple-figures { display: flex; flex-wrap: wrap; gap: 20px 40px; border-block-start: 1px solid var(--admin-border); margin: 0; padding-block: 18px; }
.temple-figures div { min-width: 120px; }
.temple-figures dt { color: var(--admin-text-secondary); font-size: var(--type-size-caption); }
.temple-figures dd { margin: 5px 0 0; color: var(--admin-text); font-size: var(--type-size-section); font-variant-numeric: tabular-nums; }
.temple-figures small { padding-inline-start: .2em; font-size: var(--type-size-label); }
.current-temple { flex: 1 1 8em; min-width: 0; font: var(--wx-body); overflow-wrap: anywhere; }
@media (max-width: 991px) { .temple-workspace :deep(.aui-page-header__actions) { flex: 1; min-width: 0; } }
.temple-workspace a:focus-visible { outline: 2px solid var(--admin-primary); outline-offset: 2px; }
@media (max-width: 767px) {
  .temple-overview { grid-template-columns: minmax(0, 1fr); gap: 0; margin-block-end: 18px; }
  .temple-workspace :deep(.aui-page-header) { display: flex; flex-direction: row; align-items: center; padding-block-end: 12px; }
}
</style>
