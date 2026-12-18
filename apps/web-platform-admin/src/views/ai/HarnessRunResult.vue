<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import type { DebugRun } from '@/api/agentOperations'

const props = defineProps<{ run?: DebugRun; error: string; status: string; engine: string }>()
const resultTab = ref('answer')
const recommendations = computed(() => props.run?.recommendations ?? [])
watch([() => props.run?.id, () => recommendations.value.length > 0], ([, hasRecommendations]) => {
  resultTab.value = hasRecommendations ? 'recommendations' : 'answer'
}, { immediate: true })

const tools: Record<string, string> = {
  search_knowledge: '知识检索', recall_memory: '读取记忆',
  search_web: '联网搜索', read_webpage: '读取网页', read_report: '读取报告', lookup_platform_catalog: '查询平台目录',
}
const rerankStates: Record<string, string> = {
  applied: '已重排', unavailable_fallback: '重排服务不可用，已回退', failed_fallback: '重排失败，已回退',
}
const graphStates: Record<string, string> = {
  applied: '已扩展实体图谱', no_matching_entities: '未找到关联实体', unavailable_fallback: '图谱不可用，已回退',
}
const offset = (start: string, end: string) => {
  const elapsed = Date.parse(end) - Date.parse(start)
  return Number.isFinite(elapsed) ? `+${(Math.max(0, elapsed) / 1000).toFixed(2)} s` : ''
}
</script>

<template>
  <div class="run-heading">
    <h2>{{ $t('执行结果') }}</h2>
    <span v-if="run" role="status">
      <el-tag :type="run.status === 'failed' ? 'danger' : run.clarification ? 'warning' : run.status === 'completed' ? 'success' : 'info'">
        {{ $t(status) }}
      </el-tag>
    </span>
  </div>
  <el-alert v-if="error" :title="$t(error)" type="error" :closable="false" />
  <p v-if="!run" class="run-empty">{{ $t('运行一次，在这里查看回答和执行轨迹。') }}</p>
  <template v-else>
    <p class="run-meta"><span v-if="run.source">{{ $t(run.source === 'preview' ? '本次修改' : run.source === 'live' ? '线上对照' : '已保存配置') }} · </span>{{ $t('修订 r') }}{{ run.revision }} · {{ $t(engine) }} · {{ run.model }}<span v-if="run.latencyMs != null"> · {{ (run.latencyMs / 1000).toFixed(2) }} s</span></p>
    <el-alert v-if="run.error" :title="$t(run.error)" type="error" :closable="false" />
    <el-tabs v-model="resultTab" class="run-tabs">
      <el-tab-pane :label="$t('回答')" name="answer">
        <p v-if="run.summary" class="run-summary">{{ run.summary }}</p>
        <p v-if="run.chartTitles?.length" class="run-meta">{{ $t('计算图表') }} · {{run.chartTitles.join('、')}}</p>
        <p v-if="run.clarification" class="run-clarification">{{ run.clarification }}</p>
        <pre v-else-if="run.result" :aria-busy="run.status==='running'" class="run-answer">{{ run.result }}</pre>
        <p v-else class="run-empty">{{ $t(run.status === 'running' ? '执行中，可查看实时轨迹。' : '暂无回答') }}</p>
      </el-tab-pane>
      <el-tab-pane v-if="run.kind === 'harness'" :label="`${$t('推荐结果')} · ${recommendations.length}`" name="recommendations">
        <ol v-if="recommendations.length" class="run-citations" :aria-label='$t("推荐结果")'>
          <li v-for="item in recommendations" :key="`${item.kind}:${item.id}`">
            <strong>{{ item.title }}</strong>
            <p v-if="item.detail">{{ item.detail }}</p>
            <dl v-if="item.date || item.slotCode" class="run-recommendation-slot">
              <template v-if="item.date"><dt>{{ $t('预约日期') }}</dt><dd><time :datetime="item.date">{{ item.date }}</time></dd></template>
              <template v-if="item.slotCode"><dt>{{ $t('场次') }}</dt><dd>{{ item.slotCode }}</dd></template>
            </dl>
          </li>
        </ol>
        <p v-else class="run-empty">{{ $t('本次没有返回推荐结果') }}</p>
      </el-tab-pane>
      <el-tab-pane :label="`${$t('执行轨迹')} · ${run.events.length}`" name="trace">
        <ol v-if="run.events.length" class="run-events">
          <li v-for="(event, index) in run.events" :key="index" :class="{ failed: event.stage === 'failed' || event.stage === 'tool_failed' }">
            <div>
              <strong>{{ $t(event.label) }}</strong>
              <span v-if="event.tool" class="run-tool">{{ $t(tools[event.tool] || (event.server && event.server !== 'local' ? `${event.server} / ${event.tool}` : event.tool)) }}</span>
            </div>
            <div class="run-event-time">
              <time :datetime="event.at" :title="new Date(event.at).toLocaleString()">{{ offset(run.startedAt, event.at) }}</time>
              <span v-if="event.latencyMs != null">{{ event.latencyMs }} ms</span>
            </div>
          </li>
        </ol>
        <p v-else class="run-empty">{{ $t('正在等待执行事件') }}</p>
        <dl v-if="run.context" class="run-budget">
          <div><dt>{{ $t('上下文上限') }}</dt><dd>{{ run.context.window }}</dd></div>
          <div><dt>{{ $t('输入估算') }}</dt><dd>{{ run.context.estimatedInputTokens }}</dd></div>
          <div><dt>{{ $t('预留') }}</dt><dd>{{ run.context.reservedTokens }}</dd></div>
          <div><dt>{{ $t('输出上限') }}</dt><dd>{{ run.context.outputBudget }}</dd></div>
        </dl>
      </el-tab-pane>
      <el-tab-pane v-if="run.kind === 'harness'" :label="`${$t('知识命中')} · ${run.knowledge?.citations.length ?? '—'}`" name="knowledge">
        <template v-if="run.knowledge?.searches.length">
          <ul class="run-searches">
            <li v-for="(search, index) in run.knowledge.searches" :key="index">
              <span v-if="search.failed" class="search-failure">{{ $t('检索失败') }}</span>
              <span v-else>{{ search.mode }} · {{ $t('命中') }} {{ search.hitCount }} {{ $t('段') }}</span>
              <span v-if="search.rerankStatus">{{ $t(rerankStates[search.rerankStatus] || search.rerankStatus) }}</span>
              <span v-if="search.graphStatus">{{ $t(graphStates[search.graphStatus] || search.graphStatus) }}</span>
            </li>
          </ul>
          <ol v-if="run.knowledge.citations.length" class="run-citations">
            <li v-for="hit in run.knowledge.citations" :key="hit.citation">
              <strong>[{{ $t('资料') }}{{ hit.citation }}] {{ hit.title || hit.source }}</strong>
              <p v-if="hit.title && hit.source && hit.title !== hit.source">{{ hit.source }}</p>
              <small v-if="hit.locator">{{ hit.locator }}</small>
            </li>
          </ol>
          <p v-else-if="run.knowledge.searches.some(search => !search.failed)" class="run-empty">{{ $t('本次检索未命中已审核片段') }}</p>
        </template>
        <p v-else class="run-empty">{{ $t(run.knowledge ? '本次未调用知识检索' : '暂无知识命中记录') }}</p>
      </el-tab-pane>
    </el-tabs>
    <dl class="run-metrics">
      <div><dt>{{ $t('模型尝试') }}</dt><dd>{{ run.modelAttempts }}</dd></div>
      <div><dt>{{ $t('工具尝试') }}</dt><dd>{{ run.toolAttempts }}</dd></div>
      <div v-if="run.promptTokens != null"><dt>{{ $t('输入 / 输出 Token') }}</dt><dd>{{ run.promptTokens }} / {{ run.completionTokens }}</dd></div>
    </dl>
  </template>
