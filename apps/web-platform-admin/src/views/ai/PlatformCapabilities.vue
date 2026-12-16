<script setup lang="ts">
import { computed } from 'vue'
import { Plus, VideoPlay } from '@element-plus/icons-vue'
import { ElMessageBox } from '@/i18n'
import type { PlatformCapabilityInfo, PlatformCapabilityPolicy } from '@/api/agentOperations'
import { changePlatformCapability, platformGuidanceLimit } from './agentCapabilities'

const props = defineProps<{
  catalog?: PlatformCapabilityInfo[]
  policies?: PlatformCapabilityPolicy[] | null
  published?: PlatformCapabilityPolicy[] | null
  publishedVersion: number
  busy: boolean
  canTry: boolean
}>()
const selectedCode = defineModel<string>('selected', { required: true })
const emit = defineEmits<{
  change: [policies: PlatformCapabilityPolicy[]]
  example: [info: PlatformCapabilityInfo]
}>()
const selected = computed(() => props.catalog?.find(item => item.code === selectedCode.value) ?? props.catalog?.[0])
const draftPolicy = computed(() => props.policies?.find(item => item.code === selected.value?.code))
const publishedPolicy = computed(() => props.published?.find(item => item.code === selected.value?.code))

function setPolicy(edit: Parameters<typeof changePlatformCapability>[2]) {
  if (!selected.value || props.busy) return
  const policies = changePlatformCapability(props.policies, selected.value.code, edit)
  if (policies) emit('change', policies)
}

async function removePolicy() {
  const confirmed = await ElMessageBox.confirm(
    '移除会清空当前配置中这项能力的用途说明。', '移除能力',
    { type: 'warning', confirmButtonText: '移除', cancelButtonText: '取消' },
  ).then(() => true, () => false)
  if (confirmed) setPolicy({ action: 'remove' })
}
</script>

<template>
  <el-alert v-if="catalog === undefined" :title='$t("当前后端尚未提供平台业务能力目录")'
    type="info" :closable="false" show-icon />
  <section v-else-if="selected" class="platform-capability-layout" :aria-label='$t("平台业务能力")'>
    <aside class="platform-panel platform-catalog" :aria-label='$t("业务能力目录")'>
      <ul>
        <li v-for="item in catalog" :key="item.code">
          <button type="button" :aria-pressed="selected.code === item.code" :aria-label="$t(item.name)"
            :disabled="busy" @click="selectedCode = item.code">
            {{ $t(item.name) }}
          </button>
        </li>
      </ul>
    </aside>
    <article class="platform-panel platform-details">
      <header class="platform-details-head">
        <div><h2>{{ $t(selected.name) }}</h2><p>{{ $t(selected.description) }}</p></div>
        <el-button v-if="!draftPolicy" :icon="Plus" type="primary" :disabled="busy"
          @click="setPolicy({ action: 'register', inheritedCodes: catalog.map(item => item.code) })">
          {{ $t('登记能力') }}
        </el-button>
        <el-switch v-else :model-value="draftPolicy.enabled" :disabled="busy"
          :aria-label='$t("启用此能力")' @change="setPolicy({ action: $event ? 'enable' : 'disable' })" />
      </header>
      <dl class="platform-status">
        <div>
          <dt>{{ $t('编辑中') }}</dt>
          <dd>{{ $t(draftPolicy ? (draftPolicy.enabled ? '已启用' : '已停用') : policies == null ? '沿用旧设置' : '未登记') }}</dd>
        </div>
        <div>
          <dt>{{ $t('用户端') }}<span v-if="publishedVersion"> v{{ publishedVersion }}</span></dt>
          <dd>{{ $t(!publishedVersion ? '使用原始配置' : publishedPolicy ? (publishedPolicy.enabled ? '已启用' : '已停用') : published == null ? '沿用旧设置' : '未登记') }}</dd>
        </div>
      </dl>
      <el-alert v-if="policies == null" :title='$t("首次登记会把沿用的能力加入当前配置，可再逐项调整。")'
        type="info" :closable="false" />
      <el-form v-if="draftPolicy" label-position="top" :disabled="busy" class="platform-guidance" @submit.prevent>
        <el-form-item :label='$t("用途说明")'>
          <el-input :model-value="draftPolicy.guidance ?? ''" type="textarea" :rows="3" :maxlength="platformGuidanceLimit"
            :count-graphemes="(value: string) => Array.from(value).length"
            :aria-label='$t("用途说明")' :placeholder='$t("说明在什么场景使用这项能力")' show-word-limit
            @update:model-value="setPolicy({ action: 'guidance', value: $event })" />
        </el-form-item>
      </el-form>
      <dl class="platform-contract">
        <dt>{{ $t('工具') }}</dt><dd><code>{{ selected.toolName }}</code></dd>
        <dt>{{ $t('H5 入口') }}</dt><dd><code>{{ selected.destination }}</code></dd>
      </dl>
      <div v-if="draftPolicy" class="platform-actions">
        <el-button text type="danger" :disabled="busy" @click="removePolicy">{{ $t('移除能力') }}</el-button>
        <el-button :icon="VideoPlay" :disabled="busy || !canTry || !draftPolicy.enabled"
          @click="emit('example', selected)">
          {{ $t('用示例调试') }}
        </el-button>
      </div>
    </article>
  </section>
  <el-empty v-else :description='$t("当前没有可登记的业务能力")' />
