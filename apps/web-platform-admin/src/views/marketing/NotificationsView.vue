<template>
  <div class="dfx-page">
    <PageHeader :title='$t("消息与公告")'>
      <template #actions>
        <el-button @click="openComposer('notice')">{{ $t('发送通知') }}</el-button>
        <el-button type="primary" @click="openComposer('announcement')">{{ $t('发布公告') }}</el-button>
      </template>
    </PageHeader>

    <el-tabs v-model="tab" @tab-change="load">
      <el-tab-pane :label='$t("系统公告")' name="announcements" />
      <el-tab-pane :label='$t("发送记录")' name="messages" />
    </el-tabs>
    <div v-if="tab === 'announcements'" class="dfx-card">
      <DataTable :data="announcements" :loading="loading" :total="announcementTotal" v-model:page="announcementPage.page" v-model:size="announcementPage.size" @change="load">
        <el-table-column :label='$t("公告")' min-width="220">
          <template #default="{ row }"><details><summary>{{ row.title }}</summary><p class="notice-body">{{ row.content }}</p></details></template>
        </el-table-column>
        <el-table-column :label='$t("接收范围")' width="115">
          <template #default="{ row }">{{ $t(audiences[row.targetAudience] || row.targetAudience) }}</template>
        </el-table-column>
        <el-table-column :label='$t("发布时间")' prop="publishTime" min-width="165" />
        <el-table-column :label='$t("状态")' width="110">
          <template #default="{ row }">{{ $t(row.status === 'published' ? '已发布' : row.status === 'draft' ? '草稿' : '已下架') }}</template>
        </el-table-column>
        <el-table-column :label='$t("操作")' width="100">
          <template #default="{ row }">
            <el-button link :type="row.status === 'published' ? 'warning' : 'primary'" :loading="changingId === row.id" @click="changeStatus(row)">
              {{ $t(row.status === 'published' ? '下架' : '发布') }}
            </el-button>
          </template>
        </el-table-column>
      </DataTable>
    </div>
    <div v-else class="dfx-card">
      <DataTable :data="records" :loading="loading" :total="recordTotal" v-model:page="recordPage.page" v-model:size="recordPage.size" @change="load">
        <el-table-column :label='$t("标题")' prop="title" min-width="180" />
        <el-table-column :label='$t("接收人 ID")' prop="userId" width="120" />
        <el-table-column :label='$t("发送时间")' prop="createTime" min-width="180" />
        <el-table-column :label='$t("状态")' width="115"><template #default>{{ $t('已投到站内') }}</template></el-table-column>
      </DataTable>
    </div>

    <el-dialog v-model="open" :title="$t(mode === 'notice' ? '发送通知' : '发布公告')" width="min(550px, calc(100vw - 32px))" :close-on-click-modal="false" :show-close="!sending" append-to-body>
      <el-form label-position="top" :disabled="sending" @submit.prevent="submit">
        <el-form-item v-if="mode === 'notice'" :label='$t("接收信众")' required>
          <el-select v-model="form.userId" filterable remote :remote-method="findUsers" :loading="searching" :placeholder='$t("搜索信众昵称")' style="width:100%">
            <el-option v-for="user in users" :key="user.userId" :value="String(user.userId)" :label="`${user.nickname || $t('信众')} · #${user.userId}`" />
          </el-select>
        </el-form-item>
        <el-form-item v-else :label='$t("接收范围")' required>
          <el-select v-model="form.audience" style="width:100%">
            <el-option :label='$t("全部 H5 用户")' value="all" />
            <el-option :label='$t("信众")' value="customer" />
            <el-option :label='$t("法师")' value="master" />
          </el-select>
        </el-form-item>
        <el-form-item :label='$t("标题")' required><el-input v-model="form.title" maxlength="128" /></el-form-item>
        <el-form-item :label='$t("正文")' required><el-input v-model="form.content" type="textarea" :rows="5" maxlength="512" show-word-limit /></el-form-item>
      </el-form>
      <template #footer>
        <el-button :disabled="sending" @click="open = false">{{ $t('取消') }}</el-button>
        <el-button type="primary" :loading="sending" :disabled="!canSubmit" @click="submit">{{ $t(mode === 'notice' ? '发送' : '发布') }}</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import PageHeader from '@/components/PageHeader.vue'
