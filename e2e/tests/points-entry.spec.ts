import { test, expect, type Page } from '@playwright/test';

type SessionFixture = { token?: string | null; userId?: number | null; role?: string; language?: string; theme?: string };
const pointModes = [
  { tab: 'mall', label: '积分商城', traditionalLabel: '積分商城', detail: '积分商城', traditionalDetail: '積分商城' },
  { tab: 'wheel', label: '积分转盘', traditionalLabel: '積分轉盤', detail: '积分转盘', traditionalDetail: '積分轉盤' },
  { tab: 'pool', label: '积分奖池', traditionalLabel: '積分獎池', detail: '积分奖池', traditionalDetail: '積分獎池' },
] as const;
type PointTab = typeof pointModes[number]['tab'];
const pointsEntry = (page: Page, tab: PointTab = 'wheel') => page.locator(`.home-points-card[href="/c/points?tab=${tab}"]`);
const pointsTarget = (tab: PointTab) => `/c/points?tab=${tab}`;
const loginTarget = (tab: PointTab) => '/c/login?redirect=' + encodeURIComponent(pointsTarget(tab));
const isPointsAccount = (url: string) => new URL(url).pathname === '/api/v1/points';

async function setup(page: Page, options: SessionFixture = {}) {
  await page.addInitScript(options => {
    localStorage.setItem('askxuan-language', options.language || 'zh-Hans');
    localStorage.setItem('askxuan-theme', options.theme || 'light');
    if ('token' in options) {
      if (options.token) localStorage.setItem('h5_token', options.token);
      else localStorage.removeItem('h5_token');
      localStorage.setItem('h5-auth', JSON.stringify({ state: { token: options.token, role: options.role || 'customer', userId: options.userId === undefined ? 99026 : options.userId }, version: 0 }));
    }
  }, options);
  await page.route('**/fixture-home-banner.svg', route => route.fulfill({
    contentType: 'image/svg+xml', body: '<svg xmlns="http://www.w3.org/2000/svg" width="600" height="240"><rect width="600" height="240" fill="#674b37"/></svg>',
  }));
  await page.route('**/api/v1/**', async route => {
    const path = new URL(route.request().url()).pathname;
    let data: unknown = [];
    if (['/beliefs', '/intentions/tags', '/temples', '/masters', '/marketing/banners'].some(suffix => path.endsWith(suffix))) data = { total: 0, list: [] };
    if (path.endsWith('/beliefs')) data = { list: [
      { code: 'han_buddhism', name: '汉传佛教', summary: '慈悲与智慧并行' },
      { code: 'tibetan_buddhism', name: '藏传佛教', summary: '传承、修持与慈悲' },
      { code: 'theravada_buddhism', name: '南传佛教', summary: '戒、定、慧与日常修习' },
      { code: 'daoism', name: '道教', summary: '道法自然，清静修持' },
      { code: 'folk', name: '民间信仰', summary: '乡土传统与民俗传承' },
    ] };
    if (path.endsWith('/intentions/tags')) data = { list: [
      { code: 'peace', name: '求平安', landingType: 'aggregate' },
      { code: 'wealth', name: '求财运', landingType: 'aggregate' },
      { code: 'love', name: '求姻缘', landingType: 'aggregate' },
      { code: 'career', name: '事业发展', landingType: 'aggregate' },
      { code: 'study', name: '求学业', landingType: 'aggregate' },
      { code: 'taisui', name: '化太岁', landingType: 'aggregate' },
      { code: 'rite', name: '仪式服务', landingType: 'service' },
    ] };
    if (path.endsWith('/marketing/banners')) data = { total: 1, list: [{ id: 1, title: '首页活动', placement: 'customer_home', imageUrl: '/fixture-home-banner.svg', linkType: 'diy', linkValue: '', sort: 1, status: 'enabled', startTime: '', endTime: '' }] };
    if (path.endsWith('/diy/designs')) data = { total: 0, list: [], page: 1, size: 20 };
    if (path.endsWith('/auth/options')) data = { emailEnabled: true, agreementVersion: 'test' };
    if (path.endsWith('/auth/captcha')) data = { id: 'local-fixture', image: 'data:image/svg+xml,%3Csvg xmlns="http://www.w3.org/2000/svg"/%3E', expiresIn: 300 };
    if (path.endsWith('/auth/login')) data = { accessToken: 'local-only', refreshToken: 'local-refresh', userInfo: { userId: 99026, nickname: '测试' } };
    if (path.endsWith('/points')) data = { balance: 0 };
    await route.fulfill({ json: { code: 0, data } });
  });
}

async function login(page: Page) {
  await page.getByLabel('邮箱／用户名', { exact: true }).fill('test-user');
  await page.getByLabel('密码', { exact: true }).fill('test-password');
  // Local mocked proof only; no live challenge or account is involved.
  await page.getByRole('textbox', { name: '图片验证码', exact: true }).fill('12345');
  await page.locator('.account-submit').click();
}

async function assertDiyEntry(page: Page) {
  const diy = page.locator('.home-diy-section');
  await expect(diy.locator('.home-diy-entry')).toHaveAttribute('href', '/c/diy/editor');
  await expect(diy.locator('.home-plaza-shortcut')).toHaveAttribute('href', '/c/diy?tab=plaza');
  await expect(diy.locator('.home-diy-entry .wx-direction')).toHaveCount(0);
  await expect(diy.locator('.home-diy-entry-title')).not.toContainText(/[→↗›]/);
  const centerError = await diy.locator('.home-diy-entry-title').evaluate(el => {
    const range = document.createRange();
    range.selectNodeContents(el);
    const text = range.getBoundingClientRect(), button = el.getBoundingClientRect();
    return Math.abs(text.x + text.width / 2 - button.x - button.width / 2);
  });
  expect(centerError).toBeLessThanOrEqual(2);
  await expect(diy.locator('.home-plaza-shortcut [data-direction="next"]')).toHaveAttribute('aria-hidden', 'true');
  await expect(diy.locator('.home-plaza-shortcut')).toHaveAccessibleName(/^(设计广场|設計廣場)$/);
  const actions = diy.locator('.home-diy-row a');
  await expect(actions).toHaveCount(2);
  await expect(diy.locator('.home-diy-reward')).toBeVisible();
  await expect(diy.locator('a.home-diy-reward, a .home-diy-reward, button.home-diy-reward')).toHaveCount(0);
  await expect(diy.locator('a .home-diy-emblem')).toHaveCount(0);
  const targets = await actions.evaluateAll(nodes => nodes.map(a => a.getBoundingClientRect().toJSON()));
  for (const [i, box] of targets.entries()) {
    expect(box.height).toBeGreaterThanOrEqual(44);
    for (const other of targets.slice(i + 1)) {
      expect(Math.max(box.x - other.right, other.x - box.right, box.y - other.bottom, other.y - box.bottom)).toBeGreaterThanOrEqual(8);
    }
  }
  await expect(diy.locator('.home-diy-navigation, a[href="/c/diy?tab=mine"]')).toHaveCount(0);
}

async function assertPlazaHidden(page: Page) {
  const diy = page.locator('.home-diy-section');
  await expect(diy.locator('.home-diy-entry')).toBeVisible();
  await assertDiyEntry(page);
  await expect(diy.locator('.home-plaza-row, .home-designs, .home-design, .home-design-example, .home-plaza-example-label, .home-design-status')).toHaveCount(0);
  await expect(diy.getByRole('status')).toHaveCount(0);
  await expect(diy.getByRole('alert')).toHaveCount(0);
  await expect(diy.getByRole('button', { name: '重新加载', exact: true })).toHaveCount(0);
}

