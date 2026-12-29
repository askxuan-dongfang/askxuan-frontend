<template>
 <div class="dfx-page rewards-admin">
  <PageHeader :title='$t("积分活动")'><el-button @click="edit(undefined,'wheel')">{{ $t("创建转盘") }}</el-button><el-button type="primary" @click="edit()">{{ $t("添加抽奖商品") }}</el-button></PageHeader>
  <el-alert :title='$t("积分商城提供确定权益；转盘与大奖池扣除配置的参与积分，不收现金，不影响功德成长。奖品预算由平台承担，与参与积分分别配置。")' type="info" :closable="false" show-icon />
  <div class="dfx-card"><el-tabs v-model="tab" @tab-change="page=1;load()"><el-tab-pane :label='$t("活动管理")' name="campaigns"/><el-tab-pane :label='$t("奖品履约")' name="orders"/></el-tabs>
  <div class="rewards-toolbar"><el-select v-if="tab==='campaigns'" v-model="kind" :placeholder='$t("活动类型")' clearable @change="page=1;load()"><el-option :label='$t("大奖池")' value="pool"/><el-option :label='$t("幸运转盘")' value="wheel"/></el-select><el-select v-else v-model="status" :placeholder='$t("全部履约状态")' clearable @change="page=1;load()"><el-option v-for="(v,k) in orderStates" :key="k" :value="k" :label="$t(v)"/></el-select><el-button :loading="loading" @click="load">{{ $t("刷新") }}</el-button></div>
  <el-alert v-if="error" :title="$t(error)" type="error" :closable="false" />
  <el-table v-if="tab==='campaigns'" v-loading="loading" :data="catalogRows" stripe>
   <el-table-column :label='$t("抽奖商品 / 转盘")' min-width="220"><template #default="{row:{campaign,prize}}"><strong>{{prize?.name || (campaign.kind==='pool' ? campaign.prizeName : campaign.title)}}</strong><div class="muted">{{$t(campaign.kind==='pool' ? (prizeKinds[prize?.kind || 'physical']) : '幸运转盘')}}</div></template></el-table-column>
   <el-table-column :label='$t("参考价值")' min-width="115"><template #default="{row:{campaign,prize}}">¥{{money(prize?.value ?? campaign.prizeValue)}}</template></el-table-column>
   <el-table-column :label='$t("参与积分")' width="110"><template #default="{row:{campaign}}">{{campaign.pointsCost}} {{ $t("积分") }}</template></el-table-column>
   <el-table-column :label='$t("参与与奖品")' min-width="155"><template #default="{row:{campaign,prize}}"><template v-if="campaign.kind==='pool'">{{prize?.participantCount ?? campaign.participantCount}} / {{prize?.capacity ?? campaign.capacity}} {{ $t("人") }}</template><template v-else>{{campaign.participantCount}} {{ $t("次抽奖") }}</template><div class="muted">{{ $t("奖品 ") }}{{prize?.quantity ?? campaign.prizeQuantity}}{{ $t(" 份 · 已中 ") }}{{prize?.awardedCount ?? campaign.awardedCount}}{{ $t(" 份") }}</div></template></el-table-column>
   <el-table-column :label='$t("截止时间")' min-width="165"><template #default="{row:{campaign}}">{{date(campaign.endsAt)}}</template></el-table-column>
   <el-table-column :label='$t("状态")' width="140"><template #default="{row:{phase}}"><el-tag :type="phase==='open'?'success':'info'">{{$t(phases[phase] || phase)}}</el-tag></template></el-table-column>
   <el-table-column :label='$t("操作")' min-width="220" fixed="right"><template #default="{row:{campaign,prize,phase}}"><el-button link type="primary" @click="inspect(campaign,prize?.id)">{{ $t("详情 / 审计") }}</el-button><template v-if="!prize || campaign.prizes[0].id===prize.id"><el-button v-if="campaign.status==='draft'" link type="primary" @click="edit(campaign)">{{$t(campaign.kind==='pool' && campaign.prizes?.length>1?'编辑全部商品':'编辑')}}</el-button><el-button v-if="campaign.status==='draft'" link type="success" :disabled="busy" @click="transition(campaign,'publish')">{{$t(campaign.kind==='pool' && campaign.prizes?.length>1?'发布全部商品':'发布')}}</el-button><el-button v-if="['draft','published'].includes(campaign.status)&&campaign.participantCount===0" link type="danger" :disabled="busy" @click="transition(campaign,'cancel')">{{$t(campaign.kind==='pool' && campaign.prizes?.length>1?'取消全部商品':'取消')}}</el-button></template><el-button v-if="campaign.status==='published' && ['awaiting_draw','full'].includes(phase)" link type="warning" :disabled="busy" @click="transition(campaign,'draw')">{{ $t("补偿开奖") }}</el-button></template></el-table-column>
  </el-table>
  <el-table v-else v-loading="loading" :data="orders" stripe>
   <el-table-column :label='$t("奖品 / 中奖码")' min-width="200"><template #default="{row}"><strong>{{$t(row.prizeName)}}</strong><div class="muted">{{$t(row.code)}}</div></template></el-table-column><el-table-column :label='$t("状态")' width="120"><template #default="{row}"><el-tag>{{$t(orderStates[row.status])}}</el-tag></template></el-table-column>
   <el-table-column :label='$t("收货信息")' min-width="230"><template #default="{row}"><template v-if="row.address">{{$t(row.receiver)}} · {{row.mobile}}<div>{{row.address}}</div></template><span v-else class="muted">{{$t((row.prizeKind && row.prizeKind!=='physical' ? ((row.platform + $t(' · 已发放兑换凭证'))) : $t('等待中奖用户提交地址')))}}</span></template></el-table-column><el-table-column :label='$t("物流")' min-width="180"><template #default="{row}">{{$t(row.carrier)}} {{$t(row.trackingNo)}}<div class="muted">{{$t((row.status==='delivered' ? $t('无需物流') : (row.shippedAt ? date(row.shippedAt) : $t('尚未发货'))))}}</div></template></el-table-column><el-table-column :label='$t("操作")' width="120" fixed="right"><template #default="{row}"><el-button v-if="row.status==='pending'" link type="primary" @click="shipping=row;carrier='';trackingNo=''">{{ $t("登记发货") }}</el-button><span v-else class="muted">{{$t((['completed','delivered'].includes(row.status) ? $t('已完成履约') : $t('等待下一步')))}}</span></template></el-table-column>
  </el-table>
  <div class="rewards-pager"><el-button :disabled="loading||page===1" @click="page--;load()">{{ $t("上一页") }}</el-button><span>{{ $t("第 ") }}{{$t(page)}}{{ $t(" 页") }}</span><el-button :disabled="loading||count<20" @click="page++;load()">{{ $t("下一页") }}</el-button></div>
  </div>
  <el-dialog class="rewards-dialog" v-model="editing" :title="$t(form.kind==='wheel' ? (form.id?'编辑活动草稿':'创建转盘') : (form.id?'编辑抽奖商品':'添加抽奖商品'))" width="760px" append-to-body destroy-on-close :close-on-click-modal="false" :close-on-press-escape="!busy" :show-close="!busy">
   <el-form ref="formRef" :model="form" label-position="top" @submit.prevent="save">
    <div class="rewards-form-grid">
     <el-form-item v-if="form.kind==='wheel'" :label='$t("活动标题")' required><el-input v-model="form.title" maxlength="120"/></el-form-item>
     <el-form-item :label='$t("平台活动预算（元）")' required><el-input-number v-model="budgetYuan" :min="0.01" :max="1000000000" :precision="2"/></el-form-item><el-form-item :label="$t((form.kind==='wheel' ? $t('每次抽奖积分') : $t('参与积分')))" required><el-input-number v-model="form.pointsCost" :min="1" :max="100000000" :precision="0"/></el-form-item>
     <el-form-item :label='$t("开始时间")' required><el-date-picker v-model="starts" type="datetime" :placeholder='$t("选择开始时间")'/></el-form-item><el-form-item :label='$t("截止时间（必填）")' required><el-date-picker v-model="ends" type="datetime" :placeholder='$t("选择截止时间")'/></el-form-item>
    </div>
    <section class="reward-prize-editor">
     <div v-if="form.kind==='wheel'" class="rewards-prize-heading"><h3>{{$t('转盘奖品 · ')}}{{$t(prizes.length)}}{{ $t(" / 10 种") }}</h3><el-button :disabled="prizes.length>=10" @click="prizes.push(newPrize())">{{ $t("添加奖品") }}</el-button></div>
     <div v-for="(p,index) in prizes" :key="p.key" class="rewards-prize-form">
      <div v-if="form.kind==='wheel'" class="rewards-prize-heading"><strong>{{ $t("奖品 ") }}{{$t((index + 1))}}</strong><el-button link type="danger" :disabled="prizes.length===1||(p.stockCount||0)>0" @click="prizes.splice(index,1)">{{ $t("移除") }}</el-button></div>
      <div class="rewards-form-grid">
       <el-form-item :label='$t("奖品名称")' required><el-input v-model="p.name" maxlength="120"/></el-form-item>
       <el-form-item :label='$t("奖品类型")' required><el-select v-model="p.kind" :disabled="(p.stockCount||0)>0"><el-option :label='$t("实物奖品")' value="physical"/><el-option :label='$t("兑换码 / 礼品卡")' value="code"/><el-option :label='$t("专属兑换链接")' value="link"/></el-select></el-form-item>
       <el-form-item :label='$t("库存（份，仅后台可见）")' required><el-input-number v-model="p.quantity" :min="Math.max(1,p.stockCount||0)" :max="form.kind==='pool'?1000:100000" :precision="0"/></el-form-item>
       <el-form-item v-if="form.kind==='pool'" :label='$t("参与人数上限")' required><el-input-number v-model="p.capacity" :min="p.quantity" :max="100000" :precision="0"/></el-form-item>
       <el-form-item v-else :label='$t("中奖概率（%）")' required><el-input-number v-model="p.probabilityPercent" :min="0.01" :max="100" :precision="2" :step="0.1" :placeholder='$t("填写概率")'/></el-form-item>
       <el-form-item :label='$t("单份参考价值（元）")' required><el-input-number v-model="p.valueYuan" :min="0.01" :max="1000000" :precision="2"/></el-form-item>
       <el-form-item :label='$t("奖品图片（HTTPS，可选）")'><el-input v-model="p.image" placeholder="https://…"/></el-form-item>
       <template v-if="p.kind!=='physical'">
        <el-form-item :label='$t("兑换平台")' required><el-input v-model="p.platform" :placeholder='$t("如京东商城")' maxlength="80" :disabled="(p.stockCount||0)>0"/></el-form-item>
        <el-form-item :label='$t("有效期至")' required><el-date-picker v-model="p.expiry" type="datetime" :placeholder="$t(form.kind==='pool'?'截止后至少 24 小时':'选择有效期')" :disabled="(p.stockCount||0)>0"/></el-form-item>
        <el-form-item v-if="p.kind==='code'" :label='$t("公开兑换入口（HTTPS，可选）")'><el-input v-model="p.redemptionUrl" :placeholder='$t("不含个人卡密的兑换页面")'/></el-form-item>
       </template>
      </div>
      <el-form-item v-if="p.kind!=='physical'" :label='$t("兑换说明")' required><el-input v-model="p.instructions" type="textarea" :rows="2" maxlength="2000" :placeholder='$t("使用步骤、适用范围等")'/></el-form-item>
      <p v-if="p.kind!=='physical'" class="muted">{{ $t("已存 ") }}{{$t((p.stockCount || 0))}} / {{$t(p.quantity)}}{{ $t(" 份。保存草稿后在活动详情中导入，每份一个兑换码或专属 HTTPS 链接。") }}</p>
     </div>
     <template v-if="form.kind==='wheel'">
     <el-alert :title="$t(($t('总中奖率 ') + String((totalOddsBps/100).toFixed(2)) + $t('% · 谢谢参与 ') + String(Math.max(0,100-totalOddsBps/100).toFixed(2)) + $t('%')))" :type="totalOddsBps>10000?'error':'info'" :closable="false"/>
     <div class="rewards-slot-heading"><h3>{{ $t("10 格转盘排布") }}</h3><el-button @click="resetSlots">{{ $t("自动排布") }}</el-button></div>
     <div class="rewards-slot-grid"><el-form-item v-for="(_,index) in wheelSlots" :key="index" :label="$t(($t('第 ') + String((index + 1)) + $t(' 格')))"><el-select v-model="wheelSlots[index]" :aria-label="$t(($t('第 ') + String((index + 1)) + $t(' 格奖品')))"><el-option v-for="(p,i) in prizes" :key="p.key" :value="i" :label="$t((p.name || ($t('奖品 ') + String((i + 1)) + $t(''))))"/><el-option v-if="totalOddsBps<10000" :value="-1" :label='$t("谢谢参与")'/></el-select></el-form-item></div>
     <p class="muted">{{ $t("同一奖品可重复展示，概率不会随格数增加；每种奖品至少展示一格。有未中奖概率时，须保留“谢谢参与”。") }}</p>
     <p class="muted">{{ $t("各项概率之和不能超过 100%，余下为谢谢参与。发布后概率固定，并在用户端奖品详情与活动规则中公开。任一奖品发完会暂停本期抽奖，请按活动规模备足库存。") }}</p>
     </template>
    </section>
    <el-alert :title="$t(($t('共 ') + String(totalQuantity) + $t(' 份奖品，参考总值 ¥') + String(totalValue.toFixed(2)) + $t('；平台预算须覆盖奖品与履约费用。')))" :type="budgetYuan>=totalValue?'info':'error'" :closable="false"/>
    <el-form-item :label='$t("奖品详情")' required><el-input v-model="form.description" type="textarea" :rows="3" maxlength="10000"/></el-form-item><el-form-item :label='$t("活动规则 / 包邮范围")' required><el-input v-model="form.rules" type="textarea" :rows="4" maxlength="10000"/></el-form-item><el-alert :title='$t("保存后为草稿；发布即冻结规则、时间、预算和奖品。仅无人参与时可取消。")' type="warning" :closable="false"/>
   </el-form><template #footer><el-button :disabled="busy" @click="editing=false">{{ $t("返回") }}</el-button><el-button type="primary" :loading="busy" @click="save">{{ $t("保存草稿") }}</el-button></template>
  </el-dialog>
  <el-dialog class="rewards-dialog" :model-value="!!shipping" :title='$t("登记奖品发货")' width="520px" append-to-body :close-on-click-modal="false" :close-on-press-escape="!busy" :show-close="!busy" @close="shipping=null"><template v-if="shipping"><p>{{$t(shipping.prizeName)}} · {{$t(shipping.code)}}</p><p>{{$t(shipping.receiver)}} {{shipping.mobile}}<br/>{{shipping.address}}</p><el-form label-position="top"><el-form-item :label='$t("物流公司")' required><el-input v-model="carrier" maxlength="80"/></el-form-item><el-form-item :label='$t("物流单号")' required><el-input v-model="trackingNo" maxlength="100"/></el-form-item></el-form></template><template #footer><el-button :disabled="busy" @click="shipping=null" data-quiet-action="cancel">{{ $t("取消") }}</el-button><el-button type="primary" :loading="busy" @click="ship">{{ $t("确认发货") }}</el-button></template></el-dialog>
  <el-dialog class="rewards-dialog" :model-value="!!detail" :title='$t("活动详情与操作留档")' width="820px" append-to-body @close="detail=null"><template v-if="detail"><h2>{{detailPrize?.name || (detail.campaign.kind==='pool' ? detail.campaign.prizeName : detail.campaign.title)}}</h2>
    <CatalogTranslationButton v-if="canTranslate" :key="detail.campaign.id" :api="catalogTranslations" kind="reward-campaign" :record-id="detail.campaign.id" />
    <el-descriptions :column="2" border><el-descriptions-item :label='$t("状态")'>{{$t(phases[detailPrize?.phase || detail.campaign.phase])}}</el-descriptions-item><el-descriptions-item :label="$t(detail.campaign.kind==='pool' && (detail.campaign.prizes?.length || 0)>1?'共用预算':'平台预算')">¥{{$t(money(detail.campaign.budget))}}</el-descriptions-item><el-descriptions-item :label='$t("参与积分")'>{{$t(detail.campaign.pointsCost)}}{{$t(detail.campaign.kind==='pool'?' 积分 / 奖品':' 积分 / 次')}}</el-descriptions-item><el-descriptions-item :label='$t("参与次数")'>{{detailPrize?.participantCount ?? detail.campaign.participantCount}}</el-descriptions-item><el-descriptions-item :label='$t("开奖时间")'>{{(detailPrize?.drawnAt ?? detail.campaign.drawnAt) ? date(detailPrize?.drawnAt ?? detail.campaign.drawnAt) : $t('满员或到期独立开奖')}}</el-descriptions-item><el-descriptions-item :label='$t("算法")'>{{$t(detail.campaign.algorithm)}}</el-descriptions-item></el-descriptions><p style="white-space:pre-wrap">{{$t(detail.campaign.description)}}</p><p style="white-space:pre-wrap">{{$t(detail.campaign.rules)}}</p><el-alert v-if="!detailPrize && detail.campaign.announcement" :title="$t(detail.campaign.announcement)" :closable="false"/><p class="rewards-digest" v-if="!detailPrize && detail.campaign.poolDigest">{{ $t("参与码 SHA-256：") }}{{$t(detail.campaign.poolDigest)}}</p><h3 v-if="detail.campaign.prizes?.length">{{ $t("奖品与库存") }}</h3><div v-for="p in (detailPrize ? [detailPrize] : detail.campaign.prizes)" :key="p.id" class="rewards-prize-form"><div class="rewards-prize-heading"><strong>{{$t(p.name)}}</strong><el-tag>{{$t(prizeKinds[p.kind])}}</el-tag>
      <CatalogTranslationButton v-if="canTranslate" :api="catalogTranslations" kind="reward-prize" :record-id="p.id" link />
    </div><p>{{ $t("数量 ") }}{{$t(p.quantity)}}{{ $t(" · 已发 ") }}{{$t(p.awardedCount)}}{{ $t(" · 单份 ¥") }}{{$t(money(p.value))}}</p><template v-if="detail.campaign.kind==='pool'"><p>{{p.participantCount}} / {{p.capacity}} {{ $t("人") }} · {{$t(phases[p.phase||'']||p.phase||'')}}</p><p v-if="p.drawnAt">{{ $t("开奖时间：") }}{{date(p.drawnAt)}}</p><p v-if="p.announcement">{{p.announcement}}</p><p class="rewards-digest" v-if="p.poolDigest">{{ $t("参与码 SHA-256：") }}{{p.poolDigest}}</p><div class="rewards-codes"><el-tag v-for="w in detail.winners.filter(w=>w.prizeId===p.id)" :key="w.id">{{w.code}}</el-tag></div></template><p v-else>{{ $t("中奖概率：") }}{{$t((p.probabilityBps==null ? $t('沿用原有即时概率') : ($t("") + String(p.probabilityBps/100) + $t("%（固定）"))))}}</p><template v-if="p.kind!=='physical'"><p>{{$t(p.platform)}}{{ $t(" · 有效期至 ") }}{{$t(date(p.expiresAt))}}</p><p style="white-space:pre-wrap">{{$t(p.instructions)}}</p><p>{{ $t("可发放库存 ") }}{{$t((p.stockCount || 0))}}{{ $t(" 份") }}</p><el-button v-if="detail.campaign.status==='draft'" :disabled="(p.stockCount||0)>=p.quantity" @click="stockPrize=p;stockText='';stockError=''">{{ $t("导入兑换库存") }}</el-button></template></div><h3 v-if="detail.campaign.kind!=='pool'||!detail.campaign.prizes?.length">{{ $t("中奖码") }}</h3><div v-if="detail.campaign.kind!=='pool'||!detail.campaign.prizes?.length" class="rewards-codes"><el-tag v-for="w in detail.winners" :key="w.id">{{$t(w.code)}}</el-tag><span v-if="!detail.winners.length">{{ $t("暂无中奖码") }}</span></div><h3>{{ $t("操作留档") }}</h3><el-table :data="audits"><el-table-column prop="action" :label='$t("操作")'/><el-table-column prop="actor" :label='$t("操作者")'/><el-table-column prop="detail" :label='$t("记录")' min-width="210"/><el-table-column :label='$t("时间")' width="160"><template #default="{row}">{{$t(date(row.createdAt))}}</template></el-table-column></el-table><div class="rewards-pager"><el-button :disabled="auditPage===1" @click="auditPage--;loadAudit()">{{ $t("上一页") }}</el-button><span>{{$t(auditPage)}}</span><el-button :disabled="audits.length<20" @click="auditPage++;loadAudit()">{{ $t("下一页") }}</el-button></div></template></el-dialog>
  <el-dialog class="rewards-dialog" :model-value="!!stockPrize" :title='$t("导入兑换库存")' width="560px" append-to-body :close-on-click-modal="false" :show-close="!busy" :close-on-press-escape="!busy" @close="stockPrize=null;stockText='';stockError=''">
  <template v-if="stockPrize"><p>{{$t(stockPrize.name)}}{{ $t(" · 尚需 ") }}{{$t(stockPrize.quantity-(stockPrize.stockCount||0))}}{{ $t(" 份") }}</p><el-alert :title='$t("每行一份凭证。保存后仅中奖用户可以查看，后台不回显明文；发布前须备齐全部库存。")' type="info" :closable="false"/><el-input v-model="stockText" type="textarea" :rows="9" autocomplete="off" :spellcheck="false" :placeholder="$t((stockPrize.kind==='code' ? $t('每行一个兑换码') : $t('每行一个专属 HTTPS 兑换链接')))" :disabled="busy"/><p v-if="stockError" role="alert">{{$t(stockError)}}</p></template>
  <template #footer><el-button :disabled="busy" @click="stockPrize=null;stockText=''" data-quiet-action="cancel">{{ $t("取消") }}</el-button><el-button type="primary" :loading="busy" @click="importStock">{{ $t("确认导入 ") }}{{$t(stockItems.length)}}{{ $t(" 份") }}</el-button></template>
 </el-dialog>
 </div>
