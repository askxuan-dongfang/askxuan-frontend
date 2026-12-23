import { test, expect } from '@playwright/test'
import { seedPlatformAdmin, fulfillPlatformAdminAccess } from '../fixtures/platform-admin-access'

for (const width of [390, 1440]) {
 test(`temple administrator uses one workspace without staff management at ${width}px`, async ({page}) => {
  await page.setViewportSize({width,height:900})
  await page.addInitScript(() => {
   const token='e30.'+btoa(JSON.stringify({userId:9901,roles:['temple_admin'],clientId:'temple-admin',exp:Math.floor(Date.now()/1000)+3600}))+'.fixture'
   localStorage.setItem('df_temple_admin_token',token)
   localStorage.setItem('df_temple_admin_user',JSON.stringify({userId:9901,templeId:'TEST',templeName:'本地测试寺院'}))
  })
  const staffRequests:string[]=[]
  page.on('request',request=>{if(request.url().includes('/auth/temple/team'))staffRequests.push(request.url())})
  await page.route('**/api/v1/admin/temples/masters?**', route=>route.fulfill({json:{code:0,data:{list:[{id:'MASTER_TEST',dharmaName:'测试法师'}],total:1}}}))
  await page.goto('http://127.0.0.1:5388/temple/team')
  await expect(page).toHaveURL(/\/temple\/settings$/)
  await expect(page.locator('#admin-page-heading h1')).toHaveText('机构与账号')
  await expect(page.locator('body')).not.toContainText('岗位与成员')
  await expect(page.locator('body')).not.toContainText('管理岗位与成员')
  await page.goto('http://127.0.0.1:5388/temple/schedules')
  await expect(page.getByRole('button',{name:'保存排班',exact:true})).toBeVisible()
  await page.goto('http://127.0.0.1:5388/temple/masters/accounts')
  await expect(page.locator('#admin-page-heading h1')).toHaveText('大师账号分配')
  expect(staffRequests).toEqual([])
 })
}

for (const role of ['temple_reception','temple_operations','temple_finance']) {
 test(`retired temple role ${role} cannot enter the administrator workspace`, async ({page}) => {
  await page.addInitScript(role => {
   const token='e30.'+btoa(JSON.stringify({userId:9901,roles:[role],clientId:'temple-admin',exp:Math.floor(Date.now()/1000)+3600}))+'.fixture'
   localStorage.setItem('df_temple_admin_token',token)
   localStorage.setItem('df_temple_admin_user',JSON.stringify({userId:9901,templeId:'TEST'}))
  },role)
  await page.route('**/api/v1/auth/access', route=>route.fulfill({json:{code:0,data:{templeCode:'TEST',templeName:'本地测试寺院',permissions:['temple.team.manage','temple.profile.read']}}}))
  await page.goto('http://127.0.0.1:5388/temple/settings')
  await expect(page).toHaveURL(/\/temple\/login/)
  await expect(page.locator('input[autocomplete="username"]')).toBeVisible()
  expect(await page.evaluate(()=>localStorage.getItem('df_temple_admin_token'))).toBeNull()
 })
}

