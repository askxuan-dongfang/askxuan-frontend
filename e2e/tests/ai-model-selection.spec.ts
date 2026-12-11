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

for(const width of [320,390])test(`discovery question handoff preserves draft without sending ${width}`,async({page})=>{
 await page.setViewportSize({width,height:844});const state=await setup(page);await page.goto('/c/ai');
 await page.locator('.ai-direct-question > summary').click();
 const field=page.getByRole('textbox',{name:'说说你关心的事'});
 await expect(field).toBeVisible();await field.fill('先保留这个问题，不要直接发送');
 await page.locator('.ai-question-entry button[type=submit]').click();
 await expect(page.getByRole('textbox',{name:'输入问题'})).toHaveValue('先保留这个问题，不要直接发送');
 expect(state.sent).toHaveLength(0);
 await page.getByRole('link',{name:'探索',exact:true}).click();
 await page.locator('.ai-direct-question > summary').click();
 await expect(page.getByRole('textbox',{name:'说说你关心的事'})).toHaveValue('先保留这个问题，不要直接发送');
 await expect(page.getByRole('button',{name:'工作去留',exact:true})).toHaveCount(0);
 expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBeTruthy();
});
test('topic example is a read-only report and does not start a model request',async({page})=>{
 const state=await setup(page);await page.goto('/c/ai');
 await page.getByText('先看一份示例报告',{exact:true}).click();
 await page.getByRole('link',{name:'八字排盘',exact:true}).click();
 await expect(page.getByRole('heading',{name:'八字排盘',exact:true})).toBeVisible();
 await expect(page.getByRole('heading',{name:'四柱命盘',exact:true})).toBeVisible();
 expect(state.sent).toHaveLength(0);
 await page.getByRole('link',{name:'返回专题',exact:true}).click();
 await page.getByRole('link',{name:'问 AI',exact:true}).click();
 await page.getByRole('textbox',{name:'输入问题'}).fill('补充我的实际情况');
 await page.getByRole('button',{name:'发送',exact:true}).click();
 await expect.poll(()=>state.sent.length).toBe(1);expect(state.sent[0].question).toBe('补充我的实际情况');
});
