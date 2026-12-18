<script setup lang="ts">
defineProps<{readOnly?:boolean}>()
import {computed, onMounted, ref, onUnmounted} from 'vue'
import {ElMessage} from '@/i18n'
import {t} from '../../../../../packages/localization/language'
import client from '@/api/client'

interface Policy {
  revision:number;freeDaily:number;pointPrice:number;reportGift:number;chatMinute:number;chartMinute:number
  budgetCents:number;warningPercent:number;scopeFilter:boolean;inputRate:number;outputRate:number
}
interface Usage {label:string;purpose:string;attempts:number;tokens:number;costMicros:number;unmetered:number}
interface View {
  policy:Policy;day:number;costMicros:number;warning:boolean;paused:boolean;models:Usage[];users:Usage[];
  userId?:string;balance?:{dailyLimit:number;dailyRequests:number;pointCredits:number}
}
const url='/ai/admin/quota'
const view=ref<View>(),draft=ref<Policy>(),query=ref(''),busy=ref(false),failed=ref(false)
const dirty=computed(()=>JSON.stringify(view.value?.policy)!==JSON.stringify(draft.value))
const amount=computed({get:()=>(draft.value?.budgetCents??0)/100,set:(v:number)=>{if(draft.value)draft.value.budgetCents=Math.round(v*100)}})
const percent=computed(()=>view.value?.policy.budgetCents?Math.min(100,Math.floor(view.value.costMicros/(view.value.policy.budgetCents*100))):0)
const totals=computed(()=>view.value?.models.reduce((sum,row)=>({tokens:sum.tokens+row.tokens, missing:sum.missing+row.unmetered, attempts:sum.attempts+row.attempts}),{tokens:0,missing:0,attempts:0}))
const money=(micros:number)=>'¥'+(micros/1000000).toFixed(4)
const fields=[
  {key:'freeDaily',label:'每日免费问答',min:0,max:10000},
  {key:'pointPrice',label:'兑换 1 次所需积分',min:0,max:10000},
  {key:'reportGift',label:'每份已解锁报告赠送',min:0,max:1000},
  {key:'chatMinute',label:'问答每分钟',min:1,max:600},
  {key:'chartMinute',label:'排盘每分钟',min:1,max:600}
] as const
const purpose:Record<string,string>={chat:'问答',report:'报告',vision:'户型识别'}
async function update(action:'load'|'policy'='load',id=view.value?.userId||''){
 if(busy.value)return
 if(id&&!/^[1-9]\d{0,18}$/.test(id)){ElMessage.warning(t('请输入正确的用户 ID'));return}
 busy.value=true
 const suffix=id?'?userId='+id:''
 const request=action==='load'?client.get<View>(url+suffix):
   client.put<View>(url+suffix,draft.value)
 await request.then(data=>{
   view.value=data;draft.value={...data.policy};query.value=data.userId||'';failed.value=false
   if(action!=='load')ElMessage.success(t('已保存'))
 },()=>{failed.value=true}).finally(()=>{busy.value=false})
}
let timer:number
onMounted(()=>{
 void update()
 timer=window.setInterval(()=>{if(!document.hidden&&!busy.value&&!dirty.value&&query.value===(view.value?.userId||''))void update()},60000)
})
onUnmounted(()=>window.clearInterval(timer))
</script>

