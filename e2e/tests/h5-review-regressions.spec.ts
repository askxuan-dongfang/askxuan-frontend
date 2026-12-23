import { expect, test, type Page } from '@playwright/test';

function token(role: 'customer' | 'master') {
  const encode = (value: unknown) => Buffer.from(JSON.stringify(value)).toString('base64url');
  return `${encode({ alg: 'none' })}.${encode({ userId: 7, masterId: role === 'master' ? 1 : undefined, roles: [role], clientId: role, exp: Math.floor(Date.now() / 1000) + 3600 })}.fixture`;
}
async function setup(page: Page, role?: 'customer' | 'master') {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.addInitScript(({ role, accessToken }) => {
    localStorage.setItem('askxuan-language', 'zh-Hans'); localStorage.setItem('askxuan-theme', 'light');
    if (role && !localStorage.getItem('h5-auth')) {
      localStorage.setItem('h5_token', accessToken);
      localStorage.setItem('h5-auth', JSON.stringify({ state: { token: accessToken, role, userId: 7, masterId: role === 'master' ? 1 : undefined, displayName: '本地测试' }, version: 0 }));
    }
  }, { role, accessToken: role ? token(role) : '' });
  await page.route('**/api/v1/**', async route => {
    const path = new URL(route.request().url()).pathname.replace('/api/v1', '');
    const data = path === '/chats/incoming-call' ? { call: null } : path === '/bookings/eligibility' ? { eligible: false } : { list: [], total: 0, count: 0 };
    await route.fulfill({ json: { code: 0, data } });
  });
}
const material = { id: 1, name: '回归测试木珠', spec: '10mm', unitPrice: 10, unit: '颗', category: 'main_bead', materialType: 'wood', shape: 'round', diameterMm: 10, colorHex: '#76583d', image: '', stock: 100, status: 'on_shelf' };
const bead = { slotId: 'guest-1', materialId: 1, name: material.name, spec: '10mm', diameterMm: 10, shape: 'round', subtype: 'main_bead', color: '#76583d', unitPrice: 10, image: '', materialType: 'wood', textureKey: '', finish: 'polished', translucency: 0, fiveElement: 'wood' };

test('service tags wait for a successful read and still allow an intentional empty save', async ({ page }) => {
  await setup(page, 'master');
  let release!: () => void; const gate = new Promise<void>(resolve => { release = resolve; });
  let failed = true; const writes: unknown[] = [];
  await page.route('**/api/v1/admin/masters/service-tags', async route => {
    if (route.request().method() === 'PUT') { writes.push(route.request().postDataJSON()); await route.fulfill({ json: { code: 0, data: { list: [] } } }); return; }
    await gate;
    if (failed) await route.fulfill({ status: 503, json: { code: 50001, message: '目录读取失败' } });
    else await route.fulfill({ json: { code: 0, data: { list: [{ serviceCode: 'S001', price: 9.9 }] } } });
  });
  await page.goto('/m/service-tags'); const save = page.getByRole('button', { name: '保存服务与价格', exact: true });
  await expect(save).toBeDisabled(); release();
  await expect(page.getByRole('alert')).toContainText('目录读取失败'); await expect(save).toBeDisabled(); expect(writes).toEqual([]);
  failed = false; await page.getByRole('button', { name: '重新加载', exact: true }).click();
  await expect(page.getByRole('spinbutton', { name: '祈福价格', exact: true })).toHaveValue('9.9');
  await page.getByRole('button', { name: '祈福', exact: true }).click(); await save.click();
  await expect(page.getByText('服务与价格已保存', { exact: true })).toBeVisible(); expect(writes).toEqual([{ tags: [] }]);
});

test('failed blessing pagination retries page two and tasks work from the keyboard', async ({ page }) => {
  await setup(page, 'master'); let failSecond = true; const pages: number[] = [];
  const task = (id: number) => ({ id, taskNo: `TASK-${id}`, diyOrderNo: `DIY-${id}`, status: 'assigned', certificateUrls: [], assignTime: '2026-11-09' });
  await page.route('**/api/v1/admin/masters/blessing-tasks?*', async route => {
    const url = new URL(route.request().url()), pageNo = Number(url.searchParams.get('page'));
    if (url.searchParams.get('size') === '1') { await route.fulfill({ json: { code: 0, data: { total: 21, list: [] } } }); return; }
    pages.push(pageNo);
    if (pageNo === 2 && failSecond) { failSecond = false; await route.fulfill({ status: 503, json: { code: 50001, message: '第二页读取失败' } }); return; }
    await route.fulfill({ json: { code: 0, data: { total: 21, list: pageNo === 1 ? Array.from({ length: 20 }, (_, i) => task(i + 1)) : [task(21)] } } });
  });
  await page.goto('/m/blessings'); await expect(page.getByRole('link').filter({ hasText: 'TASK-' })).toHaveCount(20);
  await page.locator('.page > div[style="height: 1px;"]').scrollIntoViewIfNeeded();
  await expect(page.getByRole('alert')).toContainText('第二页读取失败');
  await page.getByRole('button', { name: '重新加载', exact: true }).click();
  const last = page.getByRole('link').filter({ hasText: 'TASK-21' }); await expect(last).toBeVisible(); expect(pages.filter(n => n > 1)).toEqual([2, 2]);
  await last.focus(); await expect(last).toBeFocused(); await last.press('Enter'); await expect(page).toHaveURL(/\/m\/blessings\/21$/);
});

