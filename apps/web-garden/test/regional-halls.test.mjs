import { test } from 'node:test'
import assert from 'node:assert/strict'
import { community } from '../community.mjs'
import { gardens, hallCount, halls, nearPoint, places, pathTo, selectLayout, walkable } from '../guide.js'
import { altarStudy, firstRegion, prayerRooms, regionalHalls } from '../temples.js'
import { figureFor } from '../figures.js'
import { consecratedModel } from '../sanctuary.js'

test('七地区共 22 个殿位，寺观只用于取材，旧院仍能选到对应形制', () => {
  const entries = regionalHalls.flat()
  assert.equal(firstRegion, 21)
  assert.equal(new Set(entries.map((a) => a.region)).size, 7)
  assert.equal(new Set(entries.map((a) => a.id)).size, 22)
  assert.equal(new Set(entries.map((a) => a.reference)).size, 12)
  assert.equal(entries.filter((a) => a.image).length, 12)
  assert.equal(new Set(gardens.map((g) => g.title)).size, gardens.length)
  for (const e of entries) {
    assert.ok(!gardens.some((g) => g.title === e.reference))
    assert.equal(gardens[e.site].style, e.region)
    assert.equal(figureFor(e.site, e.hall).place, e.title)
    assert.equal(figureFor(e.site, e.hall).name, e.name)
    assert.ok(!figureFor(e.site, e.hall).guide.includes(e.reference))
    assert.equal(altarStudy(gardens[e.site], e.hall, e.role).study, e.id)
    assert.equal(new URL(e.source).protocol, 'https:')
  }
  assert.equal(altarStudy(gardens[7], 0, figureFor(7, 0).index).study, 'silla')
  assert.equal(altarStudy(gardens[7], 5, figureFor(7, 5).index).study, 'amitabha')
})
test('原型独立成网格，侧后可转动，主尊和胁侍能分开导出', () => {
  let count = 0
  for (const entry of regionalHalls.flat()) {
    const mesh = consecratedModel(entry.study)
    const g = mesh.geometry
    const group = mesh.userData.members
    assert.equal(
      group.length,
      ['medicine', 'yakushi', 'mendut', 'threePure', 'threeTimes'].includes(entry.study) ? 3 : 1,
    )
    count += group.length
    const n = g.attributes.position.count
    assert.equal(
      group.reduce((a, p) => a + p.count, 0),
      n,
    )
    assert.ok(g.index.array.every((i) => i < n))
    for (const k of ['position', 'color', 'normal'])
      assert.ok(g.attributes[k].array.every(Number.isFinite), entry.study)
    const box = g.boundingBox
    assert.ok(box.min.y >= -0.001 && box.max.y <= 2.23 && box.max.x <= 1.33)
    assert.ok(box.max.z - box.min.z > 0.24)
    assert.ok(mesh.userData.face.y > 0 && mesh.userData.face.y < 1)
    mesh.geometry.dispose()
  }
  assert.equal(count, 32)
})
test('虚拟分房只在已布置的殿位生效，每殿能到达，语音角色和可配置数量一致', (t) => {
  const data = community(':memory:', Date.now, undefined, undefined, { platform: {} })
  t.after(() => {
    selectLayout(0)
    data.close()
  })
  for (const room of prayerRooms) {
    const site = room.site
    selectLayout(site)
    const call = (action, hall, extra = {}) =>
      data.handle({ action, site, hall, ...extra }, '', undefined, { user: { id: 1, scope: -1 } })
    assert.equal(halls.length, room.chapels.length)
    assert.equal(hallCount(site), room.chapels.length)
    assert.equal(call('voiceBoard').setup.length, halls.length)
    assert.deepEqual(
      call('personas').map((p) => p.name),
      room.chapels.map((a) => a.name),
    )
    assert.throws(() => call('voiceInfo', halls.length))
    for (const p of places.filter((p) => !p.hidden)) {
      const route = pathTo({ x: 0, z: -2 }, nearPoint(p))
      assert.deepEqual(route.at(-1), nearPoint(p))
      assert.ok(route.every((pt) => walkable(pt.x, pt.z)))
      if (p.id >= 6) continue
      const k = 1 - 1.63 / Math.hypot(p.x, p.z)
      assert.ok(walkable(p.x * k, p.z * k))
      call('setVoice', p.id, { enabled: true, name: '另一个人', voice: '47' })
      assert.equal(call('voiceInfo', p.id).name, room.chapels[p.id].name)
    }
  }
})
