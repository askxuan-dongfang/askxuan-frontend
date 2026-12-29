<script setup lang="ts">
import RecordPreview from '../../../../packages/admin-ui/components/RecordPreview.vue'
import { ref, reactive, onMounted, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { Refresh, Search, View } from '@element-plus/icons-vue'
import PageHeader from '@/components/PageHeader.vue'
import DataTable from '@/components/DataTable.vue'
import MobileTaskList from '@/components/MobileTaskList.vue'
import StatusTag from '@/components/StatusTag.vue'
import { listBookings } from '@/api/booking'
import { useAuthStore } from '@/stores/auth'
import { formatMoney, formatDate } from '@/utils/format'
import type { Booking } from '@/types'

const router = useRouter()
const route = useRoute()
const auth = useAuthStore()

const loading = ref(false)
const loadError = ref('')
const list = ref<Booking[]>([])
const total = ref(0)

const statusOptions = [
  { value: 'pending', label: '待确认' },
  { value: 'confirmed', label: '待执行' },
  { value: 'in_progress', label: '执行中' },
  { value: 'reviewed', label: '已评价' },
  { value: 'cancelled', label: '已取消' }
]

function readFilters() {
  const status = typeof route.query.status === 'string' ? route.query.status : ''
  const page = typeof route.query.page === 'string' ? Number(route.query.page) : 1
  const size = typeof route.query.size === 'string' ? Number(route.query.size) : 20
  return {
    status: statusOptions.some(option => option.value === status) ? status : '',
    page: Number.isSafeInteger(page) && page > 0 ? page : 1,
    size: [10, 20, 50, 100].includes(size) ? size : 20
  }
}
const query = reactive(readFilters())
watch(() => route.query, () => {
  const filters = readFilters()
  if (query.status === filters.status && query.page === filters.page && query.size === filters.size) return
  Object.assign(query, filters)
  void load()
})

function updateQuery() {
  void router.replace({ query: { ...route.query, status: query.status || undefined, page: query.page > 1 ? String(query.page) : undefined, size: query.size !== 20 ? String(query.size) : undefined } })
  void load()
}

async function load() {
  loading.value = true
  loadError.value = ''
  try {
    const r = await listBookings({
      templeId: auth.templeId,
      status: query.status || undefined,
      page: query.page,
      size: query.size
    })
    list.value = r.list || []
    total.value = r.total || 0
  } catch (error) {
    loadError.value = error instanceof Error ? error.message : '预约列表加载失败'
  } finally {
    loading.value = false
  }
}

function onSearch() {
  query.page = 1
  updateQuery()
}
function onPageChange(p: { page: number; size: number }) {
  query.page = p.page
  query.size = p.size
  updateQuery()
}
function goDetail(id: string) {
  router.push(`/bookings/${id}`)
}

onMounted(load)
</script>

<template>
  <div class="df-page">
    <PageHeader :title='$t("预约管理")' />

    <div class="df-card list-card temple-register">
      <div class="filter-bar ax-quick-filter">
        <el-select v-model="query.status" :placeholder='$t("状态筛选")' :aria-label='$t("状态筛选")' clearable style="width: 160px" @change="onSearch">
          <el-option v-for="s in statusOptions" :key="s.value" :label="$t(s.label)" :value="s.value" />
        </el-select>
        <el-button class="ax-desktop-only" :icon="Search" type="primary" plain @click="onSearch">{{ $t("查询") }}</el-button>
        <el-button class="ax-filter-refresh" :icon="Refresh" :loading="loading" @click="load">{{ $t("刷新") }}</el-button>
      </div>

      <div v-if="loadError" class="ax-page-feedback is-error" role="status">
        <div class="ax-page-feedback__copy">
          <div class="ax-page-feedback__title">{{ $t("预约列表加载失败") }}</div>
          <div class="ax-page-feedback__description">{{ $t(loadError) }}</div>
        </div>
        <el-button :loading="loading" @click="load">{{ $t("重试") }}</el-button>
      </div>

      <div v-if="!loadError" class="desktop-table"><DataTable
        :data="list"
        :loading="loading"
        :total="total"
        :page="query.page"
        :size="query.size"
        row-key="id"
        @change="onPageChange"
      >
        <el-table-column prop="id" :label='$t("预约号")' min-width="150">
          <template #default="{ row }">
            <RecordPreview title="预约详情" :label="row.id" :to="`/bookings/${row.id}`"
              :fields="[['服务', row.serviceName], ['法师', row.masterName], ['预约时间', [row.bookingDate,row.timeSlot].filter(Boolean).join(' ')], ['合同总额', formatMoney(row.totalFee)], ['提交时间', formatDate(row.createdAt)]]">
              <StatusTag :status="row.status" kind="booking" />
            </RecordPreview>
          </template>
        </el-table-column>
        <el-table-column prop="serviceName" :label='$t("服务")' min-width="120" show-overflow-tooltip />
        <el-table-column prop="masterName" :label='$t("法师")' width="100" />
        <el-table-column :label='$t("预约时间")' width="180">
          <template #default="{ row }">
            <div>{{ $t(row.bookingDate) }}</div>
            <div class="muted">{{ $t(row.timeSlot) }}</div>
          </template>
        </el-table-column>
        <el-table-column :label='$t("合同总额")' width="110">
          <template #default="{ row }">
            <span class="price">{{ $t(formatMoney(row.totalFee)) }}</span>
          </template>
        </el-table-column>
        <el-table-column :label='$t("状态")' width="100">
          <template #default="{ row }"><StatusTag :status="row.status" kind="booking" /></template>
        </el-table-column>
        <el-table-column :label='$t("提交时间")' width="160">
          <template #default="{ row }">{{ $t(formatDate(row.createdAt)) }}</template>
        </el-table-column>
        <el-table-column :label='$t("操作")' width="90" fixed="right">
          <template #default="{ row }">
            <el-button link type="primary" size="small" :icon="View" @click="goDetail(row.id)">{{ $t("详情") }}</el-button>
          </template>
        </el-table-column>
      </DataTable></div>

      <MobileTaskList v-if="!loadError" v-model:page="query.page" :items="list" :loading="loading" :total="total" :size="query.size"
        :aria-label='$t("预约任务列表")' empty-text="当前筛选下暂无预约" @change="updateQuery">
        <template #item="{ item }">
          <RouterLink :to="'/bookings/' + item.id" class="mobile-task-card">
            <span class="mobile-task-card__head">
              <strong>{{ $t(item.serviceName || '预约服务') }}</strong>
              <StatusTag :status="item.status" kind="booking" />
            </span>
            <span class="mobile-task-card__meta">{{ $t(item.bookingDate) }} {{ $t(item.timeSlot) }} · {{ item.masterName || $t('待分配法师') }}</span>
            <span class="mobile-task-card__foot"><span>{{ item.id }}</span><b>{{ formatMoney(item.totalFee) }}</b></span>
          </RouterLink>
        </template>
      </MobileTaskList>
    </div>
  </div>
</template>

<style scoped>
.list-card {
  padding: 18px 20px;
}
.filter-bar {
  display: flex;
  gap: 10px;
  margin-bottom: 16px;
}
.muted {
  font-size: var(--type-size-caption);
  color: var(--admin-text-secondary);
}
.price {
  color: var(--admin-primary);
  font-weight: var(--type-weight-semibold);
}
</style>