test('pricing edits a description and links to the actual service fee editor', async ({ page }) => {
  await setup(page, 'master'); const writes: unknown[] = [];
  await page.route('**/api/v1/admin/masters/profile', async route => {
    if (route.request().method() === 'PUT') writes.push(route.request().postDataJSON());
    await route.fulfill({ json: { code: 0, data: { pricing: '', dharmaName: '本地师傅' } } });
  });
  await page.goto('/m/pricing');
  const tier = page.getByRole('button', { name: '¥399', exact: true }); await tier.focus(); await tier.press('Enter');
  await expect(tier).toHaveAttribute('aria-pressed', 'true'); await page.getByRole('button', { name: '保存说明', exact: true }).click();
  await expect(page.getByText('定价说明已保存', { exact: true })).toBeVisible();
  expect(writes).toHaveLength(1); expect(Object.keys(writes[0] as object)).toEqual(['pricing']);
  await page.getByRole('link', { name: '服务与价格', exact: true }).click(); await expect(page).toHaveURL(/\/m\/service-tags$/);
});

async function authOptions(page: Page) {
  await page.route('**/api/v1/auth/options', route => route.fulfill({ json: { code: 0, data: { emailEnabled: true, agreementVersion: 'fixture' } } }));
  await page.route('**/api/v1/auth/captcha', route => route.fulfill({ json: { code: 0, data: { id: 'local-captcha', image: 'data:image/svg+xml,<svg xmlns="http://www.w3.org/2000/svg"/>', expiresIn: 60 } } }));
}

for (const role of ['c', 'm']) {
  test('account entry clears sensitive fields and remembers email — ' + role, async ({ page }) => {
    await setup(page);
    await authOptions(page);
    await page.setViewportSize({ width: 320, height: 680 });
    await page.goto('/' + role + '/login');
    const account = page.getByLabel('邮箱／用户名', { exact: true });
    await account.fill('reader@example.test');
    const password = page.getByLabel('密码', { exact: true });
    await password.fill('local-input');
    await page.getByRole('button', { name: '显示密码' }).click();
    await expect(password).toHaveAttribute('type', 'text');
    await page.getByRole('button', { name: '忘记密码' }).click();
    await expect(page.getByLabel('邮箱', { exact: true })).toHaveValue('reader@example.test');
    await expect(page.getByLabel('新密码', { exact: true })).toHaveValue('');
    await page.getByRole('button', { name: '返回登录' }).click();
    await expect(password).toHaveAttribute('type', 'password');
    await expect(password).toHaveValue('');
    await expect(account).toHaveValue('reader@example.test');
    await page.getByRole('button', { name: role === 'c' ? '邮箱注册' : '独立大师注册' }).click();
    await expect(page.getByLabel('用户名', { exact: true })).toBeVisible();
    if (role === 'm') {
      await page.getByRole('button', { name: '返回登录' }).click();
      await page.getByRole('button', { name: '寺院分配账号激活' }).click();
      await expect(page.getByRole('button', { name: '验证邮箱并激活' })).toBeVisible();
    }
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBeTruthy();
  });
}

test('account entry fits the English system option on small screens', async ({ page }) => {
  await setup(page);
  await authOptions(page);
  await page.setViewportSize({ width: 320, height: 680 });
  await page.goto('/c/login');
  await page.locator('.account-preferences .language-settings select').selectOption('en');
  await expect(page.locator('html')).toHaveAttribute('lang', 'en');
  const select = page.locator('.account-appearance select');
  await select.selectOption('system');
  const fits = await select.evaluate(async (el: HTMLSelectElement) => {
    await document.fonts.ready;
    const style = getComputedStyle(el);
    const ctx = document.createElement('canvas').getContext('2d')!;
    ctx.font = style.fontSize + ' ' + style.fontFamily;
    return ctx.measureText(el.selectedOptions[0].text).width + parseFloat(style.paddingLeft) + parseFloat(style.paddingRight) <= el.clientWidth;
  });
  expect(fits).toBeTruthy();
});

test('account profile protects a draft and catches password mismatch', async ({ page }) => {
  await setup(page, 'customer');
  await page.route('**/api/v1/bookings/journeys**', route => route.fulfill({
    json: { code: 0, data: { list: [], total: 0, counts: { active: 0, receipt: 0, complete: 0 } } },
  }));
  await page.route('**/api/v1/users/profile', route => route.fulfill({ json: { code: 0, data: { nickname: '静心', gender: 'unknown', region: '杭州' } } }));
  await page.route('**/api/v1/auth/account', route => route.fulfill({ json: { code: 0, data: { username: 'reader88', usernameChangeDays: 30, emailVerified: true } } }));
  await page.goto('/c/profile');
  const header = page.locator('.profile-overview');
  await expect(header).toContainText('@reader88');
  await expect(header).not.toContainText(/用户\s*ID/i);
  await expect(header.locator('.profile-quick-actions')).toHaveCount(0);
  await expect(header.getByRole('button', { name: '账号与安全' })).toHaveCount(0);
  const settings = page.locator('.profile-menu-row').filter({ hasText: '外观与语言' });
  await expect(settings.locator('+ button')).toHaveText('账号与安全');
  await header.getByText('@reader88', { exact: true }).click();
  const region = page.getByLabel('地区', { exact: true });
  await region.fill('苏州');
  await page.keyboard.press('Escape');
  await page.getByRole('button', { name: '继续编辑', exact: true }).click();
  await expect(region).toHaveValue('苏州');
  await page.getByRole('button', { name: '取消', exact: true }).click();
  await page.getByRole('button', { name: '放弃修改', exact: true }).click();
  await page.getByRole('button', { name: '账号与安全', exact: true }).click();
  await page.getByRole('button', { name: '修改密码', exact: true }).click();
  await page.getByLabel('新密码', { exact: true }).fill('test-input-one');
  await page.getByLabel('确认新密码', { exact: true }).fill('test-input-two');
  await expect(page.getByText('两次输入的新密码不一致')).toBeVisible();
  await expect(page.getByRole('button', { name: '确认修改' })).toBeDisabled();
  await page.keyboard.press('Escape');
  await page.setViewportSize({ width: 1280, height: 860 });
  await expect(page.locator('.profile-desktop-settings .language-settings + button')).toHaveText('账号与安全');
  await header.getByText('静心', { exact: true }).click();
  await expect(page.getByLabel('昵称', { exact: true })).toHaveValue('静心');
});

