import { expect, test, type Page } from '@playwright/test';
import { isBusinessMutation } from '../fixtures/business-mutation';

const design = {
  id: 31, userId: '42', name: '远山手串', authorName: '山间创作者', useCount: 8672,
  status: 'public', revision: 4, totalPrice: 595, fiveElements: ['wood'], meanings: ['peace'],
  designData: JSON.stringify({ version: 2, beads: [{ position: 0, materialId: 1, materialName: '木珠', unitPrice: 10, diameterMm: 10, color: '#77593d' }] }),
  publication: { id: 9, designRevision: 4, materialFee: 595 },
  publicationEligibility: { canPublish: true, reason: 'ready', message: '订单已付款，款式、用料和价格已确认。', orderId: 7 },
};
async function setup(page: Page, options: { many?: boolean; eligible?: boolean; longName?: boolean; portrait?: boolean; coverImage?: string } = {}) {
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await page.addInitScript(() => {
    localStorage.setItem('askxuan-language', 'zh-Hans');
    localStorage.setItem('askxuan-theme', 'light');
    localStorage.setItem('h5_token', 'fixture');
    localStorage.setItem('h5-auth', JSON.stringify({ state: { token: 'fixture', role: 'customer', userId: 42 }, version: 0 }));
  });
  let current = { ...design, ...(options.longName ? { name: '很长的作品名称也应保持卡片整齐清晰', authorName: '很长的真实作者昵称不会遮住使用次数' } : {}) };
  if (options.portrait) current.designData = JSON.stringify({ version: 2, wristSizeMm: 165, beads: Array.from({length:8}, (_,position) => ({
    position, materialId:position % 2 ? 1 : 4, materialName:position % 2 ? '檀木' : '白玉', diameterMm:10, shape:'round',
    colorHex:position % 2 ? '#713c32' : '#d3dfcd', materialType:position % 2 ? 'wood' : 'jade', textureKey:position % 2 ? 'wood_grain' : 'jade_cloud',
  })) });
  if (options.coverImage) Object.assign(current, {coverImage:options.coverImage});
  const reads: URL[] = [], writes: { path: string; body: any }[] = [];
  await page.route('**/api/v1/**', async route => {
    const req = route.request(), url = new URL(req.url()), path = url.pathname;
    if (isBusinessMutation(req.method(), path)) writes.push({ path, body: req.postDataJSON() });
    let data: unknown = { list: [], total: 0, count: 0 };
    if (path.endsWith('/chats/incoming-call')) data = { call: null };
    else if (path.endsWith('/diy/designs/31/status')) {
      const body = req.postDataJSON();
      current = { ...current, ...body.tags, revision: current.revision + 1 };
      data = current;
    } else if (path.endsWith('/diy/designs/31')) data = {
      ...current, publicationEligibility: options.eligible === false
        ? { canPublish: false, reason: 'payment_required', message: '订单尚未付款。', orderId: 7 }
        : current.publicationEligibility,
    };
    else if (path.endsWith('/diy/my-designs')) data = { list: [current], total: 1 };
    else if (path.endsWith('/diy/designs')) {
      reads.push(url);
      const rows = options.many ? [...Array.from({ length: 20 }, (_, i) => ({ ...design, id: i + 1, name: `金珠作品 ${i + 1}`, authorName: '另一位作者', fiveElements: ['metal'], meanings: ['career'] })), current] : [current];
      const keyword = url.searchParams.get('keyword') || '', element = url.searchParams.get('fiveElement'), meaning = url.searchParams.get('meaning');
      const filtered = rows.filter(row => (!keyword || `${row.name} ${row.authorName}`.includes(keyword)) && (!element || row.fiveElements.includes(element)) && (!meaning || row.meanings.includes(meaning)));
      const pageNo = Number(url.searchParams.get('page') || 1), size = Number(url.searchParams.get('size') || 20);
      data = { list: filtered.slice((pageNo - 1) * size, pageNo * size), total: filtered.length, page: pageNo, size };
    }
    await route.fulfill({ json: { code: 0, data } });
  });
  return { reads, writes };
}