// Static production bundles with isolated API fixtures; never submit a form.
for (const viewport of [{width:390,height:640},{width:768,height:900},{width:1440,height:900},{width:812,height:375}]) {
 for (const target of [
  {app:'admin',path:'/marketing/coupon',button:'新建优惠券'},
  {app:'admin',path:'/settings/account',button:'新建账号'},
  {app:'temple',path:'/temple-gallery',button:'上传图片'},
 ]) test(`${target.app}${target.path} dialog stays visible ${viewport.width}x${viewport.height}`,async({page})=>{
  await page.setViewportSize(viewport)
  const key=target.app==='admin'?'platform':'temple'
  const token='e30.'+Buffer.from(JSON.stringify({userId:9901,roles:[key==='platform'?'platform_super':'temple_admin'],clientId:key+'-admin',exp:Math.floor(Date.now()/1000)+3600})).toString('base64url')+'.fixture'
  await page.addInitScript(({key,token})=>{
   localStorage.setItem(`df_${key}_admin_token`,token)
   localStorage.setItem(`df_${key}_admin_user`,JSON.stringify({userId:9901,roles:[key==='platform'?'platform_super':'temple_admin'],templeId:'TEST',templeName:'本地测试寺院'}))
   localStorage.setItem('df_temple_admin_temple_id','TEST')
  },{key,token})
  await page.goto(`http://127.0.0.1:5388/${target.app}${target.path}`)
  await page.getByRole('button',{name:target.button,exact:true}).click()
  const dialog=page.locator('.el-dialog:visible')
  await expect(dialog).toBeVisible()
  await expect.poll(async()=>{
   const r=(await dialog.boundingBox())!
   return Math.abs(r.x+r.width/2-viewport.width/2)
  }).toBeLessThan(2)
  const r=(await dialog.boundingBox())!
  expect(r.y).toBeGreaterThanOrEqual(0)
  expect(r.y+r.height).toBeLessThanOrEqual(viewport.height+1)
  expect(Math.abs(r.y+r.height/2-viewport.height/2)).toBeLessThan(2)
  const close=dialog.locator('.el-dialog__headerbtn')
  await expect(close).toBeInViewport()
  await expect(dialog.locator('.el-dialog__footer')).toBeInViewport()
  const footerButtons = await dialog.locator('.el-dialog__footer .el-button').evaluateAll(buttons =>
    buttons.map(button => { const r = button.getBoundingClientRect(); return {top:r.top,height:r.height} })
  )
  // Adjacent actions must share a baseline; sibling margins once shifted the
  // second action down by 6px on phones even when both fit on one row.
  if (footerButtons.length === 2) {
    expect(Math.abs(footerButtons[0].top - footerButtons[1].top)).toBeLessThan(1)
    expect(Math.abs(footerButtons[0].height - footerButtons[1].height)).toBeLessThan(1)
  }
  expect(await dialog.evaluate(e=>e.closest('.el-overlay')?.parentElement===document.body)).toBe(true)
  await close.click()
  await expect(dialog).not.toBeVisible()
 })
}

for (const width of [390, 1440]) {
 test(`admin pages share heading and control geometry at ${width}px`, async ({page}) => {
  await page.setViewportSize({width,height:900})
  await page.addInitScript(() => {
   for (const [key,role] of [['platform','platform_super'],['temple','temple_admin']]) {
    const token='e30.'+btoa(JSON.stringify({userId:9901,roles:[role],clientId:key+'-admin',exp:Math.floor(Date.now()/1000)+3600}))+'.fixture'
    localStorage.setItem(`df_${key}_admin_token`,token)
    localStorage.setItem(`df_${key}_admin_user`,JSON.stringify({userId:9901,templeId:'TEST',templeName:'本地测试寺院'}))
   }
   localStorage.setItem('df_temple_admin_temple_id','TEST')
  })
  for (const path of ['/admin/settings/service-intentions','/admin/onboarding/review','/admin/commerce/points-mall','/temple/masters/accounts','/temple/services']) {
   await page.goto(`http://127.0.0.1:5388${path}`)
   await expect(page.locator('#admin-page-heading h1')).toBeVisible()
   await expect(page.locator('.ax-admin-content h1:visible')).toHaveCount(1)
   const geometry = await page.evaluate(() => {
    const main=document.querySelector('.ax-admin-header')!.getBoundingClientRect()
    const heading=document.querySelector('#admin-page-heading h1')!.getBoundingClientRect()
    const controls=[...document.querySelectorAll('.filter-bar > .el-select,.filter-bar > .el-input,.filter-bar > .el-button,.aui-page-header__actions > .el-button')]
      .map(e=>e.getBoundingClientRect().height).filter(Boolean)
    const fixedCells=[...document.querySelectorAll('.el-table-fixed-column--left,.el-table-fixed-column--right')].map(e=>getComputedStyle(e).position)
    return {inBar:heading.left>=main.left && heading.right<=main.right && heading.top>=main.top && heading.bottom<=main.bottom,controls,fixedCells,overflow:document.documentElement.scrollWidth-document.documentElement.clientWidth}
   })
   expect(geometry.inBar,path).toBeTruthy()
   expect(geometry.overflow,path).toBeLessThanOrEqual(1)
   const controlHeight = width < 768 ? 44 : 36
   for (const height of geometry.controls) expect(Math.abs(height-controlHeight),path).toBeLessThan(1)
   if (width<768) for (const position of geometry.fixedCells) expect(position,path).toBe('static')
  }
 })
}