test('account profile separates master credentials from specialty edits', async ({ page }) => {
  await setup(page, 'master');
  const profile = { dharmaName: '明觉', authStatus: 'approved', manageBy: 'platform', bio: '法师简介', avatar: '', specialties: [] };
  let payload: unknown;
  await page.route('**/api/v1/admin/masters/profile', async route => {
    if (route.request().method() === 'PUT') payload = route.request().postDataJSON();
    await route.fulfill({ json: { code: 0, data: profile } });
  });
  await page.goto('/m/profile');
  await page.getByRole('button', { name: '专长管理' }).click();
  const dialog = page.getByRole('dialog', { name: '专长管理' });
  await expect(dialog.getByLabel('个人简介')).toHaveCount(0);
  await dialog.getByRole('button', { name: '祈福' }).click();
  await dialog.getByRole('button', { name: '保存修改' }).click();
  await expect(dialog).toHaveCount(0);
  expect(payload).toEqual({ specialties: ['祈福'] });
  await page.getByRole('button', { name: '个人资料' }).click();
  await expect(page.getByLabel('个人简介')).toHaveValue('法师简介');
});

test('guest login resumes the design across refresh without overwriting the account draft', async ({ page }) => {
  await setup(page);
  const accountDraft = JSON.stringify({ version: 1, beads: [bead, { ...bead, slotId: 'account-2' }], name: '账号原有草稿', wristSize: 180, allowance: 8 });
  await page.addInitScript(({ bead, accountDraft }) => {
    if (!localStorage.getItem('draft-fixture-seeded')) {
      localStorage.setItem('diy-studio-draft-v1:guest:new', JSON.stringify({ version: 1, beads: [bead], name: '登录前的设计', wristSize: 160, allowance: 8 }));
      localStorage.setItem('diy-studio-draft-v1:7:new', accountDraft); localStorage.setItem('draft-fixture-seeded', '1');
    }
  }, { bead, accountDraft });
  await page.route('**/api/v1/diy/materials', route => route.fulfill({ json: { code: 0, data: { list: [material] } } }));
  await authOptions(page);
  await page.route('**/api/v1/auth/login', route => route.fulfill({ json: { code: 0, data: { accessToken: token('customer'), refreshToken: 'fixture', userInfo: { userId: 7, nickname: '本地测试' } } } }));
  await page.goto('/c/diy/editor'); await expect(page.locator('.studio-stage-top small')).toHaveText('1 / 60 颗');
  await page.getByRole('button', { name: '保存设计', exact: true }).click(); await expect(page).toHaveURL(/\/c\/login\?redirect=/);
  expect(new URL(page.url()).searchParams.get('redirect')).toBe('/c/diy/editor?resume=guest');
  await page.getByLabel('邮箱／用户名', { exact: true }).fill('fixture'); await page.getByLabel('密码', { exact: true }).fill('fixture');
  await page.getByRole('textbox', { name: '图片验证码', exact: true }).fill('12345'); await page.getByRole('button', { name: '登录', exact: true }).click();
  await expect(page).toHaveURL(/\/c\/diy\/editor\?resume=guest$/); await expect(page.locator('.studio-stage-top small')).toHaveText('1 / 60 颗');
  await page.reload(); await expect(page.locator('.studio-stage-top small')).toHaveText('1 / 60 颗');
  await page.getByRole('button', { name: '保存设计', exact: true }).click(); await expect(page.getByRole('textbox', { name: '设计名称', exact: true })).toHaveValue('登录前的设计');
  expect(await page.evaluate(() => localStorage.getItem('diy-studio-draft-v1:7:new'))).toBe(accountDraft);
  await page.getByRole('button', { name: '继续编辑', exact: true }).click(); await page.goto('/c/diy/editor');
  await expect(page.locator('.studio-stage-top small')).toHaveText('2 / 60 颗');
});

test('unknown service prices are nonnumeric until the real catalogue arrives', async ({ page }) => {
  await setup(page); let release!: () => void; const gate = new Promise<void>(resolve => { release = resolve; });
  await page.route('**/api/v1/service-types', async route => { await gate; await route.fulfill({ json: { code: 0, data: { list: [{ code: 'S008', name: '求姻缘', priceRange: '¥100-500' }] } } }); });
  await page.goto('/c/services'); const card = page.getByRole('link').filter({ hasText: '求姻缘' });
  await expect(card).toContainText('查看报价'); await expect(card).not.toContainText('¥0'); release(); await expect(card).toContainText('¥100-500');
});