async function assertHomeLayout(page: Page, language: string) {
  const traditional = language === 'zh-Hant';
  const entries = page.locator('.home-core-entries > .home-core-entry');
  await expect(entries).toHaveCount(2);
  await expect(entries.locator('strong')).toHaveText(traditional ? ['找寺院', '找師傅'] : ['找寺院', '找师傅']);
  await expect(entries.nth(0)).toHaveAttribute('href', '/c/temples');
  await expect(entries.nth(1)).toHaveAttribute('href', '/c/masters');
  await expect(entries.locator('.home-core-copy > span, .home-core-arrow')).toHaveCount(0);
  await expect(page.locator('.home-belief-card, .home-belief-grid, .home-points-entry, .home-points-balance, .home-directory')).toHaveCount(0);
  const photos = entries.locator('img.wx-symbol');
  await expect(photos).toHaveCount(2);
  for (const photo of await photos.all()) {
    await expect(photo).toHaveAttribute('alt', '');
    await expect.poll(() => photo.evaluate(image => (image as HTMLImageElement).naturalWidth)).toBeGreaterThan(0);
  }
  const cards = await entries.evaluateAll(elements => elements.map(element => {
    const rect = element.getBoundingClientRect();
    const title = element.querySelector('strong')!;
    const label = title.getBoundingClientRect();
    const photo = element.querySelector<HTMLImageElement>('.wx-symbol')!;
    const art = photo.getBoundingClientRect();
    return {
      x: rect.x, y: rect.y, width: rect.width, height: rect.height, right: rect.right,
      image: photo.currentSrc, artHeight: art.height, artWidth: art.width, font: getComputedStyle(title).fontFamily,
      artFits: art.left >= rect.left && art.right <= rect.right && art.top >= rect.top && art.bottom <= rect.bottom,
      labelFits: label.left >= rect.left && label.right <= rect.right && label.top >= rect.top && label.bottom <= rect.bottom,
    };
  }));
  expect(new Set(cards.map(card => card.image)).size).toBe(2);
  for (const card of cards) {
    expect(Math.abs(card.width - cards[0].width)).toBeLessThan(1);
    expect(Math.abs(card.height - cards[0].height)).toBeLessThan(1);
    expect(card.height).toBeGreaterThanOrEqual(88);
    expect(card.height).toBeLessThanOrEqual(116);
    expect(card.x).toBeGreaterThanOrEqual(0);
    expect(card.right).toBeLessThanOrEqual(page.viewportSize()!.width);
    expect(card.artHeight).toBeGreaterThanOrEqual(44);
    expect(card.artWidth).toEqual(card.artHeight);
    expect(card.artFits).toBeTruthy();
    expect(card.labelFits).toBeTruthy();
  }
  expect(Math.abs(cards[0].y - cards[1].y)).toBeLessThan(1);
  expect(cards[1].x).toBeGreaterThanOrEqual(cards[0].right - 1);
  const visit = (await page.locator('.home-core-entries .online-prayer-link').boundingBox())!;
  expect(visit.x).toBeGreaterThanOrEqual(cards[1].right - 1);
  expect(visit.y).toBeCloseTo(cards[0].y, 0);
  expect(visit.height).toBeCloseTo(cards[0].height,0);
  expect(visit.width).toBeCloseTo(cards[0].width,0);
  await expect(page.locator('.home-core-entries .online-prayer-link img')).toHaveCSS('height', /^(44|48|52)px$/);
  expect(visit.x + visit.width).toBeLessThanOrEqual(page.viewportSize()!.width + 1);

  const wishHeading = page.locator('.home-intents-section > h2#home-intents-title');
  await expect(wishHeading).toHaveText(traditional ? '按心願辦' : '按心愿办');
  await expect(wishHeading).toHaveCSS('background-color', 'rgba(0, 0, 0, 0)');
  await expect(wishHeading).toHaveCSS('border-width', '0px');
  const wishes = page.locator('.home-wishes > a.home-intent');
  await expect(wishes).toHaveCount(7);
  expect(await wishes.evaluateAll(elements => elements.map(element => element.getAttribute('href')))).toEqual(
    ['peace', 'wealth', 'love', 'career', 'study', 'taisui', 'rite'].map(code => '/c/intentions/' + code));
  const wishRailElement = page.locator('section[aria-labelledby="home-intents-title"] > nav.home-wishes');
  await expect(wishRailElement).toHaveAttribute('aria-labelledby', 'home-intents-title');
  await expect(wishRailElement).toHaveCSS('overflow-x', 'auto');
  const wishRail = await wishRailElement.evaluate(element => {
    const cards = [...element.children].map(child => child.getBoundingClientRect());
    return { display: getComputedStyle(element).display, widths: cards.map(card => card.width), tops: cards.map(card => card.top), scrollWidth: element.scrollWidth, clientWidth: element.clientWidth };
  });
  expect(wishRail.display).toBe('flex');
  expect(wishRail.widths).toHaveLength(7);
  for (const width of wishRail.widths) expect(width).toBeCloseTo(wishRail.widths[0], 0);
  for (const top of wishRail.tops) expect(top).toBeCloseTo(wishRail.tops[0], 0);
  // Only the wishes scroll; the heading stays above the rail.
  if (page.viewportSize()!.width < 768) expect(wishRail.scrollWidth).toBeGreaterThan(wishRail.clientWidth);

  const diy = page.locator('.home-diy-entry');
  await expect(diy.locator('.home-diy-entry-title')).toContainText(traditional ? '開始設計' : '开始设计');
  await expect(page.locator('.home-diy-row .home-diy-reward')).toHaveText(traditional ? '創作返利' : '创作返利');
  await expect(diy.locator('.home-diy-description')).toHaveCount(0);
  const art = page.locator('.home-diy-row > img.home-diy-emblem');
  await expect.poll(() => art.evaluate(img => (img as HTMLImageElement).naturalWidth)).toBeGreaterThan(0);
  const action = (await diy.locator('.home-diy-entry-title').boundingBox())!;
  expect(action.x + action.width).toBeLessThanOrEqual((await art.boundingBox())!.x);
  for (const link of [diy, page.locator('.home-plaza-shortcut')]) {
    const box = (await link.boundingBox())!;
    expect(box.height).toBeGreaterThanOrEqual(52);
    expect(box.width).toBeGreaterThanOrEqual(128);
    expect(box.x+box.width).toBeLessThanOrEqual((await art.boundingBox())!.x);
  }
  expect(action.height).toBeGreaterThanOrEqual(52);
  await expect(page.locator('.home-points-section a[href*="tab=ledger"]')).toHaveCount(0);
  await assertPlazaHidden(page);

  const pointCards = page.locator('.home-points-grid > .home-points-card');
  await expect(pointCards).toHaveCount(3);
  await expect(pointCards.locator('.home-points-detail')).toHaveCount(0);
  for (const [index, mode] of pointModes.entries()) {
    await expect(pointCards.nth(index)).toHaveAttribute('href', pointsTarget(mode.tab));
    await expect(pointCards.nth(index)).toHaveAttribute('aria-label', traditional ? mode.traditionalLabel : mode.label);
    await expect(pointCards.nth(index).locator('strong')).toHaveText(traditional ? mode.traditionalLabel : mode.label);
  }

  await expect(page.locator('.home-promotions-window')).toBeVisible();
  const layout = await page.locator('.customer-home').evaluate(element => {
    const sections = [...element.querySelectorAll(':scope > .home-discovery-section')];
    const core = element.querySelector('.home-core-entries')!.getBoundingClientRect();
    const banner = element.querySelector('.home-promotions-window')!.getBoundingClientRect();
    const wishes = element.querySelector('section[aria-labelledby="home-intents-title"]')!.getBoundingClientRect();
    const diy = element.querySelector('.home-diy-row')!.getBoundingClientRect();
    return {
      ids: sections.map(section => section.getAttribute('aria-labelledby')),
      bounds: [banner, ...sections.map(section => section.getBoundingClientRect()), wishes, diy].map(rect => ({ left: rect.left, right: rect.right })),
      left: core.left, right: core.right, bannerBottom: banner.bottom, coreTop: core.top,
      headingFont: getComputedStyle(sections[0].querySelector('h2')!).fontFamily,
      surfaces: [...element.querySelectorAll('.home-core-entry, .home-intent, .home-diy-entry, .home-design, .home-points-card')].map(item => {
        const style = getComputedStyle(item);
        return { left: style.borderLeftWidth, right: style.borderRightWidth };
      }),
    };
  });
  expect(layout.ids).toEqual(['home-intents-title', 'home-diy-title', 'home-points-title', 'home-popular-title']);
  expect(layout.bannerBottom).toBeLessThanOrEqual(layout.coreTop);
  for (const bounds of layout.bounds) {
    expect(Math.abs(bounds.left - layout.left)).toBeLessThan(1);
    expect(Math.abs(bounds.right - layout.right)).toBeLessThan(1);
  }
  const popular = page.locator('.home-popular');
  const choices = popular.locator('button[aria-pressed]');
  await expect(choices).toHaveCount(2);
  await expect(choices.first()).toHaveAttribute('aria-pressed','true');
  await choices.last().click();
  await expect(choices.last()).toHaveAttribute('aria-pressed','true');
  await expect(popular.locator('a[href="/c/masters"]')).toBeVisible();
  await choices.first().click();
  await expect(popular.locator('a[href="/c/temples"]')).toBeVisible();
  const headings = await page.locator('#home-intents-title, #home-diy-title, #home-points-title').evaluateAll(elements => elements.map(element => {
    const style = getComputedStyle(element);
    return { x: element.getBoundingClientRect().left, color: style.color, font: style.font };
  }));
  expect(headings).toHaveLength(3);
  for (const heading of headings) expect(heading).toEqual(headings[0]);
  const prayer = page.locator('.online-prayer-link');
  await expect(prayer).toHaveCount(1);
  await expect(prayer).toHaveAccessibleName(traditional ? '線上祈福' : '在线祈福');
  await expect(prayer).toHaveAttribute('title', traditional ? '問玄·十方，在新視窗開啟' : '问玄·十方，在新窗口打开');
  await expect(page.locator('.home-core-entries .online-prayer-link')).toHaveAttribute('href', '/yunxiu/');
  await expect(prayer.locator('.wx-direction')).toHaveAttribute('data-direction','external');
  await expect(page.locator('.home-promotion[aria-hidden=false] .home-promotion-action .wx-direction')).toHaveAttribute('data-direction','next');
  await expect(page.locator('.online-prayer-link')).toHaveAttribute('target', '_blank');
  for (const surface of layout.surfaces) expect(surface).toEqual({ left: '0px', right: '0px' });
  for (const entry of await wishes.all()) expect(await entry.evaluate(element => element.scrollWidth <= element.clientWidth + 1)).toBeTruthy();
  await expect(wishHeading).toHaveCSS('font-weight', '600');
  await expect(wishHeading).toHaveCSS('font-family', /AskXuan Serif/);
  await expect(entries.first().locator('strong')).toHaveCSS('font-family', /AskXuan Serif/);
  await expect(diy.locator('.home-diy-entry-title')).toHaveCSS('font-family', /AskXuan Serif/);
  await expect(page.locator('.home-plaza-shortcut')).toHaveCSS('font-family', /AskXuan Serif/);
  await expect(wishHeading).toHaveCSS('font-size', '20px');
  await expect(page.locator('.h5-shell-brand .serif')).toHaveCSS('font-weight', '600');
  await expect(page.locator('.home-promotions-indicators')).toHaveCount(0);
  const title = (await wishHeading.boundingBox())!;
  const rail = (await wishRailElement.boundingBox())!;
  expect(title.x).toBeCloseTo(rail.x, 0);
  expect(title.y + title.height).toBeLessThanOrEqual(rail.y + 1);
  expect(await wishHeading.evaluate(el => el.clientHeight - parseFloat(getComputedStyle(el).paddingBottom))).toBe(28);
  if (page.viewportSize()!.width < 768) {
    const last = (await wishes.nth(4).boundingBox())!;
    expect(last.x + last.width).toBeCloseTo(rail.x + rail.width, 0);
    expect((await wishes.nth(5).boundingBox())!.x).toBeGreaterThanOrEqual(rail.x + rail.width - 1);
  }
  const pointsTitle = (await page.locator('#home-points-title').boundingBox())!;
  for (const item of await pointCards.all()) {
    const rect = (await item.boundingBox())!;
    expect(rect.height).toBeGreaterThanOrEqual(44);
    expect(rect.width).toBeGreaterThanOrEqual(44);
    expect(rect.y).toBeGreaterThanOrEqual(pointsTitle.y + pointsTitle.height);
    const art = item.locator('svg.points-art');
    await expect(art).toBeVisible();
    expect((await art.boundingBox())!.width).toBeGreaterThanOrEqual(44);
  }
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBeTruthy();
}

