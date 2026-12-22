import { test, expect, type Page } from '@playwright/test'
const entry = '/admin/marketing/garden'
async function open(page: Page, width = 1440, staff = false) {
  await page.setViewportSize({ width, height: 860 })
  await page.addInitScript((staff) => {
    const id = staff ? 9902 : 9901
    const claim = {
      userId: id,
      roles: [staff ? 'platform_service' : 'platform_super'],
      clientId: 'platform-admin',
      exp: 4e9,
    }
    localStorage.setItem(
      'df_platform_admin_token',
      'e30.' + btoa(JSON.stringify(claim)) + '.' + (staff ? 'staff' : 'demo'),
    )
    localStorage.setItem('df_platform_admin_user', JSON.stringify({ userId: id, nickname: '运营演示' }))
  }, staff)
  await page.goto(entry)
  await expect(page.getByRole('navigation', { name: '十方管理' })).toBeVisible()
}
for (const width of [320, 390, 1024, 1440])
  test('ten directions: tasks, location and mobile state ' + width, async ({ page }) => {
    await open(page, width)
    const nav = page.getByRole('navigation', { name: '十方管理' })
    await expect(nav.getByRole('button')).toHaveCount(8)
    await expect(page.locator('.sf-lead')).toContainText('待审心愿')
    const errors: string[] = []
    page.on('pageerror', (e) => errors.push(e.message))
    for (const group of [
      '场地与造像',
      '祈福与供奉',
      '商品与订单',
      '活动与修行',
      'AI 与语音',
      '内容与治理',
      '基础配置',
      '运营概览',
    ]) {
      await nav.getByRole('button', { name: group, exact: true }).click()
      await expect(nav.getByRole('button', { name: group, exact: true })).toHaveAttribute('aria-current', 'page')
      const sub = page.getByRole('navigation', { name: '当前工作' })
      for (const button of await sub.getByRole('button').all()) {
        await button.click()
        await expect(button).toHaveAttribute('aria-pressed', 'true')
        await expect(page.locator('.sf-console [role=alert]')).toHaveCount(0)
        expect(await page.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBeLessThanOrEqual(1)
      }
    }
    expect(errors).toEqual([])
  })
test('catalog draft, preview, publish, restore and per-room queue', async ({ page }) => {
  await open(page)
  const go = (name: string) => page.getByRole('button', { name, exact: true }).first().click()
  await go('场地与造像')
  await expect(page.locator('.sf-line')).toHaveCount(7)
  await go('寺院与场地')
  await expect(page.locator('.sf-line')).toHaveCount(12)
  await go('殿堂')
  await expect(page.locator('.sf-line')).toHaveCount(22)
  await go('3D 资源')
  await go('预览')
  await expect(page.locator('.sf-viewer canvas')).toBeVisible()
  await expect(page.getByText('正在载入模型…')).not.toBeVisible()
  await page.keyboard.press('Escape')
  await go('国家与地区')
  await go('新增国家与地区')
  const modal = page.getByRole('dialog')
  await modal.getByLabel('名称', { exact: true }).fill('测试地区')
  await modal.getByLabel('国家或地区', { exact: true }).fill('示例')
  await go('保存草稿')
  await expect(page.getByText('有未发布草稿')).toBeVisible()
  await page.reload()
  await go('发布变更')
  await page.locator('.el-message-box input').fill('仅在本机测试')
  await page.locator('.el-message-box').getByRole('button', { name: '确认', exact: true }).click()
  await expect(page.locator('main')).toContainText('已发布 v2')
  await go('基础配置')
  await go('发布与回退')
  await go('恢复为草稿')
  await page.locator('.el-message-box').getByRole('button', { name: '确认', exact: true }).click()
  await expect(page.getByText('有未发布草稿')).toBeVisible()
  await go('内容与治理')
  await go('待审心愿')
  await expect(page.getByText('示例心愿，愿家人平安')).toBeVisible()
  await expect(page.locator('main')).not.toContainText('个人记录不出现在审核页面')
  await go('通过')
  await page.locator('.el-message-box').getByRole('button', { name: '确认', exact: true }).click()
  await expect(page.getByText('示例心愿，愿家人平安')).toHaveCount(0)
  await go('公开内容')
  await expect(page.getByText('示例心愿，愿家人平安')).toBeVisible()
})
test('an assigned events operator never sees finance, other sites or private content', async ({ page }) => {
  await open(page, 390, true)
  const nav = page.getByRole('navigation', { name: '十方管理' })
  await expect(nav.getByRole('button')).toHaveCount(2)
  await nav.getByRole('button', { name: '活动与修行' }).click()
  await expect(page.getByLabel('当前分区').locator('option')).toHaveCount(1)
  await expect(page.getByText('新年共修', { exact: true })).toBeVisible()
  await expect(nav).not.toContainText('商品与订单')
})