test('a public design guest draft is checked against its source revision before copying', async ({ page }) => {
  await setup(page, 'customer');
  const accountDraft = JSON.stringify({ version: 1, beads: [bead], name: '账号草稿保留', revision: 4 });
  await page.addInitScript(({ bead, accountDraft }) => {
    localStorage.setItem('diy-studio-draft-v1:guest:30', JSON.stringify({ version: 1, beads: [bead, { ...bead, slotId: 'edited-2' }], name: '游客修改后的作品', revision: 4 }));
    localStorage.setItem('diy-studio-draft-v1:7:30', accountDraft);
  }, { bead, accountDraft });
  const source = { id: 30, userId: '99', name: '公开源作品', revision: 4, status: 'public', designData: JSON.stringify({ version: 2, beads: [{ ...bead, position: 0, materialName: material.name }] }) };
  await page.route('**/api/v1/diy/materials', route => route.fulfill({ json: { code: 0, data: { list: [material] } } }));
  await page.route('**/api/v1/diy/designs/30', route => route.fulfill({ json: { code: 0, data: source } }));
  await page.route('**/api/v1/diy/designs/30/copy', route => route.fulfill({ json: { code: 0, data: { ...source, id: 31, userId: '7', revision: 1, status: 'private' } } }));
  await page.goto('/c/diy/editor?design=30&resume=guest');
  await expect(page.locator('.studio-stage-top small')).toHaveText('2 / 60 颗');
  await page.getByRole('button', { name: '保存设计', exact: true }).click();
  await expect(page.getByRole('textbox', { name: '设计名称', exact: true })).toHaveValue('游客修改后的作品');
  expect(await page.evaluate(() => localStorage.getItem('diy-studio-draft-v1:7:30'))).toBe(accountDraft);
});

test('initial home loading is not shown as empty business data', async ({ page }) => {
  await setup(page); let release!: () => void; const gate = new Promise<void>(resolve => { release = resolve; });
  await page.route(/\/api\/v1\/(intentions\/tags|temples|masters)(\?|$)/, async route => { await gate; await route.fulfill({ json: { code: 0, data: { list: [] } } }); });
  await page.goto('/c'); await expect(page.getByRole('status', { name: '加载心愿…' })).toBeVisible();
  await expect(page.getByText('暂无心愿入口', { exact: true })).toHaveCount(0); release(); await expect(page.getByText('暂无心愿入口', { exact: true })).toBeVisible();
});

test('decimal fees are preserved in wishes, master cards and consultation summaries', async ({ page }) => {
  await setup(page, 'customer');
  await page.route('**/api/v1/intentions?*', route => route.fulfill({ json: { code: 0, data: { list: [{ resourceType: 'master', sourceId: 'M7', title: '小数服务', subtitle: '', price: 9.9 }], tags: [], total: 1, page: 1, size: 30 } } }));
  await page.goto('/c/intentions/peace'); await expect(page.locator('.price')).toContainText('9.9');
  await page.route('**/api/v1/masters?*', route => route.fulfill({ json: { code: 0, data: { list: [{ id: 'M7', dharmaName: '小数咨询师', rating: 5, consultEnabled: true, consultFee: 9.9, manageBy: 'platform', serviceTags: [] }], total: 1 } } }));
  await page.goto('/c/masters'); await expect(page.getByText('咨询 ¥9.9', { exact: true })).toBeVisible();
  await page.route('**/api/v1/consultations/quote?*', route => route.fulfill({ json: { code: 0, data: { enabled: true, masterId: 'M7', masterName: '小数咨询师', consultFee: 9.9, validHours: 24, responseMinutes: 30 } } }));
  await page.goto('/c/masters/M7/consult'); await expect(page.locator('.stat strong').first()).toHaveText('¥9.9');
});

for (const channel of ['mock', 'stripe'] as const) {
  test('consultation confirms the price and displays the returned channel — ' + channel, async ({ page }) => {
    await setup(page, 'customer');
    const simulated = channel === 'mock';
    const order = { id: 'C7', masterId: 'M7', masterName: '本地咨询师', consultFee: 9.9, paymentStatus: 'pending', status: 'pending_payment', expiresAt: '2026-11-10', simulated: false };
    const payments: unknown[] = [];
    await page.route('**/api/v1/consultations/quote?*', route => route.fulfill({ json: { code: 0, data: { enabled: true, masterId: 'M7', masterName: '本地咨询师', consultFee: 9.9, validHours: 24, responseMinutes: 30 } } }));
    await page.route('**/api/v1/consultations', route => route.fulfill({ json: { code: 0, data: order } }));
    await page.route('**/api/v1/consultations/C7', route => route.fulfill({ json: { code: 0, data: { ...order, paymentStatus: 'success', status: 'active', simulated, conversationId: 'CHAT7' } } }));
    await page.route('**/api/v1/payments/checkout/quote', route => route.fulfill({ json: { code: 0, data: { amountCents: 990, stripeEnabled: !simulated, mockEnabled: simulated, experience: false } } }));
    await page.route('**/api/v1/payments/checkout', route => {
      payments.push(route.request().postDataJSON());
      return route.fulfill({ json: { code: 0, data: { id: 1, paymentNo: 'P7', status: 'success', channel } } });
    });
    await page.goto('/c/masters/M7/consult');
    await page.getByRole('button', { name: '确认并开始咨询', exact: true }).click();
    const dialog = page.getByRole('dialog', { name: simulated ? '确认模拟支付' : '确认支付', exact: true });
    await expect(dialog.getByText('¥9.90', { exact: true })).toBeVisible();
    expect(payments).toEqual([]);
    await dialog.getByRole('button', { name: simulated ? '确认模拟支付' : '前往 Stripe 支付', exact: true }).click();
    await expect(page.getByRole('heading', { name: '咨询已开通', exact: true })).toBeVisible();
    expect(payments).toEqual([{ orderType: 'consultation', orderNo: 'C7', expectedCents: 990, channel }]);
    await expect(page.getByText(simulated ? '模拟支付' : 'Stripe 银行卡', { exact: true })).toBeVisible();
    await expect(page.getByText(simulated ? 'Stripe 银行卡' : '模拟支付', { exact: true })).toHaveCount(0);
    await expect(page.getByText('模拟支付（测试）', { exact: true })).toHaveCount(0);
  });
}

