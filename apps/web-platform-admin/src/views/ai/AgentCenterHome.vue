<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { ArrowRight } from '@element-plus/icons-vue'
import { agentOperationsApi, type AgentWorkspace } from '@/api/agentOperations'

const workspace = ref<AgentWorkspace>()
const loading = ref(true)
const loadFailed = ref(false)

async function load() {
  loading.value = true
  loadFailed.value = false
  try {
    workspace.value = await agentOperationsApi.workspace({ suppressErrorMessage: true })
  } catch {
    loadFailed.value = true
  } finally {
    loading.value = false
  }
}

onMounted(load)
</script>

<template>
  <div class="ax-admin-page studio-home">
    <header class="studio-header">
      <h1>{{ $t('问事助手') }}</h1>
      <RouterLink v-if="!loading" to="/ai/agent" class="el-button el-button--primary studio-cta">
        <span>{{ $t('配置助手') }} <el-icon aria-hidden="true"><ArrowRight /></el-icon></span>
      </RouterLink>
    </header>

    <p v-if="loading" class="studio-feedback" role="status">{{ $t('正在读取智能体状态') }}</p>
    <div v-else-if="loadFailed" class="studio-feedback studio-retry" role="status">
      {{ $t('智能体状态读取失败') }}
      <el-button link type="primary" @click="load">{{ $t('重试') }}</el-button>
    </div>
    <div v-else-if="workspace" class="studio-overview">
      <section class="dfx-card studio-panel" aria-labelledby="studio-assistant">
        <h2 id="studio-assistant">{{ $t('当前助手') }}</h2>
        <p class="studio-value">{{ workspace.active?.name || workspace.draft.name }}</p>
        <p class="studio-context">{{ $t(workspace.liveEnabled && workspace.activeVersion ? '已生效' : '使用原始配置') }}</p>
      </section>
      <section class="dfx-card studio-panel" aria-labelledby="studio-settings">
        <h2 id="studio-settings">{{ $t('已启用技能') }}</h2>
        <p class="studio-value">{{ (workspace.active || workspace.draft).skills.filter(item=>item.enabled).length }}</p>
        <RouterLink to="/ai/tools" class="studio-topic-link">{{ $t('技能与工具') }} <el-icon aria-hidden="true"><ArrowRight /></el-icon></RouterLink>
      </section>
      <section class="dfx-card studio-panel" aria-labelledby="studio-topics">
        <h2 id="studio-topics">{{ $t('专题') }}</h2>
        <p v-if="workspace.topicCatalog?.length" class="studio-topic-names">
          {{ workspace.topicCatalog.slice(0, 3).map(topic => $t(topic.title)).join(' · ') }}
        </p>
        <RouterLink to="/ai/topics" class="studio-topic-link">
          {{ $t('专题配置') }} <el-icon aria-hidden="true"><ArrowRight /></el-icon>
        </RouterLink>
      </section>
    </div>
  </div>
</template>

<style scoped>
.studio-home { display: grid; gap: 20px }
.studio-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 12px 20px;
}
.studio-header h1 {
  margin: 0;
  color: var(--admin-text);
  font-family: var(--font-serif);
  font-size: clamp(24px, 2.4vw, 32px);
  font-weight: 650;
  line-height: 1.25;
}
.studio-cta { min-height: 44px; margin: 0; text-decoration: none }
.studio-cta > span, .studio-topic-link { display: inline-flex; align-items: center; gap: 6px }
.studio-overview { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 16px }
.studio-panel {
  min-width: 0;
  padding: 18px 20px;
}
.studio-panel h2 {
  margin: 0 0 8px;
  color: var(--admin-text-secondary);
  font: 600 13px/1.5 var(--font-sans, sans-serif);
}
.studio-value, .studio-topic-names { margin: 0; color: var(--admin-text); overflow-wrap: anywhere }
.studio-value { font-size: 19px; font-weight: 650; line-height: 1.45 }
.studio-topic-names { font-size: 14px; line-height: 1.6 }
.studio-context, .studio-feedback { margin: 6px 0 0; color: var(--admin-text-secondary); font-size: 13px }
.studio-topic-link { min-height: 36px; color: var(--admin-primary); font-size: 13px; font-weight: 600; text-decoration: none }
.studio-topic-link:hover { text-decoration: underline }
.studio-retry { display: flex; align-items: center; gap: 12px }
.studio-topic-link:focus-visible, .studio-cta:focus-visible { outline: 2px solid var(--admin-primary); outline-offset: 2px }
@media (max-width: 760px) {
  .studio-overview { grid-template-columns: 1fr; gap: 12px }
  .studio-panel { padding: 15px 16px }
}
</style>
