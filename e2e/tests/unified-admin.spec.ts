import { test, expect, type Page } from '@playwright/test'
import { readFileSync } from 'node:fs'
const migration = JSON.parse(readFileSync('../scripts/commerce-routes.json','utf8'))
const platformPaths: string[] = JSON.parse(readFileSync('../scripts/platform-routes.json','utf8'))
const origin = 'http://127.0.0.1:5388'
function pageHeading(view: string, title: string, path: string, width = 1280) {
 if(view==='ProductEditView.vue')return path.includes('/edit/')?'编辑商品':'新建商品'
 if(view==='MaterialEditView.vue')return path.includes('/edit/')?'编辑材料':'新建材料'
 if(view==='DashboardView.vue')return width < 768 ? '商城工作台' : '今日工作台'
 return ({'MaterialListView.vue':'DIY 材料列表','ServiceEditView.vue':'维护历史附加服务'} as Record<string,string>)[view]||title
}

function token(role: string) { return 'e30.'+Buffer.from(JSON.stringify({userId:9901,roles:[role],clientId:role==='shop_admin'?'shop-admin':role==='temple_admin'?'temple-admin':'platform-admin',exp:Math.floor(Date.now()/1000)+3600})).toString('base64url')+'.fixture' }
async function session(page: Page, role='platform_super', legacy=false) {
 await page.addInitScript(({value,legacy,temple})=>{
  if(sessionStorage.getItem('seeded'))return
  sessionStorage.setItem('seeded','1')
  const key=temple?'temple':legacy?'shop':'platform'
  localStorage.setItem(`df_${key}_admin_token`,value)
  localStorage.setItem(`df_${key}_admin_user`,JSON.stringify({userId:9901,nickname:'迁移验收管理员'}))
 },{value:token(role),legacy,temple:role==='temple_admin'})
}
const baseData={id:1,list:[],items:[],total:0,page:1,size:20,status:'enabled',preferenceTags:[],permissions:[],roles:[],images:[],skus:[],tags:[],salesTrend:[],topProducts:[],totalSales:0,totalOrders:0,avgOrderValue:0,refundRate:0,trend:[],records:[],logs:[],content:[],totalIncome:0,commissionIncome:0,templeIncome:0,masterIncome:0,shopIncome:0,pendingWithdraw:0,pendingCount:0,approvedCount:0,rejectedCount:0}
async function fixture(page: Page) {
 await page.route('**/api/v1/**',async route=>{
  const path=new URL(route.request().url()).pathname
  let data:any={...baseData}
  if(path.endsWith('/admin/products/9')) data={...data,id:9,name:'木珠手串',categoryId:1,price:100,stock:3,tags:'木珠'}
  if(path.includes('/marketing/rewards/campaigns/'))data={campaign:{id:1,title:'迁移测试活动',kind:'pool',status:'draft'},winners:[]}
  else if(path.includes('/marketing/rewards/')||path.startsWith('/api/v1/admin/points/'))data=path.endsWith('/report')?{}:[]
  if(path.endsWith('/auth/access'))data={...data,templeCode:'TEST',templeName:'示例寺院'}
  if(path.endsWith('/auth/roles')||path.endsWith('/auth/permissions'))data={list:[]}
  await route.fulfill({json:{code:0,message:'controlled migration fixture',data}})
 })
}
for(const width of [390,1440]) {
 for(const m of migration) test(`shop page ${m.path} at ${width}`,async({page})=>{
  await session(page,'shop_admin');await fixture(page);await page.setViewportSize({width,height:900})
  const errors:string[]=[];page.on('pageerror',e=>errors.push(e.message))
  const path=m.path==='/commerce/services/edit/:id?'?'/commerce/services/edit/1':m.path.replace('/:id?','').replace('/:id','/1')
  await page.goto(origin+'/admin'+path);await expect(page.locator('.ax-admin-content').getByRole('heading',{level:1,name:pageHeading(m.view,m.title,path,width),exact:true})).toBeVisible()
  await expect(page.locator('.ax-admin-main')).not.toBeEmpty();await page.waitForTimeout(150)
  expect(errors).toEqual([]);expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1)).toBeTruthy()
 })
 for(const path of platformPaths) test(`platform page ${path} at ${width}`,async({page})=>{
  await session(page);await fixture(page);await page.setViewportSize({width,height:900})
  const errors:string[]=[];page.on('pageerror',e=>errors.push(e.message))
  await page.goto(origin+'/admin'+path.replace('/:id','/1'));await expect(page.locator('.ax-admin-content').getByRole('heading',{level:1}).first()).toBeVisible();await expect(page.locator('.ax-admin-main')).not.toBeEmpty();await page.waitForTimeout(150)
  expect(errors).toEqual([]);expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1)).toBeTruthy()
 })
}
for(const m of migration) test(`legacy deep link ${m.legacy}`,async({page})=>{
 await session(page,'shop_admin',true);await fixture(page)
 const path=m.legacy.replace('/:id?','/9').replace('/:id','/9')
 await page.goto(origin+path+'?page=2#record')
 await expect(page).toHaveURL(origin+'/admin'+path.replace(/^\/shop/,'/commerce')+'?page=2#record')
 await expect(page.locator('.ax-admin-content').getByRole('heading',{level:1,name:pageHeading(m.view,m.title,path),exact:true})).toBeVisible()
 expect(await page.evaluate(()=>localStorage.getItem('df_shop_admin_token'))).toBeNull()
 expect(await page.evaluate(()=>!!localStorage.getItem('df_platform_admin_token'))).toBeTruthy()
})
for (const width of [390, 1366]) {
 test('workspace switcher navigates once and closes at ' + width, async ({ page }) => {
  await page.setViewportSize({ width, height: 844 })
  await session(page)
  await fixture(page)
  const products = origin + '/admin/commerce/products'
  const categories = origin + '/admin/commerce/categories'
  await page.goto(products)
  const trigger = page.locator('.workspace-switcher')
  const menu = page.locator('.workspace-tabs:visible')
  await trigger.click()
  await menu.getByRole('link', { name: '商品分类' }).click()
  await expect(page).toHaveURL(categories)
  await expect(menu).toHaveCount(0)
  for (const [key, name, url] of [['Enter', '商品列表', products], ['Space', '商品分类', categories]]) {
   await trigger.click()
   const item = menu.getByRole('menuitem', { name })
   await item.focus()
   await page.keyboard.press(key)
   await expect(page).toHaveURL(url)
   await expect(menu).toHaveCount(0)
  }
  await page.goBack()
  await expect(page).toHaveURL(products)
 })
}
test('shop role cannot access platform functions and keeps valid session',async({page})=>{
 await session(page,'shop_admin');await fixture(page)
 for(const path of ['/settings/account','/finance/overview','/marketing/rewards','/temple/list']){
  await page.goto(origin+'/admin'+path);await expect(page).toHaveURL(/\/admin\/commerce\/dashboard$/)
  await expect(page.getByText('系统治理',{exact:true})).toHaveCount(0)
  await expect(page.getByText('增长运营',{exact:true})).toHaveCount(0)
 }
 expect(await page.evaluate(()=>!!localStorage.getItem('df_platform_admin_token'))).toBeTruthy()
})
test('platform service cannot bypass restricted child via broad parent',async({page})=>{
 await session(page,'platform_service');await fixture(page)
 await page.goto(origin+'/admin/marketing/rewards');await expect(page).toHaveURL(/\/admin\/dashboard$/)
 await expect(page.getByText('积分活动与奖品',{exact:true})).toHaveCount(0)
})
test('anonymous legacy login preserves intended page',async({page})=>{
 await page.goto(origin+'/shop/login?redirect=%2Forders%2F9')
 await expect(page).toHaveURL(origin+'/admin/login?redirect=%2Fcommerce%2Forders%2F9')
 await expect(page.getByLabel('邮箱／用户名', { exact: true })).toBeVisible()
})
test('legacy login discards external redirects without issuing an external request',async({page})=>{
 const external:string[]=[]
 await page.route('https://outside.invalid/**',route=>{external.push(route.request().url());return route.abort()})
 await page.goto(origin+'/shop/login?redirect=%2F%2Foutside.invalid%2Flogin&tab=orders#sign-in')
 await expect(page).toHaveURL(origin+'/admin/login?tab=orders#sign-in')
 await expect(page.getByLabel('邮箱／用户名', { exact: true })).toBeVisible()
 expect(external).toEqual([])
})
test('existing unified identity wins over old shop session',async({page})=>{
 await session(page);await fixture(page)
 await page.addInitScript(value=>{if(!sessionStorage.getItem('oldSeeded')){localStorage.setItem('df_shop_admin_token',value);sessionStorage.setItem('oldSeeded','1')}},token('shop_admin'))
 await page.goto(origin+'/shop/products');await expect(page).toHaveURL(/\/admin\/commerce\/products$/)
 expect(await page.evaluate(()=>JSON.parse(atob(localStorage.getItem('df_platform_admin_token')!.split('.')[1])).roles)).toEqual(['platform_super'])
})
test('unified logout clears both sessions and old bookmark requires login',async({page})=>{
 await session(page,'shop_admin',true);await fixture(page);await page.goto(origin+'/shop/dashboard')
 await page.locator('.ax-admin-header__right .el-dropdown').click()
 await page.getByText('退出登录',{exact:true}).click();await page.locator('.el-message-box').getByRole('button',{name:'退出',exact:true}).click()
 await expect(page).toHaveURL(/\/admin\/login$/)
 await page.goto(origin+'/shop/products');await expect(page).toHaveURL(/\/admin\/login\?redirect=/)
 expect(await page.evaluate(()=>localStorage.getItem('df_platform_admin_token'))).toBeNull()
})

