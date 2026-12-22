<script setup lang="ts">
import { ElMessage } from '@/i18n'
import { t as uiText } from '../../../../packages/localization/language'
import CatalogTranslationButton from '../../../../packages/admin-ui/components/CatalogTranslationButton.vue'
import { catalogTranslations } from '@/api/catalogTranslations'
import { useAuthStore } from '@/stores/auth'

import { ref, reactive, onMounted, computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { type FormInstance, type FormRules } from 'element-plus'
import { ArrowLeft, Check, Plus, Delete } from '@element-plus/icons-vue'
import PageHeader from '@/components/PageHeader.vue'
import { listServiceTypes, listServices, getServiceDetail, createService, updateService } from '@/api/service'
import { listIntentions, type IntentionOption } from '@/api/taxonomy'
import type { ServiceTypeOption, TempleService, TempleServiceSlot } from '@/types'

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()

const serviceId = computed(() => (route.params.id as string) || '')
const isEdit = computed(() => !!serviceId.value)

const formRef = ref<FormInstance>()
const loading = ref(false)
const saving = ref(false)

const form = reactive({
  serviceCode: '',
  price: 0,
  timeSlots: [] as string[],
	slots: [] as TempleServiceSlot[],
  intentMode: 'inherit' as 'inherit' | 'custom',
  intentTags: [] as string[]
})

const rules: FormRules = {
  serviceCode: [{ required: true, message: '请选择服务类型', trigger: 'change' }],
  price: [{ required: true, type: 'number', min: 0, message: '请输入有效价格', trigger: 'blur' }]
}

const intentOptions = ref<IntentionOption[]>([])
const serviceTypeOptions = ref<ServiceTypeOption[]>([])
const enabledServiceCodes = ref<Set<string>>(new Set())

function selectServiceType(item: ServiceTypeOption) {
  if (isEdit.value || enabledServiceCodes.value.has(item.code)) return
  form.serviceCode = item.code
}

async function loadServiceTypes() {
  const [catalog, enabled] = await Promise.all([listServiceTypes(), listServices()])
  serviceTypeOptions.value = catalog.list || []
  enabledServiceCodes.value = new Set((enabled.list || []).map((item) => item.serviceCode))
}

async function loadService() {
  if (!serviceId.value) return
  loading.value = true
  try {
    const s: TempleService = await getServiceDetail(Number(serviceId.value))
    form.serviceCode = s.serviceCode
    form.price = s.price
    form.timeSlots = s.timeSlots || []
		form.slots = s.slots?.length ? s.slots.map((slot) => ({ ...slot })) : (s.timeSlots || []).map((range, index) => {
			const [startTime, endTime] = range.split('-')
			return { code: `slot_${String(index + 1).padStart(2, '0')}`, label: range, startTime, endTime, capacity: 10, status: 'enabled', sort: index + 1 }
		})
    form.intentTags = s.intentTags || []
    form.intentMode = s.intentMode || 'custom'
  } finally {
    loading.value = false
  }
}

async function handleSubmit() {
  if (!formRef.value) return
  await formRef.value.validate(async (valid) => {
    if (!valid) return
    saving.value = true
    try {
      const slots = form.slots.map((slot, index) => ({ ...slot, sort: index + 1 }))
      const data = {
        price: form.price,
        timeSlots: slots.map((slot) => `${slot.startTime}-${slot.endTime}`),
        slots,
        intentMode: form.intentMode,
        intentTags: form.intentMode === 'custom' ? form.intentTags : undefined
      }
      const saved = isEdit.value
        ? await updateService(Number(serviceId.value), data)
        : await createService({ serviceCode: form.serviceCode, ...data })
      ElMessage.success(uiText(isEdit.value ? '服务已更新' : '服务已创建'))
      catalogTranslations.queueAfterSave('temple-service', saved.id)
      router.push('/services')
    } finally {
      saving.value = false
    }
  })
}

function addSlot() {
	let index = form.slots.length + 1
	while (form.slots.some(slot => slot.code === `slot_${String(index).padStart(2, '0')}`)) index++
	form.slots.push({ code: `slot_${String(index).padStart(2, '0')}`, label: `时段${index}`, startTime: '09:00', endTime: '10:00', capacity: 10, status: 'enabled', sort: index })
}

function removeSlot(index: number) {
	form.slots.splice(index, 1)
}

onMounted(async () => {
  await Promise.all([
    loadServiceTypes(),
    listIntentions().then((items) => { intentOptions.value = items })
  ])
  await loadService()
})
</script>

<template>
  <div class="df-page" v-loading="loading">
    <PageHeader :title="$t((isEdit ? $t('编辑服务') : $t('新增服务')))">
      <el-button class="ax-desktop-only ax-local-back" :icon="ArrowLeft" @click="router.back()">{{ $t("返回") }}</el-button>
      <CatalogTranslationButton v-if="serviceId && auth.can('temple.services.write') && !loading && !saving" :key="serviceId" :api="catalogTranslations" kind="temple-service" :record-id="serviceId" />
      <el-button class="ax-desktop-only" type="primary" :icon="Check" :loading="saving" @click="handleSubmit">{{ $t("保存") }}</el-button>
    </PageHeader>

    <div class="df-card edit-card">
      <el-form ref="formRef" :model="form" :rules="rules" label-width="92px" class="edit-form" @submit.prevent="handleSubmit">
        <el-form-item :label='$t("服务类型")' prop="serviceCode">
          <div class="service-type-picker">
            <button
              v-for="item in serviceTypeOptions"
              :key="item.code"
              type="button"
              class="service-type-tag"
              :class="{
                selected: form.serviceCode === item.code,
                unavailable: !isEdit && enabledServiceCodes.has(item.code)
              }"
              :aria-pressed="form.serviceCode === item.code"
              :disabled="isEdit || enabledServiceCodes.has(item.code)"
              @click="selectServiceType(item)"
            >
              <span>{{ $t(item.name) }}</span>
              <small>{{ $t(item.category) }} · {{ $t(item.priceRange) }}</small>
            </button>
          </div>
        </el-form-item>
        <el-form-item :label='$t("价格（元）")' prop="price">
          <el-input-number v-model="form.price" :min="0" :precision="2" controls-position="right" />
        </el-form-item>
        <el-form-item :label='$t("开放时段")'>
		  <div class="slot-editor">
			<div v-for="(slot, index) in form.slots" :key="slot.code" class="slot-row">
			  <el-input v-model="slot.label" class="slot-name" :placeholder='$t("时段名称")' :aria-label='$t("时段名称")' />
			  <div class="slot-field">
			    <span class="ax-mobile-only">{{ $t("开始") }}</span>
			    <el-time-select v-model="slot.startTime" start="05:00" step="00:30" end="22:00" :placeholder='$t("开始")' :aria-label='$t("开始")' />
			  </div>
			  <div class="slot-field">
			    <span class="ax-mobile-only">{{ $t("结束") }}</span>
			    <el-time-select v-model="slot.endTime" start="05:30" step="00:30" end="23:00" :placeholder='$t("结束")' :aria-label='$t("结束")' />
			  </div>
			  <div class="slot-field">
			    <span class="ax-mobile-only">{{ $t("名额") }}</span>
			    <el-input-number v-model="slot.capacity" :min="1" :max="999" controls-position="right" :aria-label='$t("名额")' />
			  </div>
			  <el-select v-model="slot.participationMode" :placeholder='$t("参与方式")' :aria-label='$t("参与方式")'>
			    <el-option :label='$t("未设置")' value="" />
			    <el-option :label='$t("到场")' value="onsite" />
			    <el-option :label='$t("代办")' value="proxy" />
			  </el-select>
			  <div class="slot-toggle">
			    <el-switch v-model="slot.status" active-value="enabled" inactive-value="disabled" :aria-label='$t("启用时段")' />
			    <span class="ax-mobile-only">{{ $t("启用") }}</span>
			  </div>
			  <el-button :icon="Delete" circle class="slot-delete" :aria-label='$t("删除时段")' @click="removeSlot(index)" />
			</div>
			<el-button :icon="Plus" @click="addSlot">{{ $t("添加时段") }}</el-button>
		  </div>
        </el-form-item>
        <el-form-item :label='$t("心愿关联")'>
          <el-radio-group v-model="form.intentMode"><el-radio value="inherit">{{ $t("跟随标准服务") }}</el-radio><el-radio value="custom">{{ $t("手动设置") }}</el-radio></el-radio-group>
          <p v-if="form.intentMode==='inherit'" style="width:100%;color:var(--el-text-color-secondary)">{{ $t("按平台标准服务规则自动进入对应心愿；以后新增或调整规则也会生效。") }}</p>
          <el-select v-if="form.intentMode==='custom'" v-model="form.intentTags" multiple :placeholder='$t("空选表示不进入心愿页")' style="width: 100%">
            <el-option v-for="item in intentOptions" :key="item.code" :label="$t(item.name)" :value="item.code" />
          </el-select>
        </el-form-item>
        <div class="ax-mobile-only ax-mobile-save">
          <el-button type="primary" native-type="submit" :loading="saving">{{ $t('保存') }}</el-button>
        </div>
      </el-form>
    </div>
  </div>