</template>
<script setup lang="ts">
import { ElMessage, ElMessageBox } from '@/i18n'
import { getLanguage } from '../../../../../packages/localization/language';

import { t as uiText } from '../../../../../packages/localization/language'

import PageHeader from '@/components/PageHeader.vue'
import {watch,computed,onMounted,reactive,ref} from 'vue'
import { type FormInstance } from 'element-plus'
import client from '@/api/client'
import CatalogTranslationButton from '../../../../../packages/admin-ui/components/CatalogTranslationButton.vue'
import { catalogTranslations } from '@/api/catalogTranslations'
import { useAuthStore } from '@/stores/auth'
import { hasPlatformPermission } from '@/router/access'

const auth = useAuthStore()
const canTranslate = computed(() => hasPlatformPermission(auth.roles, auth.access, 'platform.marketing.write', ['platform_super']))
interface Prize {capacity?:number;participantCount?:number;drawnAt?:number;poolDigest?:string;announcement?:string;phase?:string;probabilityBps?:number;id:number;name:string;kind:string;image:string;value:number;quantity:number;awardedCount:number;platform:string;instructions:string;expiresAt:number;redemptionUrl:string;stockCount?:number}
interface PrizeForm extends Prize {capacity:number;probabilityPercent?:number;key:number;valueYuan:number;expiry:Date|null}
interface Campaign {wheelSlots?:number[];prizes?:Prize[];id:number;title:string;kind:string;prizeName:string;image:string;description:string;rules:string;prizeValue:number;budget:number;pointsCost:number;prizeQuantity:number;capacity:number;participantCount:number;awardedCount:number;startsAt:number;endsAt:number;status:string;phase:string;version:number;drawnAt:number;poolDigest:string;announcement:string;algorithm:string}
interface Order {prizeKind?:string;platform?:string;id:number;campaignId:number;prizeName:string;code:string;status:string;receiver:string;mobile:string;address:string;carrier:string;trackingNo:string;shippedAt:number}
interface Detail {campaign:Campaign;winners:{id:number;code:string;prizeId?:number}[]}
interface Audit {id:number;actor:string;action:string;detail:string;createdAt:number}
const phases:Record<string,string>={draft:'草稿',scheduled:'未开始',open:'参与中',paused:'库存不足，已暂停',exhausted:'奖品已抽完',full:'满员待开奖',awaiting_draw:'等待开奖',drawn:'已开奖',cancelled:'已取消'};const orderStates:Record<string,string>={awaiting_address:'待填写地址',pending:'待发货',shipped:'已发货',completed:'已完成',delivered:'已发放'}
const tab=ref('campaigns'),page=ref(1),kind=ref(''),status=ref(''),loading=ref(false),busy=ref(false),error=ref(''),campaigns=ref<Campaign[]>([]),orders=ref<Order[]>([]),editing=ref(false),formRef=ref<FormInstance>(),detail=ref<Detail|null>(null),audits=ref<Audit[]>([]),auditPage=ref(1),shipping=ref<Order|null>(null),carrier=ref(''),trackingNo=ref('');
const defaults=()=>({id:0,title:'',kind:'pool',prizeName:'',image:'',description:'',rules:'转盘可多次抽奖，每次消耗页面所示积分；每件抽奖商品每人限参与一次，满员或到期即开奖。不收现金。参与成功后无论是否中奖均不退回积分，失败不扣分，重复请求不重复扣分。实物奖品由平台包邮，兑换类奖品在“我的奖品”领取并按使用说明兑换。',prizeValue:10000,budget:15000,pointsCost:10,prizeQuantity:1,capacity:100,version:1});const form=reactive(defaults()),budgetYuan=ref(150),starts=ref<Date|null>(null),ends=ref<Date|null>(null);const count=computed(()=>tab.value==='campaigns'?campaigns.value.length:orders.value.length);const date=(n:number)=>new Date(n*1000).toLocaleString(getLanguage(),{hour12:false});const money=(n:number)=>(n/100).toFixed(2);
const prizeKinds:Record<string,string>={physical:'实物奖品',code:'兑换码',link:'兑换券'};
const catalogRows=computed(()=>campaigns.value.flatMap(campaign=>{
 const items: (Prize | undefined)[]=campaign.kind==='pool' && campaign.prizes?.length ? campaign.prizes : [undefined];
 return items.map(prize=>({campaign,prize,phase:prize?.phase || campaign.phase}));
}));
const detailPrizeId=ref<number>(),detailPrize=computed(()=>detail.value?.campaign.prizes?.find(p=>p.id===detailPrizeId.value));
let prizeKey=0;
const newPrize=():PrizeForm=>({key:++prizeKey,id:0,name:'',kind:'physical',image:'',value:1000,valueYuan:10,quantity:1,capacity:100,awardedCount:0,platform:'',instructions:'',expiresAt:0,expiry:null,redemptionUrl:'',stockCount:0});
const wheelSlots=ref<number[]>([]);
const prizes=ref<PrizeForm[]>([]),stockPrize=ref<Prize|null>(null),stockText=ref(''),stockError=ref('');
const totalOddsBps=computed(()=>prizes.value.reduce((n,p)=>n+Math.round((p.probabilityPercent||0)*100),0));
const totalQuantity=computed(()=>prizes.value.reduce((n,p)=>n+p.quantity,0));
const totalValue=computed(()=>prizes.value.reduce((n,p)=>n+p.valueYuan*p.quantity,0));
const stockItems=computed(()=>stockText.value.split(/\r?\n/).map(s=>s.trim()).filter(Boolean));
function resetSlots(){const base=[...prizes.value.map((_,i)=>i),...(totalOddsBps.value<10000?[-1]:[])];wheelSlots.value=Array.from({length:10},(_,i)=>base[i%base.length]??-1)}
function validSlots(){return wheelSlots.value.length===10&&wheelSlots.value.every(i=>i===-1||i>=0&&i<prizes.value.length)&&prizes.value.every((_,i)=>wheelSlots.value.includes(i))&&wheelSlots.value.includes(-1)===(totalOddsBps.value<10000)}
watch(()=>[prizes.value.length,totalOddsBps.value<10000],()=>{if(!validSlots())resetSlots()});
function ensurePrizes(){if(!prizes.value.length)prizes.value=[{...newPrize(),value:form.prizeValue,valueYuan:form.prizeValue/100,quantity:form.prizeQuantity,capacity:form.capacity}]}
async function importStock(){if(!stockPrize.value||!detail.value||busy.value)return;if(!stockItems.value.length){stockError.value='请填写兑换库存';return}busy.value=true;stockError.value='';try{await client.post(`/admin/marketing/rewards/campaigns/${detail.value.campaign.id}/stock`,{prizeId:stockPrize.value.id,items:stockItems.value});stockText.value='';stockPrize.value=null;await inspect(detail.value.campaign,detailPrizeId.value);await load();ElMessage.success(uiText('兑换库存已导入'))}catch(e){stockError.value=e instanceof Error?e.message:'导入失败'}finally{busy.value=false}}
async function load(){loading.value=true;error.value='';try{if(tab.value==='campaigns')campaigns.value=await client.get<Campaign[]>(`/admin/marketing/rewards/campaigns`,{params:{page:page.value,kind:kind.value}});else orders.value=await client.get<Order[]>(`/admin/marketing/rewards/orders`,{params:{page:page.value,status:status.value}})}catch(e){error.value=e instanceof Error?e.message:'加载失败'}finally{loading.value=false}}
function edit(c?:Campaign,kind='pool'){Object.keys(form).forEach(k=>delete (form as unknown as Record<string,unknown>)[k]);Object.assign(form,c?{id:c.id,title:c.title,kind:c.kind,prizeName:c.prizeName,image:c.image,description:c.description,rules:c.rules,prizeValue:c.prizeValue,budget:c.budget,pointsCost:c.pointsCost,prizeQuantity:c.prizeQuantity,capacity:c.capacity,version:c.version}:{...defaults(),kind});budgetYuan.value=form.budget/100;starts.value=new Date(c?c.startsAt*1000:Date.now()+60000);ends.value=new Date(c?c.endsAt*1000:Date.now()+7*86400000);prizes.value=(c?.prizes?.length?c.prizes:c?[{...newPrize(),name:c.prizeName,image:c.image,value:c.prizeValue,quantity:c.prizeQuantity,capacity:c.capacity}]:[]).map(p=>({...p,capacity:p.capacity||100,key:++prizeKey,valueYuan:p.value/100,probabilityPercent:p.probabilityBps==null?undefined:p.probabilityBps/100,expiry:p.expiresAt?new Date(p.expiresAt*1000):null}));ensurePrizes();wheelSlots.value=c?.wheelSlots?.length===10?[...c.wheelSlots]:[];if(!validSlots())resetSlots();editing.value=true}
async function save(){
 const wheel=form.kind==='wheel';
 if(!wheel && prizes.value.length===1)form.title=prizes.value[0].name.trim();
 const capacity=wheel?form.capacity:prizes.value.reduce((n,p)=>n+p.capacity,0);
 if(wheel&&!validSlots()){ElMessage.error(uiText('请完整配置 10 格：每种奖品至少一格，剩余概率须设置谢谢参与'));return}
 if(wheel&&(prizes.value.some(p=>!Number.isFinite(p.probabilityPercent)||p.probabilityPercent!<0.01||p.probabilityPercent!>100)||totalOddsBps.value>10000)){ElMessage.error(uiText('请填写每项中奖概率（0.01%–100%），总和不能超过 100%'));return}
 if(!Number.isInteger(form.pointsCost)||form.pointsCost<1||!form.title.trim()||!form.description.trim()||!form.rules.trim()||!starts.value||!ends.value||ends.value.getTime()<=starts.value.getTime()||ends.value.getTime()<=Date.now()||budgetYuan.value<totalValue.value||capacity<1||capacity>100000||(!wheel&&totalQuantity.value>1000)){ElMessage.error(uiText('请填写完整活动信息，预算须覆盖奖品且截止时间有效'));return}
 if(!prizes.value.length||prizes.value.some(p=>!p.name.trim()||p.quantity<1||p.valueYuan<=0||(p.kind!=='physical'&&(!p.platform.trim()||!p.instructions.trim()||!p.expiry||!Number.isFinite(p.expiry.getTime())||p.expiry.getTime()<=ends.value!.getTime()||(!wheel&&p.expiry.getTime()<ends.value!.getTime()+86400000))))){ElMessage.error(uiText(wheel?'请补全各奖品，兑换有效期须晚于活动截止时间':'请补全各奖品，奖池兑换有效期须距活动截止至少 24 小时'));return}
 if(!wheel&&prizes.value.some(p=>!Number.isInteger(p.capacity)||p.capacity<p.quantity||p.capacity>100000)){ElMessage.error(uiText('请填写各奖品参与人数上限，且不能少于奖品数量'));return}
 busy.value=true;try{
 const payload={...form,capacity,wheelSlots:wheel?[...wheelSlots.value]:[],prizes:prizes.value.map(p=>({id:p.id,name:p.name.trim(),kind:p.kind,image:p.image.trim(),value:Math.round(p.valueYuan*100),quantity:p.quantity,probabilityBps:wheel?Math.round(p.probabilityPercent!*100):undefined,capacity:wheel?undefined:p.capacity,platform:p.kind==='physical'?'':p.platform.trim(),instructions:p.kind==='physical'?'':p.instructions.trim(),expiresAt:p.kind==='physical'?0:Math.floor(p.expiry!.getTime()/1000),redemptionUrl:p.kind==='code'?p.redemptionUrl.trim():''})),prizeValue:Math.round(prizes.value[0].valueYuan*100),budget:Math.round(budgetYuan.value*100),startsAt:Math.floor(starts.value.getTime()/1000),endsAt:Math.floor(ends.value.getTime()/1000)};
 const saved=await (form.id?client.put<Campaign>(`/admin/marketing/rewards/campaigns/${form.id}`,payload):client.post<Campaign>(`/admin/marketing/rewards/campaigns`,payload));
 if(wheel&&(JSON.stringify(saved.wheelSlots)!==JSON.stringify(payload.wheelSlots)||saved.prizes?.length!==payload.prizes.length||saved.prizes.some((p,i)=>p.probabilityBps!==payload.prizes[i].probabilityBps))){form.id=saved.id;form.version=saved.version;ElMessage.error(uiText('概率或转盘排布未保存，请联系管理员完成活动服务升级后重试'));await load();return}
 if(!wheel&&(saved.prizes?.length!==payload.prizes.length||saved.prizes.some((p,i)=>p.capacity!==payload.prizes[i].capacity))){form.id=saved.id;form.version=saved.version;ElMessage.error(uiText('奖品参与人数未保存，请联系管理员完成活动服务升级后重试'));await load();return}
 editing.value=false;ElMessage.success(uiText('草稿已保存'));
 catalogTranslations.queueAfterSave('reward-campaign', saved.id);
 for (const prize of saved.prizes || []) catalogTranslations.queueAfterSave('reward-prize', prize.id);
 page.value=1;await load();if(saved.prizes?.some(p=>p.kind!=='physical'))await inspect(saved)
 }catch{}finally{busy.value=false}
}
async function transition(c:Campaign,action:string){
 if(action==='publish'&&c.kind==='wheel'&&(!c.prizes?.length||c.prizes.some(p=>!Number.isInteger(p.probabilityBps)||p.probabilityBps!<1||p.probabilityBps!>10000)||c.prizes.reduce((n,p)=>n+(p.probabilityBps||0),0)>10000)){ElMessage.error(uiText('请先编辑并成功保存每项中奖概率，再发布活动'));return}
 try{let payload={};if(action==='cancel'){const r=await ElMessageBox.prompt(uiText('取消后保留记录并向用户显示原因。已有参与的活动不能取消。'),uiText('取消活动'),{confirmButtonText:uiText('确认取消活动'),cancelButtonText:uiText('返回'),inputPlaceholder:uiText('填写取消原因'),inputValidator:v=>!!v&&v.trim().length>=2||'请填写至少两个字的原因'});payload={reason:r.value}}else await ElMessageBox.confirm((action==='publish' ? uiText('发布后参与积分、中奖概率、规则、预算、名额与截止时间冻结。兑换库存须足量，确认平台已准备奖品和履约预算？') : uiText('将对已满员或到期的奖品补偿开奖，其他奖品继续参与，已开奖奖品不会重复发奖。')),(action==='publish' ? uiText('发布积分活动') : uiText('补偿开奖')),{type:'warning',confirmButtonText:(action==='publish' ? uiText('确认发布') : uiText('确认开奖')),cancelButtonText:uiText('取消')});busy.value=true;await client.post(`/admin/marketing/rewards/campaigns/${c.id}/${action}`,payload);ElMessage.success(uiText('操作完成'));await load()}catch{}finally{busy.value=false}}