const product={id:1,name:'积分专属香囊',category:'生活礼品',description:'独立运营',image:'',pointsPrice:2,stock:3,status:'on_sale',version:1}
test('write: shop admin independently creates a points product and ships redemption',async({page},testInfo)=>{
 const token='e30.'+Buffer.from(JSON.stringify({roles:['shop_admin'],clientId:'shop-admin'})).toString('base64url')+'.test'
 await page.addInitScript(t=>localStorage.setItem('df_platform_admin_token',t),token)
 let saved:any,shipped:any
 await page.route('**/api/v1/**',async route=>{
  const req=route.request(),path=new URL(req.url()).pathname;let data:any={}
  if(path.endsWith('/points/report'))data={productCount:1,orderCount:1,pointsSpent:2,pendingCount:1}
  else if(path.endsWith('/points/products')&&req.method()==='POST'){saved=req.postDataJSON();data={...saved,id:2,version:1}}
  else if(path.endsWith('/points/products'))data=[product]
  else if(path.endsWith('/points/orders'))data=[{id:1,orderNo:'PT-test',productName:product.name,quantity:1,pointsTotal:2,status:'pending',receiver:'测试',mobile:'13800000000',address:'测试地址',createdAt:'2026-09-07',carrier:'',trackingNo:''}]
  else if(path.endsWith('/points/orders/1/ship')){shipped=req.postDataJSON();data={success:true}}
  await route.fulfill({json:{code:0,message:'ok',data}})
 })
 await page.goto('http://127.0.0.1:5388/admin/commerce/points-mall')
 await expect(page.getByRole('heading',{name:'积分商城'})).toBeVisible()
 await page.getByRole('button',{name:'新增积分商品'}).click()
 const dialog=page.getByRole('dialog')
 await dialog.getByRole('textbox').nth(0).fill('独立积分礼品')
 await dialog.getByRole('button',{name:'保存',exact:true}).click()
 await expect(dialog).not.toBeVisible()
 expect(saved.name).toBe('独立积分礼品');expect(saved.status).toBe('draft')
 await page.getByRole('tab',{name:'兑换订单'}).click()
 await page.getByRole('button',{name:'发货',exact:true}).click()
 await dialog.getByRole('textbox').nth(0).fill('顺丰')
 await dialog.getByRole('textbox').nth(1).fill('SF123456')
 await dialog.getByRole('button',{name:'确认发货'}).click()
 await expect(dialog).not.toBeVisible()
 await expect(page.locator('.el-loading-mask')).toHaveCount(0)
 expect(shipped).toEqual({carrier:'顺丰',trackingNo:'SF123456'})
 await page.screenshot({path:testInfo.outputPath('points-admin.png'),fullPage:true})
})
test('write: product create keeps payload and returns to unified list',async({page})=>{
 await session(page,'shop_admin');await fixture(page);let saved:any
 await page.route('**/api/v1/admin/products**',async route=>{
  const req=route.request(),path=new URL(req.url()).pathname
  let data:any={list:[],total:0}
  if(path.endsWith('/categories'))data={list:[{id:1,name:'测试分类',parentId:0,level:1,sort:1}],total:1}
  if(req.method()==='POST'){saved=req.postDataJSON();data={id:1}}
  await route.fulfill({json:{code:0,data}})
 })
 await page.goto(origin+'/admin/commerce/products/edit')
 await page.getByRole('textbox',{name:/商品名称/}).fill('迁移商品')
 await page.getByRole('combobox',{name:'所属分类'}).click();await page.getByRole('option',{name:'测试分类'}).click()
 await page.getByRole('textbox',{name:/商品主图/}).fill('https://example.com/gift.png');await page.getByRole('button',{name:'填入',exact:true}).click()
 await page.getByRole('spinbutton',{name:/售价/}).fill('88')
 await page.getByRole('spinbutton',{name:/库存/}).fill('10')
 await page.getByRole('button',{name:'保存为草稿',exact:true}).click();await expect(page).toHaveURL(/\/admin\/commerce\/products$/)
 expect(saved).toMatchObject({name:'迁移商品',categoryId:1,price:88,stock:10,mainImage:'https://example.com/gift.png'})
})
for(const diy of [false,true])test(`write: ${diy?'DIY':'cash'} order shipping`,async({page})=>{
 await session(page,'shop_admin');await fixture(page);let shipped:any,status=diy?'awaiting_shipment':'paid'
 const api=diy?'/admin/diy/orders/1':'/admin/orders/1'
 await page.route('**/api/v1'+api+'**',async route=>{
  if(route.request().method()==='PUT'){shipped=route.request().postDataJSON();status='shipped'}
  await route.fulfill({json:{code:0,data:{...baseData,id:1,orderNo:'MIGRATION-ORDER',status,paymentStatus:'success',items:[],materialFee:88,blessFee:0,totalFee:88,totalAmount:88,payAmount:88}}})
 })
 await page.goto(origin+'/admin/commerce/'+(diy?'diy-orders':'orders')+'/1')
 await page.getByRole('button',{name:'发货',exact:true}).click()
 const dialog=page.locator('.el-dialog:visible')
 await dialog.locator('.el-select__wrapper').click();await page.getByRole('option',{name:'顺丰速运'}).click()
 await dialog.getByPlaceholder('请输入运单号').fill('SF-MIGRATION')
 await dialog.getByRole('button',{name:/确认发货|发货/}).click()
 await page.locator('.el-message-box').getByRole('button',{name:'确认发货',exact:true}).click()
 await expect(dialog).not.toBeVisible();expect(shipped).toMatchObject({expressCompany:'顺丰速运',trackingNo:'SF-MIGRATION'})
 await expect(page.getByRole('button',{name:'发货',exact:true})).toHaveCount(0)
})
test('write: return review and received goods and refund remain available',async({page})=>{
 await session(page,'shop_admin');await fixture(page);let status='pending_review';const writes:any[]=[]
 await page.route('**/api/v1/admin/orders/returns/1**',async route=>{
  const req=route.request(),path=new URL(req.url()).pathname
  if(req.method()==='PUT'){writes.push({path,body:req.postData()?req.postDataJSON():{}});status=path.endsWith('/review')?'approved':path.endsWith('/receive')?'return_received':'refunding'}
  await route.fulfill({json:{code:0,data:{...baseData,id:1,returnNo:'RETURN-MIGRATION',status,refundAmount:88,orderId:1}}})
 })
 await page.goto(origin+'/admin/commerce/returns/1');await page.getByRole('button',{name:'通过审核',exact:true}).click()
 await page.locator('.el-message-box textarea').fill('测试收件说明');await page.locator('.el-message-box').getByRole('button',{name:'确认通过'}).click()
 await expect(page.locator('.el-message-box')).not.toBeVisible();expect(writes[0].body).toMatchObject({action:'approve',reason:'测试收件说明'})
 status='return_shipping';await page.reload();await page.getByRole('button',{name:'确认收到退货'}).click();await page.locator('.el-message-box').getByRole('button',{name:'确定',exact:true}).click()
 await expect(page.locator('.el-message-box')).not.toBeVisible();expect(writes[1].path).toContain('/receive')
 await page.getByRole('button',{name:/^退款$|发起退款|执行退款/}).click()
 await page.locator('.el-dialog:visible').getByRole('button',{name:'确认退款',exact:true}).click()
 await page.locator('.el-message-box').getByRole('button',{name:'确认退款',exact:true}).click()
 await expect(page.locator('.el-dialog:visible')).toHaveCount(0);expect(writes[2].body).toEqual({amount:88})
})
test('write: logistics company and freight template persist through unified client',async({page},testInfo)=>{
 await session(page,'shop_admin');await fixture(page);const writes:any[]=[]
 await page.route('**/api/v1/admin/logistics/**',async route=>{
  if(route.request().method()==='POST')writes.push({path:new URL(route.request().url()).pathname,body:route.request().postDataJSON()})
  await route.fulfill({json:{code:0,data:{id:1,list:[],total:0}}})
 })
 await page.goto(origin+'/admin/commerce/logistics');await page.getByRole('button',{name:'新建',exact:true}).click()
 let dialog=page.locator('.el-dialog:visible')
 await dialog.getByRole('textbox',{name:/编码/}).fill('TEST');await dialog.getByRole('textbox',{name:/名称/}).fill('测试物流')
 await dialog.getByRole('button',{name:'保存',exact:true}).click();await expect(dialog).not.toBeVisible()
 await page.getByRole('tab',{name:'运费模板'}).click();await page.getByRole('button',{name:'新建',exact:true}).click()
 dialog=page.locator('.el-dialog:visible');await dialog.getByRole('textbox',{name:'模板名称'}).fill('测试运费')
 await dialog.getByRole('button',{name:'保存',exact:true}).click();await expect(dialog).not.toBeVisible()
 expect(writes[0].body).toMatchObject({code:'TEST',name:'测试物流'});expect(writes[1].body).toMatchObject({name:'测试运费',type:'by_piece'})
 await page.screenshot({path:testInfo.outputPath('logistics.png'),fullPage:true})
})
test('legacy service creation bookmark opens current consecration catalog',async({page})=>{
 await session(page,'shop_admin');await fixture(page)
 await page.goto(origin+'/admin/commerce/services/edit')
 await expect(page).toHaveURL(origin+'/admin/commerce/services')
 await expect(page.locator('.ax-admin-content').getByRole('heading',{level:1,name:'DIY 开光服务',exact:true})).toBeVisible()
 await expect(page.getByText('当前开光服务',{exact:true})).toBeVisible()
 await expect(page.getByRole('button',{name:/新增|新建|保存/})).toHaveCount(0)
})
test('legacy service editing preserves historical order configuration',async({page})=>{
 await session(page,'shop_admin');await fixture(page);let saved:any
 const legacy={id:1,serviceName:'历史开光配置',templeCode:'T-TEST',masterCode:'M-TEST',price:88,description:'历史订单',status:'on_shelf'}
 await page.route('**/api/v1/admin/diy/blessing-services/1',async route=>{
  if(route.request().method()==='PUT')saved=route.request().postDataJSON()
  await route.fulfill({json:{code:0,data:legacy}})
 })
 await page.goto(origin+'/admin/commerce/services/edit/1')
 await expect(page.getByRole('textbox',{name:/服务名称/})).toHaveValue(legacy.serviceName)
 await page.getByRole('textbox',{name:/服务名称/}).fill('历史开光配置更新')
 await page.getByRole('button',{name:'保存',exact:true}).click()
 await expect(page).toHaveURL(origin+'/admin/commerce/services')
 expect(saved).toMatchObject({serviceName:'历史开光配置更新',templeCode:'T-TEST',masterCode:'M-TEST',price:88,description:'历史订单',status:'on_shelf'})
})
for(const kind of ['categories','materials'])test(`write: ${kind} creation preserves form`,async({page})=>{
 await session(page,'shop_admin');await fixture(page);let saved:any
 // Saving a material also enqueues translation. Capture only the creation request.
 const createPath=kind==='categories'?'products/categories':'diy/materials'
 await page.route('**/api/v1/admin/'+createPath,async route=>{
  if(route.request().method()==='POST'){saved=route.request().postDataJSON();await route.fulfill({json:{code:0,data:{id:1}}})}
  else await route.fallback()
 })
 await page.goto(origin+'/admin/commerce/'+kind+(kind==='categories'?'':'/edit'))
 if(kind==='categories'){
  await page.getByRole('button',{name:'新建分类',exact:true}).click()
  await page.locator('.el-dialog:visible').getByRole('textbox').first().fill('迁移分类')
  await page.locator('.el-dialog:visible').getByRole('button',{name:'保存',exact:true}).click()
  await expect(page.locator('.el-dialog:visible')).toHaveCount(0)
  expect(saved).toMatchObject({name:'迁移分类',parentId:0})
 }else {
  await page.getByRole('textbox',{name:/材料名称/}).fill('迁移材料')
  await page.getByRole('button',{name:'保存草稿',exact:true}).click();await expect(page).toHaveURL(origin+'/admin/commerce/'+kind)
  expect(saved).toMatchObject({name:'迁移材料',unit:'颗',category:'main_bead'})
 }
})