test('desktop search, promotions and 3D link share one home without a second venue directory', async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 900 });
  await setup(page);
  await page.goto('/c');
  await expect(page.locator('.web-top nav a')).toHaveCount(7);
  await expect(page.locator('.web-secondary')).toHaveCount(0);
  await page.locator('.web-top nav a[href="/c"]').hover();
  await expect(page.locator('.web-secondary')).toHaveCount(0);
  const mainHeight = (await page.locator('.web-nav').boundingBox())!.height;
  expect(mainHeight).toBeLessThanOrEqual(80);
  const prayer = page.locator('.online-prayer-link');
  await expect(prayer).toHaveCount(1);
  await expect(prayer).toHaveAccessibleName('在线祈福');
  await expect(prayer).toHaveAttribute('title', '问玄·十方，在新窗口打开');
  await expect(page.locator('.web-tools .online-prayer-link')).toHaveAttribute('href', '/yunxiu/');
  await expect(page.locator('.web-tools .online-prayer-link')).toHaveAttribute('target', '_blank');
  await expect(page.locator('.cover-hit a')).toHaveAttribute('href', '/c/diy');
  await expect(page.locator('.cover-caption strong')).toHaveText('首页活动');
  await expect(prayer.locator('.wx-direction')).toHaveAttribute('data-direction','external');
  await expect(page.locator('.cover-caption .wx-direction')).toHaveAttribute('data-direction','next');
  await expect(page.locator('.cover-controls')).toHaveCount(0);
  await page.locator('.web-top nav a[href="/c/ai"]').hover();
  await expect(page.locator('.web-secondary a[href="/c/ai/reports"]')).toBeVisible();
  expect((await page.locator('.web-nav').boundingBox())!.height).toBe(mainHeight);
  await page.locator('.lookup-tabs button').last().click();
  const input = page.locator('.lookup-area input');
  await expect(input).toHaveAttribute('placeholder', '输入师傅名、擅长或地区');
  await input.fill('明觉');
  await input.press('Enter');
  await expect(page).toHaveURL(url => url.pathname === '/c/masters' && url.searchParams.get('q') === '明觉');
  await page.goto('/c');
  await input.fill('杭州');
  await input.press('Enter');
  await expect(page).toHaveURL(url => url.pathname === '/c/temples' && url.searchParams.get('q') === '杭州');
});

test('desktop falls back to useful destinations when there are no live ads', async ({ page }) => {
  await setup(page);
  await page.setViewportSize({ width: 1024, height: 768 });
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.route('**/api/v1/marketing/banners**', route => route.fulfill({ json: {code: 0, data: {list: []}} }));
  await page.goto('/c');
  const banner = page.locator('.cover-hit a');
  await expect(banner).toHaveAttribute('href','/c/temples');
  await banner.press('ArrowRight');
  await expect(banner).toHaveAttribute('href','/c/diy/editor');
  await banner.press('ArrowRight');
  await expect(banner).toHaveAttribute('href','/c/ai/examples/bazi');
  await expect(page.locator('.cover-controls button')).toHaveCount(2);
});

test('home suppresses empty placements and keeps two promotions operable above the entries', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await setup(page);
  let count = 0;
  await page.route('**/api/v1/marketing/banners**', route => {
    const list = ['ai', 'diy'].slice(0, count).map((linkType, i) => ({
      id: i + 1, title: ['问 AI', '制作手串'][i], placement: 'customer_home', imageUrl: '/fixture-home-banner.svg',
      linkType, linkValue: '', sort: i, status: 'enabled', startTime: '', endTime: '',
    }));
    return route.fulfill({ json: { code: 0, data: { list, total: count } } });
  });
  await page.goto('/c');
  await expect(page.locator('.home-intent')).toHaveCount(7);
  await expect(page.locator('.home-promotions')).toHaveCount(0);
  await expect(page.locator('.home-feature a[aria-hidden=false]')).toHaveAttribute('href','/c/temples');
  count = 2;
  await page.reload();
  const banner = page.locator('.home-promotions');
  const active = banner.locator('a[aria-hidden=false]');
  await expect(page.locator('.home-feature')).toHaveCount(0);
  await expect(banner.locator('.carousel-dot')).toHaveCount(2);
  await expect(active).toHaveAttribute('href', '/c/ai');
  await active.press('ArrowRight');
  await expect(active).toHaveAttribute('href', '/c/diy');
  await expect(banner.locator('a[aria-hidden=true]')).toHaveAttribute('tabindex', '-1');
  await banner.locator('.carousel-dot').first().click();
  await expect(active).toHaveAttribute('href', '/c/ai');
});

