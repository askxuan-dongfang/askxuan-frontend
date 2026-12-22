import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import * as T from 'three'
import { loadAltar, surfaceFor } from '../altar-model.js'
import { gardens, selectLayout } from '../guide.js'
import { deviceJournal, practiceJournal } from '../journey.js'
import { frameBudget } from '../rendering.js'
import { courtyard } from '../scene.js'
import { cameraOrbit, courtyardLens, distanceFor } from '../viewpoint.js'

test('连续修行合并写入，主动保存、切后台或离开会立刻补存，计数不重复', (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const local = {},
    writes = []
  const storage = deviceJournal(() => writes.push(structuredClone(local)))
  const book = practiceJournal({
    ...storage,
    local,
    current: () => ({ site: 21, zone: gardens[21].zone }),
  })
  for (let i = 0; i < 10; i++) {
    book.record('wood')
    storage.saveSoon()
    t.mock.timers.tick(20)
  }
  assert.equal(writes.length, 0)
  t.mock.timers.tick(50)
  assert.equal(writes[0].journal.rows[0].n, 10)
  book.record('wood')
  storage.flush()
  storage.flush()
  assert.equal(writes[1].journal.rows[0].n, 11)
  book.record('wood')
  storage.save()
  t.mock.timers.tick(500)
  assert.equal(writes.length, 3)
  assert.equal(writes[2].journal.rows[0].n, 12)
})

test('小屏自动画质随持续掉帧降低并恢复，忽略闲置采样并尊重手选画质', () => {
  const budget = frameBudget()
  let now = 0
  function sample(count, gap, active) {
    for (let i = 0; i < count; i++) budget.sample((now += gap), active)
  }
  sample(60, 100, false)
  assert.equal(budget.ratio(true, undefined, 3), 1.25)
  assert.equal(budget.interval(true, false, false, true), 1000 / 60)
  sample(24, 45, true)
  assert.equal(budget.interval(true, false, false, true), 1000 / 30)
  assert.equal(budget.ratio(true, undefined, 3), 1)
  assert.equal(budget.ratio(true, false, 3), 1.5)
  assert.equal(budget.ratio(true, true, 3), 0.83)
  assert.equal(budget.ratio(false, undefined, 3), 1.5)
  assert.equal(budget.ratio(false, undefined, 1), 1)
  assert.equal(budget.interval(false, false, true, true), 200)
  assert.equal(budget.interval(false, true, false, true), 125)
  sample(120, 16, true)
  assert.equal(budget.ratio(true, undefined, 3), 1.25)
})

test('造像每帧解码一份，换院取消的模型不占下一帧', async (t) => {
  const frames = [],
    bronzePack = {}
  globalThis.window = { bronzePack }
  globalThis.requestAnimationFrame = (callback) => frames.push(callback)
  t.after(() => {
    delete globalThis.window
    delete globalThis.requestAnimationFrame
  })
  const cancelled = new AbortController()
  const pending = ['lingyin', 'medicine', 'teacher'].map((name, i) => {
    const { id } = surfaceFor(name)
    bronzePack[id] = readFileSync('bronzes/' + id + '-hall.bin').toString('base64')
    return loadAltar(name, 'hall', (i === 1 ? cancelled : new AbortController()).signal)
  })
  cancelled.abort()
  assert.equal(frames.length, 1)
  frames.shift()()
  const first = await pending[0]
  assert.equal(first.name, 'lingyin')
  assert.equal(first.geometry.index.array.BYTES_PER_ELEMENT, 2)
  first.geometry.dispose()
  assert.equal(frames.length, 1)
  frames.shift()()
  assert.equal(await pending[1], null)
  const last = await pending[2]
  assert.equal(last.name, 'teacher')
  last.geometry.dispose()
  assert.equal(frames.length, 0)
})

test('竖屏入场按可视范围绘制，批量点灯复用未变化的实例，换院释放资源', (t) => {
  const context = new Proxy(
    { createRadialGradient: () => ({ addColorStop() {} }) },
    { get: (target, key) => target[key] ?? (() => {}) },
  )
  globalThis.document = { createElement: () => ({ getContext: () => context }) }
  globalThis.window = {}
  globalThis.location = { href: 'http://127.0.0.1/' }
  const signals = []
  t.mock.method(globalThis, 'fetch', (url, { signal }) => {
    signals.push(signal)
    return new Promise((_, reject) => signal.addEventListener('abort', () => reject(signal.reason)))
  })
  t.after(() => {
    selectLayout(0)
    delete globalThis.document
    delete globalThis.window
    delete globalThis.location
  })
  selectLayout(21)
  const scene = new T.Scene()
  const world = courtyard(scene, gardens[21], false, false)
  scene.updateMatrixWorld()
  const d = distanceFor(390, 844),
    orbit = cameraOrbit(d, 0.262, 0),
    camera = new T.PerspectiveCamera(courtyardLens(390 / 844, d, 0), 390 / 844, 0.12, 145)
  camera.position.set(0, orbit.targetHeight + d * Math.sin(orbit.incline), -2 + d * Math.cos(orbit.incline))
  camera.lookAt(0, orbit.targetHeight, -2)
  camera.updateMatrixWorld()
  const frustum = new T.Frustum().setFromProjectionMatrix(
    new T.Matrix4().multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse),
  )
  function meshes() {
    const nodes = []
    scene.traverse((node) => {
      if (node.isMesh) nodes.push(node)
    })
    return nodes
  }
  let total = 0,
    visible = 0
  const base = meshes()
  for (const node of base.filter((o) => o.isInstancedMesh)) {
    const triangles = (node.count * (node.geometry.index?.count ?? node.geometry.attributes.position.count)) / 3
    total += triangles
    if (frustum.intersectsObject(node)) visible += triangles
    assert.ok(Number.isFinite(node.boundingSphere.radius))
  }
  assert.ok(visible > 0 && visible < total * 0.75)
  const lamps = Array.from({ length: 60 }, (_, i) => ({ hall: i % 3 }))
  world.items(65, 12, 16, lamps)
  const added = meshes().filter((node) => !base.includes(node))
  assert.ok(added.length > 0 && added.length < 20)
  assert.ok(added.every((node) => node.isInstancedMesh))
  let disposed = 0
  for (const node of added) node.addEventListener('dispose', () => disposed++)
  world.items(65, 12, 16, lamps.toReversed())
  assert.equal(disposed, 0)
  world.items(0, 0)
  assert.equal(disposed, added.length)
  world.dispose()
  assert.equal(scene.children.length, 0)
  assert.equal(signals.length, gardens[21].chapels.length)
  assert.ok(signals.every((signal) => signal.aborted))
})