for (const area of ['admin', 'temple']) {
 test('account entry keeps registration scoped and protects the reset form — ' + area, async ({ page }) => {
  await fixture(page)
  await page.setViewportSize({ width: 320, height: 720 })
  await page.goto(origin + '/' + area + '/login')
  await page.getByLabel('邮箱／用户名', { exact: true }).fill('staff@example.test')
  await page.getByLabel('密码', { exact: true }).fill('local-input')
  await page.getByRole('button', { name: '显示密码' }).click()
  await expect(page.getByLabel('密码', { exact: true })).toHaveAttribute('type', 'text')
  await page.getByRole('button', { name: '忘记密码' }).click()
  await expect(page.getByLabel('已验证邮箱')).toHaveValue('staff@example.test')
  await expect(page.getByLabel('新密码', { exact: true })).toHaveValue('')
  await page.getByRole('button', { name: '返回登录' }).click()
  const register = page.getByRole('button', { name: '注册账号 · 申请寺院入驻' })
  if (area === 'temple') {
   await register.click()
   await expect(page.getByLabel('用户名', { exact: true })).toBeVisible()
  } else await expect(register).toHaveCount(0)
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBeTruthy()
 })
}

for (const role of ['platform_super', 'shop_admin', 'temple_admin']) {
 test('account menu opens email recovery without leaving the workspace — ' + role, async ({ page }) => {
  await session(page, role)
  await fixture(page)
  await page.setViewportSize({ width: 390, height: 844 })
  await page.goto(origin + (role === 'temple_admin' ? '/temple/settings' : role === 'shop_admin' ? '/admin/commerce/dashboard' : '/admin/dashboard'))
  await page.locator('.ax-admin-header__right .el-dropdown').click()
  await page.getByText('我的账号', { exact: true }).click()
  const panel = page.getByRole('dialog')
  await expect(panel).toContainText('迁移验收管理员')
  if (role === 'temple_admin') await expect(panel).toContainText('示例寺院')
  await panel.getByRole('button', { name: '通过邮箱重置密码' }).click()
  await expect(panel.getByLabel('新密码', { exact: true })).toBeVisible()
  await panel.getByRole('button', { name: '返回', exact: true }).click()
  await expect(panel.getByText('登录账号')).toBeVisible()
 })
}