for (const width of [320, 390, 1280]) test(`plaza keeps the primary action and author metadata readable at ${width}`, async ({ page }) => {
  await page.setViewportSize({ width, height: 954 }); await setup(page, { longName: true });
  await page.goto('/c/diy?tab=plaza');
  const action = page.getByRole('link', { name: '开始设计', exact: true });
  await expect(action).toBeVisible();
  const buttonBox = await action.boundingBox(); expect(buttonBox!.height).toBeGreaterThanOrEqual(56);
  const caption = action.locator('.diy-entry-options');
  await expect(caption.locator('li')).toHaveText(['3D 换珠','自由搭配']);
  const title = (await action.locator('strong').boundingBox())!;
  const options = (await caption.boundingBox())!;
  if (width < 900) expect(options.y).toBeGreaterThanOrEqual(title.y + title.height);
  else expect(options.x).toBeGreaterThanOrEqual(title.x + title.width);
  const card = page.locator('.diy-gallery-card');
  await expect(card).toContainText('很长的作品名称也应保持卡片整齐清晰');
  await expect(card).toContainText('很长的真实作者昵称不会遮住使用次数');
  await expect(card).toContainText('8672 次使用'); await expect(card).toContainText('健康平安');
  await expect(card).not.toContainText('595'); await expect(card).not.toContainText('颗');
  await expect(page.getByText(/把喜欢，串在一起|件已加载|灵感未完/)).toHaveCount(0);
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  const credit = await card.locator('.diy-gallery-credit').evaluate(element => {
    const [author, uses] = Array.from(element.children, child => child.getBoundingClientRect());
    const box = element.getBoundingClientRect();
    return {
      noOverlap: author.right <= uses.left + 1 || author.bottom <= uses.top + 1,
      fits: [author, uses].every(rect => rect.width > 0 && rect.left >= box.left - 1 && rect.right <= box.right + 1 && rect.top >= box.top - 1 && rect.bottom <= box.bottom + 1),
    };
  });
  expect(credit).toEqual({ noOverlap: true, fits: true });
});

