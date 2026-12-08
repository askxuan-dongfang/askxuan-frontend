<script setup lang="ts">
import { ArrowDown } from '@element-plus/icons-vue'
import { computed, provide, ref } from 'vue'
import { onBeforeRouteLeave, useRoute, useRouter } from 'vue-router'
import { ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'
import { agentDraftDirtyKey, agentWorkflow } from './centerNavigation'

const route = useRoute()
const router = useRouter()
const navigation = [
  { title: '工作台', steps: [{ path: '/ai', title: '工作台' }] },
  ...agentWorkflow,
  { title: '资源', steps: [
    { path: '/ai/knowledge', title: '知识引擎' },
    { path: '/ai/connections/models', title: '模型与连接' },
  ] },
]
const activePath = computed(() => route.path.startsWith('/ai/connections/') ? '/ai/connections/models' : route.path)
const draftDirty = ref(false)
provide(agentDraftDirtyKey, draftDirty)

function navigateFromPicker(event: Event) {
  const picker = event.target as HTMLSelectElement
  const path = picker.value
  picker.value = activePath.value
  return router.push(path)
}

onBeforeRouteLeave(async () => {
  if (!draftDirty.value) return true
  try {
    await ElMessageBox.confirm(uiText('当前草稿尚未保存，离开后将丢弃修改。'), uiText('离开智能体管理'), {
      confirmButtonText: uiText('离开'), cancelButtonText: uiText('继续编辑'),
    })
    return true
  } catch {
    return false
  }
})
</script>

<template>
  <section class="agent-center" :aria-label='$t("问事智能体")'>
    <nav class="center-navigation" :aria-label='$t("AI 开发中心")'>
      <div class="center-links">
        <div v-for="group in navigation" :key="group.title" class="center-group" role="group" :aria-label="$t(group.title)">
          <RouterLink v-for="item in group.steps" :key="item.path" :to="item.path"
            :aria-current="activePath === item.path ? 'page' : undefined">
            {{ $t(item.title) }}
          </RouterLink>
        </div>
      </div>
      <div class="center-picker-wrap">
        <select class="center-picker" :aria-label='$t("AI 开发中心")' :value="activePath" @change="navigateFromPicker">
          <optgroup v-for="group in navigation" :key="group.title" :label="$t(group.title)">
            <option v-for="item in group.steps" :key="item.path" :value="item.path">{{ $t(item.title) }}</option>
          </optgroup>
        </select>
        <ArrowDown class="center-picker-arrow" aria-hidden="true" />
      </div>
    </nav>
    <RouterView v-slot="{ Component }">
      <KeepAlive include="AgentOperationsView">
        <component :is="Component" />
      </KeepAlive>
    </RouterView>
  </section>
</template>

<style scoped>
.agent-center {
  container: agent-center / inline-size;
  min-width: 0;
}
.center-navigation {
  width: min(100%, var(--admin-content-max));
  margin-inline: auto;
  padding: var(--admin-page-padding);
  padding-block-end: 0;
}
.center-links {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  column-gap: 8px;
  border-bottom: 1px solid var(--admin-border);
}
.center-group {
  display: flex;
  align-items: center;
  min-width: 0;
}
.center-group + .center-group {
  padding-inline-start: 8px;
  border-inline-start: 1px solid var(--admin-border);
}
.center-group:last-child { margin-inline-start: auto }
.center-links a {
  display: inline-flex;
  align-items: center;
  min-height: 44px;
  padding-inline: 9px;
  color: var(--admin-text-secondary);
  font-size: 13px;
  font-weight: 500;
  text-decoration: none;
  white-space: nowrap;
}
.center-links a:hover,
.center-links a[aria-current="page"] { color: var(--admin-primary) }
.center-links a[aria-current="page"] {
  box-shadow: inset 0 -2px var(--admin-primary);
  font-weight: 650;
}
.center-picker-wrap {
  display: none;
  position: relative;
}
.center-picker {
  appearance: none;
  width: 100%;
  height: 44px;
  padding-inline: 12px 36px;
  border: 1px solid var(--admin-border);
  border-radius: var(--radius);
  background: var(--admin-surface);
  color: var(--admin-text);
  font: inherit;
  font-size: 16px;
  font-weight: 600;
}
.center-picker-arrow {
  position: absolute;
  inset: 15px 12px auto auto;
  width: 14px;
  height: 14px;
  pointer-events: none;
  color: var(--admin-text-secondary);
}
.center-links a:focus-visible,
.center-picker:focus-visible {
  outline: 2px solid var(--admin-primary);
  outline-offset: 2px;
}
@container agent-center (max-width: 1030px) {
  .center-links { display: none }
  .center-picker-wrap { display: block }
}
@media (max-width: 767px) {
  .center-navigation { padding-block-start: 12px; }
  .center-picker-wrap { border-bottom: 1px solid var(--admin-border); }
  .center-picker {
    padding-inline-start: 0;
    border: 0;
    border-radius: 0;
    background: transparent;
    font-size: 18px;
  }
  .center-picker-arrow { inset-inline-end: 2px; }
}
</style>
