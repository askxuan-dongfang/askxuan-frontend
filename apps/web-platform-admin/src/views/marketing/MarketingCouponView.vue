<template>
  <div class="dfx-page">
    <PageHeader :title="$t($route.meta.platformTitle || '优惠券管理')" :subtitle='$t("优惠券发放与状态管理")'>
      <template #actions>
        <el-button type="primary" :icon="Plus" @click="openCreate">{{ $t("新建优惠券") }}</el-button>
        <el-button :icon="Refresh" @click="loadData">{{ $t("刷新") }}</el-button>
      </template>
    </PageHeader>

    <div class="dfx-card filter-bar">
      <el-select v-model="query.type" :placeholder='$t("券类型")' clearable style="width: 150px" @change="onSearch">
        <el-option v-for="o in couponTypes" :key="o.value" :label="$t(o.label)" :value="o.value" />
      </el-select>
      <el-select v-model="query.status" :placeholder='$t("状态")' clearable style="width: 140px" @change="onSearch">
        <el-option :label='$t("启用")' value="enabled" />
        <el-option :label='$t("禁用")' value="disabled" />
      </el-select>
    </div>

    <div class="dfx-card table-wrap">
      <DataTable :data="list" :loading="loading" :total="total" v-model:page="query.page" v-model:size="query.size" @change="loadData">
        <el-table-column :label='$t("券名称")' prop="name" min-width="160" />
        <el-table-column :label='$t("券号")' prop="couponNo" width="160" />
        <el-table-column :label='$t("类型")' width="110">
          <template #default="{ row }">{{ $t(typeText(row.type)) }}</template>
        </el-table-column>
        <el-table-column :label='$t("面值/折扣")' width="120" align="right">
          <template #default="{ row }">
            <span class="amount">{{ $t((row.type === 'discount' ? ($t("") + String(row.value) + $t("折")) : ($t("¥") + String(row.value) + $t("")))) }}</span>
          </template>
        </el-table-column>
        <el-table-column :label='$t("门槛")' width="100" align="right">
          <template #default="{ row }">{{ $t((row.minAmount ? ($t("满") + String(row.minAmount) + $t("")) : $t('无门槛'))) }}</template>
        </el-table-column>
        <el-table-column :label='$t("领取情况")' width="130">
          <template #default="{ row }">
            <el-progress :percentage="progress(row)" :stroke-width="8" :status="progress(row) >= 100 ? 'success' : ''" />
            <div class="muted">{{ $t(row.receivedCount) }} / {{ $t(row.totalCount) }}</div>
          </template>
        </el-table-column>
        <el-table-column :label='$t("有效期")' width="200">
          <template #default="{ row }">{{ $t(row.startTime) }} ~ {{ $t(row.endTime) }}</template>
        </el-table-column>
        <el-table-column :label='$t("状态")' width="100">
          <template #default="{ row }"><StatusTag :status="row.status" /></template>
        </el-table-column>
        <el-table-column :label='$t("操作")' width="170" fixed="right">
          <template #default="{ row }">
            <el-button link type="primary" @click="openEdit(row)">{{ $t("编辑") }}</el-button>
            <el-button link :type="row.status === 'enabled' ? 'warning' : 'success'" @click="toggle(row)">
              {{ $t((row.status === 'enabled' ? $t('禁用') : $t('启用'))) }}
            </el-button>
          </template>
        </el-table-column>
      </DataTable>
    </div>

    <el-dialog v-model="dialog.visible" :title="$t((dialog.isEdit ? $t('编辑优惠券') : $t('新建优惠券')))" width="540px" append-to-body>
      <el-form :model="dialog.form" label-width="100px">
        <el-form-item :label='$t("券名称")'>
          <el-input v-model="dialog.form.name" :placeholder='$t("请输入券名称")' />
        </el-form-item>
        <el-form-item :label='$t("券类型")'>
          <el-select v-model="dialog.form.type" style="width: 100%">
            <el-option v-for="o in couponTypes" :key="o.value" :label="$t(o.label)" :value="o.value" />
          </el-select>
        </el-form-item>
        <el-form-item :label="$t((dialog.form.type === 'discount' ? $t('折扣（1-10）') : $t('面值（元）')))">
          <el-input-number v-model="dialog.form.value" :min="0" :precision="2" controls-position="right" style="width: 100%" />
        </el-form-item>
        <el-form-item :label='$t("使用门槛")'>
          <el-input-number v-model="dialog.form.minAmount" :min="0" :precision="2" controls-position="right" style="width: 100%" :placeholder='$t("0 表示无门槛")' />
        </el-form-item>
        <el-form-item :label='$t("发放总量")'>
          <el-input-number v-model="dialog.form.totalCount" :min="0" controls-position="right" style="width: 100%" />
        </el-form-item>
        <el-form-item :label='$t("有效期")'>
          <el-date-picker v-model="dialog.dateRange" type="datetimerange" range-separator="至" start-placeholder="开始" end-placeholder="结束" value-format="YYYY-MM-DD HH:mm:ss" style="width: 100%" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialog.visible = false" data-quiet-action="cancel">{{ $t("取消") }}</el-button>
        <el-button type="primary" :loading="dialog.loading" @click="submit">{{ $t("确认") }}</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'

