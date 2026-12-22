<script setup lang="ts">
import { computed, ref, onMounted } from 'vue'
import { useWork, type Home, type Row, request, confirmAction } from './api'
import { ElMessage } from '@/i18n'
const props = defineProps<{ home: Home; site: number; page: string }>()
const global = props.page === '统一风格',
  test = props.page === '试答与效果'
const { busy, error, run } = useWork()
const area = ref(0),
  setup = ref<Row[]>([]),
  config = ref<Row>(),
  question = ref(''),
  answer = ref(''),
  metrics = ref<Row[]>([])
const hallName = (n: number) =>
  props.home.halls.find((h) => h.site === props.site && h.slot === n)?.venueTitle || ''
const tones = ['温和女声', '清亮女声', '柔和女声', '沉静女声', '沉稳男声', '清朗男声', '温和男声', '浑厚男声']
async function load() {
  const info = await request('voiceInfo', { site: props.site, hall: area.value })
  const row = global ? info.admin.defaults : info.admin.overrides
  config.value = {
    prompt: row.prompt || '',
    enabled: row.enabled ?? info.admin.defaults.enabled,
    voice: row.voice || '',
    inherited: info.admin.defaults.prompt,
  }
  if (!global) setup.value = (await request('voiceBoard', { site: props.site })).setup
  if (test) metrics.value = (await request('opsMetrics')).counts.filter((x: Row) => x.site === props.site)
}
function select(n: number) {
  area.value = n
  answer.value = ''
  config.value = undefined
  run(load)
}
const metric = (kind: string) => metrics.value.filter((r) => r.kind === kind).reduce((s, r) => s + Number(r.n), 0)
const ok = computed(() => metric('replies'))
function save(reset = false) {
  run(async () => {
    await confirmAction(
      reset
        ? '恢复此殿继承的全局设置？'
        : global
          ? '更新全局回应风格？已有独立配置仍然保留。'
          : '立即更新此殿的回应配置？',
    )
    const { voice, prompt, enabled } = config.value!
    await request('setVoice', { site: props.site, hall: area.value, voice, prompt, enabled, global, reset })
    await load()
    ElMessage.success('已保存，新对话生效')
  })
}
function trial() {
  run(async () => {
    answer.value = ''
    const result = await request('opsTrial', { site: props.site, hall: area.value, question: question.value })
    answer.value = result.text
    await load()
  })
}
onMounted(() => run(load))
</script>
<template>
  <section>
    <div class="sf-row">
      <h2>{{ page }}</h2>
      <router-link to="/ai/connections/models">模型与接入</router-link>
    </div>
    <p class="sf-note">
      语音引擎{{ home.modelsReady ? '就绪' : '未就绪' }}。设置开关只代表允许回应，模型服务状态以试答为准。
    </p>
    <p v-if="error" role="alert">{{ error }} <button @click="run(load)">重新读取</button></p>
    <div class="sf-split" :class="{ single: global }">
      <div v-if="!global" class="sf-halls">
        <button
          v-for="r in setup"
          :key="r.hall"
          :disabled="busy"
          :aria-pressed="area === r.hall"
          @click="select(r.hall)"
        >
          <strong>{{ r.place }} · {{ r.name }}</strong
          ><small
            >{{ hallName(r.hall) }} · {{ r.mode === 'closed' ? '关闭' : r.custom ? '独立配置' : '继承全局' }}</small
          >
        </button>
      </div>
      <div v-if="config" class="sf-form">
        <template v-if="test">
          <div class="sf-row">
            <span>成功 {{ ok }}</span
            ><span>失败 {{ metric('errors') }}</span
            ><span>平均耗时 {{ ok ? Math.round(metric('replyMs') / ok) + ' ms' : '—' }}</span>
          </div>
          <label
            >模拟提问<textarea
              maxlength="180"
              v-model="question"
              placeholder="用一条不含个人资料的问题测试当前角色"
            />
          </label>
          <p class="sf-note">调用平台调试模型，可能消耗额度，记录留在平台调试历史。仅测试文字效果。</p>
          <button :disabled="busy || !question.trim()" class="sf-primary" @click="trial">
            {{ busy ? '试答中…' : '开始试答' }}
          </button>
          <p aria-live="polite">{{ answer }}</p>
        </template>
        <template v-else>
          <label><input v-model="config.enabled" type="checkbox" /> 允许回应</label>
          <label
            >音色<select v-model="config.voice">
              <option value="">{{ global ? '随角色' : '继承全局' }}</option>
              <option v-for="(t, i) in tones" :key="t" :value="String(i + 45)">{{ t }}</option>
            </select></label
          >
          <label
            >语气与回应风格<textarea
              v-model="config.prompt"
              :placeholder="global ? '使用系统默认风格' : config.inherited || '留空继承全局'"
              maxlength="500"
            />
          </label>
          <div class="sf-tools">
            <button class="sf-primary" :disabled="busy" @click="save()">保存设置</button
            ><button :disabled="busy" v-if="!global" @click="save(true)">恢复继承</button>
          </div>
        </template>
      </div>
    </div>
  </section>
</template>