test('product editor keeps malformed records read-only and retries with complete data', async ({page}) => {
 await session(page,'shop_admin')
 await fixture(page)
 let reads=0
 const errors:string[]=[]
 page.on('pageerror',error=>errors.push(error.message))
 await page.route('**/admin/products/9', route => {
  const data={id:9,name:'木珠手串',categoryId:1,price:100,stock:3,tags:++reads===1 ? [] : '木珠'}
  return route.fulfill({json:{code:0,data}})
 })
 await page.goto(origin+'/admin/commerce/products/edit/9')
 await expect(page.getByText('商品加载失败，请重试后再编辑，避免覆盖已有数据。')).toBeVisible()
 await expect(page.getByRole('button',{name:'保存修改'})).toHaveCount(0)
 await page.getByRole('button',{name:'重新加载'}).click()
 await expect(page.getByRole('textbox',{name:/商品名称/})).toHaveValue('木珠手串')
 await expect(page.getByRole('button',{name:'保存修改'})).toBeEnabled()
 expect(errors).toEqual([])
})

for (const role of ['platform_super', 'shop_admin']) {
 test('DIY mock review setting and manual queue for ' + role, async ({page}) => {
  await session(page, role)
  await fixture(page)
  const writes:boolean[]=[]
  const example = {id:1, orderNo:'DIY-PAID',status:'pending_review',paymentStatus:'success',totalFee:90,materialFee:90,blessFee:0,items:[]}
  const orders = [example, {...example,id:2,orderNo:'DIY-UNPAID',paymentStatus:'pending'}]
  await page.route('**/api/v1/admin/diy/**',async r=>{
   const req=r.request(),url=new URL(req.url())
   if (url.pathname.endsWith('/review-policy')) {
    if(req.method()==='PUT') writes.push(req.postDataJSON().enabled)
    return r.fulfill({json:{code:0,data:{enabled:writes.at(-1)??false}}})
   }
   const item=orders.find(o=>url.pathname.endsWith('/orders/'+o.id))
   const filter=url.searchParams.get('status')
   const list=filter==='pending_payment'?[orders[1]]:filter==='pending_review'?[orders[0]]:orders
   return r.fulfill({json:{code:0,data:item||{list,total:list.length}}})
  })
  await page.setViewportSize({width:role==='shop_admin'?390:1280,height:850})
  await page.goto(origin+'/admin/commerce/diy-orders')
  const toggle=page.getByRole('switch',{name:'模拟订单自动审核'})
  if(role==='shop_admin'){
   await expect(toggle).toHaveCount(0)
   await expect(page.getByText('已关闭',{exact:true})).toBeVisible()
  }else{
   await expect(toggle).not.toBeChecked()
   await page.locator('.review-policy .el-switch').click()
   const confirm=page.getByRole('dialog')
   await expect(confirm).toContainText('真实订单和已有订单仍由人工审核')
   await confirm.getByRole('button',{name:'取消'}).click()
   await expect(confirm).toBeHidden()
   expect(writes).toEqual([])
   await page.locator('.review-policy .el-switch').click()
   await confirm.getByRole('button',{name:'确认'}).click()
   await expect(toggle).toBeChecked()
   await page.reload()
   await expect(toggle).toBeChecked()
   await page.locator('.review-policy .el-switch').click()
   await confirm.getByRole('button',{name:'确认'}).click()
   await expect(toggle).not.toBeChecked()
   expect(writes).toEqual([true,false])
  }
  const visibleList=page.locator(role==='shop_admin'?'.mobile-task-list':'.desktop-table .el-table')
  await expect(visibleList).toContainText('待付款')
  await expect(visibleList).toContainText('待审核')
  await page.locator('.ax-status-form .el-select__wrapper').click()
  await page.getByRole('option',{name:'待审核',exact:true}).click()
  if(role==='platform_super') await page.getByRole('button',{name:'查询',exact:true}).click()
  await expect(visibleList).not.toContainText('DIY-UNPAID')
  await expect(visibleList).toContainText('DIY-PAID')
  await page.goto(origin+'/admin/commerce/diy-orders/2')
  await expect(page.getByText('尚未付款，无需审核。')).toBeVisible()
  await expect(page.getByRole('button',{name:'通过审核'})).toHaveCount(0)
  await expect(page.getByRole('button',{name:'拒绝',exact:true})).toHaveCount(0)
  await page.goto(origin+'/admin/commerce/diy-orders/1')
  await expect(page.getByRole('button',{name:'通过审核'})).toBeVisible()
  if(role==='shop_admin')expect(writes).toEqual([])
 })
}