import { ref, reactive, onMounted } from 'vue'
import { Plus, Refresh } from '@element-plus/icons-vue'

import PageHeader from '@/components/PageHeader.vue'
import DataTable from '@/components/DataTable.vue'
import StatusTag from '@/components/StatusTag.vue'
import { getCoupons, createCoupon, updateCoupon } from '@/api/marketing'
import type { Coupon } from '@/types'

const couponTypes = [
  { label: '满减券', value: 'full_reduce' },
  { label: '折扣券', value: 'discount' },
  { label: '新人券', value: 'new_user' },
  { label: '品类券', value: 'category' }
]

const loading = ref(false)
const list = ref<Coupon[]>([])
const total = ref(0)
const query = reactive({ type: '', status: '', page: 1, size: 20 })

const dialog = reactive({
  visible: false,
  loading: false,
  isEdit: false,
  editId: 0,
  form: { name: '', type: 'full_reduce', value: 0, minAmount: 0, totalCount: 100 },
  dateRange: null as [string, string] | null
})

function typeText(t: string) {
  return couponTypes.find((o) => o.value === t)?.label || t
}

function progress(row: Coupon) {
  if (!row.totalCount) return 0
  return Math.min(100, Math.round((row.receivedCount / row.totalCount) * 100))
}

async function loadData() {
  loading.value = true
  try {
    const res = await getCoupons(query)
    list.value = res.list || []
    total.value = res.total || 0
  } finally {
    loading.value = false
  }
}

function onSearch() {
  query.page = 1
  loadData()
}

function openCreate() {
  dialog.isEdit = false
  dialog.editId = 0
  dialog.form = { name: '', type: 'full_reduce', value: 0, minAmount: 0, totalCount: 100 }
  dialog.dateRange = null
  dialog.visible = true
}

function openEdit(row: Coupon) {
  dialog.isEdit = true
  dialog.editId = row.id
  dialog.form = { name: row.name, type: row.type, value: row.value, minAmount: row.minAmount, totalCount: row.totalCount }
  dialog.dateRange = [row.startTime, row.endTime]
  dialog.visible = true
}

async function submit() {
  if (!dialog.form.name || !dialog.dateRange) {
    ElMessage.warning(uiText('请填写完整信息'))
    return
  }
  dialog.loading = true
  try {
    const payload = { ...dialog.form, startTime: dialog.dateRange[0], endTime: dialog.dateRange[1] }
    if (dialog.isEdit) await updateCoupon(dialog.editId, payload)
    else await createCoupon(payload)
    ElMessage.success((dialog.isEdit ? uiText('已更新') : uiText('已创建')))
    dialog.visible = false
    loadData()
  } finally {
    dialog.loading = false
  }
}

async function toggle(row: Coupon) {
  const status = row.status === 'enabled' ? 'disabled' : 'enabled'
  try {
    await ElMessageBox.confirm((uiText("确认") + String((status === 'enabled' ? uiText('启用') : uiText('禁用'))) + uiText("优惠券「") + String(row.name) + uiText("」？")), uiText('更改优惠券状态'), {
      type: 'warning', confirmButtonText: uiText('确认更改'), cancelButtonText: uiText('取消')
    })
  } catch {
    return
  }
  await updateCoupon(row.id, { status })
  ElMessage.success(uiText('状态已更新'))
  loadData()
}

onMounted(loadData)
</script>

<style scoped>
.filter-bar {
  display: flex;
  gap: 12px;
  padding: 16px;
  margin-bottom: 16px;
}
.table-wrap {
  padding: 16px;
}
.amount {
  color: var(--color-accent);
  font-weight: var(--type-weight-semibold);
}
.muted {
  color: var(--color-text-tertiary);
  font-size: var(--type-size-caption);
  margin-top: 4px;
}
</style>
