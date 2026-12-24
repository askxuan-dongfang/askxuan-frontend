import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import * as T from 'three'
import { avatarChoice, preparePilgrims } from '../pilgrims.js'
import { traveller } from '../traveller.js'
import { gardens } from '../guide.js'

await preparePilgrims(await readFile('pilgrims/A01-Qinghe.glb'), await readFile('pilgrims/A02-Xingke.glb'))
const region = gardens[21]
test('初访穿青荷，保留旧装束、主动自定义以及已装备的织锦与修行服', () => {
  assert.equal(avatarChoice({}), 1)
  assert.equal(avatarChoice({ hair: 0, outfit: 0 }), 0)
  assert.equal(avatarChoice({ avatar: 0 }), 0)
  for (const look of [{}, { avatar: 2 }, { avatar: 0 }, { avatar: 2, robe: 1 }, { avatar: 1, brocade: true }]) {
    const person = traveller(region, look)
    const custom = look.avatar === 0 || look.robe || look.brocade
    person.update('walk', 0.4, 0.04, 0.1)
    assert.equal(person.root.name, custom ? '' : look.avatar === 2 ? '松风行客' : '玉兰青荷')
    person.dispose()
  }
})

test('新形象共用网格，各自眨眼、行礼和迈步，站立时还原', () => {
  for (const avatar of [1, 2]) {
    const a = traveller(region, { avatar }),
      b = traveller(region, { avatar })
    const find = (person, name) => person.root.getObjectByName('A0' + avatar + '_|_' + name)
    const eye = (person) => find(person, 'Near_gaze_·_糖色眼睛').children[0]
    const blink = (person) => eye(person).morphTargetInfluences[eye(person).morphTargetDictionary.Blink]
    assert.equal(eye(a).geometry, eye(b).geometry)
    assert.notEqual(eye(a).morphTargetInfluences, eye(b).morphTargetInfluences)
    b.update('idle', 2, 0.02, 0)
    a.update('bow', 0.93, 0.93, 0)
    assert.ok(blink(a) > 0.98 && blink(b) < 0.01)
    assert.ok(find(a, 'Waist').rotation.x > 0.19)
    assert.ok(Math.abs(find(b, 'Waist').rotation.x) < 0.005) // idle breathing
    a.update('walk', 2, 0.1, 0.21)
    assert.ok(find(a, 'Left_foot').position.z * find(a, 'Right_foot').position.z < 0)
    for (const pose of [
      'greet',
      'bow',
      'wood',
      'tea',
      'tile',
      'carry',
      'incense',
      'wave',
      'sit',
      'bead',
      'idle',
    ]) {
      for (let k = 0; k < 49; k++) a.update(pose, k / 24, 1 / 24)
      a.root.updateMatrixWorld(true)
      let count = 0
      a.root.traverseVisible((o) => {
        assert.ok(o.matrixWorld.elements.every(Number.isFinite))
        if (o.isMesh) count += o.geometry.index.count / 3
      })
      assert.ok(count > 15000 && count < 40000)
      if (pose === 'sit') assert.equal(find(a, 'Right_foot').visible, false)
    }
    assert.ok(Math.abs(find(a, 'Left_foot').position.z) < 1e-6)
    assert.ok(find(a, 'Left_foot').visible)
    const box = new T.Box3().setFromObject(find(a, 'Head'), true)
    assert.ok(box.min.y > 0.77 && box.max.y < 2.1)
    a.dispose()
    b.update('bow', 1, 1, 0)
    assert.ok(blink(b) > 0.98)
    b.dispose()
  }
})

test('七地区八座房间按地区显示，指定人物保持不变，旧存档仍走自定义', () => {
  const names = ['玉兰青荷', '松风行客', '梅枝听愿', '晴岚问候', '金穗捧莲', '竹影远行', '绛红静祷', '花篮长者']
  for (const [i, name] of names.entries()) {
    const room = gardens[21 + i]
    const visitor = traveller(room, { wood: 0 })
    assert.equal(visitor.root.name, name)
    assert.equal(avatarChoice({ avatar: 6 }, room), 6)
    assert.equal(avatarChoice({ hair: 2, color: 5 }, room), 0)
    assert.equal(avatarChoice({ avatar: 0 }, room), 0)
    visitor.dispose()
  }
})

test('八位香客站立垂手，左右臂与同侧脚前后交替，礼拜与持珠互斥，结束后恢复', () => {
  for (let avatar = 1; avatar <= 8; avatar++) {
    const f = traveller(region, { avatar })
    const daily = f.root.getObjectByName('日常')
    const groups = []
    f.root.traverse((o) => {
      if (o.name.endsWith('_|_Gesture')) groups.push(o)
    })
    assert.equal(groups.length, 2)
    const pray = groups.find((o) => o.name.startsWith('A01'))
    const beads = groups.find((o) => o.name.startsWith('A02'))
    const arm = daily.getObjectByName('左袖')
    const foot = f.root.getObjectByName(pray === groups[0] ? 'A01_|_Left_foot' : 'A02_|_Left_foot')
    f.update('idle', 2, 0.4, 0)
    const rest = arm.rotation.x
    assert.ok(daily.visible && !pray.visible && !beads.visible)
    assert.ok(arm.localToWorld(new T.Vector3(0, -0.31, 0)).y < 0.39)
    for (let k = 0; k < 100; k++) {
      f.update('walk', k / 30, 1 / 30, 0.059)
      assert.ok(daily.visible && !pray.visible && !beads.visible)
      assert.ok((arm.rotation.x - rest) * foot.position.z >= 0)
    }
    for (const pose of [
      'greet',
      'bead',
      'bow',
      'sit',
      'incense',
      'tea',
      'wave',
      'wood',
      'carry',
      'tile',
      'idle',
    ]) {
      for (let k = 0; k < 28; k++) f.update(pose, k / 30, 1 / 30, 0)
      assert.equal(pray.visible, ['greet', 'bow'].includes(pose))
      assert.equal(beads.visible, pose === 'bead')
      assert.equal(daily.visible, ['idle', 'sit'].includes(pose))
      f.root.updateMatrixWorld(true)
      let triangles = 0
      f.root.traverseVisible((mesh) => {
        assert.ok(mesh.matrixWorld.elements.every(Number.isFinite))
        if (mesh.isMesh) triangles += mesh.geometry.index.count / 3
      })
      assert.ok(triangles > 15000 && triangles < 40000, avatar + ' ' + pose + ' ' + triangles)
    }
    assert.ok(Math.abs(arm.rotation.x - rest) < 1e-6)
    f.dispose()
  }
})
