import {test,expect,type Page} from '@playwright/test';
import {emptyCreatorWallet} from '../fixtures/creator-wallet';

// Exercise the shared checkout with local responses only. No request reaches a payment provider.
async function aiReportWallet(page:Page,options:{question?:string;stripe?:boolean;disabled?:boolean;disabledAtCheckout?:boolean;failure?:number}={}) {
 await page.addInitScript(()=>{localStorage.setItem('h5_token','report-wallet-fixture');localStorage.setItem('h5-auth',JSON.stringify({state:{token:'report-wallet-fixture',role:'customer',userId:91001},version:0}));});
 const state={paid:false,quotes:0,payments:[] as any[],legacyCalls:0};
 const report={id:801,reportNo:'AR-WALLET-801',skillCode:'bazi',title:'八字命理',version:'1',question:options.question || '',chapters:['完整分析'],priceCents:1990,status:'ready',summary:'解锁前可阅读摘要',createdAt:'2026-10-26'};
 await page.route('**/api/v1/**',async route=>{
  const path=new URL(route.request().url()).pathname;let data:any={list:[],total:0};
  if(path.includes('/payments/wallet')||path.includes('/points')||path.endsWith('/payments/ai-report'))state.legacyCalls++;
  if(path.endsWith('/ai/reports/801'))data={...report,unlocked:state.paid,content:state.paid?'## 完整分析\n已模拟支付的完整内容。':''};
  else if(path.endsWith('/payments/checkout/quote')){state.quotes++;data={amountCents:1990,stripeEnabled:!!options.stripe,mockEnabled:!options.stripe&&!options.disabled&&(!options.disabledAtCheckout||state.quotes===1),experience:false}}
  else if(path.endsWith('/payments/checkout')){
   state.payments.push(route.request().postDataJSON());
   if(options.failure)return route.fulfill({json:{code:options.failure,message:options.failure===40901?'当前支付不可用':'金额已变化，请重新获取报价'}});
   state.paid=true;data={id:801,paymentNo:'PAY-WALLET-801',status:'success',channel:'mock'};
  }
  await route.fulfill({json:{code:0,data}});
 });
 await page.goto('/c/ai/reports/801');await expect(page.getByText('解锁前可阅读摘要')).toBeVisible();return state;
}
test('AI report custom price uses simulation only and unlocks once after confirmation',async({page})=>{
 const state=await aiReportWallet(page);await expect(page.locator('.ai-price')).toContainText('¥19.90');await expect(page.locator('.ai-report-workspace')).not.toContainText('积分');
 await page.getByRole('button',{name:'确认解锁完整报告',exact:true}).click();const dialog=page.getByRole('dialog',{name:'确认模拟支付'});
 await expect(dialog.getByText('¥19.90',{exact:true})).toBeVisible();
 await expect(dialog.getByRole('radio',{name:/演示支付/})).toHaveCount(0);expect(state.payments).toHaveLength(0);
 await dialog.getByRole('button',{name:'关闭收银台'}).click();await expect(dialog).toHaveCount(0);expect(state.payments).toHaveLength(0);
 await page.getByRole('button',{name:'确认解锁完整报告',exact:true}).click();await dialog.getByRole('button',{name:'确认模拟支付'}).click();
 await expect(page.getByText('已模拟支付的完整内容。')).toBeVisible();expect(state.payments).toEqual([{orderType:'ai_report',orderNo:'AR-WALLET-801',expectedCents:1990,channel:'mock'}]);
 const prose = page.locator('.ai-report-prose p').first();
 await expect(prose).toHaveCSS('font-size', '16px');
 await page.getByRole('button', {name:/放大字号/}).click();
 await expect(prose).toHaveCSS('font-size', '20px');
 await expect(page.locator('.ai-summary p').first()).toHaveCSS('font-size', '20px');
 await page.getByRole('button', {name:/标准字号/}).click();
 await expect(prose).toHaveCSS('font-size', '16px');
 expect(state.payments).toHaveLength(1);
 await page.reload();await expect(page.getByText('已模拟支付的完整内容。')).toBeVisible();expect(state.payments).toHaveLength(1);expect(state.legacyCalls).toBe(0);
});
test('disabled report checkout offers neither recharge nor payment',async({page})=>{
 const state=await aiReportWallet(page,{disabled:true});
 await expect.poll(()=>state.quotes).toBeGreaterThan(0);
 await expect(page.getByRole('button',{name:'确认解锁完整报告'})).toHaveCount(0);
 await expect(page.getByRole('link',{name:/充值/})).toHaveCount(0);
 expect(state.legacyCalls).toBe(0);
 expect(state.payments).toHaveLength(0);
});
test('a report whose checkout closes after the initial quote cannot be paid',async({page})=>{
 const state=await aiReportWallet(page,{disabledAtCheckout:true});
 await page.getByRole('button',{name:'确认解锁完整报告',exact:true}).click();
 await expect(page.getByText('此订单暂未开通支付')).toBeVisible();
 await expect(page.getByRole('dialog').getByRole('button',{name:/充值|模拟支付|Stripe/})).toHaveCount(0);
 expect(state.payments).toHaveLength(0);
 expect(state.legacyCalls).toBe(0);
});
test('a Stripe report quote requires a separate confirmation and never offers mock payment',async({page})=>{
 const state=await aiReportWallet(page,{stripe:true});
 await page.getByRole('button',{name:'确认解锁完整报告',exact:true}).click();
 const dialog=page.getByRole('dialog',{name:'确认解锁完整报告'});
 await expect(dialog.getByText('¥19.90',{exact:true})).toBeVisible();
 await expect(dialog.getByRole('button',{name:'前往 Stripe 支付'})).toBeVisible();
 await expect(dialog.getByRole('button',{name:/模拟支付|充值/})).toHaveCount(0);
 await dialog.getByRole('button',{name:'关闭收银台'}).click();
 await expect(dialog).toHaveCount(0);
 expect(state.payments).toHaveLength(0);
 expect(state.legacyCalls).toBe(0);
});
for(const code of [40901,40902])test('rejected report checkout preserves the locked summary '+code,async({page})=>{
 const state=await aiReportWallet(page,{failure:code});
 await page.getByRole('button',{name:'确认解锁完整报告'}).click();
 await page.getByRole('button',{name:'确认模拟支付'}).click();
 await expect(page.getByRole('alert')).toContainText(code===40901?'当前支付不可用':'金额已变化');
 expect(state.payments).toHaveLength(1);
 await expect(page.getByText('解锁前可阅读摘要')).toBeVisible();
 expect(state.legacyCalls).toBe(0);
 expect(state.paid).toBe(false);
});
async function setup(page:Page,role='customer'){
 await page.addInitScript(role=>{localStorage.setItem('h5_token','wallet-fixture');localStorage.setItem('h5-auth',JSON.stringify({state:{token:'wallet-fixture',role,userId:91001},version:0}));},role);
 const state={fail:false,disabled:false,quoteMalformed:false,calls:0,payCalls:0,paid:false,creatorData:emptyCreatorWallet() as unknown};
 await page.route('**/api/v1/**',async route=>{
  const url=new URL(route.request().url());let data:any={list:[],total:0};
  if(url.pathname.endsWith('/diy/creator-wallet'))data=state.creatorData;
  else if(url.pathname.endsWith('/payments/records')){
   state.calls++;if(state.fail)return route.fulfill({status:503,json:{code:50001,message:'暂时无法读取账单'}});
   const mock=url.searchParams.get('mode')==='mock';data={summary:{paidCents:mock?10001:0,refundedCents:mock?3003:0,refundingCents:mock?303:0},list:mock?[{id:1,paymentNo:'PAY1',orderType:'booking',orderNo:'B1',amountCents:10001,channel:'mock',status:'success',createdAt:'2026-09-26 10:00:00',refunds:[{id:1,refundNo:'RF1',amountCents:3003,status:'success',reason:'部分退款',createdAt:'2026-09-26 10:02:00'}]}]:[],total:mock?1:0,page:1,pageSize:20,mode:mock?'mock':'channel'};
  }else if(url.pathname.endsWith('/payments/checkout/quote')){
   expect(route.request().method()).toBe('POST');expect(route.request().postDataJSON()).toEqual({orderType:'booking',orderNo:'B1'});
   data={amountCents:1990,stripeEnabled:false,mockEnabled:!state.disabled,experience:false,...(state.quoteMalformed?{pricing:{}}:{})};
  }else if(url.pathname.endsWith('/payments/checkout')){
   if(route.request().method()==='POST'){
    expect(route.request().postDataJSON()).toEqual({orderType:'booking',orderNo:'B1',expectedCents:1990,channel:'mock'});
    state.payCalls++;state.paid=true;data={id:1,paymentNo:'PAY1',status:'success',channel:'mock'};
   }else data={amountCents:1990,stripeEnabled:false,mockEnabled:!state.disabled,experience:false};
  }else if(url.pathname.endsWith('/bookings/B1')||url.pathname.endsWith('/bookings/B1/pay')){
   data={id:'B1',userId:'91001',templeId:'T1',templeName:'测试寺院',masterId:'',masterName:'',serviceId:'S1',serviceName:'预约服务',bookingDate:'2026-10-01',timeSlot:'09:00',serviceFee:19.9,meritMoney:0,totalFee:19.9,status:state.paid?'pending':'pending_payment',paymentStatus:state.paid?'success':'pending',paymentChannel:state.paid?'mock':'',createdAt:'2026-09-26 12:00:00'};
  }else if(url.pathname.endsWith('/bookings/B1/fulfillment'))data={status:state.paid?'pending':'pending_payment',logs:[],receipts:[]};
  else if(url.pathname.endsWith('/bookings/B1/review'))return route.fulfill({status:404,json:{code:40409,message:'暂无评价'}});
  else if(url.pathname.endsWith('/finance/records/master'))data={summary:{pendingCents:3400,confirmedCents:0,recordedPaidCents:0},settlements:[],withdrawals:[{id:1,number:'WD1',amountCents:300,status:'success',createdAt:'2026-09-26'}],total:0,withdrawalTotal:1,page:1,pageSize:20,withdrawEnabled:false,recordMode:'accounting_only'};
  else if(url.pathname.endsWith('/chats/incoming-call'))data={call:null};
  await route.fulfill({json:{code:0,data}});
 });return state;
}
const billTotal=(page:Page)=>page.locator('[aria-label="账单汇总"] .wallet-total');
test('cashier rejects a malformed pricing snapshot without opening or charging',async({page})=>{
 const state=await setup(page);state.quoteMalformed=true;await page.goto('/c/bookings/B1');
 await page.getByRole('button',{name:'继续支付',exact:true}).click();
 await expect(page.getByText('支付报价暂时无法读取，请重试',{exact:true})).toBeVisible();
 await expect(page.getByRole('dialog',{name:'确认模拟支付'})).toHaveCount(0);expect(state.payCalls).toBe(0);
 state.quoteMalformed=false;await page.getByRole('button',{name:'继续支付',exact:true}).click();
 await expect(page.getByRole('button',{name:'确认模拟支付',exact:true})).toBeVisible();
 await page.getByRole('button',{name:'关闭收银台'}).click();expect(state.payCalls).toBe(0);
});
for(const width of [320,390])test(`wallet money disclosure and refund details ${width}`,async({page})=>{
 await page.setViewportSize({width,height:844});await setup(page);await page.goto('/c/records');
 await expect(page.getByText('暂无这类账单')).toBeVisible();
 await expect(page.getByRole('button',{name:/充值/})).toHaveCount(0);
 await page.getByRole('button',{name:'模拟收支',exact:true}).click();
 await expect(billTotal(page)).toHaveText('¥100.01');await expect(page.getByRole('button',{name:'模拟收支',exact:true})).toHaveAttribute('aria-pressed','true');
 await page.locator('.wallet-entry summary').click();await expect(page.getByText('退款完成 · ¥30.03')).toBeVisible();await expect(page.getByRole('link',{name:'查看关联订单'})).toHaveAttribute('href','/c/bookings/B1');
 expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
});
test('wallet failed bill load preserves unknown total and supports retry',async({page})=>{
 const state=await setup(page);state.fail=true;await page.goto('/c/records');await expect(page.getByRole('alert')).toContainText('暂时无法读取账单');await expect(billTotal(page)).toHaveText('—');state.fail=false;await page.getByRole('button',{name:'重新加载',exact:true}).click();await expect(billTotal(page)).toHaveText('¥0.00');
});
for(const malformed of ['missing account','missing money','invalid reward'] as const)test(`creator wallet isolates ${malformed} and recovers`,async({page})=>{
 await page.setViewportSize({width:1280,height:850});
 const state=await setup(page);const valid=emptyCreatorWallet();
 state.creatorData=malformed==='missing account'?{}:malformed==='missing money'?{...valid,account:{heldCents:0,paidCents:0}}:{...valid,rewards:[null]};
 await page.goto('/c/records');const creator=page.getByRole('region',{name:'创作收益'});
 await expect(creator.getByRole('alert')).toContainText('创作收益数据格式异常');
 await expect(billTotal(page)).toHaveText('¥0.00');
 await expect(creator.getByRole('button',{name:'申请提现',exact:true})).toHaveCount(0);
 state.creatorData=valid;await creator.getByRole('button',{name:'重新读取收益'}).click();
 await expect(creator.getByRole('alert')).toHaveCount(0);await expect(creator.getByText('可提现',{exact:true})).toBeVisible();
 await expect(creator.getByRole('button',{name:'申请提现',exact:true})).toBeDisabled();
});
test('creator refund debt remains visible and cannot be withdrawn',async({page})=>{
 await page.setViewportSize({width:1280,height:850});
 const state=await setup(page);state.creatorData={...emptyCreatorWallet(),account:{availableCents:-100,heldCents:0,paidCents:0}};
 await page.goto('/c/records');const creator=page.getByRole('region',{name:'创作收益'});
 await expect(creator.getByText('¥-1.00',{exact:true})).toBeVisible();await expect(creator.getByRole('alert')).toContainText('退款奖励待抵扣');
 await expect(creator.getByRole('button',{name:'申请提现',exact:true})).toBeDisabled();
});
test('payment return ignores status in the URL and reads the server',async({page})=>{
 await setup(page);
 await page.route('**/api/v1/payments/checkout/status',route=>route.fulfill({json:{code:0,data:{id:1,paymentNo:'P1',channel:'stripe',status:'closed'}}}));
 await page.goto('/c/payments/return?payment=P1&status=success');
 await expect(page.getByRole('status')).toContainText('已关闭');
 await expect(page.getByText('支付成功')).toHaveCount(0);
});
test('cashier never charges on opening or cancelling, requires explicit priced confirmation',async({page})=>{
 const state=await setup(page);await page.goto('/c/bookings/B1');await page.getByRole('button',{name:'继续支付',exact:true}).click();await expect(page.getByRole('dialog',{name:'确认模拟支付'})).toBeVisible();expect(state.payCalls).toBe(0);await page.getByRole('button',{name:'关闭收银台'}).click();await expect(page.getByRole('dialog')).toHaveCount(0);expect(state.payCalls).toBe(0);
 await page.getByRole('button',{name:'继续支付',exact:true}).click();await page.getByRole('button',{name:'确认模拟支付',exact:true}).click();await expect(page.getByRole('dialog')).toHaveCount(0);await expect(page.locator('[aria-label="状态：已支付"]')).toBeVisible();await expect(page.getByText('演示支付',{exact:true})).toBeVisible();expect(state.payCalls).toBe(1);
});
test('disabled cashier never falls back to another channel',async({page})=>{
 const state=await setup(page);state.disabled=true;
 await page.goto('/c/bookings/B1');await page.getByRole('button',{name:'继续支付',exact:true}).click();
 await expect(page.getByText('此订单暂未开通支付')).toBeVisible();
 await expect(page.getByRole('button',{name:/充值|模拟支付|Stripe/})).toHaveCount(0);
 expect(state.payCalls).toBe(0);
});
test('cashier keeps its focus and scroll lock through a minified seconds exit',async({page})=>{
 const state=await setup(page);await page.goto('/c/bookings/B1');
 const trigger=page.getByRole('button',{name:'继续支付',exact:true});
 await trigger.click();const dialog=page.getByRole('dialog',{name:'确认模拟支付'});
 await expect(dialog).toBeVisible();
 await dialog.evaluate(async el=>{await Promise.all(el.getAnimations().map(animation=>animation.finished));});
 await page.clock.install({time:new Date('2026-10-15T00:00:00Z')});
 await page.clock.pauseAt(new Date('2026-10-15T00:00:00Z'));
 // Exercise the fallback timer without an animationend event or wall-clock races.
 await page.addStyleTag({content:'.cashier-dialog[data-closing]{animation:none!important}'});
 await page.evaluate(()=>document.documentElement.style.setProperty('--motion-duration-exit','.4s'));
 await page.getByRole('button',{name:'关闭收银台'}).click();
 await expect(dialog).toHaveAttribute('data-closing','true');
 await expect(page.getByRole('button',{name:'确认模拟支付',exact:true})).toBeDisabled();
 // A mistaken parse of .4s as milliseconds would release the modal after 50ms.
 await page.clock.runFor(120);await expect(dialog).toHaveCount(1);
 expect(await page.evaluate(()=>document.body.style.overflow)).toBe('hidden');
 await page.clock.runFor(400);
 await expect(dialog).toHaveCount(0);await expect(trigger).toBeFocused();
 expect(await page.evaluate(()=>document.body.style.overflow)).not.toBe('hidden');
 expect(state.payCalls).toBe(0);
});
test('cashier reduced motion cancels immediately without charging',async({page})=>{
 await page.emulateMedia({reducedMotion:'reduce'});const state=await setup(page);
 await page.goto('/c/bookings/B1');const trigger=page.getByRole('button',{name:'继续支付',exact:true});
 await trigger.click();await expect(page.getByRole('dialog',{name:'确认模拟支付'})).toBeVisible();
 await page.getByRole('button',{name:'关闭收银台'}).click();
 await expect(page.getByRole('dialog')).toHaveCount(0);await expect(trigger).toBeFocused();
 expect(state.payCalls).toBe(0);
});
test('master wallet has no real withdrawal action and labels simulated history',async({page})=>{
 await setup(page,'master');await page.goto('/m/earnings');await expect(page.locator('.wallet-total')).toHaveText('¥34.00');await page.getByRole('button',{name:'历史提现'}).click();await expect(page.getByText('模拟完成',{exact:true})).toBeVisible();await expect(page.getByRole('button',{name:'申请提现'})).toHaveCount(0);await expect(page.getByRole('link',{name:'收入流水与趋势'})).toHaveAttribute('href','/m/earnings/history');
});
test('guest wallet redirects before sending protected request',async({page})=>{
 let requests=0;await page.route('**/api/v1/**',async route=>{if(route.request().url().includes('/payments/records'))requests++;await route.fulfill({json:{code:0,data:{}}})});await page.goto('/c/records');await expect(page).toHaveURL(/\/c\/login\?redirect=/);expect(requests).toBe(0);
});

