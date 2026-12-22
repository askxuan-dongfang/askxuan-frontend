import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import test from 'node:test'
const require=createRequire(new URL('../../apps/web-platform-admin/package.json',import.meta.url))
const ts=require('typescript'),{createRouter,createMemoryHistory}=require('vue-router')
const read=path=>readFileSync(new URL(path,import.meta.url),'utf8')
function compile(source,bindings={}){
 const js=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText
 const exports={};new Function('exports','require',js)(exports,name=>bindings[name]??{});return exports
}
const {adminWorkspaces,activeWorkspacePath,workspaceForPath,workspaceItemForPath,agentCenterSections}=compile(read('./workspaces.ts'))
const platform=compile(read('../../apps/web-platform-admin/src/router/platformMenu.ts'))
const {canAccessRoute,defaultRoute}=compile(read('../../apps/web-platform-admin/src/router/access.ts'))
const {agentCenterRoutes}=compile(read('../../apps/web-platform-admin/src/router/agentCenter.ts'),{'@/views/ai/centerNavigation':{agentCenterSections}})
const {commerceRoutes}=compile(read('../../apps/web-platform-admin/src/commerce/routes.ts'))
const routerSource=read('../../apps/web-platform-admin/src/router/index.ts')
const definitions=routerSource.slice(routerSource.indexOf('const routes:'),routerSource.indexOf('const router ='))
const js=ts.transpileModule(definitions,{compilerOptions:{target:ts.ScriptTarget.ES2020}}).outputText
const routes=new Function('commerceRoutes','agentCenterRoutes','defaultRoute','useAuthStore','Layout',js+'\nreturn routes')(commerceRoutes,agentCenterRoutes,defaultRoute,()=>({roles:['platform_super']}),{})
const router=createRouter({history:createMemoryHistory(),routes})
const visible=roles=>adminWorkspaces.flatMap(group=>group.children.filter(item=>!item.pending&&canAccessRoute(router.resolve(item.path),roles)).map(item=>item.path))
test('super admin menu covers nine groups and all 44 daily destinations without duplicate links',()=>{
 const {platformGroups,platformItem}=platform
 assert.deepEqual(platformGroups.map(g=>[g.title,g.children.length]), [
   ['工作台',3],['机构与用户',3],['订单与履约',6],['商品与手串',4],['审核与治理',5],
   ['财务中心',5],['运营中心',6],['AI 开发中心',7],['系统设置',5],
 ])
 const items=platformGroups.flatMap(g=>g.children)
 const paths=items.flatMap(item=>(item.pages || [item]).map(p=>p.path))
 for(const link of items.flatMap(item=>item.shortcuts || [])){
   assert.ok(canAccessRoute(router.resolve(link.path),['platform_super']))
   assert.ok(!canAccessRoute(router.resolve(link.path),['shop_admin']))
 }
 assert.equal(items.length,44)
 assert.equal(new Set(paths).size,paths.length)
 for(const path of paths){
   const route=router.resolve(path)
   assert.equal(route.matched.at(-1)?.path,path)
   assert.ok(canAccessRoute(route,['platform_super']),path)
   assert.ok(platformItem(path))
 }
 for(const route of router.getRoutes().filter(r=>!r.redirect&&!r.children.length&&!r.path.includes(':')&&!['/login','/access-denied','/master/create','/marketing/growth'].includes(r.path))){
   assert.ok(platformItem(route.path),route.path)
 }
 assert.ok(!platformItem('/marketing/growth'))
 for(const path of ['/finance/payments','/finance/summary','/audit/bracelets','/commerce/points-orders']){
   for(const role of ['shop_admin','platform_service','temple_admin','operator']){
     assert.equal(canAccessRoute(router.resolve(path),[role],{clientId:'platform-admin',authzScope:'platform',permissions:['platform.diy.read','platform.points.read','platform.finance.read']}),false,path)
   }
 }
})
test('existing role catalog retains its independent navigation and permission boundaries',()=>{
 assert.deepEqual(adminWorkspaces.map(g=>g.title),['工作台','机构与人员','服务与履约','商城与 DIY','审核与治理','财务中心','运营中心','AI 开发中心','基础标准','系统与权限'])
 const ai=adminWorkspaces.find(g=>g.title==='AI 开发中心')
 assert.ok(!ai.direct)
 assert.deepEqual(ai.children.map(i=>i.path),['/ai','/ai/tools','/ai/topics','/ai/knowledge','/ai/debug','/ai/runs','/ai/connections/models'])
 assert.deepEqual(ai.children.map(i=>i.title),['智能体工作台','技能与工具','专题报告','知识库','测试与评测','运行监控','系统设置'])
 for (const entry of agentCenterSections) {
  assert.ok(ai.children.some(i=>i.path===activeWorkspacePath(entry.path)),entry.path)
  assert.deepEqual(router.resolve(entry.path).meta.roles,['platform_super'])
 }
 const targets=adminWorkspaces.flatMap(group=>group.children.filter(item=>!item.pending).map(item=>item.path))
 assert.equal(new Set(targets).size,targets.length)
 for(const path of targets)assert.equal(router.resolve(path).matched.at(-1)?.path,path,`Missing route ${path}`)
 const baseline=JSON.parse(read('../../scripts/platform-routes.json'))
 for(const path of baseline.filter(path=>!path.includes(':')&&!['/','/login','/settings/ai'].includes(path))) {
  assert.ok(workspaceForPath(path),`Unmapped existing platform route ${path}`)
 }
 assert.equal(adminWorkspaces.flatMap(g=>g.children).filter(i=>i.pending).length,0)
 assert.equal(workspaceForPath('/marketing/home-display').title,'运营中心')
 assert.equal(workspaceForPath('/marketing/notifications').title,'运营中心')
 assert.equal(visible(['platform_super']).includes('/marketing/notifications'),true)
 assert.equal(visible(['shop_admin']).includes('/marketing/notifications'),false)
 assert.equal(workspaceForPath('/settings/taxonomy').title,'基础标准')
 assert.equal(workspaceForPath('/finance/reconcile').title,'财务中心')
 assert.equal(workspaceForPath('/services/overview').title,'服务与履约')
 assert.equal(workspaceForPath('/ai/report-pricing').title,'运营中心')
 assert.equal(workspaceForPath('/ai/context').title,'AI 开发中心')
})
test('hidden details and AI pages retain their workspace breadcrumbs',()=>{
 for(const [path,list]of [['/settings/accounts/12','/settings/account'],['/master/create','/master/list'],['/master/detail/m1','/master/list'],['/temple/detail/t1','/temple/list'],['/user/detail/u1','/user/list'],['/commerce/materials/edit/m1','/commerce/materials'],['/commerce/diy-orders/d1','/commerce/diy-orders'],['/ai/agent/','/ai'],['/ai/context','/ai'],['/ai/evaluations','/ai/debug'],['/ai/comparison','/ai/debug'],['/ai/feedback','/ai/debug'],['/ai/errors','/ai/runs'],['/ai/safety','/ai/connections/models'],['/ai/connections/legacy','/ai/connections/models'],['/ai/report-pricing/','/ai/report-pricing']]){
  assert.equal(activeWorkspacePath(path),list);assert.ok(workspaceForPath(path))
 }
})
test('navigation consults unchanged route roles: shop cannot acquire platform, AI, or rewards privileges',()=>{
 const shop=visible(['shop_admin']),service=visible(['platform_service']),superuser=visible(['platform_super'])
 assert.equal(defaultRoute(['shop_admin']),'/commerce/dashboard')
 assert.ok(shop.includes('/commerce/orders'));assert.ok(!shop.includes('/master/list'));assert.ok(!shop.includes('/ai'));assert.ok(!shop.includes('/commerce/creator-rewards'))
 assert.ok(service.includes('/master/list'));assert.ok(!service.includes('/commerce'));assert.ok(!service.includes('/commerce/orders'));assert.ok(!service.includes('/onboarding/review'));assert.ok(!service.includes('/settings/directory-tags'))
 for(const path of ['/onboarding/review','/ai','/ai/report-pricing','/commerce/creator-rewards','/settings/directory-tags'])assert.ok(superuser.includes(path))
})

