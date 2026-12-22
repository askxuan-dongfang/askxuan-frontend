<script setup lang="ts">
import {ref,computed,onMounted} from 'vue'
import ProviderAffiliation from './ProviderAffiliation.vue'
import { normalizeBelief } from '../affiliation'
const props=defineProps<{token:string;kind:'master'|'temple'}>()
const emit=defineEmits<{exit:[]}>()
const app=ref<any>(),busy=ref(false),error=ref(''),notice=ref(''),history=ref<any[]>([])
const affiliation=ref<InstanceType<typeof ProviderAffiliation>>()
const editable=computed(()=>['draft','rejected'].includes(app.value?.status))
const labels:Record<string,string>={draft:'待完善资料',submitted:'平台审核中',rejected:'请补充材料',approved:'已通过审核'}
async function call(path:string,body?:unknown){const r=await fetch('/api/v1/auth/onboarding/'+path,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+props.token,...(body instanceof FormData?{}:{'Content-Type':'application/json'})},body:body?(body instanceof FormData?body:JSON.stringify(body)):undefined});const d=await r.json();if(d.code!==0)throw new Error([40101,40102].includes(d.code)?'登录状态已失效或身份已更新，请退出后重新登录查看最新结果':d.message||'操作未完成');return d.data}
async function load(){error.value='';try{app.value=await call('application');app.value.profile={name:'',legalName:'',contact:'',region:'',address:'',belief:'',sect:'',position:'',registrationNumber:'',description:'',evidenceIds:[],traditionCodes:[],...app.value.profile};app.value.profile.belief=normalizeBelief(app.value.profile.belief);history.value=(await call('history?id='+app.value.id)).list}catch(e){error.value=(e as Error).message}}
async function save(submit:boolean){if(submit){const problem=affiliation.value?.validate(true)||(!affiliation.value?'标准宗派目录尚未就绪，请加载后再提交':'');if(problem){error.value=problem;return}}busy.value=true;error.value='';notice.value='';try{app.value=await call('application',{profile:app.value.profile,revision:app.value.revision,submit});notice.value=submit?'申请已提交，可在这里查看审核进度':'草稿已保存';await load()}catch(e){error.value=(e as Error).message}finally{busy.value=false}}
async function upload(e:Event){const input=e.target as HTMLInputElement;const f=input.files?.[0];if(!f)return;busy.value=true;error.value='';try{if(f.size>5*1024*1024)throw new Error('每份材料不能超过 5MB');const body=new FormData();body.append('file',f);const result=await call('evidence',body);app.value.profile.evidenceIds.push(result.id);notice.value='材料已上传，请保存草稿或提交申请'}catch(e){error.value=(e as Error).message}finally{input.value='';busy.value=false}}
async function download(id:string){try{const r=await fetch('/api/v1/auth/onboarding/evidence?id='+encodeURIComponent(id),{headers:{Authorization:'Bearer '+props.token}});if(!r.ok||r.headers.get('content-type')?.includes('json'))throw new Error('无法读取材料');const url=URL.createObjectURL(await r.blob());const a=document.createElement('a');a.href=url;a.download='认证材料';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000)}catch(e){error.value=(e as Error).message}}
onMounted(load)
</script>
<template><section class="work-application">
<header><p>{{ $t("问玄东方 · ") }}{{$t((kind==='temple' ? $t('寺院入驻') : $t('独立大师认证')))}}</p><h1>{{$t((app ? labels[app.status] : $t('正在加载申请')))}}</h1><p>{{$t((kind==='temple' ? $t('请由获得寺院授权的经办人填写机构资料。') : $t('请填写本人资料，审核通过后开通独立大师工作台。')))}}</p></header>
<p v-if="error" role="alert">{{$t(error)}}</p><p v-if="notice" role="status">{{$t(notice)}}</p>
<template v-if="app"><p v-if="app.reviewNote" class="review-note">{{ $t("审核意见：") }}{{$t(app.reviewNote)}}</p>
<p v-if="app.status==='approved'">{{ $t("审核已通过，请重新登录以进入工作台。") }}</p>
<form v-else @submit.prevent="save(true)"><fieldset :disabled="busy||!editable">
<label>{{$t((kind==='temple' ? $t('寺院名称') : $t('对外称呼／法名')))}}<input v-model="app.profile.name" required maxlength="64"/></label>
<label>{{$t((kind==='temple' ? $t('经办人姓名') : $t('本人姓名')))}}<input v-model="app.profile.legalName" required maxlength="64" autocomplete="name"/></label>
<label>{{ $t("联系电话") }}<input v-model="app.profile.contact" required maxlength="64" type="tel"/></label>
<label>{{ $t("所在地区") }}<input v-model="app.profile.region" required maxlength="64"/></label>
<ProviderAffiliation ref="affiliation" v-model:belief="app.profile.belief" v-model:codes="app.profile.traditionCodes" :disabled="busy||!editable"/>
<label>{{ $t("宗派补充说明（可选）") }}<input v-model="app.profile.sect" maxlength="32"/><small>{{ $t("保留历史资料文字；目录筛选以标准宗派关联为准。") }}</small></label>
<template v-if="kind==='temple'"><label>{{ $t("详细地址") }}<input v-model="app.profile.address" required maxlength="255"/></label><label>{{ $t("机构登记证号") }}<input v-model="app.profile.registrationNumber" required maxlength="100"/></label></template>
<label v-else>{{ $t("身份／职务") }}<input v-model="app.profile.position" required maxlength="32"/></label>
<label>{{$t((kind==='temple' ? $t('寺院简介') : $t('个人介绍与服务专长')))}}<textarea v-model="app.profile.description" maxlength="512" rows="4"/></label>
<label>{{ $t("证明材料") }}<input type="file" accept="image/png,image/jpeg,application/pdf" :disabled="busy||app.profile.evidenceIds.length>=8" @change="upload"/><small>{{$t((kind==='temple' ? $t('请提供机构登记证明、经办人身份证明及管理授权。') : $t('请提供本人身份证明及从业资质证明。')))}}{{ $t("支持 PDF、PNG、JPEG，每份不超过 5MB，最多 8 份；仅本人及平台审核人员可访问。") }}</small></label>
</fieldset>
<div v-for="(id,i) in app.profile.evidenceIds" :key="id" class="work-actions"><button type="button" @click="download(id)">{{ $t("查看材料 ") }}{{$t((Number(i) + 1))}}</button><button v-if="editable" type="button" :disabled="busy" @click="app.profile.evidenceIds.splice(i,1)">{{ $t("移除") }}</button></div>
<div v-if="editable" class="work-actions work-submit"><button type="button" :disabled="busy" @click="save(false)">{{ $t("保存草稿") }}</button><button type="submit" :disabled="busy">{{$t((busy ? $t('正在处理…') : $t('提交审核')))}}</button></div>
</form><details v-if="history.length"><summary>{{ $t("申请记录") }}</summary><p v-for="(event,i) in history" :key="i">{{$t(event.at)}} · {{$t(({save:'保存草稿',submit:'提交审核',approved:'审核通过',rejected:'退回补充'} as Record<string,string>)[event.action])}} {{$t(event.note)}}</p></details></template>
<div class="work-actions"><button type="button" :disabled="busy" @click="load">{{ $t("刷新进度") }}</button><button type="button" :disabled="busy" @click="emit('exit')">{{ $t("退出并返回登录") }}</button></div>
</section></template>
<style scoped>
.work-application {
  max-width: 720px;
  margin: 24px auto;
  padding: 24px;
  color: var(--wx-ink);
  background: var(--wx-surface);
  border: 1px solid var(--wx-rule);
  border-radius: var(--wx-corner);
  overflow-wrap: anywhere;
}
.work-application header { padding-bottom: 16px; margin-bottom: 20px; border-bottom: 1px solid var(--wx-rule); }
.work-application header p, .work-application small { color: var(--wx-secondary); font: var(--wx-note); }
.work-application h1 { margin-block: 6px; }
.work-application fieldset {
  border: 0;
  padding: 0;
  min-inline-size: 0;
  display: grid;
  grid-template-columns: repeat(2, minmax(0,1fr));
  gap: 18px;
}
.work-application label { display: grid; gap: 8px; min-width: 0; font: var(--wx-body); }
.work-application :is(input, select, textarea) {
  width: 100%;
  min-width: 0;
  min-height: var(--wx-hit);
  box-sizing: border-box;
  padding: 9px 12px;
  font: var(--wx-body);
  color: inherit;
  background: var(--wx-field);
  border: 1px solid var(--wx-field-edge);
  border-radius: var(--wx-corner);
}
.work-application :deep(.provider-affiliation),
.work-application label:has(textarea, [type=file]) { grid-column: 1/-1; }
.work-actions { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 16px; }
.work-application button {
  min-height: var(--wx-hit);
  padding: 8px 16px;
  border: 0;
  border-radius: var(--wx-corner);
  color: var(--wx-jade);
  background: var(--wx-field);
  cursor: pointer;
}
.work-application button[type=submit] { background: var(--wx-action); color: var(--wx-on-action); }
.work-application :disabled { opacity: .65; cursor: default; }
.work-application :focus-visible { outline: var(--wx-focus); outline-offset: 2px; }
.work-application [role=alert] { color: var(--wx-alert); }
.review-note { padding: 14px; border-left: 3px solid var(--wx-gold); background: var(--wx-field); }
@media (max-width: 540px) {
  .work-application { margin: 0; padding: 16px 16px max(16px,env(safe-area-inset-bottom)); border: 0; border-radius: 0; background: none; }
  .work-application fieldset { grid-template-columns: minmax(0,1fr); }
  .work-actions button { flex: 1 1 auto; }
}
</style>
<style scoped>
.work-application { color:var(--wx-ink); background:var(--wx-surface); }
.work-application header h1 { font:var(--wx-page); margin:8px 0; }
.work-application :is(input:not([type=checkbox]),textarea,select) { min-height:46px; font-size:16px; color:var(--wx-ink); background:var(--wx-field); }
.work-application .work-submit { position:sticky; bottom:0; z-index:2; display:flex; gap:12px; background:var(--wx-surface); padding:12px 0 max(12px,env(safe-area-inset-bottom)); }
.work-application .work-submit button { min-height:48px; flex:1; }
.work-application .work-submit button[type=submit] { color:var(--wx-on-action); background:var(--wx-action); }
.work-application :focus-visible { outline:var(--wx-focus); outline-offset:2px; }
.work-application :is(input,textarea,select) { scroll-margin-block:92px; }
@media (max-width:640px) { .work-application { padding:var(--wx-gutter); margin:0 auto; } }
</style>