<template>
<div class="quota" v-loading="busy">
  <div class="quota-bar"><h2>{{ $t(readOnly ? '用量与成本' : '问答额度与预算') }}</h2>
    <el-button :disabled="busy||dirty" @click="update()">{{ $t('刷新') }}</el-button>
  </div>
  <el-alert v-if="failed" type="error" :closable="false" :title="$t('请求未完成，请重试或刷新以核对当前设置')" />
  <template v-if="view&&draft&&totals">
    <el-alert v-if="view.warning" :type="view.paused?'error':'warning'" :closable="false"
      :title="view.paused?$t('已达今日预算，免费问答已暂停'):$t('今日用量达到预警线')+' '+view.policy.warningPercent+'%'" />
    <div class="metrics">
      <div><span>{{ $t('今日估算用量') }}</span><b>{{ money(view.costMicros) }}</b>
        <small v-if="view.policy.budgetCents">{{ $t('日预算') }} ¥{{ (view.policy.budgetCents/100).toFixed(2) }} · {{percent}}%</small>
        <small v-else>{{ $t('仅统计，未设置预算') }}</small>
        <el-progress v-if="view.policy.budgetCents" :percentage="percent" :status="view.paused?'exception':view.warning?'warning':undefined" :show-text="false" />
      </div>
      <div><span>{{ $t('已记录请求') }}</span><b>{{ totals.attempts.toLocaleString() }}</b><small>{{ $t('含报告、重试与图片识别') }}</small></div>
      <div><span>Token</span><b>{{ totals.tokens.toLocaleString() }}</b><small>{{ $t('未返回用量') }} {{ totals.missing }}</small></div>
    </div>
    <section v-if="!readOnly">
      <div class="quota-bar"><h3>{{ $t('使用规则') }}</h3>
        <div><el-button :disabled="!dirty||busy" @click="draft={...view.policy}">{{ $t('重置') }}</el-button>
        <el-button type="primary" :disabled="!dirty||busy" @click="update('policy')">{{ $t('保存规则') }}</el-button></div></div>
      <el-form :model="draft" label-position="top" class="rules">
        <el-form-item v-for="item in fields" :key="item.key" :label="$t(item.label)">
          <el-input-number v-model="draft[item.key]" controls-position="right" :min="item.min" :max="item.max" :precision="0" :aria-label="$t(item.label)"/>
        </el-form-item>
        <el-form-item :label="$t('过滤明显无关的请求')"><el-switch v-model="draft.scopeFilter" :aria-label="$t('过滤明显无关的请求')"/></el-form-item>
      </el-form>
      <p>{{ $t('先用报告赠送次数，再用每日免费次数，最后用积分兑换的次数。只有免费次数每天北京时间零点重置。兑换单价设为 0 可关闭新兑换。') }}</p>
      <el-form label-position="top" class="rules">
        <el-form-item :label="$t('全站日预算（元）')"><el-input-number v-model="amount" :min="0" :precision="2" :max="1000000" controls-position="right" /></el-form-item>
        <el-form-item :label="$t('预警线（%）')"><el-input-number v-model="draft.warningPercent" :min="1" :max="99" :precision="0" controls-position="right" /></el-form-item>
        <el-form-item :label="$t('输入单价（元／百万 Token）')"><el-input-number v-model="draft.inputRate" :min="0.0001" :max="100000" :precision="4" controls-position="right" /></el-form-item>
        <el-form-item :label="$t('输出单价（元／百万 Token）')"><el-input-number v-model="draft.outputRate" :min="0.0001" :max="100000" :precision="4" controls-position="right" /></el-form-item>
      </el-form>
      <p>{{ $t('按统一单价估算用户侧请求，改价只影响后续记录。预算填 0 时仅统计。达到预算后暂停免费问答，赠送和已兑换次数仍可用。') }}</p>
    </section>
    <section>
      <h3>{{ $t('今日模型消耗') }}</h3>
      <el-table :data="view.models" :empty-text="$t('今日暂无记录')">
        <el-table-column prop="label" :label="$t('模型')" min-width="180" show-overflow-tooltip/>
        <el-table-column :label="$t('用途')" min-width="95"><template #default="{row}">{{ $t(purpose[row.purpose]||row.purpose) }}</template></el-table-column>
        <el-table-column prop="attempts" :label="$t('请求数')" align="right"/>
        <el-table-column prop="tokens" label="Token" align="right" min-width="115"/>
        <el-table-column prop="unmetered" :label="$t('未返回用量')" align="right" min-width="110"/>
        <el-table-column :label="$t('估算用量')" align="right" min-width="115"><template #default="{row}">{{ money(row.costMicros) }}</template></el-table-column>
      </el-table>
    </section>
    <section>
      <div class="quota-bar"><h3>{{ $t('用户用量') }}</h3>
        <form class="actions" @submit.prevent="update('load',query.trim())">
          <el-input v-model="query" clearable maxlength="19" inputmode="numeric" :placeholder="$t('用户 ID')" :disabled="busy||dirty"/>
          <el-button native-type="submit" :disabled="busy||dirty">{{ $t('查询') }}</el-button>
          <el-button v-if="view.userId" :disabled="busy||dirty" @click="update('load','')">{{ $t('查看全部') }}</el-button>
        </form></div>
      <div v-if="view.userId&&view.balance" class="actions">
        <strong>ID {{view.userId}}</strong>
        <span>{{ $t('今日免费已用') }} {{view.balance.dailyRequests}} / {{view.balance.dailyLimit}}</span>
        <span>{{ $t('积分兑换剩余') }} {{view.balance.pointCredits}}</span>
      </div>
      <p v-else>{{ $t('按今日估算用量显示前 50 位，输入用户 ID 可查询。') }}</p>
      <el-table :data="view.users" :empty-text="$t('今日暂无记录')">
        <el-table-column :label="$t('用户 ID')" min-width="130"><template #default="{row}"><el-button link type="primary" :disabled="dirty||busy" @click="update('load',row.label)">{{row.label}}</el-button></template></el-table-column>
        <el-table-column prop="attempts" :label="$t('请求数')" align="right"/>
        <el-table-column prop="tokens" label="Token" align="right" min-width="120"/>
        <el-table-column :label="$t('估算用量')" align="right" min-width="130"><template #default="{row}">{{ money(row.costMicros) }}</template></el-table-column>
      </el-table>
    </section>
  </template>
</div>
</template>

<style scoped>
.quota{display:grid;gap:18px;min-width:0;grid-template-columns:minmax(0,1fr);color:var(--el-text-color-primary)}
h2,h3,p{margin:0}h2{font-size:20px}h3{font-size:17px}
.quota-bar,.actions{display:flex;flex-wrap:wrap;gap:12px;align-items:center}.quota-bar{justify-content:space-between}
.actions .el-button+.el-button{margin-left:0}.actions .el-input,.actions .el-input-number{width:152px}
section,.metrics>div{padding:20px;border-radius:12px;border:1px solid var(--el-border-color-light);background:var(--el-bg-color)}
section{display:grid;grid-template-columns:minmax(0,1fr);gap:16px}
.metrics,.rules{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(205px,100%),1fr));gap:14px}
.metrics>div{display:grid;align-content:start;gap:8px}.metrics b{font-size:26px;font-variant-numeric:tabular-nums}
.rules .el-input-number{width:100%}.rules .el-form-item{margin-bottom:0}
p,small,.metrics span{color:var(--el-text-color-regular);line-height:1.65;font-size:14px}
.rules+p{font-size:13px}.quota :deep(.el-table){min-width:0}
</style>