test('phone login uses the shared web palette in dark mode', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 })
  await page.addInitScript(() => localStorage.setItem('askxuan-theme', 'dark'))
  await page.goto('http://127.0.0.1:5388/admin/login')
  await expect(page.locator('.login__bg')).toBeHidden()
  await expect(page.getByRole('button', { name: '登录', exact: true })).toHaveCSS('color', 'rgb(18, 51, 44)')
  await expect(page.locator('meta[name="theme-color"]')).toHaveAttribute('content', '#151e20')
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320)
})

test('phone navigation keeps appearance and language inside the drawer and returns focus on close', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  const identity = await seedPlatformAdmin(page)
  await page.route('**/api/v1/**', async route => {
    if (!await fulfillPlatformAdminAccess(route, identity)) await route.fulfill({ json: { code: 0, data: { list: [], total: 0 } } })
  })
  await page.goto('http://127.0.0.1:5388/admin/dashboard')
  await expect(page.getByRole('heading', { name: '平台总览' })).toBeVisible()
  const toggle = page.getByRole('button', { name: '打开主导航' })
  const header = page.locator('.ax-admin-header')
  expect((await header.boundingBox())!.height).toBeLessThanOrEqual(60)
  await expect(header.getByRole('combobox')).toHaveCount(0)
  await toggle.click()
  const navigation = page.getByRole('dialog', { name: '平台管理台主导航' })
  const appearance = navigation.getByRole('combobox', { name: '外观' })
  await expect(appearance).toBeVisible()
  await appearance.selectOption('dark')
  await expect(page.locator('meta[name="theme-color"]')).toHaveAttribute('content', '#151e20')
  await navigation.getByRole('combobox', { name: '语言' }).focus()
  await page.keyboard.press('Tab')
  await expect(navigation.getByRole('button', { name: '关闭主导航' })).toBeFocused()
  await page.keyboard.press('Escape')
  await expect(toggle).toBeFocused()
  await toggle.click()
  await navigation.getByRole('menuitem', { name: '平台总览', exact: true }).click()
  await expect(navigation).toBeHidden()
  await expect(toggle).toHaveAttribute('aria-expanded', 'false')
  await toggle.click()
  const search = navigation.getByRole('textbox', { name: '关键词' })
  await search.fill('法師列表')
  await expect(navigation.getByRole('menuitem')).toHaveCount(1)
  await navigation.getByRole('menuitem', { name: '法师', exact: true }).click()
  await expect(page).toHaveURL(/\/master\/list$/)
  await expect(navigation).toBeHidden()
  await toggle.click()
  await expect(search).toHaveValue('')
})