for (const width of [320, 1440]) test('platform menu consolidates destinations and keeps section deep links at '+width, async({page})=>{
 await session(page)
 await fixture(page)
 await page.setViewportSize({width,height:850})
 const menu=page.locator('#admin-navigation')
 const open=async()=>{if(width<992) await page.getByRole('button',{name:'打开主导航'}).click()}
 const search=menu.getByRole('textbox',{name:'关键词'})
 await page.goto(origin+'/admin/dashboard')
 await open()
 await expect(menu.locator('.menu-block')).toHaveCount(9)
 if(width>=992) await expect(menu.locator('a.menu-link')).toHaveCount(44)
 for(const [term,target] of [['发货','手串订单'],['手串','手串材料'],['创作返利','创作返利'],['支付对账','支付对账与退款'],['设计广场','手串设计广场'],['模型庫','模型库'],['DIY 订单','手串订单']]){
   await search.fill(term)
   await expect(menu.getByRole('menuitem',{name:target,exact:true})).toBeVisible()
 }
 await search.fill('成长体系')
 await expect(menu.getByRole('menuitem')).toHaveCount(0)
 await search.fill('寺院初审')
 await search.press('Enter')
 await expect(page).toHaveURL(/\/temple\/review$/)
 const switcher=page.getByRole('button',{name:'入驻与资质',exact:true})
 await switcher.click()
 const tabs=page.locator('.workspace-tabs:visible')
 await expect(tabs.getByRole('link',{name:'寺院初审与终审'})).toHaveAttribute('aria-current','page')
 await tabs.getByRole('link',{name:'法师资质审核'}).click()
 await expect(page).toHaveURL(/\/master\/review$/)
 await page.reload()
 await switcher.click()
 await expect(tabs.getByRole('link',{name:'法师资质审核'})).toHaveAttribute('aria-current','page')
 await page.keyboard.press('Escape')
 await expect(tabs).toHaveCount(0)
 await open()
 await expect(menu.getByRole('menuitem',{name:'入驻与资质'})).toHaveAttribute('aria-current','page')
 expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1)).toBeTruthy()
})

