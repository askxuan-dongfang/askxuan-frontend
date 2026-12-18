<script setup lang="ts">
import type {DebugRun} from '@/api/agentOperations'
defineProps<{candidate?:DebugRun;online?:DebugRun;question?:string;busy:boolean;allowed:boolean;stale:boolean}>()
defineEmits<{compare:[];edit:[]}>()
</script>
<template>
 <section class="ops-card compare">
  <header><h2>{{ $t('同题对比') }}</h2>
    <div><el-button @click="$emit('edit')">{{ $t('回到试答') }}</el-button>
    <el-button type="primary" :disabled="!allowed" :loading="busy" @click="$emit('compare')">{{ $t('用线上配置再答一次') }}</el-button></div>
  </header>
  <el-alert v-if="stale" :closable="false" type="warning" :title="$t('配置或资料已变化，请重新试答。')"/>
  <p v-if="!candidate">{{ $t('修改助手后先试答一次，再用同一问题和资料对照线上配置。') }}</p>
  <template v-else>
   <p>{{question || $t('完整专题试读')}}</p>
   <p class="muted">{{ $t('重新试答会调用模型。随机抽取和实时查询结果可能变化。') }}</p>
   <div class="pair">
    <article v-for="(r,i) in [online,candidate]" :key="i">
      <h3>{{ $t(i ? (candidate.source==='preview' ? '本次修改' : '已保存配置') : '生效中') }}<small v-if="!i&&candidate.liveVersion"> v{{candidate.liveVersion}}</small></h3>
      <template v-if="r">
       <div class="muted">{{r.model}} · {{r.latencyMs==null?'—':(r.latencyMs/1000).toFixed(1)+' s'}} · {{(r.promptTokens||0)+(r.completionTokens||0)}} Token</div>
       <div class="muted">{{ $t('工具调用') }} {{r.toolAttempts}} · {{ $t('知识引用') }} {{r.knowledge?.citations?.length ?? '—'}}</div>
       <p v-if="r.error" role="alert">{{$t(r.error)}}</p><p v-else>{{r.result||r.clarification||$t('正在生成…')}}</p>
      </template>
      <p v-else>{{ $t('还未用线上配置试答。') }}</p>
    </article>
   </div>
  </template>
 </section>
</template>
<style scoped>
.compare header,.compare header>div{display:flex;flex-wrap:wrap;justify-content:space-between;gap:10px;align-items:center}.compare .el-button{margin:0}.compare h2,.compare h3{margin:0}.pair{display:grid;grid-template-columns:1fr 1fr;gap:14px}.pair article{background:var(--el-fill-color-light);border-radius:12px;padding:18px;min-width:0}.pair article:last-child{background:var(--el-color-primary-light-9)}.compare p{white-space:pre-wrap;overflow-wrap:anywhere;line-height:1.8}.muted{font-size:13px;color:var(--el-text-color-regular);margin:6px 0}.compare [role=alert]{color:var(--el-color-danger)}@media(max-width:850px){.pair{grid-template-columns:1fr}}
</style>
