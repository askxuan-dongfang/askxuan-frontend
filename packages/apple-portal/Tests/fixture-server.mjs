import { personalFixture } from './personal-fixture.mjs'
// serves only the local production bundles and synthetic data, never upstream APIs
import { managementFixture } from './management-fixture.mjs'
import { createServer } from 'node:http'
import { createReadStream, readFileSync, statSync } from 'node:fs'
import { resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

const apps = fileURLToPath(new URL('../../../apps/', import.meta.url))
const types = {js:'text/javascript',css:'text/css',html:'text/html',svg:'image/svg+xml',json:'application/json',wasm:'application/wasm',woff2:'font/woff2',png:'image/png',jpeg:'image/jpeg',jpg:'image/jpeg',webp:'image/webp',webmanifest:'application/manifest+json'}
const empty = {id:1,list:[],items:[],total:0,page:1,size:20,status:'enabled',preferenceTags:[],permissions:[],roles:[],images:[],skus:[],tags:[],salesTrend:[],topProducts:[],totalSales:0,totalOrders:0,avgOrderValue:0,refundRate:0,trend:[],records:[],logs:[],content:[],totalIncome:0,commissionIncome:0,templeIncome:0,masterIncome:0,shopIncome:0,pendingWithdraw:0,pendingCount:0,approvedCount:0,rejectedCount:0}
// Use a separate loopback port for the native UI tests so guest and signed-in
// checks can run in parallel without changing any real account or server.
const seeded = process.argv.includes('--signed-in')
const port = seeded ? 18766 : 18764
const testSession = seeded ? readFileSync(new URL('simulator-session.js', import.meta.url),'utf8') : ''
createServer((req,res) => {
  const path = new URL('http://127.0.0.1' + req.url).pathname
  const admin = ['platform-admin', 'temple-admin'].includes(req.headers['x-client-type'])
  if (path.startsWith('/api/') || path === '/yunxiu/api') {
    let data = empty
    if (path.endsWith('/auth/access')) {
      data = {...empty,templeCode:'TEST',templeName:'示例寺院'}
      // Identify only the two synthetic permission fixtures, never parse or log credentials.
      for (const role of ['catalog_operator','empty_operator']) {
        const fixture = {userId:9901,roles:[role],clientId:'platform-admin',exp:4000000000}
        if (req.headers.authorization === 'Bearer e30.'+Buffer.from(JSON.stringify(fixture)).toString('base64')+'.fixture') {
          data = {authzScope:'platform',clientId:'platform-admin',permissions:role==='catalog_operator'?['platform.products.read']:[]}
        }
      }
    }
    if (path.includes('/marketing/rewards/') || path.startsWith('/api/v1/admin/points/')) data = path.endsWith('/report') ? {} : []
    if (path.endsWith('/auth/options')) data = { emailEnabled:true, emailLogin:true, googleEnabled:false, smsEnabled:false, agreementVersion:'1' }
    data = (admin ? managementFixture(path) : personalFixture(path)) ?? data
    res.writeHead(200, {'Content-Type':'application/json'})
    return res.end(JSON.stringify({code:0,data}))
  }
  const match = path.match(/^\/(admin|temple|shop)(?:\/|$)/)
  const garden = path.startsWith('/yunxiu/park/')
  const directory = garden ? 'web-garden' : match ? match[1]==='temple' ? 'web-temple-admin' : 'web-platform-admin' : 'web-h5'
  const root = resolve(apps,directory,'dist')
  let file = resolve(root, '.'+(garden ? path.slice('/yunxiu/park'.length) : match ? path.slice(match[1].length+1) : path))
  if (match?.[1]==='shop') file = resolve(root,'legacy/shop/index.html')
  if (file!==root && !file.startsWith(root+sep)) return res.writeHead(404).end()
  if (!statSync(file,{throwIfNoEntry:false})?.isFile()) {
    if (/\.[a-z0-9]{2,9}$/i.test(path)) return res.writeHead(404).end()
    file = resolve(root,'index.html')
  }
  if (!statSync(file,{throwIfNoEntry:false})?.isFile()) return res.writeHead(503).end()
  res.writeHead(200, {'Content-Type':types[file.split('.').pop()] || 'application/octet-stream'})
  if (seeded && file.endsWith('/index.html') && !garden) {
    const html = readFileSync(file,'utf8')
    res.end(html.replace('<head>', () => '<head><script>'+testSession+'</script>'))
  } else createReadStream(file).pipe(res)
}).listen(port,'127.0.0.1', () => console.log('Local fixture listening on 127.0.0.1:'+port))