test('phone directory search and paging retain the record action without a wide table', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 })
  const identity = await seedPlatformAdmin(page)
  await page.route('**/api/v1/**', async route => {
    if (await fulfillPlatformAdminAccess(route, identity)) return
    const url = new URL(route.request().url())
    const secondPage = url.searchParams.get('page') === '2'
    const queried = url.searchParams.get('region') === '杭州'
    const data = url.pathname.endsWith('/admin/platform/temples') ? {
      list: [{
        id: secondPage ? 'T9002' : 'T9001', name: secondPage ? '明心院' : '青云寺', region: '杭州',
        type: '寺院', authStatus: 'certified', shelfStatus: 'on_shelf', platformStatus: 'normal',
        stateVersion: 1, serviceCount: 2,
      }], total: queried ? 1 : 21,
    } : { list: [], total: 0 }
    await route.fulfill({ json: { code: 0, data } })
  })
  await page.goto('http://127.0.0.1:5388/admin/temple/list')
  const cards = page.locator('.mobile-task-list')
  await expect(cards.getByText('青云寺', { exact: true })).toBeVisible()
  await expect(page.locator('.desktop-table')).toBeHidden()
  await expect(cards.getByRole('button', { name: '详情', exact: true })).toBeVisible()
  await expect(page.locator('.list-filters__fields')).toBeHidden()
  await expect(cards.getByText('青云寺', { exact: true })).toBeInViewport()
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320)
  await cards.getByRole('button', { name: '下一页' }).click()
  await expect(cards.getByText('明心院', { exact: true })).toBeVisible()
  const region = page.getByPlaceholder('城市或省份', { exact: true })
  await region.fill('杭州')
  await region.press('Enter')
  await expect(cards.getByText('青云寺', { exact: true })).toBeVisible()
  await expect(cards.getByRole('button', { name: '下一页' })).toHaveCount(0)
  await page.getByRole('button', { name: '展开筛选' }).click()
  await page.getByPlaceholder('历史宗派文字（可选）').fill('禅宗')
  const filtered = page.waitForRequest(request => {
    const url = new URL(request.url())
    return url.pathname.endsWith('/admin/platform/temples') && url.searchParams.get('sect') === '禅宗'
  })
  await page.getByRole('button', { name: '查询', exact: true }).click()
  await filtered
  await expect(page.locator('.list-filters__fields')).toBeHidden()
  await page.setViewportSize({ width: 1440, height: 900 })
  await expect(page.getByPlaceholder('历史宗派文字（可选）')).toBeVisible()
  await expect(page.locator('.desktop-table')).toBeVisible()
  await expect(cards).toBeHidden()
})

test('temple phone workbench opens pending bookings and keeps the filter on return', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 640 })
  await page.emulateMedia({ reducedMotion: 'reduce' })
  await page.addInitScript(() => {
    const token = 'e30.' + btoa(JSON.stringify({ userId: 9901, roles: ['temple_admin'], clientId: 'temple-admin', exp: 4000000000 })) + '.fixture'
    localStorage.setItem('df_temple_admin_token', token)
  })
  const booking = { id: 'PHONE-01', serviceName: '寺院参访', status: 'pending', bookingDate: '2026-12-08', timeSlot: '09:00-10:00', totalFee: 0 }
  const bookingQueries: string[] = []
  let reportReads = 0
  await page.route('**/api/v1/**', async route => {
    const url = new URL(route.request().url())
    let data: unknown = { list: [], total: 0 }
    if (url.pathname.endsWith('/auth/access')) data = { templeCode: 'TEST', templeName: '明心寺' }
    if (url.pathname.endsWith('/bookings/report')) reportReads++
    if (url.pathname.endsWith('/bookings')) {
      bookingQueries.push(url.searchParams.get('status') || '')
      data = { list: [booking], total: 1 }
    }
    if (url.pathname.endsWith('/bookings/' + booking.id)) data = booking
    await route.fulfill({ json: { code: 0, data } })
  })
  await page.goto('http://127.0.0.1:5388/temple/dashboard')
  const pending = page.getByRole('link', { name: /待确认预约/ })
  await expect(pending).toHaveText(/待确认预约\s*1/)
  await expect(page.locator('.temple-workspace .current-temple')).toBeInViewport()
  await expect(page.locator('.temple-workspace .current-temple')).toHaveText('明心寺')
  await pending.click()
  await expect(page).toHaveURL(/\/bookings\?status=pending$/)
  await page.getByRole('link', { name: /寺院参访/ }).click()
  await expect(page.getByRole('heading', { name: '预约详情' })).toBeVisible()
  const back = page.locator('.ax-admin-header-back')
  await expect(back).toHaveAttribute('href', '/temple/bookings?status=pending')
  await back.click()
  await expect(page.getByRole('link', { name: /寺院参访/ })).toBeVisible()
  expect(bookingQueries).toEqual(['pending', 'pending', 'pending'])
  expect(reportReads).toBe(0)

  const menu = page.getByRole('button', { name: '打开主导航' })
  await menu.click()
  const drawer = page.getByRole('dialog', { name: '寺院管理台主导航' })
  await expect(drawer.getByRole('combobox', { name: '外观' })).toBeVisible()
  expect(parseFloat(await drawer.evaluate(el => getComputedStyle(el).transitionDuration))).toBeLessThan(0.001)
  await drawer.getByRole('textbox', { name: '关键词' }).fill('服務配置')
  await expect(drawer.getByRole('menuitem')).toHaveCount(1)
  await drawer.getByRole('menuitem', { name: '服务配置' }).click()
  await expect(page.getByRole('heading', { name: '服务管理' })).toBeVisible()
  await expect(drawer).toBeHidden()
  await expect(menu).toBeFocused()
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320)
})

