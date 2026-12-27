import { managementDetail } from './ManagementDetailFixture.mjs'

// Synthetic, local-only admin responses for the same production Vue bundles on Mac and iOS.
export function managementFixture(path) {
  switch (path) {
    case '/api/v1/admin/users/analytics/boards':
      return { trend: [], boards: [] }
    case '/api/v1/bookings/journeys':
      return { list: [], total: 0, counts: { pending: 0, confirmed: 0, executing: 0, revision: 0 } }
    case '/api/v1/finance/wallet/temple':
      return {
        summary: { pendingCents: 0, confirmedCents: 0, recordedPaidCents: 0 },
        total: 0, withdrawalTotal: 0, settlements: [], withdrawals: [], withdrawEnabled: false,
      }
    case '/api/v1/admin/bookings/report':
      return {
        revenueStats: { contractCents: 0, bookingCount: 0, templeCents: 0, masterCents: 0, completedCount: 0 },
        bookingTrend: [], serviceDistribution: [], masterRanking: [],
      }
    case '/api/v1/ai/admin/products':
      return []
    case '/api/v1/ai/admin/provider':
      return {
        provider: 'mock', source: 'platform', revision: 1, baseUrl: '', defaultModel: '', visionModel: '',
        enabledModels: [], hasApiKey: false, writable: false, history: [], thinkingEnabled: false,
        reasoningEffort: 'low', maxOutputTokens: 8192,
      }
    case '/api/v1/ai/admin/quota':
      return {
        policy: {
          revision: 1, freeDaily: 0, pointPrice: 0, reportGift: 0, chatMinute: 1, chartMinute: 1,
          budgetCents: 0, warningPercent: 80, scopeFilter: false, inputRate: 1, outputRate: 1,
        },
        day: 1, costMicros: 0, warning: false, paused: false, models: [], users: [],
      }
    case '/api/v1/ai/admin/agent':
      return {
        revision: 1, activeVersion: 0, draftSaved: true, active: null, tested: false,
        draft: {
          name: '问玄', instruction: '', model: '', maxOutputTokens: 1024, skills: [], evaluation: [],
          topics: [], knowledgeBaseIds: [], blockedTerms: [], platformCapabilities: [],
        },
        liveEnabled: false, persistentRecovery: false, versions: [], audit: [],
        rollout: { versionId: 0, stableVersion: 0, percentage: 0, revision: 1 },
        topicCatalog: [], platformCatalog: [], catalog: [], tools: [],
      }
    case '/api/v1/ai/admin/model-library':
      return { list: [], uses: {}, revision: 1, writable: false, warnings: [], defaultChat: '' }
    case '/yunxiu/api':
      return {
        job: 'owner', rooms: [], halls: [], online: [], maintenance: false,
        version: 1, modelsReady: false, counts: [], totals: [], returns: { total: 0, again: 0 },
      }
  }
  return managementDetail(path)
}
