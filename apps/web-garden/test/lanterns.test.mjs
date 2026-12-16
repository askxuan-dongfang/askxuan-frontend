import test from 'node:test'
import assert from 'node:assert/strict'
import { community } from '../community.mjs'
import { day, deviceMarker, displayLights, resolveMarker } from '../lanterns.js'
import { gardens } from '../guide.js'
import { traveller } from '../traveller.js'

test('同一盏灯还愿后不挪位，心愿、白莲、明灯各自到期', () => {
  const start = Date.UTC(2026, 11, 16, 9)
  const marker = deviceMarker('心愿', start)
  const history = [
    { site: 4, text: '示例', marker },
    { site: 4, text: '明灯', marker: deviceMarker('明灯', start) },
    { site: 5, text: '别院', marker: deviceMarker('心愿', start) },
  ]
  const initial = displayLights(4, history, [], start)
  assert.equal(initial.length, 2)
  const locate = () => displayLights(4, history, [], start + day)[0]
  const first = locate()
  assert.equal(first.spot, 7)
  assert.equal(displayLights(4, history, [], start + 14 * day).length, 0)
  assert.ok(resolveMarker(marker, start + day))
  const flower = locate()
  assert.equal(flower.id, first.id)
  assert.deepEqual([flower.dx, flower.y, flower.dz], [first.dx, first.y, first.dz])
  assert.equal(flower.finished, start + day)
  assert.equal(resolveMarker(marker, start + day), false)
  assert.equal(displayLights(4, history, [], start + 31 * day).length, 0)
})

test('私密、持链接和待审记录不出现在其他游客的树上，审核与撤回实时通知', (t) => {
  const events = []
  const data = community(':memory:', Date.now, undefined, (site) => events.push(site))
  t.after(() => data.close())
  const make = (name, action) => {
    const { session } = data.handle({ action, name, pass: 'test-only-park' })
    return (action, opt = {}) => data.handle({ site: 5, action, ...opt }, 'yx_sid=' + session)
  }
  const me = make('写愿人', 'signup'),
    manager = make('管理人', 'setup'),
    visitor = make('路过', 'signup')
  for (const visibility of ['private', 'link']) me('post', { kind: '心愿', body: '自己看', visibility })
  const { id } = me('post', { kind: '心愿', body: '分享', visibility: 'pending' })
  assert.equal(me('lights').length, 3)
  assert.equal(manager('lights').length, 0)
  assert.equal(visitor('lights').length, 0)
  assert.equal(events.length, 0)
  manager('publish', { id })
  assert.deepEqual(events, [5])
  assert.equal(data.handle({ action: 'lights', site: 5 })[0].body, '分享')
  assert.equal(visitor('lights', { site: 6 }).length, 0)
  me('resolve', { id })
  assert.equal(visitor('lights').length, 0)
  assert.ok(me('lights').find((e) => e.id === id).finished)
  manager('publish', { id })
  me('withdraw', { id })
  assert.equal(visitor('lights').length, 0)
  assert.deepEqual(events, [5, 5, 5, 5])
})

test('搬瓦、挥手和奉茶等动作与各风格骨骼、手持物一同更新', () => {
  for (const v of gardens) {
    const figure = traveller(v, { outfit: v.style + 1, bag: v.index })
    for (const pose of ['idle', 'wave', 'carry', 'tile', 'tea', 'wood', 'bow', 'bead', 'greet', 'sit']) {
      for (let i = 0; i < 21; i++) figure.update(pose, i * 0.04, 0.04, 0.158)
      figure.root.updateMatrixWorld()
      figure.root.traverse((n) => assert.ok(n.matrixWorld.elements.every(Number.isFinite)))
    }
    figure.dispose()
  }
})