test('courtyard starts the advertised sample separately from a resized draft', async ({ page }) => {
  await setup(page, 'customer');
  const catalog = [
    { ...material, name:'小叶紫檀圆珠', unitPrice:28 },
    { ...material, id:5, name:'青金石', materialType:'stone', unitPrice:25 },
    { ...material, id:14, name:'弹力绳', shape:'cord', category:'cord', unitPrice:2 },
  ];
  await page.route('**/api/v1/diy/materials?*', route => route.fulfill({ json: {code:0, data:{list:catalog, total:catalog.length}} }));
  await page.goto('/c/courtyard#courtyard-gift');
  const start = page.getByRole('link',{name:/用这款开始设计/});
  await expect(start).toContainText('414.00');
  await start.click();
  await page.locator('.studio-fit-suggest').click();
  await page.getByRole('button',{name:/调至 20 颗/}).click();
  await expect(page.locator('.studio-footer')).toContainText('517.00');
  await page.goto('/c/courtyard#courtyard-gift');
  await expect(page.locator('.courtyard-drafts')).toContainText('20 颗');
  await start.click();
  await expect(page.locator('.studio-footer')).toContainText('414.00');
  await page.goto('/c');
  await expect(page.locator('.home-continue[href^="/c/diy"]')).toHaveCount(0);
  await page.locator('.home-plaza-shortcut').click();
  await expect(page.locator('.diy-draft-resume')).toContainText('20 颗');
  await page.locator('.diy-draft-resume').click();
  await expect(page.locator('.studio-footer')).toContainText('517.00');
});

test('AI suggests only a ready topic and fills it without sending the draft', async ({page}) => {
  await setup(page, 'customer');
  const outgoing: string[] = [];
  page.on('request', req => {
    if (req.method() === 'POST' && new URL(req.url()).pathname.startsWith('/api/v1/ai/')) outgoing.push(req.url());
  });
  await page.route('**/api/v1/ai/topics', route => route.fulfill({json:{code:0,data:[
    {code:'bazi', title:'八字排盘', ready:true, chapters:[], priceCents:1200, inputSchema:{fields:[]}},
    {code:'dream',title:'周公解梦',ready:false}
  ]}}));
  await page.goto('/c/ai?view=chat');
  const input = page.getByRole('textbox',{name:'输入问题',exact:true});
  await input.fill('昨晚梦见一条河');
  await expect(page.locator('.ai-question-guide a[href="/c/ai/examples/dream"]')).toBeVisible();
  await expect(page.locator('.ai-question-guide a[href="/c/ai/topics/dream"]')).toHaveCount(0);
  const draft = '想看看八字，工作方向怎么选？';
  await input.fill(draft);
  await page.locator('.ai-question-guide a[href="/c/ai/topics/bazi"]').click();
  await expect(page.locator('label textarea:visible')).toHaveValue(draft);
  expect(new URL(page.url()).search).toBe('');
  expect(outgoing).toEqual([]);
});

test('AI only offers recorded tool calls and preserves citations without token diagnostics', async ({ page }) => {
  await setup(page, 'customer');
  const list = [{
    id: 30, sessionId: 10, runId: 7, role: 'assistant', status: 'completed', content: '你好，欢迎提问。',
    createdAt: '2026-12-14 20:56:00', model: 'test-chat', toolTraceCount: 0, promptTokens: 5600, completionTokens: 786,
    agent: { toolCalls: 2, context: { estimatedInputTokens: 39052, window: 1000000, outputBudget: 2048 },
      references: [{ citation: 1, title: '节气示例', source: '公开示例', text: '保留的原文', locator: '第一章', revision: 1 }] },
  }];
  let reads = 0;
  await page.route('**/api/v1/ai/sessions/10/messages?*', route => route.fulfill({ json: { code: 0, data: { list, total: 1 } } }));
  await page.route('**/api/v1/ai/sessions/10/messages/*/trace*', route => { reads++; return route.abort(); });
  await page.goto('/c/ai?session=10');
  const row = page.locator('.ai-message-row.is-assistant');
  await expect(row).toContainText('你好，欢迎提问。');
  await expect(row.locator('.ai-agent-details')).toHaveCount(0);
  await expect(row).not.toContainText(/处理过程|Token|未调用工具|上下文估算/);
  await row.getByText('来源 1 · 节气示例').click();
  await expect(row.getByText('保留的原文')).toBeVisible();
  expect(reads).toBe(0);
});