test('platform menu routes each commerce task to its only processing list',async({page})=>{
 await session(page)
 await fixture(page)
 const writes:string[]=[]
 await page.route('**/api/v1/admin/**',async r=>{
   const req=r.request(),url=new URL(req.url()),status=url.searchParams.get('status')
   if(req.method()!=='GET')writes.push(req.method())
   if(url.pathname.endsWith('/orders/report'))return r.fulfill({json:{code:0,data:{todayOrders:2,todaySales:10,pendingShip:1,totalSales:40,trend:[],topProducts:[]}}})
   if(url.pathname.endsWith('/points/report'))return r.fulfill({json:{code:0,data:{pendingCount:3,orderCount:8,pointsSpent:4,productCount:2}}})
   if(url.pathname.endsWith('/diy/orders'))return r.fulfill({json:{code:0,data:{list:[],total:status==='pending_review'?4:5}}})
   if(url.pathname.endsWith('/points/orders')||url.pathname.endsWith('/points/products'))return r.fulfill({json:{code:0,data:[]}})
   return r.fallback()
 })
 await page.goto(origin+'/admin/commerce/dashboard?source=old#start')
 await expect(page).toHaveURL(origin+'/admin/commerce?source=old#start')
 const main=page.locator('main')
 await expect(page.locator('#admin-page-heading').getByRole('heading',{name:'商城概览'})).toBeVisible()
 await expect(main.getByRole('tab',{name:'DIY 订单'})).toHaveCount(0)
 const task=main.getByRole('link',{name:/手串待审核/})
 await expect(task).toContainText('4')
 const query=page.waitForRequest(r=>r.url().includes('/admin/diy/orders?')&&r.url().includes('size=20'))
 await task.click()
 expect(new URL((await query).url()).searchParams.get('status')).toBe('pending_review')
 await expect(page.locator('#admin-page-heading').getByRole('heading',{name:'手串订单'})).toBeVisible()
 await page.goBack()
 const points=main.getByRole('link',{name:/积分兑换待发货/})
 await expect(points).toContainText('3')
 const redemption=page.waitForRequest(r=>r.url().includes('/admin/points/orders?'))
 await points.click()
 expect(new URL((await redemption).url()).searchParams.get('status')).toBe('pending')
 await expect(page.locator('#admin-page-heading').getByRole('heading',{name:'积分兑换单'})).toBeVisible()
 await main.getByRole('link',{name:'积分商品'}).click()
 await expect(page.locator('#admin-page-heading').getByRole('heading',{name:'积分商品'})).toBeVisible()
 await expect(main.getByRole('button',{name:'新增积分商品'})).toBeVisible()
 expect(writes).toEqual([])
})

