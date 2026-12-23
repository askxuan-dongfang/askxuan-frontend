<script setup lang="ts">
import { computed, ref, onMounted, watch, defineAsyncComponent } from 'vue'
import { onBeforeRouteLeave, onBeforeRouteUpdate } from 'vue-router'
import { request, type Row, type Home, useWork, date, cash, categories, confirmAction, reason } from './api'
import { ElMessage } from '@/i18n'
const Viewer = defineAsyncComponent(() => import('./ModelViewer.vue'))
const props = defineProps<{ page: string; home: Home }>()
const emit = defineEmits<{ changed: []; open: [page: string] }>()
const { busy, error, run } = useWork()
const data = ref<Row>(),
  edit = ref<Row>(),
  modal = ref(false),
  model = ref<Row>(),
  index = ref(-1),
  query = ref(''),
  scope = ref(''),
  upload = ref<HTMLInputElement>()
const cfg = computed(() => data.value?.config as Row)
const names: Record<string, string> = {
  国家与地区: 'regions',
  寺院与场地: 'venues',
  殿堂: 'halls',
  造像: 'figures',
  分区与维护: 'rooms',
  商品与定价: 'products',
  聆听时段: 'rooms',
  修行奖励: 'rewards',
  公告与推荐: 'banners',
  多语言内容: 'translations',
  '3D 资源': 'models',
  发布与回退: 'versions',
}
const group = computed(() => names[props.page])
const rows = computed<Row[]>(() => data.value?.[group.value] || cfg.value?.[group.value] || [])
const roles = [
  '释迦牟尼佛',
  '观世音菩萨',
  '药师佛',
  '知行师父',
  '地藏菩萨',
  '文财神',
  '药师佛',
  '阿弥陀佛',
  '说法佛',
  '明觉长老',
  '弥勒佛',
  '文殊菩萨',
  '半跏思惟菩萨',
  '行走佛',
  '涅槃佛',
  '千手观音',
  '毗卢遮那佛',
]
const languages = {
  'zh-TW': '繁体中文',
  en: '英语',
  ja: '日语',
  ko: '韩语',
  vi: '越南语',
  th: '泰语',
  hi: '印地语',
  id: '印尼语',
  ms: '马来语',
  tl: '菲律宾语',
}
const currentModel = computed(() =>
  group.value === 'figures' ? data.value?.models.find((x: Row) => x.id === edit.value?.model) : model.value,
)
const options = computed(() =>
  ['regions', 'venues', 'halls', 'figures', 'banners'].flatMap((k) =>
    cfg.value[k].map((r: Row) => ({ id: r.id, title: r.title, kind: k })),
  ),
)
const lookup = (k: string, id: any) => cfg.value[k].find((r: Row) => r.id === id)
const venue = (r: Row) => (group.value === 'figures' ? lookup('halls', r.hall)?.venue : r.venue)
const hallName = (r: Row) => [lookup('venues', r?.venue)?.title, r?.title].filter(Boolean).join(' · ')
const captions: Record<string, (r: Row) => string> = {
  regions: (r) => r.country + ' · ' + r.zone,
  venues: (r) => lookup('regions', r.region)?.title + ' · ' + r.city + ' · ' + r.tradition,
  halls: (r) =>
    lookup('venues', r.venue)?.title +
    ' · ' +
    cfg.value.rooms.find((s: Row) => s.site === r.site)?.title +
    ' · 殿位 ' +
    (r.slot + 1),
  figures: (r) =>
    hallName(lookup('halls', r.hall)) +
    ' · ' +
    (data.value?.models.find((x: Row) => x.id === r.model)?.title || '未绑定'),
  products: (r) =>
    [
      categories[r.category],
      cash(r.amountCents),
      r.days ? r.days + ' 天' : '单次或长期',
      r.venues.length ? r.venues.map((v: string) => lookup('venues', v)?.title).join('、') : '全部寺院',
    ].join(' · '),
  rooms: (r) =>
    props.page === '聆听时段'
      ? '整点 ' + r.minutes + ' 分钟 · 节庆 ' + r.festival + ' 分钟'
      : lookup('regions', r.region)?.title + ' · 每房 ' + r.capacity + ' 人',
  banners: (r) => (lookup('venues', r.venue)?.title || '全区') + ' · ' + date(r.start) + ' 至 ' + date(r.end),
  rewards: (r) => '连续 ' + r.days + ' 天',
  translations: (r) =>
    (languages[r.lang as keyof typeof languages] || r.lang) +
    ' · ' +
    options.value.find((v) => v.id === r.target)?.title,
  models: (r) => (r.asset ? '内置造像 · ' + r.id : '上传模型 · ' + Math.ceil(r.bytes / 1024) + ' KB'),
  versions: (r) => date(r.at) + ' · ' + r.actor,
}
const shown = computed(() =>
  rows.value
    .map((r, i) => ({ r, i, caption: captions[group.value]?.(r) || '' }))
    .filter(
      ({ r, caption }) =>
        (!scope.value || venue(r) === scope.value) &&
        [r.title, r.note, r.sku, caption].join(' ').toLowerCase().includes(query.value.trim().toLowerCase()),
    ),
)
const create = computed(() => !['models', 'versions', 'rooms', 'rewards'].includes(group.value))
const newId = () => crypto.randomUUID().replace(/-/g, '')
const dirty = ref(false)
function close() {
  maintenance.value = false
  modal.value = false
  edit.value = undefined
  model.value = undefined
  dirty.value = false
}
async function guard() {
  if (!dirty.value) return true
  try {
    await confirmAction('还没有保存这次编辑，离开将放弃修改。')
    return true
  } catch {
    return false
  }
}
onBeforeRouteLeave(guard)
onBeforeRouteUpdate(guard)
watch(
  () => props.page,
  () => {
    close()
    scope.value = ''
    query.value = ''
    error.value = ''
  },
)
function start(i: number) {
  error.value = ''
  index.value = i
  model.value = undefined
  const defaults: Record<string, Row> = {
    regions: { country: '', zone: 'Asia/Shanghai', style: 0 },
    venues: { region: cfg.value.regions[0].id, city: '', tradition: '', intro: '', notice: '' },
    halls: { venue: scope.value || cfg.value.venues[0].id },
    figures: {
      hall: cfg.value.halls.find((h: Row) => !scope.value || h.venue === scope.value)?.id,
      role: 0,
      model: 'lingyin',
      note: '',
      focus: '',
      x: 0,
      y: 0,
      z: 0,
      yaw: 0,
      scale: 1,
    },
    products: { sku: '', amountCents: 100, days: 7, category: 'offering', venues: [] },
    banners: { venue: '', text: '', start: Date.now(), end: Date.now() + 86400000 * 7 },
    translations: { lang: 'en', target: cfg.value.regions[0].id },
  }
  if (group.value === 'models') model.value = rows.value[i]
  else
    edit.value =
      i >= 0
        ? JSON.parse(JSON.stringify(rows.value[i]))
        : { id: newId(), title: '', enabled: true, sort: rows.value.length * 10, ...defaults[group.value] }
  modal.value = true
}
async function read() {
  data.value = await request('directory')
}
onMounted(() => run(read))
const hours = (stamp: number) =>
  new Date(stamp - new Date(stamp).getTimezoneOffset() * 60000).toISOString().slice(0, 16)
