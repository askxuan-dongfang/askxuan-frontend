<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { ArrowRight, Collection, Cpu, DataAnalysis, Operation, Upload, VideoPlay } from '@element-plus/icons-vue'
import { agentOperationsApi, type AgentWorkspace } from '@/api/agentOperations'

const workspace = ref<AgentWorkspace>()
const loading = ref(true)
const loadFailed = ref(false)

const next = computed(() => {
  const current = workspace.value
  if (!current) return { path: '/ai/agent', label: '打开智能体' }
  if (!current.draftSaved) return { path: '/ai/agent', label: '配置草稿' }
  if (!current.tested) return { path: '/ai/debug', label: '调试当前草稿' }
  return { path: '/ai/releases', label: '查看发布条件' }
})

const rollout = computed(() => {
  const current = workspace.value
  if (!current?.liveEnabled) return
  const { versionId, stableVersion, percentage } = current.rollout
  return { stable: versionId && percentage === 100 ? versionId : stableVersion, candidate: percentage > 0 && percentage < 100 ? versionId : 0, percentage }
})

const workflow = [
  { path: '/ai/agent', label: '配置草稿', detail: '调整职责、模型、技能和知识范围', icon: Operation },
  { path: '/ai/debug', label: '调试草稿', detail: '输入一个问题，查看回答、工具和引用', icon: VideoPlay },
  { path: '/ai/evaluations', label: '质量评测', detail: '用固定用例检查草稿是否达到发布要求', icon: DataAnalysis },
  { path: '/ai/releases', label: '版本与发布', detail: '发布通过评测的版本，调整灰度或回滚', icon: Upload },
]

const resources = [
  { path: '/ai/knowledge', label: '知识引擎', detail: '导入资料、审核原文、测试检索', icon: Collection },
  { path: '/ai/connections/models', label: '模型与连接', detail: '管理模型及其用途，测试连接', icon: Cpu },
  { path: '/ai/runs', label: '运行监控', detail: '查实际运行、耗时和失败记录', icon: DataAnalysis },
]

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
    <section class="studio-summary" aria-labelledby="studio-home-title">
      <div class="studio-summary-main">
        <div class="studio-summary-copy">
          <h1 id="studio-home-title">{{ $t('问事智能体工作台') }}</h1>
          <p>{{ $t('在草稿中修改行为，试跑和评测后再发布给用户。') }}</p>
        </div>
        <RouterLink :to="next.path" class="el-button el-button--primary studio-cta">
          <span>{{ $t(next.label) }} <el-icon aria-hidden="true"><ArrowRight /></el-icon></span>
        </RouterLink>
      </div>
      <p v-if="loading" class="studio-summary-feedback" role="status">{{ $t('正在读取智能体状态') }}</p>
      <div v-else-if="loadFailed" class="studio-summary-feedback studio-retry" role="status">
        {{ $t('智能体状态读取失败') }}
        <el-button link type="primary" @click="load">{{ $t('重试') }}</el-button>
      </div>
      <dl v-else-if="workspace" class="studio-facts">
        <div>
          <dt>{{ $t('当前草稿') }}</dt>
          <dd>{{ workspace.draftSaved ? `${$t('修订')} ${workspace.revision}` : $t('待保存') }}</dd>
        </div>
        <div>
          <dt>{{ $t('发布评测') }}</dt>
          <dd>{{ workspace.tested ? $t('已通过') : $t('待通过') }}</dd>
        </div>
        <div>
          <dt>{{ $t('用户端配置') }}</dt>
          <dd>
            {{ rollout?.stable ? `v${rollout.stable}` : $t('原始问事配置') }}
            <span v-if="rollout?.candidate" class="studio-candidate">{{ $t('灰度') }} v{{ rollout.candidate }} · {{ rollout.percentage }}%</span>
          </dd>
        </div>
        <div>
          <dt>{{ $t('执行引擎') }}</dt>
          <dd>{{ workspace.runtimeMode === 'harness' ? 'Eino Harness' : workspace.runtimeMode === 'classic' ? $t('原问事流程') : '—' }}</dd>
        </div>
      </dl>
    </section>

    <div class="studio-columns">
      <section aria-labelledby="studio-workflow-title">
        <h2 id="studio-workflow-title">{{ $t('开发流程') }}</h2>
        <ol class="studio-links">
          <li v-for="step in workflow" :key="step.path">
            <RouterLink :to="step.path" class="studio-link">
              <span class="studio-icon"><el-icon aria-hidden="true"><component :is="step.icon" /></el-icon></span>
              <span class="studio-link-copy"><strong>{{ $t(step.label) }}</strong><small>{{ $t(step.detail) }}</small></span>
              <el-icon class="studio-arrow" aria-hidden="true"><ArrowRight /></el-icon>
            </RouterLink>
          </li>
        </ol>
      </section>
      <section aria-labelledby="studio-resources-title">
        <h2 id="studio-resources-title">{{ $t('资源与运行') }}</h2>
        <ul class="studio-links">
          <li v-for="resource in resources" :key="resource.path">
            <RouterLink :to="resource.path" class="studio-link">
              <span class="studio-icon"><el-icon aria-hidden="true"><component :is="resource.icon" /></el-icon></span>
              <span class="studio-link-copy"><strong>{{ $t(resource.label) }}</strong><small>{{ $t(resource.detail) }}</small></span>
              <el-icon class="studio-arrow" aria-hidden="true"><ArrowRight /></el-icon>
            </RouterLink>
          </li>
        </ul>
      </section>
    </div>
  </div>
