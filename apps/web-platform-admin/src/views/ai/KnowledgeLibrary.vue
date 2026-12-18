<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { ArrowRight, Document, DocumentAdd, Plus, Refresh, Search, Upload } from '@element-plus/icons-vue'
import client from '@/api/client'
import { modelLibraryApi, modelOptions, type ModelLibrary } from '@/api/modelLibrary'
import { ElMessage, ElMessageBox } from '@/i18n'
import { t as uiText } from '../../../../../packages/localization/language'
import EntityGraph from './EntityGraph.vue'
import KnowledgeWiki from './KnowledgeWiki.vue'

interface Base { id: string; name: string; description: string; enabled: boolean; revision: number }
interface Policy { id: string; baseId: string; source: string; enabled: boolean; revision: number }
interface Doc { id: string; title: string; file_name: string; parse_status: string; policy: Policy }
interface SourceLocator { page?: number; block?: number; slide?: number; sheet?: string; row_start?: number; row_end?: number }
interface Chunk { id: string; content: string; chunk_index: number; source_locators?: SourceLocator[] }
interface Hit {
  id: string; title: string; text: string; source: string; locator: string
  documentId?: string; chunkId?: string; chunkNumber?: number
}
interface SearchResult { hits: Hit[]; rerankStatus?: string; graphStatus?: string }
interface Page<T> { list: T[]; total: number }

const root = '/ai/admin/knowledge-bases'
const statuses: Record<string, string> = {
  completed: '解析完成', pending: '等待处理', processing: '解析中',
  finalizing: '知识整理中', failed: '处理失败', deleting: '删除中',
}
const parsingStatuses = ['pending', 'processing', 'finalizing']
const retrievalStatuses: Record<string, string> = {
  applied: '已重排', failed_fallback: '重排失败，已使用混合检索',
  no_matching_entities: '未找到关联实体', unavailable_fallback: '图谱暂不可用',
}

const library = ref<ModelLibrary>()
const embeddingModel = ref('')
const summaryModel = ref('')
const options = (role: 'embedding' | 'document' | 'rerank') => library.value ? modelOptions(library.value, role) : []

const engine = ref('WeKnora')
const version = ref('')
const bases = ref<Base[]>([])
const selected = ref('')
const baseFilter = ref('')
const base = computed(() => bases.value.find(item => item.id === selected.value))
const visibleBases = computed(() => {
  const filter = baseFilter.value.trim().toLowerCase()
  return bases.value.filter(item => item.name.toLowerCase().includes(filter))
})
const libraryTab = ref('documents')
const docs = ref<Doc[]>([])
const total = ref(0)
const page = ref(1)
const busy = ref(false)
const error = ref('')
const query = ref('')
const retrieval = ref({ candidateCount: 12, resultCount: 5, rerankModel: '', rerankRequired: false, graphEnabled: false })
const result = ref<{ query: string; data: SearchResult }>()

const baseDialog = ref(false)
const baseForm = ref<Base>({ id: '', name: '', description: '', enabled: false, revision: 0 })
const manualDialog = ref(false)
const manual = ref({ title: '', content: '', source: '' })
const uploadDialog = ref(false)
const uploadSource = ref('')
const file = ref<File | null>(null)

const preview = ref(false)
const previewDoc = ref<Doc>()
const citation = ref<Hit>()
const chunks = ref<Chunk[]>([])
const chunkPage = ref(1)
const chunkTotal = ref(0)
let timer: ReturnType<typeof setInterval> | undefined
let documentRequest = 0

async function run(action: () => Promise<void>) {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    await action()
  } catch (cause) {
    error.value = cause instanceof Error ? cause.message : '操作失败，请重试'
  } finally {
    busy.value = false
  }
}

async function loadBases() {
  const data = await client.get<{ list: Base[]; engine?: string; version?: string }>(root)
  bases.value = data.list
  engine.value = data.engine || 'WeKnora'
  version.value = data.version || ''
  if (!bases.value.some(item => item.id === selected.value)) {
    selected.value = bases.value[0]?.id || ''
    page.value = 1
    result.value = undefined
    libraryTab.value = 'documents'
  }
  await loadDocs()
}

