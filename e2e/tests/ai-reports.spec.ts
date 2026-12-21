import { test, expect } from '@playwright/test';
const codes=['bazi','ziwei','marriage','fengshui','liuyao','qimen','tarot'];const names=['八字命理','紫微斗数','姻缘合盘','风水布局','六爻占卜','奇门遁甲','塔罗指引'];
const topics=codes.map((code,i)=>({code,title:names[i],subtitle:'从个人资料出发，理解性格与人生议题',priceCents:990,chapters:['资料与分析边界','性格与优势','事业与发展','关系与相处','行动与复盘'],version:'1.0'}));
const skills=[{code:'general',name:'综合问事',inputSchema:{fields:[]}},...topics.map(t=>({code:t.code,name:t.title,inputSchema:{fields:[{key:'birthDate',label:'出生日期',type:'date',required:true}]}}))];
for(const width of [375,430,768])test(`topic preview purchase and preserved chat ${width}`,async({page})=>{
 await page.setViewportSize({width,height:900});await page.addInitScript(()=>{localStorage.setItem('h5_token','test');localStorage.setItem('h5-auth',JSON.stringify({state:{role:'customer',token:'test',userId:1,displayName:'测试'},version:0}));});
 let paid=false,charges=0,created:any;let report:any={id:1,reportNo:'AR-DEMO',skillCode:'bazi',title:'八字命理',question:'如何理解我的职业方向？',version:'1.0',chapters:topics[0].chapters,priceCents:990,status:'ready',summary:'您关注的是职业方向与自身优势之间的匹配。本报告将从已有资料出发，分别梳理优势、关系和实际行动，并明确资料不足的部分。',createdAt:'2026-09-09 20:00'};
 await page.route('**/api/v1/**',async route=>{const req=route.request(),path=new URL(req.url()).pathname;let data:any={};
 if(path.endsWith('/ai/models'))data={list:[{id:'text-fixture',name:'文字模型',description:'文字对话',supportsVision:false}],defaultModel:'text-fixture',stale:false};
 else if(path.endsWith('/ai/skills'))data={list:skills};else if(path.endsWith('/ai/topics'))data=topics;else if(path.endsWith('/ai/sessions'))data={list:[],total:0};
 else if(path.endsWith('/ai/reports')&&req.method()==='POST'){created=req.postDataJSON();data={...report,unlocked:false,content:''};}
 else if(path.endsWith('/ai/reports/1'))data={...report,unlocked:paid,content:paid?'## 资料与分析边界\n这是一份用于界面验收的报告示例。\n## 性格与优势\n把长期兴趣与已经掌握的技能分别记录，识别相互重叠的领域。\n## 行动与复盘\n制定一周行动计划，并通过实际反馈调整方向。':''};
 else if(path.endsWith('/ai/reports'))data=[report];else if(path.endsWith('/payments/wallet/balance'))data={enabled:true,availableCents:2000,heldCents:0,channels:[],entries:[],recharges:[],page:1,hasMore:false};
  else if(path.endsWith('/payments/checkout/quote'))data={amountCents:report.priceCents,availableCents:2000,balanceEnabled:true,mockEnabled:true,experience:false};else if(path.endsWith('/payments/checkout')){expect(req.postDataJSON()).toEqual({orderType:'ai_report',orderNo:'AR-DEMO',expectedCents:990,channel:'balance'});charges++;paid=true;data={id:1,paymentNo:'PAY-FIXTURE',status:'success',channel:'balance'};}
 await route.fulfill({json:{code:0,message:'ok',data}});
 });
 await page.goto('http://127.0.0.1:5382/c/ai');await expect(page.getByRole('heading',{name:'专题解读',exact:true})).toBeVisible();await expect(page.locator('.ai-topic-grid a[href^="/c/ai/topics/"]')).toHaveCount(codes.length);
 await expect(page.locator('.quick-plates').getByRole('link',{name:'紫微斗数 Pro',exact:true})).toHaveAttribute('href','https://ziwei.eliaukcloud.cn:8443/');
 await page.getByRole('navigation',{name:'AI 问事导航'}).getByRole('link',{name:'问 AI',exact:true}).click();await page.getByRole('textbox',{name:'输入问题',exact:true}).fill('保留我的聊天草稿');await page.getByRole('navigation',{name:'AI 问事导航'}).getByRole('link',{name:'探索',exact:true}).click();await page.screenshot({path:`/private/tmp/askxuan-ai-home-${width}.png`,fullPage:true});
 await page.locator('.ai-topic-grid a[href="/c/ai/topics/bazi"]').click();await expect(page.getByRole('heading',{name:'八字命理',exact:true})).toBeVisible();await expect(page.getByRole('button',{name:'新建问事',exact:true})).toBeHidden();await page.screenshot({path:`/private/tmp/askxuan-ai-topic-top-${width}.png`,fullPage:true});await page.getByRole('link',{name:'返回问事',exact:true}).click();await page.getByRole('navigation',{name:'AI 问事导航'}).getByRole('link',{name:'问 AI',exact:true}).click();await expect(page.getByRole('textbox',{name:'输入问题',exact:true})).toHaveValue('保留我的聊天草稿');await page.getByRole('navigation',{name:'AI 问事导航'}).getByRole('link',{name:'探索',exact:true}).click();await page.locator('.ai-topic-grid a[href="/c/ai/topics/bazi"]').click();await page.getByLabel('出生日期').fill('1995-06-15');await page.getByRole('button',{name:'下一步，说说问题'}).click();await page.getByLabel('本次关注（选填）').fill('如何理解我的职业方向？');await page.screenshot({path:`/private/tmp/askxuan-ai-topic-${width}.png`,fullPage:true});await page.getByRole('button',{name:'生成专题报告',exact:true}).click();
 await expect(page.getByRole('heading',{name:'先看核心线索'})).toBeVisible();expect(created.skillCode).toBe('bazi');expect(created.requestKey.length).toBeGreaterThan(8);await expect(page.getByText('这是一份用于界面验收的报告示例。')).toHaveCount(0);
 await page.getByRole('button',{name:'使用钱包余额解锁',exact:true}).click();await expect(page.getByRole('radio',{name:/演示支付/})).toHaveCount(0);await page.getByRole('button',{name:'关闭收银台'}).click();await expect(page.getByRole('dialog',{name:'确认解锁完整报告'})).toHaveCount(0);expect(charges).toBe(0);
 await page.screenshot({path:`/private/tmp/askxuan-ai-preview-${width}.png`,fullPage:true});await page.getByRole('button',{name:'使用钱包余额解锁',exact:true}).click();await page.getByRole('button',{name:'确认支付 ¥9.90 并解锁'}).click();await expect(page.getByText('已解锁 · 可重复阅读')).toBeVisible();expect(charges).toBe(1);await page.screenshot({path:`/private/tmp/askxuan-ai-unlocked-${width}.png`,fullPage:true});
 expect(await page.locator('.ai-report-workspace').evaluate(el=>el.scrollWidth<=el.clientWidth)).toBeTruthy();await page.reload();await expect(page.getByText('已解锁 · 可重复阅读')).toBeVisible();expect(charges).toBe(1);
 await page.getByRole('link',{name:'返回问事',exact:true}).click();await expect(page.getByRole('heading',{name:'专题解读',exact:true})).toBeVisible();
});