test('temple mobile service form saves once through its visible action', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 640 })
  await page.addInitScript(() => {
    const token = 'e30.' + btoa(JSON.stringify({ userId: 9901, roles: ['temple_admin'], clientId: 'temple-admin', exp: 4000000000 })) + '.fixture'
    localStorage.setItem('df_temple_admin_token', token)
  })
  const saves: unknown[] = []
  await page.route('**/api/v1/**', async route => {
    const request = route.request()
    const path = new URL(request.url()).pathname
    let data: unknown = { list: [], total: 0 }
    if (path.endsWith('/auth/access')) data = { templeCode: 'TEST', templeName: '明心寺' }
    if (path.endsWith('/service-types')) data = { list: [{ code: 'visit', name: '寺院参访', category: '参访', priceRange: '免费' }] }
    if (path.endsWith('/temples/services') && request.method() === 'POST') {
      saves.push(request.postDataJSON())
      data = { id: 9 }
    }
    await route.fulfill({ json: { code: 0, data } })
  })
  await page.goto('http://127.0.0.1:5388/temple/services/edit')
  await page.getByRole('button', { name: /寺院参访/ }).click()
  const save = page.getByRole('button', { name: '保存', exact: true })
  await expect(save).toHaveCount(1)
  await expect(save).toBeInViewport()
  expect((await save.boundingBox())!.height).toBeGreaterThanOrEqual(44)
  await save.click()
  await expect(page).toHaveURL(/\/temple\/services$/)
  expect(saves).toEqual([expect.objectContaining({ serviceCode: 'visit', price: 0, slots: [] })])
})

test('shop phone workbench links to paid orders and hides other role menus', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  const identity = await seedPlatformAdmin(page, 'shop_admin')
  const orderFilters: string[] = []
  await page.route('**/api/v1/**', async route => {
    if (await fulfillPlatformAdminAccess(route, identity)) return
    const url = new URL(route.request().url())
    let data: unknown = { list: [], total: 0 }
    if (url.pathname.endsWith('/orders/report')) {
      data = { todayOrders: 2, todaySales: 100, pendingShip: 2, trend: [], topProducts: [] }
    }
    if (url.pathname.endsWith('/admin/orders')) {
      const status = url.searchParams.get('status') || ''
      orderFilters.push(status)
      data = { list: [{ id: 5, orderNo: 'SHOP-05', status, payAmount: 100, createTime: '2026-12-08', userId: 2 }], total: 1 }
    }
    await route.fulfill({ json: { code: 0, data } })
  })
  await page.goto('http://127.0.0.1:5388/admin/commerce/dashboard')
  const shipping = page.getByRole('link', { name: /待发货订单/ })
  await expect(shipping).toHaveText(/待发货订单\s*2/)
  expect(orderFilters).toEqual([])
  await shipping.click()
  await expect(page).toHaveURL(/\/commerce\/orders\?status=paid$/)
  await expect(page.getByRole('button', { name: /SHOP-05/ })).toBeVisible()
  await expect(page.getByRole('button', { name: '查询', exact: true })).toBeHidden()
  await page.locator('.ax-status-form .el-select__wrapper').click()
  await expect(page.getByRole('combobox', { name: '订单状态' })).toHaveAttribute('aria-expanded', 'true')
  await page.getByRole('option', { name: '已发货', exact: true }).click()
  await expect(page).toHaveURL(/\/commerce\/orders\?status=shipped$/)
  await expect(page.getByRole('button', { name: /SHOP-05.*已发货/ })).toBeVisible()
  expect(orderFilters).toEqual(['paid', 'shipped'])

  await page.getByRole('button', { name: '打开主导航' }).click()
  const drawer = page.getByRole('dialog')
  await drawer.getByRole('textbox', { name: '关键词' }).fill('AI 开发中心')
  await expect(drawer.getByRole('menuitem')).toHaveCount(0)
})