const dateChanged = (key: string, event: Event) => {
  const n = Date.parse((event.target as HTMLInputElement).value)
  if (Number.isFinite(n)) edit.value![key] = n
}
function save() {
  run(async () => {
    const item = edit.value!
    const config = JSON.parse(JSON.stringify(cfg.value))
    if (group.value === 'figures' && !item.hall) throw Error('请先选择已创建的殿堂')
    if (group.value === 'halls' && index.value < 0) {
      const v = lookup('venues', item.venue)
      const candidates = config.halls.filter((h: Row) => h.venue === item.venue && h.site >= 29)
      let site = candidates.at(-1)?.site
      if (!site || config.halls.filter((h: Row) => h.site === site).length === 6) {
        site = 21 + config.rooms.length
        config.rooms.push({
          site,
          region: v.region,
          title: v.title + ' · ' + (1 + Math.floor(candidates.length / 6)),
          capacity: 20,
          enabled: true,
          minutes: 5,
          festival: 20,
          chant: 'sutra',
        })
      }
      item.site = site
      item.slot = config.halls.filter((h: Row) => h.site === site).length
    }
    if (group.value === 'products' && !['offering', 'lamp', 'lantern', 'memory', 'incense'].includes(item.category))
      item.days = 0
    if (maintenance.value) Object.assign(config, item)
    else if (index.value === -1) config[group.value].push(item)
    else config[group.value][index.value] = item
    await request('saveDraft', { stamp: data.value!.stamp, config })
    close()
    await read()
    ElMessage.success('草稿已保存')
  })
}
function publish() {
  run(async () => {
    const note = await reason('发布整份目录、价格及运营配置')
    await request('publishVersion', { stamp: data.value!.stamp, note })
    await read()
    emit('changed')
    ElMessage.success('已发布，新访问使用此版本')
  })
}
function revert(id?: number) {
  run(async () => {
    await confirmAction(id ? '恢复此版本为草稿，将覆盖当前草稿。发布后才生效。' : '确认放弃全部未发布的目录修改？')
    await request(id ? 'restoreVersion' : 'discard', { id, stamp: data.value!.stamp })
    await read()
  })
}
const maintenance = ref(false)
function maintain() {
  maintenance.value = true
  edit.value = { maintenance: cfg.value.maintenance, message: cfg.value.message }
  modal.value = true
}
function uploadFile() {
  const file = upload.value?.files?.[0]
  if (!file) return
  run(async () => {
    if (file.size > 1500000 || !file.name.toLowerCase().endsWith('.stl'))
      throw Error('仅支持 1.5 MB 以内的二进制 STL')
    const raw = new Uint8Array(await file.arrayBuffer())
    let text = ''
    for (let i = 0; i < raw.length; i += 4096) text += String.fromCharCode(...raw.subarray(i, i + 4096))
    await request('uploadModel', { file: btoa(text), title: file.name.slice(0, 60) })
    await read()
    ElMessage.success('已加入资源库，请在造像中绑定')
  })
  upload.value!.value = ''
}
</script>
<template>
  <div v-if="data" class="sf-catalog">
    <div class="sf-tools">
      <input type="search" v-model="query" :placeholder="'搜索' + page" :aria-label="'搜索' + page" />
      <select v-if="['halls', 'figures'].includes(group)" v-model="scope" aria-label="寺院">
        <option value="">全部寺院</option>
        <option v-for="v in cfg.venues" :key="v.id" :value="v.id">{{ v.title }}</option>
      </select>
      <button v-if="create" class="sf-primary" @click="start(-1)">新增{{ page }}</button>
      <template v-if="group === 'models'"
        ><input hidden type="file" accept=".stl" ref="upload" @change="uploadFile" /><button
          class="sf-primary"
          @click="upload?.click()"
        >
          上传 STL
        </button></template
      >
      <button v-if="page === '分区与维护'" @click="maintain">全站维护</button>
      <button @click="run(read)" :disabled="busy">刷新</button>
      <span class="sf-gap"></span>
      <template v-if="data.dirty"
        ><span>有未发布草稿</span><button @click="revert()" :disabled="busy">放弃草稿</button
        ><button class="sf-primary" :disabled="busy" @click="publish">发布变更</button></template
      >
      <span v-else-if="data.version !== home.version" class="sf-note">已发布 v{{ data.version }}</span>
    </div>
    <p class="sf-note" v-if="group === 'rooms'">
      原有订单和祈愿仍按分区归档。只需暂停某一处场地时，请到「寺院与场地」调整。
    </p>
    <p class="sf-note" v-if="group === 'models'">
      支持二进制 STL，Y 轴朝上，单个文件不超过 1.5 MB。新上传的文件须绑定造像并发布后才会展示。
    </p>
    <p class="sf-note" v-if="group === 'halls'">
      新殿堂需要在「造像」绑定主尊后发布。同一殿堂中，排序最前的启用造像为主尊，其他造像可在观像时查看。
    </p>
    <p v-if="group === 'rewards'" class="sf-note">可调整称号与发放开关。保留已获得的装备与连续日数。</p>
    <div v-for="{ r, i, caption } in shown" :key="i" class="sf-line">
      <div>
        <strong>{{ group === 'versions' ? 'v' + r.id + ' · ' + r.note : r.title }}</strong
        ><small>{{ caption }}</small>
      </div>
      <span v-if="r.enabled === false" class="sf-warn">停用</span>
      <button v-if="group === 'versions'" :disabled="busy || r.id === data.version" @click="revert(r.id)">
        {{ r.id === data.version ? '当前版本' : '恢复为草稿' }}
      </button>
      <button v-else @click="start(i)">{{ group === 'models' ? '预览' : '编辑' }}</button>
    </div>
    <p class="sf-empty" v-if="!shown.length">没有匹配的内容</p>
    <el-dialog
      v-model="modal"
      :title="maintenance ? '全站维护' : group === 'models' ? '模型预览' : (index < 0 ? '新增' : '编辑') + page"
      :width="group === 'figures' ? 'min(1120px,96vw)' : 'min(680px,94vw)'"
      append-to-body
      destroy-on-close
      :close-on-click-modal="false"
      @closed="close"
    >
      <div class="sf-console sf-form" :class="{ 'sf-sculpt': group === 'figures' }">
        <form v-if="edit" @submit.prevent="save" @input="dirty = true" @change="dirty = true">
          <div class="sf-fields">
            <template v-if="maintenance"
              ><label><input v-model="edit.maintenance" type="checkbox" /> 暂停十方游览和新下单</label
              ><label>维护提示<textarea v-model="edit.message" maxlength="240" /></label
            ></template>
            <template v-else>
              <template v-if="group === 'translations'">
                <label
                  >内容<select v-model="edit.target">
                    <option v-for="v in options" :key="v.id" :value="v.id">
                      {{ v.title }} · {{ v.id.slice(0, 6) }}
                    </option>
                  </select></label
                >
                <label
                  >语言<select v-model="edit.lang">
                    <option v-for="(title, key) in languages" :key="key" :value="key">{{ title }}</option>
                  </select></label
                >
              </template>
              <label>名称<input v-model.trim="edit.title" maxlength="60" required /></label>
              <label v-if="'enabled' in edit"><input type="checkbox" v-model="edit.enabled" /> 启用</label>
              <label v-if="'sort' in edit && !['rewards', 'translations', 'products'].includes(group)"
                >排序<input type="number" min="0" v-model.number="edit.sort"
              /></label>
              <template v-if="group === 'regions'">
                <label>国家或地区<input v-model="edit.country" required /></label
                ><label>时区<input v-model="edit.zone" placeholder="Asia/Shanghai" required /></label>
                <label
                  >建筑风格<select v-model.number="edit.style">
                    <option
                      v-for="(n, i) in ['中式', '日式', '韩式', '泰式', '越式', '印度式', '爪哇式']"
                      :value="i"
                      :key="i"
                    >
                      {{ n }}
                    </option>
                  </select></label
                >
              </template>
              <template v-if="group === 'venues'">
                <label
                  >所属地区<select
                    v-model="edit.region"
                    :disabled="index >= 0 && cfg.halls.some((h: Row) => h.venue === edit!.id)"
                  >
                    <option v-for="r in cfg.regions" :key="r.id" :value="r.id">{{ r.title }}</option>
                  </select></label
                >
                <label>城市<input v-model="edit.city" required /></label
                ><label>信仰与宗派<input v-model="edit.tradition" required /></label>
                <label>介绍<textarea v-model="edit.intro" maxlength="600" /></label
                ><label>公告<textarea v-model="edit.notice" maxlength="200" /></label>
              </template>
              <label v-if="group === 'halls' || group === 'banners'"
                >场地<select :disabled="group === 'halls' && index >= 0" v-model="edit.venue">
                  <option v-if="group === 'banners'" value="">所有地区</option>
                  <option v-for="v in cfg.venues" :key="v.id" :value="v.id">{{ v.title }}</option>
                </select></label
              >
              <template v-if="group === 'figures'">
                <label
                  >殿堂<select v-model="edit.hall">
                    <option v-for="h in cfg.halls" :key="h.id" :value="h.id">{{ hallName(h) }}</option>
                  </select></label
                >
                <label
                  >角色原型<select v-model.number="edit.role">
                    <option v-for="(name, i) in roles" :key="i" :value="i">{{ name }}</option>
                  </select></label
                >
                <label
                  >造像模型<select v-model="edit.model">
                    <option v-for="m in data.models" :key="m.id" :value="m.id">
                      {{ m.title }} · {{ m.id.slice(0, 10) }}
                    </option>
                  </select></label
                >
                <label>文化介绍<textarea v-model="edit.note" maxlength="800" /></label
                ><label>回应主题<input v-model="edit.focus" maxlength="160" /></label>
              </template>
              <template v-if="group === 'products'">
                <label
                  >商品编号<input
                    v-model="edit.sku"
                    required
                    maxlength="40"
                    :disabled="index >= 0"
                    pattern="[a-z0-9_\-]+"
                /></label>
                <label
                  >类型<select v-model="edit.category" :disabled="index >= 0">
                    <option
                      v-for="(n, k) in categories"
                      :key="k"
                      :value="k"
                      :disabled="['beads', 'wood', 'outfit'].includes(String(k))"
                    >
                      {{ n }}
                    </option>
                  </select></label
                >
                <label
                  >价格（分） · {{ cash(edit.amountCents)
                  }}<input v-model.number="edit.amountCents" min="1" max="9999999" type="number" required
                /></label>
                <label v-if="['offering', 'lamp', 'incense', 'lantern', 'memory'].includes(edit.category)"
                  >有效天数<input v-model.number="edit.days" required min="1" max="36500" type="number"
                /></label>
                <fieldset>
                  <legend>适用场地 · 不选即全部</legend>
                  <label v-for="v in cfg.venues" :key="v.id"
                    ><input type="checkbox" v-model="edit.venues" :value="v.id" /> {{ v.title }}</label
                  >
                </fieldset>
              </template>
              <template v-if="group === 'rooms'">
                <label v-if="page === '分区与维护'"
                  >每房人数<input v-model.number="edit.capacity" type="number" min="1" max="20"
                /></label>
                <template v-else
                  ><label
                    >聆听内容<select v-model="edit.chant">
                      <option value="sutra">心经节选</option>
                      <option value="blessing">平安祈愿文</option>
                    </select></label
                  ><label
                    >整点时长（分钟）<input v-model.number="edit.minutes" type="number" min="1" max="60" /></label
                  ><label
                    >节庆时长（分钟）<input v-model.number="edit.festival" type="number" min="1" max="60" /></label
                ></template>
              </template>
              <template v-if="group === 'banners'"
                ><label>推荐内容<textarea v-model="edit.text" required maxlength="280" /></label>
                <label
                  >起始时间（本机）<input
                    type="datetime-local"
                    :value="hours(edit.start)"
                    @change="dateChanged('start', $event)"
                /></label>
                <label
                  >结束时间（本机）<input
                    type="datetime-local"
                    :value="hours(edit.end)"
                    @change="dateChanged('end', $event)" /></label
              ></template>
              <template v-if="group === 'translations'"
                ><label
                  v-for="(n, k) in {
                    city: '城市',
                    tradition: '宗派',
                    intro: '寺院介绍',
                    notice: '寺院公告',
                    note: '文化介绍',
                    focus: '主题',
                    text: '推荐内容',
                  }"
                  :key="k"
                  >{{ n }}<textarea v-model="edit[k]" maxlength="800" /></label
              ></template>
            </template>
          </div>
          <aside v-if="currentModel">
            <Viewer :model="currentModel" :pose="edit" />
            <div class="sf-pose">
              <label v-for="(v, key) in { x: '左右', y: '高度', z: '前后', yaw: '旋转', scale: '缩放' }" :key="key"
                >{{ v
                }}<input
                  v-model.number="edit[key]"
                  type="number"
                  step="any"
                  :min="key === 'yaw' ? -180 : key === 'scale' ? 0.3 : key === 'y' ? -0.5 : -1"
                  :max="key === 'yaw' ? 180 : key === 'scale' ? 1.6 : 1"
              /></label>
            </div>
          </aside>
          <p v-if="error" role="alert">{{ error }}</p>
          <div class="sf-tools">
            <button type="button" @click="close">取消</button
            ><button class="sf-primary" :disabled="busy">保存草稿</button>
          </div>
        </form>
        <Viewer v-else-if="currentModel" :model="currentModel" />
      </div>
    </el-dialog>
  </div>
  <p v-if="error && !modal" role="alert">{{ error }} <button @click="run(read)">重新读取</button></p>
  <p v-if="busy && !data" role="status">正在读取目录…</p>
</template>
