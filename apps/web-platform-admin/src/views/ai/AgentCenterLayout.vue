<script setup lang="ts">
import { provide, ref } from 'vue'
import { onBeforeRouteLeave } from 'vue-router'
import { ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'
import { agentDraftDirtyKey } from './centerNavigation'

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
    <RouterView v-slot="{ Component }">
      <KeepAlive include="AgentOperationsView">
        <component :is="Component" />
      </KeepAlive>
    </RouterView>
  </section>
</template>

<style scoped>
.agent-center { min-width: 0 }
</style>
