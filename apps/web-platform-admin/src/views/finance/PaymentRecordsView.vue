<script setup lang="ts">
import { onMounted, ref } from 'vue'
import PageHeader from '@/components/PageHeader.vue'
import client from '@/api/client'
import {money,paymentStatus,refundStatus,orderType} from '../../../../../packages/wallet/contracts'

interface RecordRow {
  paymentNo:string
  orderNo:string
  orderType:string
  channel:'stripe'|'mock'
  live:boolean
  amountCents:number
  status:string
  refundStatus:string
  refundedCents:number
  dispute:string
  checkedAt:string
  createdAt:string
}
const rows=ref<RecordRow[]>([])
const search=ref(''), page=ref(1), more=ref(false), busy=ref(false), error=ref('')
async function load(target:number, paymentNo?:string){
  if(busy.value)return
  busy.value=true
  error.value=''
  try{
    if(paymentNo)await client.post('/payments/reconciliation',{paymentNo})
    const data=await client.get<{items:RecordRow[];hasMore:boolean}>('/payments/reconciliation',{params:{page:target,no:search.value.trim()}})
    rows.value=data.items
    more.value=data.hasMore
    page.value=target
  }catch(e){
    error.value=e instanceof Error?e.message:'收支记录暂时无法加载'
  }finally{
    busy.value=false
  }
}
onMounted(() => load(1))
</script>

<template>
  <div class="dfx-page payments">
    <PageHeader :title="$t('支付对账与退款')">
      <router-link to="/commerce/returns">{{ $t('退货退款管理') }}</router-link>
    </PageHeader>
    <form @submit.prevent="load(1)">
      <el-input :aria-label="$t('订单号或支付单号')" v-model="search" clearable maxlength="64" :placeholder="$t('订单号或支付单号')" />
      <el-button native-type="submit" :loading="busy">{{ $t('查询') }}</el-button>
    </form>
    <p v-if="error" role="alert">{{ $t(error) }}</p>
    <p v-else-if="!busy&&!rows.length">{{ $t('暂无收支记录') }}</p>
    <article v-for="row in rows" :key="row.paymentNo">
      <div>
        <strong>{{ $t(orderType[row.orderType] || row.orderType) }} · {{ row.orderNo }}</strong>
        <small>{{ row.paymentNo }} · {{ row.createdAt }}</small>
      </div>
      <div>
        <strong>{{ money(row.amountCents) }}</strong>
        <small>{{ row.channel==='mock'?$t('模拟收支'):row.live?'Stripe':$t('Stripe 测试') }}</small>
      </div>
      <div>
        <span>{{ $t(row.status==='partially_refunded'||(row.refundedCents>0 && row.refundedCents<row.amountCents)?'部分退款':paymentStatus[row.status]||row.status) }}</span>
        <small v-if="row.refundedCents">{{ $t('已退') }} {{ money(row.refundedCents) }} · {{ $t('净收') }} {{ money(row.amountCents-row.refundedCents) }}</small>
        <small v-else-if="row.refundStatus">{{ $t(refundStatus[row.refundStatus]||row.refundStatus) }}</small>
        <small v-if="row.dispute" class="issue">{{ $t('需复核') }} · {{ row.dispute }}</small>
        <small v-if="row.checkedAt">{{ $t('上次核对') }} {{ row.checkedAt }}</small>
      </div>
      <el-button v-if="row.channel==='stripe'&&row.status!=='closed'" :disabled="busy" @click="load(page,row.paymentNo)">{{ $t('核对 Stripe') }}</el-button>
    </article>
    <footer v-if="page>1||more">
      <el-button :disabled="busy||page===1" @click="load(page-1)">{{ $t('上一页') }}</el-button>
      <span>{{ page }}</span>
      <el-button :disabled="busy||!more" @click="load(page+1)">{{ $t('下一页') }}</el-button>
    </footer>
  </div>
</template>

<style scoped>
.payments{min-width:0;overflow-wrap:anywhere}
article>div{min-width:0}
form,footer{display:flex;gap:12px;align-items:center;margin:16px 0 4px;flex-wrap:wrap}
form .el-input{max-width:360px;flex:1 1 220px}
article{display:grid;grid-template-columns:2fr 1fr 1.3fr auto;align-items:center;gap:12px;padding:16px 0;border-bottom:1px solid var(--el-border-color-lighter);overflow-wrap:anywhere}
small{display:block;color:var(--el-text-color-secondary);margin-top:5px}
.issue,[role=alert]{color:var(--el-color-danger)}
@media(max-width:740px){article{grid-template-columns:1fr auto}}
</style>