for (const theme of ['light', 'dark']) for (const language of ['zh-Hans', 'zh-Hant']) for (const width of [320, 390, 509, 768]) {
  test(`confirmed homepage structure and guest redirect ${theme} ${language} ${width}`, async ({ page }) => {
    await page.setViewportSize({ width, height: 954 });
    await setup(page, { theme, language });
    let accountRequests = 0;
    page.on('request', request => { if (isPointsAccount(request.url())) accountRequests++; });
    await page.goto('/c');
    await expect(page.locator('html')).toHaveAttribute('data-theme', theme);
    await assertHomeLayout(page, language);
    if (theme === 'light' && language === 'zh-Hans' && width === 390) {
      const rail = page.locator('.home-wishes');
      const title = page.locator('#home-intents-title');
      await rail.hover();
      const titleX = await title.evaluate(element => element.getBoundingClientRect().left);
      await page.mouse.wheel(240, 0);
      await expect.poll(() => rail.evaluate(element => element.scrollLeft)).toBeGreaterThan(0);
      expect(await title.evaluate(element => element.getBoundingClientRect().left)).toBeCloseTo(titleX, 0);
    }
    expect(accountRequests).toBe(0);
    await pointsEntry(page).click();
    await expect(page).toHaveURL(new RegExp('/c/login\\?redirect=' + encodeURIComponent(pointsTarget('wheel')) + '$'));
    await expect(page.locator('.account-submit')).toBeVisible();
    expect(accountRequests).toBe(0);
  });
}

function designFixture(id: number, status = 'public') {
  return { id, name: `公开作品${id}`, status, userId: '99026', designData: JSON.stringify({ version: 1, wristSizeMm: 160,
    beads: Array.from({ length: 18 }, (_, position) => ({ position, materialId: 1, materialName: '紫檀', spec: '10mm', unitPrice: 1, subtype: 'main_bead', diameterMm: 10, colorHex: '694834', materialType: 'wood', textureKey: 'wood_grain', shape: 'round' })) }) };
}

for (const width of [442, 1280]) test(`homepage keeps one plaza link above four public designs at ${width}px`, async ({ page }) => {
  await page.setViewportSize({ width, height: width === 442 ? 667 : 900 });
  await setup(page);
  const list = [designFixture(9000, 'private'), ...[9001, 9002, 9003, 9004, 9005].map(id => designFixture(id)), designFixture(9006, 'withdrawn')];
  await page.route('**/api/v1/diy/designs**', route => route.fulfill({ json: { code: 0, data: { total: list.length, list } } }));
  await page.goto('/c');
  const designsRail = page.getByRole('group', { name: '设计广场推荐作品' });
  const designs = designsRail.locator('a.home-design');
  await expect(designs).toHaveCount(4);
  await expect(designsRail).toHaveAttribute('aria-label', '设计广场推荐作品');
  await expect(page.locator('.home-diy-section').getByText('广场精选', { exact: true })).toHaveCount(0);
  expect(await designs.evaluateAll(elements => elements.map(element => element.getAttribute('href')))).toEqual([9001, 9002, 9003, 9004].map(id => '/c/diy/' + id));
  await expect(page.locator('.home-design-example, .home-plaza-example-label')).toHaveCount(0);
  await expect(designs.locator('strong, small, p')).toHaveCount(0);
  const utilityHeights = await page.locator('.home-design')
    .evaluateAll(cards => cards.map(card => card.getBoundingClientRect().height));
  for (const height of utilityHeights) expect(height).toBeCloseTo(88, 0);
  for (const [index, design] of (await designs.all()).entries()) {
    await expect(design).toHaveAttribute('aria-label', `查看作品：公开作品${9001 + index}`);
    expect(await design.innerText()).toBe('');
    const rect = (await design.boundingBox())!;
    expect(rect.width).toBeCloseTo(104, 0);
  }
  const plaza = page.locator('.home-diy-row').getByRole('link', { name: '设计广场', exact: true });
  await expect(plaza).toHaveAttribute('href', '/c/diy?tab=plaza');
  await expect(designsRail.locator(':scope > *')).toHaveCount(4);
  await assertDiyEntry(page);
  await expect(page.locator('.home-diy-section a[href="/c/diy?tab=plaza"]')).toHaveCount(1);
  const rail = await designsRail.evaluate(element => {
    const items = [...element.children].map(child => child.getBoundingClientRect());
    return { display: getComputedStyle(element).display, tops: items.map(item => item.top), gap: items[1].left - items[0].right };
  });
  expect(rail.display).toBe('flex');
  for (const top of rail.tops) expect(top).toBeCloseTo(rail.tops[0], 0);
  expect(rail.gap).toBeCloseTo(12, 0);
  const diyTitle = (await page.locator('#home-diy-title').boundingBox())!;
  const entry = (await page.locator('.home-diy-row').boundingBox())!;
  const title = (await plaza.boundingBox())!;
  const works = (await designsRail.boundingBox())!;
  const wishes = (await page.locator('.home-intents-section').boundingBox())!;
  const points = (await page.locator('.home-points-section').boundingBox())!;
  const pointsGrid = (await page.locator('.home-points-grid').boundingBox())!;
  const pointsTitle = (await page.locator('#home-points-title').boundingBox())!;
  expect(pointsGrid.x).toBeCloseTo(pointsTitle.x,0);
  expect(pointsGrid.height).toBeGreaterThanOrEqual(80);
  expect(pointsGrid.y).toBeGreaterThanOrEqual(pointsTitle.y+pointsTitle.height);
  expect(works.x).toBeCloseTo(entry.x, 0);
  expect(works.x + works.width).toBeCloseTo(entry.x + entry.width, 0);
  expect(title.y + title.height).toBeLessThanOrEqual(works.y + 1);
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBeTruthy();
  if (width === 442) {
    const temples = (await page.locator('.home-popular').boundingBox())!;
    expect(entry.y).toBeGreaterThanOrEqual(wishes.y + wishes.height);
    expect(entry.y - (wishes.y + wishes.height)).toBeLessThan(32);
    expect(title.x).toBeCloseTo(diyTitle.x, 0);
    expect(works.y).toBeGreaterThanOrEqual(entry.y + entry.height - 1);
    expect(points.y).toBeGreaterThanOrEqual(works.y + works.height - 1);
    expect(temples.y).toBeGreaterThanOrEqual(points.y + points.height - 1);
    await designsRail.hover();
    await page.mouse.wheel(240, 0);
    await expect.poll(() => designsRail.evaluate(element => element.scrollLeft)).toBeGreaterThan(0);
    expect((await plaza.boundingBox())!.x).toBeCloseTo(title.x, 0);
  } else {
    const ai = (await page.locator('.desktop-question').boundingBox())!;
    expect(ai.y).toBeGreaterThanOrEqual(wishes.y + wishes.height);
    expect(entry.y).toBeGreaterThanOrEqual(ai.y + ai.height);
    expect(diyTitle.x).toBeGreaterThan(entry.x + entry.width * 0.4);
    expect(works.y).toBeGreaterThanOrEqual(entry.y + entry.height);
    expect(points.y).toBeGreaterThanOrEqual(works.y + works.height);
    expect(points.x).toBeCloseTo(entry.x, 0);
    await expect(page.locator('.search-cover .home-wishes a')).toHaveCount(7);
  }
  await plaza.click();
  await expect(page).toHaveURL(/\/c\/diy\?tab=plaza$/);
});

test('homepage DIY lists stay reachable for guests and login returns to my designs without touching drafts', async ({ page }) => {
  await setup(page);
  const drafts = {
    'diy-studio-draft-v1:guest:new': '{ "version": 1, "name": "未保存草稿", "beads": [] }',
    'diy-studio-draft-v1:99026:new': '{ "version": 1, "name": "另一份草稿", "beads": [] }',
  };
  await page.addInitScript(drafts => { for (const [key, value] of Object.entries(drafts)) localStorage.setItem(key, value); }, drafts);
  let myRequests = 0, designWrites = 0, editorVisits = 0;
  await page.route('**/api/v1/diy/my-designs**', route => {
    myRequests++;
    return route.fulfill({ json: { code: 0, data: { total: 1, list: [designFixture(9020, 'private')], page: 1, size: 20 } } });
  });
  page.on('request', request => { if (new URL(request.url()).pathname.startsWith('/api/v1/diy/') && request.method() !== 'GET') designWrites++; });
  page.on('framenavigated', frame => { if (frame === page.mainFrame() && new URL(frame.url()).pathname === '/c/diy/editor') editorVisits++; });
  await page.goto('/c');
  await assertPlazaHidden(page);
  await page.locator('.home-plaza-shortcut').click();
  await expect(page).toHaveURL(/\/c\/diy\?tab=plaza$/);
  await expect(page.getByRole('tab', { name: '设计广场', exact: true })).toHaveAttribute('aria-selected', 'true');
  await expect(page.getByRole('heading', { name: '暂无公开作品', exact: true })).toBeVisible();
  expect(myRequests).toBe(0);

  await page.getByRole('tab', { name: '我的设计', exact: true }).click();
  await expect(page).toHaveURL(/\/c\/login\?redirect=%2Fc%2Fdiy%3Ftab%3Dmine$/);
  expect(myRequests).toBe(0);
  await login(page);
  await expect(page).toHaveURL(/\/c\/diy\?tab=mine$/);
  await expect(page.getByRole('tab', { name: '我的设计', exact: true })).toHaveAttribute('aria-selected', 'true');
  await expect(page.getByRole('link', { name: '编辑设计：公开作品9020', exact: true })).toBeVisible();
  expect(myRequests).toBeGreaterThan(0);
  expect(await page.evaluate(keys => Object.fromEntries(keys.map(key => [key, localStorage.getItem(key)])), Object.keys(drafts))).toEqual(drafts);
  expect(designWrites).toBe(0);
  expect(editorVisits).toBe(0);
});

