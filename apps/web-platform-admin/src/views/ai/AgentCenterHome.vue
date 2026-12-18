<script setup lang="ts">
import type { AgentConfig, AgentWorkspace } from '@/api/agentOperations'
defineProps<{config: AgentConfig; workspace: AgentWorkspace}>()
</script>
<template>
  <div class="assistant-summary">
    <h2>{{ $t('问玄') }}</h2>
    <RouterLink to="/ai/tools">{{ $t('已启用技能') }} · {{ config.skills.filter(item => item.enabled).length }}</RouterLink>
    <RouterLink to="/ai/topics">{{ $t('专题报告') }} · {{ workspace.topicCatalog?.length ?? 0 }}</RouterLink>
  </div>
</template>
<style scoped>
.assistant-summary{display:flex;align-items:center;gap:6px 16px;flex-wrap:wrap;margin-bottom:20px;padding-bottom:14px;border-bottom:1px solid var(--el-border-color-lighter)}
.assistant-summary h2{font:650 20px/1.4 var(--font-serif);margin:0 auto 0 0}
.assistant-summary a{color:var(--el-color-primary);font-size:13px;text-decoration:none;line-height:28px}
.assistant-summary a:hover{text-decoration:underline}
</style>