async function loadDocs(quiet = false) {
  const request = ++documentRequest
  if (!selected.value) {
    docs.value = []
    total.value = 0
    return
  }
  const kb = selected.value
  const currentPage = page.value
  const data = await client.get<Page<Doc>>(`${root}/${kb}/documents?page=${currentPage}`, { suppressErrorMessage: quiet })
  if (request !== documentRequest || kb !== selected.value || currentPage !== page.value) return
  docs.value = data.list
  total.value = data.total
  const previous = previewDoc.value
  const updated = previous && docs.value.find(doc => doc.id === previous.id)
  if (previous && updated && preview.value) {
    previewDoc.value = updated
    if (previous.parse_status !== 'completed' && updated.parse_status === 'completed') await loadChunks(quiet)
  }
}

async function selectBase(id: string) {
  if (id === selected.value) return
  selected.value = id
  docs.value = []
  total.value = 0
  page.value = 1
  result.value = undefined
  await run(loadDocs)
}

async function loadModels() {
  library.value = await modelLibraryApi.list()
  retrieval.value.rerankModel = library.value.uses.rerank || ''
}

async function editBase(item?: Base) {
  baseForm.value = item ? { ...item } : { id: '', name: '', description: '', enabled: false, revision: 0 }
  baseDialog.value = true
  if (item) return
  if (!library.value) await run(loadModels)
  embeddingModel.value = library.value?.uses.embedding || options('embedding')[0]?.id || ''
  summaryModel.value = library.value?.uses.document || ''
}

async function saveBase() {
  await run(async () => {
    const draft = baseForm.value
    if (draft.id) {
      await client.put(`${root}/${draft.id}`, draft)
    } else {
      const next = await client.post<Base>(root, {
        name: draft.name, description: draft.description,
        embeddingModel: embeddingModel.value, summaryModel: summaryModel.value,
      }, { timeout: 90000 })
      selected.value = next.id
      page.value = 1
      baseFilter.value = ''
      libraryTab.value = 'documents'
    }
    baseDialog.value = false
    result.value = undefined
    await loadBases()
  })
}

async function removeBase(item: Base) {
  const confirmed = await ElMessageBox.confirm(
    uiText('删除知识库会移除全部文档和索引。历史报告保留引用快照。'),
    uiText('删除知识库'),
    { type: 'warning', confirmButtonText: uiText('删除'), cancelButtonText: uiText('取消') },
  ).then(() => true, () => false)
  if (!confirmed) return
  await run(async () => {
    await client.delete(`${root}/${item.id}`)
    baseDialog.value = false
    await loadBases()
  })
}

async function saveManual() {
  await run(async () => {
    await client.post(`${root}/${selected.value}/documents`, manual.value, { timeout: 60000 })
    manualDialog.value = false
    manual.value = { title: '', content: '', source: '' }
    page.value = 1
    await loadDocs()
    ElMessage.success(uiText('资料已提交处理，解析完成后即可审核'))
  })
}

function chooseFile(event: Event) {
  file.value = (event.target as HTMLInputElement).files?.[0] || null
}

async function upload() {
  const selectedFile = file.value
  if (!selectedFile) return
  if (selectedFile.size > 20 * 1024 * 1024) {
    ElMessage.warning(uiText('文件不能超过 20MB'))
    return
  }
  await run(async () => {
    const data = new FormData()
    data.append('file', selectedFile)
    data.append('source', uploadSource.value)
    await client.post(`${root}/${selected.value}/upload`, data, { headers: { 'Content-Type': 'multipart/form-data' }, timeout: 60000 })
    uploadDialog.value = false
    page.value = 1
    await loadDocs()
    ElMessage.success(uiText('文件已上传，等待处理与审核'))
  })
}

async function savePolicy(doc: Doc, updates: Partial<Policy>) {
  await run(async () => {
    await client.put(`${root}/${selected.value}/documents/${doc.id}`, { ...doc.policy, ...updates })
    result.value = undefined
    await loadDocs()
  })
}

async function review(doc: Doc) {
  if (!doc.policy.enabled) {
    const confirmed = await ElMessageBox.confirm(
      uiText('确认原文、出处和使用许可后，绑定此库的智能体可以引用这份资料。'),
      uiText('审核启用'),
      { confirmButtonText: uiText('确认启用'), cancelButtonText: uiText('取消') },
    ).then(() => true, () => false)
    if (!confirmed) return
  }
  await savePolicy(doc, { enabled: !doc.policy.enabled })
}

