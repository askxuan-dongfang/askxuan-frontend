<script setup lang="ts">
import { ElMessage } from '@/i18n'
import { t as uiText } from '../../../../packages/localization/language'

import { ref, reactive, onMounted } from 'vue'

import { Refresh, ChatLineSquare, Search } from '@element-plus/icons-vue'
import PageHeader from '@/components/PageHeader.vue'
import DataTable from '@/components/DataTable.vue'
import MobileTaskList from '@/components/MobileTaskList.vue'
import StatusTag from '@/components/StatusTag.vue'
import { listReviews, replyReview } from '@/api/review'
import { useAuthStore } from '@/stores/auth'
import { formatDate, parseImages } from '@/utils/format'
import type { Review } from '@/types'

const auth = useAuthStore()

const loading = ref(false)
const loadError = ref('')
const list = ref<Review[]>([])
const total = ref(0)
const query = reactive({ status: '', rating: undefined as number | undefined, page: 1, size: 20 })

const replyVisible = ref(false)
const replyContent = ref('')
const replying = ref(false)
const currentReview = ref<Review | null>(null)

async function load() {
  loading.value = true
  loadError.value = ''
  try {
    const r = await listReviews({
      targetType: 'booking',
      status: query.status || undefined,
      rating: query.rating,
      page: query.page,
      size: query.size
    })
    list.value = r.list || []
    total.value = r.total || 0
  } catch (error) {
    loadError.value = error instanceof Error ? error.message : '评价列表加载失败'
  } finally {
    loading.value = false
  }
}

function onSearch() {
  query.page = 1
  load()
}
function onPageChange(p: { page: number; size: number }) {
  query.page = p.page
  query.size = p.size
  load()
}

function openReply(row: Review) {
  currentReview.value = row
  replyContent.value = ''
  replyVisible.value = true
}

async function submitReply() {
  if (!currentReview.value) return
  if (!replyContent.value.trim()) {
    ElMessage.warning(uiText('请输入回复内容'))
    return
  }
  replying.value = true
  try {
    await replyReview(currentReview.value.id, String(auth.userInfo?.userId ?? '0'), replyContent.value.trim())
    ElMessage.success(uiText('回复成功'))
    currentReview.value.masterReply = replyContent.value.trim()
    replyVisible.value = false
  } finally {
    replying.value = false
  }
}

onMounted(load)
</script>