</template>

<style scoped>
.studio-home { display: grid; gap: 24px }
.studio-summary, .studio-links {
  background: var(--admin-surface);
  border: 1px solid var(--admin-border);
  border-radius: var(--radius-lg);
}
.studio-summary-main {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 16px 24px;
  padding: clamp(18px, 3vw, 32px);
}
.studio-summary h1 {
  margin: 0;
  color: var(--admin-text);
  font-family: var(--font-serif);
  font-size: clamp(24px, 3vw, 36px);
  font-weight: 650;
  line-height: 1.25;
}
.studio-summary-copy p { margin: 8px 0 0; color: var(--admin-text-secondary); font-size: 14px; line-height: 1.5 }
.studio-cta { min-height: 44px; margin: 0; text-decoration: none }
.studio-cta > span { display: inline-flex; gap: 6px; align-items: center }
.studio-facts, .studio-summary-feedback {
  margin: 0;
  padding: 16px clamp(18px, 3vw, 32px);
  background: var(--admin-surface-muted);
  border-top: 1px solid var(--admin-border);
  border-radius: 0 0 var(--radius-lg) var(--radius-lg);
}
.studio-facts { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 16px 24px }
.studio-facts dt { margin: 0 0 4px; font-size: 12px; color: var(--admin-text-secondary) }
.studio-facts dd { margin: 0; color: var(--admin-text); font-size: 14px; font-weight: 600; overflow-wrap: anywhere }
.studio-candidate { margin-inline-start: 6px; color: var(--admin-text-secondary); font-size: 12px; white-space: nowrap }
.studio-summary-feedback { color: var(--admin-text-secondary); font-size: 14px }
.studio-retry { display: flex; align-items: center; gap: 12px }
.studio-columns { display: grid; grid-template-columns: minmax(0, 3fr) minmax(250px, 2fr); align-items: start; gap: 20px }
.studio-columns h2 { margin: 0 0 10px; color: var(--admin-text); font-size: 17px; font-weight: 650 }
.studio-links { list-style: none; padding: 0; margin: 0 }
.studio-links li + li { border-top: 1px solid var(--admin-border) }
.studio-link {
  min-height: 68px;
  display: grid;
  grid-template-columns: auto minmax(0, 1fr) auto;
  gap: 12px;
  align-items: center;
  padding: 11px 15px;
  color: var(--admin-text);
  text-decoration: none;
  border-radius: var(--radius);
}
.studio-link:hover { color: var(--admin-primary) }
.studio-link:focus-visible, .studio-cta:focus-visible { outline: 2px solid var(--admin-primary); outline-offset: 2px }
.studio-icon { display: grid; place-items: center; width: 34px; height: 34px; border-radius: var(--radius); background: var(--el-color-primary-light-9); color: var(--admin-primary); font-size: 17px }
.studio-link-copy { display: grid; gap: 3px; line-height: 1.4 }
.studio-link-copy strong { font-size: 14px; font-weight: 650 }
.studio-link-copy small { color: var(--admin-text-secondary); font-size: 12px }
.studio-arrow { color: var(--admin-text-secondary) }
@media (max-width: 760px) {
  .studio-columns { grid-template-columns: minmax(0, 1fr) }
  .studio-facts { grid-template-columns: repeat(2, minmax(0, 1fr)) }
}
</style>
