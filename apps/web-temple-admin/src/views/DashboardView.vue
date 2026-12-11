<script setup lang="ts">
import { computed, ref, onMounted, watch } from 'vue'
import { useRouter } from 'vue-router'
import { Calendar, Bell, Wallet, UserFilled, Refresh, ArrowRight, ChatDotRound, List, OfficeBuilding, Warning } from '@element-plus/icons-vue'
import MobileWorkLinks from '../../../../packages/admin-ui/components/MobileWorkLinks.vue'
import { usePhoneViewport } from '../../../../packages/admin-ui/phone-viewport'
import JourneySummary from '@/components/JourneySummary.vue'
import PageHeader from '@/components/PageHeader.vue'
import StatCard from '@/components/StatCard.vue'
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
const dayTasks = computed(() => [
  { path: '/bookings?status=pending', label: '待确认预约', icon: Bell, value: pendingCount.value, permission: 'temple.bookings.read' },
  { path: '/fulfillment', label: '履约工作台', icon: List, permission: 'temple.bookings.read' },
  { path: '/blessing-tasks?status=dispatched', label: '待分配加持', icon: Calendar, value: pendingBlessingCount.value, permission: 'temple.blessings.read' },
  { path: '/exceptions', label: '异常跟进', icon: Warning, permission: 'temple.exceptions.read' },
  { path: '/reviews', label: '评价回复', icon: ChatDotRound, permission: 'temple.reviews.read' }
].filter(item => auth.can(item.permission)))
const shortcuts = computed(() => [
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
  <div class="df-page">
    <PageHeader :title='$t("工作台")'>
      <el-button :icon="Refresh" :loading="loading" @click="loadAll">{{ $t("刷新") }}</el-button>
    </PageHeader>
    <JourneySummary v-if="!phone && auth.can('temple.bookings.read')"/>

    <div v-if="loadIssueCount" class="ax-page-feedback" :class="{ 'is-error': loadIssueCount === 5 }" role="status">
      <div class="ax-page-feedback__copy">
        <div class="ax-page-feedback__title">{{ $t((loadIssueCount === 5 ? $t('寺院工作台暂时无法加载') : $t('部分工作台数据加载失败'))) }}</div>
        <div class="ax-page-feedback__description">{{ $t("失败模块：") }}{{ $t(failedModules.join('、')) }}{{ $t("。失败模块保留为“—”，不会按真实 0 值展示。") }}</div>
      </div>
      <el-button :loading="loading" @click="loadAll">{{ $t("重新加载") }}</el-button>
    </div>

    <MobileWorkLinks v-if="phone" title="待办事项" :items="dayTasks" />
    <MobileWorkLinks v-if="phone" title="常用入口" :items="shortcuts" compact />

    <div v-if="!phone" class="ax-task-grid temple-task-register">
      <router-link class="ax-task-card" v-if="auth.can('temple.bookings.read')" to="/bookings?status=pending">
        <span class="ax-task-card__icon"><el-icon><Bell /></el-icon></span>
        <span class="ax-task-card__copy"><span class="ax-task-card__label">{{ $t("待确认预约") }}</span><span class="ax-task-card__meta">{{ $t("进入已筛选任务列表") }}</span></span>
        <strong class="ax-task-card__value">{{ $t(pendingCount) }}</strong>
      </router-link>
      <router-link class="ax-task-card" v-if="auth.can('temple.blessings.read')" to="/blessing-tasks?status=dispatched">
        <span class="ax-task-card__icon"><el-icon><Calendar /></el-icon></span>
        <span class="ax-task-card__copy"><span class="ax-task-card__label">{{ $t("待分配加持") }}</span><span class="ax-task-card__meta">{{ $t("优先分配执行法师") }}</span></span>
        <strong class="ax-task-card__value">{{ $t(pendingBlessingCount) }}</strong>
      </router-link>
      <router-link class="ax-task-card" v-if="auth.can('temple.reviews.read')" to="/reviews">
        <span class="ax-task-card__icon"><el-icon><ArrowRight /></el-icon></span>
        <span class="ax-task-card__copy"><span class="ax-task-card__label">{{ $t("评价回复") }}</span><span class="ax-task-card__meta">{{ $t("查看待回复与历史评价") }}</span></span>
        <strong class="ax-task-card__value">{{ $t("查看") }}</strong>
      </router-link>
      <router-link class="ax-task-card" v-if="auth.can('temple.finance.read')" to="/report">
        <span class="ax-task-card__icon"><el-icon><Wallet /></el-icon></span>
        <span class="ax-task-card__copy"><span class="ax-task-card__label">{{ $t("经营报表") }}</span><span class="ax-task-card__meta">{{ $t("预约合同与结算分开查看") }}</span></span>
        <strong class="ax-task-card__value">{{ $t("查看") }}</strong>
      </router-link>
    </div>

    <!-- 统计卡片 -->
    <div v-if="!phone" class="stat-grid">
      <StatCard v-if="auth.can('temple.bookings.read')" :title='$t("待确认预约")' :value="pendingCount" :icon="Bell" tone="warning" :suffix='$t("单")' />
      <StatCard v-if="auth.can('temple.finance.read')"
        :title='$t("累计预约")'
        :value="report?.revenueStats?.bookingCount ?? '—'"
        :icon="Calendar"
        tone="brand"
        :suffix="report?.revenueStats ? '单' : ''"
      />
      <StatCard v-if="auth.can('temple.finance.read')"
        :title='$t("寺院服务费与随喜")'
        :value="report?.revenueStats ? formatMoney(report.revenueStats.templeCents / 100) : '—'"
        :icon="Wallet"
        tone="accent"
      />
      <StatCard v-if="auth.can('temple.people.read')" :title='$t("在册法师")' :value="masterCount" :icon="UserFilled" tone="success" :suffix='$t("位")' />
    </div>

    <div class="dash-grid" v-if="!phone && auth.can('temple.bookings.read')">
      <!-- 最近预约 -->
      <div class="df-card dash-card">
        <div class="card-head">
          <span class="card-title">{{ $t("最近预约") }}</span>
          <el-button link type="primary" @click="router.push('/bookings')">{{ $t("查看全部") }}</el-button>
        </div>
        <el-table class="desktop-table" v-loading="loading" :data="recentBookings" size="small" :show-header="true">
          <el-table-column prop="id" :label='$t("预约号")' width="150" />
          <el-table-column prop="serviceName" :label='$t("服务")' min-width="110" show-overflow-tooltip />
          <el-table-column prop="masterName" :label='$t("法师")' width="90" />
          <el-table-column prop="bookingDate" :label='$t("日期")' width="110" />
          <el-table-column :label='$t("状态")' width="90">
            <template #default="{ row }"><StatusTag :status="row.status" kind="booking" /></template>
          </el-table-column>
          <el-table-column :label='$t("操作")' width="70">
            <template #default="{ row }">
              <el-button link type="primary" size="small" @click="goBooking(row.id)">{{ $t("详情") }}</el-button>
            </template>
          </el-table-column>
        </el-table>
      </div>

      <!-- 待办 -->
      <div class="df-card dash-card">
        <div class="card-head">
          <span class="card-title">{{ $t("待办事项") }}</span>
          <el-tag type="warning" round>{{ $t(pendingCount) }}</el-tag>
        </div>
        <div class="todo-section">
          <div class="todo-sub">{{ $t("待确认预约") }}</div>
          <div v-if="failedModules.includes('待确认预约')" class="todo-empty">{{ $t("待确认预约加载失败") }}</div>
          <div v-else-if="pendingBookings.length === 0" class="todo-empty">{{ $t("暂无待确认预约") }}</div>
          <router-link v-for="b in pendingBookings" :key="b.id" class="todo-item" :to="'/bookings/' + b.id">
            <div class="todo-main">
              <div class="todo-no">{{ $t(b.serviceName) }}</div>
              <div class="todo-meta">{{ b.masterName }} · {{ $t(b.bookingDate) }} {{ $t(b.timeSlot) }}</div>
            </div>
            <el-icon class="todo-arrow"><ArrowRight /></el-icon>
          </router-link>
        </div>
        <div class="todo-section" v-if="pendingBlessings.length">
          <div class="todo-sub">{{ $t("待分配加持任务") }}</div>
          <div v-for="t in pendingBlessings" :key="t.id" class="todo-item">
            <div class="todo-main">
              <div class="todo-no">{{ $t(t.taskNo) }}</div>
              <div class="todo-meta">{{ $t(blessingStatusText(t.status)) }} · {{ $t(formatDate(t.createTime)) }}</div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<style scoped>
.temple-task-register {
  gap: 0;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 215px), 1fr));
  border: 1px solid var(--admin-border);
  border-radius: var(--radius);
  background: var(--admin-surface);
  box-shadow: var(--admin-shadow-sm);
  overflow: hidden;
}
.temple-task-register .ax-task-card {
  border: 0;
  border-radius: 0;
  box-shadow: none;
  background: transparent;
}
.temple-task-register .ax-task-card + .ax-task-card {
  border-inline-start: 1px solid var(--admin-border);
}
.temple-task-register .ax-task-card:is(:hover, :focus-visible) {
  background: var(--admin-surface-muted);
  transform: none;
}
.temple-task-register .ax-task-card:focus-visible {
  outline: 2px solid var(--admin-primary);
  outline-offset: -3px;
}
@media (min-width: 768px) and (max-width: 1199px) {
  .temple-task-register { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .temple-task-register .ax-task-card:nth-child(odd) { border-inline-start: 0; }
  .temple-task-register .ax-task-card:nth-child(n+3) { border-block-start: 1px solid var(--admin-border); }
}
.stat-grid {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 16px;
  margin-bottom: 20px;
}
.dash-grid {
  display: grid;
  grid-template-columns: 1.6fr 1fr;
  gap: 16px;
}
.dash-card {
  padding: 18px 20px;
}
.card-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding-block-end: 10px;
  margin-bottom: 10px;
  border-block-end: 1px solid var(--admin-border);
}
.card-title {
  font-family: var(--font-serif);
  font-size: var(--type-size-reading);
  font-weight: var(--type-weight-semibold);
  color: var(--admin-text);
}
.todo-section {
  margin-bottom: 16px;
}
.todo-sub {
  font-size: var(--type-size-caption);
  color: var(--admin-text-secondary);
  margin-bottom: 8px;
  padding-left: 2px;
}
.todo-empty {
  font-size: var(--type-size-label);
  color: var(--admin-text-secondary);
  padding: 12px 0;
  text-align: start;
}
.todo-item {
  display: flex;
  align-items: center;
  justify-content: space-between;
  min-height: 44px;
  padding: 8px 2px;
  color: var(--admin-text);
  text-decoration: none;
  transition: background-color var(--admin-transition);
}
.todo-item + .todo-item { border-block-start: 1px solid var(--admin-border); }
a.todo-item:is(:hover, :focus-visible) { background: var(--admin-surface-muted); }
a.todo-item:focus-visible { outline: 2px solid var(--admin-primary); outline-offset: 2px; }
.todo-no {
  font-size: var(--type-size-body);
  color: var(--admin-text);
  font-weight: var(--type-weight-medium);
}
.todo-meta {
  font-size: var(--type-size-caption);
  color: var(--admin-text-secondary);
  margin-top: 2px;
}
.todo-arrow {
  color: var(--admin-accent);
}

@media (max-width: 991px) {
  .dash-grid {
    grid-template-columns: 1fr;
  }
}

</style>