</template>

<style scoped>
.edit-card {
  padding: 22px 24px;
}
.edit-form {
	max-width: 900px;
}
.slot-editor { width: 100%; display: grid; gap: 10px; }
.slot-row { display: grid; grid-template-columns: 1.2fr 1fr 1fr 96px 108px 44px 36px; gap: 8px; align-items: center; }
.slot-field { min-width: 0; }
.slot-field :is(.el-select, .el-input-number) { width: 100%; }
.service-type-picker { width: 100%; display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 10px; }
.service-type-tag { min-height: 64px; padding: 10px 12px; border: 1px solid var(--admin-border); border-radius: var(--radius-sm); background: var(--admin-surface-muted); color: var(--el-text-color-primary); text-align: left; cursor: pointer; }
.service-type-tag span, .service-type-tag small { display: block; }
.service-type-tag span { font-size: var(--type-size-body); font-weight: var(--type-weight-semibold); }
.service-type-tag small { margin-top: 4px; color: var(--el-text-color-secondary); }
.service-type-tag.selected { background: var(--el-color-primary-light-9); color: var(--el-color-primary); border-color: currentColor; box-shadow: inset 2px 0 0 currentColor; }
.service-type-tag.unavailable { opacity: 0.45; cursor: not-allowed; }
@media (max-width: 767px) {
  .service-type-picker, .slot-row { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .slot-row { align-items: end; border-bottom: 1px solid var(--admin-border); padding-bottom: 8px; }
  .slot-name { grid-column: 1 / -1; }
  .slot-field > span { color: var(--admin-text-secondary); font-size: var(--type-size-caption); line-height: 1.5; }
  .slot-toggle { display: flex; align-items: center; gap: 8px; min-height: 44px; }
  .slot-toggle .el-switch { min-width: 44px; min-height: 44px; }
  .slot-delete { justify-self: end; min-width: 44px; min-height: 44px; }
}
</style>