test('signed-in DIY landing opens the saved list and starts a design only on request', async ({ page }) => {
  await setup(page, { token: 'local-only' });
  const authorizations: (string | undefined)[] = [];
  await page.route('**/api/v1/diy/my-designs**', route => {
    authorizations.push(route.request().headers().authorization);
    return route.fulfill({ json: { code: 0, data: { total: 1, list: [designFixture(9021, 'private')], page: 1, size: 20 } } });
  });
  await page.goto('/c');
  await page.locator('.home-plaza-shortcut').click();
  await expect(page).toHaveURL(/\/c\/diy\?tab=plaza$/);
  await page.getByRole('tab', { name: '我的设计', exact: true }).click();
  await expect(page).toHaveURL(/\/c\/diy\?tab=mine$/);
  await expect(page.getByRole('tab', { name: '我的设计', exact: true })).toHaveAttribute('aria-selected', 'true');
  await expect(page.getByRole('link', { name: '编辑设计：公开作品9021', exact: true })).toHaveAttribute('href', '/c/diy/editor?design=9021');
  expect(authorizations.length).toBeGreaterThan(0);
  expect(authorizations.every(value => value === 'Bearer local-only')).toBeTruthy();
  await expect(page.locator('.diy-editor')).toHaveCount(0);
  await page.getByRole('link', { name: '开始设计', exact: true }).locator('.diy-studio-model').click();
  await expect(page).toHaveURL(/\/c\/diy\/editor$/);
  await expect(page.locator('.diy-editor')).toBeVisible();
});

test('homepage hides pending, failed and private-only plaza data and restores public works after reload', async ({ page }) => {
  await setup(page);
  let phase: 'pending' | 'failed' | 'private' | 'public' = 'pending';
  let started = false, release!: () => void;
  const pending = new Promise<void>(resolve => { release = resolve; });
  const isDesignResponse = (url: string) => new URL(url).pathname === '/api/v1/diy/designs';
  await page.route('**/api/v1/diy/designs**', async route => {
    started = true;
    if (phase === 'pending') await pending;
    if (phase === 'failed') return route.fulfill({ status: 503, json: { code: 500, message: '暂时不可用' } });
    const list = phase === 'private' ? [designFixture(9000, 'private'), designFixture(9006, 'withdrawn')] : [designFixture(9001)];
    await route.fulfill({ json: { code: 0, data: { total: list.length, list } } });
  });
  await page.goto('/c');
  await expect.poll(() => started).toBe(true);
  const failedResponse = page.waitForResponse(response => isDesignResponse(response.url()) && response.status() === 503);
  try { await assertPlazaHidden(page); }
  finally { phase = 'failed'; release(); }
  await (await failedResponse).finished();
  await assertPlazaHidden(page);

  phase = 'private';
  const privateResponse = page.waitForResponse(response => isDesignResponse(response.url()) && response.status() === 200);
  await page.reload();
  await (await privateResponse).finished();
  await assertPlazaHidden(page);

  phase = 'public';
  await page.reload();
  const gallery = page.locator('.home-diy-section');
  await expect(gallery.locator('a.home-design')).toHaveCount(1);
  await expect(gallery.locator('a.home-design')).toHaveAttribute('href', '/c/diy/9001');
  await expect(gallery.getByRole('group', { name: '设计广场推荐作品' })).toBeVisible();
  await expect(gallery.getByRole('link', { name: '设计广场', exact: true })).toHaveAttribute('href', '/c/diy?tab=plaza');
  await expect(gallery.locator('.home-design-example, .home-plaza-example-label, .home-design-status')).toHaveCount(0);
});

for (const outcome of [0, 871, 'failed'] as const) {
  test(`points center distinguishes pending and ${outcome}`, async ({ page }) => {
    const theme = outcome === 871 ? 'dark' : 'light';
    await setup(page, { token: 'local-only', theme });
    let release!: () => void, accountRequests = 0;
    const pending = new Promise<void>(resolve => { release = resolve; });
    await page.route('**/api/v1/points', async route => {
      accountRequests++;
      await pending;
      await route.fulfill(outcome === 'failed'
        ? { status: 503, json: { code: 500, message: '暂时不可用' } }
        : { json: { code: 0, data: { balance: outcome } } });
    });
    // The mall keeps the account card visible without the wheel's separate account loader.
    await page.goto('/c/points?tab=mall');
    await expect.poll(() => accountRequests).toBeGreaterThan(0);
    try {
      await expect(page.locator('.points-account-value')).toHaveText('—');
      await expect(page.getByRole('status', { name: '正在加载积分内容', exact: true })).toBeVisible();
    } finally { release(); }
    await expect(page.locator('.points-skeletons')).toHaveCount(0);
    if (outcome === 'failed') {
      await expect(page.locator('.points-account-value')).toHaveText('—');
      await expect(page.getByRole('alert')).toContainText('暂时不可用');
      await expect(page.getByRole('button', { name: '重新加载', exact: true })).toBeVisible();
      await expect(page.locator('.points-account-value')).not.toHaveText('0');
    } else {
      await expect(page.locator('.points-account-value')).toHaveText(String(outcome));
      await expect(page.getByRole('alert')).toHaveCount(0);
    }
    // The balance sits on the page surface, with the same paper and ink as other subpages.
    const account = page.locator('.points-account-card');
    await expect(account).toHaveCSS('background-color', 'rgba(0, 0, 0, 0)');
    await expect(page.locator('.h5-screen')).toHaveCSS('background-color', theme === 'light' ? 'rgb(248, 246, 239)' : 'rgb(21, 30, 32)');
    await expect(account.locator('.points-account-value')).toHaveCSS('font-family', /AskXuan Inter/);
    await expect(account.locator('.points-account-value')).toHaveCSS('color', theme === 'light' ? 'rgb(33, 105, 88)' : 'rgb(133, 210, 188)');
    await expect(account.locator('img.wx-symbol')).toHaveAttribute('src','/brand/cinnabar-v1/icons/coin.svg');
  });
}

for (const mode of pointModes) {
  test(`signed-in ${mode.label} entry opens ${mode.detail}`, async ({ page }) => {
    await setup(page, { token: 'local-only' });
    let accountRequests = 0;
    page.on('request', request => { if (isPointsAccount(request.url())) accountRequests++; });
    await page.goto('/c');
    await expect(pointsEntry(page, mode.tab)).toHaveAttribute('href', pointsTarget(mode.tab));
    expect(accountRequests).toBe(0);
    await pointsEntry(page, mode.tab).click();
    await expect(page).toHaveURL(new RegExp('/c/points\\?tab=' + mode.tab + '$'));
    await expect(page.getByRole('tab', { name: mode.detail, exact: true })).toHaveAttribute('aria-selected', 'true');
    await expect(page.locator('.points-account-value')).toHaveText('0');
    expect(accountRequests).toBeGreaterThan(0);
  });

  test(`guest ${mode.label} entry preserves ${mode.detail} after login`, async ({ page }) => {
    await setup(page);
    let accountRequests = 0;
    page.on('request', request => { if (isPointsAccount(request.url())) accountRequests++; });
    await page.goto('/c');
    await pointsEntry(page, mode.tab).click();
    await expect(page).toHaveURL(new RegExp('/c/login\\?redirect=' + encodeURIComponent(pointsTarget(mode.tab)) + '$'));
    await expect(page.locator('.account-submit')).toBeVisible();
    expect(accountRequests).toBe(0);
    await login(page);
    await expect(page).toHaveURL(new RegExp('/c/points\\?tab=' + mode.tab + '$'));
    await expect(page.getByRole('tab', { name: mode.detail, exact: true })).toHaveAttribute('aria-selected', 'true');
    await expect(page.locator('.points-account-value')).toHaveText('0');
    expect(accountRequests).toBeGreaterThan(0);
  });
}