async function editSource(doc: Doc) {
  const choice = await ElMessageBox.prompt(
    uiText('填写书名、作者、版本或原始来源'), uiText('编辑出处'),
    { inputValue: doc.policy.source, inputValidator: value => Boolean(value?.trim()) || uiText('请填写出处') },
  ).catch(() => undefined)
  if (choice) await savePolicy(doc, { source: choice.value })
}

async function mutate(doc: Doc, action: 'delete' | 'reparse') {
  const confirmed = await ElMessageBox.confirm(
    action === 'delete' ? uiText('删除文档与索引，历史引用快照保留。') : uiText('重新解析后需要再次审核启用。'),
    action === 'delete' ? uiText('删除文档') : uiText('重新解析'),
    { type: 'warning', cancelButtonText: uiText('取消') },
  ).then(() => true, () => false)
  if (!confirmed) return
  await run(async () => {
    const path = `${root}/${selected.value}/documents/${doc.id}`
    if (action === 'delete') {
      await client.delete(path)
      if (docs.value.length === 1 && page.value > 1) page.value -= 1
    } else {
      await client.post(path + '/reparse', {})
    }
    preview.value = false
    result.value = undefined
    await loadDocs()
  })
}

async function loadChunks(quiet = false) {
  const doc = previewDoc.value
  if (!doc) return
  const currentPage = chunkPage.value
  const data = await client.get<Page<Chunk>>(`${root}/${selected.value}/documents/${doc.id}/chunks?page=${currentPage}`, { suppressErrorMessage: quiet })
  if (doc.id !== previewDoc.value?.id || currentPage !== chunkPage.value) return
  chunks.value = data.list || []
  chunkTotal.value = data.total
}

async function showChunks(doc: Doc) {
  error.value = ''
  previewDoc.value = doc
  citation.value = undefined
  chunkPage.value = 1
  chunkTotal.value = 0
  chunks.value = []
  preview.value = true
  if (doc.parse_status === 'completed') await run(loadChunks)
}

async function showCitation(hit: Hit) {
  if (!hit.documentId || !hit.chunkId) return
  previewDoc.value = undefined
  citation.value = hit
  chunks.value = []
  chunkTotal.value = 0
  preview.value = true
  await run(async () => {
    const path = `${root}/${selected.value}/documents/${hit.documentId}/chunks/${hit.chunkId}`
    chunks.value = [await client.get<Chunk>(path)]
  })
}

async function search() {
  const question = query.value.trim()
  if (!question || !base.value?.enabled) return
  await run(async () => {
    result.value = undefined
    const data = await client.post<SearchResult>(`${root}/${selected.value}/search`, {
      query: question,
      retrieval: { ...retrieval.value, rerankRequired: Boolean(retrieval.value.rerankModel && retrieval.value.rerankRequired) },
    }, { timeout: 60000 })
    result.value = { query: question, data }
  })
}

onMounted(() => {
  void run(async () => {
    await loadBases()
    await loadModels()
  })
  timer = setInterval(() => {
    if (!busy.value && libraryTab.value === 'documents' && docs.value.some(doc => parsingStatuses.includes(doc.parse_status))) {
      void loadDocs(true).catch(() => undefined)
    }
  }, 6000)
})
onUnmounted(() => clearInterval(timer))
</script>

