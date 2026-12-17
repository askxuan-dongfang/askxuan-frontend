import { regionalHalls } from '../temples.js'
import { consecratedModel } from '../sanctuary.js'
import { openSync, writeSync, closeSync } from 'node:fs'
import { Vector3 } from 'three'
import { statue } from '../carving.js'
import { traveller } from '../traveller.js'
import { figureFor } from '../figures.js'
import { gardens } from '../guide.js'

// One little-endian record per editable mesh. Coordinates are converted from Y-up to Z-up.
const file = openSync(process.argv[2], 'w')
function record(model, info) {
  const xyz = [],
    rgb = [],
    tri = [],
    pos = new Vector3()
  model.updateMatrixWorld()
  model.traverseVisible((n) => {
    if (!n.isMesh || n.name === '墨边') return
    const geom = n.geometry,
      vert = geom.attributes.position,
      c = geom.attributes.color,
      base = xyz.length / 3
    for (let i = 0; i < vert.count; i++) {
      pos.fromBufferAttribute(vert, i).applyMatrix4(n.matrixWorld)
      xyz.push(pos.x, -pos.z, pos.y)
      if (c) rgb.push(c.getX(i), c.getY(i), c.getZ(i), 1)
      else rgb.push(...n.material.color.toArray(), 1)
    }
    if (geom.index) for (const index of geom.index.array) tri.push(index + base)
    else for (let i = 0; i < vert.count; i++) tri.push(i + base)
  })
  if (
    !xyz.every(Number.isFinite) ||
    !rgb.every(Number.isFinite) ||
    tri.length % 3 ||
    tri.some((i) => i >= xyz.length / 3)
  )
    throw Error(
      'Invalid geometry ' +
        info.name +
        ': ' +
        [
          xyz.findIndex((x) => !Number.isFinite(x)),
          rgb.findIndex((x) => !Number.isFinite(x)),
          tri.length % 3,
          tri.findIndex((i) => i >= xyz.length / 3),
        ],
    )
  const head = Buffer.from(JSON.stringify({ ...info, vertices: xyz.length / 3, faces: tri.length / 3 }))
  for (const data of [
    new Uint32Array([head.length]),
    head,
    new Float32Array(xyz),
    new Float32Array(rgb),
    new Uint32Array(tri),
  ])
    writeSync(file, data)
}
if (process.argv.includes('--halls')) {
  for (const chapel of regionalHalls.flat()) {
    const model = consecratedModel(chapel.study)
    record(model, { ...chapel, parts: model.userData.members, country: gardens[chapel.site].country })
    model.geometry.dispose()
  }
} else
  for (let site = 0; site < gardens.length && !gardens[site].chapels; site++) {
    const g = gardens[site]
    for (let hall = 0; hall < 6; hall++) {
      const role = figureFor(site, hall)
      const model = statue(role.index, g.style, g.index)
      record(model, {
        key: role.index,
        name: role.name,
        temple: g.title,
        hall: role.place,
        site,
        style: g.style,
        country: g.country,
      })
      model.geometry.dispose()
    }
    if (g.index === 0) {
      const dev = traveller(g, { hair: [2, 1, 2, 0, 2, 3, 5][g.style] })
      dev.update(g.style % 2 ? 'idle' : 'greet', 2, 0.24, 0)
      dev.ring.visible = false
      record(dev.root, {
        key: 17 + g.style,
        name: g.country + ' · 礼佛人',
        temple: '香客',
        hall: g.cut,
        site,
        style: g.style,
        country: g.country,
      })
      dev.dispose()
    }
  }
closeSync(file)