test('guest login returns to the selected points record without requesting an account first', async ({ page }) => {
  await setup(page);
  let accountRequests = 0;
  page.on('request', request => { if (isPointsAccount(request.url())) accountRequests++; });
  await page.goto('/c/points?tab=ledger');
  await expect(page).toHaveURL(/\/c\/login\?redirect=%2Fc%2Fpoints%3Ftab%3Dledger$/);
  expect(accountRequests).toBe(0);
  await login(page);
  await expect(page).toHaveURL(/\/c\/points\?tab=ledger$/);
  await expect(page.getByRole('tab', { name: '积分明细', exact: true })).toHaveAttribute('aria-selected', 'true');
  expect(accountRequests).toBeGreaterThan(0);
});

for (const fixture of [
  { name: 'missing token', token: null },
  { name: 'missing customer identity', token: 'local-only', userId: null },
  { name: 'non-customer role', token: 'local-only', role: 'master' },
]) {
  test(`incomplete persisted authentication can reach login: ${fixture.name}`, async ({ page }) => {
    await setup(page, fixture);
    let accountRequests = 0;
    page.on('request', request => { if (isPointsAccount(request.url())) accountRequests++; });
    await page.goto('/c/points');
    await expect(page).toHaveURL(/\/c\/login\?redirect=%2Fc%2Fpoints$/);
    await expect(page.locator('.account-submit')).toBeVisible();
    expect(accountRequests).toBe(0);
  });
}

test('home destinations remain stable through account changes and the points page guards guests', async ({ page }) => {
  await setup(page, { token: 'old-account' });
  let accountRequests = 0;
  page.on('request', request => { if (isPointsAccount(request.url())) accountRequests++; });
  await page.goto('/c');
  for (const mode of pointModes) await expect(pointsEntry(page, mode.tab)).toHaveAttribute('href', pointsTarget(mode.tab));
  for (const identity of [
    { token: 'new-account', userId: 99027, role: 'customer' },
    { token: 'new-account', userId: undefined, role: 'customer' },
    { token: 'new-account', userId: 99027, role: 'master' },
    { token: 'new-account', userId: 99027, role: 'customer' },
    { token: null, userId: undefined, role: null },
  ]) {
    await page.evaluate(async identity => {
      const { useAuthStore } = await import('/src/stores/auth.ts');
      if (identity.token) localStorage.setItem('h5_token', identity.token);
      else localStorage.removeItem('h5_token');
      useAuthStore.setState(identity);
    }, identity);
    for (const mode of pointModes) {
      await expect(pointsEntry(page, mode.tab)).toHaveAttribute('href', pointsTarget(mode.tab));
      await expect(pointsEntry(page, mode.tab)).toHaveAttribute('aria-label', mode.label);
    }
    expect(accountRequests).toBe(0);
  }
  await expect(page).toHaveURL(/\/c$/);
  await pointsEntry(page, 'mall').click();
  await expect(page.locator('.account-submit')).toBeVisible();
  expect(new URL(page.url()).pathname + new URL(page.url()).search).toBe(loginTarget('mall'));
  expect(accountRequests).toBe(0);
});

test('late balance from the previous account cannot replace the new account in the points center', async ({ page }) => {
  await setup(page, { token: 'old-account' });
  let release!: () => void, oldRequests = 0, accountRequests = 0;
  const pending = new Promise<void>(resolve => { release = resolve; });
  await page.route('**/api/v1/points', async route => {
    accountRequests++;
    const old = route.request().headers().authorization === 'Bearer old-account';
    if (old) { oldRequests++; await pending; }
    await route.fulfill({ json: { code: 0, data: { balance: old ? 871 : 0 } } });
  });
  await page.goto('/c/points?tab=mall');
  await expect.poll(() => oldRequests).toBeGreaterThan(0);
  try {
    await expect(page.locator('.points-account-value')).toHaveText('—');
    await page.evaluate(async () => {
      const { useAuthStore } = await import('/src/stores/auth.ts');
      localStorage.setItem('h5_token', 'new-account');
      useAuthStore.setState({ userId: 99027, token: 'new-account', role: 'customer' });
    });
    await expect(page.locator('.points-account-value')).toHaveText('0');
    const response = page.waitForResponse(r => isPointsAccount(r.url()) && r.request().headers().authorization === 'Bearer old-account');
    release();
    await (await response).finished();
    await page.evaluate(() => new Promise<void>(resolve => requestAnimationFrame(() => resolve())));
    await expect(page.locator('.points-account-value')).toHaveText('0');
  } finally { release(); }
  const beforeLogout = accountRequests;
  await page.evaluate(async () => {
    const { useAuthStore } = await import('/src/stores/auth.ts');
    localStorage.removeItem('h5_token');
    useAuthStore.setState({ token: null, userId: undefined, role: null });
  });
  await expect(page).toHaveURL(/\/c\/login\?redirect=%2Fc%2Fpoints%3Ftab%3Dmall$/);
  await expect(page.locator('.points-account-card')).toHaveCount(0);
  expect(accountRequests).toBe(beforeLogout);
});

for (const [width, height] of [[390, 568], [1280, 900]]) {
  test(`courtyard photo stays anchored and restores the guide at ${width}`, async ({ page }) => {
    await setup(page);
    await page.setViewportSize({ width, height });
    await page.goto('/c/courtyard#courtyard-park');
    const sheet = page.locator('.courtyard-sheet');
    const frame = sheet.locator('.courtyard-photo');
    const photo = sheet.locator('#courtyard-zone-photo');
    const zone = sheet.getByRole('button', { name: '藏传佛教区' });
    await zone.click();
    await expect(photo).toContainText('释迦佛堂');
    await sheet.evaluate(el => Promise.all(el.getAnimations().map(anim => anim.finished)));
    const bounds = await sheet.evaluate(el => {
      const rect = el.getBoundingClientRect();
      // On non-overlay scrollbars, the fixed containing block excludes the stable gutter.
      return { left: rect.left, right: document.documentElement.clientWidth - rect.right, width: rect.width };
    });
    if (width <= 680) {
      expect(bounds.left).toBeCloseTo(10, 0);
      expect(bounds.right).toBeCloseTo(10, 0);
    } else expect(bounds.width).toBeCloseTo(480, 0);
    const scroll = await sheet.evaluate(el => el.scrollTop = Math.min(36, el.scrollHeight - el.clientHeight));
    const initial = await frame.boundingBox();
    for (const back of ['button', 'history']) {
      await photo.click();
      await expect(sheet.getByRole('heading')).toHaveText('释迦佛堂');
      expect(await frame.boundingBox()).toEqual(initial);
      if (back === 'button') await sheet.getByRole('button', { name: '返回专区' }).click();
      else await page.goBack();
      await expect(photo).toBeFocused();
      await expect(zone).toHaveAttribute('aria-pressed', 'true');
      expect(await sheet.evaluate(el => el.scrollTop)).toBe(scroll);
      expect(await frame.boundingBox()).toEqual(initial);
    }
  });
}

