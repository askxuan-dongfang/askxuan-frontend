<template>
  <div class="dfx-page">
    <PageHeader :title="$t('法师结算')" :subtitle="$t(split ? '法师结算单查询与确认' : '法师结算单与提现记录')">
      <template #actions>
        <router-link v-if="split" to="/finance/reconcile?applicantType=master">{{ $t('法师提现记录') }}</router-link>
        <el-button :icon="Refresh" @click="loadData">{{ $t("刷新") }}</el-button>
      </template>
    </PageHeader>

    <div v-if="loadError" class="ax-page-feedback is-error" role="alert">
      <div class="ax-page-feedback__copy"><div class="ax-page-feedback__title">{{ $t((activeTab === 'settlement' ? $t('法师结算单加载失败') : $t('法师提现记录加载失败'))) }}</div><div class="ax-page-feedback__description">{{ $t("当前结果不是业务零值，请重新加载。") }}</div></div>
      <el-button :loading="loading" @click="loadData">{{ $t("重新加载") }}</el-button>
    </div>

    <div class="dfx-card table-wrap">
      <el-tabs :class="{ 'single-finance-view': split }" v-model="activeTab" @tab-change="loadData">
        <el-tab-pane :label='$t("结算单")' name="settlement">
          <div class="filter-bar">
            <el-select v-model="sQuery.status" :placeholder='$t("状态")' clearable style="width: 140px" @change="loadData">
              <el-option :label='$t("待确认")' value="pending" />
              <el-option :label='$t("已确认")' value="confirmed" />
              <el-option :label='$t("已付款")' value="paid" />
            </el-select>
          </div>
          <DataTable class="desktop-table" :data="sList" :loading="loading" :total="sTotal" v-model:page="sQuery.page" v-model:size="sQuery.size" @change="loadData">
            <el-table-column :label='$t("结算单号")' prop="settlementNo" width="180" />
            <el-table-column :label='$t("法师")' min-width="150">
              <template #default="{ row }">
                <div>{{ $t(row.targetName) }}</div>
                <div class="muted">{{ $t(row.targetId) }}</div>
              </template>
            </el-table-column>
            <el-table-column :label='$t("结算周期")' width="200">
              <template #default="{ row }">{{ $t(row.periodStart) }} ~ {{ $t(row.periodEnd) }}</template>
            </el-table-column>
            <el-table-column :label='$t("订单数")' prop="orderCount" width="90" align="center" />
            <el-table-column :label='$t("总金额")' width="130" align="right">
              <template #default="{ row }">{{ $t(formatMoney(row.totalAmount)) }}</template>
            </el-table-column>
            <el-table-column :label='$t("抽成")' width="110" align="right">
              <template #default="{ row }">{{ $t(formatMoney(row.commissionAmount)) }}</template>
            </el-table-column>
            <el-table-column :label='$t("应结")' width="130" align="right">
              <template #default="{ row }"><span class="amount">{{ $t(formatMoney(row.settleAmount)) }}</span></template>
            </el-table-column>
            <el-table-column :label='$t("状态")' width="110">
              <template #default="{ row }"><StatusTag :status="row.status" /></template>
            </el-table-column>
            <el-table-column :label='$t("操作")' width="120" fixed="right">
              <template #default="{ row }">
                <el-button v-if="row.status === 'pending'" link type="success" :disabled="!canWrite || loading || loadError" @click="confirmSettle(row)">{{ $t("确认") }}</el-button>
                <span v-else class="muted">-</span>
              </template>
            </el-table-column>
          </DataTable>
          <MobileTaskList v-model:page="sQuery.page" :items="sList" :loading="loading" :total="sTotal" :size="sQuery.size" @change="loadData">
            <template #item="{ item: row }">
              <article class="mobile-task-card">
                <div class="mobile-task-card__head"><strong>{{ $t((row.targetName || row.targetId)) }}</strong><StatusTag :status="row.status" /></div>
                <div class="mobile-task-card__meta">{{ $t(row.settlementNo) }} · {{ $t(row.periodStart) }}{{ $t(" 至 ") }}{{ $t(row.periodEnd) }}</div>
                <div class="mobile-task-card__meta">{{ $t(row.orderCount) }}{{ $t(" 单 · 总额 ") }}{{ $t(formatMoney(row.totalAmount)) }}{{ $t(" · 抽成 ") }}{{ $t(formatMoney(row.commissionAmount)) }}</div>
                <div class="mobile-task-card__foot"><span>{{ $t("应结 ") }}<b>{{ $t(formatMoney(row.settleAmount)) }}</b></span><el-button v-if="row.status === 'pending'" type="primary" :disabled="!canWrite || loading || loadError" @click="confirmSettle(row)">{{ $t("确认结算") }}</el-button><b v-else>{{ $t("已处理") }}</b></div>
              </article>
            </template>
          </MobileTaskList>
        </el-tab-pane>

        <el-tab-pane :label='$t("提现记录")' name="withdrawal" v-if="!split">
          <div class="filter-bar">
            <el-select v-model="wQuery.status" :placeholder='$t("状态")' clearable style="width: 160px" @change="loadData">
              <el-option :label='$t("待审核")' value="pending" />
              <el-option :label='$t("已通过")' value="approved" />
              <el-option :label='$t("处理中")' value="processing" />
              <el-option :label='$t("成功")' value="success" />
              <el-option :label='$t("失败")' value="failed" />
              <el-option :label='$t("已驳回")' value="rejected" />
            </el-select>
          </div>
          <DataTable class="desktop-table" :data="wList" :loading="loading" :total="wTotal" v-model:page="wQuery.page" v-model:size="wQuery.size" @change="loadData">
            <el-table-column :label='$t("提现单号")' prop="withdrawalNo" width="180" />
            <el-table-column :label='$t("申请人")' prop="applicantId" width="120" />
            <el-table-column :label='$t("金额")' width="130" align="right">
              <template #default="{ row }"><span class="amount">{{ $t(formatMoney(row.amount)) }}</span></template>
            </el-table-column>
            <el-table-column :label='$t("银行卡")' width="180">
              <template #default="{ row }">{{ $t(maskBankCard(row.bankCard)) }}</template>
            </el-table-column>
            <el-table-column :label='$t("状态")' width="110">
              <template #default="{ row }"><StatusTag :status="row.status" /></template>
            </el-table-column>
            <el-table-column :label='$t("申请时间")' width="170">
              <template #default="{ row }">{{ $t(formatDate(row.createTime)) }}</template>
            </el-table-column>
          </DataTable>
          <MobileTaskList v-model:page="wQuery.page" :items="wList" :loading="loading" :total="wTotal" :size="wQuery.size" @change="loadData">
            <template #item="{ item: row }">
              <article class="mobile-task-card">
                <div class="mobile-task-card__head"><strong>{{ $t(row.withdrawalNo) }}</strong><StatusTag :status="row.status" /></div>
                <div class="mobile-task-card__meta">{{ $t("申请人 ") }}{{ $t(row.applicantId) }} · {{ $t(maskBankCard(row.bankCard)) }}</div>
                <div class="mobile-task-card__foot"><span>{{ $t(formatDate(row.createTime)) }}</span><b>{{ $t(formatMoney(row.amount)) }}</b></div>
              </article>
            </template>
          </MobileTaskList>
        </el-tab-pane>
      </el-tabs>
    </div>
  </div>
