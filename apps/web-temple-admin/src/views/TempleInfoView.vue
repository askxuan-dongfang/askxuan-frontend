<script setup lang="ts">
import { useAuthStore } from '@/stores/auth'
const auth=useAuthStore()
import { ElMessage } from '@/i18n'
import { t as uiText } from '../../../../packages/localization/language'
import CatalogTranslationButton from '../../../../packages/admin-ui/components/CatalogTranslationButton.vue'
import { catalogTranslations } from '@/api/catalogTranslations'

import { ref, reactive, onMounted } from 'vue'
import { type FormInstance } from 'element-plus'
import { Check, Picture } from '@element-plus/icons-vue'
import PageHeader from '@/components/PageHeader.vue'
import ImageUploader from '@/components/ImageUploader.vue'
import StatusTag from '@/components/StatusTag.vue'
import { getTempleInfo, updateTempleInfo } from '@/api/temple'
import { listBeliefs, type BeliefOption } from '@/api/taxonomy'
import type { Temple } from '@/types'

const formRef = ref<FormInstance>()
const loading = ref(false)
const saving = ref(false)
const temple = ref<Temple | null>(null)
const beliefOptions = ref<BeliefOption[]>([])

const form = reactive({
  id: '',
  name: '',
  region: '',
  type: '',
  beliefCode: '',
  sect: '',
  address: '',
  coverImage: '',
  description: ''
})

async function load() {
  loading.value = true
  try {
    const t = await getTempleInfo()
    temple.value = t
    form.id = t.id
    form.name = t.name
    form.region = t.region
    form.type = t.type
    form.beliefCode = t.beliefCode
    form.sect = t.sect
    form.address = t.address
    form.coverImage = t.coverImage
    form.description = t.description
  } finally {
    loading.value = false
  }
}

async function handleSave() {
  if (!formRef.value) return
  await formRef.value.validate(async (valid) => {
    if (!valid) return
    saving.value = true
    try {
      const t = await updateTempleInfo({
        id: form.id,
        name: form.name,
        region: form.region,
        type: form.type,
        beliefCode: form.beliefCode,
        sect: form.sect,
        address: form.address,
        coverImage: form.coverImage,
        description: form.description
      })
      temple.value = t
      ElMessage.success(uiText('寺院信息已保存'))
      catalogTranslations.queueAfterSave('temple', t.id)
    } finally {
      saving.value = false
    }
  })
}

onMounted(async () => {
  beliefOptions.value = await listBeliefs()
  await load()
})
</script>