for (const width of [320, 390, 1366]) {
  test('report reading keeps the question and summary first at ' + width, async ({page}) => {
    await page.setViewportSize({width, height:840});
    const state = await aiReportWallet(page, {question:'明年工作有什么变化？'});
    const title = page.locator('.reading-header h1');
    const question = page.locator('.reading-question');
    const summary = page.locator('.ai-summary-card');
    const info = page.locator('.reading-info');
    await expect(title).toHaveText('八字命理');
    await expect(title).toHaveCSS('font-family', /AskXuan Serif/);
    await expect(question).toHaveText('明年工作有什么变化？');
    await expect(summary.getByRole('heading')).toHaveText('解读摘要');
    await expect(summary.locator('p')).toHaveCSS('font-size','16px');
    await expect(page.locator('.reading-header')).not.toContainText('AR-WALLET-801');
    await expect(page.locator('.ai-unlock .ai-price strong')).toHaveCSS('font-size','20px');
    const q = (await question.boundingBox())!;
    const s = (await summary.boundingBox())!;
    if (width < 900) expect(q.y + q.height).toBeLessThanOrEqual(s.y + 1);
    else expect(q.x + q.width).toBeLessThanOrEqual(s.x + 1);
    await expect(info.locator('dd').first()).not.toBeVisible();
    await info.locator('summary').click();
    await expect(info.locator('dd').first()).toHaveText('AR-WALLET-801');
    await expect(info.locator('dd').first()).toBeVisible();
    expect(await page.locator('.ai-report-workspace').evaluate(el=>el.scrollWidth <= el.clientWidth + 1)).toBeTruthy();
    expect(state.payments).toHaveLength(0);
  });
}