</template>

<script setup lang="ts">
import { useAuthStore } from '@/stores/auth'
import { hasPlatformPermission } from '@/router/access'
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'

import { ref, reactive, computed, onMounted } from 'vue'
import { Refresh } from '@element-plus/icons-vue'

import PageHeader from '@/components/PageHeader.vue'
import DataTable from '@/components/DataTable.vue'
import MobileTaskList from '@/components/MobileTaskList.vue'
import StatusTag from '@/components/StatusTag.vue'
import { getSettlements, confirmSettlement, getWithdrawals } from '@/api/finance'
import { formatDate, formatMoney, maskBankCard } from '@/utils/format'
import type { Settlement, Withdrawal } from '@/types'

const auth=useAuthStore()
const split = computed(() => auth.roles.includes('platform_super'))
const canWrite=computed(()=>hasPlatformPermission(auth.roles,auth.access,'platform.finance.write',['platform_super']))

const activeTab = ref('settlement')
const loading = ref(false)
const loadError = ref(false)

const sQuery = reactive({ status: '', settleType: 'master', page: 1, size: 20 })
const sList = ref<Settlement[]>([])
const sTotal = ref(0)

const wQuery = reactive({ applicantType: 'master', status: '', page: 1, size: 20 })
const wList = ref<Withdrawal[]>([])
const wTotal = ref(0)

async function loadData() {
  loading.value = true
  loadError.value = false
  try {
    if (activeTab.value === 'settlement') {
      const res = await getSettlements(sQuery)
      sList.value = res.list || []
      sTotal.value = res.total || 0
    } else {
      const res = await getWithdrawals(wQuery)
      wList.value = res.list || []
      wTotal.value = res.total || 0
    }
  } catch {
    loadError.value = true
  } finally {
    loading.value = false
  }
}

async function confirmSettle(row: Settlement) {
  if (!canWrite.value || loading.value || loadError.value) return
  await ElMessageBox.confirm((uiText("确认结算单「") + String(row.settlementNo) + uiText("」？")), uiText('确认结算'), { type: 'warning' })
  await confirmSettlement(row.id)
  ElMessage.success(uiText('结算单已确认'))
  loadData()
}

onMounted(loadData)
</script>

<style scoped>
.table-wrap {
  padding: 16px;
}
.filter-bar {
  margin-bottom: 12px;
}
.amount {
  color: var(--color-accent);
  font-weight: var(--type-weight-semibold);
}
.muted {
  color: var(--color-text-tertiary);
  font-size: var(--type-size-caption);
}
</style>

<style scoped>
.single-finance-view > :deep(.el-tabs__header) { display: none; }
</style>
