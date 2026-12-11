import { expect, test, type Page } from '@playwright/test'
import type { AgentConfig, AgentWorkspace, EvaluationRun } from '../../apps/web-platform-admin/src/api/agentOperations'
import { fulfillPlatformAdminAccess, seedPlatformAdmin } from '../fixtures/platform-admin-access'

test('Harness shows clarification fields, observed retrieval and a reusable evaluation case', async ({ page }) => {
  const identity = await seedPlatformAdmin(page, 'platform_super', '试跑验收')
  const skills = [
    { code: 'general', name: '日常问事', inputSchema: { fields: [] } },
    { code: 'bazi', name: '八字', inputSchema: { fields: [{ key: 'birthDate', label: '出生日期', type: 'date', required: true }] } },
  ]
  const workspace = {
    runtimeMode: 'harness', revision: 3, draftSaved: true, tested: false, liveEnabled: true, activeVersion: 1,
    draft: { name: '问事助手', instruction: '测试执行', model: 'fixture-chat', maxOutputTokens: 8192, skills: skills.map(skill => ({ code: skill.code, enabled: true, useTool: false, prompt: '' })), evaluation: [] },
    catalog: skills, versions: [], audit: [], rollout: { versionId: 1, stableVersion: 1, percentage: 100, revision: 1 },
  }
  const posts: unknown[] = []
  const event = { stage: 'tool_completed', label: '工具已返回', at: '2026-12-04T01:00:00.430Z', server: 'local', tool: 'search_knowledge', latencyMs: 312 }
  await page.route('**/api/v1/**', async route => {
    if (await fulfillPlatformAdminAccess(route, identity)) return
    const request = route.request()
    const path = new URL(request.url()).pathname
    let data: unknown = { list: [] }
    if (path.endsWith('/ai/admin/agent')) {
      if (request.method() === 'PUT') {
        workspace.draft = request.postDataJSON().config
        workspace.revision++
      }
      data = workspace
    }
    if (/\/ai\/admin\/agent\/debug(?:\/fixture-\d+)?$/.test(path)) {
      if (request.method() === 'POST') posts.push(request.postDataJSON())
      const baseRun = { id: `fixture-${posts.length}`, revision: 3, kind: 'harness', skillCode: 'general', model: 'fixture-chat', status: 'completed', startedAt: '2026-12-04T01:00:00Z', latencyMs: 580, modelAttempts: 2, toolAttempts: 1, promptTokens: 30, completionTokens: 14, error: '' }
      data = posts.length === 1
        ? { ...baseRun, events: [], clarification: '请补充出生日期。', clarificationSkillCode: 'bazi', clarificationFields: skills[1].inputSchema.fields }
        : { ...baseRun, events: [event], result: '请参考测试文献[资料1]。', context: { window: 32768, estimatedInputTokens: 300, reservedTokens: 4096, outputBudget: 8192, droppedMessages: 0 }, knowledge: { searches: [{ mode: 'weknora-hybrid', hitCount: 1, rerankStatus: 'failed_fallback' }], citations: [{ citation: 1, title: '测试文献', locator: '第一章', source: '测试版' }] } }
    }
    await route.fulfill({ json: { code: 0, data } })
  })

  const question = '用合成资料说明八字入门概念。'
  await page.goto('/ai/debug')
  const questionInput = page.getByRole('textbox', { name: '测试问题', exact: true })
  await expect(questionInput).toHaveValue(/\S/)
  await questionInput.fill(question)
  await expect(questionInput).toHaveValue(question)
  await page.getByRole('button', { name: '开始调试', exact: true }).click()
  await expect(page.getByText('请补充出生日期。', { exact: true })).toBeVisible()
  expect(posts[0]).toMatchObject({ question })
  const skill = page.getByRole('combobox', { name: '调试技能', exact: true })
  await skill.press('Enter')
  await page.getByRole('option', { name: '八字', exact: true }).click()
  await expect(page.getByRole('button', { name: '补充后重试', exact: true })).toHaveCount(0)
  await skill.press('Enter')
  await page.getByRole('option', { name: '日常问事', exact: true }).click()
  await page.getByLabel('出生日期', { exact: true }).fill('1990-01-02')
  await page.getByRole('button', { name: '补充后重试', exact: true }).click()
  await expect(page.getByText('请参考测试文献[资料1]。', { exact: true })).toBeVisible()
  expect(posts[1]).toMatchObject({ revision: 3, kind: 'harness', skillCode: 'general', question, inputs: { birthDate: '1990-01-02' } })

  await page.getByRole('tab', { name: '执行轨迹 · 1', exact: true }).click()
  await expect(page.getByText('312 ms', { exact: true })).toBeVisible()
  await expect(page.getByText('32768', { exact: true })).toBeVisible()
  await page.getByRole('tab', { name: '知识命中 · 1', exact: true }).click()
  await expect(page.getByText('[资料1] 测试文献', { exact: true })).toBeVisible()
  await expect(page.getByText('重排失败，已回退', { exact: true })).toBeVisible()

  await page.getByRole('button', { name: '加入评测集', exact: true }).click()
  await page.getByRole('dialog', { name: '加入评测集' }).getByRole('button', { name: '加入评测集', exact: true }).click()
  await expect(page).toHaveURL(/\/ai\/evaluations$/)
  await expect(page.getByRole('textbox', { name: '评测问题', exact: true })).toHaveValue(question)
  await page.getByRole('button', { name: '保存草稿', exact: true }).click()
  await expect(page.getByText('待添加正常回答用例 · 八字', { exact: true })).toBeVisible()
  await expect(page.getByRole('button', { name: '运行评测集', exact: true })).toBeDisabled()
  await page.getByRole('button', { name: '在调试台打开', exact: true }).click()
  await expect(page).toHaveURL(/\/ai\/debug$/)
  await expect(page.getByRole('textbox', { name: '测试问题', exact: true })).toHaveValue(question)
  const inputs = page.getByRole('textbox', { name: '评测用例资料', exact: true })
  await expect(inputs).toHaveValue('{\n  "birthDate": "1990-01-02"\n}')
  await inputs.fill('[]')
  await expect(page.getByRole('button', { name: '开始调试', exact: true })).toBeDisabled()
  await inputs.fill('{"confirmed": true}')
  await expect(page.getByRole('button', { name: '开始调试', exact: true })).toBeEnabled()
  await expect(page.getByRole('button', { name: '使用资料表单', exact: true })).toHaveCount(0)
})