test('desktop plaza filters and author search reach works beyond the loaded page', async ({ page }) => {
  await page.setViewportSize({width:1280,height:900});
  const { reads } = await setup(page, { many: true }); await page.goto('/c/diy?tab=plaza');
  await expect(page.locator('.diy-gallery-card')).toHaveCount(20);
  await expect(page.getByRole('heading', { name: '远山手串', exact: true })).toHaveCount(0);
  const elementToggle = page.getByRole('button', { name: /^五行/ });
  const meaningToggle = page.getByRole('button', { name: /^寓意/ });
  const elements = page.getByRole('group', { name: '五行', exact: true });
  const meanings = page.getByRole('group', { name: '寓意', exact: true });
  await expect(elementToggle).toHaveAttribute('aria-expanded', 'false');
  await expect(meaningToggle).toHaveAttribute('aria-expanded', 'false');
  const arrow=elementToggle.locator('svg[data-direction="disclose"]');
  await expect(arrow).toHaveAttribute('aria-hidden','true');
  await expect(arrow).toHaveCSS('transform','none');
  await expect(elements).toBeHidden();
  await expect(meanings).toBeHidden();
  await elementToggle.click();
  await expect(arrow).not.toHaveCSS('transform','none');
  await elements.getByRole('button', { name: '木', exact: true }).click();
  await expect(arrow).toHaveCSS('transform','none');
  await expect(elementToggle).toBeFocused();
  await expect(elementToggle).toContainText('木');
  await expect(elements).toBeHidden();
  await expect(page.locator('.diy-gallery-card')).toHaveCount(1);
  await expect(page.getByRole('heading', { name: '远山手串', exact: true })).toBeVisible();
  await elementToggle.click();
  await elements.getByRole('button', { name: '全部', exact: true }).click();
  await expect(page.locator('.diy-gallery-card')).toHaveCount(20);
  await page.getByRole('button', { name: /浏览更多作品/ }).click();
  await expect(page.locator('.diy-gallery-card')).toHaveCount(21);
  await elementToggle.click();
  await expect(arrow).not.toHaveCSS('transform','none');
  await elements.getByRole('button', { name: '木', exact: true }).click();
  await expect(arrow).toHaveCSS('transform','none');
  await expect(page.locator('.diy-gallery-card')).toHaveCount(1);
  await meaningToggle.click();
  await meanings.getByRole('button', { name: '健康平安', exact: true }).click();
  await expect.poll(() => reads.at(-1)?.searchParams.get('meaning')).toBe('peace');
  expect(reads.at(-1)?.searchParams.get('fiveElement')).toBe('wood');
  expect(reads.at(-1)?.searchParams.get('page')).toBe('1');
  await page.getByRole('searchbox', { name: '搜索作品名称、作者' }).fill('山间创作者');
  await expect.poll(() => reads.at(-1)?.searchParams.get('keyword')).toBe('山间创作者');
  await expect(page.locator('.diy-gallery-card')).toContainText('远山手串');
  await expect(page.locator('.diy-gallery-grid')).toHaveAttribute('aria-busy', 'false');
  const filteredUrl = page.url();
  const reloadErrors: string[] = [];
  page.on('pageerror', error => reloadErrors.push(error.message.slice(0, 180)));
  const reloaded = await page.reload();
  expect(reloaded?.ok(), 'The filtered gallery URL must serve the application').toBe(true);
  await expect(page).toHaveURL(filteredUrl);
  const grid = page.locator('.diy-gallery-grid');
  try {
    await expect(grid).toHaveAttribute('aria-busy', 'false');
  } catch (error) {
    // Only this local, synthetic gallery is printed. Do not dump session or network data.
    console.log('Gallery reload', reloaded?.status(), reloadErrors, await page.evaluate(() => ({
      page: document.body.innerText.slice(0, 250),
      loaded: document.readyState,
      root: document.querySelector('#root')?.childElementCount,
      styles: document.styleSheets.length,
      main: document.querySelector('.h5-main')?.firstElementChild?.className,
    })));
    throw error;
  }
  expect(reloadErrors).toEqual([]);
  await expect(page.locator('.diy-gallery-card')).toHaveCount(1);
  await expect(page.locator('.diy-gallery-card')).toContainText('远山手串');
  await expect(meaningToggle).toHaveAttribute('aria-expanded','false');
  await expect(meaningToggle).toContainText('健康平安');
  await expect(elementToggle).toContainText('木');
  await expect(page.getByRole('searchbox', {name:'搜索作品名称、作者'})).toHaveValue('山间创作者');
  await meaningToggle.focus();await page.keyboard.press('Enter');
  await meanings.getByRole('button', { name: '事业顺遂', exact: true }).click();
  await expect(page.getByText('暂无匹配作品', { exact: true })).toBeVisible();
  await page.getByRole('button', { name: '清除筛选', exact: true }).click();
  await expect(page.locator('.diy-gallery-card')).toHaveCount(20);
  expect(reads.at(-1)?.searchParams.get('page')).toBe('1');
  expect(reads.at(-1)?.searchParams.get('keyword')).toBeNull();
  expect(reads.at(-1)?.searchParams.get('fiveElement')).toBeNull();
  expect(reads.at(-1)?.searchParams.get('meaning')).toBeNull();
});

test('an unchanged published work can update and clear tags without saving a new design or placing an order', async ({ page }) => {
  const { writes } = await setup(page); await page.goto('/c/diy?tab=mine');
  await page.getByRole('button', { name: '编辑标签', exact: true }).click();
  const dialog = page.getByRole('dialog', { name: '编辑发布标签' }); await expect(dialog).toBeVisible();
  await expect(dialog.getByRole('button', { name: '木', exact: true })).toHaveAttribute('aria-pressed', 'true');
  await dialog.getByRole('button', { name: '金', exact: true }).click();
  await dialog.getByRole('button', { name: '助力学业', exact: true }).click();
  await dialog.getByRole('button', { name: '确认更新', exact: true }).click(); await expect(dialog).toBeHidden();
  expect(writes).toEqual([{ path: '/api/v1/diy/designs/31/status', body: { revision: 4, status: 'public', tags: { fiveElements: ['wood', 'metal'], meanings: ['peace', 'study'] } } }]);
  await page.getByRole('button', { name: '编辑标签', exact: true }).click();
  for (const name of ['木', '金', '健康平安', '助力学业']) await dialog.getByRole('button', { name, exact: true }).click();
  await dialog.getByRole('button', { name: '确认更新', exact: true }).click(); await expect(dialog).toBeHidden();
  expect(writes).toHaveLength(2);
  expect(writes[1]).toEqual({ path: '/api/v1/diy/designs/31/status', body: { revision: 5, status: 'public', tags: { fiveElements: [], meanings: [] } } });
  await expect(page.locator('.diy-gallery-card .diy-design-tags')).toHaveCount(0);
});