async function signIn(page:any) { await page.addInitScript(()=>{localStorage.setItem('h5_token','fixture');localStorage.setItem('h5-auth',JSON.stringify({state:{role:'customer',token:'fixture',userId:1,displayName:'验收'},version:0}));}); }
test('all seven guided topics, native validation, suggestions and reduced motion',async({page})=>{
 await signIn(page);await page.setViewportSize({width:320,height:850});await page.emulateMedia({reducedMotion:'reduce'});
 await page.route('**/api/v1/**',route=>{const path=new URL(route.request().url()).pathname;const data=path.endsWith('/ai/skills')?{list:skills}:path.endsWith('/ai/topics')?topics:{list:[],total:0};return route.fulfill({json:{code:0,data}});});
 for(const [i,code] of codes.entries()){
  await page.goto(`http://127.0.0.1:5382/c/ai/topics/${code}`);
  await expect(page.getByRole('heading',{name:names[i],exact:true})).toBeVisible();
  await page.getByRole('button',{name:'下一步，说说问题'}).click();await expect(page.getByLabel('出生日期')).toBeVisible();
  await page.getByLabel('出生日期').fill('1995-06-15');await page.getByRole('button',{name:'下一步，说说问题'}).click();
  await page.locator('.ai-question-prompts button').first().click();await expect(page.getByLabel('最想了解的问题')).not.toHaveValue('');
  await page.getByRole('button',{name:'修改资料'}).click();await expect(page.getByLabel('出生日期')).toHaveValue('1995-06-15');
  expect(await page.locator('.ai-report-workspace .art-motif').evaluate(el=>getComputedStyle(el).animationName)).toBe('none');
  expect(await page.locator('.ai-report-workspace').evaluate(el=>el.scrollWidth<=el.clientWidth)).toBeTruthy();
  await page.screenshot({path:`/private/tmp/ai-redesign-topic-${code}-320.png`,fullPage:true});
 }
});
test('generating, failed retry, insufficient balance and readable report navigation',async({page})=>{
 await signIn(page);let status='generating',paid=false,charges=0;
 await page.route('**/api/v1/**',route=>{const path=new URL(route.request().url()).pathname;let data:any={list:[],total:0};
  if(path.endsWith('/ai/reports/4/retry')){status='ready';data={id:4,reportNo:'FIXTURE',question:'',version:'1.0',createdAt:'2026-10-26',skillCode:'tarot',title:'塔罗指引',priceCents:990,status,summary:'真实返回摘要',chapters:['内心关注'],unlocked:paid,content:''};}
  else if(path.endsWith('/ai/reports/4'))data={id:4,reportNo:'FIXTURE',question:'',version:'1.0',createdAt:'2026-10-26',skillCode:'tarot',title:'塔罗指引',priceCents:990,status,summary:'真实返回摘要',chapters:['内心关注'],unlocked:paid,content:paid?'## 内心关注\n**加粗内容**与正文\n<script>不执行</script>\n## 行动\n记录真实反馈':''};
  else if(path.endsWith('/payments/wallet/balance'))data={enabled:true,availableCents:2000,heldCents:0,channels:[],entries:[],recharges:[],page:1,hasMore:false};
  else if(path.endsWith('/payments/checkout/quote'))data={amountCents:990,availableCents:500,balanceEnabled:true,mockEnabled:false,experience:false};else if(path.endsWith('/ai/topics'))data=topics;else if(path.endsWith('/ai/skills'))data={list:skills};else if(path.endsWith('/payments/checkout')){charges++;data={};}
  return route.fulfill({json:{code:0,data}});
 });
 await page.goto('http://127.0.0.1:5382/c/ai/reports/4');await expect(page.getByText('报告生成中 · 尚未扣款')).toBeVisible();await page.screenshot({path:'/private/tmp/ai-redesign-generating.png'});
 status='failed';await page.reload();await page.getByRole('button',{name:'免费重试'}).click();await page.getByRole('button',{name:'使用钱包余额解锁',exact:true}).click();await expect(page.getByText('余额不足，还差 ¥4.90，摘要已为您保留。')).toBeVisible();await expect(page.getByRole('button',{name:'确认支付 ¥9.90 并解锁'})).toBeDisabled();await expect(page.getByRole('link',{name:'去钱包充值'})).toHaveAttribute('href','/c/wallet');expect(charges).toBe(0);
 paid=true;await page.reload();await expect(page.getByRole('heading',{name:'完整分析',exact:true})).toBeVisible();await page.evaluate(()=>document.fonts.ready);await page.getByText('章节导航',{exact:true}).click();await expect(page.locator('.ai-reading-toc')).toHaveAttribute('open','');await page.getByRole('link',{name:'行动',exact:true}).click();await expect(page.getByRole('heading',{name:'行动',exact:true})).toBeVisible();await page.getByRole('button',{name:'Aa · 放大字号'}).click();await expect(page.locator('.ai-report-prose')).toHaveClass(/large-type/);await expect(page.locator('.ai-report-prose script')).toHaveCount(0);
});
test('history delete cancel, failure, current and noncurrent; stale list cannot restore deletion',async({page})=>{
 await signIn(page);const rows=[{id:101,title:'验收当前会话',skillCode:'general',status:'active',updatedAt:'2026-09-10'},{id:102,title:'验收其他会话',skillCode:'general',status:'active',updatedAt:'2026-09-10'}];let deletes:number[]=[],fail=true;
 await page.route('**/api/v1/**',async route=>{const req=route.request(),path=new URL(req.url()).pathname;let data:any={};
  if(req.method()==='DELETE'){const id=Number(path.split('/').pop());deletes.push(id);if(fail){await route.fulfill({json:{code:500,message:'删除失败，请重试'}});return;}data={id};}
  else if(path.endsWith('/ai/sessions'))data={list:rows,total:2};
  else if(path.endsWith('/ai/skills'))data={list:skills};else if(path.endsWith('/ai/topics'))data=topics;
  else if(path.endsWith('/messages'))data={list:[{id:1,sessionId:101,role:'assistant',content:'需要保留的当前消息',status:'completed'}]};
  await route.fulfill({json:{code:0,data}});
 });
 await page.goto('http://127.0.0.1:5382/c/ai');await expect(page.getByText('需要保留的当前消息')).toBeVisible();await page.getByRole('button',{name:'历史问事',exact:true}).click();await page.screenshot({path:'/private/tmp/ai-redesign-history.png'});
 await page.getByRole('button',{name:'删除会话：验收其他会话'}).click();await page.getByRole('button',{name:'保留会话'}).click();expect(deletes.length).toBe(0);
 await page.getByRole('button',{name:'删除会话：验收其他会话'}).click();await page.getByRole('button',{name:'确认删除',exact:true}).click();await expect(page.getByRole('alert')).toHaveText('删除失败，请重试');fail=false;
 await page.getByRole('button',{name:'确认删除',exact:true}).click();await expect(page.getByRole('button',{name:'删除会话：验收其他会话'})).toHaveCount(0);
 await page.getByRole('button',{name:'关闭历史问事'}).click();await expect(page.getByText('需要保留的当前消息')).toBeVisible();
 await page.getByRole('button',{name:'历史问事',exact:true}).click();await page.getByRole('button',{name:'删除会话：验收当前会话'}).click();await page.getByRole('button',{name:'确认删除',exact:true}).click();await expect(page.getByText('暂无历史问事')).toBeVisible();await page.getByRole('button',{name:'关闭历史问事'}).click();await expect(page.getByText('需要保留的当前消息')).toHaveCount(0);await expect(page.getByPlaceholder('输入你的问题，直接开始问事')).toHaveValue('');
 expect(deletes).toEqual([102,102,101]);
});