for (const [width, height] of [[390, 844], [507, 870], [1280, 900]]) {
  test(`courtyard sheets cover and uncover on native scroll at ${width}`, async ({ page }) => {
    await setup(page, { theme: 'light', language: 'zh-Hans' });
    await page.setViewportSize({ width, height });
    await page.emulateMedia({ reducedMotion: 'no-preference' });
    await page.goto('/c/courtyard');
    const chapters = page.locator('.courtyard-chapter');
    await expect(chapters).toHaveCount(6);
    await expect(page.locator('.h5-shell-header nav')).toHaveCount(0);
    await expect(page.locator('.h5-shell-brand')).toHaveAttribute('href', '/c');
    const bounds = await page.evaluate(() => {
      const header = document.querySelector('.h5-shell-header')!;
      const left = header.firstElementChild!.getBoundingClientRect().left;
      const right = header.lastElementChild!.getBoundingClientRect().right;
      return [...document.querySelectorAll('.courtyard-spread')].map(spread => {
        const text = spread.querySelector('.courtyard-copy')!.getBoundingClientRect();
        const art = spread.querySelector('.courtyard-plate,.courtyard-study,.courtyard-points-list')!.getBoundingClientRect();
        return { start: text.left - left, end: art.right - right, apart: text.right <= art.left + 1 || text.bottom <= art.top + 1 };
      });
    });
    for (const box of bounds) {
      expect(Math.abs(box.start)).toBeLessThan(1.1);
      expect(Math.abs(box.end)).toBeLessThan(1.1);
      expect(box.apart).toBe(true);
    }
    await page.evaluate(() => {
      const next = document.querySelectorAll('.courtyard-chapter')[1];
      const old = document.querySelector('.courtyard-card')!;
      const pin = document.querySelector('.h5-shell-header')!.getBoundingClientRect().height;
      scrollTo({ top: scrollY + next.getBoundingClientRect().top - pin - old.getBoundingClientRect().height / 2, behavior: 'instant' });
    });
    const surfaces = () => page.evaluate(() => {
      const [first, second] = [...document.querySelectorAll('.courtyard-card')].map(el => el.getBoundingClientRect());
      const hit = (y: number) => document.elementFromPoint(innerWidth/2, y)?.closest('section')?.dataset.card;
      return { still: first.top, next: second.top, above: hit(second.top - 8), below: hit(second.top + 8) };
    });
    await expect.poll(async () => (await surfaces()).below).toBe('gift');
    const half = await surfaces();
    expect(half.above).toBe('ask');
    await page.evaluate(() => scrollBy({ top: -48, behavior: 'instant' }));
    await expect.poll(async () => (await surfaces()).next).toBeCloseTo(half.next + 48, 0);
    expect((await surfaces()).still).toBeCloseTo(half.still, 0);
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await expect(page.locator('.courtyard-card').first()).toHaveCSS('position', 'relative');
  });
}

test('the homepage design action goes directly to the editor; gallery remains separate', async ({ page }) => {
  await setup(page);
  await page.goto('/c');
  await assertDiyEntry(page);
  await page.locator('.home-diy-entry').click();
  await expect(page).toHaveURL(/\/c\/diy\/editor$/);
  await expect(page.locator('.diy-editor')).toBeVisible();
});

test('home keeps pending receipts and bracelet drafts stay in the signed-in customer workshop', async ({ page }) => {
  await setup(page, {token:'local-only', userId:99026});
  await page.addInitScript(() => {
    for (const [user,updatedAt] of [[99026,10],[99027,20]]) {
      localStorage.setItem('diy-studio-draft-v1:' + user + ':sample-' + user, JSON.stringify({
        version:1, name:'private-'+user, beads:Array(18).fill({}), updatedAt,
      }));
    }
  });
  let hasReceipt = true;
  await page.route('**/api/v1/bookings?*', route => {
    const url = new URL(route.request().url());
    const list = hasReceipt && url.searchParams.get('status') === 'pending_receipt'
      ? [{id:'B9',status:'pending_receipt',bookingDate:'2026-12-14',serviceName:'private-service',note:'private-note'}] : [];
    return route.fulfill({json:{code:0,data:{page:1,size:1,total:list.length,list}}});
  });
  await page.goto('/c');
  const task = page.locator('.home-continue');
  await expect(task).toHaveAttribute('href','/c/bookings/B9');
  await expect(task).not.toContainText('private-');
  hasReceipt = false;
  await page.reload();
  await expect(page.locator('.home-continue[href^="/c/diy"]')).toHaveCount(0);
  await page.locator('.home-plaza-shortcut').click();
  const resume = page.locator('.diy-draft-resume');
  await expect(resume).toHaveAttribute('href','/c/diy/editor?sample=99026');
  await expect(resume).toContainText('18 颗');
  await expect(resume).not.toContainText('private-');
  await page.getByRole('tab',{name:'我的设计'}).click();
  await expect(resume).toHaveCount(1);
  await expect(resume).toHaveAttribute('href','/c/diy/editor?sample=99026');
});