const appointmentExample = '杭州明天下午有可预约的祈福场次吗？'
const appointmentCapability = {
  code: 'temple_service', name: '寺院预约', description: '查寺院已开放的服务，指定日期时核对真实可约场次。',
  toolName: 'lookup_platform_catalog', destination: '/c/temples/:templeId/booking', example: appointmentExample,
}
const platformCatalog = [
  { code: 'temple', name: '寺院查找', destination: '/c/temples/:id' },
  appointmentCapability,
  { code: 'master', name: '师傅咨询', destination: '/c/masters/:id' },
  { code: 'product', name: '商城商品', destination: '/c/shop/:id' },
  { code: 'diy_design', name: '公开 DIY 作品', destination: '/c/diy/:id' },
  { code: 'diy_editor', name: 'DIY 手串搭配', destination: '/c/diy/editor' },
  { code: 'topic', name: '专题报告', destination: '/c/ai/topics/:id' },
].map(item => ({ toolName: appointmentCapability.toolName, description: '', example: '', ...item }))
const appointmentGuidance = '先确认城市和日期，再查询公开场次。'
const recommendation = {
  kind: 'temple_service', id: 'T001:S001', title: '合成祈福场次', detail: '合成寺院 · 14:00–15:00',
  templeId: 'T001', serviceCode: 'S001', date: '2026-12-07', slotCode: 'PM_FIXTURE',
}