test('deleting current chat suppresses late responses and preserves the public report preview',async({page})=>{
 await signIn(page);let releaseMessage:()=>void=()=>{};const delayed=new Promise<void>(resolve=>{releaseMessage=resolve;});
 await page.route('**/api/v1/**',async route=>{const req=route.request(),path=new URL(req.url()).pathname;let data:any={};
  if(path.endsWith('/ai/sessions')&&req.method()==='GET')data={list:[{id:301,title:'待返回会话',skillCode:'general',status:'active'}]};
  else if(path.endsWith('/ai/sessions/301')&&req.method()==='DELETE')data={id:301};
  else if(path.endsWith('/messages')){await delayed;data={list:[{id:9,sessionId:301,role:'assistant',content:'迟到的已删除消息',status:'completed'}]};}
  else if(path.endsWith('/ai/topics'))data=topics;else if(path.endsWith('/ai/skills'))data={list:skills};
  try{await route.fulfill({json:{code:0,data}});}catch{}
 });
 await page.goto('http://127.0.0.1:5382/c/ai');await page.getByRole('button',{name:'历史问事',exact:true}).click();await page.getByRole('button',{name:'删除会话：待返回会话'}).click();await page.getByRole('button',{name:'确认删除',exact:true}).click();await expect(page.getByText('暂无历史问事')).toBeVisible();releaseMessage();await page.getByRole('button',{name:'关闭历史问事'}).click();await expect(page.getByText('迟到的已删除消息')).toHaveCount(0);
 await page.getByRole('navigation',{name:'AI 问事导航'}).getByRole('link',{name:'探索',exact:true}).click();
 const sample=page.getByRole('link',{name:'示例报告',exact:true});await expect(sample).toHaveAttribute('href','/c/ai/examples/bazi');await sample.click();await expect(page.getByRole('heading',{name:'四柱命盘',exact:true})).toBeVisible();
});

