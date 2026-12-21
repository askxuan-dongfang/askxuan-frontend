import {test,expect,type Page} from '@playwright/test';
const models=[{id:'deepseek-flash',name:'DeepSeek Flash',description:'文字与图片',supportsVision:true},{id:'deepseek-v4-pro',name:'DeepSeek V4 Pro',description:'文字对话 · 不支持图片',supportsVision:false}];
async function setup(page:Page,options:{fail?:boolean;image?:boolean;guest?:boolean}={}){
 if(!options.guest)await page.addInitScript(()=>{localStorage.setItem('h5_token','fixture');localStorage.setItem('h5-auth',JSON.stringify({state:{token:'fixture',role:'customer',userId:42},version:0}));});
 const state={fail:!!options.fail,models:[...models],sent:[] as any[],messages:options.image?[{id:1,sessionId:7,role:'user',content:'图片问题',attachments:[{mediaId:1,url:'/test.png'}],status:'completed'}]:[] as any[],calls:[] as string[]};
 await page.route('**/test.png',route=>route.fulfill({contentType:'image/png',body:Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=','base64')}));
 await page.route('**/api/v1/**',async route=>{
  const request=route.request(),path=new URL(request.url()).pathname;state.calls.push(path);
  let data:any={list:[],total:0};
  if(path.endsWith('/ai/models')){if(state.fail)return route.fulfill({status:503,json:{code:50301,message:'unavailable'}});data={list:state.models,defaultModel:'deepseek-flash',stale:false};}
  else if(path.endsWith('/ai/skills'))data={list:[{code:'general',name:'直接问事',inputSchema:{fields:[]}}]};
  else if(path.endsWith('/ai/topics')||path.endsWith('/ai/notes')||path.endsWith('/ai/reports'))data=[];
  else if(path.endsWith('/chats/incoming-call'))data={call:null};
  else if(path.endsWith('/chats/unread'))data={count:0};
  else if(path.endsWith('/ai/sessions')&&request.method()==='GET')data={list:state.messages.length?[{id:7,title:'测试问事',skillCode:'general',status:'active'}]:[],total:state.messages.length?1:0};
  else if((path.endsWith('/ai/sessions')||path.endsWith('/messages'))&&request.method()==='POST'){
   const body=request.postDataJSON();state.sent.push(body);
   state.messages.push({id:state.messages.length+1,sessionId:7,role:'user',content:body.question||body.content,status:'completed'});
   state.messages.push({id:state.messages.length+1,sessionId:7,role:'assistant',content:'隔离模型回答',model:state.models[0].id,status:'completed'});
   data={id:7,sessionId:7,messageId:state.messages.length,status:'completed'};
  }
  else if(path.endsWith('/ai/sessions/7/messages'))data={list:state.messages,total:state.messages.length};
  else if(path.endsWith('/stream'))return route.fulfill({contentType:'text/event-stream',body:'event: done\ndata: {}\n\n'});
  await route.fulfill({json:{code:0,data}});
 });return state;
}
const modelPicker = (page: Page) => page.getByRole('combobox', { name: /^选择 AI 模型/ });

for (const width of [390, 1360]) {
  test(`reading earlier answers pauses streaming scroll and reaching the bottom resumes at ${width}`, async ({ page }) => {
    await page.setViewportSize({ width, height: 844 });
    const state = await setup(page);
    await page.addInitScript(() => {
      const real = window.fetch.bind(window);
      window.fetch = async (url, params) => {
        if (!String(url).endsWith('/stream')) return real(url, params);
        return new Response(new ReadableStream({ start(controller) {
          window.addEventListener('answer-batch', event => {
            const n = (event as CustomEvent<number>).detail;
            const snapshot = Array.from({length:n}, (_, i) => '回答中的第 ' + (i+1) + ' 行。').join('\n\n');
            controller.enqueue(new TextEncoder().encode('event: delta\ndata: ' + JSON.stringify({ snapshot }) + '\n\n'));
          });
          document.documentElement.dataset.mockStream = 'ready';
        }}), { headers: { 'Content-Type':'text/event-stream' } });
      };
    });
    await page.goto('/c/ai?view=chat');
    await page.getByRole('textbox', { name: '输入问题' }).fill('阅读测试');
    await page.getByRole('button', { name: '发送', exact: true }).click();
    await page.waitForFunction(() => document.documentElement.dataset.mockStream === 'ready');
    const list = page.locator('.ai-message-list');
    const gap = () => list.evaluate(el => el.scrollHeight - el.clientHeight - el.scrollTop);
    // Scroll and send the next batch in one task, before the scroll event fires.
    const batch = async (lines: number, scroll: number) => {
      const top = await list.evaluate((el, {lines, scroll}) => {
        el.scrollTop += scroll;
        window.dispatchEvent(new CustomEvent('answer-batch', { detail: lines }));
        return el.scrollTop;
      }, { lines, scroll });
      await expect(list).toContainText('第 ' + lines + ' 行');
      return top;
    };
    await batch(42, 0);
    expect(await gap()).toBeLessThanOrEqual(2);
    const earlier = await batch(61, -420);
    expect(await list.evaluate(el => el.scrollTop)).toBeCloseTo(earlier, 0);
    expect(await gap()).toBeGreaterThan(420);
    await batch(87, 10000);
    expect(await gap()).toBeLessThanOrEqual(2);
    expect(state.sent).toHaveLength(1);
  });
}

for (const width of [375, 557, 768, 1440]) {
  test(`customers can ask and follow up without choosing a model at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    const state = await setup(page);
    await page.addInitScript(() => localStorage.setItem('askxuan:ai-model:42', 'deepseek-v4-pro'));
    await page.goto('/c/ai?view=chat');
    const question = page.getByRole('textbox', { name: '输入问题' });
    const send = page.getByRole('button', { name: '发送', exact: true });
    await expect(modelPicker(page)).toHaveCount(0);

    await question.fill('第一条问题');
    await send.click();
    await expect(page.getByText('隔离模型回答')).toBeVisible();
    expect(state.sent[0]).toMatchObject({ question: '第一条问题' });
    expect(state.sent[0]).not.toHaveProperty('model');

    await question.fill('后续问题');
    await question.press('Enter');
    await expect.poll(() => state.sent.length).toBe(2);
    expect(state.sent[1]).toMatchObject({ content: '后续问题' });
    expect(state.sent[1]).not.toHaveProperty('model');
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBeTruthy();
  });
}

test('text chat works when model metadata is unavailable', async ({ page }) => {
  const state = await setup(page, { fail: true });
  await page.goto('/c/ai?view=chat');
  await expect.poll(() => state.calls.some(path => path.endsWith('/ai/models'))).toBeTruthy();
  await page.getByRole('textbox', { name: '输入问题' }).fill('请直接用后台配置回答');
  await page.getByRole('button', { name: '发送', exact: true }).click();
  await expect(page.getByText('隔离模型回答')).toBeVisible();
  expect(state.sent[0]).not.toHaveProperty('model');
});

test('image history can be continued when the configured model supports images', async ({ page }) => {
  const state = await setup(page, { image: true });
  await page.goto('/c/ai?session=7');
  await expect(page.getByText('图片问题')).toBeVisible();
  await page.getByRole('textbox', { name: '输入问题' }).fill('继续分析刚才的图片');
  await page.getByRole('button', { name: '发送', exact: true }).click();
  await expect.poll(() => state.sent.length).toBe(1);
  expect(state.sent[0]).not.toHaveProperty('model');
});

test('a text-only configuration explains unavailable images while allowing text chat', async ({ page }) => {
  const state = await setup(page, { image: true });
  state.models = [models[1]];
  await page.goto('/c/ai?session=7');
  await expect(page.getByRole('status').filter({ hasText: '当前暂不支持图片问事' })).toBeVisible();
  await expect(page.getByRole('button', { name: '添加图片' })).toBeDisabled();
  await page.getByRole('textbox', { name: '输入问题' }).fill('继续分析刚才的图片');
  await expect(page.getByRole('button', { name: '发送', exact: true })).toBeDisabled();

  await page.getByRole('button', { name: '新建问事' }).click();
  await page.getByRole('textbox', { name: '输入问题' }).fill('新的文字问题');
  await page.getByRole('button', { name: '发送', exact: true }).click();
  await expect.poll(() => state.sent.length).toBe(1);
  expect(state.sent[0]).not.toHaveProperty('model');
});

test('guest never requests protected model catalog', async ({ page }) => {
  const state = await setup(page, { guest: true });
  await page.goto('/c/ai?view=chat');
  await expect(modelPicker(page)).toHaveCount(0);
  expect(state.calls.some(path => path.endsWith('/ai/models'))).toBeFalsy();
});

// A saved conversation must no longer take over the discovery entry.
test('discovery remains default and chat draft survives navigation',async({page})=>{
 await setup(page,{image:true});await page.goto('/c/ai');
 await expect(page.getByRole('heading',{name:'专题解读',exact:true})).toBeVisible();
 await expect(page.getByRole('textbox',{name:'输入问题'})).toBeHidden();
 await page.getByRole('link',{name:'问 AI',exact:true}).click();
 await page.getByRole('textbox',{name:'输入问题'}).fill('回到发现也保留');
 await page.getByRole('link',{name:'探索',exact:true}).click();
 await page.getByRole('link',{name:'问 AI',exact:true}).click();
 await expect(page.getByRole('textbox',{name:'输入问题'})).toHaveValue('回到发现也保留');
});

for(const [width,height] of [[320,568],[390,844],[667,375],[1440,900]])test(`responsive discovery topics and accessible chart links at ${width}`,async({page})=>{
 await page.setViewportSize({width,height});const state=await setup(page,{guest:true});await page.goto('/c/ai');
 const nav=page.getByRole('navigation',{name:'AI 问事导航'});
 const grid=page.getByRole('region',{name:'专题报告'}).locator('.ai-topic-grid');
 const tiles=grid.locator('a[href^="/c/ai/topics/"]');
 await expect(tiles).toHaveCount(12);
 const pro=grid.getByRole('link',{name:'紫微斗数 Pro',exact:true});
 await expect(pro).toHaveAttribute('href','https://ziwei.eliaukcloud.cn:8443/');
 await expect(pro).toHaveAccessibleName('紫微斗数 Pro');
 await expect(pro).toHaveAccessibleDescription('排盘、合盘与 AI 解读');
 await expect(grid.locator('a[href="/c/ai/topics/ziwei"]')).toHaveCount(1);
 await expect(page.locator('a[href="https://ziwei.eliaukcloud.cn:8443/"]')).toHaveCount(1);
 await expect(page.locator('.ai-direct-question,.ai-question-entry')).toHaveCount(0);
 if (width>=900) {
   await expect(page.locator('.web-secondary')).toHaveCount(0);
   await page.locator('.web-top a[href="/c/ai"]').hover();
   await expect(page.locator('.web-secondary')).toBeVisible();
 }
 await expect(nav.getByRole('link',{name:'问 AI',exact:true})).toHaveCount(1);
 const geometry=await nav.evaluate(node=>{
  const tabs=[...node.querySelectorAll('a')].map(el=>{
   const box=el.getBoundingClientRect(),label=document.createRange();label.selectNodeContents(el);const text=label.getBoundingClientRect();
   return {width:box.width,delta:Math.abs(text.left+text.width/2-box.left-box.width/2)};
  });
  const topics=document.querySelectorAll('.ai-topic-grid>a[href^="/c/ai/topics/"]');
  const last=topics[topics.length-1].getBoundingClientRect().bottom;
  const dock=document.querySelector('.h5-bottom-nav, .web-nav')!.getBoundingClientRect();
  return {tabs,last,limit:dock.top>innerHeight/2?dock.top:innerHeight,fits:document.documentElement.scrollWidth<=innerWidth};
 });
 if(width<900){
   const ask=page.locator('.mobile-ask');
   await expect(ask).toHaveAttribute('href','/c/ai?view=chat');
   expect((await ask.boundingBox())!.y).toBeLessThan((await tiles.first().boundingBox())!.y);
   const rects=await tiles.evaluateAll(items=>items.map(item=>item.getBoundingClientRect().toJSON()));
   for(const [i,rect] of rects.entries()){
     expect(rect.height).toBeGreaterThanOrEqual(44);
     expect(rect.x).toBeCloseTo(rects[i%4].x,0);
     expect(rect.y).toBeCloseTo(rects[i-i%4].y,0);
     if(i%4)expect(rect.x).toBeGreaterThanOrEqual(rects[i-1].right-1);
   }
   if(height>=800)expect(geometry.last).toBeLessThanOrEqual(geometry.limit+1);
   const chartLinks=grid.locator('.quick-plates .plate-links a');
   await expect(chartLinks).toHaveCount(5);
   expect((await chartLinks.first().boundingBox())!.y).toBeGreaterThanOrEqual(geometry.last);
   await expect(grid.locator('.quick-plates a[href^="https:"]')).toHaveCount(1);
   await expect(chartLinks.locator('img')).toHaveCount(5);
   await expect(page.getByRole('link',{name:'查看命盘',exact:true})).toHaveCount(0);
   await pro.scrollIntoViewIfNeeded();
   await expect(pro).toBeInViewport();
   expect(geometry.fits).toBeTruthy();expect(state.sent).toHaveLength(0);
   return;
 }
 for(const tab of geometry.tabs)expect(tab.width).toBeCloseTo(geometry.tabs[0].width,0);
 await page.keyboard.press('Escape');
 await expect(page.locator('.web-secondary')).toHaveCount(0);
 const feature=await pro.boundingBox(),firstTile=await tiles.first().boundingBox(),list=await grid.boundingBox();
 const heading=await page.getByRole('heading',{name:'专题解读',exact:true}).boundingBox();
 expect(feature!.y).toBeGreaterThanOrEqual(heading!.y+heading!.height);
 expect(feature!.x).toBeCloseTo(list!.x,0);expect(feature!.width).toBeCloseTo(list!.width,0);
 expect(firstTile!.y).toBeGreaterThan(feature!.y+feature!.height);
 expect(feature!.height).toBeGreaterThan(firstTile!.height+16);
 expect(parseFloat(await pro.locator('strong').evaluate(el=>getComputedStyle(el).fontSize))).toBeGreaterThanOrEqual(24);
 expect(geometry.last).toBeLessThanOrEqual(geometry.limit+1);expect(geometry.fits).toBeTruthy();expect(state.sent).toHaveLength(0);
});
test('the featured Pro topic remains available when the ordinary topic catalog fails',async({page})=>{
 await setup(page);
 await page.route('**/api/v1/ai/topics',route=>route.fulfill({status:503,json:{code:50301,message:'unavailable'}}));
 await page.goto('/c/ai');
 const topics=page.getByRole('region',{name:'专题报告'});
 const pro=topics.getByRole('link',{name:'紫微斗数 Pro',exact:true});
 const retry=topics.getByRole('button',{name:'专题暂未加载，请重试'});
 await expect(retry).toBeVisible();
 await expect(pro).toHaveAttribute('href','https://ziwei.eliaukcloud.cn:8443/');
 expect((await pro.boundingBox())!.y).toBeLessThan((await retry.boundingBox())!.y);
});
test('signed-in discovery and the AI tab keep unsent text in the same chat',async({page})=>{
 const state=await setup(page);await page.goto('/c/ai');
 await expect(page.locator('.ai-direct-question,.ai-question-entry')).toHaveCount(0);
 const nav=page.getByRole('navigation',{name:'AI 问事导航'});
 await nav.getByRole('link',{name:'问 AI',exact:true}).click();
 const question=page.getByRole('textbox',{name:'输入问题',exact:true});await question.fill('保留这一份草稿');
 await nav.getByRole('link',{name:'探索',exact:true}).click();
 await expect(question).toBeHidden();
 await nav.getByRole('link',{name:'问 AI',exact:true}).click();await expect(question).toHaveValue('保留这一份草稿');
 expect(state.sent).toHaveLength(0);
});
test('questions follow the newly assigned server model without a page reload', async ({ page }) => {
  const state = await setup(page);
  state.models = [{ id: 'mock', name: '本地模拟', description: '测试', supportsVision: false }];
  await page.goto('/c/ai?view=chat');
  await expect.poll(() => state.calls.some(path => path.endsWith('/ai/models'))).toBeTruthy();
  const question = page.getByRole('textbox', { name: '输入问题' });
  await question.fill('尚未提交的草稿');

  state.models = [models[0]];
  await expect(modelPicker(page)).toHaveCount(0);
  await expect(question).toHaveValue('尚未提交的草稿');
  await page.getByRole('button', { name: '发送', exact: true }).click();
  await expect(page.getByText('隔离模型回答')).toBeVisible();
  expect(state.sent[0]).toMatchObject({ question: '尚未提交的草稿' });
  expect(state.sent[0]).not.toHaveProperty('model');
  expect(state.messages.at(-1)?.model).toBe('deepseek-flash');
});
test('topic example is a read-only report and does not start a model request',async({page})=>{
 const state=await setup(page);await page.goto('/c/ai');
 await page.getByRole('link',{name:'示例报告',exact:true}).click();
 await expect(page.getByRole('heading',{name:'八字排盘',exact:true})).toBeVisible();
 await expect(page.getByRole('heading',{name:'四柱命盘',exact:true})).toBeVisible();
 expect(state.sent).toHaveLength(0);
 await page.getByRole('link',{name:'返回专题',exact:true}).click();
 await page.getByRole('link',{name:'问 AI',exact:true}).click();
 await page.getByRole('textbox',{name:'输入问题'}).fill('补充我的实际情况');
 await page.getByRole('button',{name:'发送',exact:true}).click();
 await expect.poll(()=>state.sent.length).toBe(1);expect(state.sent[0].question).toBe('补充我的实际情况');
});

for (const theme of ['light', 'dark']) test('AI tabs start at the top with a stable dock and local actions in ' + theme, async ({page}) => {
 await page.setViewportSize({width:390,height:844});
 await page.addInitScript(theme=>localStorage.setItem('askxuan-theme',theme),theme);
 const state=await setup(page);
 await page.route('**/api/v1/ai/charts**',r=>r.fulfill({json:{code:0,data:[]}}));
 await page.goto('/c/ai');
 const nav=page.getByRole('navigation',{name:'AI 问事导航'});
 const tabs=nav.getByRole('link');
 await expect(tabs).toHaveCount(4);
 let reference;
 for(const index of [0,1,2,3,0]){
   if(index||reference) await tabs.nth(index).click();
   await expect(tabs.nth(index)).toHaveAttribute('aria-current','page');
   await expect(page.locator('.ai-page > .mobile-title')).toHaveCount(0);
   await expect(page.getByRole('button',{name:'历史问事',exact:true})).toHaveCount(index===1?1:0);
   await expect(page.getByRole('button',{name:'新建问事',exact:true})).toHaveCount(index===1?1:0);
   await expect(page.getByRole('link',{name:'新建问事',exact:true})).toHaveCount(0);
   await expect(page.getByRole('button',{name:'新建命盘',exact:true})).toHaveCount(index===2?1:0);
   await expect(page.locator('.h5-bottom-nav a[aria-current=page]')).toHaveAttribute('href','/c/ai');
   await expect(page.locator('.h5-bottom-nav')).toBeVisible();
   await page.evaluate(async () => {
     await document.fonts.ready;
     await Promise.allSettled(document.getAnimations().filter(a=>a.effect?.getTiming().iterations===1 && Number(a.effect?.getTiming().duration)<500).map(a=>a.finished));
   });
   const shape=await nav.evaluate(el=>{
     const selected=el.querySelector('[aria-current=page]')!;
     const style=getComputedStyle(selected);
     return {lefts:[...el.children].map(a=>Math.round(a.getBoundingClientRect().left)),top:Math.round(el.getBoundingClientRect().top),
       height:el.clientHeight,ink:style.color,face:style.fontFamily,size:style.fontSize,
       background:getComputedStyle(el).backgroundColor};
   });
   expect(shape.top).toBe(0);
   expect(shape.size).toBe('16px');
   expect(shape.face).toContain('AskXuan Serif');
   if(index===0) {
     await expect(page.locator('.ask-topics-title h2')).toHaveCSS('font-family', /AskXuan Serif/);
     await expect(page.locator('.quick-plates h2')).toHaveCSS('font-family', /AskXuan Serif/);
   }
   if(index===2) {
     await expect(page.locator('.chart-space-head h2')).toHaveCSS('font-family', /AskXuan Serif/);
     await expect(page.getByRole('button',{name:'新建命盘',exact:true})).toHaveCSS('font-family', /AskXuan Serif/);
   }
   await expect(page.locator('.h5-main')).toHaveCSS('font-size','16px');
   expect(shape.height).toBeGreaterThanOrEqual(44);
   if(reference)expect(shape).toEqual(reference);
   else reference=shape;
 }
 expect(state.sent).toHaveLength(0);
});

test('mobile saved charts keep search and creation separate',async({page})=>{
 await page.setViewportSize({width:390,height:844});
 const state=await setup(page);
 const skills=['bazi','ziwei','tarot','liuyao'].map((code,i)=>({code,name:['八字排盘','紫微斗数','塔罗','六爻'][i],inputSchema:{fields:[]}}));
 await page.route('**/api/v1/ai/skills**',r=>r.fulfill({json:{code:0,data:{list:skills}}}));
 const rows=skills.map(({code,name},i)=>({id:i+1,skill:code,title:name,origin:'direct',createdAt:'2026-12-17T18:30:00+08:00'}));
 await page.route('**/api/v1/ai/charts**',r=>r.fulfill({json:{code:0,data:rows}}));
 await page.goto('/c/ai/charts');
 await expect(page.locator('.chart-row')).toHaveCount(4);
 await expect(page.locator('.chart-space > .plate-links')).toHaveCount(0);
 const search=page.getByRole('searchbox',{name:'搜索命盘'});
 await expect(search).toBeHidden();
 await page.getByRole('button',{name:'搜索与筛选',exact:true}).click();
 await search.fill('塔罗');
 await expect(page.locator('.chart-row')).toHaveCount(1);
 await expect(page.locator('.chart-row')).toContainText('2026/12/17 18:30');
 await search.fill('2026/12/17');
 await page.getByLabel('筛选盘面').selectOption('bazi');
 await expect(page.locator('.chart-row').first()).toContainText('八字排盘');
 await page.getByRole('button',{name:'收起搜索',exact:true}).click();
 await expect(search).toBeHidden();
 await expect(page.locator('.chart-row')).toHaveCount(4);
 const start=page.getByRole('button',{name:'新建命盘',exact:true});
 await start.click();
 const picker=page.getByRole('dialog',{name:'新建命盘',exact:true});
 await expect(picker.getByRole('link',{name:'塔罗',exact:true})).toHaveAttribute('href','/c/ai/charts/tarot');
 await expect(picker.getByRole('link',{name:'小六壬',exact:true})).toHaveCount(0);
 await picker.getByRole('button',{name:'八字排盘',exact:true}).click();
 await expect(page.getByRole('button',{name:'排盘并保存'})).toBeVisible();
 await page.keyboard.press('Escape');
 await expect(picker).toBeHidden();
 await expect(start).toBeFocused();
 expect(state.sent).toHaveLength(0);
});

test('desktop submenus are transient, keyboard accessible and close after selection',async({page})=>{
  const state=await setup(page);
  await page.setViewportSize({width:1366,height:870});
  await page.goto('/c/ai');
  const ask=page.locator('.web-top a[href="/c/ai"]');
  await expect(page.locator('.web-secondary')).toHaveCount(0);
  await ask.focus();
  await page.keyboard.press('ArrowDown');
  await expect(page.locator('.web-secondary a').first()).toBeFocused();
  await page.keyboard.press('Escape');
  await expect(page.locator('.web-secondary')).toHaveCount(0);
  await expect(ask).toBeFocused();
  await ask.hover();
  await page.locator('.web-secondary a[href="/c/ai?view=chat"]').click();
  await expect(page).toHaveURL(/view=chat/);
  await expect(page.locator('.web-secondary')).toHaveCount(0);
  await expect(page.locator('.web-top a[href="/c/ai"]')).toHaveAttribute('aria-current','page');
  await expect(page.locator('.ai-desktop-history')).toBeVisible();
  await expect(page.getByRole('textbox',{name:'输入问题',exact:true})).toBeVisible();
  await expect.poll(()=>state.calls.some(path=>path.endsWith('/ai/sessions'))).toBeTruthy();
  const composer=await page.locator('.ai-composer').boundingBox();
  const history=await page.locator('.ai-desktop-history').boundingBox();
  expect(history!.x+history!.width).toBeLessThanOrEqual(composer!.x+1);
  await page.locator('.web-top a[href="/c/shop"]').hover();
  await expect(page.locator('.web-secondary a[href="/c/shop/cart"]')).toBeVisible();
  await page.mouse.move(5,550);
  expect(state.sent).toHaveLength(0);
  await expect(page.locator('.web-secondary')).toHaveCount(0);
});