async function capabilityFixture(page: Page, source: 'empty' | 'inherited' | 'legacy' = 'empty') {
  const identity = await seedPlatformAdmin(page, 'platform_super', '平台能力验收')
  const draft: AgentConfig = {
    name: '问事助手', instruction: '使用合成资料完成流程验收', model: 'fixture-chat', maxOutputTokens: 8192,
    skills: [{ code: 'general', enabled: true, useTool: false, prompt: '' }],
    evaluation: [{ id: 'appointment', name: '预约咨询', skillCode: 'general', question: appointmentExample, inputs: {}, minChars: 20, contains: [], excludes: [], expectInvalid: false }],
    ...(source !== 'legacy' && { platformCapabilities: source === 'inherited' ? null : [] }),
  }
  const workspace: AgentWorkspace = {
    runtimeMode: 'harness', revision: 3, draftSaved: true, tested: false, liveEnabled: true, activeVersion: 1,
    persistentRecovery: false, draft, active: structuredClone(draft),
    catalog: [{ code: 'general', name: '日常问事', version: 'fixture', description: '', inputSchema: { fields: [] }, toolName: '', toolAvailable: false, einoSupported: true }],
    ...(source !== 'legacy' && { platformCatalog }),
    versions: [{ id: 1, actor: 'fixture', note: '原稳定版', createdAt: '2026-12-06T00:00:00Z' }], audit: [],
    rollout: { versionId: 1, stableVersion: 1, percentage: 100, revision: 1 },
  }
  const versions = new Map([[1, structuredClone(draft)]])
  const saved: { revision: number; config: AgentConfig }[] = []
  const tested: number[] = []
  const published: { revision: number; note: string }[] = []
  const debug: unknown[] = []
  const unknownWrites: string[] = []
  let evaluation: EvaluationRun | undefined
  let evaluationPolls = 0
  // Keep capability operations in the browser fixture. No application backend is contacted.
  await page.route('**/api/v1/**', async route => {
    if (await fulfillPlatformAdminAccess(route, identity)) return
    const request = route.request()
    const path = new URL(request.url()).pathname
    const method = request.method()
    let data: unknown = { list: [] }
    if (path === '/api/v1/ai/admin/agent' && method === 'GET') data = workspace
    else if (path === '/api/v1/ai/admin/agent' && method === 'PUT') {
      const change = request.postDataJSON()
      saved.push(change)
      workspace.draft = structuredClone(change.config)
      workspace.tested = false
      workspace.revision++
      data = null
    } else if ((path === '/api/v1/ai/admin/agent/debug' && method === 'POST') || path === '/api/v1/ai/admin/agent/debug/appointment-run') {
      if (method === 'POST') debug.push(request.postDataJSON())
      data = {
        id: 'appointment-run', revision: workspace.revision, providerRevision: 1, kind: 'harness', skillCode: 'general',
        model: 'fixture-chat', status: 'completed', startedAt: '2026-12-06T00:00:00Z', result: '查询到了这一场次。',
        events: [{ stage: 'tool_completed', label: '工具已返回', at: '2026-12-06T00:00:00.300Z', server: 'local', tool: 'lookup_platform_catalog' }],
        error: '', clarification: '', modelAttempts: 1, toolAttempts: 1, promptTokens: 30, completionTokens: 14,
        recommendations: [recommendation],
      }
    } else if (path === '/api/v1/ai/admin/agent/evaluations' && method === 'POST') {
      tested.push(request.postDataJSON().revision)
      evaluationPolls = 0
      evaluation = {
        id: `eval-${workspace.revision}`, revision: workspace.revision, providerRevision: 1, engine: 'harness', status: 'running',
        total: 1, startedAt: '2026-12-06T00:00:00Z', error: '',
        results: [],
      }
      workspace.tested = false
      data = evaluation
    } else if (path === '/api/v1/ai/admin/agent/evaluations') data = { list: evaluation ? [evaluation] : [] }
    else if (evaluation && path === `/api/v1/ai/admin/agent/evaluations/${evaluation.id}`) {
      if (++evaluationPolls === 2) {
        evaluation.status = 'passed'
        evaluation.results = [{ id: 'appointment', name: '预约咨询', skillCode: 'general', passed: true, latencyMs: 330, checks: [] }]
        workspace.tested = true
      }
      data = evaluation
    } else if (path === '/api/v1/ai/admin/agent/publish') {
      const requestBody = request.postDataJSON()
      published.push(requestBody)
      const id = workspace.activeVersion + 1
      workspace.versions.unshift({ id, actor: 'fixture', note: requestBody.note, createdAt: '2026-12-06T00:00:00Z' })
      workspace.active = structuredClone(workspace.draft)
      workspace.activeVersion = id
      workspace.tested = false
      workspace.revision++
      workspace.rollout = { ...workspace.rollout, versionId: id, percentage: 0, revision: workspace.rollout.revision + 1 }
      versions.set(id, structuredClone(workspace.draft))
      data = { version: id }
    } else if (path.startsWith('/api/v1/ai/admin/agent/versions/')) {
      const id = Number(path.split('/').at(-1))
      data = { version: workspace.versions.find(item => item.id === id), config: versions.get(id) }
    } else if (method !== 'GET') unknownWrites.push(`${method} ${path}`)
    await route.fulfill({ json: { code: 0, data } })
  })
  return { saved, tested, published, debug, unknownWrites }
}