test('editing publication tags still requires the existing payment eligibility', async ({ page }) => {
  const { writes } = await setup(page, { eligible: false }); await page.goto('/c/diy?tab=mine');
  await page.getByRole('button', { name: '编辑标签', exact: true }).click();
  const dialog = page.getByRole('dialog', { name: '编辑发布标签' });
  await expect(dialog).toContainText('订单尚未付款。');
  await expect(dialog.getByRole('button', { name: '确认更新', exact: true })).toHaveCount(0);
  expect(writes).toEqual([]);
});

test('bracelet orders open directly on the order controls', async ({ page }) => {
  await setup(page); await page.goto('/c/diy/orders');
  await expect(page.getByRole('heading', { name: '订单中心', exact: true })).toBeVisible();
  await expect(page.getByText('心意成串，静候相逢', { exact: true })).toHaveCount(0);
  await expect(page.getByRole('button', { name: '全部', exact: true })).toBeVisible();
});

test('saved bracelet preview fits its actual beads and honors a supplied cover', async ({page}) => {
  await setup(page,{portrait:true,coverImage:'/sample/older-cover.webp'});
  let coverAvailable=true;
  await page.route('**/sample/older-cover.webp', route => coverAvailable
    ? route.fulfill({contentType:'image/svg+xml',body:'<svg xmlns="http://www.w3.org/2000/svg" width="120" height="120"><circle cx="60" cy="60" r="30" fill="green"/></svg>'})
    : route.fulfill({status:404}));
  await page.goto('/c/diy?tab=mine');
  const gallery=page.locator('.diy-gallery-card');
  await expect(gallery.locator('img.diy-design-cover')).toBeVisible();
  coverAvailable=false;await page.reload();
  const portrait=gallery.locator('svg.diy-bracelet-portrait');
  await expect(portrait).toBeVisible();
  const pieces=portrait.locator('[data-slot-position]');
  await expect(pieces).toHaveCount(8);
  const previews = portrait.locator('symbol image[href^="/assets/diy/previews/"]');
  await expect(previews.first()).toBeAttached();
  const decoded = await previews.evaluateAll(async nodes => Promise.all(nodes.map(async node => {
    const image = new Image();
    image.src = node.getAttribute('href')!;
    await image.decode();
    return image.naturalWidth > 0 && image.naturalHeight > 0;
  })));
  expect(decoded.length).toBeGreaterThan(0);
  expect(decoded.every(Boolean)).toBe(true);
  await expect(gallery.locator('canvas')).toHaveCount(0);
  const ring=await pieces.evaluateAll(nodes=>nodes.map(node=>{
    const m=(node as SVGGraphicsElement).transform.baseVal.getItem(0).matrix;
    return {index:Number(node.getAttribute('data-slot-position')),x:m.e,y:m.f,width:Number(node.querySelector('use')!.getAttribute('width'))};
  }).sort((a,b)=>a.index-b.index));
  ring.forEach((bead,i)=>{
    const next=ring[(i+1)%ring.length];expect(bead.index).toBe(i);
    expect(Math.hypot(bead.x-next.x,bead.y-next.y)/((bead.width+next.width)/2)).toBeLessThan(1.03);
  });
  await expect(page.locator('.diy-studio-model .diy-studio-bead').first()).toHaveCSS('animation-name','none');
  await page.emulateMedia({reducedMotion:'no-preference'});
  await expect(page.locator('.diy-studio-model .diy-studio-bead').first()).toHaveCSS('animation-name','diy-sample-turn');
});