test('platform menu separates payments, settlement, reporting and design moderation',async({page})=>{
 await session(page);await fixture(page)
 const main=page.locator('main')
 await page.goto(origin+'/admin/finance/temple')
 await page.getByRole('button',{name:'结算管理',exact:true}).click()
 await page.locator('.workspace-tabs:visible').getByRole('link',{name:'法师结算'}).click()
 await expect(main.getByRole('tab',{name:'提现记录'})).toHaveCount(0)
 await main.getByRole('link',{name:'法师提现记录'}).click()
 await expect(page).toHaveURL(/finance\/reconcile\?applicantType=master$/)
 await expect(page.locator('#admin-page-heading').getByRole('heading',{name:'提现审核'})).toBeVisible()
 await page.goto(origin+'/admin/finance/summary')
 await expect(main.getByRole('button',{name:'生成报表'})).toBeVisible()
 await expect(main.getByRole('tab',{name:'提现审核'})).toHaveCount(0)
 await page.goto(origin+'/admin/finance/payments')
 await expect(page.locator('#admin-page-heading').getByRole('heading',{name:'支付对账与退款'})).toBeVisible()
 await page.goto(origin+'/admin/commerce/materials')
 await expect(main.getByText('设计广场管理',{exact:true})).toHaveCount(0)
 await page.goto(origin+'/admin/audit/bracelets')
 await expect(page.locator('#admin-page-heading').getByRole('heading',{name:'手串设计广场'})).toBeVisible()
 await expect(main.getByText(/查看已发布作品/)).toBeVisible()
})

