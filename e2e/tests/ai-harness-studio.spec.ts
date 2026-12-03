import { expect, test } from '@playwright/test'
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
  await page.getByRole('textbox', { name: '测试问题', exact: true }).fill(question)
  await page.getByRole('button', { name: '开始调试', exact: true }).click()
  await expect(page.getByText('请补充出生日期。', { exact: true })).toBeVisible()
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
