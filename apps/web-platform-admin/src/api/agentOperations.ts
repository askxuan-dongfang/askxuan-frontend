import client, { type RequestConfig } from './client'

export interface SkillPolicy { code: string; enabled: boolean; prompt: string; useTool: boolean }
export interface RetrievalPolicy {candidateCount:number;resultCount:number;rerankModel:string;rerankRequired:boolean;graphEnabled:boolean}
export interface TopicPolicy {
  code: string
  knowledgeBaseIds: string[]
  skillCodes: string[]
  toolCodes: string[]
  requiredFields: string[]
  additionalFields: { key: string; label: string; required: boolean }[]
  chapters: string[]
}
export interface ReportTopic { code: string; title: string; chapters: string[]; requiredToolCodes: string[] }
export interface PlatformCapabilityPolicy { code: string; enabled: boolean; guidance?: string }
export interface PlatformCapabilityInfo {
  code: string; name: string; description: string; toolName: string; destination: string; example: string
}
export interface PlatformRecommendation {
  kind: string; id: string; title: string; detail: string
  templeId?: string; serviceCode?: string; date?: string; slotCode?: string
  diy?: { wristSizeMm: number; materialIds: number[]; cordId: number; estimateCents: number; budgetCents?: number }
}
export interface AgentConfig {
  conversationPolicy?: string
  blockedTerms?: string[]
  webSearchEnabled?: boolean; retrieval?:RetrievalPolicy; knowledgeBaseIds?:string[]; knowledgeEnabled?:boolean; memoryEnabled?:boolean; name: string; instruction: string; model: string; maxOutputTokens: number; skills: SkillPolicy[]; topics?: TopicPolicy[]; platformCapabilities?: PlatformCapabilityPolicy[] | null; evaluation: EvaluationCase[] }
export interface InputField { key: string; label?: string; type: string; required?: boolean; min?: number; max?: number; helpText?: string; defaultValue?: string; validation?: string; visibleWhen?: { key: string; value: string }; requiredWhen?: { key: string; value: string }; options?: { value: string; label?: string }[] }
export interface SkillInfo { defaultPrompt?: string; sourceStatus?: string; sourceRef?: string; toolServer?: string; code: string; name: string; version: string; description: string; inputSchema: { fields?: InputField[] }; toolName: string; toolAvailable: boolean; einoSupported: boolean }
export interface AgentVersion { id: number; actor: string; note: string; createdAt: string }
export interface AgentWorkspace {
  runtimeMode?: 'harness' | 'classic';
  revision: number; draftSaved: boolean; activeVersion: number; draft: AgentConfig; catalog: SkillInfo[]; active: AgentConfig | null
  topicCatalog?: ReportTopic[]
  platformCatalog?: PlatformCapabilityInfo[]
  versions: AgentVersion[]; audit: { id: number; action: string; versionId: number; actor: string; note: string; createdAt: string }[]
  tested: boolean; liveEnabled: boolean; persistentRecovery: boolean; rollout: { versionId: number; stableVersion: number; percentage: number; revision: number }
}
export interface AgentIssue {
  id: number
  runId: number
  debugId: string
  skillCode: string
  category: string
  note: string
  status: 'open' | 'resolved'
  resolution: string
  createdAt: string
}
export interface DebugRun {
  source?: 'preview' | 'live' | 'saved'
  liveVersion?: number
  summary?: string
  sections?: string[]
  chartTitles?: string[]
  id: string; actor: string; revision: number; providerRevision: number; kind: string; skillCode: string; model: string; status: string
  result: string; clarification: string; interruptId: string; error: string; startedAt: string
  events: { stage: string; label: string; at: string; server?: string; tool?: string; latencyMs?: number }[]
  modelAttempts: number; toolAttempts: number
  promptTokens: number | null; completionTokens: number | null
  latencyMs?: number
  context?: { window: number; outputBudget: number; estimatedInputTokens: number; reservedTokens: number; droppedMessages: number }
  knowledge?: {
    searches: { mode: string; hitCount: number; failed?: boolean; rerankStatus?: string; graphStatus?: string }[]
    citations: { citation: number; title: string; source: string; locator: string }[]
  }
  clarificationSkillCode?: string
  clarificationFields?: InputField[]
  recommendations?: PlatformRecommendation[]
}
export interface ProductionRun { id: number; runNo: string; skillCode: string; skillVersion: string; model: string; status: string; stage: string; startedAt: string; latencyMs: number; promptTokens: number; completionTokens: number; costMicros: number }
export interface ToolTrace { name: string; status: string; latencyMs: number; createdAt: string }
export interface EvaluationCase { id: string; name: string; skillCode: string; question: string; inputs: Record<string, unknown>; minChars: number; contains: string[]; excludes: string[]; expectInvalid: boolean }
export interface EvaluationRun {
  preview?: boolean
  engine?: string; id: string; revision: number; providerRevision: number; status: string; total: number; startedAt: string; error: string; results: { id: string; name: string; skillCode: string; passed: boolean; checks: string[]; latencyMs: number }[] }
const base = '/ai/admin/agent'
export const agentOperationsApi = {
  version: (id: number) => client.get<{ version: AgentVersion; config: AgentConfig }>(`${base}/versions/${id}`),
  startEvaluation: (revision: number, preview?: AgentConfig) => client.post<EvaluationRun>(`${base}/evaluations`, { revision, preview }),
  evaluation: (id: string) => client.get<EvaluationRun>(`${base}/evaluations/${encodeURIComponent(id)}`),
  evaluations: () => client.get<{ list: EvaluationRun[] }>(`${base}/evaluations`),
  workspace: (config?: RequestConfig) => client.get<AgentWorkspace>(base, config),
  save: (revision: number, config: AgentConfig) => client.put(base, { revision, config }),
  rollback: (revision: number, version: number, note: string) => client.post(`${base}/rollback`, { revision, version, note }),
  issues: (status: string, page: number) => client.get<{list: AgentIssue[]; hasMore: boolean}>(`${base}/feedback`, {params: {status, page}}),
  fileIssue: (debugId: string, category: string, note: string) => client.post(`${base}/feedback`, {debugId, category, note}),
  reviewIssue: (id: number, status: string, resolution: string) => client.put(`${base}/feedback/${id}`, {status, resolution}),
  start: (data: { preview?: AgentConfig; useLive?: boolean; image?: string; revision: number; kind: string; skillCode: string; question: string; inputs: Record<string, unknown> }) => client.post<DebugRun>(`${base}/debug`, data),
  debug: (id: string) => client.get<DebugRun>(`${base}/debug/${encodeURIComponent(id)}`),
  resume: (id: string, interruptId: string, inputs: Record<string, unknown>) => client.post(`${base}/debug/${encodeURIComponent(id)}/resume`, { interruptId, inputs }),
  cancel: (id: string) => client.post(`${base}/debug/${encodeURIComponent(id)}/cancel`),
  debugList: () => client.get<{ list: DebugRun[] }>(`${base}/debug`),
  runs: (page: number, status: string) => client.get<{ list: ProductionRun[]; hasMore: boolean; page: number }>(`${base}/runs`, { params: { page, status } }),
  tools: (id: number) => client.get<{ list: ToolTrace[] }>(`${base}/runs/${id}/tools`),
  models: () => client.get<{ list: { id: string; name: string }[] }>('/ai/models'),
}
