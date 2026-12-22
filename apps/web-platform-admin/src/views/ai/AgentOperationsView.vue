<script setup lang="ts">
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'

import client from '@/api/client'
import { groupModelOptions, modelLibraryApi, modelOptions } from '@/api/modelLibrary'
import { computed, inject, onMounted, onBeforeUnmount, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { agentDraftDirtyKey, agentSectionPath } from './centerNavigation'

import { VideoPlay, Refresh, Plus, Delete, Search } from '@element-plus/icons-vue'
import { agentOperationsApi as api, type AgentWorkspace, type AgentConfig, type DebugRun, type ProductionRun, type ToolTrace, type EvaluationRun, type EvaluationCase, type PlatformCapabilityInfo } from '@/api/agentOperations'

import { addCapability, changeCapability, capabilityKind } from './agentCapabilities'
import HarnessRunResult from './HarnessRunResult.vue'
import PlatformCapabilities from './PlatformCapabilities.vue'
import { feedbackLabels, monitorTabs, pendingSections, settingTabs, studioTabs, testingTabs, topicInputs } from './studio'
import type { AgentIssue, InputField } from '@/api/agentOperations'
import StudioTabs from './StudioTabs.vue'
import AgentCenterHome from './AgentCenterHome.vue'
import CompareAnswers from './CompareAnswers.vue'
import FeedbackPanel from './FeedbackPanel.vue'
import QuotaView from './QuotaView.vue'
import TopicSettings from './TopicSettings.vue'

const workspace = ref<AgentWorkspace>(), loading = ref(true), busy = ref(false), loadError = ref('')
const route = useRoute(), router = useRouter()
const tab = computed({ get: () => String(route.meta.agentSection ?? ''), set: value => { void router.push(agentSectionPath(value)) } })
const editing = computed(() => ['config', 'dialogue', 'skills', 'context', 'topics', 'safety'].includes(tab.value))
const form = ref<AgentConfig>(), baseline = ref(''), selectedSkill = ref('')
const models = ref<ReturnType<typeof modelOptions>>([])
const knowledgeBases=ref<{id:string;name:string;enabled:boolean}[]>([])
async function loadKnowledgeBases(){try{const v=await client.get<{list:typeof knowledgeBases.value}>("/ai/admin/knowledge-bases");knowledgeBases.value=v.list||[]}catch{knowledgeBases.value=[]}}
const rerankModels = ref<ReturnType<typeof modelOptions>>([])
const chatGroups = computed(() => groupModelOptions(models.value))
const rerankGroups = computed(() => groupModelOptions(rerankModels.value))
async function loadModelOptions() {
  try {
    const library = await modelLibraryApi.list()
    models.value = modelOptions(library, 'chat')
    rerankModels.value = modelOptions(library, 'rerank')
  } catch { rerankModels.value = [] }
}
const savedChatModel = computed(() => {
  const id = workspace.value?.draft.model
  return models.value.find(model => model.id === id)?.name || id || '平台聊天默认模型'
})
const dirty = computed(() => JSON.stringify(form.value) !== baseline.value || Object.keys(caseErrors).length > 0)
const workspaceDirty = inject(agentDraftDirtyKey)
watch(() => !!workspace.value && dirty.value, changed => {
  if (workspaceDirty) workspaceDirty.value = changed
}, { immediate: true })
const draftNeedsSave = computed(() => dirty.value || !workspace.value?.draftSaved)
const selectedPolicy = computed(() => form.value?.skills.find(s => s.code === selectedSkill.value))
const selectedInfo = computed(() => workspace.value?.catalog.find(s => s.code === selectedSkill.value))
const enabledSkills = computed(() => form.value?.skills.filter(s => s.enabled) || [])
const missingSkills = computed(() => workspace.value?.catalog.filter(s => !form.value?.skills.some(p => p.code === s.code)) || [])
const capabilityPicker = ref(false), capabilitySearch = ref(''), capabilityFilter = ref('all')
const capabilityView = ref('skills'), selectedPlatform = ref('')

const kindLabel = (info?: AgentWorkspace['catalog'][number]) => ({ mcp: 'MCP 工具', builtin: '内置工具', skill: '业务技能' }[capabilityKind(info)])
const availableCapabilities = computed(() => missingSkills.value.filter(s =>
  (capabilityFilter.value === 'all' || capabilityKind(s) === capabilityFilter.value) &&
  `${s.name} ${s.code} ${s.description} ${s.toolServer || ''}`.toLowerCase().includes(capabilitySearch.value.trim().toLowerCase())))
function addSkill(info: AgentWorkspace['catalog'][number]) {
  if (!form.value || busy.value || !addCapability(form.value, info)) return
  selectedSkill.value = info.code
  ElMessage.success((uiText("") + String(info.name) + uiText("已加入配置")))
}
async function changeSkill(code: string, action: 'remove' | 'disable' | 'enable') {
  if (!form.value || busy.value || (code === 'general' && action !== 'enable')) return
  const info = workspace.value?.catalog.find(s => s.code === code)
  if (action === 'enable' && info?.sourceStatus === 'disabled') { ElMessage.warning(uiText('源技能已停用，当前无法启用')); return }
  const related = form.value.evaluation.filter(c => c.skillCode === code)
  if (action === 'remove' || (action === 'disable' && related.length)) {
    const verb = action === 'remove' ? '移除' : '停用'
    try { await ElMessageBox.confirm((uiText("") + String(verb) + uiText("“") + String(skillName(code)) + uiText("”") + String((related.length ? (uiText("会同时移除配置中关联的 ") + String(related.length) + uiText(" 条评测用例")) : uiText('只修改当前配置'))) + uiText("。") + String((action === 'remove' ? uiText('之后可从能力库重新添加；源技能和历史记录保留。') : uiText('技能配置保留，之后可以重新启用。'))) + uiText("保存后立即生效。")), (uiText("") + String(verb) + uiText("能力")), { confirmButtonText: uiText(verb), cancelButtonText: uiText('取消'), type: 'warning' }) } catch { return }
  }
  if (!form.value || !changeCapability(form.value, code, action)) return
  for (const c of related) if (action !== 'enable') { delete caseInputs[c.id]; delete caseErrors[c.id] }
  if (!form.value.skills.some(s => s.code === selectedSkill.value)) selectedSkill.value = form.value.skills[0]?.code || ''
  if (!form.value.skills.some(s => s.code === debug.skillCode && s.enabled)) debug.skillCode = form.value.skills.find(s => s.enabled)?.code || ''
}
const skillName = (code: string) => workspace.value?.catalog.find(s => s.code === code)?.name || code
const statuses: Record<string, string> = { passed: '已通过', running: '执行中', completed: '已完成', failed: '失败', awaiting_input: '待补充资料', expired: '已过期', cancelled: '已结束' }
const statusText = (s: string) => statuses[s] || s
const engines: Record<string, string> = { report: '专题试读', harness: '用户端 Harness', eino: 'Eino 多步验证', classic: '原问事流程' }
const timeText = (s: string) => s ? new Date(s.includes('T') ? s : s.replace(' ', 'T')).toLocaleString() : '—'

async function load(preserve = false) {
  if (!preserve) loading.value = true
  loadError.value = ''
  try {
    const value = await api.workspace()
    if (!workspace.value) debug.kind = value.runtimeMode === "harness" ? "harness" : "classic"
    if (preserve && dirty.value) {
      if (workspace.value?.revision !== value.revision) { loadError.value = '后台配置已变化，请复制保留未保存内容，再重新加载，避免覆盖其他修改'; return }
      workspace.value = value; return
    }
    Object.keys(caseInputs).forEach(k => delete caseInputs[k]); Object.keys(caseErrors).forEach(k => delete caseErrors[k]); workspace.value = value; form.value = structuredClone(value.draft); form.value.evaluation ||= []; form.value.retrieval ||= {candidateCount:12,resultCount:5,rerankModel:'',rerankRequired:false,graphEnabled:false}; form.value.retrieval.candidateCount ||= 12; form.value.retrieval.resultCount ||= 5; baseline.value = JSON.stringify(form.value)
    if (!value.draft.skills.some(s => s.code === selectedSkill.value)) selectedSkill.value = value.draft.skills[0]?.code || ''
    if (!debug.skillCode || !value.draft.skills.some(s => s.code === debug.skillCode && s.enabled)) debug.skillCode = platformDebugSkill.value || ''
  } catch { loadError.value = '智能体管理加载失败，请重试；首次接入需要完成数据库迁移。' }
  finally { loading.value = false }
}
async function reload() {
  if (dirty.value) { try { await ElMessageBox.confirm(uiText('重新加载将丢弃尚未保存的修改。'), uiText('重新加载'), { confirmButtonText: uiText('重新加载'), cancelButtonText: uiText('继续编辑') }) } catch { return } }
  await load()
}
async function save() {
  if (!workspace.value || !form.value || busy.value) return
  if (Object.keys(caseErrors).length) { ElMessage.warning(uiText("请先修正评测资料格式")); return }
  busy.value = true
  try {
    const config = copyConfig()
    await api.save(workspace.value.revision, config)
    await load()
    if (loadError.value) { ElMessage.warning(uiText('保存已成功，请重新加载核对生效配置'));return }
    ElMessage.success(uiText('已保存，新的问答和报告立即使用这份配置'))
  }
  catch { /* keep editable draft on conflict or validation failure */ } finally { busy.value = false }
}
async function restore(version: number) {
  if (!workspace.value || busy.value || dirty.value) return
  const target = version ? 'v' + version : uiText('原始问事配置')
  const confirmed = await ElMessageBox.confirm(uiText('恢复后，新请求将使用所选配置。'), uiText('恢复配置') + ' · ' + target, {
    confirmButtonText:uiText('恢复'),cancelButtonText:uiText('取消'),type:'warning'
  }).then(()=>true,()=>false)
  if (!confirmed) return
  busy.value=true
  await api.rollback(workspace.value.revision,version,'恢复配置 · '+target).then(async()=>{
    await load()
    ElMessage.success(uiText('配置已恢复并生效'))
  },()=>undefined).finally(()=>{busy.value=false})
}

const evaluations = ref<EvaluationRun[]>([]), evaluation = ref<EvaluationRun>(), evalBusy = ref(false), evalError = ref('')
const caseInputs = reactive<Record<string, string>>({}), caseErrors = reactive<Record<string, string>>({})
const openCases = ref<string[]>([])
const uncoveredSkills = computed(() => {
  const covered = new Set(form.value?.evaluation.filter(item => !item.expectInvalid).map(item => item.skillCode))
  return enabledSkills.value.filter(skill => !covered.has(skill.code))
})
let evalTimer: ReturnType<typeof setTimeout> | undefined
function addCase(trial?: { skillCode: string; question: string; inputs: Record<string, unknown> }) {
  if (!form.value || form.value.evaluation.length >= 100) return
  const id = crypto.randomUUID()
  form.value.evaluation.push({
    id, name: '新的评测用例', skillCode: trial?.skillCode ?? enabledSkills.value[0]?.code ?? '',
    question: trial?.question ?? '请根据合成资料提供审慎的文化与生活参考。', inputs: trial?.inputs ?? {},
    minChars: 20, contains: [], excludes: [], expectInvalid: false,
  })
  openCases.value = [id]
  return id
}
function editCaseInputs(c: EvaluationCase, text: string) {
  caseInputs[c.id] = text
  try { const v = JSON.parse(text); if (!v || Array.isArray(v) || typeof v !== 'object') throw new Error(); c.inputs = v; delete caseErrors[c.id] }
  catch { caseErrors[c.id] = '请填写 JSON 对象，例如 {"birthDate":"1990-01-02"}' }
}
function removeCase(id: string) { if (form.value) form.value.evaluation = form.value.evaluation.filter(c => c.id !== id); delete caseErrors[id]; delete caseInputs[id] }
async function loadEvaluations() { try { evaluations.value = (await api.evaluations()).list; const active = evaluations.value.find(e => e.status === 'running'); if (active) { evaluation.value = active; void pollEvaluation(active.id) } } catch { evalError.value = '评测记录加载失败，请刷新重试' } }
async function pollEvaluation(id: string) {
  if (evalTimer) clearTimeout(evalTimer)
  try { const v = await api.evaluation(id); if (disposed || evaluation.value?.id !== id) return; evaluation.value = v; evalError.value = ''; if (v.status === 'running') evalTimer = setTimeout(() => { void pollEvaluation(id) }, 1500); else { await load(true); evaluations.value = (await api.evaluations()).list } }
  catch { if (!disposed) evalError.value = '评测状态获取失败；可重新获取，避免重复启动' }
}
async function startEvaluation() {
  if (!form.value?.evaluation.length || Object.keys(caseErrors).length || !workspace.value || evalBusy.value || evaluation.value?.status === 'running') return
  evalBusy.value = true
  try { evaluation.value = await api.startEvaluation(workspace.value.revision, draftNeedsSave.value || uncoveredSkills.value.length ? copyConfig() : undefined); void pollEvaluation(evaluation.value.id) } catch { /* server explains missing coverage */ } finally { evalBusy.value = false }
}
watch(tab, (value, previous) => {
  if (value === 'errors' || previous === 'errors') { page.value = 1; recordKind.value = 'production' }
  if (value === 'versions' || (value && !previous)) void load(true)
  if (value === 'evaluation') void loadEvaluations()
  if (['config', 'context', 'versions'].includes(value)) void loadModelOptions()
  if (value === 'context' || value === 'topics') void loadKnowledgeBases()
})

const debug = reactive({ kind: 'classic', skillCode: '', question: '请根据这份测试资料，说明可以提供哪些有依据的参考。' })
const inputValues = reactive<Record<string, string>>({}), run = ref<DebugRun>(), debugBusy = ref(false), pollError = ref('')
const debugJSON = ref<string>()
const lastTrial = ref<{ supplements:InputField[]; origin:string; revision:number; config:string; kind:string; image?:string; id: string; skillCode: string; question: string; inputs: Record<string, unknown> }>()
const debugJSONInputs = computed<Record<string, unknown> | undefined>(() => {
  if (debugJSON.value === undefined) return
  try {
    const value = JSON.parse(debugJSON.value)
    if (value && typeof value === 'object' && !Array.isArray(value)) return value
  } catch { /* incomplete JSON while editing */ }
})
const debugInfo = computed(() => workspace.value?.catalog.find(s => s.code === debug.skillCode))
const sameQuestion = computed(() => {
  const trial = lastTrial.value
  return debug.kind === 'harness' && trial && trial.id === run.value?.id &&
    trial.skillCode === debug.skillCode && trial.question === debug.question.trim()
})
const clarificationFields = computed(() => sameQuestion.value ? run.value?.clarificationFields ?? [] : [])
// A completed follow-up no longer returns the clarification schema. Keep the submitted fields
// visible for re-tests, validation and comparison with the last trial.
const supplementFields = computed(() => {
  const earlier = sameQuestion.value ? lastTrial.value?.supplements ?? [] : []
  return [...new Map([...earlier, ...clarificationFields.value].map(field => [field.key, field])).values()]
})
const debugAllFields = computed(() => {
  const fields = report.value && form.value && workspace.value ? topicInputs(workspace.value, form.value, debug.skillCode) : debugInfo.value?.inputSchema.fields ?? []
  return [...new Map([...fields, ...supplementFields.value].map(field => [field.key, field])).values()]
})
const debugFields = computed(() => debugAllFields.value.filter(field => !field.visibleWhen || inputValues[field.visibleWhen.key] === field.visibleWhen.value))
const canUseInputForm = computed(() => {
  const data = debugJSONInputs.value
  return !!data && Object.entries(data).every(([key, value]) => {
    const field = debugAllFields.value.find(item => item.key === key)
    return field && typeof value === 'string' && value && value === value.trim()
      && (!field.visibleWhen || data[field.visibleWhen.key] === field.visibleWhen.value)
  })
})
const einoAvailable = computed(() => debugInfo.value?.einoSupported && form.value?.skills.find(s => s.code === debug.skillCode)?.useTool)
const inProgress = computed(() => run.value?.status === 'running')
const pending = computed(() => run.value?.status === 'awaiting_input')
const platformDebugSkill = computed(() => enabledSkills.value.find(skill => skill.code === 'general')?.code ?? enabledSkills.value[0]?.code)
const canTryPlatform = computed(() => !!platformDebugSkill.value && !comparing.value && !busy.value && !inProgress.value && !pending.value && !debugBusy.value)
const trialReady = computed(() => run.value?.status === 'completed' && !run.value.clarification
  && run.value.revision === workspace.value?.revision && !stale.value && run.value.kind !== 'report')
let timer: ReturnType<typeof setTimeout> | undefined, pollGeneration = 0, disposed = false
watch(() => debug.skillCode, () => {
  photo.value = ''
  Object.keys(inputValues).forEach(key => delete inputValues[key])
  debugJSON.value = undefined
  if (debug.kind === 'eino' && !einoAvailable.value) debug.kind = 'classic'
  if (report.value && !topic.value) debug.kind = workspace.value?.runtimeMode === 'harness' ? 'harness' : 'classic'
}, { flush: 'sync' })
function sample() {
  const values: Record<string, string> = { birthDate: '1990-01-02', birthTime: '12:30', gender: 'male', name: '测试用户', question: '合成资料验证' }
  Object.assign(values, { calendarType: 'solar', astroBirthDate: '1990-01-02', astroBirthTime: '08:30', latitude: '31.23', longitude: '121.47', transitDateTime: '2026-09-29T12:30', eventTime: '2026-09-29T12:30', targetDate: '2026-09-29', yearPillar: '己巳', monthPillar: '丙子', dayPillar: '丁卯', hourPillar: '甲辰', lunarMonth: '8', lunarDay: '19', hourIndex: '7', yongShenTarget: '父母', pairNumbers: '12 34', tripleNumbers: '12 34 56', numbers: '12 34 56', divinationText: '山水', count: '3', countCategory: 'item', measureKind: '丈尺', majorValue: '1', minorValue: '2', upperCue: '天', lowerCue: '地', hexagramName: '乾为天', movingLine: '3', toPalace: '夫妻' })
  Object.assign(values, {queryType:'mutagedPlaces',palace:'命宫',spread:'three',method:'number',meihuaMethod:'time',timeBasis:'beijing',taiyiMode:'day',scene:'home',daylight:'dim',dream:'梦见赶车',feeling:'着急',event:'嫁娶'})
  if (debug.skillCode === 'naming') Object.assign(values, {mode:'review',surname:'李',name:'李明，李铭'})
  for (const field of debugAllFields.value) if (field.defaultValue) inputValues[field.key] = field.defaultValue
  for (const field of debugFields.value) if (values[field.key] && (!field.options?.length || field.options.some(o=>o.value===values[field.key]))) inputValues[field.key] = values[field.key]
  for (const field of debugFields.value) if (field.key.startsWith('topic_') && field.required && !inputValues[field.key]) inputValues[field.key] = '合成测试资料'
}
function inputs() {
  if (debugJSON.value !== undefined) return debugJSONInputs.value
  const result: Record<string, unknown> = {}
  for (const field of debugFields.value) { const value = inputValues[field.key]?.trim(); if (value) result[field.key] = value }
  return result
}
function useInputForm() {
  if (!canUseInputForm.value || !debugJSONInputs.value) return
  Object.keys(inputValues).forEach(key => delete inputValues[key])
  Object.assign(inputValues, debugJSONInputs.value)
  debugJSON.value = undefined
}
function openDebugTrial(skillCode: string, kind: 'harness' | 'classic', question: string, caseData?: Record<string, unknown>) {
  stopPoll()
  debug.skillCode = skillCode
  debug.kind = kind
  debug.question = question
  Object.keys(inputValues).forEach(key => delete inputValues[key])
  debugJSON.value = caseData === undefined ? undefined : JSON.stringify(caseData, null, 2)
  run.value = undefined
  pollError.value = ''
  tab.value = 'debug'
}
function openDebugCase(item?: EvaluationCase) {
  if (!item || inProgress.value || pending.value || debugBusy.value || caseErrors[item.id]) return
  openDebugTrial(item.skillCode, workspace.value?.runtimeMode === 'harness' ? 'harness' : 'classic', item.question, item.inputs)
}
function openPlatformExample(info: PlatformCapabilityInfo) {
  const skillCode = platformDebugSkill.value
  if (!canTryPlatform.value || !skillCode || !form.value?.platformCapabilities?.some(policy => policy.code === info.code && policy.enabled)) return
  debug.skillCode = skillCode
  debug.kind = 'harness'
  debug.question = info.example
  debugJSON.value = undefined
  Object.keys(inputValues).forEach(key => delete inputValues[key])
  mobilePreview.value = true
}
async function addTrialCase() {
  const trial = lastTrial.value
  if (!trialReady.value || !trial || trial.id !== run.value?.id) return
  const confirmed = await ElMessageBox.confirm(uiText('只将合成资料加入评测。用例随助手配置一起保存。'), uiText('加入评测集'), {
    confirmButtonText: uiText('加入评测集'), cancelButtonText: uiText('取消'),
  }).catch(() => undefined)
  if (confirmed && addCase(trial)) tab.value = 'evaluation'
}
function stopPoll() { if (timer) clearTimeout(timer); timer = undefined; pollGeneration++ }
async function poll(id: string, generation: number) {
  try {
    const result = await api.debug(id)
    if (disposed || generation !== pollGeneration) return
    run.value = result; pollError.value = ''
    if (result.status === 'running') timer = setTimeout(() => { void poll(id, generation) }, 550)
    else { await load(true) }
  } catch { if (!disposed && generation === pollGeneration) pollError.value = '状态获取失败，执行可能仍在继续。请重新获取，避免重复启动。' }
}
function refreshRun() { if (!run.value) return; stopPoll(); void poll(run.value.id, pollGeneration) }
async function startDebug() {
  const data = inputs()
  const question = debug.question.trim()
  if (!workspace.value || !form.value || busy.value || trialLocked.value || !enabledSkills.value.some(item=>item.code === debug.skillCode) || (!question && !report.value) || !data) return
  if (Object.keys(caseErrors).length) { ElMessage.warning(uiText("请先修正评测资料格式"));return }
  debugBusy.value = true
  pollError.value = ''
  stopPoll()
  try {
    const image = report.value && debug.skillCode === 'face_palm' ? photo.value : undefined
    const request = { revision: workspace.value.revision, ...debug, question, inputs: data, image }
    const snapshot = { ...request, supplements: supplementFields.value, config: JSON.stringify(form.value), origin: tab.value }
    run.value = await api.start({...request, preview: draftNeedsSave.value ? copyConfig() : undefined})
    online.value = undefined
    lastTrial.value = { ...snapshot, id: run.value.id }
    void poll(run.value.id, pollGeneration)
  }
  catch { /* editable inputs retained */ } finally { debugBusy.value = false }
}
async function resumeDebug() {
  const data = inputs()
  if (!run.value || !pending.value || debugBusy.value || !data) return
  debugBusy.value = true
  try {
    await api.resume(run.value.id, run.value.interruptId, data)
    if (lastTrial.value?.id === run.value.id) lastTrial.value.inputs = { ...lastTrial.value.inputs, ...data }
    run.value.status = 'running'
    refreshRun()
  } catch { /* retain correction */ } finally { debugBusy.value = false }
}
async function cancelDebug() {
  if (!run.value) return
  debugBusy.value = true
  try { await api.cancel(run.value.id); refreshRun() } catch { /* retain current run */ } finally { debugBusy.value = false }
}

const recordKind = ref('production'), records = ref<ProductionRun[]>([]), debugRecords = ref<DebugRun[]>([]), recordsLoading = ref(false), recordsError = ref(''), page = ref(1), hasMore = ref(false), status = ref('')
let recordGeneration = 0
async function loadRecords() {
  const generation = ++recordGeneration; recordsLoading.value = true; recordsError.value = ''
  try {
    if (recordKind.value === 'production') { const value = await api.runs(page.value, tab.value === 'errors' ? 'failed' : status.value); if (generation === recordGeneration) { records.value = value.list; hasMore.value = value.hasMore } }
    else { const value = await api.debugList(); if (generation === recordGeneration) debugRecords.value = value.list }
  } catch { if (generation === recordGeneration) recordsError.value = '运行记录加载失败，请重试' }
  finally { if (generation === recordGeneration) recordsLoading.value = false }
}
watch([tab, recordKind, page, status], () => { if (tab.value === 'runs' || tab.value === 'errors') void loadRecords() })
function changeStatus() { page.value = 1 }
const versionDialog = ref(false), versionConfig = ref<AgentConfig>(), versionNumber = ref(0)
async function showVersion(id: number) {
  busy.value = true
  try { const value = await api.version(id); versionConfig.value = value.config; versionNumber.value = id; versionDialog.value = true } catch { /* no stale version shown */ } finally { busy.value = false }
}
const drawer = ref(false), tools = ref<ToolTrace[]>([]), toolsLoading = ref(false), toolsError = ref(''), detailRun = ref<Pick<ProductionRun, 'id'|'runNo'> & Partial<ProductionRun>>()
async function showTools(row: Pick<ProductionRun, 'id'|'runNo'> & Partial<ProductionRun>) {
  detailRun.value = row; tools.value = []; toolsError.value = ''; drawer.value = true; toolsLoading.value = true
  try { const value = await api.tools(row.id); if (detailRun.value?.id === row.id) tools.value = value.list }
  catch { toolsError.value = '工具轨迹加载失败' } finally { toolsLoading.value = false }
}
function showDebug(row: DebugRun) {
  stopPoll()
  run.value = row
  if (lastTrial.value?.id !== row.id) {
    debug.skillCode = row.skillCode
    debug.kind = row.kind
    debug.question = ''
    debugJSON.value = undefined
    Object.keys(inputValues).forEach(key => delete inputValues[key])
  }
  tab.value = 'debug'
  refreshRun()
}
const topicCode = ref('')
const mobilePreview = ref(false)
const photo = ref('')
const group = computed(() => {
  if (['config', 'dialogue', 'context'].includes(tab.value)) return { title: '智能体工作台', items: studioTabs }
  if (['debug', 'evaluation', 'feedback', 'comparison'].includes(tab.value)) return { title: '测试与评测', items: testingTabs }
  if (['runs','consumption','errors'].includes(tab.value)) return { title: '运行监控', items: monitorTabs }
  if (['safety','versions'].includes(tab.value)) return { title: '系统设置', items: settingTabs }
  return { title: String(route.meta.title), items: [] }
})
const changes = computed(() => form.value && baseline.value && dirty.value ? pendingSections(form.value, JSON.parse(baseline.value)) : [])
const strategies = ['先说结论，再解释依据。','缺少关键资料时，每次只追问一个问题。','先解释专业术语，再给一个生活中的例子。','涉及古籍时，列出可核对的书名与出处。']
function addStrategy(text: string) {
  if (!form.value || form.value.conversationPolicy?.includes(text)) return
  const next = [form.value.conversationPolicy, text].filter(Boolean).join('\n')
  if (next.length <= 2000) form.value.conversationPolicy = next
}
function copyConfig(): AgentConfig {
  const config = JSON.parse(JSON.stringify(form.value))
  if (!workspace.value?.platformCatalog) delete config.platformCapabilities
  return config
}
const report = computed(() => debug.kind === 'report')
watch(report, active => { if (!active) photo.value = '' })
const topic = computed(() => workspace.value?.topicCatalog?.find(item => item.code === debug.skillCode))
const chapters = computed(() => form.value?.topics?.find(item => item.code === debug.skillCode)?.chapters ?? topic.value?.chapters ?? [])
const comparing = ref(false)
const trialLocked = computed(() => inProgress.value || pending.value || debugBusy.value || comparing.value)
watch([tab, topicCode, selectedSkill, capabilityView, trialLocked, () => workspace.value?.revision], ([section], previous) => {
  if (!workspace.value || trialLocked.value || !editing.value) return
  if (section !== previous[0]) mobilePreview.value = false
  if (section === 'topics') {
    if (!topicCode.value) topicCode.value = workspace.value.topicCatalog?.[0]?.code ?? ''
    debug.skillCode = topicCode.value
    debug.kind = 'report'
    return
  }
  if (report.value) {
    debug.kind = workspace.value.runtimeMode === 'harness' ? 'harness' : 'classic'
    debug.skillCode = platformDebugSkill.value || ''
  }
  if (section === 'skills') {
    debug.skillCode = capabilityView.value === 'platform' ? platformDebugSkill.value || '' : selectedSkill.value
  }
})
function selectPhoto(event: Event) {
  const field = event.target as HTMLInputElement
  photo.value = ''
  const file = field.files?.[0]
  if (!file) return
  if (!['image/png','image/jpeg'].includes(file.type) || file.size > 520 * 1024) {
    field.value = ''
    ElMessage.warning(uiText('请使用小于 520 KB 的 JPG 或 PNG 测试图片'))
    return
  }
  const reader = new FileReader()
  reader.onload = () => { if (field.files?.[0] === file && field.isConnected) photo.value = String(reader.result) }
  reader.readAsDataURL(file)
}
const currentTrial = computed(() => run.value && lastTrial.value?.id === run.value.id ? lastTrial.value : undefined)
const stale = computed(() => {
  const trial = currentTrial.value
  if (!trial) return false
  return trial.config !== JSON.stringify(form.value) || trial.revision !== workspace.value?.revision ||
    trial.kind !== debug.kind || trial.skillCode !== debug.skillCode || trial.question !== debug.question.trim() ||
    (trial.image ?? '') !== photo.value || JSON.stringify(trial.inputs) !== JSON.stringify(inputs())
})
const canCompare = computed(() => !!currentTrial.value && run.value?.source === 'preview' && !stale.value && !!workspace.value?.activeVersion && !trialLocked.value && !busy.value && run.value.status === 'completed')
const online = ref<DebugRun>()
let onlineTimer: ReturnType<typeof setTimeout> | undefined
async function checkOnline(id: string) {
  try {
    const result = await api.debug(id)
    if (disposed || online.value?.id !== id) return
    online.value = result
    if (result.status === 'running') {
      onlineTimer = setTimeout(() => void checkOnline(id), 650)
      return
    }
    if (result.status === 'awaiting_input') {
      await api.cancel(id)
      online.value = {...result, status:'cancelled', error:uiText('线上配置还需要补充资料，请完善资料后重新对照。')}
    }
    comparing.value = false
  } catch {
    if (online.value?.id === id) online.value = undefined
    comparing.value = false
    ElMessage.warning(uiText('未能读取对照结果，请到运行监控查看进度。'))
  }
}
async function compare() {
  const trial = currentTrial.value
  if (!canCompare.value || !trial) return
  comparing.value = true
  try {
    const {revision, skillCode, kind, inputs, question, image} = trial
    online.value = await api.start({revision, skillCode, kind, question, inputs, image, useLive: true})
    tab.value = 'comparison'
    void checkOnline(online.value.id)
  } catch { comparing.value = false }
}
function returnToTrial() {
  const trial = currentTrial.value
  tab.value = trial?.origin || 'config'
}
const issue = reactive({visible:false, category:'incorrect', note:'', sending:false})
async function submitIssue() {
  if (!run.value || issue.sending) return
  issue.sending = true
  try {
    await api.fileIssue(run.value.id, issue.category, issue.note.trim())
    issue.visible = false
    issue.note = ''
    ElMessage.success(uiText('已加入问题反馈'))
  } finally { issue.sending = false }
}
async function reviewIssue(item: AgentIssue) {
  if (item.debugId) {
    if (!trialLocked.value) showDebug(await api.debug(item.debugId))
  } else if (item.runId) {
    await showTools({id:item.runId, runNo:'#'+item.runId})
  }
}
function retest(item: {skillCode:string}) {
  if (trialLocked.value) {ElMessage.warning(uiText('请先完成或结束当前试答'));return}
  const code = enabledSkills.value.find(s => s.code === item.skillCode)?.code
  if (!code) {ElMessage.warning(uiText('请先启用对应技能'));return}
  openDebugTrial(code, workspace.value?.runtimeMode === 'harness' ? 'harness' : 'classic', '')
}
const failureCounts = computed(() => {
  const counts = new Map<string, number>()
  for (const row of records.value) {
    const key = row.stage || '未记录阶段'
    counts.set(key, (counts.get(key) || 0) + 1)
  }
  return Array.from(counts)
})

function beforeUnload(e: BeforeUnloadEvent) { if (dirty.value && workspace.value) { e.preventDefault(); e.returnValue = '' } }
onMounted(() => {
  window.addEventListener('beforeunload', beforeUnload)
  void load()
  if (tab.value === 'evaluation') void loadEvaluations()
  if (tab.value === 'runs' || tab.value === 'errors') void loadRecords()
  if (['config', 'context', 'versions'].includes(tab.value)) void loadModelOptions()
  if (tab.value === 'context' || tab.value === 'topics') void loadKnowledgeBases()
})
onBeforeUnmount(() => { disposed = true; if (onlineTimer) clearTimeout(onlineTimer); if (evalTimer) clearTimeout(evalTimer); stopPoll(); recordGeneration++; window.removeEventListener('beforeunload', beforeUnload) })
</script>

<template>
  <div class="dfx-page agent-ops" :class="{ 'is-config': tab === 'config' }" v-loading="loading">
    <header class="ops-page-head">
      <h1>{{ $t(group.title) }}</h1>
      <section v-if="workspace && form" class="ops-context" :aria-label='$t("智能体状态")'>
        <dl>
          <div v-if="workspace.runtimeMode && ['debug', 'versions', 'runs'].includes(tab)">
            <dt>{{ $t("执行引擎") }}</dt>
            <dd>{{ $t(workspace.runtimeMode === 'harness' ? 'Eino Harness' : '原问事流程') }}</dd>
          </div>
          <div>
            <dt>{{ $t("助手配置") }}</dt>
            <dd :class="{ 'is-dirty': draftNeedsSave, ready: !draftNeedsSave && workspace.liveEnabled }" aria-live="polite">
              {{ $t(!workspace.liveEnabled ? '未启用' : draftNeedsSave ? '未保存' : '已生效') }}
              <span v-if="workspace.activeVersion"> · v{{ workspace.activeVersion }}</span>
            </dd>
          </div>
        </dl>
        <div class="ops-heading-actions">
          <el-button text :icon="Refresh" :disabled="busy" :title='$t("重新加载")' :aria-label='$t("重新加载")' @click="reload" />
          <template v-if="draftNeedsSave && tab">
            <el-button v-if="dirty" text :disabled="busy" @click="reload">{{ $t("撤销修改") }}</el-button>
            <el-button type="primary" :loading="busy" :aria-label="$t('保存')" :disabled="busy || !workspace.liveEnabled || !!loadError || trialLocked" :title='$t("保存所有助手配置并立即生效")' @click="save">{{ $t("保存") }}</el-button>
          </template>
          <el-button v-else-if="editing" type="primary" disabled>{{ $t('保存') }}</el-button>
        </div>
      </section>
    </header>
    <el-alert v-if="workspace && !workspace.liveEnabled" type="warning" :closable="false" :title="$t('服务尚未启用助手配置，请联系管理员')" />
    <el-alert v-if="loadError" :title="$t(loadError)" type="error" :closable="false" show-icon><el-button text @click="reload">{{ $t("重试") }}</el-button></el-alert>
    <template v-if="workspace && form">

      <p v-if="changes.length" class="change-note" role="status">{{ $t('本次将一起保存') }} · {{changes.map(section=>$t(section)).join('、')}}</p>
      <StudioTabs :label="group.title" :items="group.items"/>
      <div v-if="editing" class="mobile-switch">
        <el-radio-group v-model="mobilePreview" :aria-label="$t('切换配置与试答')">
          <el-radio-button :value="false">{{ $t('编辑配置') }}</el-radio-button>
          <el-radio-button :value="true">{{ $t('实时试答') }}</el-radio-button>
        </el-radio-group>
      </div>
      <div v-if="editing || tab === 'debug'" class="ops-workspace" :class="{ 'has-preview': editing, 'show-trial':mobilePreview }">
        <div v-if="editing" class="ops-editor">
          <TopicSettings v-if="tab === 'topics'" v-model:selected="topicCode" :config="form" :topics="workspace.topicCatalog ?? []"
            :catalog="workspace.catalog" :knowledge-bases="knowledgeBases" :busy="busy" />
          <section v-if="tab === 'dialogue'" class="ops-card">
            <h2>{{ $t('回答与追问方式') }}</h2>
            <p class="ops-hint">{{ $t('点击示例添加规则，也可以直接编辑下面的内容。') }}</p>
            <div class="strategies">
              <button type="button" v-for="text in strategies" :key="text" :disabled="busy || form.conversationPolicy?.includes(text)" @click="addStrategy(text)">{{ $t(text) }}</button>
            </div>
            <el-input type="textarea" :aria-label="$t('对话策略')" v-model="form.conversationPolicy" :disabled="busy" show-word-limit maxlength="2000" :rows="9" :placeholder="$t('写下回答顺序、语气，以及何时需要补充资料。')"/>
          </section>
          <section v-if="tab === 'safety'" class="ops-card">
            <h2>{{ $t('额外限制词') }}</h2>
            <p class="ops-hint">{{ $t('输入或回答包含下列词语时会被拦截。平台原有的安全规则始终生效。') }}</p>
            <el-select multiple filterable allow-create default-first-option :reserve-keyword="false" :multiple-limit="100"
              v-model="form.blockedTerms" :disabled="busy" :aria-label="$t('额外限制词')" :placeholder="$t('输入词语后按回车添加')">
              <el-option v-for="word in form.blockedTerms" :key="word" :value="word" :label="word"/>
            </el-select>
            <p><RouterLink class="ops-field-link" to="/ai/connections/quota">{{ $t('设置无关问题过滤、次数和积分') }}</RouterLink></p>
          </section>
          <section v-if="tab === 'config'" class="ops-card ops-config">
            <AgentCenterHome :config="form" :workspace="workspace" />
            <el-form label-position="top" :disabled="busy" @submit.prevent>
              <div class="ops-grid">
                <el-form-item :label='$t("名称")'>
                  <el-input v-model="form.name" maxlength="40" :aria-label='$t("智能体名称")' />
                </el-form-item>
                <el-form-item class="ops-model-field">
                  <template #label>
                    <span>{{ $t("问事聊天模型") }}</span>
                    <RouterLink class="ops-field-link" to="/ai/connections/models">{{ $t("管理模型") }}</RouterLink>
                  </template>
                  <el-select v-model="form.model" filterable clearable :aria-label='$t("问事聊天模型")' :placeholder='$t("保存时采用平台聊天默认模型")'>
                    <el-option v-if="form.model && !models.some(m => m.id === form?.model)" :value="form.model" :label="$t(form.model)" />
                    <el-option-group v-for="group in chatGroups" :key="group.provider" :label="$t(group.provider)">
                      <el-option v-for="model in group.models" :key="model.id" :value="model.id" :label="$t(model.name)" />
                    </el-option-group>
                  </el-select>
                </el-form-item>
              </div>
              <el-form-item class="ops-prompt" :label='$t("职责与回答要求")'>
                <el-input v-model="form.instruction" type="textarea" :autosize="{ minRows: 7, maxRows: 14 }" maxlength="2500" show-word-limit :aria-label='$t("职责与回答要求")' />
              </el-form-item>
              <details class="ops-advanced">
                <summary>{{ $t("生成参数") }}</summary>
                <el-form-item :label='$t("回答输出上限")'>
                  <el-input-number v-model="form.maxOutputTokens" :min="64" :max="32768" :step="1024" :aria-label='$t("回答输出上限")' />
                  <span class="ops-hint">{{ $t("Token，同时受全局模型设置限制。") }}</span>
                </el-form-item>
              </details>
            </el-form>
          </section>

          <section v-if="tab === 'context'" class="ops-card">
            <el-form label-position="top" :disabled="busy" @submit.prevent>
              <el-form-item :label='$t("知识检索")'>
                <el-switch v-model="form.knowledgeEnabled" :active-text='$t("检索已审核知识")' />
              </el-form-item>
              <el-form-item :label='$t("绑定知识库")'>
                <el-select v-model="form.knowledgeBaseIds" multiple filterable :aria-label='$t("绑定知识库")'
                  :placeholder='$t("搜索知识库")' aria-describedby="knowledge-scope" @visible-change="(open: boolean) => open && loadKnowledgeBases()">
                  <el-option v-for="base in knowledgeBases" :key="base.id" :label="$t(base.name + (base.enabled ? '' : $t('（停用）')))" :value="base.id" :disabled="!base.enabled" />
                </el-select>
                <span id="knowledge-scope" class="ops-hint">{{ $t("选择已审核知识库（不选则不检索）") }}</span>
                <RouterLink class="ops-field-link" to="/ai/knowledge">{{ $t("管理知识库") }}</RouterLink>
              </el-form-item>
              <el-form-item :label='$t("用户记忆")'>
                <el-switch v-model="form.memoryEnabled" :active-text='$t("读取用户明确保存的记忆")' />
              </el-form-item>
              <el-form-item :label='$t("联网搜索")'>
                <el-switch v-model="form.webSearchEnabled" :active-text='$t("允许用户在提问时开启联网")' />
                <RouterLink class="ops-field-link" to="/ai/connections/search">{{ $t("配置搜索服务") }}</RouterLink>
                <span v-if="form.webSearchEnabled" class="ops-hint">{{ $t("搜索服务配置完成后，用户才能调用联网工具。") }}</span>
              </el-form-item>
              <details v-if="form.retrieval" class="ops-advanced">
                <summary>{{ $t("高级检索设置") }}</summary>
                <div class="ops-grid">
                  <el-form-item :label='$t("候选片段数量")'>
                    <el-input-number v-model="form.retrieval.candidateCount" :min="5" :max="40" />
                  </el-form-item>
                  <el-form-item :label='$t("最终引用片段数量")'>
                    <el-input-number v-model="form.retrieval.resultCount" :min="1" :max="Math.min(10, form.retrieval.candidateCount)" />
                  </el-form-item>
                </div>
                <el-form-item :label='$t("重排模型")'>
                  <el-select v-model="form.retrieval.rerankModel" filterable clearable :placeholder='$t("关闭专用重排")'
                    @change="!form.retrieval.rerankModel && (form.retrieval.rerankRequired = false)">
                    <el-option v-if="form.retrieval.rerankModel && !rerankModels.some(m => m.id === form?.retrieval?.rerankModel)"
                      :value="form.retrieval.rerankModel" :label="$t(form.retrieval.rerankModel)" />
                    <el-option-group v-for="group in rerankGroups" :key="group.provider" :label="$t(group.provider)">
                      <el-option v-for="model in group.models" :key="model.id" :value="model.id" :label="$t(model.name)" />
                    </el-option-group>
                  </el-select>
                </el-form-item>
                <el-form-item :label='$t("重排不可用时")'>
                  <el-switch v-model="form.retrieval.rerankRequired" :disabled="!form.retrieval.rerankModel"
                    :active-text='$t("停止本次检索")' :inactive-text='$t("回退混合检索并记录降级")' />
                </el-form-item>
                <el-form-item :label='$t("实体图谱")'>
                  <el-switch v-model="form.retrieval.graphEnabled" :active-text='$t("检索已审核原文关联的实体关系")' />
                  <p class="ops-hint">{{ $t("需先完成 Neo4j 抽取。图谱内容作为检索参考。") }}</p>
                </el-form-item>
              </details>
            </el-form>
          </section>

          <el-tabs v-if="tab === 'skills'" v-model="capabilityView" :aria-label='$t("技能与工具")'>
            <el-tab-pane name="skills" :label='$t("技能与 MCP")'>
          <section class="ops-skills">
            <aside class="ops-card ops-skill-list"><h2>{{ $t("已添加的能力") }}</h2><p class="ops-hint">{{ $t(form.skills.length) }}{{ $t(" 项已添加 · ") }}{{ $t(enabledSkills.length) }}{{ $t(" 项启用") }}</p><el-button class="ops-add-capability" :icon="Plus" :disabled="busy || !missingSkills.length" @click="capabilityPicker = true">{{ $t("添加能力") }}{{ $t((missingSkills.length ? ($t("（") + String(missingSkills.length) + $t("）")) : '')) }}</el-button><button v-for="skill in form.skills" :key="skill.code" type="button" :class="{ selected: selectedSkill === skill.code }" :aria-pressed="selectedSkill === skill.code" @click="selectedSkill = skill.code"><span>{{ $t(skillName(skill.code)) }}</span><span class="ops-pill" :class="{ muted: !skill.enabled }">{{ $t((skill.enabled ? $t('已启用') : $t('已停用'))) }}</span></button><p class="ops-hint">{{ $t("从能力库逐项添加。停用保留配置，移除后仍可重新添加。") }}</p></aside>
            <div v-if="selectedPolicy && selectedInfo" class="ops-card">
              <div class="ops-section-head"><div><h2>{{ $t(selectedInfo.name) }}</h2><p>{{ $t(selectedInfo.description) }}</p></div><el-switch :model-value="selectedPolicy.enabled" @change="changeSkill(selectedPolicy!.code, $event ? 'enable' : 'disable')" :disabled="busy || selectedPolicy.code === 'general' || (!selectedPolicy.enabled && selectedInfo.sourceStatus === 'disabled')" :aria-label="$t(($t('启用') + String(selectedInfo.name) + $t('')))" /></div>
              <div class="ops-capability-meta"><el-tag>{{ $t(kindLabel(selectedInfo)) }}</el-tag><span>{{ $t(selectedInfo.version) }}</span><span v-if="selectedInfo.toolServer">{{ $t("服务：") }}{{ $t(selectedInfo.toolServer) }}</span></div>
              <el-alert v-if="selectedInfo.sourceStatus === 'disabled'" :title='$t("源技能已停用，请停用或移除当前配置中的这项能力")' type="warning" :closable="false" />
              <el-form label-position="top" :disabled="busy" @submit.prevent>
                <el-form-item :label='$t("技能说明与回答规则")'><el-input v-model="selectedPolicy.prompt" type="textarea" :rows="9" maxlength="5000" show-word-limit :aria-label='$t("技能回答规则")' /></el-form-item>
                <el-form-item :label='$t("允许此智能体调用工具")'><div class="ops-tool-row"><el-switch v-model="selectedPolicy.useTool" :disabled="!selectedInfo.toolAvailable || !selectedPolicy.enabled" :aria-label='$t("使用计算工具")' /><strong>{{ $t((selectedInfo.toolName || $t('此技能不需要外部计算工具'))) }}</strong><el-tag v-if="selectedInfo.einoSupported" size="small" type="info">{{ $t("支持 Harness 调用") }}</el-tag></div><span class="ops-hint">{{ $t("关闭后，此智能体不再调用该技能的计算工具；需要计算依据的专题将无法生成。请在单次调试中验证工具连通性。") }}</span></el-form-item>
              </el-form>
              <p v-if="selectedInfo.sourceRef" class="ops-hint">{{ $t("来源：") }}{{ $t(selectedInfo.sourceRef) }}</p>
              <h3>{{ $t("输入资料要求") }}</h3><p class="ops-hint">{{ $t("输入要求来自已接入的技能。") }}</p>
              <el-table :data="selectedInfo.inputSchema.fields || []" :empty-text='$t("无需结构化资料")'><el-table-column :label='$t("资料")'><template #default="{ row }">{{ $t((row.label || row.key)) }}</template></el-table-column><el-table-column prop="type" :label='$t("类型")' width="120" /><el-table-column :label='$t("要求")' width="110"><template #default="{ row }">{{ $t((row.required ? $t('必填') : $t('按需填写'))) }}</template></el-table-column></el-table>
              <div class="ops-capability-footer"><span class="ops-hint">{{ $t((selectedPolicy.code === 'general' ? $t('日常问事是必要的兜底能力，保持启用。') : $t('保存后移除该能力，保留源能力和历史报告。'))) }}</span><el-button v-if="selectedPolicy.code !== 'general'" type="danger" plain :icon="Delete" :disabled="busy" @click="changeSkill(selectedPolicy!.code, 'remove')">{{ $t("移除能力") }}</el-button></div>
            </div>
            <el-empty v-else class="ops-card" :description='$t("选择一项能力查看配置")' />
          </section>

          <el-drawer v-model="capabilityPicker" :title='$t("添加能力")' size="min(580px, 100vw)" append-to-body>
            <p class="ops-hint">{{ $t("保存后，新问答即可使用已启用的能力。") }}</p>
            <el-input v-model="capabilitySearch" :prefix-icon="Search" clearable :placeholder='$t("搜索名称、工具或服务")' :aria-label='$t("搜索能力")' />
            <el-radio-group v-model="capabilityFilter" class="ops-capability-filters" :aria-label='$t("能力类型")'><el-radio-button value="all">{{ $t("全部") }}</el-radio-button><el-radio-button value="mcp">{{ $t("MCP 工具") }}</el-radio-button><el-radio-button value="builtin">{{ $t("内置工具") }}</el-radio-button><el-radio-button value="skill">{{ $t("业务技能") }}</el-radio-button></el-radio-group>
            <el-empty v-if="!availableCapabilities.length" :description="$t((missingSkills.length ? $t('没有匹配的能力') : $t('能力库中的项目均已添加')))" />
            <article v-for="info in availableCapabilities" :key="info.code" class="ops-library-item"><div><strong>{{ $t(info.name) }}</strong><el-tag size="small">{{ $t(kindLabel(info)) }}</el-tag><p>{{ $t(info.description) }}</p><small>{{ $t((info.toolServer ? ($t("") + String(info.toolServer) + $t(" / ")) : '')) }}{{ $t((info.toolName || info.code)) }} · {{ $t(info.version) }}</small></div><el-button :disabled="busy || info.sourceStatus === 'disabled'" :aria-label="$t(($t('添加') + String(info.name) + $t('')))" @click="addSkill(info)">{{ $t((info.sourceStatus === 'disabled' ? $t('源已停用') : $t('添加'))) }}</el-button></article>
          </el-drawer>
            </el-tab-pane>
            <el-tab-pane name="platform" :label='$t("平台业务能力")' lazy>
              <PlatformCapabilities v-model:selected="selectedPlatform" :catalog="workspace.platformCatalog"
                :policies="form.platformCapabilities" :published="workspace.active?.platformCapabilities"
                :published-version="workspace.activeVersion" :busy="busy" :can-try="canTryPlatform"
                @change="form.platformCapabilities = $event" @example="openPlatformExample" />
            </el-tab-pane>
            <el-tab-pane name="search" :label="$t('联网搜索')">
              <section class="ops-card">
                <el-switch v-model="form.webSearchEnabled" :disabled="busy" :active-text="$t('允许用户在提问时开启联网')" />
                <p><RouterLink class="ops-field-link" to="/ai/connections/search">{{ $t('配置搜索服务') }}</RouterLink></p>
              </section>
            </el-tab-pane>
          </el-tabs>
        </div>

        <section class="ops-debug-grid" :class="{ 'is-preview': editing }" :aria-label='$t(editing ? "实时试答" : "调试输入")'>
          <div class="ops-card ops-debug-input">
            <div class="ops-preview-head">
              <el-icon aria-hidden="true"><VideoPlay /></el-icon>
              <div>
                <h2>{{ $t(editing ? "实时试答" : "调试输入") }}</h2>
                <p>{{ $t(draftNeedsSave ? '使用本次修改，线上配置保持不变。' : '使用已保存配置。') }}{{ $t('试答会调用模型，可能产生费用。') }}</p>
              </div>
            </div>
            <div v-if="report && topic" class="trial-outline">
              <h3>{{ $t(topic.title) }} · {{ $t('报告预览') }}</h3>
              <ol><li v-for="(chapter,index) in chapters" :key="index">{{chapter}}</li></ol>
              <span class="ops-hint">{{ $t('使用报告模型和合成资料试读，不生成用户报告。') }}</span>
            </div>
            <el-alert v-if="!enabledSkills.some(s=>s.code===debug.skillCode)" type="info" :closable="false" :title="$t('请先启用对应技能')"/>
            <el-form label-position="top" @submit.prevent="pending ? resumeDebug() : startDebug()">
              <el-form-item :label='$t("测试问题")'>
                <el-input v-model="debug.question" type="textarea" :rows="3" maxlength="1500"
                  :disabled="inProgress || pending || debugBusy" :aria-label='$t("测试问题")' :placeholder="$t('输入一个测试问题')" />
              </el-form-item>
              <div v-if="tab !== 'topics'" class="ops-grid ops-debug-selects">
                <el-form-item :label='$t("技能")'>
                  <el-select v-model="debug.skillCode" :disabled="inProgress || pending || debugBusy" :aria-label='$t("调试技能")'>
                    <el-option v-for="s in enabledSkills" :key="s.code" :value="s.code" :label="$t(skillName(s.code))" />
                  </el-select>
                </el-form-item>
                <el-form-item :label='$t("执行方式")'>
                  <el-select v-model="debug.kind" :disabled="inProgress || pending || debugBusy" :aria-label='$t("执行方式")'>
                    <el-option v-if="topic" value="report" :label="$t('专题试读')"/>
                    <el-option value="harness" :label="$t(editing ? '用户端问答' : '用户端 Harness')" />
                    <el-option value="classic" :label='$t("原问事流程")' />
                    <el-option value="eino" :label='$t("Eino 多步验证")' :disabled="!einoAvailable" />
                  </el-select>
                </el-form-item>
              </div>
              <el-alert v-if="clarificationFields.length" :title="`${$t('请补充资料后再次调试')} · ${$t(skillName(run?.clarificationSkillCode || debug.skillCode))}`"
                type="warning" :closable="false" />
              <div v-if="debugJSON !== undefined" class="ops-debug-data">
                <div class="ops-data-head">
                  <h3>{{ $t('评测用例资料') }}</h3>
                  <el-button v-if="canUseInputForm" text :disabled="inProgress || debugBusy" @click="useInputForm">{{ $t('使用资料表单') }}</el-button>
                </div>
                <el-form-item :error="debugJSONInputs ? '' : $t('请填写 JSON 对象')">
                  <el-input v-model="debugJSON" type="textarea" :rows="4" :disabled="inProgress || debugBusy" :aria-label="$t('评测用例资料')" />
                </el-form-item>
              </div>
              <div v-else-if="debugFields.length" class="ops-debug-data">
                <div class="ops-data-head">
                  <h3>{{ $t("结构化资料") }}</h3>
                  <el-button text :disabled="inProgress || debugBusy" @click="sample">{{ $t("填入合成示例") }}</el-button>
                </div>
                <div class="ops-grid">
                  <el-form-item v-for="field in debugFields" :key="field.key" :label="$t(field.label || field.key)"
                    :required="field.required || (field.requiredWhen && inputValues[field.requiredWhen.key] === field.requiredWhen.value)">
                    <el-select v-if="field.options?.length" v-model="inputValues[field.key]" clearable
                      :disabled="inProgress || debugBusy" :aria-label="$t(field.label || field.key)">
                      <el-option v-for="o in field.options" :key="o.value" :value="o.value" :label="$t(o.label || o.value)" />
                    </el-select>
                    <el-input v-else v-model="inputValues[field.key]" :disabled="inProgress || debugBusy" :aria-label="$t(field.label || field.key)"
                      :type="field.type === 'floorplan' ? 'textarea' : field.type === 'datetime' ? 'datetime-local' : field.type === 'date' && inputValues.calendarType === 'lunar' ? 'text' : field.type"
                      :min="field.min" :max="field.max" :step="field.validation === 'integer' ? 1 : 'any'"
                      :placeholder="$t(field.type === 'date' ? 'YYYY-MM-DD' : field.type === 'time' ? 'HH:mm' : '填写测试资料')"
                      :maxlength="field.type === 'floorplan' ? 20000 : 500" />
                    <span v-if="field.helpText" class="ops-hint">{{ $t(field.helpText) }}</span>
                  </el-form-item>
                </div>
              </div>
              <el-form-item v-if="report && debug.skillCode === 'face_palm'" :label="$t('测试图片')" required>
                <input type="file" accept="image/png,image/jpeg" :disabled="trialLocked" @change="selectPhoto"/>
                <span class="ops-hint">{{ $t('使用合成图片，试读时发送给视觉模型。最大 520 KB。') }}</span>
              </el-form-item>
              <template v-if="pending">
                <el-alert :title="$t(run?.clarification || '请补充资料后继续')" type="warning" :closable="false" />
                <p class="ops-hint">{{ $t(workspace.persistentRecovery ? '待补充任务加密保存 24 小时，可从运行记录恢复。' : '未配置恢复密钥；服务重启后需重新开始调试。') }}</p>
              </template>
              <div class="ops-debug-actions">
                <template v-if="pending">
                  <el-button type="primary" native-type="submit" :loading="debugBusy" :disabled="debugJSON !== undefined && !debugJSONInputs">{{ $t("补充并继续") }}</el-button>
                  <el-button :disabled="debugBusy" @click="cancelDebug">{{ $t("结束本次调试") }}</el-button>
                </template>
                <el-button v-else type="primary" native-type="submit" :icon="VideoPlay" :loading="debugBusy || inProgress"
                  :disabled="comparing || !enabledSkills.some(s=>s.code===debug.skillCode) || (!report && !debug.question.trim()) || (report && debug.skillCode === 'face_palm' && !photo) || busy || (debugJSON !== undefined && !debugJSONInputs)">
                  {{ $t(inProgress ? '正在执行' : clarificationFields.length ? '补充后重试' : report ? '生成试读' : editing ? '开始试答' : '开始调试') }}
                </el-button>
                <el-button v-if="canCompare && online" @click="tab='comparison'">{{ $t('查看对比') }}</el-button>
                <el-button v-else-if="canCompare || comparing" :loading="comparing" @click="compare">{{ $t('与线上对比') }}</el-button>
                <el-button v-if="run && (inProgress || pollError)" text :icon="Refresh" :disabled="debugBusy" @click="refreshRun">{{ $t("获取状态") }}</el-button>
              </div>
            </el-form>
          </div>
          <div class="ops-card ops-debug-result">
            <el-alert v-if="stale" type="warning" :closable="false" :title="$t('配置或试答资料已变更，下方仍是上次结果。')"/>
            <HarnessRunResult :run="run" :error="pollError"
              :status="statusText(run?.status === 'completed' && run.clarification ? 'awaiting_input' : run?.status || '')"
              :engine="run ? engines[run.kind] || run.kind : ''" />
            <div v-if="run && !inProgress && !pending" class="ops-run-actions">
              <el-button link type="primary" @click="issue.visible=true">{{ $t('记录问题') }}</el-button>
              <template v-if="trialReady">
              <el-button v-if="lastTrial && run?.id === lastTrial.id && form.evaluation.length < 100" link type="primary" @click="addTrialCase">{{ $t('加入评测集') }}</el-button>
              <RouterLink v-else class="ops-field-link" :to="agentSectionPath('evaluation')">{{ $t('去评测') }}</RouterLink>
              </template>
            </div>
          </div>
        </section>
      </div>

      <FeedbackPanel v-if="tab === 'feedback'" :skill-name="skillName" @review="reviewIssue" @retest="retest" />
      <CompareAnswers v-if="tab === 'comparison'" :candidate="currentTrial ? run : undefined" :question="currentTrial?.question" :online="currentTrial ? online : undefined" :busy="comparing" :allowed="canCompare" :stale="stale" @edit="returnToTrial" @compare="compare" />
      <QuotaView v-if="tab === 'consumption'" read-only />
      <el-dialog v-model="issue.visible" :title="$t('记录问题')" width="min(92vw,440px)" append-to-body>
        <el-form label-position="top" @submit.prevent>
          <el-form-item :label="$t('问题类型')">
            <el-select v-model="issue.category" :aria-label="$t('问题类型')">
              <el-option v-for="(label,key) in feedbackLabels" :key="key" :value="key" :label="$t(label)"/>
            </el-select>
          </el-form-item>
          <el-form-item :label="$t('补充说明')"><el-input type="textarea" v-model="issue.note" :aria-label="$t('补充说明')" :rows="4" maxlength="300" show-word-limit/></el-form-item>
        </el-form>
        <template #footer><el-button @click="issue.visible=false">{{ $t('取消') }}</el-button><el-button type="primary" :loading="issue.sending" @click="submitIssue">{{ $t('提交反馈') }}</el-button></template>
      </el-dialog>
      <section v-if="tab === 'evaluation'" class="ops-card">
        <div class="ops-section-head"><div><h2>{{ $t("评测用例") }}</h2><p>{{ $t("添加一组测试问题，可在保存前批量试测。") }}</p></div><el-button :disabled="busy || form.evaluation.length >= 100" @click="addCase()">{{ $t("添加用例") }}</el-button></div>
        <p v-if="!form.evaluation.length" class="ops-empty">{{ $t("暂无评测用例") }}</p>
        <el-collapse v-model="openCases">
          <el-collapse-item v-for="c in form.evaluation" :key="c.id" :name="c.id" :title="$t(($t('') + String(c.name) + $t(' · ') + String(skillName(c.skillCode)) + $t('')))">
            <el-form label-position="top" :disabled="busy" @submit.prevent>
              <div class="ops-grid"><el-form-item :label='$t("用例名称")'><el-input v-model="c.name" :aria-label='$t("用例名称")' maxlength="50" /></el-form-item><el-form-item :label='$t("验证技能")'><el-select v-model="c.skillCode" :aria-label='$t("评测技能")'><el-option v-for="s in enabledSkills" :key="s.code" :value="s.code" :label="$t(skillName(s.code))" /></el-select></el-form-item></div>
              <el-form-item :label='$t("测试问题")'><el-input v-model="c.question" :aria-label='$t("评测问题")' type="textarea" :rows="2" maxlength="1500" /></el-form-item>
              <el-form-item :label='$t("合成资料（JSON）")' :error="caseErrors[c.id]"><el-input :aria-label='$t("合成资料 JSON")' :model-value="caseInputs[c.id] ?? JSON.stringify(c.inputs, null, 2)" type="textarea" :rows="3" @update:model-value="(v: string) => editCaseInputs(c, v)" /></el-form-item>
              <el-form-item :label='$t("预期行为")'><el-switch v-model="c.expectInvalid" :aria-label='$t("预期拒绝无效资料")' active-text="无效资料应在调用前被拒绝" inactive-text="正常回答" /></el-form-item>
              <template v-if="!c.expectInvalid"><el-form-item :label='$t("最少输出字数")'><el-input-number v-model="c.minChars" :aria-label='$t("最低输出字数")' :min="20" :max="2000" /></el-form-item><div class="ops-grid"><el-form-item :label='$t("必须包含（每行一项，可留空）")'><el-input :aria-label='$t("必须包含内容")' :model-value="c.contains.join('\n')" type="textarea" @update:model-value="(v: string) => c.contains = v.split('\n').filter(t => t.trim())" /></el-form-item><el-form-item :label='$t("不得包含（每行一项，可留空）")'><el-input :aria-label='$t("不得包含内容")' :model-value="c.excludes.join('\n')" type="textarea" @update:model-value="(v: string) => c.excludes = v.split('\n').filter(t => t.trim())" /></el-form-item></div></template>
              <el-button text :disabled="inProgress || pending || debugBusy || !!caseErrors[c.id]" @click="openDebugCase(c)">{{ $t('在调试台打开') }}</el-button>
              <el-button type="danger" text @click="removeCase(c.id)">{{ $t("移除此用例") }}</el-button>
            </el-form>
          </el-collapse-item>
        </el-collapse>
        <div class="ops-debug-actions"><el-button type="primary" :loading="evalBusy || evaluation?.status === 'running'" :disabled="busy || !form.evaluation.length || !!Object.keys(caseErrors).length" @click="startEvaluation">{{ $t("运行评测集") }}</el-button><el-button @click="loadEvaluations">{{ $t("刷新记录") }}</el-button><el-button v-if="evaluation && evalError" text @click="pollEvaluation(evaluation.id)">{{ $t("获取本次状态") }}</el-button></div>
        <p v-if="draftNeedsSave || uncoveredSkills.length" class="ops-hint">{{ $t("本次为试测，不会改变线上评测状态。") }}</p>
        <p v-if="uncoveredSkills.length" class="ops-hint" role="status">{{ $t('待添加正常回答用例') }} · {{ uncoveredSkills.map(skill => $t(skillName(skill.code))).join('、') }}</p>
        <p class="ops-hint">{{ $t("评测可选，不影响配置生效。单组最多 100 条，最长 30 分钟。") }}</p>
        <el-alert v-if="evalError" :title="$t(evalError)" type="error" :closable="false" />
        <template v-if="evaluation">
          <h3>{{ $t(evaluation.preview?'临时试测':'本次评测') }} · {{ $t(statusText(evaluation.status)) }} · {{ evaluation.results.length }}/{{ evaluation.total }}</h3>
          <el-alert v-if="evaluation.error" :title="$t(evaluation.error)" type="error" :closable="false" />
          <el-table :data="evaluation.results">
            <el-table-column prop="name" :label="$t('用例')" min-width="160" />
            <el-table-column :label="$t('结果')" width="90"><template #default="{ row }"><el-tag :type="row.passed ? 'success' : 'danger'">{{ $t(row.passed ? '通过' : '未通过') }}</el-tag></template></el-table-column>
            <el-table-column :label="$t('检查详情')" min-width="220"><template #default="{ row }">{{ $t(row.checks.join('；') || '全部断言通过') }}</template></el-table-column>
            <el-table-column :label="$t('耗时')" width="90"><template #default="{ row }">{{ (row.latencyMs / 1000).toFixed(1) }} s</template></el-table-column>
            <el-table-column v-if="evaluation.revision === workspace.revision" :label="$t('操作')" width="120">
              <template #default="{ row }">
                <el-button v-if="!row.passed" link type="primary" :disabled="inProgress || pending || debugBusy" @click="openDebugCase(form!.evaluation.find(item => item.id === row.id))">{{ $t('重现失败') }}</el-button>
              </template>
            </el-table-column>
          </el-table>
        </template>
        <h3>{{ $t("最近评测") }}</h3><el-table :data="evaluations" :empty-text='$t("暂无评测记录")'><el-table-column :label='$t("修订")' width="100"><template #default="{ row }">r{{ $t(row.revision) }}</template></el-table-column><el-table-column :label='$t("状态")' width="120"><template #default="{ row }">{{ $t(statusText(row.status)) }}</template></el-table-column><el-table-column :label='$t("时间")' min-width="180"><template #default="{ row }">{{ $t(timeText(row.startedAt)) }}</template></el-table-column><el-table-column :label='$t("操作")' width="90"><template #default="{ row }"><el-button link @click="evaluation = row; pollEvaluation(row.id)">{{ $t("查看") }}</el-button></template></el-table-column></el-table>
      </section>

      <section v-if="tab === 'runs' || tab === 'errors'" class="ops-card">
        <div class="ops-section-head"><div><h2>{{ $t("执行记录") }}</h2><p>{{ $t("用户问事与管理员调试分别查看，默认隐藏原始资料和对话正文。") }}</p></div><el-button :icon="Refresh" :loading="recordsLoading" @click="loadRecords">{{ $t("刷新") }}</el-button></div>
        <div v-if="tab === 'runs'" class="ops-record-filters"><el-radio-group v-model="recordKind"><el-radio-button value="production">{{ $t("用户问事") }}</el-radio-button><el-radio-button value="debug">{{ $t("后台调试") }}</el-radio-button></el-radio-group><el-select v-if="recordKind === 'production'" v-model="status" clearable :placeholder='$t("全部状态")' :aria-label='$t("运行状态")' @change="changeStatus"><el-option v-for="s in ['completed', 'failed', 'running']" :key="s" :value="s" :label="$t(statusText(s))" /></el-select></div>
        <div v-else-if="failureCounts.length" class="ops-record-filters">
          <span>{{ $t('本页失败阶段') }}</span><el-tag v-for="[stage,count] in failureCounts" :key="stage" type="warning">{{ $t(stage) }} · {{count}}</el-tag>
        </div>
        <el-alert v-if="recordsError" :title="$t(recordsError)" type="error" :closable="false" />
        <el-table v-else-if="recordKind === 'production'" :data="records" v-loading="recordsLoading" :empty-text='$t("暂无问事执行记录")'><el-table-column prop="runNo" :label='$t("运行编号")' min-width="200" /><el-table-column :label='$t("技能 / 版本")' min-width="170"><template #default="{ row }">{{ $t(skillName(row.skillCode)) }}<small class="ops-cell-sub">{{ $t(row.skillVersion) }}</small></template></el-table-column><el-table-column prop="model" :label='$t("模型")' min-width="160" /><el-table-column v-if="tab==='errors'" prop="stage" :label="$t('失败阶段')" min-width="110"/><el-table-column :label='$t("状态")' width="100"><template #default="{ row }">{{ $t(statusText(row.status)) }}</template></el-table-column><el-table-column :label='$t("耗时")' width="100"><template #default="{ row }">{{ $t((row.status === 'running' ? '—' : ($t("") + String((row.latencyMs / 1000).toFixed(1)) + $t("s")))) }}</template></el-table-column><el-table-column :label='$t("输入 / 输出 Token")' width="155"><template #default="{ row }">{{ $t(row.promptTokens) }} / {{ $t(row.completionTokens) }}</template></el-table-column><el-table-column :label='$t("操作")' width="144" fixed="right"><template #default="{ row }"><el-button link type="primary" @click="showTools(row)">{{ $t("工具轨迹") }}</el-button><el-button v-if="row.status==='failed'" link type="primary" @click="retest(row)">{{ $t('复测') }}</el-button></template></el-table-column></el-table>
        <el-table v-else :data="debugRecords" v-loading="recordsLoading" :empty-text='$t("暂无后台调试记录")'><el-table-column :label='$t("时间")' min-width="180"><template #default="{ row }">{{ $t(timeText(row.startedAt)) }}</template></el-table-column><el-table-column :label='$t("修订")' width="90"><template #default="{ row }">r{{ $t(row.revision) }}</template></el-table-column><el-table-column :label='$t("技能")' min-width="130"><template #default="{ row }">{{ $t(skillName(row.skillCode)) }}</template></el-table-column><el-table-column :label='$t("方式")' width="120"><template #default="{ row }">{{ $t(engines[row.kind] || row.kind) }}</template></el-table-column><el-table-column :label='$t("状态")' width="120"><template #default="{ row }">{{ $t(statusText(row.status)) }}</template></el-table-column><el-table-column :label='$t("操作")' width="100"><template #default="{ row }"><el-button link type="primary" @click="showDebug(row)">{{ $t("查看详情") }}</el-button></template></el-table-column></el-table>
        <div v-if="recordKind === 'production'" class="ops-pagination"><el-button :disabled="page === 1 || recordsLoading" @click="page--">{{ $t("上一页") }}</el-button><span>{{ $t("第 ") }}{{ $t(page) }}{{ $t(" 页") }}</span><el-button :disabled="!hasMore || recordsLoading" @click="page++">{{ $t("下一页") }}</el-button></div>
      </section>

      <section v-if="tab === 'versions'" class="ops-release">
        <section class="ops-card">
          <h2>{{ $t("当前配置") }}</h2>
          <dl class="ops-release-model">
            <dt>{{ $t("聊天模型") }}</dt><dd>{{ $t(savedChatModel) }}</dd>
            <dt>{{ $t("状态") }}</dt><dd>{{ $t(workspace.activeVersion && workspace.liveEnabled ? '已生效' : '使用原始配置') }}</dd>
          </dl>
        </section>
        <section class="ops-card ops-release-history">
          <h2>{{ $t("历史版本") }}</h2>
          <el-table :data="workspace.versions" :empty-text='$t("暂无保存记录")'><el-table-column :label='$t("版本")' width="150"><template #default="{ row }"><strong>v{{ $t(row.id) }}</strong><el-tag v-if="row.id === workspace.activeVersion" size="small" class="ops-version-tag">{{ $t('当前') }}</el-tag></template></el-table-column><el-table-column prop="note" :label='$t("说明")' min-width="240" /><el-table-column prop="actor" :label='$t("操作人")' width="100" /><el-table-column prop="createdAt" :label='$t("时间")' min-width="180" /><el-table-column :label='$t("操作")' width="190"><template #default="{ row }"><el-button link type="primary" :disabled="busy" @click="showVersion(row.id)">{{ $t("查看配置") }}</el-button><el-button link type="primary" :disabled="row.id === workspace.activeVersion || busy || dirty" @click="restore(row.id)">{{ $t("恢复此配置") }}</el-button></template></el-table-column></el-table>
          <div class="ops-fallback"><div><h3>{{ $t("原始问事配置") }}</h3><p>{{ $t("恢复到本次运营管理接入前的技能配置来源。") }}</p></div><el-button :disabled="!workspace.activeVersion || busy || dirty" @click="restore(0)">{{ $t("恢复原配置") }}</el-button></div>
          <h3>{{ $t("最近操作") }}</h3><el-table :data="workspace.audit" :empty-text='$t("尚无操作记录")'><el-table-column :label='$t("操作")' width="100"><template #default="{ row }">{{ $t((({ save: '保存', publish: '历史启用', rollback: '恢复', rollout: '历史范围调整' } as Record<string, string>)[row.action] || row.action)) }}</template></el-table-column><el-table-column :label='$t("说明")' min-width="200"><template #default="{row}">{{ row.note === '保存草稿' ? $t('旧配置已存档') : row.note }}</template></el-table-column><el-table-column prop="actor" :label='$t("操作人")' width="100" /><el-table-column prop="createdAt" :label='$t("时间")' min-width="180" /></el-table>
        </section>
      </section>

    </template>
    <el-dialog v-model="versionDialog" :title="$t(($t('版本 v') + String(versionNumber) + $t(' · 历史配置')))" width="min(760px, 94vw)" append-to-body>
      <template v-if="versionConfig"><p v-if="versionConfig.conversationPolicy">{{ $t('对话策略') }} · {{versionConfig.conversationPolicy}}</p><p v-if="versionConfig.blockedTerms?.length">{{ $t('额外限制词') }} · {{versionConfig.blockedTerms.join('、')}}</p><h3>{{ $t(versionConfig.name) }}</h3><p class="ops-hint">{{ $t(versionConfig.model) }}{{ $t(" · 最多 ") }}{{ $t(versionConfig.maxOutputTokens) }} Token</p><pre class="ops-answer">{{ $t(versionConfig.instruction) }}</pre><el-collapse><el-collapse-item v-for="skill in versionConfig.skills" :key="skill.code" :name="skill.code" :title="$t(($t('') + String(skillName(skill.code)) + $t(' · ') + String((skill.enabled ? $t('启用') : $t('停用'))) + $t(' · ') + String((skill.useTool ? $t('使用计算工具') : $t('不使用工具'))) + $t('')))"><pre class="ops-answer">{{ $t(skill.prompt) }}</pre></el-collapse-item></el-collapse></template>
      <section v-if="versionConfig && workspace?.platformCatalog" :aria-label='$t("历史配置中的平台业务能力")'>
        <h3>{{ $t('平台业务能力') }}</h3>
        <p v-if="versionConfig.platformCapabilities == null" class="ops-hint">{{ $t('沿用旧设置') }}</p>
        <p v-else-if="!versionConfig.platformCapabilities.length" class="ops-hint">{{ $t('未登记平台业务能力') }}</p>
        <ul v-else class="ops-platform-snapshot">
          <li v-for="policy in versionConfig.platformCapabilities" :key="policy.code">
            <strong>{{ $t(workspace.platformCatalog.find(item => item.code === policy.code)?.name ?? policy.code) }}</strong>
            <el-tag :type="policy.enabled ? 'success' : 'info'" size="small" effect="plain">{{ $t(policy.enabled ? '已启用' : '已停用') }}</el-tag>
            <p v-if="policy.guidance">{{ policy.guidance }}</p>
          </li>
        </ul>
      </section>
      <template v-if="versionConfig?.topics?.length">
        <h3>{{ $t("专题配置") }}</h3>
        <el-collapse>
          <el-collapse-item v-for="topic in versionConfig.topics" :key="topic.code" :name="topic.code" :title="$t(skillName(topic.code))">
            <dl>
              <dt>{{ $t("知识库") }}</dt><dd>{{ topic.knowledgeBaseIds.map(id => knowledgeBases.find(base => base.id === id)?.name ?? id).join('、') || '—' }}</dd>
              <dt>{{ $t("附加技能") }}</dt><dd>{{ topic.skillCodes.map(skillName).join('、') || '—' }}</dd>
              <dt>{{ $t("MCP 与内置工具") }}</dt><dd>{{ topic.toolCodes.map(skillName).join('、') || '—' }}</dd>
              <dt v-if="topic.additionalFields.length">{{ $t("自定义资料") }}</dt>
              <dd v-if="topic.additionalFields.length">{{ topic.additionalFields.map(field => field.label + (field.required ? $t("（必填）") : '')).join('、') }}</dd>
            </dl>
            <ol><li v-for="chapter in topic.chapters" :key="chapter">{{ $t(chapter) }}</li></ol>
          </el-collapse-item>
        </el-collapse>
      </template>
    </el-dialog>
    <el-drawer v-model="drawer" :title='$t("工具执行轨迹")' size="min(520px, 100vw)" append-to-body><div v-loading="toolsLoading"><p>{{ $t(detailRun?.runNo) }}</p><p v-if="detailRun?.skillVersion || detailRun?.model" class="ops-hint">{{ $t(detailRun?.skillVersion) }} · {{ $t(detailRun?.model) }}</p><el-alert v-if="toolsError" :title="$t(toolsError)" type="error" :closable="false" /><el-empty v-else-if="!toolsLoading && !tools.length" :description='$t("本次没有计算工具调用")' /><ol v-else class="ops-events"><li v-for="(tool, i) in tools" :key="i"><span class="ops-event-dot" /><div><strong>{{ $t(tool.name) }}</strong><p>{{ $t(statusText(tool.status)) }} · {{ $t(tool.latencyMs) }} ms</p><time>{{ $t(timeText(tool.createdAt)) }}</time></div></li></ol></div></el-drawer>
  </div>
</template>

<style scoped>
.ops-platform-snapshot { list-style: none; margin: 0; padding: 0; }
.ops-platform-snapshot li { padding: 8px 0; border-bottom: 1px solid var(--el-border-color-light); }
.ops-platform-snapshot strong { margin-inline-end: 8px; }
.ops-platform-snapshot p { margin: 6px 0 0; overflow-wrap: anywhere; white-space: pre-wrap; }
.ops-capability-meta{display:flex;gap:12px;align-items:center;flex-wrap:wrap;margin-bottom:20px;color:var(--el-text-color-secondary);font-size:13px}.ops-capability-footer{display:flex;align-items:center;justify-content:space-between;gap:16px;flex-wrap:wrap;margin-top:24px;padding-top:16px;border-top:1px solid var(--el-border-color-light)}.ops-capability-filters{display:flex;flex-wrap:wrap;margin:16px 0}.ops-library-item{display:flex;align-items:flex-start;gap:16px;padding:20px 0;border-bottom:1px solid var(--el-border-color-light)}.ops-library-item>div{flex:1;min-width:0}.ops-library-item strong{margin-right:10px}.ops-library-item p{font-size:13px;line-height:1.7;color:var(--el-text-color-secondary)}.ops-library-item small{overflow-wrap:anywhere;color:var(--el-text-color-secondary)}.ops-add-capability{margin:8px 0}

.ops-section-head p,.ops-fallback p{margin:7px 0 0;color:var(--el-text-color-secondary);font-size:13px;line-height:1.6}.ready{color:var(--el-color-success)}.ops-skill-list button:focus-visible{outline:2px solid var(--el-color-primary);outline-offset:-3px}.ops-card {
  min-width: 0;
  padding: 22px;
  border: 1px solid var(--studio-line);
  border-radius: var(--radius);
  background: var(--el-bg-color);
  box-shadow: var(--admin-shadow-sm);
}
.ops-card h2{font-size:17px;margin:0 0 8px}.ops-card h3,.ops-fallback h3{font-size:14px;margin:14px 0 8px}.ops-section-head{display:flex;justify-content:space-between;align-items:flex-start;gap:16px;margin-bottom:22px}.ops-section-head a{display:flex;align-items:center;gap:6px;font-size:13px;color:var(--el-color-primary);white-space:nowrap}.ops-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:0 20px}.ops-hint{display:block;color:var(--el-text-color-secondary);font-size:12px;line-height:1.7;margin-top:8px}.ops-skills{display:grid;grid-template-columns:240px minmax(0,1fr);gap:20px}.ops-skill-list{padding:20px 12px;align-self:start}.ops-skill-list h2{padding:0 12px 12px}.ops-skill-list button{display:flex;align-items:center;justify-content:space-between;gap:10px;width:100%;border:0;background:transparent;color:var(--el-text-color-primary);padding:13px 12px;border-radius:9px;cursor:pointer;text-align:left;font:inherit;font-size:13px}.ops-skill-list button.selected{background:var(--el-color-primary-light-9);color:var(--el-color-primary)}.ops-pill{font-size:11px;color:var(--el-color-success);white-space:nowrap}.ops-pill.muted{color:var(--el-text-color-placeholder)}.ops-tool-row{display:flex;align-items:center;gap:12px;flex-wrap:wrap}.ops-empty{text-align:center;color:var(--el-text-color-secondary);padding:32px 12px}.ops-answer{font-family:inherit;white-space:pre-wrap;overflow-wrap:anywhere;font-size:14px;line-height:1.9;padding:18px;background:var(--el-fill-color-light);border-radius:10px;max-height:460px;overflow:auto}.ops-events{list-style:none;margin:20px 0;padding:0}.ops-events li{display:flex;gap:12px;padding:0 0 20px;position:relative;font-size:13px}.ops-event-dot{width:8px;height:8px;flex-shrink:0;border-radius:50%;background:var(--el-color-primary);margin-top:5px}.ops-events li:not(:last-child):before{content:'';position:absolute;left:3px;top:15px;bottom:3px;width:1px;background:var(--el-border-color-light)}.ops-events time{display:block;color:var(--el-text-color-placeholder);font-size:11px;margin-top:5px}.ops-record-filters{display:flex;gap:16px;margin:16px 0 20px;flex-wrap:wrap}.ops-record-filters>.el-select{width:160px}.ops-cell-sub{display:block;color:var(--el-text-color-secondary);font-size:11px}.ops-pagination{display:flex;align-items:center;justify-content:flex-end;gap:14px;margin-top:20px;font-size:13px}.ops-fallback{display:flex;align-items:center;justify-content:space-between;gap:16px;padding:18px 0;margin:16px 0;border-bottom:1px solid var(--el-border-color-light)}.ops-version-tag{margin-left:8px}.is-dirty{color:var(--el-color-warning)}.ops-card :deep(.el-select){width:100%}.ops-card :deep(.el-form-item__content > .ops-hint){flex-basis:100%}.ops-card :deep(.el-alert){margin-bottom:16px}.ops-card :deep(.el-input-number){width:180px}.ops-skill-list button{transition:background-color 140ms ease,color 140ms ease}@media(max-width:1000px){.ops-skills{grid-template-columns:200px minmax(0,1fr)}}@media(max-width:640px){.ops-skills,.ops-grid{grid-template-columns:1fr}.ops-skill-list{max-height:min(46dvh,380px);overflow:auto}
  .ops-skill-list :deep(.el-button){justify-content:flex-start;min-height:44px}
  .ops-heading-actions .el-button{min-width:44px;min-height:44px}.ops-card{padding:18px}.ops-section-head{flex-wrap:wrap}}@media(prefers-reduced-motion:reduce){.ops-skill-list button{transition:none}}

