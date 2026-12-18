import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { historyVolumes } from '../history-volumes.js'
import { legacyFigures, altarStudy, regionalHalls, extraFigures } from '../temples.js'
import { gardens, hallCount } from '../guide.js'
import { figureFor } from '../figures.js'
import { surfaceFor } from '../altar-model.js'
import { decodeSurface } from '../bronze.js'
import { hallBar } from '../rites.js'
import { traveller } from '../traveller.js'
import extra from '../design/courtyard-statues.json' with { type: 'json' }
import current from '../design/altars.json' with { type: 'json' }

test('所有 148 个现有殿位只从礼佛模型中取像，历史图册无殿位、语音或付费标识', () => {
  const historic = historyVolumes.flat()
  assert.equal(historic.length, 32)
  const archiveIds = new Set(historic.map((o) => o.id))
  assert.equal(archiveIds.size, 32)
  assert.ok(historic.every((e) => e.site === undefined && e.hall === undefined && e.role === undefined))
  for (const key of ['bodhi', 'mendut']) assert.ok(historic.some((e) => e.key === key))
  const keys = regionalHalls.flat().map((o) => o.study)
  assert.equal(keys.length, 22)
  assert.deepEqual(Object.keys(current).sort(), keys.sort())
  assert.deepEqual(Object.keys(extra).sort(), [...extraFigures].sort())
  assert.equal(extraFigures.length, 10)
  assert.equal(legacyFigures.length, 17)
  const used = new Set()
  let spots = 0
  for (const [site, room] of gardens.entries())
    for (let hall = 0; hall < hallCount(site); hall++) {
      const role = figureFor(site, hall).index
      const key = altarStudy(room, hall, role)?.study ?? legacyFigures[role]
      const { id } = surfaceFor(key)
      assert.ok(!archiveIds.has(id), [site, hall, key, id].join(' '))
      used.add(id)
      spots++
    }
  assert.equal(spots, 148)
  assert.equal(used.size, 32)
  assert.equal(figureFor(27, 0).place, '说法殿')
  assert.equal(figureFor(28, 0).place, '法堂')
})
test('十类补充角色和两件旧像可独立解码，压缩档与源清单对应', async () => {
  for (const [key, meta] of Object.entries(extra)) {
    for (const level of ['hall', 'detail']) {
      const file = readFileSync('bronzes/' + meta.id + '-' + level + '.bin')
      assert.equal(createHash('sha256').update(file).digest('hex'), meta[level].sha256)
      const geometry = await decodeSurface(surfaceFor(key), Uint8Array.from(file).buffer)
      assert.equal(geometry.index.count, meta[level].triangles * 3)
      assert.ok(geometry.attributes.position.array.every(Number.isFinite))
      assert.ok(geometry.index.array.every((i) => i < geometry.attributes.position.count))
      geometry.dispose()
    }
  }
  for (const item of historyVolumes.flat().filter((o) => o.sculpted)) {
    const file = readFileSync('bronzes/' + item.id + '-detail.bin')
    const surface = await decodeSurface(item, Uint8Array.from(file).buffer)
    assert.ok(surface.index.count > 10000)
    surface.dispose()
  }
})
test('普通灯和个人长明灯分开计数，礼拜、步行和合掌平稳收势', () => {
  const content = hallBar({
    place: { id: 1, title: '药师殿' },
    figure: { focus: '护念' },
    lights: 2,
    longLights: 3,
    paid: true,
  })
  assert.match(content, /祈福灯 2 · 长明灯 3/)
  const person = traveller(gardens[21])
  for (const pose of ['walk', 'idle', 'greet', 'bow', 'incense', 'sit', 'idle']) {
    for (let i = 0; i < 120; i++) {
      person.update(pose, i / 60, 1 / 60, pose === 'walk' ? 0.05 : 0)
      if (i % 30 === 0) {
        person.root.updateMatrixWorld(true)
        person.root.traverse((el) => assert.ok(el.matrixWorld.elements.every(Number.isFinite)))
      }
    }
  }
  person.dispose()
})
