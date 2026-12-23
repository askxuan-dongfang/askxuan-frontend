import { expect, test } from '@playwright/test';

for (const [width, height] of [[390, 844], [1440, 900]]) {
  test(`public report uses one reading column and accessible chapter navigation at ${width}px`, async ({page}) => {
    await page.setViewportSize({width, height});
    await page.emulateMedia({reducedMotion: 'reduce'});
    await page.route('**/api/v1/**', route => route.fulfill({json:{code:0,data:{list:[],total:0}}}));
    await page.goto('/c/ai/examples/bazi');
    const reader = page.locator('.sample-report');
    await expect(reader.getByRole('heading', {level:1})).toHaveText('八字排盘');
    await expect(reader.getByRole('heading', {name:'四柱命盘',exact:true})).toBeVisible();
    await expect(reader.locator('.sample-question')).toContainText('技术评审');
    await expect(reader.locator('.pillars article strong')).toHaveText(['己巳','丁丑','庚辰','辛巳']);
    await expect(reader.locator('.sample-prose table').first()).toHaveCSS('font-size','16px');
    await expect(reader.locator('.sample-prose p').first()).toHaveCSS('font-size','16px');
    await expect(reader.locator('.sample-report-lead')).toHaveCSS('font-size','16px');
    await expect(reader.locator('.sample-prose h2').first()).toHaveCSS('font-size','20px');
    await expect(reader.locator('.sample-prose h2').first()).toHaveCSS('font-family', /AskXuan Serif/);
    await expect(reader.locator('.sample-prose p').first()).toHaveCSS('font-family', /AskXuan Serif/);
    await expect(reader.locator('.pillars small').first()).toHaveCSS('font-size','13px');
    await expect(reader.locator('.sample-provenance').first()).toHaveCSS('font-size','13px');

    const geometry = await reader.evaluate(el => {
      const box = (selector: string) => el.querySelector(selector)!.getBoundingClientRect();
      return {
        left: [box('.sample-masthead h1').left, box('#sample-chart').left, box('.sample-prose').left],
        firstParagraph: box('.sample-prose p').top,
        tableBelow: box('#sample-appendix').top >= box('#sample-chart').bottom && box('#sample-chart').top >= box('.sample-prose').bottom,
        measure: box('.sample-prose').width,
        fits: el.scrollWidth === el.clientWidth && document.documentElement.scrollWidth <= innerWidth,
      };
    });
    expect(Math.max(...geometry.left) - Math.min(...geometry.left)).toBeLessThan(1);
    expect(geometry.firstParagraph).toBeLessThan(height);
    expect(geometry.measure).toBeLessThanOrEqual(660);
    expect(geometry.tableBelow && geometry.fits).toBeTruthy();

    const outline = reader.locator('.sample-outline details');
    if (width < 960) {
      await expect(outline).not.toHaveAttribute('open', '');
      await outline.locator('summary').press('Enter');
    }
    await outline.getByRole('link',{name:'事业与发展',exact:true}).press('Enter');
    await expect(reader.getByRole('heading',{name:'事业与发展',exact:true})).toBeFocused();
    if (width < 960) await expect(outline).not.toHaveAttribute('open','');
    expect(new URL(page.url()).hash).toBe('');

    const table = reader.locator('.report-data-table').first();
    await table.locator('summary').press('Enter');
    await expect(table.locator('tbody tr')).toHaveCount(4);
    await expect(table.locator('td').first()).toHaveCSS('font-size','16px');
    expect(await reader.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
    await reader.locator('.sample-related summary').click();
    await reader.locator('.sample-related').getByRole('link',{name:'姻缘合盘',exact:true}).click();
    await expect(reader.getByRole('heading',{level:1})).toHaveText('姻缘合盘');
    await expect(reader.locator('#sample-chart')).toHaveCount(0);
    await expect(reader.locator('.sample-appendix .pillars')).toHaveCount(2);
    await expect.poll(()=>reader.evaluate(el=>el.scrollTop)).toBeLessThan(2);
    await expect(page.getByRole('link',{name:'开始测算',exact:true})).toHaveAttribute('href','/c/ai/topics/marriage');
  });
}

test('traditional and English chapter links land on their translated report sections', async ({page}) => {
  await page.setViewportSize({width:320,height:690});
  await page.route('**/api/v1/**', route => route.fulfill({json:{code:0,data:{list:[],total:0}}}));
  for (const lang of ['zh-Hant','en']) {
    await page.goto('/c/ai/examples/ziwei');
    await page.evaluate(value=>localStorage.setItem('askxuan-language-customer',value),lang);
    await page.reload();
    const reader=page.locator('.sample-report');
    await expect(page.locator('html')).toHaveAttribute('lang',lang);
    await reader.locator('.sample-outline summary').click();
    const links=reader.locator('.sample-outline a[href^="#report-section-"]');
    const label=await links.first().innerText();
    await links.first().click();
    await expect(reader.getByRole('heading',{name:label,exact:true})).toBeFocused();
    const palace=reader.locator('.report-chart-items.palaces details').first();
    await palace.locator('summary').press('Enter');
    await expect(palace.locator('p')).toBeVisible();
    expect(await reader.evaluate(el=>el.scrollWidth<=el.clientWidth)).toBe(true);
  }
});