test('design progress counts paid rewards separately from copies and reversals', async ({page}) => {
  const {writes} = await setup(page);
  await page.route('**/api/v1/payments/simulated-rewards**', route => route.fulfill({json:{code:0,data:{
    mode:'simulation',points:0,rewardCents:1200,orders:1,total:1,
    list:[{designId:31,baseCents:24000,points:0,rewardCents:1200,reversedPoints:0,refunded:false,createdAt:'2026-12-14 12:00:00'}],
  }}}));
  await page.route('**/api/v1/diy/creator-wallet?designId=31', route => route.fulfill({json:{code:0,data:{
    designId:31,groups:[
      {status:'pending',kind:'cash',orders:1,amountCents:1551},
      {status:'settled',kind:'cash',orders:2,amountCents:3102},
      {status:'cancelled',kind:'coupon',orders:1,amountCents:0},
    ],
  }}}));
  await page.goto('/c/diy?tab=mine');
  await page.getByRole('link',{name:'创作进度'}).click();
  const progress = page.getByRole('region',{name:'创作进度'});
  await expect(progress.locator('.design-stat').filter({hasText:'真实成交'}).locator('strong')).toHaveText('3');
  await expect(progress.locator('.design-stat').filter({hasText:'模拟返利'}).locator('strong')).toHaveText('¥12.00');
  await expect(progress).toContainText('¥31.02');
  await expect(progress).toContainText('已撤销');
  await expect(progress).not.toContainText('8672');
  expect(writes).toEqual([]);
});

for (const width of [320,477]) test('mobile gallery stages filters and keeps my designs search-free at '+width, async ({page})=>{
  await page.setViewportSize({width,height:844});
  const {reads,writes} = await setup(page,{many:true});
  await page.goto('/c/diy?tab=plaza');
  const search = page.getByRole('searchbox',{name:'搜索作品名称、作者'});
  const filter = page.getByRole('button',{name:'筛选',exact:true});
  const modal = page.getByRole('dialog',{name:'筛选作品',exact:true});
  const tiles = page.locator('.diy-gallery-card');
  await expect(tiles).toHaveCount(20);
  const toolbar = (await search.boundingBox())!;
  const trigger = (await filter.boundingBox())!;
  expect(trigger.height).toBeGreaterThanOrEqual(44);
  expect(Math.abs(toolbar.y + toolbar.height / 2 - trigger.y - trigger.height / 2)).toBeLessThan(2);
  await filter.click();
  const wood = modal.getByRole('button',{name:'木',exact:true});
  await wood.click();
  await page.keyboard.press('Escape');
  await expect(modal).toBeHidden();
  await expect(filter).toBeFocused();
  await expect(tiles).toHaveCount(20);
  await filter.click();
  await expect(wood).toHaveAttribute('aria-pressed','false');
  await wood.click();
  await modal.getByRole('button',{name:'健康平安',exact:true}).click();
  expect(reads.at(-1)?.searchParams.get('fiveElement')).toBeNull();
  await modal.getByRole('button',{name:'查看作品',exact:true}).click();
  await expect(modal).toBeHidden();
  await expect(tiles).toHaveCount(1);
  expect(reads.at(-1)?.searchParams.get('fiveElement')).toBe('wood');
  expect(reads.at(-1)?.searchParams.get('meaning')).toBe('peace');
  await search.fill('山间创作者');
  await expect.poll(()=>reads.at(-1)?.searchParams.get('keyword')).toBe('山间创作者');
  await page.getByRole('tab',{name:'我的设计'}).click();
  await expect(page.getByRole('searchbox')).toHaveCount(0);
  await expect(filter).toHaveCount(0);
  await expect(tiles).toHaveCount(1);
  await page.getByRole('tab',{name:'设计广场'}).click();
  await expect(search).toHaveValue('山间创作者');
  await filter.click();
  await expect(wood).toHaveAttribute('aria-pressed','true');
  await modal.getByRole('button',{name:'重置',exact:true}).click();
  await modal.getByRole('button',{name:'查看作品',exact:true}).click();
  await expect.poll(()=>reads.at(-1)?.searchParams.get('meaning')).toBeNull();
  await expect(search).toHaveValue('山间创作者');
  expect(writes).toHaveLength(0);
});