async function inspect(c:Campaign,prizeId?:number){try{detailPrizeId.value=prizeId;detail.value=await client.get<Detail>(`/admin/marketing/rewards/campaigns/${c.id}`);auditPage.value=1;await loadAudit()}catch{}}
async function loadAudit(){if(!detail.value)return;try{audits.value=await client.get<Audit[]>(`/admin/marketing/rewards/campaigns/${detail.value.campaign.id}/audit`,{params:{page:auditPage.value}})}catch{audits.value=[]}}
async function ship(){if(!shipping.value)return;if(!carrier.value.trim()||trackingNo.value.trim().length<3){ElMessage.error(uiText('请填写物流公司和正确单号'));return}busy.value=true;try{await client.post(`/admin/marketing/rewards/orders/${shipping.value.id}/ship`,{carrier:carrier.value.trim(),trackingNo:trackingNo.value.trim()});shipping.value=null;ElMessage.success(uiText('奖品已登记发货'));await load()}catch{}finally{busy.value=false}}
onMounted(load)
</script>
<style scoped>
.rewards-slot-heading{display:flex;align-items:center;justify-content:space-between;margin-top:22px}.rewards-slot-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(130px,1fr));gap:0 12px}.rewards-prize-heading{display:flex;align-items:center;justify-content:space-between;gap:12px}
.rewards-prize-form {
  margin: 12px 0;
  padding: 16px;
  border: 1px solid var(--admin-border);
  border-radius: var(--radius);
  background: var(--admin-surface-muted);
}
.reward-prize-editor{margin-bottom:20px}.rewards-admin > .el-alert { margin-bottom: var(--admin-section-gap); }
.rewards-toolbar{display:flex;gap:12px;margin:18px 0}.rewards-toolbar .el-select{width:210px}.rewards-pager{display:flex;gap:14px;align-items:center;justify-content:center;margin:24px 0}.muted{font-size: var(--type-size-caption);color:var(--admin-text-secondary);line-height:1.8}.rewards-form-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:0 20px}.rewards-form-grid :deep(.el-input-number),.rewards-form-grid :deep(.el-date-editor){width:100%}.rewards-codes{display:flex;flex-wrap:wrap;gap:8px}.rewards-digest{overflow-wrap:anywhere;font-size: var(--type-size-caption);color:var(--admin-text-secondary)}@media(max-width:640px){.rewards-form-grid{grid-template-columns:1fr}}
</style>

<style>
.rewards-dialog.el-dialog{display:flex;flex-direction:column;max-width:calc(100vw - 24px);max-height:min(100%,calc(100dvh - 40px));margin:0 auto!important}.rewards-dialog .el-dialog__header,.rewards-dialog .el-dialog__footer{flex-shrink:0}.rewards-dialog .el-dialog__body{overflow:auto;min-height:0}.rewards-dialog .el-form-item{margin-bottom:20px}
</style>