// Public catalog fixture; all APIs in these cases are isolated from production.
import { readFileSync } from 'node:fs';
const guidedCatalog = JSON.parse(readFileSync(new URL('./ai-guided-catalog.json', import.meta.url), 'utf8'));
for(const width of [320,536]) test(`guided conditional fields and single entry ${width}`,async({page})=>{
 await signIn(page);await page.setViewportSize({width,height:987});let created:any;
 await page.route('**/api/v1/**',async route=>{const req=route.request(),path=new URL(req.url()).pathname;let data:any={};
  if(path.endsWith('/ai/skills'))data={list:guidedCatalog};else if(path.endsWith('/ai/topics'))data=topics;else if(path.endsWith('/ai/sessions'))data={list:[]};
  else if(path.endsWith('/ai/reports')&&req.method()==='POST'){created=req.postDataJSON();data={id:991};}
  else if(path.endsWith('/ai/reports/991'))data={id:991,skillCode:'liuyao',title:'本地验收报告',status:'failed',chapters:[]};
  await route.fulfill({json:{code:0,data}});
 });
 await page.goto('http://127.0.0.1:5382/c/ai');
 await expect(page.locator('.ai-topic-grid a[href^="/c/ai/topics/"]')).toHaveCount(codes.length);
 const topicEntry = page.locator('.ai-topic-grid a[href$="liuyao"]');
 await expect(topicEntry).toBeVisible();
 await expect(page.getByRole('combobox', { name: /^选择 AI 模型：/ })).toHaveCount(0);
 await expect(page.getByText(/^已选：/)).toHaveCount(0);
 await expect(page.getByRole('button', { name: '六爻梅花', exact: true })).toHaveCount(0);
 await page.screenshot({path:`/private/tmp/ai-guided-home-${width}.png`,fullPage:true});await topicEntry.click();
 await expect(page.getByRole('radio',{name:/自动起卦/})).toBeChecked();await expect(page.getByLabel('起卦数字',{exact:true})).toHaveCount(0);await expect(page.getByLabel('起卦时间',{exact:true})).toHaveCount(0);
 await page.getByRole('radio',{name:/数字起卦/}).check();await page.getByLabel('起卦数字',{exact:true}).fill('1 2 3 4');await page.getByRole('radio',{name:/财务与资源/}).check();await page.getByRole('button',{name:'下一步，说说问题'}).click();await expect(page.getByLabel('起卦数字',{exact:true})).toBeVisible();expect(created).toBeUndefined();
 await page.getByLabel('起卦数字',{exact:true}).fill('12，34 56');await page.screenshot({path:`/private/tmp/ai-guided-numbers-${width}.png`,fullPage:true});
 await page.getByRole('radio',{name:/时间起卦/}).check();await expect(page.getByLabel('起卦数字',{exact:true})).toHaveCount(0);await page.getByRole('button',{name:'下一步，说说问题'}).click();await expect(page.getByLabel('起卦时间',{exact:true})).toBeVisible();await page.getByRole('button',{name:'使用当前北京时间'}).click();
 const time=await page.getByLabel('起卦时间',{exact:true}).inputValue();expect(Math.abs(Date.parse(time+'+08:00')-Date.now())).toBeLessThan(65000);
 await page.getByRole('radio', { name: /自动起卦/ }).check();
 await page.getByRole('button', { name: '下一步，说说问题' }).click();
 await page.getByRole('textbox', { name: '本次关注（选填）' }).fill('本地验收：如何安排下一阶段的资源？');
 await page.getByRole('button', { name: /生成专题报告/ }).click();
 await expect.poll(() => created?.inputs).toEqual({ method: 'auto', yongShenTarget: '妻财' });
 expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBeTruthy();
});
test('all seven actual schemas and lunar field',async({page})=>{
 test.setTimeout(120000);
 await signIn(page);await page.setViewportSize({width:390,height:900});
 await page.route('**/api/v1/**',async route=>{const path=new URL(route.request().url()).pathname;await route.fulfill({json:{code:0,data:path.endsWith('/ai/skills')?{list:guidedCatalog}:path.endsWith('/ai/topics')?topics:{list:[]}}});});
 for(const code of codes){await page.goto(`http://127.0.0.1:5382/c/ai/topics/${code}`);await expect(page.locator('.ai-guided-field').first()).toBeVisible();await expect(page.locator('.ai-guided-fields select')).toHaveCount(0);await expect(page.locator('.ai-field-help').first()).toBeVisible();expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBeTruthy();await page.screenshot({path:`/private/tmp/ai-guided-${code}-390.png`,fullPage:true});}
 await page.goto('http://127.0.0.1:5382/c/ai/topics/marriage');await expect(page.getByLabel('对方出生日期',{exact:true})).toHaveCount(0);await page.getByRole('radio',{name:/双方合盘/}).check();await expect(page.getByLabel('对方出生日期',{exact:true})).toBeVisible();
 await page.goto('http://127.0.0.1:5382/c/ai/topics/bazi');await page.getByRole('radio',{name:'农历',exact:true}).check();await page.getByLabel('出生日期',{exact:true}).fill('1990-02-30');expect(await page.getByLabel('出生日期',{exact:true}).evaluate((el:HTMLInputElement)=>el.checkValidity())).toBeTruthy();
});