test('desktop search keeps group context and accepts traditional names and Enter', async ({page}) => {
  await page.setViewportSize({width:1440, height:900})
  await seedPlatformAdmin(page)
  await page.goto('http://127.0.0.1:5388/admin/dashboard')
  const navigation = page.locator('#admin-navigation')
  const input = navigation.getByRole('textbox', {name:'关键词'})
  await input.fill('法師列表')
  await expect(navigation.getByRole('menuitem')).toHaveCount(1)
  await expect(navigation.locator('.menu-results')).toContainText('机构与用户')
  await input.press('Enter')
  await expect(page).toHaveURL(/\/master\/list$/)
  await expect(input).toHaveValue('')
  await expect(navigation.getByRole('menuitem', {name:'法师'})).toHaveAttribute('aria-current', 'page')
})

test('tablet shop rail has readable captions, a keyboard panel and no permanent content shift', async ({page}) => {
  await page.setViewportSize({width:1024,height:720})
  await seedPlatformAdmin(page, 'shop_admin')
  await page.goto('http://127.0.0.1:5388/admin/commerce/orders')
  const rail = page.locator('#admin-navigation')
  const group = rail.getByRole('button', { name: '订单中心' })
  await expect(group).toBeInViewport()
  const main = page.locator('main')
  const previous = await main.boundingBox()
  await group.press('ArrowRight')
  const orders = rail.getByRole('menuitem', {name:'商城订单'})
  await expect(orders).toBeFocused()
  await orders.press('ArrowDown')
  await expect(rail.getByRole('menuitem', {name:'DIY 订单'})).toBeFocused()
  await page.keyboard.press('Escape')
  await expect(group).toBeFocused()
  await expect(orders).toBeHidden()
  await group.click()
  await expect(main).toHaveJSProperty('offsetWidth', Math.round(previous!.width))
  await rail.getByRole('menuitem', {name:'退货售后'}).click()
  await expect(page).toHaveURL(/\/commerce\/returns$/)
  await expect(rail.locator('.menu-panel')).toBeHidden()
  await page.getByRole('button', {name:'展开主导航'}).click()
  await expect(rail.getByText('商品管理', {exact:true})).toBeVisible()
  await expect(rail.getByText('平台总览', {exact:true})).toHaveCount(0)
})

test('phone navigation separates the two levels and restores the current workspace', async ({page}) => {
  await page.setViewportSize({width:320,height:640})
  await seedPlatformAdmin(page)
  await page.goto('http://127.0.0.1:5388/admin/settings/account')
  const toggle = page.getByRole('button',{name:'打开主导航'})
  await toggle.click()
  const drawer = page.locator('#admin-navigation')
  const selected = drawer.getByRole('menuitem',{name:'账号与角色'})
  await expect(selected).toBeInViewport()
  const first = drawer.getByRole('button',{name:'商品与手串'})
  await first.click()
  const second = drawer.getByRole('menuitem',{name:'商品管理'})
  await expect(second).toBeInViewport()
  expect((await second.boundingBox())!.x).toBeGreaterThan((await first.boundingBox())!.width)
  await drawer.getByRole('textbox').fill('no-such-page')
  await expect(drawer.getByRole('status')).toBeVisible()
  await page.keyboard.press('Escape')
  await expect(second).toBeVisible()
  await page.keyboard.press('Escape')
  await expect(toggle).toBeFocused()
  await toggle.click()
  await expect(selected).toBeInViewport()
  await page.setViewportSize({width:1200,height:800})
  await expect(drawer.getByRole('menuitem',{name:'账号与角色'})).toBeInViewport()
  await expect(page.locator('.ax-admin-content')).not.toHaveAttribute('inert','')
})