</template>

<style scoped>
.run-heading { display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap }
.run-heading h2 { margin: 0; font-size: 17px }
.run-meta, .run-empty { color: var(--el-text-color-secondary); font-size: 13px; line-height: 1.6 }
.run-meta { margin: 8px 0; overflow-wrap: anywhere }
.run-empty { margin: 22px 0; text-align: center }
.run-tabs :deep(.el-tabs__item) { padding-inline: 8px; font-size: 13px }
.run-clarification, .run-answer { margin: 0 0 12px; padding: 12px; border-radius: 8px; font: inherit; font-size: 14px; line-height: 1.8 }
.run-answer { max-height: 440px; overflow: auto; white-space: pre-wrap; overflow-wrap: anywhere; background: var(--el-fill-color-light) }
.run-clarification { background: var(--el-color-warning-light-9) }
.run-events, .run-searches, .run-citations { list-style: none; margin: 0 0 14px; padding: 0 }
.run-events li { display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; padding: 10px 0; border-bottom: 1px solid var(--el-border-color-lighter); font-size: 13px }
.run-events .failed strong { color: var(--el-color-danger) }
.run-tool, .run-citations small { display: block; margin-top: 3px; overflow-wrap: anywhere; color: var(--el-text-color-secondary) }
.run-event-time { display: grid; gap: 3px; flex: none; text-align: end; color: var(--el-text-color-secondary); font-size: 12px; font-variant-numeric: tabular-nums }
.run-searches li { display: flex; flex-wrap: wrap; gap: 4px 12px; padding: 6px 0; color: var(--el-text-color-secondary); font-size: 12px }
.search-failure { color: var(--el-color-danger) }
.run-citations li { margin-top: 10px; padding: 9px 11px; border: 1px solid var(--el-border-color-light); border-radius: 8px; font-size: 13px; overflow-wrap: anywhere }
.run-citations p { margin: 4px 0 0; color: var(--el-text-color-secondary) }
.run-recommendation-slot { display: grid; grid-template-columns: max-content minmax(0, 1fr); gap: 4px 10px; margin: 8px 0 0; }
.run-recommendation-slot dt { color: var(--el-text-color-secondary); }
.run-recommendation-slot dd { margin: 0; overflow-wrap: anywhere; }
.run-budget, .run-metrics { display: flex; flex-wrap: wrap; gap: 6px 16px; margin: 8px 0 0; padding: 10px 0 0; border-top: 1px solid var(--el-border-color-light); font-size: 12px }
.run-budget dt, .run-metrics dt { color: var(--el-text-color-secondary) }
.run-budget dd, .run-metrics dd { margin: 3px 0 0; font-weight: 650; font-variant-numeric: tabular-nums }
</style>
