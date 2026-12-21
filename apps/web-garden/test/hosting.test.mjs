import assert from 'node:assert/strict'
import { once } from 'node:events'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { WebSocket } from 'ws'
import { gardenServer, hostedSettings } from '../server.mjs'

test('问玄首页链接从内嵌园区返回顶层页面，独立演示默认隐藏', () => {
  const markup = readFileSync('index.html', 'utf8')
  const link = markup.match(/<a\b[^>]*id="backHome"[^>]*>/)?.[0]
  assert.ok(link)
  assert.match(link, /href="\/c\/"/)
  assert.match(link, /target="_top"/)
  assert.match(link, /\bhidden\b/)
})

test('托管必须指定问玄网关和管理端，拒绝独立初始化及未登录同游', async (t) => {
  const origin = 'https://site.example:8443'
  assert.throws(() => hostedSettings({ GARDEN_PUBLIC_URL: origin + '/yunxiu/' }))
  const config = hostedSettings({
    GARDEN_PUBLIC_URL: origin + '/yunxiu/',
    GARDEN_ADMIN_ORIGIN: 'https://console.example',
    GARDEN_PLATFORM_API: 'http://127.0.0.1:19081',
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
  for (const action of ['open', 'setup', 'manage']) {
    const response = await call({ action })
    assert.equal(response.status, 401)
    assert.equal(response.headers.has('set-cookie'), false)
  }
  const ws = new WebSocket('ws://' + host + '/garden?site=0', { origin })
  const [err] = await once(ws, 'error')
  assert.match(err.message, /401/)
})
