import assert from 'node:assert/strict'
import { test } from 'node:test'
import { once } from 'node:events'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { regionalHalls } from '../temples.js'
import { loadAltar, surfaceFor } from '../altar-model.js'
import { decodeSurface, museum } from '../bronze.js'
import { gardenServer } from '../server.mjs'
import packed from '../design/altars.json' with { type: 'json' }

test('22 个殿位都实际交付两档 Blender 网格，保留材质和开脸焦点', async (t) => {
  const server = gardenServer('preview')
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  t.after(() => server.close())
  globalThis.window = {}
  globalThis.location = { href: 'http://127.0.0.1:' + server.address().port + '/' }
  t.after(() => {
    delete globalThis.window
    delete globalThis.location
  })
  const halls = regionalHalls.flat()
  assert.deepEqual(Object.keys(packed).sort(), halls.map((e) => e.study).sort())
  const ids = new Set(museum.map((o) => o.id))
  for (const { study } of halls) {
    const asset = surfaceFor(study)
    assert.ok(!ids.has(asset.id))
    ids.add(asset.id)
    for (const level of ['hall', 'detail']) {
      const file = readFileSync('bronzes/' + asset.id + '-' + level + '.bin')
      const meta = packed[study][level]
      assert.equal(createHash('sha256').update(file).digest('hex'), meta.sha256)
      assert.equal(meta.bytes, file.length)
      assert.ok(meta.bytes < (level === 'hall' ? 250000 : 1300000))
      const mesh = await loadAltar(study, level, new AbortController().signal)
      assert.equal(mesh.userData.edition, 'blender', study)
      const g = mesh.geometry
      assert.equal(g.index.count, meta.triangles * 3)
      assert.ok(g.index.array.every((i) => i < g.attributes.position.count))
      for (const field of ['normal', 'surface', 'finish', 'position'])
        assert.equal(g.attributes[field].count, g.attributes.position.count)
      assert.ok(g.attributes.position.array.every(Number.isFinite))
      const b = g.boundingBox
      assert.ok(b.min.y >= 0 && b.max.y <= 1.001 && b.max.y > 0.94, study)
      const { x, y } = mesh.userData.face
      assert.ok(x >= b.min.x && x <= b.max.x && y < b.max.y && y > b.min.y, study)
      if (level === 'hall') assert.ok((b.max.x - b.min.x) * mesh.scale.x < 2.65 && b.max.y * mesh.scale.y < 2.06)
      g.dispose()
    }
  }
  const file = readFileSync('bronzes/' + packed.teacher.id + '-hall.bin')
  await assert.rejects(
    decodeSurface(surfaceFor('wen'), file.buffer.slice(file.byteOffset, file.byteOffset + file.byteLength)),
  )
  const controller = new AbortController()
  controller.abort()
  assert.equal(await loadAltar('teacher', 'detail', controller.signal), null)
})
