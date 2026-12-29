import { test, expect, type Page } from '@playwright/test';

async function setup(page: Page, role: 'customer'|'master', language = 'zh-Hans') {
  await page.addInitScript(({role,language}) => {
    localStorage.setItem('askxuan-language',language);
    localStorage.setItem('h5_token','local-only');
    localStorage.setItem('h5-auth',JSON.stringify({state:{role, userId:42, masterId:1, token:'local-only'},version:0}));
  }, {role,language});
  await page.route('**/api/v1/**', route => {
    const path = new URL(route.request().url()).pathname;
    let data: unknown = {list:[],total:0,counts:{}};
    if (path.endsWith('/incoming-call')) data = {call:null};
    if (path.endsWith('/points')) data = {balance:0};
    if (/\/points\/(products|ledger)$/.test(path)) data = [];
    if (path.endsWith('/rewards/campaigns') || path.endsWith('/ai/notes')) data = [];
    if (path.endsWith('/masters/earnings/summary')) data = {monthIncome:0};
    if (path.endsWith('/masters/profile')) data = {id:1,dharmaName:'示例师傅',manageBy:'platform'};
    if (path.endsWith('/users/addresses')) data = { list:[{id:1,name:'测试地址',phone:'13800000000',province:'浙江省',city:'杭州市',district:'西湖区',detail:'演示路一号',isDefault:true}] };
    if (path.endsWith('/masters/bookings')) data = {list:[{id:'B1', bookingDate:'2026-12-29',timeSlot:'09:00',serviceName:'祈福',status:'pending',templeName:'示例寺院',userId:'C1',meritMoney:20}],total:1};
    return route.fulfill({json:{code:0,data}});
  });
}

for(const width of [900,1237,1920]) {
  test('customer address list keeps tools in the content column '+width,async({page})=>{
    await setup(page,'customer');
    await page.setViewportSize({width,height:768});
    await page.goto('/c/addresses');
    const nav=page.locator('.web-nav'), tools=page.locator('.web-page-toolbar');
    await expect(nav.locator('.h5-shell-brand')).toBeVisible();
    await expect(nav.locator('.flow-nav')).toHaveCount(0);
    await expect(nav.locator('.web-secondary')).toHaveCount(0);
    const left=page.locator('.desktop-sections');
    await expect(left.getByRole('link',{name:'收货地址'})).toHaveAttribute('aria-current','page');
    const card=page.locator('.address-card');
    await expect(card).toBeVisible();
    const row=(await card.boundingBox())!, heading=(await tools.boundingBox())!, rail=(await left.boundingBox())!;
    expect(rail.x+rail.width).toBeLessThan(row.x);
    expect(row.y-heading.y-heading.height).toBeLessThan(45);
    await tools.getByRole('button',{name:'新增收货地址'}).click();
    await expect(page.locator('.address-editor')).toBeVisible();
    await tools.getByRole('button',{name:'返回'}).click();
    await expect(card).toBeVisible();
    await left.getByRole('link',{name:'我的收藏'}).click();
    await expect(page).toHaveURL(/\/c\/favorites$/);
    await expect(left.getByRole('link',{name:'我的收藏'})).toHaveAttribute('aria-current','page');
    await page.setViewportSize({width:390,height:844});
    await expect(left).toHaveCount(0);
    await expect(page.locator('.flow-nav h1')).toHaveText('我的收藏');
    expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBeTruthy();
  });

  test('independent report scroll cannot cover toolbar '+width,async({page})=>{
    await setup(page,'customer');
    await page.setViewportSize({width,height:720});
    await page.goto('/c/ai/examples/bazi');
    const title=page.locator('.web-page-toolbar').getByText('示例报告',{exact:true});
    await expect(title).toBeVisible();
    const report=page.locator('.ai-report-workspace');
    await expect(report).toBeVisible();
    const b=(await title.boundingBox())!;
    expect((await report.boundingBox())!.y).toBeGreaterThanOrEqual(b.y+b.height);
    await page.locator('.web-page-actions a,.web-page-actions button').first().click({trial:true});
  });

  test('provider appointments and calendar stay in the correct group '+width,async({page})=>{
    await setup(page,'master');
    await page.setViewportSize({width,height:768});
    await page.goto('/m/bookings');
    const row=page.locator('.master-record-row').first();
    await expect(row).toBeVisible();
    const cells=await row.locator('.master-record-title,.master-record-meta').evaluateAll(items=>items.map(el=>el.getBoundingClientRect().x));
    expect(cells.length).toBe(3);
    expect(cells[0]).toBeLessThan(cells[1]); expect(cells[1]).toBeLessThan(cells[2]);
    const calendar=page.locator('.desktop-sections a[href="/m/calendar"]');
    await calendar.click();
    await expect(page).toHaveURL(/\/m\/calendar$/);
    await expect(page.locator('.provider-calendar')).toBeVisible();
    await expect(calendar).toHaveAttribute('aria-current','page');
    await expect(page.locator('.web-primary-item a[aria-current]')).toHaveAttribute('href','/m/bookings');
    expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBeTruthy();
  });
}