test('delegated operators can search only the pages in their permission set', async ({page}) => {
  await page.setViewportSize({width:1280,height:720})
  await page.addInitScript(() => {
    const fixture = { userId:9901, roles:['catalog_operator'], clientId:'platform-admin', exp:4000000000 }
    localStorage.setItem('df_platform_admin_token', 'e30.' + btoa(JSON.stringify(fixture)) + '.fixture')
  })
  await page.route('**/api/v1/auth/access', route => route.fulfill({json:{code:0,data:{
    authzScope:'platform',clientId:'platform-admin',permissions:['platform.products.read']
  }}}))
  await page.goto('http://127.0.0.1:5388/admin/commerce/products')
  const nav = page.locator('#admin-navigation')
  await expect(nav.getByRole('menuitem')).toHaveCount(2)
  await expect(nav.getByRole('menuitem',{name:'商品管理'})).toHaveAttribute('aria-current','page')
  await expect(nav.getByRole('menuitem',{name:'商品分类'})).toBeVisible()
  await expect(page.getByRole('button',{name:'新建商品'})).toHaveCount(0)
  await nav.getByRole('menuitem',{name:'商品分类'}).click()
  await expect(page.getByRole('heading',{name:'分类管理'})).toBeVisible()
  await expect(page.getByRole('button',{name:'新建分类'})).toHaveCount(0)
  await nav.getByRole('textbox').fill('订单')
  await expect(nav.getByRole('menuitem')).toHaveCount(0)
  await expect(nav.getByRole('status')).toBeVisible()
})

for (const width of [320, 812, 1024, 1440]) {
  test(`large text and long names keep menu and appearance controls reachable at ${width}`, async ({page}) => {
    await page.setViewportSize({width,height:width===812 ? 375 : 780})
    await page.emulateMedia({reducedMotion:'reduce',colorScheme:'dark'})
    await seedPlatformAdmin(page,'platform_super','管理台验收专用长昵称'.repeat(5))
    await page.route('**/admin/marketing/rewards/campaigns**', route => route.fulfill({json:{code:0,data:[]}}))
    await page.goto('http://127.0.0.1:5388/admin/marketing/rewards')
    await expect(page.locator('#admin-page-heading h1')).toHaveText('积分活动')
    await page.addStyleTag({content:'html:root { font-size: 20px !important; }'})
    if (width < 992) await page.getByRole('button',{name:'打开主导航'}).click()
    if (width === 1024) await page.getByRole('button',{name:'展开主导航'}).click()
    const navigation = page.locator('#admin-navigation')
    const active = navigation.getByRole('menuitem',{name:'积分活动'})
    await expect(active).toHaveAttribute('aria-current','page')
    await active.focus()
    await expect(active).toBeInViewport()
    await expect(page.getByRole('combobox',{name:'外观'})).toBeInViewport()
    const clipped = await navigation.locator('.menu-group, .menu-link').evaluateAll(links =>
      links.filter(el => el.clientWidth && el.scrollWidth > el.clientWidth+1).map(el => el.textContent))
    expect(clipped).toEqual([])
    expect(await page.evaluate(() => document.documentElement.scrollWidth-document.documentElement.clientWidth)).toBeLessThanOrEqual(1)
    if (width < 992) {
      await page.keyboard.press('Escape')
      await expect(page.locator('.ax-admin-nav-toggle')).toBeFocused()
    }
  })
}

for (const width of [320, 430]) {
  test(`financial overview keeps totals paired before the demo ledger at ${width}`, async ({page}) => {
    await page.setViewportSize({width, height: 760})
    await page.emulateMedia({reducedMotion:'reduce'})
    const identity = await seedPlatformAdmin(page)
    await page.route('**/api/v1/**', async route => {
      if (await fulfillPlatformAdminAccess(route,identity)) return
      if (route.request().url().endsWith('/platform/demo')) {
        const data = {totals:{receivedCents:1200,refundedCents:15,paidCents:0},commissionCents:105,settlements:[]}
        return route.fulfill({json:{code:0,data}})
      }
      const data = route.request().url().includes('/finance/overview')
        ? {totalIncome:12543.5,templeIncome:5600,masterIncome:1500,shopIncome:3210,commissionIncome:3.5,pendingWithdraw:3}
        : {list:[],total:0}
      await route.fulfill({json:{code:0,data}})
    })
    await page.goto('http://127.0.0.1:5388/admin/finance/overview')
    const values = page.locator('main .stat-row .aui-stat-card__value')
    await expect(values).toHaveCount(6)
    await expect(values.first()).toHaveText('¥12,543.50')
    const tops = await values.evaluateAll(items => items.map(item=>Math.round(item.getBoundingClientRect().top)))
    expect(new Set(tops).size).toBe(3)
    const toggle=page.locator('main details.config-card summary')
    await expect(toggle).toBeInViewport()
    await toggle.click()
    await expect(page.locator('main details.config-card')).toHaveJSProperty('open', true)
    await expect(page.locator('details.config-card .summary-grid').first()).toContainText('¥12.00')
    expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true)
  })
}

