<script setup lang="ts">
import RecordPreview from '../../../../../packages/admin-ui/components/RecordPreview.vue'
// 商城订单列表
import { ref, reactive, onMounted, watch } from "vue";
import { useRoute, useRouter } from "vue-router";
import { usePhoneViewport } from '../../../../../packages/admin-ui/phone-viewport'
import PageHeader from "@/components/PageHeader.vue";
import { orderApi, type OrderListParams } from "@/commerce/api/order";
import {
  formatMoney,
  orderStatusLabel,
  orderStatusType,
} from "@/commerce/utils/format";
import type { ShopOrder } from "@/commerce/types";

const phone = usePhoneViewport()
const router = useRouter();
const route = useRoute();
const loading = ref(false);
const loadError = ref("");
const list = ref<ShopOrder[]>([]);
const total = ref(0);

const statusOptions = [
  { value: "pending_payment", label: "待付款" },
  { value: "paid", label: "已付款" },
  { value: "shipped", label: "已发货" },
  { value: "completed", label: "已完成" },
  { value: "cancelled", label: "已取消" },
  { value: "in_return", label: "退货中" },
];

function readFilters() {
  const status = statusOptions.find(option => option.value === route.query.status)?.value || "";
  const page = typeof route.query.page === "string" ? Number(route.query.page) : 1;
  const size = typeof route.query.size === "string" ? Number(route.query.size) : 20;
  return { status, page: Number.isSafeInteger(page) && page > 0 ? page : 1, size: [10, 20, 50, 100].includes(size) ? size : 20 };
}
const query = reactive<OrderListParams>(readFilters());
watch(() => route.query, () => {
  const next = readFilters();
  if (next.status === query.status && next.page === query.page && next.size === query.size) return;
  Object.assign(query, next);
  void loadList();
});

function applyFilters() {
  void router.replace({ query: {
    ...route.query,
    status: query.status || undefined,
    page: query.page && query.page > 1 ? String(query.page) : undefined,
    size: query.size !== 20 ? String(query.size) : undefined,
  } });
  void loadList();
}

async function loadList() {
  loading.value = true;
  loadError.value = "";
  try {
    const res = await orderApi.list(query);
    list.value = res.list || [];
    total.value = res.total || 0;
  } catch (error) {
    loadError.value =
      error instanceof Error ? error.message : "商城订单加载失败";
  } finally {
    loading.value = false;
  }
}

function handleSearch() {
  query.page = 1;
  applyFilters();
}

function handleReset() {
  query.status = "";
  handleSearch();
}

function handlePageChange(p: number) {
  query.page = p;
  applyFilters();
}

function handleSizeChange(s: number) {
  query.size = s;
  handleSearch();
}

onMounted(() => {
  loadList();
});
</script>

<template>
  <div class="page-wrap">
    <PageHeader :title='$t("商城订单")' />

    <div class="df-card filter-bar ax-status-form">
      <el-form inline @submit.prevent="handleSearch">
        <el-form-item :label='phone ? undefined : $t("订单状态")'>
          <el-select
            v-model="query.status" :aria-label='$t("订单状态")' @change="phone && handleSearch()"
            :placeholder='$t("全部状态")'
            clearable
            style="width: 160px"
          >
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
        <div class="ax-page-feedback__title">{{ $t("商城订单加载失败") }}</div>
        <div class="ax-page-feedback__description">{{ $t(loadError) }}</div>
      </div>
      <el-button :loading="loading" @click="loadList">{{ $t("重试") }}</el-button>
    </div>

    <div class="df-card">
      <div class="desktop-table">
        <el-table
          v-loading="loading"
          :data="list"
          style="width: 100%"
          :empty-text='$t("暂无订单")'
        >
          <el-table-column :label='$t("订单号")' prop="orderNo" min-width="200">
            <template #default="{row}">
              <RecordPreview title="订单详情" :label="row.orderNo || row.id" :to="`/commerce/orders/${row.id}`"
                :fields="[['用户 ID', row.userId], ['订单金额', formatMoney(row.payAmount)], ['下单时间', row.createTime], ['备注', row.note]]">
                <el-tag :type="orderStatusType(row.status)">{{ row.isExperience ? $t('体验 · ') : '' }}{{ $t(orderStatusLabel(row.status)) }}</el-tag>
              </RecordPreview>
            </template>
          </el-table-column>
          <el-table-column :label='$t("用户 ID")' prop="userId" width="160" />
          <el-table-column :label='$t("订单金额")' width="130">
            <template #default="{ row }">
              <span class="price">{{ $t(formatMoney(row.payAmount)) }}</span>
            </template>
          </el-table-column>
          <el-table-column :label='$t("状态")' width="110">
            <template #default="{ row }">
              <el-tag
                :type="orderStatusType(row.status)"
                effect="light"
                round
                size="small"
              >
                {{ $t((row.isExperience ? $t("体验 · ") : ""))
                }}{{ $t(orderStatusLabel(row.status)) }}
              </el-tag>
            </template>
          </el-table-column>
          <el-table-column
            :label='$t("备注")'
            prop="note"
            min-width="180"
            show-overflow-tooltip
          />
          <el-table-column :label='$t("下单时间")' prop="createTime" width="180" />
          <el-table-column :label='$t("操作")' width="120" fixed="right">
            <template #default="{ row }">
              <el-button
                text
                type="primary"
                size="small"
                @click="router.push(`/commerce/orders/${row.id}`)"
                >{{ $t("详情") }}</el-button
              >
            </template>
          </el-table-column>
        </el-table>
      </div>

      <div class="mobile-task-list" :aria-label='$t("商城订单列表")'>
        <button
          v-for="item in list"
          :key="item.id"
          class="mobile-task-card"
          type="button"
          @click="router.push(`/commerce/orders/${item.id}`)"
        >
          <span class="mobile-task-card__head">
            <strong>{{ $t(item.orderNo) }}</strong>
            <el-tag
              :type="orderStatusType(item.status)"
              effect="light"
              round
              size="small"
              >{{ $t(orderStatusLabel(item.status)) }}</el-tag
            >
          </span>
          <span class="mobile-task-card__meta"
            >{{ $t("用户 ") }}{{ $t(item.userId) }} · {{ $t(item.createTime) }}</span
          >
          <span class="mobile-task-card__foot"
            ><span>{{ item.note }}</span
            ><b>{{ $t(formatMoney(item.payAmount)) }}</b></span
          >
        </button>
        <div
          v-if="!loading && !list.length && !loadError"
          class="mobile-task-empty"
        >{{ $t(" 当前筛选下暂无商城订单 ") }}</div>
        <div v-if="total > (query.size || 20)" class="mobile-task-pager">
          <el-button
            :disabled="(query.page || 1) <= 1"
            @click="handlePageChange((query.page || 1) - 1)"
            >{{ $t("上一页") }}</el-button
          >
          <span>{{ $t("第 ") }}{{ $t((query.page || 1)) }}{{ $t(" 页") }}</span>
          <el-button
            :disabled="(query.page || 1) * (query.size || 20) >= total"
            @click="handlePageChange((query.page || 1) + 1)"
            >{{ $t("下一页") }}</el-button
          >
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
  .filter-bar {
    padding: 12px;
  }
}
</style>