for (const [role, paths] of [
  ['customer', [
    ['/c', '.lookup-area'],
    ['/c/masters', '.directory-page'],
    ['/c/temples', '.directory-page'],
    ['/c/shop', '.market-storefront'],
    ['/c/points', '.points-page'],
    ['/c/addresses', '.h5-main[data-workspace=section]'],
    ['/c/search', '.global-search-content'],
    ['/c/diy', '.diy-plaza .page'],
  ]],
  ['master', [['/m', '.workspace-refined'], ['/m/bookings', '.h5-main[data-workspace=section]']]],
] as const) {
  test('wide screens use the available page and navigation width — ' + role, async ({page}) => {
    await setup(page, role);
    for (const [path, selector] of paths) {
      await page.setViewportSize({width:1920,height:1024});
      await page.goto(path);
      const content = page.locator(selector).first();
      await expect(content, path).toBeVisible();
      await expect(page.locator('.web-top'), path).toBeVisible();
      for (const width of [1920,2560]) {
        await page.setViewportSize({width, height:1024});
        const available = await page.evaluate(() => document.documentElement.clientWidth);
        for (const item of [page.locator('.web-top'),content]) {
          const box = (await item.boundingBox())!;
          expect(box.width, path + ' at ' + width).toBeGreaterThanOrEqual(available - 82);
          expect(box.x, path).toBeGreaterThanOrEqual(-1);
          expect(box.x+box.width, path).toBeLessThanOrEqual(available + 1);
        }
        expect(await page.evaluate(() => document.documentElement.scrollWidth), path).toBeLessThanOrEqual(available + 1);
      }
    }
  });
}

for (const [role, path, label, target] of [
  ['master','/m/content','工作台','/m/content'],
  ['master','/m/fulfillment','预约','/m/fulfillment'],
  ['master','/m/announcements','消息','/m/announcements'],
  ['master','/m/settings','我的','/m/settings'],
  ['customer','/c/messages','对话','/c/messages'],
  ['customer','/c/addresses','我的','/c/addresses'],
  ['customer','/c/ai/notes','问玄','/c/ai/notes'],
  ['customer','/c/diy?tab=mine','手串设计','/c/diy?tab=mine'],
  ['customer','/c/points?tab=mall','商城','/c/points?tab=mall']
] as const) {
  test('route and both menu levels agree — '+path,async({page})=>{
    await setup(page,role)
    await page.setViewportSize({width:1440,height:900})
    await page.goto(path)
    const primary=page.locator('.web-primary-item > a[aria-current=page]')
    await expect(primary).toContainText(label)
    if (path === '/c/ai/notes') await expect(page.locator('.ai-note-empty')).toBeVisible()
    await primary.focus()
    await page.keyboard.press('ArrowDown')
    const chosen=page.locator('.web-secondary a[aria-current=page]')
    await expect(chosen).toHaveAttribute('href', target)
    if (role==='master'||['/c/messages','/c/addresses'].includes(path)) {
      const rail=page.locator('.desktop-sections a[aria-current=page]')
      await expect(rail).toHaveAttribute('href',target)
      await expect(rail).toHaveText(await chosen.innerText())
    }
    await page.keyboard.press('Escape')
    await expect(primary).toBeFocused()
    await expect(page.locator('.web-secondary')).toHaveCount(0)
    if(role==='customer'){
      await page.setViewportSize({width:940,height:800})
      const compact=page.locator('.compact-navigation > button')
      await compact.click()
      await expect(page.locator('#compact-links a[aria-current=page]')).toHaveAttribute('href',target)
      await page.keyboard.press('Escape')
      await expect(compact).toBeFocused()
    }
  })
}