for(const width of [320, 390, 740]) {
  test(`deep temple and shop details keep labels with values at ${width}px`, async ({page}) => {
    await page.setViewportSize({width,height:740})
    await page.emulateMedia({reducedMotion:'reduce'})
    await page.addInitScript(()=>{
      for(const [scope,role] of [['temple','temple_admin'], ['platform','shop_admin']]){
        const token='e30.'+btoa(JSON.stringify({userId:9901,roles:[role],clientId:scope==='temple'?'temple-admin':'shop-admin',exp:4000000000}))+'.fixture'
        localStorage.setItem('df_'+scope+'_admin_token',token)
      }
    })
    const number='ORDER-01234567890'.repeat(4)
    await page.route('**/api/v1/**',async route=>{
      const path=new URL(route.request().url()).pathname
      const data=path.endsWith('/auth/access')?{templeCode:'T',templeName:'本地寺院'}:
        path.endsWith('/bookings/1')?{id:'1',serviceName:'参访',bookingDate:'2027-02-10',timeSlot:'08:00',status:'pending'}:
        path.endsWith('/orders/1')?{id:1,orderNo:number,items:[],status:'paid',payAmount:68.35,totalAmount:68.35}:
        {list:[],total:0}
      await route.fulfill({json:{code:0,data}})
    })
    for (const path of ['/temple/bookings/1','/admin/commerce/orders/1']){
      await page.goto('http://127.0.0.1:5388'+path)
      const first=page.locator('main .el-descriptions__table.is-bordered tr').first()
      await expect(first).toBeVisible()
      const values=first.locator('.el-descriptions__content')
      if(path.startsWith('/admin'))await expect(values.first()).toHaveText(number)
      const rect=await first.locator('td').evaluateAll(cells=>cells.map(el=>{
        const bounds=el.getBoundingClientRect()
        return {x:bounds.x,y:bounds.y,overflow:el.scrollWidth-el.clientWidth}
      }))
      expect(rect.length).toBeGreaterThanOrEqual(2)
      expect(rect[0].y).toBeCloseTo(rect[1].y,0)
      expect(rect[0].x).toBeLessThan(rect[1].x)
      expect(rect[1].overflow).toBeLessThanOrEqual(1)
      expect(await page.evaluate(()=>document.documentElement.scrollWidth-innerWidth)).toBeLessThanOrEqual(0)
    }
  })
}
test('phone service filters retain the query and isolate the two service lists', async ({page}) => {
  await page.setViewportSize({width:320,height:680})
  const identity=await seedPlatformAdmin(page)
  await page.route('**/api/v1/**',async route=>{
    if(await fulfillPlatformAdminAccess(route,identity))return
    await route.fulfill({json:{code:0,data:{list:[],total:0}}})
  })
  await page.goto('http://127.0.0.1:5388/admin/services/overview')
  const toggle=page.locator('.service-filters .list-filters__toggle')
  const temple=page.locator('.service-filters input[placeholder="寺院编码"]')
  await expect(toggle).toHaveAttribute('aria-expanded','false')
  await toggle.click()
  await temple.fill('SAMPLE')
  await page.getByRole('button',{name:'查询',exact:true}).click()
  await expect(temple).toBeHidden()
  await page.getByRole('tab',{name:'即时咨询'}).click()
  await toggle.click()
  await expect(temple).toHaveValue('')
  await page.getByRole('tab',{name:'预约服务'}).click()
  await toggle.click()
  await expect(temple).toHaveValue('SAMPLE')
  await temple.press('Escape')
  await expect(toggle).toBeFocused()
})
