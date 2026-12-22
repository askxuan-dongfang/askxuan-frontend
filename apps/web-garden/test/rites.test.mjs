import { test } from 'node:test'
import assert from 'node:assert/strict'
import { once } from 'node:events'
import { WebSocket } from 'ws'
import { gardenServer } from '../server.mjs'
import { hallCount, layouts, gardens, nearPoint, pathTo, selectLayout, walkable } from '../guide.js'
import { hallBar, offeringForm, wishMenu } from '../rites.js'

const products = [
  ['fruit', 'offering', 199, '鲜果'],
  ['flowers', 'offering', 199, '鲜花'],
  ['tea', 'offering', 99, '清茶'],
  ['lamp_month', 'lamp', 499, '长明灯 · 30 天'],
  ['lamp_year', 'lamp', 2999, '长明灯 · 1 年'],
  ['golden', 'lantern', 299, '金灯笼'],
  ['incense', 'incense', 99, '高香'],
  ['bell', 'bell', 99, '祈福钟'],
].map(([sku, category, amountCents, title]) => ({ sku, category, amountCents, title }))
test('祈愿按免费和供奉两组各五项，金额来自当前目录，三个选殿入口数随院落变化', () => {
  for (const [site, places] of layouts.entries()) {
    const halls = places.slice(0, hallCount(site))
    const page = wishMenu(halls, products)
    const items = [...page.matchAll(/class="rite-cell"[^>]*>([^<]+)/g)].map((m) => m[1])
    assert.deepEqual(items, [
      '点灯',
      '挂许愿灯',
      '上香',
      '敲钟',
      '追思堂',
      '长明灯',
      '供奉供品',
      '金灯笼',
      '上高香',
      '祈福钟',
    ])
    assert.match(page, /供奉 · 模拟体验，不扣款/)
    assert.doesNotMatch(wishMenu(halls, products, 0, 'stripe'), /模拟体验|测试付款/)
    assert.match(wishMenu(halls, products, 0, 'stripe_test'), /测试付款/)
    assert.match(page, /供奉供品<small>¥0.99/)
    assert.equal((page.match(/class="rite-chip"/g) || []).length, halls.length * 3)
    assert.ok(!/有求必应|心愿墙|写一张|摇签|共建|雨廊|莲池|今日一愿/.test(page))
    for (const p of halls) {
      const buttons = hallBar({ place: p, figure: { focus: '愿心' }, paid: true, lights: 8 })
      assert.ok(buttons.includes('giftPick:lamp.' + p.id))
      assert.ok(buttons.includes('lightHall:' + p.id))
      assert.match(buttons, /已点 8 盏灯/)
    }
    assert.doesNotMatch(wishMenu(halls, null), /data-act="giftPick:/)
  }
  const changed = products.map((p) => (p.sku === 'lamp_month' ? { ...p, amountCents: 169 } : p))
  assert.match(wishMenu(layouts[21].slice(0, 6), changed), /长明灯<small>¥1.69/)
})
test('供奉表单按所选殿堂陈列，年灯与月灯同页且包含模拟、匿名和金额提示', () => {
  const { body } = offeringForm({
    category: 'lamp',
    choices: products.filter((p) => p.category === 'lamp'),
    hall: 3,
    halls: layouts[21].slice(0, 6),
    safe: String,
    initial: 'lamp_year',
    alias: '访客',
  })
  assert.match(body, /法轮殿/)
  assert.match(body, /lamp_year" checked/)
  assert.match(body, /data-total>¥29.99/)
  assert.match(body, /模拟付款/)
  assert.match(body, /name="anonymous" checked/)
  assert.match(body, /仅本人可见/)
  assert.equal((body.match(/type="radio"/g) || []).length, 2)
})
test('所有虚拟房间都有可到达的独立香炉，旧地点编号保持不变', () => {
  for (const [site, places] of layouts.entries()) {
    selectLayout(site)
    assert.equal(places[6].kind, 'bell')
    assert.equal(places[14].kind, 'lamp')
    assert.equal(places[15].kind, 'censer')
    const goal = nearPoint(places[15])
    assert.ok(walkable(goal.x, goal.z))
    assert.deepEqual(pathTo({ x: 0, z: -2 }, goal).at(-1), goal, gardens[site].title)
    assert.match(hallBar({ place: places[15], paid: true, incense: 5 }), /本房已上 5 炷香/)
  }
  selectLayout(0)
})
test('免费灯按殿同步，越界殿位不生效，房间香数仅供同房访客查看', { timeout: 14000 }, async (t) => {
  const server = gardenServer('test')
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  const clients = []
  t.after(() => {
    for (const socket of clients) socket.terminate()
    server.close()
  })
  const receive = (ws, kind) =>
    new Promise((resolve) => {
      function onMessage(bytes) {
        const v = JSON.parse(bytes)
        if (v.kind === kind) {
          ws.off('message', onMessage)
          resolve(v)
        }
      }
      ws.on('message', onMessage)
    })
  async function join(site) {
    const ws = new WebSocket('ws://127.0.0.1:' + server.address().port + '/garden?site=' + site)
    clients.push(ws)
    return [ws, await receive(ws, 'welcome')]
  }
  const [first] = await join(23)
  const [peer] = await join(23)
  let next = receive(peer, 'world')
  first.send(JSON.stringify({ kind: 'lamp', hall: 1 }))
  const state = (await next).world
  assert.equal(state.hallLamps[0].hall, 1)
  assert.ok(state.hallLamps[0].expires - Date.now() > 86350000)
  assert.equal(state.lights, 1)
  next = receive(peer, 'incense')
  first.send(JSON.stringify({ kind: 'lamp', hall: 2 }))
  first.send(JSON.stringify({ kind: 'incense' }))
  assert.equal((await next).incense, 1)
  const [, same] = await join(23)
  assert.equal(same.world.lights, 1)
  assert.equal(same.incense, 1)
  const [, other] = await join(25)
  assert.equal(other.incense, 0)
  assert.equal(other.world.lights, 0)
  next = receive(peer, 'world')
  first.send(JSON.stringify({ kind: 'lamp' }))
  const shared = (await next).world
  assert.equal(shared.lights, 2)
  assert.equal(shared.lamps.length, 1)
})

test('随喜供养直接选择三档，保留模拟警示并按服务目录标价', () => {
  const choices = [300, 1000, 3000].map((amountCents) => ({ sku: 'support_' + amountCents / 100, amountCents }))
  const { title, body } = offeringForm({ category: 'support', choices, safe: String })
  assert.equal(title, '随喜供养')
  assert.deepEqual(
    Array.from(body.matchAll(/data-act="giftSubmit:([^"]+)"/g), (m) => m[1]),
    choices.map((p) => p.sku),
  )
  assert.deepEqual(
    Array.from(body.matchAll(/<small>(.*?)<\/small>/g), (m) => m[1]),
    ['¥3.00', '¥10.00', '¥30.00'],
  )
  assert.match(body, /模拟记录，不会扣款/)
  assert.doesNotMatch(body, /署名|回向文|type="radio"/)
})
