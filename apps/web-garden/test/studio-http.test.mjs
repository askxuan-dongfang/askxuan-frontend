import test from 'node:test'
import assert from 'node:assert/strict'
import { gardenServer } from '../server.mjs'
import { once } from 'node:events'

test('drafts never reach public HTML, published hall, locale, maintenance and cache tags follow revisions', async (t) => {
  const adminOrigin = 'https://admin.example.test'
  const platform = { adminOrigin, authorize: async () => ({ user: { scope: -1, id: 'platform_super:11' } }) }
  const hosting = { origin: 'https://customer.example.test', path: '/yunxiu/', platform }
  const server = gardenServer('<head></head><body>test</body>', ':memory:', hosting)
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  t.after(() => server.close())
  const base = 'http://127.0.0.1:' + server.address().port
  hosting.origin = base
  const admin = async (action, params = {}) => {
    const res = await fetch(base + '/api', {
      method: 'POST',
      headers: { origin: adminOrigin, 'content-type': 'application/json' },
      body: JSON.stringify({ action, ...params }),
    })
    const payload = await res.json()
    assert.equal(payload.code, 0, payload.message)
    return payload.data
  }
  const read = async () => {
    const r = await fetch(base + '/')
    return { body: await r.text(), tag: r.headers.get('etag') }
  }
  const original = await read()
  const current = await admin('directory')
  current.config.venues[0].title = '示例寺院'
  current.config.translations.push({ target: 'v0', lang: 'en', title: 'Temple demo' })
  const save = await admin('saveDraft', { stamp: current.stamp, config: current.config })
  assert.equal((await read()).tag, original.tag)
  await admin('publishVersion', { stamp: save.stamp, note: '样例发布' })
  const online = await read()
  assert.notEqual(online.tag, original.tag)
  assert.ok(online.body.includes('Temple demo') && online.body.includes('示例寺院'))
  assert.ok(!online.body.includes('platform_super:11'))
  const changed = await admin('directory')
  changed.config.maintenance = true
  changed.config.message = '正在维护样例'
  const next = await admin('saveDraft', { stamp: changed.stamp, config: changed.config })
  await admin('publishVersion', { stamp: next.stamp, note: '维护' })
  assert.ok((await read()).body.includes('正在维护样例'))
  assert.ok((await admin('opsHome')).maintenance)
})