</template>

<style scoped>
.platform-capability-layout {
  display: grid;
  grid-template-columns: minmax(138px, .42fr) minmax(0, 1fr);
  align-items: start;
  gap: 12px;
}
.platform-panel {
  min-width: 0;
  background: var(--el-bg-color);
  border: 1px solid var(--admin-border);
  border-radius: var(--radius);
}
.platform-catalog { padding: 8px; background: color-mix(in srgb, var(--admin-surface-muted) 34%, var(--admin-surface)); }
.platform-catalog ul { list-style: none; padding: 0; margin: 0; }
.platform-catalog button {
  width: 100%;
  min-height: 42px;
  padding: 8px 10px;
  border: 0;
  border-radius: var(--radius-sm);
  background: transparent;
  color: var(--el-text-color-primary);
  font: inherit;
  font-size: 13px;
  text-align: start;
  cursor: pointer;
}
.platform-catalog button[aria-pressed="true"] {
  background: var(--el-color-primary-light-9);
  color: var(--el-color-primary);
}
.platform-catalog button:focus-visible { outline: 2px solid var(--el-color-primary); outline-offset: -2px; }
.platform-details { padding: 18px; box-shadow: var(--admin-shadow-sm); }
.platform-details-head, .platform-actions {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  flex-wrap: wrap;
  gap: 10px;
}
.platform-details-head > div { flex: 1 1 170px; min-width: 0; }
.platform-details-head h2 { margin: 0; font-size: 17px; }
.platform-details-head p {
  margin: 6px 0 0;
  color: var(--el-text-color-secondary);
  font-size: 13px;
  line-height: 1.65;
}
.platform-status, .platform-contract { font-size: 13px; line-height: 1.55; }
.platform-status {
  display: flex;
  gap: 10px 22px;
  flex-wrap: wrap;
  margin: 16px 0;
  padding: 12px 0;
  border-block: 1px solid var(--el-border-color-light);
}
.platform-status dt, .platform-contract dt { color: var(--el-text-color-secondary); }
.platform-status dd { margin: 4px 0 0; font-weight: 600; }
.platform-contract { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 6px 12px; margin: 16px 0 0; }
.platform-contract dd { margin: 0; overflow-wrap: anywhere; }
.platform-guidance :deep(.el-form-item) { margin-bottom: 0; }
.platform-actions { margin-top: 16px; }
.platform-actions .el-button { margin-inline-start: 0; }
@container agent-workspace (max-width: 530px) {
  .platform-capability-layout { grid-template-columns: minmax(0, 1fr); }
  .platform-catalog ul { display: flex; flex-wrap: wrap; gap: 2px 5px; }
  .platform-catalog button { width: auto; }
}
</style>
