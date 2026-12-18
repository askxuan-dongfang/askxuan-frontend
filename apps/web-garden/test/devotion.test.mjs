import { test } from 'node:test'
import assert from 'node:assert/strict'
import { randomUUID } from 'node:crypto'
import { createServer } from 'node:http'
import { once } from 'node:events'
import { WebSocket } from 'ws'
import { community } from '../community.mjs'
import { gardenServer, hostedSettings } from '../server.mjs'
import { milestones, occasion, paidLook, progress } from '../devotion.js'
import { day } from '../lanterns.js'

const start = Date.UTC(2026, 0, 2, 6)
function memory(t, member = () => null) {
  let now = start
  const events = []
  const store = community(
    ':memory:',
    () => now,
    undefined,
    (site, event) => events.push([site, event]),
    { platform: {} },
    member,
  )
  t.after(() => store.close())
  const as =
    (id, scope = null) =>
    (action, body = {}, extra = {}) =>
      store.handle({ site: 21, action, ...body }, '', undefined, { user: { id, scope, name: '甲' }, ...extra })
  return { as, events, advance: (n) => (now += n * day) }
}
test('彩灯只对本分房开放，祝福去重，还愿延长，撤回和举报能收回', (t) => {
  const seats = { a: 1, b: 1, c: 2 }
  const { as, advance } = memory(t, (user, site, proof) =>
    proof === user && site === 21 && seats[user] ? { branch: seats[user] } : null,
  )
  const a = as('a'),
    b = as('b'),
    c = as('c'),
    admin = as('s', -1)
  const wish = { visibility: 'room', kind: '心愿', body: '顺意', color: 4, seat: 'a' }
  assert.throws(() => a('post', { ...wish, seat: 'c' }))
  assert.throws(() => a('post', { ...wish, color: 6 }))
  assert.throws(() => a('post', { ...wish, kind: '追思' }))
  const { id } = a('post', wish)
  assert.equal(b('lights', { seat: 'b' })[0].color, 4)
  assert.equal(c('lights', { seat: 'c' }).length, 0)
  assert.equal(b('lights', { site: 23, seat: 'b' }).length, 0)
  assert.equal(a('public').length, 0)
  assert.throws(() => c('shared', { id }))
  assert.throws(() => c('blessLight', { id, seat: 'c' }))
  b('blessLight', { id, seat: 'b' })
  b('blessLight', { id, seat: 'b' })
  assert.equal(a('lights')[0].blessings, 1)
  advance(3)
  a('resolve', { id, gratitude: '谢谢' })
  const row = b('lights', { seat: 'b' })[0]
  assert.equal(row.gratitude, '谢谢')
  assert.equal(row.expires, start + 33 * day)
  b('report', { seat: 'b', id })
  assert.throws(() => admin('publish', { id }))
  admin('hide', { id })
  assert.equal(b('lights', { seat: 'b' }).length, 0)
  assert.equal(a('mine')[0].status, 'hidden')
  const fresh = a('post', wish)
  a('withdraw', fresh)
  assert.equal(b('lights', { seat: 'b' }).length, 0)
  a('remove', fresh)
  const keep = a('post', wish)
  advance(14)
  assert.equal(
    a('lights').some((w) => w.id === keep.id),
    false,
  )
})
test('服务端计日、跨时区、离线补传去重，组内真实修行触发多人共修', (t) => {
  const { as, advance } = memory(t)
  const a = as('first'),
    b = as('second'),
    c = as('third')
  const { code } = a('createCircle', { title: '晨课', minute: '07:00' })
  for (const member of [b, c]) member('join', { code })
  assert.throws(() => a('checkin', { id: code }))
  assert.throws(() => a('wearReward', { days: 7 }))
  const batch = { requestId: randomUUID(), counts: { wood: 3 } }
  a('practice', batch)
  a('practice', batch)
  assert.equal(a('progress').totals.wood, 3)
  assert.equal(b('circles')[0].days, 0)
  b('practice', { ...batch, site: 23 })
  assert.equal(a('circles')[0].days, 0)
  b('practice', { ...batch, requestId: randomUUID() })
  assert.equal(c('circles')[0].days, 1)
  assert.equal(a('progress', { site: 23 }).zone, 'Asia/Shanghai')
  for (const bad of [{ wood: -1 }, { wood: 121 }, { sit: 1.5 }, { purchase: 11 }, {}])
    assert.throws(() => a('practice', { requestId: randomUUID(), counts: bad }))
  for (let i = 2; i <= 7; i++) {
    advance(1)
    a('practice', { requestId: randomUUID(), counts: { recite: 1 } })
  }
  assert.equal(a('wearReward', { days: 7 }).equipped.beads, 7)
  advance(2)
  const book = a('progress')
  assert.equal(book.streak, 0)
  assert.equal(book.longest, 7)
  assert.equal(book.equipped.beads, 7)
  assert.equal(book.recent.length, 35)
  assert.equal(a('wearReward', { days: 7 }).equipped.beads, undefined)
  assert.equal(b('progress').longest, 1)
})
test('五档纪念品按最长连续天数解锁，未达到门槛不能佩戴', () => {
  const rows = []
  for (const milestone of milestones) {
    const gear = { [milestone.part]: milestone.value }
    while (rows.length < milestone.days) {
      const dayISO = new Date(start + day * rows.length).toISOString().slice(0, 10)
      assert.deepEqual(progress(rows, dayISO, gear).equipped, {})
      rows.push({ day: dayISO, kind: 'bow', n: 1 })
    }
    assert.deepEqual(progress(rows, rows.at(-1).day, gear).equipped, gear)
  }
})
test('服务器经平台核对订单后只发送刷新通知，未收款不广播，不泄露署名', async (t) => {
  const { as, events } = memory(t)
  const announce = (status) =>
    as('me')(
      'refreshOffering',
      { orderNo: 'order1', site: 21 },
      {
        garden: async () => [{ site: 27, orderNo: 'order1', status, details: { by: '私人' } }],
      },
    )
  await assert.rejects(announce('pending'))
  await announce('paid')
  await announce('refunded')
  assert.deepEqual(events, [
    [27, { kind: 'refreshOffering' }],
    [27, { kind: 'refreshOffering' }],
  ])
  const active = [
    { sku: 'rudraksha', status: 'paid', equipped: true },
    { sku: 'bronze', status: 'refunded', equipped: true },
  ]
  assert.deepEqual(paidLook(active), { beads: 6 })
})
test('提前三天提醒、跨年、闰日、时区边界', () => {
  assert.deepEqual(occasion('2024-01-01', 'Asia/Shanghai', Date.UTC(2026, 11, 28, 16)), {
    date: '2027-01-01',
    remaining: 3,
  })
  assert.equal(occasion('2024-02-29', 'Asia/Tokyo', Date.UTC(2027, 1, 26, 6)).date, '2028-02-29')
  assert.equal(occasion('2025-12-18', 'Asia/Shanghai', Date.UTC(2026, 11, 18, 0)).remaining, 0)
  assert.equal(occasion(null, 'Asia/Tokyo', start), null)
})
test('来访者可同游合掌，不可点灯占座，已登录的分房口令随离开失效', async (t) => {
  const origin = 'https://visit.example.test'
  const auth = createServer((req, res) =>
    res.end(JSON.stringify({ code: 0, data: { userId: 1, roles: ['customer'], clientId: 'customer' } })),
  )
  auth.listen(0, '127.0.0.1')
  await once(auth, 'listening')
  const srv = gardenServer(
    'test',
    ':memory:',
    hostedSettings({
      GARDEN_PUBLIC_URL: origin + '/yunxiu/',
      GARDEN_ADMIN_ORIGIN: 'https://admin.example.test',
      GARDEN_PLATFORM_API: 'http://127.0.0.1:' + auth.address().port,
    }),
  )
  srv.listen(0, '127.0.0.1')
  await once(srv, 'listening')
  const base = 'http://127.0.0.1:' + srv.address().port
  const sockets = []
  t.after(() => {
    for (const ws of sockets) ws.terminate()
    srv.close()
    auth.close()
  })
  const post = async (signed, action, body = {}) => {
    const r = await fetch(base + '/api', {
      method: 'POST',
      headers: {
        origin,
        'content-type': 'application/json',
        ...(signed ? { authorization: 'Bearer provider-fixture' } : {}),
      },
      body: JSON.stringify({ action, site: 21, ...body }),
    })
    return r.json()
  }
  const event = (ws, kind, ok = () => true) =>
    new Promise((resolve) => {
      function on(buf) {
        const d = JSON.parse(buf)
        if (d.kind === kind && ok(d)) {
          ws.off('message', on)
          resolve(d)
        }
      }
      ws.on('message', on)
    })
  const join = async (signed) => {
    const { data } = await post(signed, signed ? 'room' : 'tour')
    const ws = new WebSocket(base.replace('http:', 'ws:') + '/garden?site=21', ['yunxiu', data.pass], { origin })
    sockets.push(ws)
    return [ws, await event(ws, 'welcome')]
  }
  const [guest, w] = await join(false)
  assert.equal(w.seatKey, undefined)
  assert.notEqual((await post(false, 'practice')).code, 0)
  assert.notEqual((await post(false, 'room')).code, 0)
  guest.send(JSON.stringify({ kind: 'lamp', hall: 1 }))
  guest.send(JSON.stringify({ kind: 'move', seat: 0, pose: 'sit', x: 0, z: -2, yaw: 0 }))
  const greeted = event(guest, 'room', (d) => d.people.some((p) => p.pose === 'greet'))
  guest.send(JSON.stringify({ kind: 'move', pose: 'greet', x: 0, z: -2, yaw: 0 }))
  await greeted
  const [member, second] = await join(true)
  assert.ok(second.seatKey)
  assert.equal(second.world.lights, 0)
  const fields = { kind: '心愿', visibility: 'room', seat: second.seatKey, body: '平安' }
  assert.equal((await post(true, 'post', fields)).code, 0)
  const left = event(guest, 'room', (d) => d.people.length === 1)
  member.close()
  await left
  assert.notEqual((await post(true, 'post', fields)).code, 0)
})

test('整点、半小时时区、错时加入和节日二十时共诵，仅读取固定句', async () => {
  const { liturgy, liturgyAudio } = await import('../chant.js')
  const a = Date.UTC(2026, 3, 15, 4, 30, 16, 890)
  const opening = liturgy(27, 'Asia/Kolkata', a)
  assert.equal(opening.index, 3)
  assert.equal(opening.offset, 1890)
  assert.equal(opening.active, true)
  assert.equal(liturgy(27, 'Asia/Kolkata', a + 4000).index, 4)
  assert.equal(liturgy(27, 'Asia/Kolkata', a + 5 * 60000).active, false)
  const festival = liturgy(21, 'Asia/Shanghai', Date.UTC(2026, 11, 21, 12, 12))
  assert.ok(festival.active && festival.festival)
  let calls = 0
  const voice = liturgyAudio({
    ready: true,
    async synthesize(text) {
      calls++
      assert.equal(text, '观自在菩萨。')
      return 'wave'
    },
  })
  assert.deepEqual(await Promise.all([voice(21, 0), voice(27, 0)]), [{ audio: 'wave' }, { audio: 'wave' }])
  assert.equal(calls, 1)
  await assert.rejects(voice(21, '任意文字'))
})