async function openAppointmentCapability(page: Page) {
  await page.goto('/ai/tools')
  await page.getByRole('tab', { name: '平台业务能力', exact: true }).click()
  await expect(page.getByRole('region', { name: '调试预览', exact: true })).toHaveCount(0)
  await page.getByRole('button', { name: appointmentCapability.name, exact: true }).click()
  await expect(page.getByRole('heading', { name: appointmentCapability.name, exact: true })).toBeVisible()
}

async function publishCapabilityDraft(page: Page, note: string) {
  await page.goto('/ai/releases')
  await expect(page.getByRole('row').filter({ hasText: '原稳定版' })).toContainText('线上')
  await page.getByRole('button', { name: '运行评测集', exact: true }).click()
  await expect(page.getByRole('status').filter({ hasText: '本次评测 · 执行中 · 0/1' })).toBeVisible()
  await expect(page).toHaveURL(/\/ai\/releases$/)
  await page.getByRole('button', { name: '发布当前草稿', exact: true }).click()
  const dialog = page.getByRole('dialog', { name: '发布智能体配置', exact: true })
  await dialog.getByPlaceholder('说明本次调整内容').fill(note)
  await dialog.getByRole('button', { name: '确认发布', exact: true }).click()
  await expect(page.getByRole('row').filter({ hasText: note })).toContainText('候选版本')
  await expect(page.getByRole('button', { name: '10%', exact: true })).toBeEnabled()
  await expect(page.getByRole('button', { name: '运行评测集', exact: true })).toHaveCount(0)
}

async function confirmReleasedCapability(page: Page, id: number, note: string, status: string) {
  await page.getByRole('row').filter({ hasText: note }).getByRole('button', { name: '查看配置', exact: true }).click()
  const dialog = page.getByRole('dialog', { name: `版本 v${id} · 已发布配置`, exact: true })
  const section = dialog.getByRole('region', { name: '已发布的平台业务能力', exact: true })
  await expect(section.getByText(appointmentCapability.name, { exact: true })).toBeVisible()
  await expect(section.getByText(status, { exact: true })).toBeVisible()
  await expect(section.getByText(appointmentGuidance, { exact: true })).toBeVisible()
  await page.keyboard.press('Escape')
  await expect(dialog).toBeHidden()
}