<template>
  <div class="df-page" v-loading="loading">
    <PageHeader :title='$t("寺院信息")' :subtitle='$t("维护寺院基础资料与封面")'>
      <CatalogTranslationButton v-if="temple && auth.can('temple.profile.write') && !saving" :key="temple.id" :api="catalogTranslations" kind="temple" :record-id="temple.id" />
      <el-button v-if="auth.can('temple.profile.write')" type="primary" :icon="Check" :loading="saving" @click="handleSave">{{ $t("保存修改") }}</el-button>
    </PageHeader>

    <div class="info-grid">
      <div class="df-card info-form">
        <h2 class="temple-account-title">{{ $t('基本资料') }}</h2>
        <el-form :disabled="saving || !auth.can('temple.profile.write')" ref="formRef" :model="form" label-position="top" @submit.prevent>
          <el-form-item :label='$t("寺院名称")' prop="name" required>
            <el-input v-model="form.name" :placeholder='$t("请输入寺院名称")' />
          </el-form-item>
          <el-form-item :label='$t("所在地区")'>
            <el-input v-model="form.region" :placeholder='$t("如 浙江杭州")' />
          </el-form-item>
          <el-form-item :label='$t("详细地址")'>
            <el-input v-model="form.address" :placeholder='$t("请输入详细地址")' />
          </el-form-item>
          <el-form-item :label='$t("一级流派")' prop="beliefCode" required>
            <el-select v-model="form.beliefCode" style="width: 100%">
              <el-option v-for="item in beliefOptions" :key="item.code" :label="$t(item.name)" :value="item.code" />
            </el-select>
          </el-form-item>
          <el-form-item :label='$t("具体宗派")' prop="sect" required>
            <el-input v-model="form.sect" :placeholder='$t("如 禅宗、全真派、格鲁派")' />
          </el-form-item>
          <el-form-item :label='$t("类型")'>
            <el-input v-model="form.type" :placeholder='$t("如 汉传佛教、道教")' />
          </el-form-item>
          <el-form-item :label='$t("认证状态")'><StatusTag v-if="temple?.authStatus" :status="temple.authStatus" :label="temple.authStatus === 'pending' ? '待审核' : temple.authStatus === 'certified' ? '已认证' : '历史认证待核对'"/><span v-else>{{ $t('状态资料待同步，请刷新') }}</span></el-form-item>
          <el-form-item :label='$t("上架状态")'><StatusTag v-if="temple?.shelfStatus" :status="temple.shelfStatus"/><span v-else>—</span></el-form-item>
          <el-form-item :label='$t("平台状态")'><StatusTag v-if="temple?.platformStatus" :status="temple.platformStatus"/><span v-else>—</span></el-form-item>
          <p v-if="temple?.shelfStatus === 'off_shelf'" class="temple-state-note">{{ $t('寺院已下架，信众端不接受新预约；您仍可在后台处理已有订单。状态由平台管理，修改资料不会自动上架。') }}</p>
          <el-form-item :label='$t("寺院评分")'>
            <el-rate :model-value="temple?.rating ?? 0" disabled show-score />
          </el-form-item>
          <el-form-item :label='$t("寺院简介")'>
            <el-input
              v-model="form.description"
              type="textarea"
              :rows="5"
              maxlength="500"
              show-word-limit
              :placeholder='$t("请输入寺院简介")'
            />
          </el-form-item>
        </el-form>
      </div>

      <div class="df-card info-cover">
        <div class="cover-title"><el-icon><Picture /></el-icon>{{ $t(" 封面图片") }}</div>
        <ImageUploader v-if="auth.can('temple.profile.write')" v-model="form.coverImage" hint="建议尺寸 1200×675，将展示在 C 端寺院详情页" />
        <div v-if="form.coverImage" class="cover-preview-label">{{ $t("当前封面预览：") }}</div>
        <img v-if="form.coverImage" :src="form.coverImage" class="cover-preview" alt="cover" />
      </div>
    </div>
  </div>
</template>

<style scoped>
.temple-account-title { margin:0 0 20px; font:var(--wx-name); }
.info-form :deep(.el-form-item__label) { color:var(--wx-secondary); }
.info-form :deep(.el-input__wrapper),.info-form :deep(.el-select__wrapper) { min-height:44px; }
.info-form :deep(.el-input__inner),.info-form :deep(.el-textarea__inner) { font-size:16px; }
.info-grid {
  display: grid;
  grid-template-columns: minmax(0, 1.4fr) minmax(0, 1fr);
  gap: 16px;
  align-items: start;
}
.info-form,
.info-cover {
  padding: 22px 24px;
}
.cover-title {
  display: flex;
  align-items: center;
  gap: 6px;
  font-family: var(--font-serif);
  font-size: var(--type-size-control);
  font-weight: var(--type-weight-semibold);
  color: var(--admin-text);
  margin-bottom: 16px;
}
.cover-preview-label {
  font-size: var(--type-size-caption);
  color: var(--admin-text-secondary);
  margin: 16px 0 8px;
}
.cover-preview {
  width: 100%;
  max-height: 180px;
  object-fit: cover;
  border-radius: 8px;
  border: 1px solid var(--admin-border-strong);
}
@media (max-width: 767px) {
  .info-grid { grid-template-columns: minmax(0, 1fr); }
  .info-form, .info-cover { min-width: 0; padding: 18px; }
}
</style>
