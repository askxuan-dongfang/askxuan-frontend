<script setup lang="ts">
import {ref,onMounted} from 'vue'
import {ElMessage,ElMessageBox} from '@/i18n'
import {t} from '../../../../../packages/localization/language'
import {agentOperationsApi as api,type AgentIssue} from '@/api/agentOperations'
import {feedbackLabels} from './studio'
defineProps<{skillName:(id:string)=>string}>()
const emit=defineEmits<{review:[item:AgentIssue];retest:[item:AgentIssue]}>()
const state=ref<'open'|'resolved'>('open'),items=ref<AgentIssue[]>([]),busy=ref(false),error=ref(false)
const page=ref(1),more=ref(false)
async function load(target=1){
 if(busy.value)return
 error.value=false;busy.value=true
 await api.issues(state.value,target).then(res=>{items.value=res.list;more.value=res.hasMore;page.value=target},()=>{error.value=true;items.value=[]}).finally(()=>{busy.value=false})
}
async function change(item:AgentIssue){
 const resolving=item.status==='open'
 let resolution=''
 if(resolving){
   const result=await ElMessageBox.prompt(t('记录核对结果和处理方式，不填写用户隐私资料。'),t('标记已处理'),{
     inputType:'textarea',inputPlaceholder:t('填写处理结果'),inputValidator:value=>!!value?.trim()&&value.length<=500||t('请填写 1 至 500 字'),
     confirmButtonText:t('确认'),cancelButtonText:t('取消')
   }).catch(()=>undefined)
   if(!result)return
   resolution=result.value.trim()
 }
 busy.value=true
 const updated=await api.reviewIssue(item.id,resolving?'resolved':'open',resolution).then(()=>true,()=>false)
 busy.value=false
 if(updated){ElMessage.success(t('处理状态已更新'));await load(items.value.length===1?Math.max(1,page.value-1):page.value)}
}
onMounted(()=>load())
</script>
<template>
 <section class="inbox ops-card" v-loading="busy">
  <header><h2>{{ $t('问题反馈') }}</h2><div><el-radio-group v-model="state" :disabled="busy" @change="load()"><el-radio-button value="open">{{ $t('待处理') }}</el-radio-button><el-radio-button value="resolved">{{ $t('已处理') }}</el-radio-button></el-radio-group><el-button text @click="load(page)">{{ $t('刷新') }}</el-button></div></header>
  <p>{{ $t('用户反馈仅包含主动提交的内容和关联编号。请用合成资料复现。') }}</p>
  <el-alert v-if="error" type="error" :closable="false" :title="$t('反馈加载失败，请刷新后重试')"/>
  <el-empty v-else-if="!items.length&&!busy" :description="$t(state==='open'?'暂无待处理反馈':'暂无已处理反馈')"/>
  <article v-for="item in items" :key="item.id">
   <strong>{{ $t(feedbackLabels[item.category]||item.category) }}</strong> · {{ $t(skillName(item.skillCode)) }}
   <div class="meta">{{ $t(item.debugId?'管理员试答':'用户问事') }} · #{{ item.id }} · {{ item.createdAt }}</div>
   <p v-if="item.note">{{ item.note }}</p><p v-if="item.resolution">{{ $t('处理结果') }} · {{ item.resolution }}</p>
   <div class="actions"><el-button v-if="item.runId||item.debugId" link type="primary" @click="emit('review',item)">{{ $t(item.debugId?'查看试答':'查看工具轨迹') }}</el-button>
    <el-button link type="primary" @click="emit('retest',item)">{{ $t('去复测') }}</el-button>
    <el-button :disabled="busy" @click="change(item)">{{ $t(item.status==='open'?'标记已处理':'重新打开') }}</el-button></div>
  </article>
  <footer v-if="page>1||more"><el-button :disabled="page===1" @click="load(page-1)">{{ $t('上一页') }}</el-button>{{page}}<el-button :disabled="!more" @click="load(page+1)">{{ $t('下一页') }}</el-button></footer>
 </section>
</template>
<style scoped>
.inbox{display:grid;gap:16px;min-width:0}.inbox header,.actions,.inbox footer{display:flex;align-items:center;gap:12px;justify-content:space-between;flex-wrap:wrap}.inbox article{padding:16px 0;border-top:1px solid var(--el-border-color-lighter);overflow-wrap:anywhere}.inbox h2,.inbox p{margin:0}.inbox p{white-space:pre-wrap;line-height:1.75;font-size:14px}.meta,.inbox>p{color:var(--el-text-color-secondary);font-size:13px;line-height:2}.actions{justify-content:flex-start;margin-top:12px}.actions .el-button{margin:0}
</style>
