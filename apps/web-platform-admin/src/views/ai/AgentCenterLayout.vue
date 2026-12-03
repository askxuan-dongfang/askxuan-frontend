<script setup lang="ts">
import { computed, provide, ref } from 'vue'
import { Collection, Connection, Cpu, Grid } from '@element-plus/icons-vue'
import { onBeforeRouteLeave, useRoute } from 'vue-router'
import { ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'
import { agentDraftDirtyKey, agentWorkflow } from './centerNavigation'

const route = useRoute()
const activeStage = computed(() => agentWorkflow.find(stage => stage.steps.some(step => step.section === route.meta.agentSection)))
const sections = [
  { path: '/ai', title: '工作台', icon: Grid },
  { path: '/ai/agent', title: '问事智能体', icon: Connection },
  { path: '/ai/knowledge', title: '知识引擎', icon: Collection },
  { path: '/ai/connections', title: '模型与连接', icon: Cpu },
]
const activeSection = computed(() => activeStage.value ? '/ai/agent' :
  sections.find(({ path }) => path !== '/ai' && (route.path === path || route.path.startsWith(`${path}/`)))?.path ?? '/ai')
const draftDirty = ref(false)
provide(agentDraftDirtyKey, draftDirty)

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
    <div class="center-chrome">
      <nav class="center-navigation" :aria-label='$t("AI 开发中心")'>
        <RouterLink v-for="section in sections" :key="section.path" :to="section.path"
          :class="{ 'is-current': activeSection === section.path }" :aria-current="activeSection === section.path ? 'location' : undefined">
          <el-icon aria-hidden="true"><component :is="section.icon" /></el-icon>{{ $t(section.title) }}
        </RouterLink>
      </nav>
      <nav v-if="activeStage" class="center-stages" :aria-label='$t("开发流程")'>
        <RouterLink v-for="stage in agentWorkflow" :key="stage.title" :to="stage.steps[0].path"
          :class="{ 'is-current': activeStage === stage }" :aria-current="activeStage === stage ? 'step' : undefined">
          {{ $t(stage.title) }}
        </RouterLink>
      </nav>
      <nav v-if="activeStage && activeStage.steps.length > 1" class="center-steps" :aria-label='$t(activeStage.title)'>
        <RouterLink v-for="step in activeStage.steps" :key="step.path" :to="step.path">{{ $t(step.title) }}</RouterLink>
      </nav>
    </div>
    <RouterView v-slot="{ Component }">
      <KeepAlive include="AgentOperationsView">
        <component :is="Component" />
      </KeepAlive>
    </RouterView>
  </section>
</template>

<style scoped>
.agent-center {
  --studio-line: var(--el-border-color-light);
  --studio-tint: var(--el-color-primary-light-9);
  min-width: 0;
}
.center-chrome {
  width: min(100%, var(--admin-content-max));
  margin-inline: auto;
  padding: var(--admin-page-padding);
  padding-block-end: 0;
}
.center-navigation, .center-stages, .center-steps {
  display: flex;
  align-items: stretch;
  flex-wrap: wrap;
  gap: 0 8px;
}
.center-navigation { border-bottom: 1px solid var(--studio-line); gap: 0 18px }
.center-stages { margin-block-start: 12px }
.center-steps { margin-block-start: 4px }
.center-chrome a {
  display: inline-flex;
  justify-content: center;
  align-items: center;
  min-height: 44px;
  gap: 7px;
  padding: 6px 12px;
  border-radius: 6px;
  color: var(--el-text-color-regular);
  font-size: 14px;
  text-decoration: none;
  white-space: nowrap;
}
.center-navigation a {
  position: relative;
  border-radius: 0;
  font-weight: 600;
}
.center-navigation a.is-current::after {
  position: absolute;
  inset: auto 0 -1px;
  height: 2px;
  background: var(--el-color-primary);
  content: '';
}
.center-stages a, .center-steps a { min-height: 36px; font-size: 13px }
.center-chrome a:hover, .center-chrome a.is-current, .center-steps .router-link-exact-active {
  color: var(--el-color-primary);
}
.center-stages a.is-current { background: var(--studio-tint); font-weight: 600 }
.center-steps .router-link-exact-active {
  font-weight: 600;
  text-decoration: underline;
  text-underline-offset: 5px;
}
.center-chrome a:focus-visible {
  outline: 2px solid var(--el-color-primary);
  outline-offset: 2px;
}
@media (max-width: 640px) {
  .center-navigation { justify-content: space-between; gap: 0 }
  .center-chrome a { min-height: 44px; padding-inline: 7px; font-size: 13px }
  .center-navigation .el-icon { display: none }
  .center-stages, .center-steps { gap: 0 4px }
}
</style>
