<script setup lang="ts">
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'
import CatalogTranslationButton from '../../../../../packages/admin-ui/components/CatalogTranslationButton.vue'
import { catalogTranslations } from '@/api/catalogTranslations'
import { useAuthStore } from '@/stores/auth'
import { hasPlatformPermission } from '@/router/access'

import StatCard from '@/components/StatCard.vue'
import PageHeader from '@/components/PageHeader.vue'
import { isAdminSessionExpired } from '@/api/client'
import { computed, onMounted, reactive, ref } from 'vue'

import 'element-plus/es/components/message/style/css'
import 'element-plus/es/components/message-box/style/css'
import 'element-plus/es/components/loading/style/css'
import client from '@/api/client'
import ImageUploader from '@/components/ImageUploader.vue'
interface Product { id:number; name:string; category:string; description:string; image:string; pointsPrice:number; stock:number; status:string; version:number }
interface Order { id:number; orderNo:string; productName:string; quantity:number; pointsTotal:number; status:string; receiver:string; mobile:string; address:string; carrier:string; trackingNo:string; createdAt:string }
import { useRoute } from 'vue-router'
const route = useRoute()
const auth = useAuthStore()
const split = computed(() => auth.roles.includes('platform_super'))
const canTranslate = computed(() => hasPlatformPermission(auth.roles, auth.access, 'platform.points.write', ['platform_super', 'shop_admin']))
const keyword=ref(''), status=ref(''), loaded=ref(false)
const products=ref<Product[]>([]), orders=ref<Order[]>([])
const report=reactive({productCount:0,orderCount:0,pointsSpent:0,pendingCount:0})
const tab=ref(route.name === 'PlatformPointsOrders' ? 'orders' : 'products'), page=ref(1), busy=ref(false), error=ref(''), editing=ref(false), shipping=ref<Order|null>(null)
const form=reactive<Product>({id:0,name:'',category:'',description:'',image:'',pointsPrice:1,stock:0,status:'draft',version:0})
const shipment=reactive({carrier:'',trackingNo:''})
const labels:Record<string,string>={draft:'草稿',on_sale:'上架',off_sale:'下架',pending:'待发货',shipped:'已发货',completed:'已完成',cancelled:'已取消'}
async function load(){busy.value=true;error.value='';try{const [r,rows]=await Promise.all([client.get<typeof report>('/admin/points/report'),client.get<Product[]|Order[]>(`/admin/points/${tab.value}`,{params:{page:page.value,keyword:keyword.value,status:status.value}})]);Object.assign(report,r);loaded.value=true;if(tab.value==='products')products.value=rows as Product[];else orders.value=rows as Order[]}catch(e){error.value=e instanceof Error?e.message:'加载失败'}finally{busy.value=false}}
function edit(p?:Product){Object.assign(form,p||{id:0,name:'',category:'',description:'',image:'',pointsPrice:1,stock:0,status:'draft',version:0});editing.value=true}
async function save() {
  if (!form.name.trim() || !Number.isInteger(form.pointsPrice) || form.pointsPrice < 1 || !Number.isInteger(form.stock) || form.stock < 0) {
    ElMessage.error(uiText('请填写商品名称、正整数积分价格和非负整数库存'))
    return
  }
  busy.value = true
  try {
    const saved = form.id
      ? await client.put<Product>(`/admin/points/products/${form.id}`, form)
      : await client.post<Product>('/admin/points/products', form)
    editing.value = false
    ElMessage.success(uiText('商品已保存'))
    catalogTranslations.queueAfterSave('points-product', saved.id)
    await load()
  } catch (e) {
    if (isAdminSessionExpired(e)) return
    error.value = e instanceof Error ? e.message : '操作失败'
    ElMessage.error(uiText(error.value))
  } finally {
    busy.value = false
  }
}
async function cancel(o:Order){try{await ElMessageBox.confirm((uiText("取消 ") + String(o.orderNo) + uiText("，退回 ") + String(o.pointsTotal) + uiText(" 积分并恢复库存？")),uiText('取消兑换'))}catch{return}busy.value=true;try{await client.post(`/admin/points/orders/${o.id}/cancel`);await load()}catch(e){ if (isAdminSessionExpired(e)) return;error.value=e instanceof Error?e.message:'操作失败';ElMessage.error(uiText(error.value))}finally{busy.value=false}}
function openShip(o:Order){shipping.value=o;shipment.carrier='';shipment.trackingNo=''}
async function ship(){if(!shipping.value||!shipment.carrier.trim()||!shipment.trackingNo.trim()){ElMessage.error(uiText('请填写物流公司和运单号'));return}busy.value=true;try{await client.post(`/admin/points/orders/${shipping.value.id}/ship`,shipment);shipping.value=null;await load()}catch(e){ if (isAdminSessionExpired(e)) return;error.value=e instanceof Error?e.message:'操作失败';ElMessage.error(uiText(error.value))}finally{busy.value=false}}
function switchTab(){page.value=1;status.value='';keyword.value='';void load()}
onMounted(() => {
  if (tab.value === 'orders' && route.query.status === 'pending') status.value = 'pending'
  void load()
})
</script>
<template>
  <div class="page-wrap points-page">
    <PageHeader :title="$t(split ? (tab === 'orders' ? '积分兑换单' : '积分商品') : '积分商城')" :subtitle='$t("独立商品、库存与兑换订单；使用积分兑换，报表独立计算。")'><router-link v-if="split" :to="tab === 'orders' ? '/commerce/points-mall' : '/commerce/points-orders'">{{ $t(tab === 'orders' ? '积分商品' : '积分兑换单') }}</router-link><el-button :loading="busy" @click="load">{{ $t("刷新数据") }}</el-button></PageHeader>
    <div class="metrics"><StatCard :label='$t("积分商品")' :value="loaded?report.productCount:'—'"/><StatCard :label='$t("兑换订单")' :value="loaded?report.orderCount:'—'"/><StatCard :label='$t("已兑换积分（扣除取消）")' :value="loaded?report.pointsSpent:'—'"/><StatCard :label='$t("待发货")' :value="loaded?report.pendingCount:'—'"/></div>
    <el-alert v-if="error" :title="$t(error)" type="error" show-icon :closable="false"/>
    <div class="df-card"><el-tabs v-if="!split" v-model="tab" @tab-change="switchTab"><el-tab-pane name="products" :label='$t("积分商品")'/><el-tab-pane name="orders" :label='$t("兑换订单")'/></el-tabs>
    <div class="toolbar"><el-input v-model="keyword" clearable :placeholder='$t("搜索商品、分类或兑换单号")' :aria-label='$t("积分商城搜索")' style="max-width:300px" @keyup.enter="page=1;load()"/><el-select v-model="status" clearable :placeholder='$t("全部状态")' style="width:160px" @change="page=1;load()"><el-option v-for="key in (tab==='products'?['draft','on_sale','off_sale']:['pending','shipped','completed','cancelled'])" :key="key" :label="$t(labels[key])" :value="key"/></el-select><el-button @click="page=1;load()">{{ $t("查询") }}</el-button><el-button v-if="tab==='products'" type="primary" @click="edit()">{{ $t("新增积分商品") }}</el-button><el-button :loading="busy" @click="load">{{ $t("刷新") }}</el-button></div>
    <el-table v-if="tab==='products'" :data="products" v-loading="busy" :empty-text='$t("暂无积分商品，请新增商品后上架")'>
      <el-table-column :label='$t("商品")' min-width="220"><template #default="{row}"><div class="product-cell"><img v-if="row.image" :src="row.image" alt=""/><div><strong>{{$t(row.name)}}</strong><small>{{$t((row.category || $t('未分类')))}}</small></div></div></template></el-table-column><el-table-column prop="category" :label='$t("独立分类")' min-width="100"/><el-table-column prop="pointsPrice" :label='$t("积分价格")' width="100"/><el-table-column prop="stock" :label='$t("库存")' width="90"/><el-table-column :label='$t("状态")' width="90"><template #default="{row}">{{$t(labels[row.status])}}</template></el-table-column>
      <el-table-column :label='$t("操作")' width="165">
        <template #default="{row}">
          <el-button link type="primary" @click="edit(row as Product)">{{ $t("编辑 / 上下架") }}</el-button>
          <CatalogTranslationButton v-if="canTranslate" :key="row.id" :api="catalogTranslations" kind="points-product" :record-id="row.id" link />
        </template>
      </el-table-column>
    </el-table>
    <el-table v-else :data="orders" v-loading="busy" :empty-text='$t("暂无兑换订单")'>
      <el-table-column prop="orderNo" :label='$t("兑换单号")' min-width="240"/><el-table-column prop="productName" :label='$t("商品")' min-width="130"/><el-table-column prop="quantity" :label='$t("数量")' width="70"/><el-table-column prop="pointsTotal" :label='$t("积分")' width="90"/><el-table-column :label='$t("收货信息")' min-width="220"><template #default="{row}">{{$t(row.receiver)}} {{row.mobile}}<br/>{{row.address}}</template></el-table-column><el-table-column :label='$t("状态 / 物流")' min-width="150"><template #default="{row}">{{$t(labels[row.status])}}<br/>{{$t(row.carrier)}} {{$t(row.trackingNo)}}</template></el-table-column><el-table-column prop="createdAt" :label='$t("兑换时间")' min-width="170"/><el-table-column :label='$t("操作")' width="140" fixed="right"><template #default="{row}"><template v-if="row.status==='pending'"><el-button link type="primary" :disabled="busy" @click="openShip(row as Order)">{{ $t("发货") }}</el-button><el-button link type="danger" :disabled="busy" @click="cancel(row as Order)">{{ $t("取消") }}</el-button></template></template></el-table-column>
    </el-table>
    <div class="aui-pagination"><el-button :disabled="page===1||busy" @click="page--;load()">{{ $t("上一页") }}</el-button><span>{{ $t("第 ") }}{{$t(page)}}{{ $t(" 页") }}</span><el-button :disabled="busy||(tab==='products'?products.length:orders.length)<20" @click="page++;load()">{{ $t("下一页") }}</el-button></div>
    </div>
    <el-dialog v-model="editing" :title="$t((form.id ? $t('编辑积分商品') : $t('新增积分商品')))" width="min(600px, 94vw)" :close-on-click-modal="false" append-to-body>
      <el-form label-position="top"><el-form-item :label='$t("商品名称")' required><el-input v-model="form.name" maxlength="120"/></el-form-item><el-form-item :label='$t("独立分类")'><el-input v-model="form.category" maxlength="80" :placeholder='$t("例如：生活礼品")'/></el-form-item><el-form-item :label='$t("商品图片地址")'><ImageUploader :model-value="form.image" @update:model-value="v => form.image = Array.isArray(v) ? v[0] || '' : v"/></el-form-item><el-form-item :label='$t("商品详情")'><el-input v-model="form.description" type="textarea" :rows="4" maxlength="20000"/></el-form-item><el-form-item :label='$t("兑换积分（整数）")' required><el-input-number v-model="form.pointsPrice" :min="1" :max="100000000" :precision="0"/></el-form-item><el-form-item :label='$t("独立库存")' required><el-input-number v-model="form.stock" :min="0" :max="100000000" :precision="0"/></el-form-item><el-form-item :label='$t("上架状态")'><el-select v-model="form.status"><el-option :label='$t("草稿")' value="draft"/><el-option :label='$t("上架")' value="on_sale"/><el-option :label='$t("下架")' value="off_sale"/></el-select></el-form-item></el-form>
      <template #footer><el-button :disabled="busy" @click="editing=false" data-quiet-action="cancel">{{ $t("取消") }}</el-button><el-button type="primary" :loading="busy" @click="save">{{ $t("保存") }}</el-button></template>
    </el-dialog>
    <el-dialog :model-value="!!shipping" :title='$t("积分订单发货")' width="min(500px, 94vw)" @close="shipping=null" append-to-body><el-form label-position="top"><el-form-item :label='$t("物流公司")'><el-input v-model="shipment.carrier" maxlength="80"/></el-form-item><el-form-item :label='$t("运单号")'><el-input v-model="shipment.trackingNo" maxlength="100"/></el-form-item></el-form><template #footer><el-button type="primary" :loading="busy" @click="ship">{{ $t("确认发货") }}</el-button></template></el-dialog>
  </div>
</template>
<style scoped>
.points-page{min-width:0}.product-cell{display:flex;align-items:center;gap:12px}.product-cell img{width:48px;height:56px;object-fit:cover;border-radius:8px}.product-cell small{display:block;color:var(--admin-text-secondary);margin-top:4px}.toolbar{flex-wrap:wrap}.intro{color:var(--admin-text-secondary)}.metrics{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:16px;margin:24px 0}.metrics strong{display:block;font-size: var(--type-size-hero);margin-top:12px}.toolbar{display:flex;align-items:center;gap:12px;margin:16px 0}@media(max-width:700px){.metrics{grid-template-columns:repeat(2,minmax(0,1fr));gap:8px}.metrics strong{font-size: var(--type-size-page)}}
</style>