test('AI pairs real tool inputs and outputs in order and retries only the trace read', async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 760 });
  await setup(page, 'customer');
  const list = [{ id: 31, sessionId: 10, runId: 8, role: 'assistant', status: 'completed', content: '这是计算结果。',
    createdAt: '2026-12-14 20:56:00', toolTraceCount: 4, agent: { toolCalls: 5 } }];
  const tools = [
    { id: 1, tool: 'bazi', status: 'completed', arguments: { birthPlace: '[已提供]', birthMinute: 0 }, resultSummary: '四柱命盘\n年柱　甲子\n' + '天'.repeat(240) + '末行' },
    { id: 2, tool: 'search_knowledge', status: 'completed', arguments: { query: '节气' }, resultSummary: '岁时 · 冬至' },
    { id: 3, tool: 'lookup_platform_catalog', status: 'completed', arguments: { kind: 'temple', date: '2026-12-22' }, resultSummary: '{"count":2,"status":"ready"}' },
    { id: 4, tool: 'search_knowledge', status: 'failed', arguments: { query: '冬至习俗' }, errorMessage: 'private-error', resultSummary: '' },
  ];
  await page.route('**/api/v1/ai/sessions/10/messages?*', route => route.fulfill({ json: { code: 0, data: { list, total: 1 } } }));
  let reads = 0;
  await page.route('**/api/v1/ai/sessions/10/messages/31/trace*', route => {
    expect(route.request().method()).toBe('GET');
    if (++reads === 1) return route.fulfill({ status: 503, json: { code: 50001 } });
    return route.fulfill({ json: { code: 0, data: { tools } } });
  });
  await page.goto('/c/ai?session=10');
  const panel = page.locator('.ai-agent-details'), summary = panel.locator('summary'), items = panel.locator('li');
  await expect(summary).toHaveText('查看工具调用 · 4 次');
  expect(reads).toBe(0);
  await summary.click();
  await panel.getByRole('button', { name: '重试' }).click();
  await expect(items).toHaveCount(4);
  await expect(items.nth(0)).toContainText('出生地 已隐去 · 分 0');
  await expect(items.nth(0)).toContainText('年柱　甲子');
  await expect(items.nth(0)).not.toContainText('末行');
  await items.nth(0).getByRole('button', { name: '展开输出' }).click();
  await expect(items.nth(0)).toContainText('末行');
  expect(await panel.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true);
  await items.nth(0).getByRole('button', { name: '收起输出' }).click();
  await expect(items.nth(1)).toContainText('检索词 节气');
  await expect(items.nth(1)).toContainText('岁时 · 冬至');
  await expect(items.nth(2)).toContainText('类别 寺院 · 日期 2026-12-22');
  await expect(items.nth(2)).toContainText('查到 2 项结果');
  await expect(items.nth(3)).toContainText('工具暂不可用');
  await expect(panel).not.toContainText(/private-error|Token/);
  await summary.click();
  await summary.click();
  await expect(items.first()).toBeVisible();
  expect(reads).toBe(2);
});

test('checkout keeps all 60 beads, price and long design name together on narrow screens', async ({ page }) => {
  await setup(page, 'customer');
  await page.setViewportSize({ width: 320, height: 780 });
  const name = '我的手串 · 白玉与檀木 ' + 'A'.repeat(40);
  const beads = Array.from({ length: 60 }, (_, i) => ({ ...bead, position: i, slotId: String(i) }));
  const design = { id: 1, userId: '7', name, status: 'draft', revision: 1, totalPrice: 600, designData: JSON.stringify({ version: 2, beads, wristSizeMm: 160 }) };
  await page.route('**/api/v1/diy/materials?*', route => route.fulfill({ json: { code: 0, data: { list: [material], total: 1 } } }));
  await page.route('**/api/v1/diy/designs/1', route => route.fulfill({ json: { code: 0, data: design } }));
  await page.route('**/api/v1/diy/designs', route => route.fulfill({ json: { code: 0, data: { id: 1, revision: 2 } } }));
  await page.route('**/api/v1/diy/orders/availability', route => route.fulfill({ json: { code: 0, data: { orderable: true, materialFee: 580, issues: [] } } }));
  await page.goto('/c/diy/editor?design=1');
  await page.getByRole('button', { name: /去定制/ }).click();
  await page.getByRole('button', { name: '保存并继续' }).click();
  const product = page.locator('.diy-checkout-product');
  await expect(product.locator('[data-slot-position]')).toHaveCount(60);
  await expect(product.locator('strong')).toHaveText(name);
  await expect(product).toContainText('60 颗 · 手围 16.0cm');
  await expect(product.locator('b')).toHaveText('¥580.00');
  await expect(page.locator('.diy-checkout-action strong')).toHaveText('¥580.00');
  expect(await product.evaluate(el => el.scrollWidth <= el.clientWidth + 1 && document.documentElement.scrollWidth <= innerWidth)).toBe(true);
});

test('closed growth is absent from profile and reservation, old links return to profile', async ({ page }) => {
  await setup(page, 'customer');
  await page.route('**/api/v1/payments/growth/**', route => route.fulfill({ json: { code: 40940, message: '成长服务暂未开放' } }));
  await page.route('**/api/v1/bookings/journeys?*', route => route.fulfill({ json: { code: 0, data: { list: [], total: 0, counts: { active: 0, receipt: 0, complete: 0, confirmed: 0, executing: 0, revision: 0 } } } }));
  await page.goto('/c/growth?tab=records');
  await expect(page).toHaveURL(/\/c\/profile$/);
  await expect(page.locator('.profile-stat')).toHaveCount(2);
  await expect(page.locator('a[href="/c/growth"]')).toHaveCount(0);
  await page.route('**/api/v1/temples/T002', route => route.fulfill({ json: { code: 0, data: { id: 'T002', name: '预约测试', rating: 5 } } }));
  await page.route('**/api/v1/temples/T002/services', route => route.fulfill({ json: { code: 0, data: { list: [{ id: 1, serviceCode: 'S009', serviceName: '测试服务', price: 68, status: 'on_shelf' }] } } }));
  await page.goto('/c/services/S009?templeId=T002');
  await expect(page.locator('.reservation-intro h1')).toHaveText('测试服务');
  await expect(page.locator('.growth-catalog-price,.growth-price-note')).toHaveCount(0);
  await expect(page.locator('.service-reservation')).not.toContainText(/成长服务暂未开放|等级价|重试/);
});