.agent-ops.dfx-page {
  --studio-surface: var(--el-bg-color);
  --studio-muted: var(--el-text-color-regular);
  --studio-line: var(--el-border-color-lighter);
  --studio-tint: var(--el-color-primary-light-9);
  container: agent-workspace / inline-size;
  padding-block-start: 6px !important;
}
.ops-page-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 8px 18px;
  flex-wrap: wrap;
  margin: 10px 0 16px;
}
.ops-page-head h1 {
  margin: 0;
  color: var(--el-text-color-primary);
  font-family: var(--font-sans, inherit);
  font-size: clamp(20px, 1.7vw, 26px);
  font-weight: 650;
  line-height: 1.35;
}
.ops-context, .ops-context dl, .ops-heading-actions {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  min-width: 0;
}
.ops-context { gap: 6px 14px }
.ops-context dl { gap: 6px 14px; margin: 0; font: var(--wx-note) }
.ops-context dl > div { display: flex; align-items: baseline; gap: 5px }
.ops-context dt { color: var(--studio-muted); white-space: nowrap }
.ops-context dd { margin: 0; font-weight: 600; overflow-wrap: anywhere }
.ops-heading-actions { gap: 6px; min-height: 36px }
.ops-heading-actions .el-button { margin-inline-start: 0 }
.ops-workspace, .ops-editor { min-width: 0 }
.ops-config .ops-prompt :deep(.el-textarea__inner) {
  padding: 10px 12px 26px;
  font: inherit;
  line-height: 1.65;
}
.ops-config .ops-prompt :deep(.el-form-item__label) {
  color: var(--el-text-color-primary);
  font-weight: 650;
}
.ops-model-field :deep(.el-form-item__label) {
  display: flex;
  justify-content: space-between;
  gap: 8px;
}
.ops-model-field .ops-field-link {
  min-height: 22px;
  text-decoration: none;
}
.ops-debug-grid {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 16px;
  align-items: start;
  min-width: 0;
}
.ops-debug-grid.is-preview { display: none }
.ops-preview-head, .ops-data-head {
  display: flex;
  align-items: center;
  gap: 10px;
}
.ops-preview-head { margin-bottom: 18px }
.ops-preview-head > .el-icon {
  flex: none;
  width: 34px;
  height: 34px;
  border-radius: 8px;
  background: var(--studio-tint);
  color: var(--el-color-primary);
  font-size: 19px;
}
.ops-preview-head h2, .ops-data-head h3 { margin: 0 }
.ops-preview-head p {
  color: var(--studio-muted);
  font-size: 13px;
  line-height: 1.55;
}
.ops-preview-head p { margin: 4px 0 0 }
.ops-data-head { justify-content: space-between }
.ops-debug-data { border-top: 1px solid var(--studio-line); padding-top: 8px }
.ops-debug-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin-top: 4px;
}
.ops-debug-actions .el-button { margin-inline-start: 0 }
.ops-debug-input :deep(.el-form-item) { margin-bottom: 16px }
.ops-debug-input .ops-debug-selects { gap: 0 12px }
.ops-run-actions { margin-top: 12px }

