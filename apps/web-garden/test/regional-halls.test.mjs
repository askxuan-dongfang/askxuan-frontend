import { test } from 'node:test'
import assert from 'node:assert/strict'
import { community } from '../community.mjs'
import {
  gardens,
  visitorSite,
  hallCount,
  halls,
  nearPoint,
  places,
  pathTo,
  selectLayout,
  walkable,
} from '../guide.js'
import { altarStudy, firstRegion, prayerRooms, regionalHalls, regionalTemples } from '../temples.js'
import { offeringPages } from '../offerings.js'
import { figureFor } from '../figures.js'
import { consecratedModel } from '../sanctuary.js'

test('七地区共 22 个殿位，寺观只用于取材，旧院仍能选到对应形制', () => {
  const entries = regionalHalls.flat()
  assert.equal(firstRegion, 21)
  assert.equal(new Set(entries.map((a) => a.region)).size, 7)
  assert.equal(new Set(entries.map((a) => a.id)).size, 22)
  assert.equal(new Set(entries.map((a) => a.reference)).size, 12)
  assert.ok(entries.every((e) => e.image))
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
test('离线回退原型独立成网格，侧后可转动，主尊和胁侍能分开导出', () => {
  let count = 0
  for (const entry of regionalHalls.flat()) {
    const mesh = consecratedModel(entry.study)
    const g = mesh.geometry
    const group = mesh.userData.members
    assert.equal(
      group.length,
      ['medicine', 'yakushi', 'watugong', 'threePure', 'threeTimes'].includes(entry.study) ? 3 : 1,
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

test('访客的旧链接和上次访问位置按地区进入新房间，保留原编号和历史记录', () => {
  const defaults = [21, 23, 24, 25, 26, 27, 28]
  for (let id = 0; id < firstRegion; id++) {
    const target = visitorSite(id)
    assert.equal(target, defaults[Math.floor(id / 3)])
    assert.equal(gardens[id].style, gardens[target].style)
    assert.equal(gardens[id].chapels, undefined)
  }
  for (const { site } of prayerRooms) assert.equal(visitorSite(site), site)
  for (const id of [-1, NaN, 30]) assert.equal(visitorSite(id), firstRegion)
})

test('选殿只列七地区的十二处取材寺观，跨房的龙山寺合为一组，每个殿位只出现一次', () => {
  assert.equal(regionalTemples.length, 7)
  assert.equal(regionalTemples.flat().length, 12)
  for (const [style, temples] of regionalTemples.entries()) {
    const entries = temples.flatMap((temple) => temple.halls)
    assert.deepEqual(entries.map((e) => e.study).sort(), regionalHalls[style].map((e) => e.study).sort())
    for (const { title, city, halls } of temples) {
      assert.ok(halls.length)
      for (const e of halls) {
        assert.equal(gardens[e.site].chapels[e.hall].name, e.name)
        assert.equal(e.reference, title)
        assert.equal(e.city, city)
      }
    }
  }
  const taipei = regionalTemples[0].find((temple) => temple.title === '艋舺龙山寺')
  assert.deepEqual(
    taipei.halls.map((e) => [e.site, e.hall]),
    [
      [21, 5],
      [22, 3],
      [22, 4],
    ],
  )
})

test('旧院订单可查可退款，只有现有殿位可以返回陈列', async () => {
  const orders = [0, 21].map((site) => ({
    site,
    hall: 0,
    title: '长明灯',
    category: 'lamp',
    status: 'paid',
    amountCents: 499,
    orderNo: 'lamp-' + site,
    created: 1,
    expires: Date.now() / 1000 + 3600,
    details: {},
  }))
  const action = (key) => '[' + key + ']'
  let visited
  const show = offeringPages({
    gateway: { list: async () => ({ channel: 'mock', currency: 'CNY', orders, products: [] }) },
    view: (_, html) => html,
    state: () => ({ site: 21 }),
    b: action,
    primary: action,
    safe: String,
    setGardenBenefits() {},
    visitOffering: (item) => {
      visited = item.site
    },
  })
  const history = await show('giftHistory')
  assert.match(history, /giftReturn:lamp-0/)
  assert.doesNotMatch(history, /giftScene:lamp-0/)
  assert.match(history, /giftScene:lamp-21/)
  await assert.rejects(show('giftScene', 'lamp-0'), /原院落已关闭/)
  assert.equal(visited, undefined)
  await show('giftScene', 'lamp-21')
  assert.equal(visited, 21)
})