test('growth only mentions an earlier snapshot when showing a successful cached read', async ({ page }) => {
  await setup(page, 'customer');
  const levels = Array.from({ length: 5 }, (_, i) => ({ code: i + 1, name: '等级' + (i + 1), threshold: i * 100, goodsRateBps: 10000, serviceRateBps: 10000, couponMinimumCents: 0, couponValueCents: 0, benefit: '' }));
  const data = { total: 51, level: levels[0], levels, nextThreshold: 100, remaining: 49, pending: 0, monthlyEarned: 0, monthlyLimit: 100, badgeVisible: false, discountsEnabled: false, coupons: [], tasks: [] };
  let fail = true;
  await page.route('**/api/v1/payments/growth/overview', route => route.fulfill({ json: fail ? { code: 50001, message: '读取失败' } : { code: 0, data } }));
  await page.goto('/c/growth');
  const area = page.locator('.growth-content');
  await expect(area.getByRole('alert')).toHaveCount(1);
  await expect(area).not.toContainText('上次读取');
  fail = false;
  await area.getByRole('button', { name: '重试' }).click();
  await expect(area.locator('.growth-total')).toContainText('51');
  fail = true;
  await page.evaluate(() => window.dispatchEvent(new Event('askxuan:growth-changed')));
  await expect(area).toContainText('上次读取');
  await expect(area.locator('.growth-total')).toContainText('51');
  await expect(area.getByRole('alert')).toHaveCount(0);
});

test('a reservation only displays an active saving, then drops it on the next price check', async ({ page }) => {
  await setup(page, 'customer');
  await page.route('**/api/v1/temples/T002', route => route.fulfill({ json: { code: 0, data: { id: 'T002', name: '预约测试', rating: 5 } } }));
  await page.route('**/api/v1/temples/T002/services', route => route.fulfill({ json: { code: 0, data: { list: [{ id: 1, serviceCode: 'S009', serviceName: '测试服务', price: 68, status: 'on_shelf' }] } } }));
  let saving = 800;
  await page.route('**/api/v1/payments/growth/catalog/preview', route => {
    const selected = { kind: saving ? 'coupon' : 'normal', payableCents: 6800 - saving, discountCents: saving, estimatedGrowth: 0, lines: [{ amountCents: 6800, netCents: 6800 - saving, discountCents: saving }] };
    return route.fulfill({ json: { code: 0, data: { grossCents: 6800, reason: '', serverTime: 100, expiresAt: 130, snapshot: { level: { code: 1 }, ruleVersion: '1', offers: [selected], selected } } } });
  });
  await page.goto('/c/services/S009?templeId=T002');
  const offer = page.locator('.growth-catalog-price');
  await expect(offer).toContainText('券后价 ¥60.00');
  await expect(offer).toContainText('优惠 ¥8.00');
  saving = 0;
  await page.evaluate(() => window.dispatchEvent(new Event('askxuan:growth-changed')));
  await expect(offer).toHaveCount(0);
  await expect(page.locator('.service-reservation')).toContainText('68');
});

test('DIY refresh shares the title row, preserves the filter and distinguishes unpaid orders', async ({page}) => {
  await setup(page,'customer')
  const statuses:string[]=[]
  await page.route('**/api/v1/diy/orders?**', async route=>{
    const status=new URL(route.request().url()).searchParams.get('status')||''
    statuses.push(status)
    const paid={id:4,designId:1,orderNo:'DIY-A',paymentStatus:'success',status:'pending_review',totalFee:98}
    await route.fulfill({json:{code:0,data:{list:[paid,{...paid,id:5,orderNo:'DIY-B',paymentStatus:'pending'}]}}})
  })
  await page.goto('/c/diy/orders')
  await expect(page.getByText('已付款，待商城核对款式、用料和价格，确认后开始制作。')).toBeVisible()
  await expect(page.getByText('付款后，平台将核对款式、用料和价格。')).toBeVisible()
  const refresh=page.getByRole('button',{name:'刷新进度',exact:true})
  for(const width of [320,443,768,1024,1440]){
    await page.setViewportSize({width,height:860})
    const title=page.locator(width<900?'.order-center-page .flow-nav h1':'.order-center-content h1')
    await expect(title).toBeVisible()
    await expect(refresh).toHaveCount(1)
    // A resize can move the actions between the phone bar and desktop
    // column. Read both boxes during the same layout pass after fonts load.
    await page.evaluate(async()=>{ await document.fonts.ready })
    await expect(async () => {
      const { a, b } = await page.evaluate(() => {
        const heading = document.querySelector(innerWidth < 900 ? '.order-center-page .flow-nav h1' : '.order-center-content h1')
        const action = [...document.querySelectorAll<HTMLButtonElement>('.order-center-page button')]
          .find(item => item.textContent?.trim() === '刷新进度' || item.getAttribute('aria-label') === '刷新进度')
        return { a: action!.getBoundingClientRect().toJSON(), b: heading!.getBoundingClientRect().toJSON() }
      })
      expect(a.x).toBeGreaterThanOrEqual(b.x+b.width)
      expect(a.height).toBeGreaterThanOrEqual(44)
      expect(Math.abs(a.y+a.height/2-b.y-b.height/2)).toBeLessThan(3)
    }).toPass({timeout: 3000})
    expect(await page.evaluate(()=>document.documentElement.scrollWidth-innerWidth)).toBeLessThanOrEqual(1)
  }
  await page.setViewportSize({width:443,height:860})
  await page.getByRole('button',{name:'待处理',exact:true}).click()
  await expect.poll(()=>statuses.at(-1)).toBe('pending_review')
  const n=statuses.length
  await refresh.click()
  await expect.poll(()=>statuses.length).toBe(n+1)
  expect(statuses.at(-1)).toBe('pending_review')
})

