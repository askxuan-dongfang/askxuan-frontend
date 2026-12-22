// Local-only demo data. Never connects to an account, a wallet or a production database.
import { createServer } from 'node:http'
import { fileURLToPath } from 'node:url'
import { readFileSync, existsSync, statSync } from 'node:fs'
import { resolve, extname, sep } from 'node:path'
import { community } from '../../apps/web-garden/community.mjs'
import { createVoices } from '../../apps/web-garden/voices.mjs'
const root = fileURLToPath(new URL('../../apps/web-platform-admin/dist', import.meta.url))
const ops = community(
  ':memory:',
  Date.now,
  createVoices({}),
  () => {},
  { platform: {} },
  () => undefined,
  () => [
    {
      site: 21,
      branch: 1,
      count: 2,
      connections: [
        { id: 1, alias: '一叶', guest: true },
        { id: 2, alias: '云昇', guest: false },
      ],
    },
  ],
)
const owner = {
  user: { id: 'platform_super:9901', scope: -1, name: '管理演示' },
  trial: async () => ({ text: '隔离环境试答样例' }),
  ledger: async () => ({
    mode: 'mock',
    items: [
      {
        title: '长明灯',
        mode: 'mock',
        no: 'WX-SAMPLE',
        site: 21,
        hall: 0,
        cents: 499,
        state: 'paid',
        visibility: 'private',
        created: '2026-12-22 10:00',
        expires: '2027-01-21 10:00',
      },
    ],
    totals: [
      { sku: 'lamp_month', mode: 'mock', site: 21, hall: 0, quantity: 2, paid: 1, revenue: 499, returned: 0 },
    ],
  }),
}
const visitor = { user: { id: 'customer:100', scope: null, name: '访客示例' } }
const operator = { user: { id: 'operator:9902', scope: -2, name: '分区演示' } }
const act = (action, data = {}, identity = owner) =>
  ops.handle({ site: 21, ...data, action }, '', undefined, identity)
const event = act('opsEvent', { title: '新年共修', start: '2030-01-01T10:00', capacity: 30, open: true })
act('enroll', { id: event.id, alias: '同游者' }, visitor)
act('post', { body: '示例心愿，愿家人平安', kind: '心愿', visibility: 'pending' }, visitor)
act('post', { body: '个人记录不出现在审核页面', kind: '心愿', visibility: 'private' }, visitor)
act('feedback', { body: '希望增加活动时间提醒' }, visitor)
act('opsGrant', { job: 'events', account: '9902' })
const mime = {
  '.js': 'text/javascript',
  '.css': 'text/css',
  '.html': 'text/html;charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.woff2': 'font/woff2',
}
createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost')
  const path = url.pathname
  const send = (data, code = 0, message = '') =>
    res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify({ code, data, message }))
  if (path === '/fixture') return res.writeHead(200, { 'content-type': 'text/html' }).end('Local test data')
  if (path === '/api/v1/auth/access')
    return send({
      userId: 9902,
      clientId: 'platform-admin',
      authzScope: 'platform',
      roles: [req.headers.authorization?.endsWith('.staff') ? 'platform_service' : 'platform_super'],
      permissions: [],
    })
  if (path.startsWith('/api/')) return send({ list: [], total: 0, roles: [], permissions: [] })
  if (path === '/yunxiu/api') {
    let raw = ''
    for await (const chunk of req) raw += chunk
    try {
      return send(
        await ops.handle(
          JSON.parse(raw),
          '',
          undefined,
          req.headers.authorization?.endsWith('.staff') ? operator : owner,
        ),
      )
    } catch (e) {
      return send(null, 40001, e.message)
    }
  }
  if (!path.startsWith('/admin/')) return res.writeHead(404).end()
  const p = resolve(root, path.slice(7))
  if (!p.startsWith(root + sep)) return res.writeHead(404).end()
  const file = existsSync(p) && statSync(p).isFile() ? p : resolve(root, 'index.html')
  res.writeHead(200, { 'content-type': mime[extname(file)] || 'application/octet-stream' }).end(readFileSync(file))
}).listen(Number(process.env.SF_PREVIEW_PORT || 56935), '127.0.0.1')
