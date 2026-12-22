import { test } from 'node:test'
import assert from 'node:assert/strict'
import { once } from 'node:events'
import { readFileSync } from 'node:fs'
import { gardenServer } from '../server.mjs'
import { linesFor, lineMs } from '../chant.js'

test('浏览者可按句听到两组固定音色，文件与节拍相符', async (t) => {
  const server = gardenServer('test')
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  t.after(() => server.close())
  const base = 'http://127.0.0.1:' + server.address().port
  for (const [site, stem] of [
    [21, 'heart'],
    [22, 'prayer'],
  ]) {
    for (const [index] of linesFor(site).entries()) {
      const file = 'recitation/' + stem + '-' + index + '.mp3'
      const bytes = readFileSync(file)
      const response = await fetch(base + '/' + file)
      assert.equal(response.status, 200)
      assert.equal(response.headers.get('content-type'), 'audio/mpeg')
      assert.equal(response.headers.has('set-cookie'), false)
      assert.deepEqual(Buffer.from(await response.arrayBuffer()), bytes)
      assert.equal(bytes.readUInt16BE(0) & 0xffe0, 0xffe0)
      assert.ok(bytes.length / 8000 < lineMs / 1000)
    }
  }
  assert.equal((await fetch(base + '/recitation/prayer-6.mp3')).status, 404)
})
test('仅对网页压缩，入口分开生成，普通请求、禁用压缩和重建后内容都正确', async (t) => {
  let data = '<head>' + '十方'.repeat(250) + '</head>'
  const host = {
    origin: 'https://example.test',
    path: '/yunxiu/',
    platform: { adminOrigin: 'https://example.test' },
  }
  const server = gardenServer(() => Buffer.from(data), ':memory:', host)
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  t.after(() => server.close())
  const port = server.address().port
  host.origin = host.platform.adminOrigin = 'http://127.0.0.1:' + port
  const read = (route, accept) => fetch(host.origin + route, { headers: { 'Accept-Encoding': accept } })
  const compressed = await read('/', 'br, gzip')
  const plain = await read('/reading', 'gzip;q=0, identity')
  assert.equal(plain.headers.get('content-encoding'), null)
  assert.equal(compressed.headers.get('content-encoding'), 'gzip')
  assert.equal(compressed.headers.get('vary'), 'Accept-Encoding')
  assert.equal(compressed.headers.get('cache-control'), 'private, no-cache')
  const tag = compressed.headers.get('etag')
  assert.ok(tag)
  const revalidate = path => fetch(host.origin + path, { headers: { 'If-None-Match': tag } })
  const unchanged = await revalidate('/')
  assert.equal(unchanged.status, 304)
  assert.equal(await unchanged.text(), '')
  assert.equal(unchanged.headers.get('etag'), tag)
  const studio = await revalidate('/studio')
  assert.equal(studio.status, 200)
  assert.equal(studio.headers.get('cache-control'), 'no-store')
  await studio.text()
  assert.ok(Number(compressed.headers.get('content-length')) < Number(plain.headers.get('content-length')))
  const user = await plain.text()
  assert.equal(await compressed.text(), user)
  assert.match(user, /yunxiu/)
  const admin = await (await read('/studio', 'gzip')).text()
  assert.match(admin, /admin\/marketing\/garden/)
  assert.doesNotMatch(user, /admin/)
  data = '<head>更新</head>'
  const changed = await revalidate('/')
  assert.equal(changed.status, 200)
  assert.notEqual(changed.headers.get('etag'), tag)
  assert.match(await changed.text(), /更新/)
})
