import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { once } from 'node:events'
import { gardenServer } from '../server.mjs'
import { museum, originalAt, decodeSurface, metalFor } from '../bronze.js'

test('七尊数字造像保留出处，庆州三个虚拟寺院均可进入鉴赏', () => {
  const used = new Set()
  for (let site = 0; site < 21; site++)
    for (let hall = 0; hall < 6; hall++) {
      const piece = originalAt(site, hall)
      if (!piece) continue
      assert.ok(site >= 6 && site <= 8)
      assert.ok(piece.url.includes('relicId=' + piece.id + '&'))
      assert.ok(piece.kr && piece.mm > 0)
      used.add(piece.id)
    }
  assert.equal(used.size, 7)
  assert.equal(museum.length, 7)
})
test('网页两级网格均使用米，最高点和最低点误差小于 0.001 毫米', async () => {
  for (const m of museum)
    for (const lod of ['hall', 'detail']) {
      const data = Uint8Array.from(readFileSync('bronzes/' + m.id + '-' + lod + '.bin'))
      const geometry = await decodeSurface(m, data.buffer)
      const box = geometry.boundingBox
      assert.ok(Math.abs(box.min.y) * 1000 < 0.001)
      assert.ok(Math.abs(box.max.y * 1000 - m.mm) < 0.001)
      assert.ok(geometry.attributes.normal.array.every(Number.isFinite))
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
