import { test } from 'node:test'
import assert from 'node:assert/strict'
import { once } from 'node:events'
import { WebSocket } from 'ws'
import { gardens, places, nearPoint, pathTo, walkable } from '../guide.js'
import { gardenServer } from '../server.mjs'

test('七组二十一座山院，十六个目的地两两有通路', () => {
  assert.equal(new Set(gardens.map((g) => g.title)).size, gardens.length)
  assert.equal(new Set(gardens.map((g) => g.style)).size, 7)
  assert.equal(places.length, 16)
  for (const a of places)
    for (const b of places) {
      if (a === b) continue
      const route = pathTo(nearPoint(a), nearPoint(b))
      assert.deepEqual(route.at(-1), nearPoint(b))
      assert.ok(route.every(({ x, z }) => walkable(x, z)))
    }
})
test('同房互见、换装与动作、钟声、跨房添瓦、异寺隔离、下线补位', { timeout: 12000 }, async (t) => {
  const srv = gardenServer('local test')
  const guests = new Set()
  t.after(() => {
    for (const c of guests) c.terminate()
    srv.close()
  })
  srv.listen(0, '127.0.0.1')
  await once(srv, 'listening')
  function match(c, kind, check = () => true) {
    return new Promise((resolve) => {
      function receive(bytes) {
        const v = JSON.parse(bytes)
        if (v.kind === kind && check(v)) {
          c.off('message', receive)
          resolve(v)
        }
      }
      c.on('message', receive)
    })
  }
  async function enter(site = 0) {
    const c = new WebSocket('ws://127.0.0.1:' + srv.address().port + '/garden?site=' + site)
    guests.add(c)
    const hello = await match(c, 'welcome')
    c.hello = hello
    return c
  }
  const a = await enter(),
    b = await enter()
  const see = match(b, 'room', (v) =>
    v.people.some((p) => p.id === a.hello.id && p.pose === 'bow' && p.look.outfit === 4 && p.x === 2),
  )
  a.send(JSON.stringify({ kind: 'move', x: 2, z: -3, yaw: 0, pose: 'bow', look: { outfit: 4 } }))
  await see
  // Profile choice is shared, while purchased outfits remain server-controlled.
  let turn = 0
  for (const avatar of [1, 2, 0, 3, 4, 5, 6, 7, 8, 9, -1, 1.5, '2']) {
    const yaw = ++turn / 10
    const expected = [0, 1, 2, 3, 4, 5, 6, 7, 8].includes(avatar) ? avatar : undefined
    const changed = match(b, 'room', (v) =>
      v.people.some(
        (p) =>
          p.id === a.hello.id && p.yaw === yaw && p.look.avatar === expected && !p.look.brocade && !p.look.robe,
      ),
    )
    a.send(
      JSON.stringify({
        kind: 'move',
        x: 2,
        z: -3,
        yaw,
        pose: 'idle',
        look: { avatar, brocade: true, robe: 2 },
      }),
    )
    await changed
  }
  const seated = match(b, 'room', (v) => v.people.some((p) => p.id === a.hello.id && p.seat === 0))
  const sit = JSON.stringify({ kind: 'move', x: 0, z: -13.35, yaw: 0, pose: 'sit', seat: 0 })
  a.send(sit)
  await seated
  const blocked = match(b, 'occupied')
  b.send(sit)
  await blocked
  const releaseFirst = match(b, 'room', (v) => v.people.some((p) => p.id === a.hello.id && p.seat === null))
  a.send(JSON.stringify({ kind: 'move', x: 0, z: -13.35, yaw: 0, pose: 'idle' }))
  await releaseFirst
  const seatedAgain = match(b, 'room', (v) => v.people.some((p) => p.id === b.hello.id && p.seat === 0))
  b.send(sit)
  await seatedAgain
  const hear = match(b, 'bell')
  a.send('{"kind":"bell"}')
  assert.equal((await hear).id, a.hello.id)
  for (let i = 0; i < 18; i++) assert.equal((await enter()).hello.branch, 1)
  const other = await enter()
  assert.equal(other.hello.branch, 2)
  const update = match(other, 'world')
  a.send('{"kind":"tile"}')
  assert.equal((await update).world.tiles, 1)
  assert.equal((await enter(3)).hello.world.tiles, 0)
  const release = match(b, 'room', (v) => v.people.length === 19)
  a.close()
  await release
  assert.equal((await enter()).hello.branch, 1)
})

test('茶亭只送同庭、只能领取一次，未领取的茶留给下一位', { timeout: 8000 }, async (t) => {
  const srv = gardenServer('test'),
    guests = []
  srv.listen(0, '127.0.0.1')
  await once(srv, 'listening')
  t.after(() => {
    for (const visitor of guests) visitor.terminate()
    srv.close()
  })
  const receive = (ws, kind, verify = () => true) =>
    new Promise((resolve) => {
      const read = (bytes) => {
        const data = JSON.parse(bytes)
        if (data.kind === kind && verify(data)) {
          ws.off('message', read)
          resolve(data)
        }
      }
      ws.on('message', read)
    })
  async function join(site) {
    const ws = new WebSocket('ws://127.0.0.1:' + srv.address().port + '/garden?site=' + site)
    guests.push(ws)
    ws.visitor = (await receive(ws, 'welcome')).id
    return ws
  }
  const sender = await join(0),
    friend = await join(0),
    another = await join(2)
  const send = (ws, kind, body = {}) => ws.send(JSON.stringify({ kind, ...body }))
  const wait = receive(sender, 'room', (d) => d.people.some((o) => o.alias === '雾中人'))
  send(sender, 'move', { x: 6.4, z: 4.8, yaw: 0, pose: 'tea', alias: '雾中人' })
  await wait
  for (const other of [sender, another]) {
    const declined = receive(sender, 'teaUnavailable')
    send(sender, 'offerTea', { to: other.visitor })
    await declined
  }
  const invite = receive(friend, 'inviteTea')
  send(sender, 'offerTea', { to: friend.visitor })
  assert.equal((await invite).alias, '雾中人')
  const repeat = receive(sender, 'teaUnavailable')
  send(sender, 'offerTea', { to: friend.visitor })
  await repeat
  const done = receive(friend, 'acceptedTea')
  send(friend, 'acceptTea')
  await done
  send(friend, 'returnTea')
  const next = receive(friend, 'inviteTea')
  send(sender, 'offerTea', { to: friend.visitor })
  await next
  const left = receive(sender, 'world')
  friend.close()
  assert.equal((await left).world.tea, 1)
  const waiting = await join(0)
  const receiveTea = receive(waiting, 'received')
  send(waiting, 'drink')
  await receiveTea
  const empty = receive(sender, 'empty')
  send(sender, 'drink')
  await empty
})
