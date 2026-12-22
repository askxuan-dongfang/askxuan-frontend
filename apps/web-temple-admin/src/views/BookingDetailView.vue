<script setup lang="ts">
import { useAuthStore } from '@/stores/auth'
const auth=useAuthStore()
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../packages/localization/language'

import { ref, onMounted, computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'

import { ArrowLeft, Check, Close, ChatLineSquare } from '@element-plus/icons-vue'
import PageHeader from '@/components/PageHeader.vue'
import StatusTag from '@/components/StatusTag.vue'
import BookingFulfillment from '@/components/BookingFulfillment.vue'
import BookingChat from '@/components/BookingChat.vue'
import client from '@/api/client'
import { getBooking, getBookingStatusLog, getBookingReview, confirmBooking, cancelBooking, replyBookingReview } from '@/api/booking'
import { formatMoney, formatDate, bookingStatusText, parseImages, isBookingTerminal } from '@/utils/format'
import type { Booking, BookingStatusLog, BookingReview } from '@/types'

const route = useRoute()
const router = useRouter()
const bookingId = computed(() => (route.params.id as string) || '')

const loading = ref(false)
const loadError = ref('')
const acting = ref(false)
const booking = ref<Booking | null>(null)
const logs = ref<BookingStatusLog[]>([])
const review = ref<BookingReview | null>(null)
const replyText = ref('')
const replying = ref(false)

const canConfirm = computed(() => booking.value?.status === 'pending')
const canCancel = computed(() => !!booking.value && ['pending_payment','pending','confirmed','in_progress'].includes(booking.value.status))

async function load() {
  loading.value = true
  loadError.value = ''
  try {
    const b = await getBooking(bookingId.value)
    booking.value = b
    // 并行加载状态日志与评价（评价仅在已评价时加载）
    const tasks: Promise<unknown>[] = [getBookingStatusLog(bookingId.value).then((r) => (logs.value = r.list || []))]
    if (b.status === 'reviewed') {
      tasks.push(
        getBookingReview(bookingId.value)
          .then((r) => (review.value = r))
          .catch(() => (review.value = null))
      )
    } else {
      review.value = null
    }
    await Promise.allSettled(tasks)
  } catch (error) {
    loadError.value = error instanceof Error ? error.message : '预约详情加载失败'
  } finally {
    loading.value = false
  }
}

function doConfirm() {
  ElMessageBox.prompt('确认后预约将进入履约流程，信众端会同步看到已确认状态。可填写确认备注。', '确认预约', {
    confirmButtonText: '确认预约',
    cancelButtonText: '取消',
    inputPlaceholder: '备注'
  })
    .then(async ({ value }) => {
      acting.value = true
      try {
        await confirmBooking(bookingId.value, value)
        ElMessage.success('预约已确认')
        load()
      } finally {
        acting.value = false
      }
    })
    .catch(() => {})
}

function doCancel() {
  ElMessageBox.prompt('取消后本次预约将停止履约，信众端会同步看到取消状态和原因。请输入取消原因。', '取消预约', {
    confirmButtonText: '确认取消',
    cancelButtonText: '返回',
    inputPlaceholder: '取消原因',
    inputType: 'textarea'
  })
    .then(async ({ value }) => {
      acting.value = true
      try {
        await cancelBooking(bookingId.value, value)
        ElMessage.success('预约已取消')
        load()
      } finally {
        acting.value = false
      }
    })
    .catch(() => {})
}

async function doStart() {
 acting.value=true
 try { await client.put(`/admin/bookings/${bookingId.value}/start`, {remark:'寺院开始执行服务'}); ElMessage.success(uiText('服务已开始执行')); await load() } finally { acting.value=false }
}

async function submitReply() {
  if (!replyText.value.trim()) {
    ElMessage.warning(uiText('请输入回复内容'))
    return
  }
  replying.value = true
  try {
    const r = await replyBookingReview(bookingId.value, replyText.value.trim())
    review.value = r
    replyText.value = ''
    ElMessage.success(uiText('回复已发送'))
  } finally {
    replying.value = false
  }
}

onMounted(load)
</script>

<template>
  <div class="df-page" v-loading="loading">
    <PageHeader :title='$t("预约详情")' :subtitle="$t(booking?.id)">
      <el-button class="ax-desktop-only ax-local-back" :icon="ArrowLeft" @click="router.back()">{{ $t("返回") }}</el-button>
      <el-button v-if="!loadError && canConfirm" type="primary" :icon="Check" :loading="acting" @click="doConfirm">{{ $t("确认预约") }}</el-button>
      <el-button v-if="!loadError && booking?.status==='confirmed'" type="primary" :loading="acting" @click="doStart">{{ $t("开始执行") }}</el-button>
      <el-button v-if="!loadError && canCancel" type="danger" plain :icon="Close" :loading="acting" @click="doCancel">{{ $t("取消预约") }}</el-button>
    </PageHeader>

    <div v-if="loadError" class="ax-page-feedback is-error" role="alert">
      <div class="ax-page-feedback__copy">{{ $t(loadError) }}</div>
      <el-button :loading="loading" @click="load">{{ $t("重试") }}</el-button>
    </div>
    <div class="detail-grid" v-else-if="booking">
      <div class="detail-left">
        <div class="df-card section">
          <div class="section-title">{{ $t("预约信息") }}</div>
          <el-descriptions :column="2" border>
            <el-descriptions-item :label='$t("预约号")'>{{ $t(booking.id) }}</el-descriptions-item>
            <el-descriptions-item :label='$t("状态")'>
              <StatusTag :status="booking.status" kind="booking" />
            </el-descriptions-item>
            <el-descriptions-item :label='$t("服务项目")'>{{ $t(booking.serviceName) }}</el-descriptions-item>
            <el-descriptions-item :label='$t("法师")'>{{ booking.masterName || $t('全院执行') }}</el-descriptions-item>
            <el-descriptions-item :label='$t("预约日期")'>{{ $t(booking.bookingDate) }}</el-descriptions-item>
            <el-descriptions-item :label='$t("时段")'>{{ $t(booking.timeSlot) }}</el-descriptions-item>
            <el-descriptions-item v-if="booking.participationMode" :label='$t("参与方式")'>
              {{ $t(booking.participationMode === 'onsite' ? '到场' : '代办') }}
            </el-descriptions-item>
            <el-descriptions-item :label='$t("寺院服务费与随喜")'>
              <span class="price">{{ $t(formatMoney(booking.meritMoney)) }}</span>
            </el-descriptions-item>
			<el-descriptions-item :label='$t("法师执行费")'><span class="price">{{ $t(formatMoney(booking.serviceFee)) }}</span></el-descriptions-item>
			<el-descriptions-item :label='$t("预约合同总额")'><span class="price">{{ $t(formatMoney(booking.totalFee)) }}</span></el-descriptions-item>
			<el-descriptions-item :label='$t("支付状态")'>
			  <StatusTag :status="booking.paymentStatus" domain="payment" />
			</el-descriptions-item>
			<el-descriptions-item :label='$t("支付单号")'>{{ $t((booking.paymentNo || '-')) }}</el-descriptions-item>
            <el-descriptions-item :label='$t("提交时间")'>{{ $t(formatDate(booking.createdAt)) }}</el-descriptions-item>
            <el-descriptions-item :label='$t("用户ID")' :span="2">{{ $t(booking.userId) }}</el-descriptions-item>
            <el-descriptions-item :label='$t("备注")' :span="2">{{ $t((booking.note || '-')) }}</el-descriptions-item>
          </el-descriptions>
        </div>

        <BookingChat v-if="!booking.masterId && ['success', 'refunding', 'refunded'].includes(booking.paymentStatus)" :key="booking.id" :id="booking.id" />
        <BookingFulfillment :id="booking.id" :status="booking.status" @changed="load" />
        <!-- 评价 -->
        <div class="df-card section" v-if="booking.status === 'reviewed'">
          <div class="section-title">{{ $t("信众评价") }}</div>
          <div v-if="!review" class="muted">{{ $t("暂无评价数据") }}</div>
          <div v-else>
            <div class="review-head">
              <el-rate :model-value="review.rating" disabled />
              <span class="muted">{{ $t(formatDate(review.createTime)) }}</span>
            </div>
            <div class="review-content">{{ review.content }}</div>
            <div class="review-images" v-if="parseImages(review.images).length">
              <el-image
                v-for="(img, i) in parseImages(review.images)"
                :key="i"
                :src="img"
                :preview-src-list="parseImages(review.images)"
                fit="cover"
                class="review-img"
                :preview-teleported="true"
              />
            </div>

            <div class="reply-block" v-if="review.masterReply">
              <div class="reply-label">{{ $t("法师回复：") }}</div>
              <div class="reply-text">{{ review.masterReply }}</div>
            </div>
            <div class="reply-block" v-else-if="auth.can('temple.reviews.write')">
              <div class="reply-label">{{ $t("回复评价：") }}</div>
              <el-input v-model="replyText" type="textarea" :rows="3" :placeholder='$t("请输入回复内容")' />
              <div class="reply-action">
                <el-button type="primary" :icon="ChatLineSquare" :loading="replying" @click="submitReply">{{ $t("发送回复") }}</el-button>
              </div>
            </div>
          </div>
        </div>
      </div>

      <!-- 状态流转 -->
      <div class="detail-right">
        <div class="df-card section">
          <div class="section-title">{{ $t("状态流转") }}</div>
          <el-timeline v-if="logs.length">
            <el-timeline-item
              v-for="log in logs"
              :key="log.id"
              :timestamp="formatDate(log.createTime)"
              placement="top"
              :type="log.toStatus === 'cancelled' ? 'danger' : 'primary'"
            >
              <div class="log-line">
                <span class="log-from">{{ $t(bookingStatusText(log.fromStatus)) }}</span>
                <span class="log-arrow">→</span>
                <span class="log-to">{{ $t(bookingStatusText(log.toStatus)) }}</span>
              </div>
              <div class="log-meta">
                <el-tag size="small" effect="plain">{{ $t(log.operatorType) }}</el-tag>
                <span v-if="log.remark" class="log-remark">{{ log.remark }}</span>
              </div>
            </el-timeline-item>
          </el-timeline>
          <el-empty v-else :description='$t("暂无流转记录")' :image-size="60" />
        </div>
      </div>
    </div>
  </div>
</template>

<style scoped>
.detail-grid {
  display: grid;
  grid-template-columns: 1.6fr 1fr;
  gap: 16px;
  align-items: start;
}
.section {
  padding: 18px 20px;
  margin-bottom: 16px;
}
.section-title {
  font-family: var(--font-serif);
  font-size: var(--type-size-control);
  font-weight: var(--type-weight-semibold);
  color: var(--admin-text);
  margin-bottom: 14px;
  padding-block-end: 10px;
  border-block-end: 1px solid var(--admin-border);
}
.price {
  color: var(--admin-primary);
  font-weight: var(--type-weight-semibold);
}
.ml-2 {
  margin-left: 8px;
}
.muted {
  color: var(--admin-text-secondary);
  font-size: var(--type-size-label);
}
.review-head {
  display: flex;
  align-items: center;
  gap: 12px;
  margin-bottom: 8px;
}
.review-content {
  color: var(--admin-text);
  line-height: 1.6;
  margin-bottom: 10px;
}
.review-images {
  display: flex;
  gap: 8px;
  flex-wrap: wrap;
}
.review-img {
  width: 80px;
  height: 80px;
  border-radius: var(--radius-sm);
  border: 1px solid var(--admin-border-strong);
}
.reply-block {
  margin-top: 16px;
  padding-top: 14px;
  border-top: 1px dashed var(--admin-border-strong);
}
.reply-label {
  font-size: var(--type-size-label);
  color: var(--admin-text-secondary);
  margin-bottom: 8px;
}
.reply-text {
  color: var(--admin-text);
  background: var(--admin-surface-muted);
  padding: 10px 12px;
  border-radius: 8px;
}
.reply-action {
  margin-top: 10px;
  text-align: right;
}
.log-line {
  font-size: var(--type-size-body);
}
.log-from {
  color: var(--admin-text-secondary);
}
.log-arrow {
  margin: 0 6px;
  color: var(--admin-accent);
}
.log-to {
  color: var(--admin-primary);
  font-weight: var(--type-weight-semibold);
}
.log-meta {
  margin-top: 4px;
  display: flex;
  align-items: center;
  gap: 8px;
}
.log-remark {
  font-size: var(--type-size-caption);
  color: var(--admin-text-secondary);
}
@media (max-width: 767px) {
  .detail-grid { grid-template-columns: minmax(0, 1fr); }
}
</style>