test('registers a platform capability, previews a verified appointment and freezes different published policies', async ({ page }) => {
  const calls = await capabilityFixture(page)
  await openAppointmentCapability(page)
  await page.getByRole('button', { name: '登记能力', exact: true }).click()
  const enabled = page.getByRole('switch', { name: '启用此能力', exact: true })
  await expect(enabled).toBeChecked()
  await page.getByRole('textbox', { name: '用途说明', exact: true }).fill(appointmentGuidance)
  await page.getByRole('button', { name: '保存草稿', exact: true }).click()
  const example = page.getByRole('button', { name: '用示例调试', exact: true })
  await expect(example).toBeEnabled()
  expect(calls.saved[0]).toMatchObject({ revision: 3, config: { platformCapabilities: [{ code: 'temple_service', enabled: true, guidance: appointmentGuidance }] } })

  await example.click()
  await expect(page).toHaveURL(/\/ai\/debug$/)
  await expect(page.getByRole('textbox', { name: '测试问题', exact: true })).toHaveValue(appointmentExample)
  await page.getByRole('button', { name: '开始调试', exact: true }).click()
  const resultTab = page.getByRole('tab', { name: /^推荐结果/ })
  await expect(resultTab).toHaveAttribute('aria-selected', 'true')
  const results = page.getByRole('list', { name: '推荐结果', exact: true })
  await expect(results.getByText(recommendation.title, { exact: true })).toBeVisible()
  await expect(results).toContainText(recommendation.date)
  await expect(results).toContainText(recommendation.slotCode)
  await expect(results.getByRole('link')).toHaveCount(0)
  expect(calls.debug).toEqual([{ revision: 4, kind: 'harness', skillCode: 'general', question: appointmentExample, inputs: {} }])

  await publishCapabilityDraft(page, '启用预约目录的候选版')
  await expect(page.getByRole('region', { name: '智能体状态' })).toContainText('v1')
  await confirmReleasedCapability(page, 2, '启用预约目录的候选版', '已启用')
  await openAppointmentCapability(page)
  await expect(enabled).toBeChecked()
  await enabled.press('Enter')
  await expect(enabled).not.toBeChecked()
  await page.getByRole('button', { name: '保存草稿', exact: true }).click()
  await expect(page.getByRole('button', { name: '保存草稿', exact: true })).toHaveCount(0)
  expect(calls.saved[1]).toMatchObject({ revision: 5, config: { platformCapabilities: [{ code: 'temple_service', enabled: false, guidance: appointmentGuidance }] } })

  await publishCapabilityDraft(page, '停用预约目录的候选版')
  await confirmReleasedCapability(page, 3, '停用预约目录的候选版', '已停用')
  await confirmReleasedCapability(page, 2, '启用预约目录的候选版', '已启用')
  expect(calls.tested).toEqual([4, 6])
  expect(calls.published).toEqual([{ revision: 4, note: '启用预约目录的候选版' }, { revision: 6, note: '停用预约目录的候选版' }])
  expect(calls.unknownWrites).toEqual([])
})

test('first registration with inherited defaults keeps all seven existing capabilities', async ({ page }) => {
  const calls = await capabilityFixture(page, 'inherited')
  await openAppointmentCapability(page)
  await expect(page.getByText('沿用旧设置', { exact: true })).toHaveCount(2)
  await page.getByRole('button', { name: '登记能力', exact: true }).click()
  await page.getByRole('textbox', { name: '用途说明', exact: true }).fill(appointmentGuidance)
  await page.getByRole('button', { name: '保存草稿', exact: true }).click()
  await expect(page.getByRole('button', { name: '保存草稿', exact: true })).toHaveCount(0)
  expect(calls.saved[0].config.platformCapabilities).toEqual(platformCatalog.map(({ code }) => ({
    code, enabled: true, ...(code === appointmentCapability.code && { guidance: appointmentGuidance }),
  })))
  await page.goto('/ai/releases')
  await page.getByRole('row').filter({ hasText: '原稳定版' }).getByRole('button', { name: '查看配置', exact: true }).click()
  await expect(page.getByRole('region', { name: '已发布的平台业务能力', exact: true })).toContainText('沿用旧设置')
})

test('legacy workspace can use existing tools and saves without inventing platform policies', async ({ page }) => {
  const calls = await capabilityFixture(page, 'legacy')
  await page.goto('/ai/tools')
  await page.getByRole('tab', { name: '平台业务能力', exact: true }).click()
  await expect(page.getByText('当前后端尚未提供平台业务能力目录', { exact: true })).toBeVisible()
  await expect(page.getByRole('button', { name: '登记能力', exact: true })).toHaveCount(0)
  await page.goto('/ai/agent')
  await page.getByLabel('智能体名称', { exact: true }).fill('仍可使用旧后端')
  await page.getByRole('button', { name: '保存草稿', exact: true }).click()
  await expect(page.getByRole('link', { name: '前往发布', exact: true })).toBeVisible()
  expect(calls.saved[0].config.name).toBe('仍可使用旧后端')
  expect(calls.saved[0].config).not.toHaveProperty('platformCapabilities')
  expect(calls.unknownWrites).toEqual([])
})