test('shell preserves commerce page titles independently of workspace menu labels',()=>{
 const {reactive,computed,ref,watch}=require('vue')
 const routeState=reactive({path:'/dashboard',meta:{title:'平台总览'}})
 const source=read('../../apps/web-platform-admin/src/layouts/DefaultLayout.vue').match(/<script setup lang="ts">([\s\S]*?)<\/script>/)[1]
 const shell=compile(source+'\nexport {pageParent};',{
  vue:{computed,ref,watch,provide:(key,value)=>{assert.equal(key,'adminPageBar');assert.equal(value,true)}},
  'vue-router':{useRoute:()=>routeState,useRouter:()=>router},
  '../../../../packages/admin-ui/navigation':{useAdminNavigation:()=>({mobile:ref(false),drawerOpen:ref(false)})},
  '../../../../packages/admin-ui/workspaces':{adminWorkspaces,activeWorkspacePath,workspaceForPath,workspaceItemForPath},
  '@/router/access':{canAccessRoute,defaultRoute},
  '@/router/platformMenu':platform,
  '@/stores/auth':{useAuthStore:()=>({roles:['platform_super'],userInfo:{}})}
 })
 for(const route of JSON.parse(read('../../scripts/commerce-routes.json'))){
  routeState.path=route.path.replace('/:id?','/1').replace('/:id','/1')
  routeState.meta={title:route.title}
  assert.equal(router.resolve(routeState.path).meta.title,route.title,route.path)
  const target=platform.platformItem(routeState.path) || platform.platformItem(activeWorkspacePath(routeState.path))
  const owner=platform.platformGroups.find(g=>g.children.includes(target))
  assert.ok(owner,route.path)
  assert.equal(shell.pageParent.value,owner.title,route.path)
 }
})

