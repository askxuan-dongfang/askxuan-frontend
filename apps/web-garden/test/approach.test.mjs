import assert from 'node:assert/strict'
import { test } from 'node:test'
import { Vector3, PerspectiveCamera } from 'three'
import { layouts, selectLayout, walkable, gardens, nearPoint } from '../guide.js'
import { wayfinder } from '../illustrations.js'
import { cameraOrbit, courtyardLens, distanceFor, farLimit } from '../viewpoint.js'

test('各院进殿中轴通行，香炉与灯台分居两侧，地图不画出空殿', () => {
  for (const [site, layout] of layouts.entries()) {
    selectLayout(site)
    const main = layout[0],
      lamp = layout[14],
      censer = layout[15]
    assert.equal(lamp.kind, 'lamp')
    assert.equal(censer.kind, 'censer')
    assert.ok(lamp.x > 3 && censer.x < -3)
    for (let z = -2; z >= main.z + 1.65; z -= 0.2) assert.ok(walkable(0, z), site + ' at ' + z)
    for (const p of [lamp, censer]) {
      const dest = nearPoint(p)
      assert.ok(walkable(dest.x, dest.z))
    }
    const svg = wayfinder(gardens[site], { x: 0, z: -2 }, [])
    const shown = layout.filter((p) => !p.hidden)
    assert.equal((svg.match(/data-act="go:/g) || []).length, shown.length)
    assert.equal((svg.match(/<path d="M188 161L/g) || []).length, shown.length)
  }
  selectLayout(0)
})

test('初始镜头给人物、匾额和佛像留出空间，允许拉远至原有上限', () => {
  for (const [width, height] of [
    [390, 844],
    [344, 625],
    [768, 1024],
    [1220, 768],
    [1366, 768],
  ]) {
    const d = distanceFor(width, height)
    const orbit = cameraOrbit(d, 0.262, 0)
    const cam = new PerspectiveCamera(courtyardLens(width / height, d, 0), width / height, 0.12, 145)
    cam.position.set(0, orbit.targetHeight + d * Math.sin(orbit.incline), -2 + d * Math.cos(orbit.incline))
    cam.lookAt(0, orbit.targetHeight, -2)
    cam.updateMatrixWorld()
    const y = (h, z) => ((1 - new Vector3(0, h, z).project(cam).y) * height) / 2
    const feet = y(0, -2),
      crown = y(1.66, -2)
    assert.ok((feet - crown) / height > 0.123 && (feet - crown) / height < 0.2)
    assert.ok(feet < height - 82)
    for (const layout of layouts.slice(21)) {
      const z = layout[0].z
      assert.ok(y(4.39, z + 3.34) > height * 0.07)
      assert.ok(y(1.52, z - 0.52) < crown - 36)
    }
    for (const scale of [0.89, 1.14]) {
      assert.equal(cameraOrbit(farLimit, 0.26, 0.6, scale).radius, farLimit)
      assert.ok(cameraOrbit(d, 0.26, 0.6, scale).radius >= 7)
    }
  }
})
