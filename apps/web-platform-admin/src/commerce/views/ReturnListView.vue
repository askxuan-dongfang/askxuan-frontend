<script setup lang="ts">
// 退货列表
import { ref, reactive, onMounted } from 'vue'
import { useRouter } from 'vue-router'
import { usePhoneViewport } from '../../../../../packages/admin-ui/phone-viewport'
import PageHeader from '@/components/PageHeader.vue'
import { orderApi, type ReturnListParams } from '@/commerce/api/order'
import { formatMoney, formatDateTime, returnStatusLabel, returnStatusType } from '@/commerce/utils/format'
import type { ReturnOrder } from '@/commerce/types'

const phone = usePhoneViewport()
const router = useRouter()
const loading = ref(false)
const loadError = ref('')
const list = ref<ReturnOrder[]>([])
const total = ref(0)

const query = reactive<ReturnListParams>({
  status: '',
  page: 1,
  size: 20
})

const statusOptions = [
  { value: 'pending_review', label: '待审核' },
  { value: 'approved', label: '已通过' },
  { value: 'return_shipping', label: '退货运输中' },
  { value: 'return_received', label: '已收货' },
  { value: 'refunding', label: '退款中' },
  { value: 'completed', label: '已完成' },
  { value: 'rejected', label: '已拒绝' }
]

async function loadList() {
  loading.value = true
  loadError.value = ''
  try {
    const res = await orderApi.returnList(query)
    list.value = res.list || []
    total.value = res.total || 0
  } catch (error) {
    loadError.value = error instanceof Error ? error.message : '退货列表加载失败'
  } finally {
    loading.value = false
  }
}

function handleSearch() {
  query.page = 1
  loadList()
}

function handleReset() {
  query.status = ''
  query.page = 1
  loadList()
}

function handlePageChange(p: number) {
  query.page = p
  loadList()
}

function handleSizeChange(s: number) {
  query.size = s
  query.page = 1
  loadList()
}

onMounted(() => {
  loadList()
})
</script>

<template>
  <div class="page-wrap">
    <PageHeader :title="$t($route.meta.platformTitle || '退货列表')" :subtitle='$t("管理商品退货 / 换货申请")' />

    <div class="df-card filter-bar ax-status-form">
      <el-form inline @submit.prevent="handleSearch">
        <el-form-item :label='phone ? undefined : $t("退货状态")'>
          <el-select v-model="query.status" :aria-label='$t("退货状态")' @change="phone && handleSearch()" :placeholder='$t("全部状态")' clearable style="width: 160px">
            <el-option
              v-for="s in statusOptions"
              :key="s.value"
              :label="$t(s.label)"
              :value="s.value"
            />
          </el-select>
        </el-form-item>
        <el-form-item class="ax-desktop-only">
          <el-button type="primary" @click="handleSearch">{{ $t("查询") }}</el-button>
          <el-button @click="handleReset">{{ $t("重置") }}</el-button>
        </el-form-item>
      </el-form>
    </div>

    <div v-if="loadError" class="ax-page-feedback is-error" role="status">
      <div class="ax-page-feedback__copy">
        <div class="ax-page-feedback__title">{{ $t("退货列表加载失败") }}</div>
        <div class="ax-page-feedback__description">{{ $t(loadError) }}</div>
      </div>
      <el-button :loading="loading" @click="loadList">{{ $t("重试") }}</el-button>
    </div>

    <div class="df-card">
      <div class="desktop-table"><el-table v-loading="loading" :data="list" style="width: 100%" :empty-text='$t("暂无退货单")'>
        <el-table-column :label='$t("退货单号")' prop="returnNo" width="200" />
        <el-table-column :label='$t("原订单 ID")' prop="orderId" width="120" />
        <el-table-column :label='$t("类型")' width="100">
          <template #default="{ row }">
            <el-tag size="small" :type="row.type === 'exchange' ? 'warning' : 'info'">
              {{ $t((row.type === 'exchange' ? $t('换货') : $t('退货'))) }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column :label='$t("退款金额")' width="130">
          <template #default="{ row }">
            <span class="price">{{ $t(formatMoney(row.refundAmount)) }}</span>
          </template>
        </el-table-column>
        <el-table-column :label='$t("状态")' width="120">
          <template #default="{ row }">
            <el-tag :type="returnStatusType(row.status)" effect="light" round size="small">
              {{ $t(returnStatusLabel(row.status)) }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column :label='$t("原因")' prop="reason" min-width="200" show-overflow-tooltip />
        <el-table-column :label='$t("申请时间")' width="180">
          <template #default="{ row }">{{ $t(formatDateTime(row.createTime)) }}</template>
        </el-table-column>
        <el-table-column :label='$t("操作")' width="120" fixed="right">
          <template #default="{ row }">
            <el-button text type="primary" size="small" @click="router.push(`/commerce/returns/${row.id}`)">{{ $t("详情") }}</el-button>
          </template>
        </el-table-column>
      </el-table></div>

      <div class="mobile-task-list" :aria-label='$t("售后任务列表")'>
        <button v-for="item in list" :key="item.id" class="mobile-task-card" type="button" @click="router.push(`/commerce/returns/${item.id}`)">
          <span class="mobile-task-card__head">
            <strong>{{ $t(item.returnNo) }}</strong>
            <el-tag :type="returnStatusType(item.status)" effect="light" round size="small">{{ $t(returnStatusLabel(item.status)) }}</el-tag>
          </span>
          <span class="mobile-task-card__meta">{{ $t((item.type === 'exchange' ? $t('换货') : $t('退货'))) }} · {{ $t(formatDateTime(item.createTime)) }}</span>
          <span class="mobile-task-card__foot"><span>{{ $t((item.reason || $t('未填写原因'))) }}</span><b>{{ $t(formatMoney(item.refundAmount)) }}</b></span>
        </button>
        <div v-if="!loading && !list.length && !loadError" class="mobile-task-empty">{{ $t("当前筛选下暂无售后任务") }}</div>
        <div v-if="total > (query.size || 20)" class="mobile-task-pager">
          <el-button :disabled="(query.page || 1) <= 1" @click="handlePageChange((query.page || 1) - 1)">{{ $t("上一页") }}</el-button>
          <span>{{ $t("第 ") }}{{ $t((query.page || 1)) }}{{ $t(" 页") }}</span>
          <el-button :disabled="(query.page || 1) * (query.size || 20) >= total" @click="handlePageChange((query.page || 1) + 1)">{{ $t("下一页") }}</el-button>
        </div>
      </div>

      <div v-if="total > 0 || (query.page || 1) > 1" class="pager desktop-table">
        <el-pagination
          v-model:current-page="query.page"
          v-model:page-size="query.size"
          :total="total"
          :page-sizes="[10, 20, 50, 100]"
          layout="total, sizes, prev, pager, next, jumper"
          background
          @current-change="handlePageChange"
          @size-change="handleSizeChange"
        />
      </div>
    </div>
  </div>
</template>

<style scoped>
.filter-bar {
  padding: 16px 24px;
  margin-bottom: 16px;
}
.filter-bar :deep(.el-form-item) {
  margin-bottom: 0;
}
.pager {
  padding: 16px 24px;
  display: flex;
  justify-content: flex-end;
}
.price {
  color: var(--primary);
  font-weight: var(--type-weight-semibold);
}
@media (max-width: 767px) {
  .filter-bar { padding: 12px; }
}
</style>