<template>
  <section v-loading="busy" class="dfx-card knowledge-workbench" :aria-label='$t("知识库")'>
    <aside class="knowledge-sidebar">
      <div class="sidebar-heading">
        <div>
          <h2>{{ $t('知识库列表') }}</h2>
          <span class="engine-version">{{ engine }} {{ version }}</span>
        </div>
        <el-button :type="base ? undefined : 'primary'" :icon="Plus" :disabled="busy" @click="editBase()">
          {{ $t('新建知识库') }}
        </el-button>
      </div>
      <el-input v-if="bases.length" v-model="baseFilter" :prefix-icon="Search" clearable
        :aria-label='$t("搜索知识库")' :placeholder='$t("搜索知识库")' />
      <ul v-if="visibleBases.length" class="base-list">
        <li v-for="item in visibleBases" :key="item.id">
          <button type="button" class="base-button" :aria-pressed="item.id === selected" :disabled="busy"
            @click="selectBase(item.id)">
            <span class="base-status" :class="{ 'is-enabled': item.enabled }" aria-hidden="true" />
            <span class="base-name">{{ item.name }}</span>
            <span v-if="!item.enabled" class="muted">{{ $t('已停用') }}</span>
          </button>
        </li>
      </ul>
      <p v-else-if="bases.length" class="muted">{{ $t('没有匹配的知识库') }}</p>
    </aside>

    <div class="knowledge-main">
      <el-alert v-if="error" :title="$t(error)" type="error" :closable="false" show-icon />
      <el-button v-if="error && !base" :icon="Refresh" :disabled="busy" @click="run(loadBases)">{{ $t('刷新') }}</el-button>
      <template v-if="base">
        <header class="library-header">
          <div>
            <div class="library-title">
              <h2>{{ base.name }}</h2>
              <el-tag :type="base.enabled ? 'success' : 'info'" effect="plain" size="small">
                {{ $t(base.enabled ? '已启用' : '已停用') }}
              </el-tag>
            </div>
            <p v-if="base.description" class="muted">{{ base.description }}</p>
          </div>
          <div class="workbench-actions">
            <el-button :icon="Refresh" :disabled="busy" @click="run(loadBases)">{{ $t('刷新') }}</el-button>
            <el-button :disabled="busy" @click="editBase(base)">{{ $t('设置') }}</el-button>
          </div>
        </header>

        <el-tabs v-model="libraryTab" :aria-label='$t("知识库工作视图")'>
          <el-tab-pane name="documents" :label='$t("文档")'>
            <div class="workbench-toolbar">
              <span class="muted">{{ total }} {{ $t('份资料') }}</span>
              <div class="workbench-actions">
                <el-button :icon="DocumentAdd" @click="manualDialog = true">{{ $t('添加文本') }}</el-button>
                <el-button type="primary" :icon="Upload" @click="uploadDialog = true">{{ $t('上传文档') }}</el-button>
              </div>
            </div>
            <ul v-if="docs.length" class="document-list">
              <li v-for="doc in docs" :key="doc.id">
                <button type="button" class="document-row" :disabled="busy" @click="showChunks(doc)">
                  <span class="document-name">
                    <el-icon aria-hidden="true"><Document /></el-icon>
                    <span>
                      <strong>{{ doc.title || doc.file_name }}</strong>
                      <small v-if="doc.policy.source">{{ doc.policy.source }}</small>
                    </span>
                  </span>
                  <el-tag size="small" effect="plain" :type="doc.parse_status === 'failed' ? 'danger' : 'info'">
                    {{ $t(statuses[doc.parse_status] || doc.parse_status) }}
                  </el-tag>
                  <el-tag size="small" effect="plain" :type="doc.policy.enabled ? 'success' : doc.parse_status === 'completed' ? 'warning' : 'info'">
                    {{ $t(doc.policy.enabled ? '已审核' : doc.parse_status === 'completed' ? '待审核' : '未启用') }}
                  </el-tag>
                  <el-icon aria-hidden="true"><ArrowRight /></el-icon>
                </button>
              </li>
            </ul>
            <el-empty v-else-if="!busy && !error" :description='$t("上传文档或添加文本，解析完成后即可审核。")' :image-size="78" />
            <el-pagination v-if="total > 20" v-model:current-page="page" :page-size="20" :total="total"
              :pager-count="5" layout="prev, pager, next" @current-change="run(loadDocs)" />
          </el-tab-pane>

          <el-tab-pane name="search" :label='$t("检索验证")'>
            <el-alert v-if="!base.enabled" :title='$t("启用知识库后，可以检索已审核的文档。")' type="info" :closable="false" />
            <form class="search-form" @submit.prevent="search">
              <el-input v-model="query" :placeholder='$t("输入用户可能提出的问题")' maxlength="4000"
                :aria-label='$t("检索问题")' />
              <el-button :icon="Search" type="primary" native-type="submit" :disabled="!base.enabled || !query.trim() || busy">
                {{ $t('检索') }}
              </el-button>
            </form>
            <details class="retrieval-settings">
              <summary>{{ $t('检索设置') }}</summary>
              <el-form label-position="top" class="retrieval-options">
                <el-form-item :label='$t("重排模型")'>
                  <el-select v-model="retrieval.rerankModel" filterable clearable :placeholder='$t("混合检索，不重排")'>
                    <el-option v-for="model in options('rerank')" :key="model.id" :value="model.id" :label="model.name" />
                  </el-select>
                </el-form-item>
                <el-form-item :label='$t("候选数")'>
                  <el-input-number v-model="retrieval.candidateCount" :min="5" :max="40" :precision="0" :value-on-clear="12"
                    :aria-label='$t("候选数")' @change="retrieval.resultCount = Math.min(retrieval.resultCount, retrieval.candidateCount)" />
                </el-form-item>
                <el-form-item :label='$t("引用数")'>
                  <el-input-number v-model="retrieval.resultCount" :min="1" :max="Math.min(10, retrieval.candidateCount)"
                    :precision="0" :value-on-clear="5" :aria-label='$t("引用数")' />
                </el-form-item>
                <el-form-item :label='$t("关联实体")'><el-switch v-model="retrieval.graphEnabled" /></el-form-item>
                <el-form-item v-if="retrieval.rerankModel" :label='$t("重排失败时停止")'>
                  <el-switch v-model="retrieval.rerankRequired" />
                </el-form-item>
              </el-form>
            </details>
            <div v-if="result" aria-live="polite" class="retrieval-results">
              <div class="result-heading">
                <div>
                  <h3>{{ result.query }}</h3>
                  <span class="muted">{{ result.data.hits.length }} {{ $t('处命中') }}</span>
                </div>
                <div class="workbench-actions">
                  <el-tag v-if="result.data.rerankStatus" type="info" effect="plain">
                    {{ $t(retrievalStatuses[result.data.rerankStatus] || result.data.rerankStatus) }}
                  </el-tag>
                  <el-tag v-if="result.data.graphStatus" type="info" effect="plain">
                    {{ $t(result.data.graphStatus === 'applied' ? '已关联实体' : retrievalStatuses[result.data.graphStatus] || result.data.graphStatus) }}
                  </el-tag>
                </div>
              </div>
              <el-empty v-if="!result.data.hits.length" :image-size="70"
                :description='$t("没有命中，请核对审核状态、索引和问题")' />
              <ol v-else class="hit-list">
                <li v-for="(hit, index) in result.data.hits" :key="hit.id" class="knowledge-hit">
                  <div class="hit-heading">
                    <h4>{{ index + 1 }}. {{ hit.title || hit.source }}</h4>
                    <el-button v-if="hit.documentId && hit.chunkId" link type="primary" @click="showCitation(hit)">
                      {{ $t('查看原文分块') }}
                    </el-button>
                  </div>
                  <blockquote>{{ hit.text }}</blockquote>
                  <small class="muted">{{ hit.source }} · {{ hit.chunkNumber ? $t('分块') + ' ' + hit.chunkNumber : hit.locator }}</small>
                </li>
              </ol>
            </div>
          </el-tab-pane>

          <el-tab-pane name="wiki" label="Wiki" lazy>
            <KnowledgeWiki v-if="libraryTab === 'wiki'" :key="base.id" :base-id="base.id" @changed="run(loadBases)" />
          </el-tab-pane>
          <el-tab-pane name="graph" :label='$t("实体图谱")' lazy>
            <EntityGraph v-if="libraryTab === 'graph'" :key="base.id" :base-id="base.id" />
          </el-tab-pane>
        </el-tabs>
      </template>
      <el-empty v-else-if="!busy && !error" :description='$t("创建知识库后导入资料")' :image-size="88" />
    </div>

    <el-dialog v-model="baseDialog" :title='$t(baseForm.id ? "知识库设置" : "新建知识库")'
      width="min(560px, 94vw)" append-to-body @open="error = ''">
      <el-alert v-if="error" :title="$t(error)" type="error" :closable="false" />
      <el-form label-position="top">
        <el-form-item :label='$t("名称")'><el-input v-model="baseForm.name" maxlength="120" /></el-form-item>
        <el-form-item :label='$t("说明")'><el-input v-model="baseForm.description" type="textarea" maxlength="1000" /></el-form-item>
        <template v-if="!baseForm.id">
          <el-form-item :label='$t("Embedding 模型（建库后固定）")'>
            <el-select v-model="embeddingModel" filterable :aria-label='$t("建索引模型")'>
              <el-option v-for="model in options('embedding')" :key="model.id" :label="model.name" :value="model.id" />
            </el-select>
          </el-form-item>
          <el-form-item :label='$t("文档理解与实体抽取模型")'>
            <el-select v-model="summaryModel" filterable clearable :aria-label='$t("文档理解模型")'>
              <el-option v-for="model in options('document')" :key="model.id" :label="model.name" :value="model.id" />
            </el-select>
          </el-form-item>
          <RouterLink v-if="!busy && !options('embedding').length" to="/ai/connections/models">
            {{ $t('去模型库配置建索引模型') }}
          </RouterLink>
        </template>
        <el-form-item v-else :label='$t("允许智能体检索已审核文档")'>
          <el-switch v-model="baseForm.enabled" />
        </el-form-item>
      </el-form>
      <template #footer>
        <div class="dialog-footer">
          <el-button v-if="baseForm.id" type="danger" link :disabled="busy" @click="removeBase(baseForm)">
            {{ $t('删除知识库') }}
          </el-button>
          <div class="workbench-actions">
            <el-button data-quiet-action="cancel" @click="baseDialog = false">{{ $t('取消') }}</el-button>
            <el-button type="primary" :loading="busy" :disabled="!baseForm.name.trim() || (!baseForm.id && !embeddingModel)" @click="saveBase">
              {{ $t('保存') }}
            </el-button>
          </div>
        </div>
      </template>
    </el-dialog>

    <el-dialog v-model="manualDialog" :title='$t("添加文本资料")' width="min(700px, 94vw)" append-to-body @open="error = ''">
      <el-alert v-if="error" :title="$t(error)" type="error" :closable="false" />
      <el-form label-position="top">
        <el-form-item :label='$t("标题")'><el-input v-model="manual.title" maxlength="120" /></el-form-item>
        <el-form-item :label='$t("原文 / Markdown")'><el-input v-model="manual.content" type="textarea" :rows="10" maxlength="60000" /></el-form-item>
        <el-form-item :label='$t("出处（书名、作者、版本或原始来源）")'><el-input v-model="manual.source" maxlength="500" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button data-quiet-action="cancel" @click="manualDialog = false">{{ $t('取消') }}</el-button>
        <el-button type="primary" :loading="busy" :disabled="!manual.title.trim() || !manual.content.trim() || !manual.source.trim()" @click="saveManual">
          {{ $t('提交处理') }}
        </el-button>
      </template>
    </el-dialog>

    <el-dialog v-model="uploadDialog" :title='$t("上传资料")' width="min(560px, 94vw)" append-to-body
      @open="error = ''" @closed="file = null; uploadSource = ''">
      <el-alert v-if="error" :title="$t(error)" type="error" :closable="false" />
      <p>{{ $t('PDF、DOCX、XLSX、CSV、TXT、Markdown；单文件最多 20MB。') }}</p>
      <el-form label-position="top">
        <el-form-item :label='$t("文档")'>
          <input type="file" :aria-label='$t("文档")' accept=".pdf,.docx,.xlsx,.csv,.txt,.md" @change="chooseFile" />
        </el-form-item>
        <el-form-item :label='$t("出处及版本")'><el-input v-model="uploadSource" maxlength="500" /></el-form-item>
      </el-form>
      <template #footer>
        <el-button data-quiet-action="cancel" @click="uploadDialog = false">{{ $t('取消') }}</el-button>
        <el-button type="primary" :loading="busy" :disabled="!file || !uploadSource.trim()" @click="upload">
          {{ $t('上传并解析') }}
        </el-button>
      </template>
    </el-dialog>

    <el-drawer v-model="preview" :title="previewDoc?.title || previewDoc?.file_name || citation?.title || $t('原文分块')"
      size="min(680px, 100vw)" append-to-body>
      <div v-loading="busy" class="preview-body">
        <el-alert v-if="error" :title="$t(error)" type="error" :closable="false" />
        <div class="preview-meta">
          <div class="muted">{{ previewDoc?.policy.source || citation?.source }}</div>
          <el-button v-if="previewDoc" link type="primary" :disabled="busy" @click="editSource(previewDoc)">
            {{ $t('编辑出处') }}
          </el-button>
        </div>
        <el-tag v-if="previewDoc" size="small" :type="previewDoc.parse_status === 'failed' ? 'danger' : 'info'" effect="plain">
          {{ $t(statuses[previewDoc.parse_status] || previewDoc.parse_status) }}
        </el-tag>
        <div v-if="citation" class="citation-label">{{ $t('检索命中') }} · {{ citation.chunkNumber ? $t('分块') + ' ' + citation.chunkNumber : citation.locator }}</div>
        <article v-for="chunk in chunks" :key="chunk.id" class="knowledge-hit">
          <div class="chunk-heading">
            <strong>{{ $t('分块') }} {{ chunk.chunk_index + 1 }}</strong>
            <span v-for="(locator, index) in chunk.source_locators" :key="index" class="muted">
              <template v-if="locator.page">{{ $t('页码') }} {{ locator.page }}</template>
              <template v-if="locator.slide">{{ $t('幻灯片') }} {{ locator.slide }}</template>
              <template v-if="locator.block">{{ $t('段落') }} {{ locator.block }}</template>
              <template v-if="locator.sheet">{{ locator.sheet }}</template>
              <template v-if="locator.row_start">{{ $t('行') }} {{ locator.row_start }}<template v-if="locator.row_end && locator.row_end !== locator.row_start">–{{ locator.row_end }}</template></template>
            </span>
          </div>
          <blockquote>{{ chunk.content }}</blockquote>
        </article>
        <el-empty v-if="!busy && !error && !chunks.length"
          :description='$t("暂无可预览分块，请等待解析完成或重新解析")' :image-size="72">
          <el-button v-if="previewDoc" :icon="Refresh" @click="run(previewDoc.parse_status === 'completed' ? loadChunks : loadDocs)">
            {{ $t('刷新') }}
          </el-button>
        </el-empty>
        <el-pagination v-if="chunkTotal > 20" v-model:current-page="chunkPage" :total="chunkTotal" :page-size="20"
          :pager-count="5" layout="prev, pager, next" @current-change="run(loadChunks)" />
      </div>
      <template v-if="previewDoc" #footer>
        <div class="dialog-footer">
          <el-button type="danger" link :disabled="busy" @click="mutate(previewDoc, 'delete')">{{ $t('删除文档') }}</el-button>
          <div class="workbench-actions">
            <el-button :disabled="busy" @click="mutate(previewDoc, 'reparse')">{{ $t('重新解析') }}</el-button>
            <el-button type="primary" :disabled="busy || (!previewDoc.policy.enabled && (previewDoc.parse_status !== 'completed' || !chunks.length))"
              @click="review(previewDoc)">
              {{ $t(previewDoc.policy.enabled ? '停用' : '审核启用') }}
            </el-button>
          </div>
        </div>
      </template>
    </el-drawer>
  </section>