for (const width of [320, 390]) test('mobile ledger prioritises bills, keeps earnings actions separate at ' + width, async ({page}) => {
  await page.setViewportSize({width, height: 740});
  const state = await setup(page);
  state.creatorData = {...emptyCreatorWallet(), account: {availableCents: 3500, heldCents: 0, paidCents: 0}};
  await page.goto('/c/records?mode=mock');
  const first = page.locator('.wallet-entry summary').first();
  await expect(first).toBeInViewport();
  await expect(page.getByRole('region', {name:'创作收益'})).toHaveCount(0);
  await page.getByRole('link', {name:'创作收益', exact:true}).click();
  const earnings = page.getByRole('region', {name:'创作收益'});
  await expect(earnings).toBeVisible();
  await expect(billTotal(page)).toHaveCount(0);
  await earnings.getByText('奖励规则', {exact:true}).click();
  await expect(earnings.getByText(/真实成交奖励/)).toBeVisible();
  await earnings.getByRole('button', {name:'申请提现', exact:true}).click();
  await expect(earnings.getByLabel('银行卡号')).toBeVisible();
  await expect(earnings.getByRole('button', {name:'确认申请'})).toBeEnabled();
  expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
  await earnings.getByRole('button',{name:'取消'}).click();
  await page.goBack();
  await expect(first).toBeInViewport();
  await expect(billTotal(page)).toHaveText('¥100.01');
});
