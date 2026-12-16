import assert from 'node:assert/strict'
import { createHash, randomUUID } from 'node:crypto'
import { once } from 'node:events'
import test from 'node:test'
import { WebSocket } from 'ws'
import { gardenServer, hostedSettings } from '../server.mjs'

test('HTTPS 目录部署保留站内路径，管理员初始化码和会话只属于园区', async (t) => {
  const origin = 'https://site.example:8443'
  const setupCode = randomUUID()
  const config = hostedSettings({
    GARDEN_PUBLIC_URL: origin + '/yunxiu/',
    GARDEN_SETUP_SHA256: createHash('sha256').update(setupCode).digest('hex'),
  })
  assert.throws(() => hostedSettings({ GARDEN_PUBLIC_URL: origin + '/missing-slash' }))
  const srv = gardenServer('test', ':memory:', config)
  srv.listen(0, '127.0.0.1')
  await once(srv, 'listening')
  t.after(() => srv.close())
  const host = '127.0.0.1:' + srv.address().port
  async function call(body, from = origin) {
    return fetch('http://' + host + '/api', {
      method: 'POST',
      headers: { 'content-type': 'application/json', Origin: from },
      body: JSON.stringify(body),
    })
  }
  assert.equal((await call({ action: 'open' }, 'https://other.example')).status, 403)
  const meta = await (await call({ action: 'open' })).json()
  assert.equal(meta.requiresSetupCode, true)
  assert.equal(meta.ready, false)
  const account = { action: 'setup', name: 'owner-fixture', pass: randomUUID() }
  assert.equal((await call(account)).status, 400)
  assert.equal((await call({ ...account, setupCode: 'invalid' })).status, 400)
  const response = await call({ ...account, setupCode })
  assert.equal(response.status, 200)
  const cookie = response.headers.get('set-cookie')
  assert.match(cookie, /Path=\/yunxiu\/;/)
  assert.match(cookie, /; Secure;/)
  assert.match(cookie, /HttpOnly/)
  assert.equal((await call({ ...account, name: 'another', setupCode })).status, 400)
  const ws = new WebSocket('ws://' + host + '/garden?site=0', { origin })
  const [data] = await once(ws, 'message')
  assert.equal(JSON.parse(String(data)).kind, 'welcome')
  ws.close()
})