import DataTable from '@/components/DataTable.vue'
import { ElMessage } from '@/i18n'
import { getUserList } from '@/api/user'
import { createAnnouncement, getAnnouncements, getInAppSendRecords, pushMessage, updateAnnouncementStatus, type InAppSendRecord } from '@/api/message'
import type { AdminUserItem, SystemAnnouncement } from '@/types'
import { t } from '../../../../../packages/localization/language'

const tab = ref<'announcements' | 'messages'>('announcements')
const audiences: Record<string, string> = { all: '全部 H5 用户', customer: '信众', master: '法师', temple_admin: '寺院后台' }
const announcements = ref<SystemAnnouncement[]>([])
const records = ref<InAppSendRecord[]>([])
const announcementTotal = ref(0)
const recordTotal = ref(0)
const announcementPage = reactive({ page: 1, size: 20 })
const recordPage = reactive({ page: 1, size: 20 })
const loading = ref(false)
const changingId = ref(0)
let listRequest = 0

const open = ref(false)
const sending = ref(false)
const searching = ref(false)
const users = ref<AdminUserItem[]>([])
const mode = ref<'notice' | 'announcement'>('notice')
const form = reactive({ title: '', content: '', userId: '', audience: 'all' })
const canSubmit = computed(() => !!(form.title.trim() && form.content.trim() && (mode.value === 'announcement' || form.userId)))
let userRequest = 0

async function load() {
  const request = ++listRequest
  loading.value = true
  const work = tab.value === 'announcements'
    ? getAnnouncements(announcementPage).then(({ list, total }) => {
      if (request === listRequest) { announcements.value = list; announcementTotal.value = total }
    })
    : getInAppSendRecords(recordPage).then(({ list, total }) => {
      if (request === listRequest) { records.value = list; recordTotal.value = total }
    })
  await work.catch(() => {}).finally(() => { if (request === listRequest) loading.value = false })
}

function openComposer(next: typeof mode.value) {
  mode.value = next
  Object.assign(form, { title: '', content: '', userId: '', audience: 'all' })
  open.value = true
  if (next === 'notice') void findUsers('')
}

async function findUsers(keyword: string) {
  const request = ++userRequest
  searching.value = true
  await getUserList({ keyword, page: 1, size: 20 }).then(({ list }) => {
    if (request === userRequest) users.value = list
  }).catch(() => { if (request === userRequest) users.value = [] })
    .finally(() => { if (request === userRequest) searching.value = false })
}

async function submit() {
  if (!canSubmit.value || sending.value) return
  sending.value = true
  const message = { title: form.title.trim(), content: form.content.trim() }
  const notice = mode.value === 'notice'
  const request = notice
    ? pushMessage({ ...message, userId: form.userId, pushType: 'in_app' })
    : createAnnouncement({ ...message, type: 'system', targetAudience: form.audience })
  await request.then(() => {
    open.value = false
    tab.value = notice ? 'messages' : 'announcements'
    if (notice) recordPage.page = 1
    else announcementPage.page = 1
    ElMessage.success(t(notice ? '已投到站内' : '公告已发布'))
    void load()
  }).catch(() => {}).finally(() => { sending.value = false })
}

async function changeStatus(row: SystemAnnouncement) {
  if (changingId.value) return
  changingId.value = row.id
  await updateAnnouncementStatus(row.id, row.status === 'published' ? 'offline' : 'published')
    .then(load).catch(() => {}).finally(() => { changingId.value = 0 })
}

onMounted(load)
</script>

<style scoped>
.notice-body { white-space: pre-wrap; overflow-wrap: anywhere; }
</style>