for (const [role,path,selector] of [
  ['platform_super','/admin/dashboard','.dashboard'],
  ['shop_admin','/admin/commerce/dashboard','.dashboard'],
  ['temple_admin','/temple/dashboard','.temple-workspace']
]) {
  test('wide dashboard fills the space beside either sidebar — '+role, async ({page})=>{
    await session(page,role)
    await fixture(page)
    await page.setViewportSize({width:2560,height:1200})
    await page.goto(origin+path)
    const body=page.locator('.ax-admin-main')
    const board=body.locator(selector).first()
    await expect(board).toBeVisible()
    for(const label of ['收起主导航','展开主导航']) {
      const toggle=page.getByRole('button',{name:label,exact:true})
      await expect(toggle).toBeVisible()
      const frame=(await body.boundingBox())!, panel=(await board.boundingBox())!
      expect(Math.abs(panel.width-frame.width)).toBeLessThanOrEqual(2)
      expect(frame.x+frame.width).toBeCloseTo(await page.evaluate(()=>document.documentElement.clientWidth),0)
      expect(await body.evaluate(el=>el.scrollWidth-el.clientWidth)).toBeLessThanOrEqual(1)
      await toggle.click()
      await page.evaluate(()=>Promise.all(document.getAnimations().filter(a=>a.effect?.getComputedTiming().iterations!==Infinity).map(a=>a.finished.catch(()=>{}))))
    }
  })
}

for (const [role, path, api, title, label, record] of [
 ['platform_super','/admin/user/list','/admin/users','用户详情','示例信众',{userId:91,nickname:'示例信众',mobile:'13900000000',region:'杭州',totalOrders:0,totalSpent:0,status:'normal'}],
 ['platform_super','/admin/master/list','/admin/platform/masters','法师详情','示例师傅',{dharmaName:'示例师傅',authStatus:'approved',manageBy:'platform',specialties:[]}],
 ['platform_super','/admin/temple/list','/admin/platform/temples','寺院详情','示例场所',{name:'示例场所',region:'杭州',type:'寺院'}],
 ['shop_admin','/admin/commerce/orders?status=paid&page=2','/admin/orders','订单详情','ORDER-91',{orderNo:'ORDER-91',userId:11,payAmount:128,status:'paid'}],
 ['temple_admin','/temple/bookings','/admin/bookings','预约详情','BOOK-91',{id:'BOOK-91',masterName:'示例师傅',serviceName:'祈福',totalFee:68,status:'pending'}],
 ['temple_admin','/temple/blessing-tasks','/admin/temples/blessing-tasks','开光任务详情','TASK-91',{taskNo:'TASK-91',masterCode:'M001',status:'assigned'}]
] as const) {
 test('list preview preserves route and keyboard focus — '+title,async({page})=>{
  await session(page,role)
  await fixture(page)
  await page.setViewportSize({width:1440,height:900})
  await page.route('**/api/v1/**',route=>{
    if(new URL(route.request().url()).pathname!=='/api/v1'+api)return route.fallback()
    return route.fulfill({json:{code:0,data:{list:[{id:91,createTime:'2026-12-12',createdAt:'2026-12-12',...record}],total:31}}})
  })
  await page.goto(origin+path)
  const trigger=page.locator('.ax-preview-trigger').filter({hasText:label}).first()
  await expect(trigger).toBeVisible()
  const start=page.url()
  await trigger.focus()
  await page.keyboard.press('Enter')
  const drawer=page.getByRole('dialog',{name:title})
  await expect(drawer).toBeVisible()
  await expect(drawer).toContainText(label)
  await expect(drawer.getByRole('link',{name:'查看详情'})).toBeVisible()
  if(role==='platform_super') await expect(drawer).not.toContainText('13900000000')
  await page.keyboard.press('Escape')
  await expect(drawer).toHaveCount(0)
  await expect(trigger).toBeFocused()
  await expect(page).toHaveURL(start)
  if(role==='shop_admin') await expect(page).toHaveURL(/status=paid&page=2/)
 })
}