for (const width of [320, 390, 768, 1366]) {
  test(`address editor keeps six persistent labels and equal actions at ${width}`, async ({ page }) => {
    await page.setViewportSize({width, height: 760});
    await setup(page, 'customer');
    const address = {id: 1, name: '本地样本', phone: '13800000000', province: '上海市', city: '上海市',
      district: '浦东新区', detail: '世纪大道一百号花园路东侧地下一层收件处', isDefault: true};
    await page.route('**/api/v1/users/addresses**', route => route.fulfill({json:{code:0,data:{list:[address],total:1}}}));
    await page.goto('/c/addresses');
    await expect(page.getByRole('button',{name:'默认地址'})).toHaveCount(0);
    await page.getByRole('button',{name:'编辑',exact:true}).click();
    const form = page.locator('.address-editor');
    for (const label of ['收货人姓名','手机号','省份','城市','区县','详细地址（街道/门牌）']) {
      const field = form.getByRole('textbox',{name:label,exact:true});
      await expect(field).toBeVisible();
      await expect(form.locator('label').filter({hasText:label})).toBeVisible();
      expect((await field.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    }
    await expect(form.getByLabel('收货人姓名')).toHaveValue(address.name);
    const buttons = form.getByRole('button');
    const bounds = await buttons.evaluateAll(items=>items.map(item=>item.getBoundingClientRect().width));
    expect(bounds).toHaveLength(2);
    expect(Math.abs(bounds[0]-bounds[1])).toBeLessThan(1);
    expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBeTruthy();
    await form.getByRole('button',{name:'取消'}).click();
    await expect(page.getByRole('button',{name:'编辑',exact:true})).toBeVisible();
  });
}
test('declining a booking removes the conflicting confirmation until the editor closes',async({page})=>{
  await page.setViewportSize({width:320,height:640});
  await setup(page,'master');
  await page.route('**/api/v1/admin/masters/bookings/1',route=>route.fulfill({json:{code:0,data:{
    id:'1', userId:'7', masterId:'1', bookingDate:'2027-01-16', timeSlot:'09:00-10:00', serviceName:'文化参访', status:'pending'
  }}}));
  await page.goto('/m/bookings/1');
  const confirm=page.getByRole('button',{name:'确认预约',exact:true});
  // The default empty-list fixture is malformed for fulfillment. It must
  // leave the booking and its actions usable while offering a retry.
  await expect(page.getByText('服务进度暂时无法读取',{exact:true})).toBeVisible();
  await expect(confirm).toBeVisible();
  await page.getByRole('button',{name:'驳回预约',exact:true}).click();
  await expect(confirm).toHaveCount(0);
  await expect(page.locator('#booking-cancel-reason')).toBeFocused();
  await page.locator('.booking-cancel-editor').getByRole('button',{name:'返回',exact:true}).click();
  await expect(confirm).toBeVisible();
});
test('unavailable master does not prompt a paid consultation or expose an unusable schedule',async({page})=>{
  await setup(page,'customer');
  await page.route('**/api/v1/masters/1',route=>route.fulfill({json:{code:0,data:{id:'1',templeId:'T1',dharmaName:'本地法师',rating:4.9}}}));
  await page.route('**/api/v1/temples/T1',route=>route.fulfill({json:{code:0,data:{id:'T1',name:'本地寺院',rating:4.9}}}));
  await page.goto('/c/masters/1/booking');
  await expect(page.getByText('该师傅暂未开放可预约服务')).toBeVisible();
  await expect(page.getByText('选择预约时间')).toHaveCount(0);
  await expect(page.getByRole('button',{name:/付费咨询/})).toHaveCount(0);
  await page.getByRole('button',{name:'找师傅',exact:true}).click();
  await expect(page).toHaveURL(/\/c\/masters$/);
});
test('master rating filter fits complete rows and reports the selection',async({page})=>{
  await setup(page,'master');
  await page.goto('/m/reviews');
  const filters=page.locator('.review-star-breakdown button');
  await expect(filters).toHaveCount(6);
  for(const width of [320,390,1440]){
    await page.setViewportSize({width,height:750});
    const layout=await filters.evaluateAll(items=>items.map(el=>el.getBoundingClientRect()));
    expect(new Set(layout.map(rect=>Math.round(rect.top))).size).toBe(width<360?2:1);
    expect(layout.every(rect=>rect.width>=44&&rect.height>=44)).toBeTruthy();
  }
  await filters.last().click();
  await expect(filters.last()).toHaveAttribute('aria-pressed','true');
});
