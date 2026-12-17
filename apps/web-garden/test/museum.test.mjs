import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { once } from 'node:events'
import { gardenServer } from '../server.mjs'
import { museum, regionalCatalog, countries, originalAt, decodeSurface, metalFor, unitHeight } from '../bronze.js'

test('七地区 30 件作品均有来源，21 座寺院都有匹配所在地区的造像', () => {
  assert.equal(countries.length, 7)
  assert.deepEqual(
    regionalCatalog.map((c) => c.length),
    [8, 4, 7, 3, 2, 2, 4],
  )
  assert.equal(new Set(museum.map((m) => m.id)).size, 30)
  for (let site = 0; site < 21; site++) {
    const entries = Array.from({ length: 6 }, (_, i) => originalAt(site, i)).filter(Boolean)
    assert.ok(entries.length > 0)
    for (const m of entries) assert.equal(m.region, Math.floor(site / 3))
  }
  for (const m of museum) {
    assert.ok(m.url.startsWith('https://'))
    if (m.region === 2) {
      assert.ok(m.url.includes('relicId=' + m.id + '&'))
      assert.ok(m.kr)
    } else {
      assert.ok(m.creator && m.modelURL && m.focus > 0 && m.focus < 1)
      assert.ok(['CC0-1.0', 'CC-BY-4.0', 'study'].includes(m.license))
      if (m.license !== 'study') assert.ok(m.sha256.length === 64)
    }
  }
  assert.equal(museum.filter((m) => !m.mm).length, 6)
  assert.equal(museum.filter((m) => m.license === 'study').length, 2)
  assert.equal(museum.filter((m) => m.mm && (m.approx || m.license === 'study')).length, 4)

  assert.equal(museum.filter((m) => m.mm && !m.approx && m.license !== 'study').length, 20)
})
test('两级网格保留同一比例，标高误差小于 0.001 毫米，宽幅作品没有绕回', async () => {
  for (const m of museum)
    for (const lod of ['hall', 'detail']) {
      const data = Uint8Array.from(readFileSync('bronzes/' + m.id + '-' + lod + '.bin'))
      const geometry = await decodeSurface(m, data.buffer)
      const box = geometry.boundingBox
      const fileVersion = new DataView(data.buffer)
      if (!m.mm) assert.equal(fileVersion.getUint32(8, true), 0)
      if (m.depthRatio) assert.ok(Math.abs((box.max.z - box.min.z) / unitHeight(m) - m.depthRatio) < 0.00012)
      assert.ok(Math.abs(box.min.y) * 1000 < 0.001)
      assert.ok(Math.abs(box.max.y * 1000 - unitHeight(m) * 1000) < 0.001)
      assert.ok(geometry.attributes.normal.array.every(Number.isFinite))
      if (m.ratio) assert.ok(Math.abs((box.max.x - box.min.x) / unitHeight(m) - m.ratio) < 0.00012)
      assert.ok(geometry.index.array.every((i) => i < geometry.attributes.position.count))
      assert.equal(
        geometry.attributes.finish.array.some((x) => x > 0),
        'PIGMENT' in metalFor(m).defines,
      )
      if (lod === 'hall') assert.ok(data.length < 190000)
      geometry.dispose()
    }
})
test('模型服务按文件返回网格，错配的作品编号不能被加载', async (t) => {
  const server = gardenServer('test')
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  t.after(() => server.close())
  const origin = 'http://127.0.0.1:' + server.address().port
  const missing = await fetch(origin + '/bronzes/999999-hall.bin')
  assert.equal(missing.status, 404)
  const file = await fetch(origin + '/bronzes/4358-detail.bin')
  assert.equal(file.headers.get('content-type'), 'application/octet-stream')
  const bytes = await file.arrayBuffer()
  assert.equal(Buffer.compare(Buffer.from(bytes), readFileSync('bronzes/4358-detail.bin')), 0)
  await assert.rejects(decodeSurface(museum[0], bytes))
})