<template>
  <div class="df-page">
    <PageHeader :title='$t("评价管理")'>
      <el-button :icon="Refresh" @click="load">{{ $t("刷新") }}</el-button>
    </PageHeader>

    <div class="df-card list-card">
      <div class="filter-bar ax-quick-filter">
        <el-select v-model="query.status" :placeholder='$t("状态筛选")' :aria-label='$t("状态筛选")' clearable style="width: 140px" @change="onSearch">
          <el-option :label='$t("正常")' value="normal" />
          <el-option :label='$t("已隐藏")' value="hidden" />
        </el-select>
        <el-select v-model="query.rating" :placeholder='$t("评分筛选")' :aria-label='$t("评分筛选")' clearable style="width: 140px" @change="onSearch">
          <el-option :label="$t('5 星')" :value="5" />
          <el-option :label="$t('4 星')" :value="4" />
          <el-option :label="$t('3 星')" :value="3" />
          <el-option :label="$t('2 星')" :value="2" />
          <el-option :label="$t('1 星')" :value="1" />
        </el-select>
        <el-button class="ax-desktop-only" :icon="Search" type="primary" plain @click="onSearch">{{ $t("查询") }}</el-button>
      </div>

      <div v-if="loadError" class="ax-page-feedback is-error" role="alert">
        <div class="ax-page-feedback__copy">{{ $t(loadError) }}</div>
        <el-button :loading="loading" @click="load">{{ $t("重试") }}</el-button>
      </div>

      <DataTable v-else class="desktop-table"
        :data="list"
        :loading="loading"
        :total="total"
        :page="query.page"
        :size="query.size"
        row-key="id"
        @change="onPageChange"
      >
        <el-table-column prop="reviewNo" :label='$t("评价编号")' width="160" />
        <el-table-column :label='$t("评价内容")' min-width="240">
          <template #default="{ row }">
            <strong>{{ $t((row.serviceName || $t('预约服务'))) }} · {{ row.masterName || $t('全院执行') }}</strong><div class="review-content-cell">{{ row.content }}</div><p v-if="row.masterReply" class="muted">{{ $t("服务方回复：") }}{{ row.masterReply }}</p>
            <div class="review-imgs" v-if="parseImages(row.images).length">
              <el-image
                v-for="(img, i) in parseImages(row.images).slice(0, 4)"
                :key="i"
                :src="img"
                fit="cover"
                class="mini-img"
                :preview-src-list="parseImages(row.images)"
                :preview-teleported="true"
              />
            </div>
          </template>
        </el-table-column>
        <el-table-column :label='$t("评分")' width="150">
          <template #default="{ row }"><el-rate :model-value="row.rating" disabled size="small" /></template>
        </el-table-column>
        <el-table-column :label='$t("关联预约")' width="160"><template #default="{ row }"><router-link :to="`/bookings/${row.targetId}`">{{ $t("查看订单与回执") }}</router-link></template></el-table-column>
        <el-table-column :label='$t("状态")' width="90">
          <template #default="{ row }"><StatusTag :status="row.status" kind="review" /></template>
        </el-table-column>
        <el-table-column :label='$t("时间")' width="160">
          <template #default="{ row }">{{ $t(formatDate(row.createTime)) }}</template>
        </el-table-column>
        <el-table-column :label='$t("操作")' width="100" fixed="right">
          <template #default="{ row }">
            <span v-if="row.masterReply">{{ $t("已回复") }}</span><el-button v-else-if="auth.can('temple.reviews.write')" link type="primary" size="small" :icon="ChatLineSquare" @click="openReply(row as Review)">{{ $t("回复") }}</el-button>
          </template>
        </el-table-column>
      </DataTable>
      <MobileTaskList v-if="!loadError" v-model:page="query.page" :items="list" :loading="loading" :total="total" :size="query.size" @change="load">
        <template #item="{ item: row }">
          <article class="mobile-task-card">
            <div class="mobile-task-card__head">
              <strong>{{ $t(row.serviceName || '预约服务') }}</strong><StatusTag :status="row.status" kind="review" />
            </div>
            <div class="mobile-task-card__meta">{{ row.masterName || $t('全院执行') }} · {{ formatDate(row.createTime) }}</div>
            <el-rate :model-value="row.rating" disabled size="small" />
            <p class="review-text">{{ row.content }}</p>
            <div v-if="parseImages(row.images).length" class="review-imgs">
              <el-image v-for="(img, index) in parseImages(row.images).slice(0, 4)" :key="index" :src="img" fit="cover" class="mini-img"
                :preview-src-list="parseImages(row.images)" preview-teleported />
            </div>
            <p v-if="row.masterReply" class="mobile-task-card__meta review-text">{{ $t('服务方回复：') }}{{ row.masterReply }}</p>
            <div class="mobile-task-card__foot">
              <router-link v-if="auth.can('temple.bookings.read')" class="review-order" :to="'/bookings/' + row.targetId">{{ $t('查看订单与回执') }}</router-link>
              <el-button v-if="!row.masterReply && auth.can('temple.reviews.write')" type="primary" link @click="openReply(row)">{{ $t('回复') }}</el-button>
            </div>
          </article>
        </template>
      </MobileTaskList>
    </div>

    <el-dialog v-model="replyVisible" :title='$t("回复评价")' width="520px" append-to-body>
      <div v-if="currentReview" class="reply-dialog">
        <el-rate :model-value="currentReview.rating" disabled />
        <div class="reply-dialog-content">{{ currentReview.content }}</div>
        <el-input v-model="replyContent" type="textarea" :rows="4" :placeholder='$t("请输入回复内容")' maxlength="500" show-word-limit />
      </div>
      <template #footer>
        <el-button @click="replyVisible = false" data-quiet-action="cancel">{{ $t("取消") }}</el-button>
        <el-button type="primary" :loading="replying" @click="submitReply">{{ $t("发送回复") }}</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.list-card {
  padding: 18px 20px;
}
.filter-bar {
  display: flex;
  gap: 10px;
  margin-bottom: 16px;
}
.review-content-cell {
  color: var(--admin-text);
  line-height: 1.5;
  display: -webkit-box;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
  overflow: hidden;
}
.review-imgs {
  display: flex;
  gap: 6px;
  margin-top: 6px;
}
.mini-img {
  width: 44px;
  height: 44px;
  border-radius: 6px;
  border: 0;
}
.review-text { margin: 0; overflow-wrap: anywhere; white-space: pre-wrap; }
.review-order { display: inline-flex; align-items: center; min-height: 44px; color: var(--admin-primary); }
.reply-dialog-content {
  background: var(--admin-surface-muted);
  padding: 10px 12px;
  border-radius: 8px;
  color: var(--admin-text);
  margin: 10px 0;
  line-height: 1.5;
}
</style>