for (const width of [320, 463, 899, 900, 1237, 1440]) {
  test(`points have one records entrance and compact expandable rows at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 844 });
    await setup(page, { token: 'local-only' });
    const entries = [4, -2, 8].map((delta, i) => ({
      id: i + 1, kind: delta > 0 ? 'earn' : 'redeem', delta, balanceAfter: [14, 10, 12][i],
      createdAt: '2026-12-14T21:54:00+08:00', referenceNo: 'WX-RECORD-' + i,
    }));
    await page.route('**/api/v1/points/ledger**', r => r.fulfill({ json: { code: 0, data: entries } }));
    await page.route('**/api/v1/payments/simulated-rewards**', r => r.fulfill({json:{
      code:0,data:{mode:'simulation',points:0,rewardCents:0,orders:0,total:0,list:[]},
    }}));
    await page.goto('/c/points?tab=wheel');
    const account = page.locator('.points-account-card');
    await expect(account.getByRole('link')).toHaveCount(1);
    const history = account.getByRole('link', { name: '积分记录', exact: true });
    await expect(history).toHaveAttribute('href', '/c/points?tab=ledger');
    const desktop = width >= 900;
    await expect(page.getByRole('tablist',{name:'积分模式'})).toHaveAttribute('aria-orientation', desktop ? 'vertical' : 'horizontal');
    for (const [mode,empty] of [['积分转盘','暂无转盘活动'],['积分奖池','暂无奖池活动'],['积分商城','暂无积分商品']]) {
      await page.getByRole('tab', {name:mode,exact:true}).click();
      await expect(page.getByText(empty)).toBeVisible();
      await expect(page.locator('.points-quiet :is(a,button)')).toHaveCount(0);
      await expect(page.getByText(/随身平安卡|体验兑换|去积分商城/)).toHaveCount(0);
    }
    await expect(page.getByRole('tab', { name: '积分商城' })).toHaveAttribute('aria-selected', 'true');
    await history.click();
    const tabs = page.getByRole('tablist', { name: '记录类型' });
    await expect(tabs.getByRole('tab')).toHaveText(desktop ? ['积分明细','兑换记录','我的奖品'] : ['明细', '兑换', '奖品']);
    await expect(tabs).toHaveAttribute('aria-orientation', desktop ? 'vertical' : 'horizontal');
    expect(await tabs.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBeTruthy();
    const lines = page.locator('.points-ledger-item');
    await expect(lines).toHaveCount(3);
    await expect(page.getByRole('region', {name:'模拟积分'})).toBeVisible();
    if (desktop) {
      await expect(page.locator('.web-nav .h5-shell-brand')).toBeVisible();
      await expect(page.locator('.points-rail .sim-rewards')).toBeVisible();
      await expect(page.locator('.web-nav .flow-nav')).toHaveCount(0);
      const rules = page.getByRole('button',{name:'积分规则',exact:true});
      const lineCount = await rules.evaluate(el => {
        const text = document.createRange();
        text.selectNodeContents(el);
        return text.getClientRects().length;
      });
      expect(lineCount).toBe(1);
      await expect(page.locator('.points-column-head span')).toHaveText(['积分事项','时间','积分变动','余额']);
      const rail = (await tabs.boundingBox())!, row = (await lines.first().boundingBox())!;
      expect(rail.x + rail.width).toBeLessThan(row.x);
      const headers = await page.locator('.points-column-head span').evaluateAll(cells => cells.map(el => el.getBoundingClientRect().x));
      const data = await lines.first().locator('summary :is(strong,small)').evaluateAll(cells => cells.map(el => el.getBoundingClientRect().x));
      expect(data).toHaveLength(4);
      data.forEach((x, i) => expect(Math.abs(x-headers[i])).toBeLessThan(2));
    } else {
      await expect(page.locator('.points-rail,.points-column-head')).toHaveCount(0);
      await expect(page.locator('.points-content .sim-rewards')).toBeVisible();
    }
    expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBeTruthy();
    await expect(lines.locator('.points-entry-amount strong')).toHaveText(['+4', '-2', '+8']);
    const first = lines.first();
    const head = first.locator('summary');
    expect((await head.innerText()).match(/\+/g)).toHaveLength(1);
    const height = (await first.boundingBox())!.height;
    expect(height).toBeGreaterThanOrEqual(44);
    expect(height).toBeLessThanOrEqual(84);
    await expect(first.locator('code')).toBeHidden();
    await head.press('Enter');
    await expect(first.locator('code')).toHaveText('WX-RECORD-0');
    await expect(first.locator('code')).toBeVisible();
    await head.press('Enter');
    await expect(first.locator('code')).toBeHidden();
    await tabs.getByRole('tab', { name: '兑换记录' }).click();
    await expect(page).toHaveURL(/tab=orders/);
    await expect(page.getByText('暂无兑换记录')).toBeVisible();
    await expect(page.getByText('去积分商城')).toHaveCount(0);
    await page.getByRole('button', { name: '待发货', exact: true }).click();
    await expect(page.getByText('暂无兑换记录')).toBeVisible();
    await expect(page.getByText('去积分商城')).toHaveCount(0);
    await page.getByRole('button', { name: '返回', exact: true }).click();
    await expect(page.getByRole('tab', { name: '积分商城' })).toHaveAttribute('aria-selected', 'true');
  });
}

test('points show each draw once next to its debit, while public results stay in the pool', async ({page}) => {
  await page.setViewportSize({ width: 463, height: 954 });
  await setup(page, { token: 'local-only' });
  const draws = ['pending', 'lost', 'won'].map((outcome, i) => ({
    id: i+1, campaignId: 10+i, prizeId: 20+i, code: 'DRAW-'+i, title: '活动'+i,
    pointsSpent: 5, createdAt: 1785139200, outcome,
  }));
  const ledger = draws.map((draw, i) => ({
    id: 100+i, kind: i===1 ? 'reward_wheel' : 'reward_pool', delta: -5,
    balanceAfter: 30-i*5, referenceNo: draw.code, createdAt: '2026-12-14 21:54:00',
  }));
  await page.route('**/api/v1/points/ledger**', r => r.fulfill({ json: { code: 0, data: ledger } }));
  let fail = true;
  await page.route('**/api/v1/marketing/rewards/entries**', r => r.fulfill({
    json: fail ? { code: 503, message: 'unavailable' } : { code: 0, data: [...draws].reverse() },
  }));
  await page.route('**/api/v1/marketing/rewards/campaigns**', r => {
    const publicResults = new URL(r.request().url()).searchParams.get('kind') === 'draws';
    const prizes = [{id: 22, name:'已开奖礼盒', drawnAt:1785139200, awardedCount:1}, {id:23, name:'尚未开奖', phase:'open'}];
    return r.fulfill({json:{code:0, data: publicResults ? [{id:12, kind:'pool', prizes}] : []}});
  });
  await page.goto('/c/points?tab=ledger');
  const lines = page.locator('.points-ledger-item');
  await expect(lines).toHaveCount(3);
  fail = false;
  await page.getByRole('button', { name:'抽奖结果加载失败，点此重试' }).click();
  await expect(lines.locator('.points-outcome')).toHaveText(['等待开奖', '未中奖', '中奖']);
  await expect(lines.locator('.points-entry-amount strong')).toHaveText(['-5','-5','-5']);
  await lines.first().locator('summary').click();
  await expect(lines.first().getByRole('link')).toHaveAttribute('href','/c/rewards/10?prize=20');
  await lines.last().locator('summary').click();
  await lines.last().getByRole('link', {name:'我的奖品'}).click();
  await expect(page.getByRole('tab',{name:'我的奖品'})).toHaveAttribute('aria-selected','true');
  await page.goto('/c/points?tab=entries');
  await expect(page.getByRole('tab', {name:'积分明细'})).toHaveAttribute('aria-selected','true');
  await expect(page.getByRole('button', {name:'只看抽奖'})).toHaveAttribute('aria-pressed','true');
  await expect(page.locator('.reward-entry-row')).toHaveCount(3);
  await page.goto('/c/rewards?tab=draws');
  await expect(page.getByRole('tab', {name:'积分奖池'})).toHaveAttribute('aria-selected','true');
  await expect(page.getByRole('button', {name:'开奖公示'})).toHaveAttribute('aria-pressed','true');
  const announcements = page.locator('.reward-draw-record');
  await expect(announcements).toHaveCount(1);
  await expect(announcements).toHaveAttribute('href','/c/rewards/12?prize=22');
  await page.getByRole('button', { name:'全部奖池' }).click();
  await expect(announcements).toHaveCount(0);
  await page.getByRole('button', { name:'开奖公示' }).click();
  await expect(announcements).toHaveCount(1);
  await page.getByRole('link', {name:'积分记录'}).click();
  await expect(page.getByRole('button',{name:'开奖公示'})).toHaveCount(0);
  await page.getByRole('button',{name:'返回', exact:true}).click();
  await expect(page.getByRole('tab',{name:'积分奖池'})).toHaveAttribute('aria-selected','true');
});

test('DIY artwork, benefits and gaps are not links', async ({page}) => {
  await setup(page, { token:'local-only' });
  await page.setViewportSize({ width:390, height:844 });
  await page.goto('/c');
  const row=page.locator('.home-diy-row');
  await row.scrollIntoViewIfNeeded();
  for(const selector of ['img.home-diy-emblem','.home-diy-reward']) {
    const rect=(await row.locator(selector).boundingBox())!;
    await page.mouse.click(rect.x+rect.width/2,rect.y+rect.height/2);
    await expect(page).toHaveURL(/\/c$/);
  }
  const plaza=(await row.locator('.home-plaza-shortcut').boundingBox())!;
  const edit=(await row.locator('.home-diy-entry').boundingBox())!;
  await page.mouse.click(plaza.x+plaza.width/2,(plaza.y+edit.y+edit.height)/2);
  await expect(page).toHaveURL(/\/c$/);
});

test('popular temples and masters each have a swipeable rail',async({page})=>{
  await setup(page);
  await page.setViewportSize({width:390,height:844});
  for(const kind of ['temples','masters']){
    const list=Array.from({length:4},(_,i)=>({id:String(i+1),name:'寺院'+i,dharmaName:'师傅'+i,regionName:'杭州',rating:0,serviceTags:[],specialties:[]}));
    await page.route('**/api/v1/'+kind+'?**',route=>route.fulfill({json:{code:0,data:{list,total:4}}}));
  }
  await page.goto('/c');
  const area=page.locator('.home-popular');
  for(const kind of ['temples','masters']){
    await area.getByRole('button',{name:kind==='temples'?'热门寺院':'热门师傅'}).click();
    const rail=area.locator('.popular-strip');
    await expect(rail.locator('a')).toHaveCount(4);
    await expect(rail.locator('a').first()).toHaveAttribute('href','/c/'+kind+'/1');
    expect(await rail.evaluate(el=>el.scrollWidth>el.clientWidth&&el.scrollLeft===0)).toBeTruthy();
    await rail.hover();
    await page.mouse.wheel(240,0);
    await expect.poll(()=>rail.evaluate(el=>el.scrollLeft)).toBeGreaterThan(0);
  }
});

test('customer profile surfaces the receipt stage before opening orders',async({page})=>{
  await setup(page,{token:'local-only'});
  await page.setViewportSize({width:390,height:844});
  const list=['in_progress','pending_receipt'].map((status,id)=>({status,id:String(id+1),templeName:'灵隐寺',serviceName:'祈福'}));
  await page.route('**/api/v1/bookings/journeys**',r=>r.fulfill({json:{code:0,data:{list,total:2,counts:{active:1,receipt:1,complete:0}}}}));
  await page.goto('/c/profile');
  await expect(page.locator('.profile-overview .mobile-title')).toHaveCount(0);
  const progress=page.locator('.profile-progress');
  await expect(progress.locator('.profile-progress-latest b')).toHaveText('待确认回执');
  await expect(progress.locator('[aria-current=step]')).toHaveText('核对回执');
  await expect(progress.locator('.profile-progress-latest')).toHaveAttribute('href','/c/service-progress/2');
  await expect(progress.locator('.profile-progress-counts')).toContainText('待我确认 1');
  await expect(page.getByRole('button',{name:'外观与语言'})).toBeVisible();
});

test('a guest draft has one resume action inside the atelier and never replaces the homepage CTA',async({page})=>{
  await setup(page);
  await page.addInitScript(()=>{
    localStorage.setItem('diy-studio-draft-v1:guest:new',JSON.stringify({version:1,updatedAt:10,beads:Array(22).fill({})}));
    localStorage.setItem('diy-studio-draft-v1:99026:99',JSON.stringify({version:1,updatedAt:20,beads:Array(6).fill({})}));
  });
  await page.goto('/c');
  await expect(page.getByText('继续设计手串')).toHaveCount(0);
  await expect(page.locator('.home-diy-entry')).toHaveAttribute('href','/c/diy/editor');
  await page.locator('.home-plaza-shortcut').click();
  const resume=page.locator('.diy-draft-resume');
  await expect(resume).toHaveAttribute('href','/c/diy/editor');
  await expect(resume).toContainText('继续设计手串');
  await expect(resume).toContainText('22 颗');
  await expect(page.locator('.diy-plaza a[href="/c/diy/editor"]')).toHaveCount(1);
});
