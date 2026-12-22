<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { request, reason, confirmAction, useWork, csv, date, type Row, type Home } from './api'
import { ElMessage } from '@/i18n'
const props = defineProps<{ site: number; home: Home; page: string }>()
const emit = defineEmits<{ changed: [] }>()
const { busy, run, error } = useWork()
const mode: Record<string, string> = {
  待审心愿: 'pending',
  举报处理: 'reported',
  公开内容: 'public',
  心愿与还愿: 'finished',
  明灯: 'lamp',
}
const current = ref<Row>(),
  query = ref(''),
  event = ref(''),
  filter = ref(props.page === '报名名册' ? '待确认' : '')
const legacy = ref(0),
  roomForm = ref<Row>({})
const edit = ref<Row>(),
  step = ref(1),
  notes = ref(false)
const zone = computed(() => props.home.rooms.find((r) => r.site === props.site)?.zone)
const halls = computed(() => props.home.halls.filter((h) => h.site === props.site))
const selectedMode = ref(mode[props.page] || 'pending')
const rows = computed<Row[]>(() => {
  const list =
    current.value?.[
      (
        { 活动管理: 'events', 报名名册: 'roster', 意见反馈: 'feedback', 共修小组: 'circles' } as Record<
          string,
          string
        >
      )[props.page] || 'posts'
    ] || []
  return list.filter(
    (x: Row) =>
      (!query.value || [x.title, x.body, x.signature, x.alias, x.kind].join(' ').includes(query.value)) &&
      (!filter.value || x.status === filter.value) &&
      (!event.value || event.value === x.event) &&
      (props.page !== '意见反馈' || notes.value || !x.at),
  )
})
async function read() {
  current.value = await request('opsRecords', {
    site: props.page === '历史归档' ? legacy.value : props.site,
    page: step.value,
    mode: selectedMode.value,
  })
  const s = current.value!.site
  roomForm.value = { intro: s?.intro || '', notice: s?.notice || '', enabled: s?.enabled !== 0 }
}
const reload = () => run(read)
onMounted(reload)
function move(n: number) {
  step.value = n
  reload()
}
function cleanText(s: string) {
  return s.replace('T', ' ')
}
function showEvent(x?: Row) {
  edit.value = x
    ? { ...x, open: !!x.open, description: x.description || '', hall: x.hall || '' }
    : { title: '', start: '', capacity: 30, hall: '', description: '', open: false, deadline: 0 }
}
function save() {
  run(async () => {
    const data = edit.value!
    if (data.open) await confirmAction('确认按 ' + zone.value + ' 当地时间开放报名？')
    await request('opsEvent', {
      site: props.site,
      id: data.id,
      title: data.title,
      hall: data.hall,
      description: data.description,
      start: data.start,
      deadline: data.deadline,
      capacity: data.capacity,
      open: data.open,
    })
    edit.value = undefined
    await read()
    emit('changed')
    ElMessage.success('活动已保存')
  })
}
function act(row: Row, operation: string, status: string, title: string, requireNote = false) {
  run(async () => {
    const note = requireNote ? await reason(title) : (await confirmAction(title), '')
    await request(operation, {
      site: props.site,
      id: row.id || row.code,
      status,
      note,
      paused: !row.paused,
      open: !row.open,
    })
    await read()
    emit('changed')
    ElMessage.success('已处理')
  })
}
function exportRows() {
  csv('十方报名名册', [
    ['活动', '时间', '报名人', '状态'],
    ...rows.value.map((x) => [x.title, cleanText(x.start), x.alias, x.status]),
  ])
}
function print() {
  window.print()
}
function saveRoom() {
  run(async () => {
    await confirmAction('立即保存该分区的资料和开放状态？')
    await request('opsRoom', { ...roomForm.value, site: props.site })
    await read()
    emit('changed')
  })
}
</script>
<template>
  <section>
    <div class="sf-tools">
      <h2>{{ page }}</h2>
      <select v-if="page === '心愿与还愿'" v-model="selectedMode" aria-label="内容类型" @change="move(1)">
        <option value="finished">已还愿</option>
        <option value="public">已公开</option>
        <option value="pending">待审</option>
      </select>
      <input
        v-if="!['分区主页', '历史归档'].includes(page)"
        v-model.trim="query"
        type="search"
        aria-label="本页查找"
        placeholder="本页查找"
      />
      <template v-if="page === '报名名册'">
        <select v-model="event" aria-label="活动">
          <option value="">全部活动</option>
          <option v-for="r in current?.events" :key="r.id" :value="r.id">
            {{ r.title }} · {{ cleanText(r.start) }}
          </option>
        </select>
        <select v-model="filter" aria-label="报名状态">
          <option value="">全部状态</option>
          <option v-for="s in ['待确认', '确认', '驳回', '取消']" :key="s">{{ s }}</option>
        </select>
        <button @click="exportRows" :disabled="!rows.length">导出 CSV</button><button @click="print">打印</button>
      </template>
      <label v-if="page === '意见反馈'"><input type="checkbox" v-model="notes" /> 包含已处理</label>
      <button @click="reload" :disabled="busy">刷新</button>
      <button v-if="page === '活动管理'" class="sf-primary" @click="showEvent()">新增活动</button>
    </div>
    <p v-if="error && !edit" role="alert">{{ error }}</p>
    <p class="sf-note" v-if="mode[page]">
      仅展示主动提交审核、已公开或遭举报的同房内容。私人和仅链接可见的内容不会出现在此处。
    </p>
    <p v-if="page === '活动管理'" class="sf-note">活动按 {{ zone }} 当地时间显示，名额包含待确认和已确认的报名。</p>
    <div v-if="page === '历史归档'">
      <p class="sf-note">以下 21 个原场地保留历史数据，不作为游客当前入口。仅供查询。</p>
      <select aria-label="历史场地" v-model.number="legacy" @change="reload">
        <option v-for="item in current?.archive" :value="item.site" :key="item.site">{{ item.title }}</option>
      </select>
      <div v-for="entry in current?.events" :key="entry.id" class="sf-line">
        <div>
          {{ entry.title }}<small>{{ cleanText(entry.start) }} · {{ entry.registered }} 人</small>
        </div>
      </div>
      <p v-if="current" class="sf-note">
        历史报名 {{ current.roster.length }} 人 · 反馈 {{ current.feedback.length }} 条
      </p>
      <div v-for="r in current?.roster" :key="r.id" class="sf-line">
        <div>
          {{ r.title }} · {{ r.alias }}<small>{{ r.status }}</small>
        </div>
      </div>
      <div v-for="r in current?.feedback" :key="r.id" class="sf-line">
        <div>{{ r.body }}</div>
      </div>
    </div>
    <form v-else-if="page === '分区主页' && current" class="sf-form" @submit.prevent="saveRoom">
      <label>分区介绍<textarea v-model="roomForm.intro" maxlength="300" /></label>
      <label>分区公告<textarea v-model="roomForm.notice" maxlength="120" /></label>
      <label><input type="checkbox" v-model="roomForm.enabled" /> 允许进入分区（同时受发布版配置影响）</label>
      <button class="sf-primary" :disabled="busy">保存分区主页</button>
    </form>
    <template v-else-if="!['分区主页', '历史归档'].includes(page)">
      <div v-for="x in rows" :key="x.id || x.code" class="sf-line">
        <template v-if="page === '活动管理'">
          <div>
            <strong>{{ x.title }}</strong
            ><small
              >{{ cleanText(x.start) }} · {{ x.open ? '已开放' : '暂停' }} · {{ x.registered }} /
              {{ x.capacity }} 人 · 待确认 {{ x.pending }}</small
            >
          </div>
          <button @click="showEvent(x)">编辑</button
          ><button
            @click="act(x, 'opsToggle', '', x.open ? '暂停此活动报名？' : '重新开放报名？')"
            :disabled="busy"
          >
            {{ x.open ? '暂停' : '开放' }}
          </button>
        </template>
        <template v-else-if="page === '报名名册'">
          <div>
            <strong>{{ x.alias }}</strong
            ><small>{{ x.title }} · {{ cleanText(x.start) }} · {{ x.status }}</small>
          </div>
          <template v-if="x.status === '待确认'"
            ><button @click="act(x, 'opsRoster', '确认', '确认此人报名？')" :disabled="busy">确认报名</button
            ><button @click="act(x, 'opsRoster', '驳回', '驳回报名', true)" :disabled="busy">驳回</button></template
          >
        </template>
        <template v-else-if="page === '共修小组'"
          ><div>
            <strong>{{ x.title }}</strong
            ><small>每日 {{ x.minute }} · {{ x.people }} 人 · 今日修行 {{ x.today }} 人</small>
          </div>
          <button :disabled="busy" @click="act(x, 'opsCircle', '', x.paused ? '恢复小组？' : '暂停加入与打卡？')">
            {{ x.paused ? '恢复' : '暂停' }}
          </button></template
        >
        <template v-else-if="page === '意见反馈'"
          ><div>
            {{ x.body }}<small v-if="x.at">{{ date(x.at) }} · {{ x.note }}</small>
          </div>
          <button v-if="!x.at" :disabled="busy" @click="act(x, 'opsFeedback', '', '处理反馈', true)">
            登记处理结果
          </button></template
        >
        <template v-else>
          <div>
            <small
              >{{ x.kind }} · {{ x.signature }} · {{ date(x.created) }} ·
              {{ x.status === 'room' ? '同房' : x.status === 'pending' ? '待审' : '已公开' }} · 举报
              {{ x.reports }}</small
            >
            <p>{{ x.body }}</p>
            <small v-if="x.finished">已还愿 · {{ x.gratitude }}</small
            ><small>到期 {{ date(x.expires) }}</small>
          </div>
          <button
            v-if="x.status === 'pending'"
            class="sf-primary"
            :disabled="busy"
            @click="act(x, 'opsReview', 'public', '确认公开这条内容？')"
          >
            通过
          </button>
          <button
            v-if="x.reports"
            :disabled="busy"
            @click="act(x, 'opsReview', 'clear', '举报不成立，保留原可见范围', true)"
          >
            举报不成立
          </button>
          <button :disabled="busy" @click="act(x, 'opsReview', 'hidden', '下架内容', true)">下架</button>
        </template>
      </div>
      <p v-if="!rows.length && !error" class="sf-empty">{{ busy ? '读取中…' : '当前条件下没有记录' }}</p>
      <div class="sf-tools" v-if="mode[page] && (step > 1 || current?.more)">
        <button :disabled="busy || step === 1" @click="move(step - 1)">上一页</button>第 {{ step }} 页<button
          :disabled="busy || !current?.more"
          @click="move(step + 1)"
        >
          下一页
        </button>
      </div>
    </template>
    <el-dialog
      :model-value="!!edit"
      :title="edit?.id ? '编辑活动' : '新增活动'"
      append-to-body
      width="min(560px,94vw)"
      :close-on-click-modal="false"
      @close="edit = undefined"
    >
      <form class="sf-console sf-form" v-if="edit" @submit.prevent="save">
        <label>活动名称<input v-model="edit.title" required maxlength="60" /></label>
        <label
          >殿堂<select v-model="edit.hall">
            <option value="">整个分区</option>
            <option v-for="h in halls" :key="h.id" :value="h.id">{{ h.venueTitle }} · {{ h.title }}</option>
          </select></label
        >
        <label>开始时间 · {{ zone }}<input v-model="edit.start" required type="datetime-local" /></label>
        <label
          >报名截止 · 本机时间（可选）<input
            type="datetime-local"
            :value="
              edit.deadline
                ? new Date(edit.deadline - new Date(edit.deadline).getTimezoneOffset() * 60000)
                    .toISOString()
                    .slice(0, 16)
                : ''
            "
            @change="edit.deadline = Date.parse(($event.target as HTMLInputElement).value) || 0"
        /></label>
        <label>名额<input v-model.number="edit.capacity" type="number" required min="1" max="5000" /></label>
        <label>活动说明<textarea v-model="edit.description" maxlength="300" /></label>
        <label><input type="checkbox" v-model="edit.open" /> 开放报名</label>
        <p v-if="error" role="alert">{{ error }}</p>
        <button class="sf-primary" :disabled="busy">保存活动</button>
      </form>
    </el-dialog>
  </section>
</template>
