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
