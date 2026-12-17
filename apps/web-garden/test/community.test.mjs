import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, rmSync } from 'node:fs'
import { join } from 'node:path'
import { tmpdir } from 'node:os'
import { community } from '../community.mjs'
import { celebration } from '../seasons.js'
import { gardens, layouts, selectLayout, places, nearPoint, pathTo, walkable } from '../guide.js'
import { figureFor } from '../figures.js'
import { traveller } from '../traveller.js'

test('二十一院、每院六像、衣装与全部 4410 条双向路径', () => {
  const locations = new Set()
  for (const [site, v] of gardens.slice(0, 21).entries()) {
    selectLayout(site)
    locations.add(JSON.stringify(places.map((p) => [p.x, p.z])))
    for (let i = 0; i < 6; i++) assert.ok(figureFor(site, i).name)
    const fig = traveller(v, {
      hair: v.style,
      beads: v.style % 5,
      wood: v.index,
      bag: v.index,
      cheeks: site % 4,
      face: site % 4,
    })
    for (const action of ['idle', 'walk', 'greet', 'bow', 'wood', 'bead', 'incense', 'tile', 'sit']) {
      fig.update(action, 0.21, 0.04)
      fig.root.updateMatrixWorld()
      fig.root.traverse((node) => assert.ok(node.matrixWorld.elements.every(Number.isFinite)))
    }
    fig.dispose()
    for (const a of places)
      for (const b of places) {
        if (a === b) continue
        const route = pathTo(nearPoint(a), nearPoint(b))
        assert.equal(route.length > 0, true, 'site ' + site + ' from ' + a.id + ' to ' + b.id)
        assert.deepEqual(route.at(-1), nearPoint(b))
        assert.ok(route.every(({ x, z }) => walkable(x, z, layouts[site])))
      }
  }
  assert.equal(locations.size, 21)
})
test('私密、审核、撤回、分享、期限与 SQLite 重开', (t) => {
  const path = mkdtempSync(join(tmpdir(), 'yx-check-'))
  let ts = 1800000000000
  const file = join(path, 'garden.sqlite')
  let data = community(file, () => ts)
  t.after(() => {
    data.close()
    rmSync(path, { recursive: true })
  })
  const client = (name, role = 'signup') => {
    const token = data.handle({ action: role, name, pass: 'test-access-only' }).session
    return (action, props = {}) => data.handle({ action, ...props }, 'yx_sid=' + token)
  }
  const admin = client('管理测试', 'setup'),
    user = client('访客'),
    second = client('另一人'),
    staff = client('运营')
  const make = (visibility) => user('post', { kind: '心愿', body: '喂猫', visibility }).id
  const secret = make('private'),
    review = make('pending'),
    link = make('link')
  assert.equal(admin('manage').pending.length, 1)
  assert.throws(() => admin('publish', { id: secret }))
  assert.throws(() => second('remove', { id: secret }))
  assert.throws(() => admin('shared', { id: secret }))
  assert.equal(second('shared', { id: link }).body, '喂猫')
  user('withdraw', { id: link })
  assert.throws(() => second('shared', { id: link }))
  admin('appoint', { name: '运营' })
  staff('publish', { id: review })
  assert.equal(second('public').length, 1)
  assert.equal(second('public', { site: 1 }).length, 0)
  assert.throws(() => staff('manage', { site: 1 }))
  assert.throws(() => staff('setVoice', { hall: 0, name: 'other' }))
  assert.equal(admin('voiceInfo', { hall: 0 }).admin.config.enabled, true)
  admin('setVoice', { hall: 0, global: true, enabled: true, chat: 'model' })
  admin('setVoice', { hall: 1, enabled: true, name: '青叶' })
  assert.equal(admin('voiceInfo', { hall: 1 }).admin.config.chat, 'model')
  assert.equal(user('voiceInfo', { hall: 1 }).name, '青叶')
  assert.notEqual(user('voiceInfo', { hall: 1, site: 1 }).name, '青叶')
  assert.equal(second('voiceInfo', { hall: 1 }).admin, null)
  user('resolve', { id: review })
  assert.equal(admin('public').length, 0)
  staff('publish', { id: review })
  data.saveWorld(0, { tiles: 4, lights: 2 })
  data.close()
  data = community(file, () => ts)
  assert.equal(user('mine').length, 3)
  assert.equal(data.loadWorld(0).tiles, 4)
  ts += 31 * 86400000
  assert.equal(data.handle({ action: 'public' }).length, 0)
  assert.throws(() => user('mine'))
})
test('同行去重、活动限额、模拟订单幂等与退费', (t) => {
  const data = community()
  t.after(() => data.close())
  function login(name, action = 'signup') {
    const token = data.handle({ action, name, pass: 'test-only-access' }).session
    return (action, values = {}) => data.handle({ action, site: 3, ...values }, 'yx_sid=' + token)
  }
  const admin = login('平台', 'setup'),
    a = login('A'),
    b = login('B'),
    c = login('C')
  const { code } = a('createCircle', { title: '静坐', minute: '08:00' })
  b('join', { code })
  c('join', { code })
  a('checkin', { id: code })
  a('checkin', { id: code })
  assert.equal(a('circles')[0].days, 0)
  b('checkin', { id: code })
  assert.equal(c('circles')[0].days, 1)
  admin('event', { title: '听雨', capacity: 1, start: '2027-10-20T11:30' })
  const [{ id }] = a('open').events
  a('enroll', { id, alias: '小明' })
  assert.throws(() => b('enroll', { id, alias: '同伴' }))
  admin('approve', { id: a('enrolled')[0].id })
  assert.equal(a('enrolled')[0].status, '确认')
  a('cancel', { id: a('enrolled')[0].id })
  b('enroll', { id, alias: '同伴' })
  const order = b('trial', { sku: 'year' })
  assert.throws(() => a('trialResult', { id: order.id, status: '模拟成功' }))
  b('trialResult', { id: order.id, status: '模拟成功' })
  b('trialResult', { id: order.id, status: '模拟成功' })
  assert.equal(b('orders').length, 1)
  b('trialResult', { id: order.id, status: '模拟退款' })
  assert.equal(b('orders')[0].expires, 0)
  assert.throws(() => b('trialResult', { id: order.id, status: '模拟成功' }))
})
test('当地历法节庆时点', () => {
  assert.ok(celebration('Asia/Shanghai', new Date('2026-02-16T15:05Z')).counting)
  assert.ok(celebration('Asia/Tokyo', new Date('2026-12-31T14:30Z')).counting)
  assert.ok(celebration('Asia/Tokyo', new Date('2026-12-31T15:30Z')).newyear)
})