</template>

<style scoped>
.knowledge-workbench {
  display: grid;
  grid-template-columns: minmax(224px, .9fr) minmax(0, 3fr);
  min-height: 480px;
}
.knowledge-sidebar, .knowledge-main { min-width: 0; padding: 20px; }
.knowledge-sidebar {
  border-inline-end: 1px solid var(--admin-border);
  border-start-start-radius: inherit;
  border-end-start-radius: inherit;
  background: color-mix(in srgb, var(--admin-surface-muted) 34%, var(--admin-surface));
}
.sidebar-heading, .library-header, .library-title, .workbench-toolbar, .workbench-actions,
.result-heading, .hit-heading, .preview-meta, .dialog-footer, .chunk-heading {
  display: flex;
  align-items: center;
  gap: 8px;
  flex-wrap: wrap;
}
.sidebar-heading, .library-header, .workbench-toolbar, .result-heading, .hit-heading,
.preview-meta, .dialog-footer { justify-content: space-between; }
.sidebar-heading { margin-bottom: 14px; align-items: flex-start; }
.sidebar-heading h2, .library-title h2, .result-heading h3, .hit-heading h4 { margin: 0; }
.sidebar-heading h2, .library-title h2 { color: var(--el-text-color-primary); font-size: 18px; }
.engine-version, .muted { color: var(--el-text-color-secondary); font-size: 13px; }
.base-list, .document-list, .hit-list { margin: 0; padding: 0; list-style: none; }
.base-list { margin-top: 10px; max-height: 600px; overflow: auto; scrollbar-gutter: stable; }
.base-button, .document-row {
  width: 100%;
  border: 1px solid transparent;
  background: transparent;
  color: inherit;
  font: inherit;
  text-align: start;
  cursor: pointer;
}
.base-button {
  display: flex;
  align-items: center;
  gap: 8px;
  min-height: 44px;
  padding: 6px 9px;
  border-radius: 8px;
}
.base-button[aria-pressed="true"] { background: var(--el-color-primary-light-9); color: var(--el-color-primary); }
.base-button:focus-visible, .document-row:focus-visible, .retrieval-settings summary:focus-visible {
  outline: 2px solid var(--el-color-primary);
  outline-offset: -2px;
}
.base-status { width: 7px; height: 7px; flex: none; border-radius: 50%; background: var(--el-text-color-secondary); }
.base-status.is-enabled { background: var(--el-color-success); }
.base-name { flex: 1; min-width: 0; overflow-wrap: anywhere; }
.base-button .muted { flex: none; font-size: 12px; }
.library-header { margin-bottom: 16px; }
.library-header p { margin: 6px 0 0; overflow-wrap: anywhere; }
.library-title h2, .result-heading h3, .hit-heading h4 { overflow-wrap: anywhere; }
.workbench-toolbar { margin: 4px 0 12px; }
.workbench-actions :deep(.el-button + .el-button) { margin-left: 0; }
.document-list { border-top: 1px solid var(--el-border-color-light); }
.document-row {
  display: grid;
  grid-template-columns: minmax(0, 1fr) auto auto 18px;
  align-items: center;
  gap: 12px;
  min-height: 62px;
  padding: 8px 4px;
  border-bottom: 1px solid var(--el-border-color-light);
}
.document-name { display: flex; align-items: flex-start; gap: 8px; min-width: 0; }
.document-name .el-icon { margin-top: 3px; flex: none; color: var(--el-text-color-secondary); }
.document-name > span { min-width: 0; overflow-wrap: anywhere; }
.document-name small { display: block; margin-top: 3px; color: var(--el-text-color-secondary); }
.search-form { display: flex; gap: 8px; margin-top: 4px; }
.search-form .el-input { flex: 1; min-width: 0; }
.retrieval-settings { margin-top: 12px; }
.retrieval-settings summary { width: fit-content; padding: 5px 4px; cursor: pointer; color: var(--el-text-color-secondary); }
.retrieval-options { display: flex; flex-wrap: wrap; gap: 0 14px; margin-top: 8px; }
.retrieval-options .el-select { width: min(220px, 100%); min-width: 150px; }
.retrieval-results { margin-top: 20px; }
.knowledge-hit { margin-top: 12px; padding: 14px; border-radius: 8px; background: var(--admin-surface-muted); overflow-wrap: anywhere; }
.knowledge-hit blockquote { margin: 8px 0; white-space: pre-wrap; line-height: 1.7; }
.preview-body { min-height: 70px; }
.preview-meta { margin-bottom: 10px; overflow-wrap: anywhere; }
.citation-label { margin-top: 10px; color: var(--el-color-primary); font-weight: 600; }
.dialog-footer > .workbench-actions { margin-inline-start: auto; }
.el-alert, .el-pagination { margin-block: 12px; }
:deep(.el-tabs__content) { min-width: 0; }
@media (max-width: 1050px) {
  .knowledge-workbench { grid-template-columns: minmax(200px, 1fr) minmax(0, 3fr); }
  .knowledge-sidebar, .knowledge-main { padding: 16px; }
}
@media (max-width: 767px) {
  .knowledge-workbench { grid-template-columns: minmax(0, 1fr); }
  .knowledge-sidebar { border-inline-end: 0; border-bottom: 1px solid var(--admin-border); border-start-end-radius: inherit; border-end-start-radius: 0; }
  .base-list { max-height: 136px; }
  .document-row { grid-template-columns: auto auto minmax(0, 1fr) 18px; gap: 6px; padding-block: 10px; }
  .document-name { grid-column: 1 / -1; }
  .document-row > .el-icon { grid-column: 4; }
}
</style>
