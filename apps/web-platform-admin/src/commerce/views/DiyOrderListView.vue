<script setup lang="ts">
// DIY 订单列表
import { ref, reactive, onMounted } from 'vue'
import { useRouter } from 'vue-router'
import { usePhoneViewport } from '../../../../../packages/admin-ui/phone-viewport'
import PageHeader from '@/components/PageHeader.vue'
import { diyOrderApi, type DiyOrderListParams } from '@/commerce/api/diyOrder'
import { formatMoney , diyOrderStatusLabel, diyOrderStatusType } from '@/commerce/utils/format'
import type { DiyOrder } from '@/commerce/types'

const phone = usePhoneViewport()
const router = useRouter()
const loading = ref(false)
const loadError = ref('')
const list = ref<DiyOrder[]>([])
const total = ref(0)

const query = reactive<DiyOrderListParams>({
  status: '',
  page: 1,
  size: 20
})

const statusOptions = [
  { value: 'pending_review', label: '待审核' },
  { value: 'in_making', label: '制作中' },
  { value: 'awaiting_blessing', label: '待加持' },
  { value: 'blessing_in_progress', label: '加持中' },
  { value: 'blessing_completed', label: '加持完成' },
  { value: 'awaiting_shipment', label: '待发货' },
  { value: 'shipped', label: '已发货' },
  { value: 'completed', label: '已完成' },
  { value: 'cancelled', label: '已取消' },
  { value: 'in_return', label: '退换中' }
]

async function loadList() {
  loading.value = true
  loadError.value = ''
  try {
    const res = await diyOrderApi.list(query)
    list.value = res.list || []
    total.value = res.total || 0
  } catch (error) {
    loadError.value = error instanceof Error ? error.message : 'DIY 订单加载失败'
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
    <PageHeader :title='$t("DIY 订单")' :subtitle='$t("管理手串 DIY 订单、审核与发货")' />

    <div class="df-card filter-bar ax-status-form">
      <el-form inline @submit.prevent="handleSearch">
        <el-form-item :label='phone ? undefined : $t("订单状态")'>
          <el-select v-model="query.status" :aria-label='$t("订单状态")' @change="phone && handleSearch()" :placeholder='$t("全部状态")' clearable style="width: 160px">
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
        <div class="ax-page-feedback__title">{{ $t("DIY 订单加载失败") }}</div>
        <div class="ax-page-feedback__description">{{ $t(loadError) }}</div>
      </div>
      <el-button :loading="loading" @click="loadList">{{ $t("重试") }}</el-button>
    </div>

    <div class="df-card">
      <div class="desktop-table"><el-table v-loading="loading" :data="list" style="width: 100%" :empty-text='$t("暂无 DIY 订单")'>
        <el-table-column :label='$t("订单号")' prop="orderNo" width="200" />
        <el-table-column :label='$t("用户 ID")' prop="userId" width="160" />
        <el-table-column :label='$t("设计 ID")' prop="designId" width="100" />
        <el-table-column :label='$t("材料费")' width="120">
          <template #default="{ row }">{{ $t(formatMoney(row.materialFee)) }}</template>
        </el-table-column>
        <el-table-column :label='$t("加持费")' width="120">
          <template #default="{ row }">{{ $t(formatMoney(row.blessFee)) }}</template>
        </el-table-column>
        <el-table-column :label='$t("合计")' width="130">
          <template #default="{ row }">
            <span class="price">{{ $t(formatMoney(row.totalFee)) }}</span>
          </template>
        </el-table-column>
        <el-table-column :label='$t("状态")' width="120">
          <template #default="{ row }">
            <el-tag :type="diyOrderStatusType(row.status)" effect="light">{{ $t(diyOrderStatusLabel(row.status)) }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column :label='$t("下单时间")' prop="createTime" width="180" />
        <el-table-column :label='$t("操作")' width="120" fixed="right">
          <template #default="{ row }">
            <el-button text type="primary" size="small" @click="router.push(`/commerce/diy-orders/${row.id}`)">{{ $t("详情") }}</el-button>
          </template>
        </el-table-column>
      </el-table></div>

      <div class="mobile-task-list" :aria-label='$t("DIY 订单列表")'>
        <button v-for="item in list" :key="item.id" class="mobile-task-card" type="button" @click="router.push(`/commerce/diy-orders/${item.id}`)">
          <span class="mobile-task-card__head">
            <strong>{{ $t(item.orderNo) }}</strong>
            <el-tag :type="diyOrderStatusType(item.status)" effect="light" round size="small">{{ $t(diyOrderStatusLabel(item.status)) }}</el-tag>
          </span>
          <span class="mobile-task-card__meta">{{ $t("设计 ") }}{{ $t(item.designId) }} · {{ $t(item.createTime) }}</span>
          <span class="mobile-task-card__foot"><span>{{ $t("材料 ") }}{{ $t(formatMoney(item.materialFee)) }}{{ $t(" · 加持 ") }}{{ $t(formatMoney(item.blessFee)) }}</span><b>{{ $t(formatMoney(item.totalFee)) }}</b></span>
        </button>
        <div v-if="!loading && !list.length && !loadError" class="mobile-task-empty">{{ $t("当前筛选下暂无 DIY 订单") }}</div>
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