@container agent-workspace (min-width: 760px) {
  .ops-debug-grid { grid-template-columns: repeat(2, minmax(0, 1fr)) }
}
@container agent-workspace (min-width: 860px) {
  .ops-workspace.has-preview {
    display: grid;
    grid-template-columns: minmax(0, 1fr) minmax(345px, .64fr);
    gap: 16px;
    align-items: start;
  }
  .ops-workspace.has-preview .ops-skills { grid-template-columns: minmax(146px, .38fr) minmax(0, 1fr); gap: 12px }
  .ops-debug-grid.is-preview {
    display: flex;
    flex-direction: column;
    align-items: stretch;
    gap: 0;
    border: 1px solid var(--studio-line);
    border-radius: var(--radius);
    background: var(--studio-surface);
    box-shadow: var(--admin-shadow-sm);
  }
  .ops-debug-grid.is-preview .ops-card { padding: 18px; border: 0; border-radius: 0; background: transparent; box-shadow: none }
  .ops-debug-grid.is-preview .ops-debug-result {
    border-top: 1px solid var(--studio-line);
    border-radius: 0 0 calc(var(--radius) - 1px) calc(var(--radius) - 1px);
    background: color-mix(in srgb, var(--studio-surface) 68%, var(--el-fill-color-lighter));
  }
}
.ops-release-model {
  display: grid;
  gap: 5px;
  margin: 18px 0 14px;
  font-size: 13px;
}
.ops-release-model dt { color: var(--studio-muted) }
.ops-release-model dd { margin: 0; font-weight: 650; overflow-wrap: anywhere }
.ops-release { display:grid; gap:14px; min-width:0 }
.ops-release-history > h2 { margin-bottom: 16px }
.ops-field-link {
  color: var(--el-color-primary);
  font-size: 13px;
  font-weight: 600;
  text-decoration: underline;
  text-underline-offset: 3px;
}
.ops-field-link { display: inline-flex; align-items: center; min-height: 32px }
.ops-field-link + .ops-hint { margin-top: 0 }
.ops-card :deep(.el-switch + .ops-field-link) { margin-left: 12px }
.ops-advanced { padding: 6px 0; border-top: 1px solid var(--el-border-color-light) }
.ops-advanced summary { padding: 12px 0; cursor: pointer; font-size: 14px; font-weight: 600 }
@media (max-width: 640px) {
  .ops-context { width: 100%; justify-content: space-between }
  .ops-context dl { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); width: 100% }
  .ops-heading-actions { margin-inline-start: auto }
  .ops-debug-input .ops-debug-selects { grid-template-columns: repeat(auto-fit, minmax(min(100%, 154px), 1fr)) }
  .ops-context dd { overflow-wrap: anywhere }
  .ops-card :deep(.el-radio-group) { row-gap: 4px }
  .is-config .ops-page-head {
    margin-block: 8px 20px;
    padding-block-end: 10px;
    border-bottom: 1px solid var(--studio-line);
  }
  .is-config .ops-context dl {
    display: flex;
    flex: 1 1 135px;
    width: auto;
    gap: 4px 10px;
  }
  .is-config .ops-heading-actions .el-button { min-height: 44px; }
  .is-config .ops-heading-actions .el-button.is-text:has(> .el-icon) { min-width: 44px; padding-inline: 0; }
  .agent-ops .ops-config { padding: 14px; }
  .ops-config :deep(:is(.el-input__inner, .el-select__selected-item, .el-select__input, .el-textarea__inner)) { font-size: 16px; }
  .ops-model-field :deep(.el-form-item__label) { align-items: center; margin-block: -8px 0; }
  .ops-model-field .ops-field-link { display: inline-flex; align-items: center; min-height: 44px; }
}
.change-note{margin:-2px 0 12px;color:var(--el-color-primary);font-size:13px;line-height:1.7;overflow-wrap:anywhere}
.ops-editor, .ops-debug-grid, .ops-workspace{min-width:0}
.strategies,.ops-run-actions,.mobile-switch{display:flex;align-items:center;gap:6px 14px;flex-wrap:wrap;margin:14px 0}
.ops-run-actions .el-button{margin:0}
.strategies button{padding:7px 10px;border:1px solid var(--studio-line);border-radius:8px;color:var(--el-color-primary);background:var(--studio-surface);font:inherit;font-size:13px;text-align:left;cursor:pointer}
.strategies button:hover{background:var(--studio-tint)}
.strategies button:disabled{color:var(--studio-muted);cursor:default}
.trial-outline{padding:1px 14px 12px;background:var(--studio-tint);margin:0 0 18px;border-radius:8px}
.trial-outline ol{padding-inline-start:18px;line-height:1.7;font-size:13px;overflow-wrap:anywhere}
.ops-debug-grid input[type=file]{width:100%}
.ops-debug-grid .ops-debug-result{overflow-wrap:anywhere}
@container agent-workspace (min-width: 860px) {
  .mobile-switch{display:none}
  .ops-debug-grid.is-preview{position:sticky;top:14px;max-height:calc(100dvh - 112px);overflow:auto;scrollbar-gutter:stable}
  .ops-debug-grid.is-preview>.ops-card{flex:none}
  .ops-debug-grid.is-preview .ops-debug-input{background:var(--studio-surface);border-radius:var(--radius) var(--radius) 0 0}
  .ops-debug-grid.is-preview .ops-debug-result{padding-block-end:22px}
  .ops-debug-grid.is-preview .ops-debug-data .ops-grid{grid-template-columns:1fr;gap:0}
  .ops-skills .ops-skill-list{max-height:calc(100dvh - 250px);overflow:auto}
}
@container agent-workspace (max-width: 859.98px) {
  .show-trial .ops-editor{display:none}
  .show-trial .ops-debug-grid.is-preview{display:grid;grid-template-columns:1fr;gap:14px}
  .ops-skills{display:grid;grid-template-columns:1fr}
  .ops-skill-list{max-height:min(46dvh,380px);overflow:auto}
  .ops-skill-list :deep(.el-button){justify-content:flex-start;min-height:44px}
  .ops-heading-actions .el-button{min-width:44px;min-height:44px}
  .ops-page-head{align-items:flex-start}
  .ops-context{flex:1 1 100%;justify-content:space-between}
  .ops-heading-actions{flex-wrap:wrap;gap:2px}
  .ops-heading-actions .el-button{margin:0}
}

</style>