test('each leaf page retains its own title after the shell title is removed',()=>{
 const readVue=source=>read('../../apps/web-platform-admin/src/'+source)
 let pages=0
 for(const route of router.getRoutes().filter(route=>!route.redirect&&!route.children.length)){
  const target=String(route.components?.default).match(/(?:import|require)\(['"]([^'"]+)['"]\)/)?.[1]
  const source=target?.startsWith('@/')?target.slice(2):target?.startsWith('./views/')?'commerce/'+target.slice(2):undefined
  assert.ok(source,route.path+' must resolve to a reviewed page component')
  const template=readVue(source).split('<template')[1]||''
  const title=/<PageHeader\b|<h[12]\b/.test(template)||(/<GrowthOperations\b/.test(template)&&/<h1\b/.test(read('../growth/GrowthOperations.vue')))
  assert.equal(title,true,route.path+' must have a page title')
  pages++
 }
 assert.equal(pages,86)
 assert.equal(router.resolve('/marketing/garden').meta.title,'问玄·十方')
 assert.equal(router.resolve('/marketing/garden').meta.superOnly,true)
 assert.deepEqual(router.resolve('/marketing/garden').meta.roles,['platform_super'])
 assert.deepEqual(router.resolve('/ai/connections/quota').meta.roles,['platform_super'])
})

test('shop menu groups daily tasks and retains exactly the permitted leaves', () => {
 const { shopWorkspaces } = compile(read('./workspaces.ts'))
 assert.deepEqual(shopWorkspaces.map(group => group.title), ['工作台','订单中心','商品','手串定制','经营报表'])
 const shopPaths = shopWorkspaces.flatMap(group => group.children.map(item => item.path))
 assert.deepEqual(shopPaths.sort(), visible(['shop_admin']).sort())
 for (const item of shopWorkspaces.flatMap(group => group.children)) {
  assert.equal(activeWorkspacePath(item.path + '/'), item.path)
 }
 assert.equal(activeWorkspacePath('/commerce/products/edit/1/'), '/commerce/products')
 assert.equal(activeWorkspacePath('/settings/accounts/17/'), '/settings/account')
})

test('delegated menus expose only leaves authorized for that role, including no access', () => {
 const accessible = permissions => adminWorkspaces.flatMap(group => group.children).filter(item =>
  canAccessRoute(router.resolve(item.path), ['local_operator'], {authzScope:'platform', clientId:'platform-admin', permissions})
 ).map(item => item.path)
 assert.deepEqual(accessible([]), [])
 assert.deepEqual(accessible(['platform.products.read']), ['/commerce/products','/commerce/categories'])
 assert.deepEqual(accessible(['platform.operations.read']), ['/settings/log'])
})
