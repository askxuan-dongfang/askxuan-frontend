import { colors } from './devotion.js'
import { stoneWalk, sanctuaryLight } from './courtyard-art.js'
import { altarStudy, legacyFigures } from './temples.js'
import { loadAltar, placeOnAltar } from './altar-model.js'
import { statue } from './carving.js'
import { figureFor } from './figures.js'
import * as T from 'three'
import { places } from './guide.js'

const globe = new T.SphereGeometry(0.5, 16, 12)
const oct = new T.DodecahedronGeometry(0.54, 0)
const block = new T.BoxGeometry(1, 1, 1)
const post = new T.CylinderGeometry(0.5, 0.5, 1, 16)
const cone = new T.ConeGeometry(0.5, 1, 10)
const skirt = new T.CylinderGeometry(0.32, 0.5, 1, 20)
const eave = new T.CylinderGeometry(0.29, 0.707, 1, 4, 1, false, Math.PI / 4)
const disk = new T.CylinderGeometry(0.5, 0.5, 1, 32)
const band = new T.TorusGeometry(0.48, 0.023, 6, 40)
export const shapes = { globe, block, post, skirt, cone, oct, disk, band, eave }
const mats = new Map()
function mat(color, lit = false) {
  const key = color + ':' + lit
  if (!mats.has(key))
    mats.set(
      key,
      lit ? new T.MeshBasicMaterial({ color }) : new T.MeshStandardMaterial({ color, roughness: 0.82 }),
    )
  return mats.get(key)
}
// Keep only transforms and colours for fixed parts. They never need individual meshes.
const batches = new WeakMap()
function beginBatch(root) {
  batches.set(root, new Map())
}
export function part(root, geo, c, x, y, z, w, h, d, lit = false) {
  const material = mat(c, lit)
  const buckets = batches.get(root)
  if (buckets) {
    const key = geo.id * 2 + Number(lit)
    if (!buckets.has(key)) buckets.set(key, { geo, lit, parts: [] })
    const placement = {
      root,
      position: new T.Vector3(x, y, z),
      scale: new T.Vector3(w, h, d),
      rotation: new T.Euler(),
      color: material.color,
    }
    buckets.get(key).parts.push(placement)
    return placement
  }
  const node = new T.Mesh(geo, material)
  node.position.set(x, y, z)
  node.scale.set(w, h, d)
  node.castShadow = node.receiveShadow = !lit
  root.add(node)
  return node
}
function group(parent, x = 0, y = 0, z = 0) {
  const obj = new T.Group()
  if (batches.has(parent)) batches.set(obj, batches.get(parent))
  obj.position.set(x, y, z)
  parent.add(obj)
  return obj
}
// A single large instance spans the whole courtyard, even when only one hall is in view.
// Split only expensive sets, keeping a hall and its eaves together in roughly 14 m cells.
function cells(geo, parts) {
  if (parts.length * (geo.index?.count ?? geo.attributes.position.count) < 300000) return [parts]
  const areas = new Map(),
    center = new T.Vector3()
  for (const node of parts) {
    center.copy(node.position).applyMatrix4(node.root.matrixWorld)
    const key = Math.round(center.x / 14) + '/' + Math.round(center.z / 14)
    if (!areas.has(key)) areas.set(key, [])
    areas.get(key).push(node)
  }
  return areas.values()
}
function finishBatch(root) {
  root.updateMatrixWorld(true)
  const matrix = new T.Matrix4(),
    rotation = new T.Quaternion()
  for (const { geo, lit, parts } of batches.get(root).values()) {
    for (const chunk of cells(geo, parts)) {
      const inst = new T.InstancedMesh(geo, mat('#ffffff', lit), chunk.length)
      inst.castShadow = inst.receiveShadow = !lit
      chunk.forEach((node, i) => {
        matrix.compose(node.position, rotation.setFromEuler(node.rotation), node.scale)
        inst.setMatrixAt(i, matrix.premultiply(node.root.matrixWorld))
        inst.setColorAt(i, node.color)
      })
      root.add(inst)
    }
  }
  // Keep live groups (signs, glow sprites and pending altars) in the scene tree.
  function release(group) {
    batches.delete(group)
    for (let i = group.children.length - 1; i >= 0; i--) {
      const child = group.children[i]
      if (!batches.has(child)) continue
      release(child)
      if (!child.children.length && !child.userData.pendingAltar) group.remove(child)
    }
  }
  release(root)
}
function clearBatch(root) {
  for (const child of root.children) if (child.isInstancedMesh) child.dispose()
  root.clear()
}
function sign(parent, text, w, y, z, ground = '#16342f') {
  const canvas = document.createElement('canvas')
  canvas.width = 512
  canvas.height = 148
  const c = canvas.getContext('2d')
  c.fillStyle = ground
  c.fillRect(0, 0, 512, 148)
  c.strokeStyle = '#d9ae64'
  c.lineWidth = 5
  c.strokeRect(6, 6, 500, 136)
  c.lineWidth = 1.8
  c.strokeRect(14, 14, 484, 120)
  c.fillStyle = '#ffdf9c'
  c.textAlign = 'center'
  c.textBaseline = 'middle'
  c.font = '600 82px "Songti SC",serif'
  c.fillText([...text].join(' '), 256, 77, 440)
  const map = new T.CanvasTexture(canvas)
  map.colorSpace = T.SRGBColorSpace
  const plate = new T.Mesh(new T.PlaneGeometry(w, w * 0.29), new T.MeshBasicMaterial({ map }))
  plate.position.set(0, y, z)
  parent.add(plate)
  plate.userData.sign = true
}
function lantern(g, x, y, z, r, c = '#ffb854') {
  part(g, post, '#54271d', x, y + r * 0.9, z, 0.028, r * 1.4, 0.028)
  part(g, globe, c, x, y, z, r, r * 1.14, r, true)
  for (let k = -2; k <= 2; k++)
    part(
      g,
      post,
      '#994531',
      x,
      y + k * r * 0.165,
      z,
      r * Math.sqrt(1 - (k * 0.29) ** 2) + 0.008,
      0.015,
      r * Math.sqrt(1 - (k * 0.29) ** 2) + 0.008,
    )
  for (const i of [-1, 1]) part(g, post, '#8e502b', x, y + i * r * 0.53, z, r * 0.5, r * 0.13, r * 0.5)
  part(g, post, '#d75a27', x, y - r * 0.88, z, r * 0.11, r * 0.6, r * 0.11)
}

// Each material is drawn in one batch per geometry for the static courtyard.
function profile(points, sides = 32) {
  return new T.LatheGeometry(
    points.map(([x, y]) => new T.Vector2(x, y)),
    sides,
  )
}
const bellForm = profile([
  [0, 0],
  [0.58, 0],
  [0.63, 0.065],
  [0.58, 0.12],
  [0.49, 0.22],
  [0.43, 0.91],
  [0.41, 1.03],
  [0.35, 1.11],
  [0.18, 1.19],
  [0.06, 1.31],
  [0, 1.31],
])
const vase = profile(
  [
    [0, 0],
    [0.28, 0],
    [0.29, 0.075],
    [0.18, 0.16],
    [0.38, 0.49],
    [0.34, 0.63],
    [0.13, 0.74],
    [0.12, 0.88],
    [0.22, 0.93],
    [0.2, 0.99],
    [0, 0.99],
  ],
  16,
)
const stone = profile(
  [
    [0, 0],
    [0.54, 0],
    [0.52, 0.1],
    [0.42, 0.15],
    [0.44, 0.24],
    [0.32, 0.28],
    [0.29, 0.51],
    [0.38, 0.58],
    [0.39, 0.68],
    [0, 0.7],
  ],
  8,
)
const stupa = profile(
  [
    [0, 0],
    [0.61, 0],
    [0.64, 0.08],
    [0.59, 0.19],
    [0.57, 0.36],
    [0.51, 0.63],
    [0.41, 0.78],
    [0.23, 0.94],
    [0.2, 1.16],
    [0.22, 1.25],
    [0.05, 1.29],
    [0, 1.78],
  ],
  16,
)
const petal = new T.OctahedronGeometry(0.53)
const pent = new T.CylinderGeometry(0.41, 0.57, 1, 8)
const leaf = new T.IcosahedronGeometry(0.51, 0)
const bud = new T.SphereGeometry(0.49, 9, 6)

function bar3(obj, start, end, r, color, lit = false) {
  const a = new T.Vector3(...start),
    b = new T.Vector3(...end)
  const delta = b.clone().sub(a),
    center = a.lerp(b, 0.5)
  const piece = part(obj, post, color, ...center.toArray(), r, delta.length(), r, lit)
  piece.rotation.setFromQuaternion(new T.Quaternion().setFromUnitVectors(new T.Vector3(0, 1, 0), delta.normalize()))
  return piece
}
function blossom(obj, x, y, z, s, c) {
  const flower = group(obj, x, y, z)
  for (let j = 0; j < 5; j++) {
    const a = j * 1.25664
    part(
      flower,
      bud,
      c,
      Math.cos(a) * s * 0.31,
      Math.sin(a) * s * 0.31,
      0,
      0.44 * s,
      0.61 * s,
      0.14 * s,
    ).rotation.z = a - Math.PI / 2
  }
  part(flower, bud, '#ffdc96', 0, 0, 0.055 * s, s * 0.24, s * 0.24, s * 0.23, true)
}
function pavilionCap(g, y, w, d, v) {
  const { style, gold, roof: c, pillar } = v
  if (style === 3) {
    // Stacked ridges with upward finials and narrow gold gables.
    for (let i = 0; i < 3; i++) {
      const b = w * (1 - i * 0.21),
        a = y + i * 0.64
      part(g, eave, c, 0, a + 0.43, 0, b, 0.9, d * (1 - i * 0.19))
      part(g, block, gold, 0, a + 0.03, 0, b, 0.093, d * (1 - i * 0.19))
      for (const dir of [-1, 1]) {
        const x = b * 0.48 * dir,
          z = d * 0.48 * (1 - i * 0.19)
        bar3(g, [x, a + 0.1, z], [x * 1.065, a + 0.63, z + 0.15], 0.09, gold)
        part(g, cone, gold, x * 1.086, a + 0.83, z + 0.15, 0.12, 0.68, 0.12).rotation.z = -dir * 0.28
      }
    }
    for (const dir of [-1, 1]) bar3(g, [dir * w * 0.29, y + 0.14, d * 0.51], [0, y + 2.18, d * 0.51], 0.105, gold)
    for (let j = 0; j < 9; j++) {
      const f = (j - 4) / 4
      part(
        g,
        block,
        pillar,
        f * w * 0.2,
        y + 0.47 + (1 - Math.abs(f)) * 0.43,
        d * 0.49,
        w * 0.051,
        0.54 + (1 - Math.abs(f)) * 0.9,
        0.15,
      )
      part(g, petal, gold, f * w * 0.2, y + 0.38 + (1 - Math.abs(f)) * 0.55, d * 0.524, 0.23, 0.39, 0.08)
    }
    part(g, stupa, gold, 0, y + 2, 0, 0.49, 0.87, 0.49)
  } else if (style === 5) {
    for (let j = 0; j < 5; j++) {
      const size = 1 - j * 0.135
      part(g, eave, pillar, 0, y + j * 0.61 + 0.34, 0, w * size, 0.77, d * size)
      part(g, block, c, 0, y + j * 0.61 + 0.08, 0, w * size, 0.15, d * size)
      for (let b = -3; b <= 3; b++) {
        const x = (b * w * size) / 7,
          z = d * size * 0.46
        part(g, pent, j % 2 ? '#b76642' : '#dd9862', x, y + 0.4 + j * 0.61, z, 0.47, 0.46, 0.37)
        part(g, bud, gold, x, y + 0.64 + j * 0.61, z, 0.26, 0.32, 0.25)
        part(g, petal, '#6d3b40', x, y + 0.41 + j * 0.61, z + 0.17, 0.18, 0.26, 0.08)
      }
    }
    part(g, globe, c, 0, y + 3.2, 0, w * 0.45, 0.82, d * 0.45)
    for (let i = -2; i <= 2; i++) part(g, stupa, gold, i * w * 0.073, y + 3.42, 0, 0.335, 0.415, 0.33)
  } else if (style === 6) {
    for (let j = 0; j < 4; j++) {
      const f = 1 - j * 0.125
      part(g, block, j % 2 ? c : pillar, 0, y + 0.17 + j * 0.31, 0, w * f, 0.36, d * f)
      part(g, block, '#393c40', 0, y + j * 0.31, 0, w * f + 0.13, 0.075, d * f + 0.13)
    }
    part(g, stupa, c, 0, y + 1.19, 0, w * 0.29, w * 0.23, w * 0.29)
    for (let i = 0; i < 8; i++) {
      const a = (i * Math.PI) / 4
      part(
        g,
        stupa,
        pillar,
        Math.sin(a) * w * 0.333,
        y + 0.6,
        Math.cos(a) * d * 0.333,
        w * 0.106,
        w * 0.107,
        w * 0.106,
      )
    }
    for (const j of [-1, 1])
      for (let i = 0; i < 6; i++)
        part(g, petal, '#bdae7a', j * w * (0.085 + i * 0.07), y + 0.19, d * 0.501, 0.26, 0.27, 0.05)
  } else {
    tiledRoof(g, y, w, d, v)
    if (style === 1) {
      for (let i = -1; i <= 1; i += 2) {
        const z = d * 0.407
        bar3(g, [i * w * 0.32, y + 0.1, z], [0, y + 1.43, z], 0.114, '#ecdac2')
        bar3(g, [i * 0.62, y + 1.2, 0], [-i * 0.37, y + 2, 0], 0.12, '#93785f')
      }
    }
    if (style === 4 || style === 0)
      for (const k of [-1, 1]) {
        for (let i = 0; i < 5; i++) {
          const x = k * w * (0.435 + i * 0.021)
          const yy = y + 1.48 + i * i * 0.039
          part(g, petal, i === 4 ? gold : c, x, yy, 0, 0.22, 0.32, 0.16).rotation.z = k * (1.2 - i * 0.18)
        }
      }
    if (style === 2)
      for (let k = 0; k < 21; k++) {
        const x = w * (k / 22 - 0.455)
        part(g, block, k % 2 ? '#2c736c' : '#5f9681', x, y - 0.18, d * 0.45, w * 0.044, 0.38, 0.33)
        part(g, petal, '#c94734', x, y - 0.19, d * 0.48, 0.22, 0.28, 0.09)
        part(g, bud, '#ffe89a', x, y - 0.19, d * 0.491, 0.079, 0.079, 0.04)
      }
  }
}
function altar(g, p, v, shrines) {
  const amber = '#ffd981',
    lacquer = ['#89261c', '#793326', '#912f2a', '#ad3a1c', '#8b2419', '#842b25', '#805337'][v.style]
  const role = figureFor(v.site ?? v.style * 3 + v.index, p.id).index
  const study = altarStudy(v, p.id, role)
  const center = group(g, 0, 1.348, -0.575)
  const pending = new AbortController()
  center.userData.pendingAltar = pending
  if(study?.pose){
    const [x,y,z,yaw,scale]=study.pose
    center.position.add(new T.Vector3(x,y,z))
    center.rotation.y=yaw*Math.PI/180
    center.scale.setScalar(scale)
  }
  const model = study?.model ?? study?.study ?? legacyFigures[role]
  const slot = (shrines[p.id] = { center, model })
  loadAltar(model, 'hall', pending.signal, study ? undefined : () => statue(role, v.style, v.index)).then(
    (mesh) => {
      delete center.userData.pendingAltar
      if (!mesh) return
      if (pending.signal.aborted) {
        mesh.geometry.dispose()
        return
      }
      if (!mesh.userData.edition) {
        mesh.geometry.computeBoundingBox()
        if (mesh.geometry.boundingBox.max.y > 2) mesh.scale.setScalar(0.925)
      }
      slot.normal = mesh
      mesh.visible = !slot.fine
      center.add(mesh)
    },
  )
  // Inlaid backboard, petal aureole and the sanctuary's pair of votive lights.
  const jade = ['#215249', '#384943', '#1b655d', '#a1371b', '#513439', '#564064', '#514339'][v.style]
  for (let i = -6; i <= 6; i++) {
    part(g, block, i % 2 ? '#702617' : lacquer, i * 0.496, 2.14, -1.764, 0.488, 3.18, 0.095)
    part(g, block, '#db9951', i * 0.496 - 0.244, 2.14, -1.69, 0.023, 3.2, 0.044)
  }
  if (study) {
    part(g, block, '#5a3724', 0, 1.354, -0.575, 1.97, 0.037, 1.301)
    part(g, block, '#bf8e4b', 0, 1.373, -0.575, 1.949, 0.012, 1.291)
    // Recessed timber niche leaves the original openwork and crown legible.
    sanctuaryLight(g)
    const panel = v.index === 1 ? '#23403b' : v.index === 2 ? '#53332a' : '#39292a'
    part(g, block, panel, 0, 2.4, -1.55, 2.73, 2.71, 0.085)
    for (const r of [1.13, 1.23, 1.317]) {
      part(g, block, amber, 0, 2.4 + r, -1.435, r * 2, 0.014, 0.024)
      for (const side of [-1, 1]) part(g, block, amber, r * side, 2.42, -1.435, 0.015, r * 2, 0.024)
    }
    for (const side of [-1, 1]) {
      for (let j = 0; j < 10; j++) {
        const y = 1.484 + j * 0.202
        part(g, block, '#94724a', side * 1.17, y, -1.39, 0.062, 0.062, 0.015).rotation.z = 0.7854
      }
      part(g, post, '#946530', side * 1.05, 2.341, -1.355, 0.093, 2.357, 0.098)
      for (const y of [1.445, 3.343, 3.402]) part(g, post, '#dcb56e', side * 1.05, y, -1.355, 0.158, 0.047, 0.158)
    }
    if (['jade', 'guan', 'wen', 'mazu', 'threePure'].includes(study.study))
      for (const r of [1.211, 1.36]) part(g, band, '#b18b50', 0, 2.726, -1.42, r, r, 0.236)
  } else if (role === 0 && v.style === 0) {
    part(g, block, '#61301c', 0, 2.45, -1.59, 2.55, 2.54, 0.078)
  } else {
    for (const [r, c, z] of [
      [2.42, '#e9ab57', -1.61],
      [2.345, jade, -1.56],
      [2.12, '#9b4421', -1.48],
      [1.97, '#dd8435', -1.43],
      [1.72, '#f5b449', -1.39],
    ])
      part(g, disk, c, 0, 2.437, z, r, 0.042, r, true).rotation.x = Math.PI / 2
    const rays = 24 + 4 * v.index
    for (let j = 0; j < rays; j++) {
      const a = (j / rays) * Math.PI * 2
      part(
        g,
        petal,
        j % 2 ? '#ffe592' : amber,
        Math.sin(a) * 0.947,
        2.437 + Math.cos(a) * 0.947,
        -1.321,
        0.117,
        0.328,
        0.029,
        true,
      ).rotation.z = -a
      part(g, bud, amber, Math.sin(a) * 1.12, 2.437 + Math.cos(a) * 1.12, -1.31, 0.043, 0.043, 0.037, true)
    }
    for (const r of [1.51, 1.727, 2.15, 2.46]) part(g, band, '#ffedac', 0, 2.437, -1.29, r, r, 0.66, true)
    for (const r of [0.87, 1.065]) part(g, band, '#fff5bc', 0, 2.964, -1.186, r, r, 0.45, true)
  }
  for (const side of [-1, 1]) {
    for (let layer = 0; layer < 4; layer++) {
      const x = 2.36 * side,
        y = 0.868 + 0.611 * layer
      part(g, block, jade, x, y, -1.257, 1.156, 0.59, 0.16)
      part(g, block, lacquer, x, y - 0.241, -1.147, 1.38, 0.095, 0.544)
      part(g, block, amber, x, y - 0.178, -0.867, 1.35, 0.025, 0.038)
      for (let j = -1; j <= 1; j++) {
        part(g, post, '#bc6a29', x + j * 0.342, y - 0.108, -1.03, 0.206, 0.104, 0.206)
        part(g, bud, '#ffe997', x + j * 0.342, y - 0.004, -1.03, 0.098, 0.17, 0.092, true)
      }
    }
    part(g, post, amber, side * 1.17, 3.471, 0.177, 0.022, 0.864, 0.022)
    lantern(g, side * 1.17, 3.135, 0.177, 0.322, '#ffdc88')
    part(g, block, '#bf863f', side * 1.33, 0.494, 1.303, 0.052, 0.014, 2.45)
    for (let i = 0; i < 4; i++)
      part(g, block, '#e9ac54', side * (0.43 + i * 0.279), 0.929, 0.221, 0.16, 0.16, 0.032).rotation.z =
        Math.PI / 4
  }
  part(g, block, lacquer, 0, 0.494, 1.607, 2.746, 0.019, 2.19)
  for (const x of [-1.25, -0.61, 0.61, 1.25]) part(g, block, '#ffc35f', x, 0.509, 1.607, 0.017, 0.011, 2.18)
  for (let j = -1; j <= 1; j++)
    part(g, band, '#f6b952', j * 1.13, 0.634, 1.4, 0.74, 0.74, 0.339).rotation.x = Math.PI / 2
  for (const y of [0.543, 0.626, 1.116, 1.201]) part(g, block, amber, 0, y, 0.226, 3.38, 0.028, 0.046)
  for (const j of [-1, 1]) {
    part(g, post, amber, 0.793 * j, 1.387, 0.12, 0.304, 0.075, 0.304)
    for (let n = 0; n < 3; n++)
      part(
        g,
        bud,
        n === 1 ? '#ef9340' : '#facc64',
        0.793 * j + 0.093 * (n - 1),
        1.473 + (n === 1 ? 0.069 : 0),
        0.11,
        0.158,
        0.137,
        0.151,
      )
  }
  // Leave a clear sightline above the worshipper. The full-size censer is in the forecourt.
  part(g, disk, '#813e26', 0, 1.373, 0.105, 0.53, 0.065, 0.53)
  part(g, disk, '#bd7f31', 0, 1.415, 0.105, 0.58, 0.035, 0.58)
  lotus(g, 0, 1.431, 0.105, 0.27)
  for (const side of [-1, 1]) {
    part(g, vase, v.style === 1 ? '#cfccb0' : '#44948b', 1.15 * side, 1.34, -0.52, 0.46, 0.47, 0.46)
    for (let k = -1; k <= 1; k++) {
      const x = 1.15 * side + 0.154 * k
      bar3(g, [1.15 * side, 1.67, -0.52], [x, 2.19 - 0.14 * Math.abs(k), -0.52], 0.026, '#386d53')
      blossom(g, x, 2.19 - 0.14 * Math.abs(k), -0.5, 0.21, k === 0 ? amber : '#ffe4e0')
    }
  }
}

function tiledRoof(g, y, w, d, v) {
  const { roof, pillar, gold, style } = v
  part(g, block, pillar, 0, y - 0.07, 0, w * 0.89, 0.3, d * 0.86)
  part(g, block, gold, 0, y + 0.035, 0, w * 0.98, 0.08, d * 0.97)
  const lift = style === 3 ? 1.65 : 1.18
  const length = w / 2
  const cls = style === 1 ? 0.18 : style === 3 ? 0.81 : 0.51
  for (const side of [-1, 1]) {
    const rows = w > 5 ? 29 : 11
    for (let j = 0; j < rows; j++) {
      const t = (j / (rows - 1)) * 2 - 1
      const x = length * t
      const edge = Math.pow(Math.abs(t), 4)
      const run = d * 0.5 * (1 - 0.28 * edge)
      const top = lift + edge * cls * 0.72
      for (let k = 0; k < 4; k++) {
        const a = k / 4,
          b = (k + 1) / 4
        const f = (u) => top * (1 - u) ** 1.48 + cls * edge * u * u
        const height = f(a) - f(b),
          z = run * (a + b) * 0.5
        const angle = side * Math.atan2(height, run / 4)
        const tile = part(
          g,
          block,
          roof,
          x,
          y + (f(a) + f(b)) / 2 + 0.18,
          z * side,
          (w / (rows - 1)) * 1.04,
          0.17,
          Math.hypot(run / 4, height) + 0.06,
        )
        tile.rotation.x = angle
        const rib = part(
          g,
          post,
          ['#446566', '#5a6069', '#46576a', '#eeb05d', '#a05043'][style],
          x,
          y + (f(a) + f(b)) / 2 + 0.28,
          z * side,
          0.065,
          Math.hypot(run / 4, height) + 0.06,
          0.065,
        )
        rib.rotation.x = angle + Math.PI / 2
      }
      part(g, globe, gold, x, y + 0.16 + cls * edge, side * run, 0.12, 0.11, 0.12)
    }
    part(g, block, gold, side * length * 0.93, y + lift + 0.5, 0, 0.15, 0.42, 0.16).rotation.z = side * -0.47
  }
  part(g, block, roof, 0, y + lift + 0.12, 0, w, 0.44, 0.38)
  part(g, block, gold, 0, y + lift + 0.36, 0, w, 0.08, 0.4)
}
function lotus(g, x, y, z, size) {
  const o = group(g, x, y, z)
  o.scale.setScalar(size)
  for (let j = 0; j < 2; j++)
    for (let i = 0; i < 9; i++) {
      const a = ((i + j / 2) * Math.PI * 2) / 9
      const pivot = group(o)
      pivot.rotation.y = a
      part(
        pivot,
        globe,
        j ? '#fff2b2' : '#ffb393',
        0,
        0.15 + j * 0.11,
        0.34 - j * 0.14,
        0.29,
        0.56,
        0.19,
        true,
      ).rotation.x = 1.02 - j * 0.44
    }
  part(o, globe, '#fff8c3', 0, 0.44, 0, 0.31, 0.36, 0.31, true)
}
function pavilion(root, p, v, shrines) {
  const g = group(root, p.x, 0, p.z)
  g.rotation.y = Math.atan2(-p.x, -p.z)
  const { gold, style } = v
  const pillar = style === 6 ? '#603521' : v.site === 22 ? '#893122' : v.pillar
  const main = p.id === 0
  // The lintel and front eave must clear the crown even when viewed from above the courtyard.
  const rise = main ? 0.47 : 0.32
  const canopy = group(g, 0, rise, 0)
  if (style === 4)
    for (const side of [-1, 1])
      for (let i = 0; i < 3; i++) {
        part(canopy, cone, gold, side * (3.76 + i * 0.13), 4.73 + 0.27 * i, 2.52, 0.16, 0.66, 0.18).rotation.z =
          -side * 0.5
      }
  if (style === 2)
    for (let i = 0; i < 18; i++)
      if (Math.abs(i * 0.4 - 3.4) > 1.16)
        part(
          canopy,
          block,
          i % 2 ? '#429c87' : '#eac064',
          i * 0.4 - 3.4,
          3.88,
          2.43,
          0.23,
          0.16,
          0.23,
        ).rotation.z = 0.785
  if (style === 5)
    for (let i = -3; i <= 3; i++) {
      part(canopy, globe, v.roof, i * 0.95, 4.45, 2.88, 0.56, 0.92, 0.68)
      part(canopy, cone, gold, i * 0.95, 5, 2.88, 0.13, 0.44, 0.13)
    }
  g.scale.setScalar(main ? 1.14 : 0.87)
  for (const side of [-1, 1]) {
    for (let j = 0; j < 5; j++) {
      const x = side * (1.88 + 0.418 * j)
      part(g, stone, '#7d7161', x, 0.38, 2.6, 0.28, 0.83, 0.28)
      part(g, post, pillar, x, 0.82, 2.6, 0.105, 0.93, 0.105)
      part(g, globe, gold, x, 1.32, 2.6, 0.17, 0.17, 0.17)
    }
    for (const y of [0.61, 1.13]) part(g, block, pillar, side * 2.73, y, 2.6, 1.79, 0.105, 0.119)
    part(g, block, pillar, 2.415 * side, 3.525 + rise / 2, 1.18, 1.46, rise + 0.13, 0.15)
    for (const y of [3.46, 3.57 + rise]) part(g, block, gold, 2.415 * side, y, 1.264, 1.425, 0.028, 0.04)
    const postX = 2.43 * side
    if (style === 0 && v.site === 22) {
      for (let k = 0; k < 3; k++) {
        part(g, block, '#362f42', postX, 2.1 + 0.047 * k, 1.08, 1.28, 0.021, 0.03)
        part(g, block, '#c09846', postX, 2.19 + 0.047 * k, 1.11, 0.34, 0.021, 0.03)
      }
      for (let i = 0; i < 8; i++) {
        const a = (i * Math.PI) / 4
        for (const r of [0.32, 0.39, 0.46]) {
          const element = part(
            g,
            block,
            '#884423',
            postX + 0.0 + Math.sin(a) * r,
            2.08 + Math.cos(a) * r,
            1.135,
            0.21,
            0.04,
            0.066,
          )
          element.rotation.z = -a
        }
      }
    }
    if (style === 1) {
      for (let j = 0; j < 9; j++) part(g, block, '#533226', postX + (j - 4) * 0.152, 2, 1.07, 0.03, 2.64, 0.044)
      for (let j = 0; j < 6; j++) part(g, block, '#62412b', postX, 1 + j * 0.34, 1.1, 1.45, 0.061, 0.04)
      part(g, block, '#31202a', postX, 1.16, 1.24, 1.34, 0.71, 0.08)
      part(g, band, '#e6b252', postX, 1.19, 1.3, 0.38, 0.38, 0.2)
    } else if (style === 2) {
      for (let k = 0; k < 4; k++) {
        const x = side * (1.86 + 0.362 * k)
        const y = 3.52 + 0.065 * (k % 2)
        part(g, block, '#185658', x, y, 2.42, 0.341, 0.363, 0.22)
        part(g, band, '#ea9e59', x, y, 2.55, 0.278, 0.278, 0.33)
        blossom(g, x, y, 2.59, 0.203, '#dae7b9')
      }
      for (let i = 0; i < 5; i++)
        part(g, block, '#247c69', postX + (i - 2) * 0.252, 1.94, 1.137, 0.036, 2.49, 0.062)
    } else if (style === 3) {
      for (let k = 0; k < 4; k++) {
        const x = side * (1.86 + k * 0.35)
        part(g, block, '#8e2422', x, 3.565, 2.45, 0.355, 0.33, 0.142)
        part(g, petal, '#f4bf45', x, 3.57, 2.56, 0.207, 0.301, 0.06)
      }
      for (let i = 0; i < 6; i++) {
        const x = side * (1.89 + i * 0.238)
        part(g, post, '#be8825', x, 1.7, 2.606, 0.049, 0.81, 0.049)
        part(g, cone, '#ffca44', x, 2.22, 2.606, 0.152, 0.27, 0.18)
      }
    } else if (style === 4) {
      for (const x of [1.99, 2.88]) {
        part(g, block, '#a13120', side * x, 2.212, 1.255, 0.215, 2.18, 0.08)
        for (let j = 0; j < 8; j++)
          part(g, petal, '#dab168', side * x, 1.35 + j * 0.241, 1.32, 0.122, 0.125, 0.036)
      }
      for (let j = 0; j < 4; j++) part(g, band, '#99422b', postX, 1.3 + j * 0.48, 1.12, 0.51, 0.51, 0.21)
    } else if (style === 5) {
      const x = side * 1.605
      for (const y of [0.69, 0.89, 3.18, 3.39]) {
        part(g, block, '#934a2f', x, y, 2.14, 0.534, 0.132, 0.602)
        part(g, block, '#eec381', x, y + 0.068, 2.14, 0.579, 0.037, 0.649)
      }
      for (let i = 0; i < 8; i++) {
        const a = (i / 8) * 1.43
        const from = [x * Math.cos(a), 2.57 + 0.96 * Math.sin(a), 2.16]
        const to = [x * Math.cos(a + 0.179), 2.57 + 0.96 * Math.sin(a + 0.179), 2.16]
        bar3(g, from, to, 0.178, '#a45935')
        bar3(g, [from[0], from[1] - 0.033, 2.27], [to[0], to[1] - 0.033, 2.27], 0.038, gold)
        part(g, petal, gold, from[0], from[1] + 0.105, 2.25, 0.124, 0.185, 0.064).rotation.z = side * (1.4 - a)
      }
    } else if (style === 6) {
      for (let k = 0; k < 13; k++) {
        part(g, block, k % 2 ? '#804428' : '#71341e', postX, 0.74 + 0.219 * k, 1.13, 1.43, 0.208, 0.092)
      }
      for (const x of [1.84, 3.03]) part(g, block, '#ad6b39', x * side, 2.04, 1.202, 0.066, 2.82, 0.12)
      for (let i = 0; i < 4; i++) {
        const y = 1.32 + i * 0.47
        part(g, block, '#58321f', postX, y, 1.206, 0.353, 0.353, 0.061).rotation.z = 0.785
        part(g, band, '#e2ae55', postX, y, 1.257, 0.263, 0.263, 0.31)
        blossom(g, postX, y, 1.281, 0.175, '#f1ca73')
      }
    }
    if (style === 0 || style === 4) {
      part(g, block, '#713934', side * 1.682, 2, 2.23, 0.206, 2.62, 0.045)
      for (let k = -3; k <= 3; k++) part(g, petal, gold, side * 1.682, 2 - 0.31 * k, 2.266, 0.139, 0.19, 0.02)
    }
    if (style === 1)
      for (let i = 2; i < 5; i++) {
        part(g, block, '#e7dfc6', side * (0.54 + i * 0.419), 3.227, 2.19, 0.4, 0.58, 0.05)
        part(g, band, v.roof, side * (0.54 + i * 0.419), 3.22, 2.231, 0.187, 0.187, 0.17)
      }
  }
  part(g, block, '#837263', 0, 0.16, 0, 7.4, 0.4, 5.4)
  for (let i = 0; i < 3; i++) part(g, block, '#cec5b8', 0, 0.065 + i * 0.11, 3.23 - i * 0.32, 3.95, 0.15, 0.5)
  part(g, block, '#c7956f', 0, 0.41, 0, 7.05, 0.13, 5.13)
  part(g, block, '#6f3323', 0, 2.15 + rise / 2, -1.95, 6.65, 3.55 + rise, 0.26)
  for (const side of [-1, 1]) {
    for (const zz of [-1.8, 0, 2.05])
      for (const xx of [1.68, 3.14]) {
        const x = side * xx
        const shaft = style >= 5 ? block : post
        const width = style >= 5 ? 0.35 : 0.28
        part(g, shaft, style === 3 ? '#fff2df' : pillar, x, 2.24 + rise / 2, zz, width, 3.75 + rise, width)
        if (style >= 5)
          for (const y of [0.6, 0.81, 3.22, 3.38])
            part(g, block, style === 5 ? '#a55b3c' : '#49484a', x, y, zz, 0.422, 0.107, 0.422)
        for (const y of [0.55, 3.47 + rise, 3.69 + rise]) part(g, post, gold, x, y, zz, 0.36, 0.12, 0.36)
        part(g, block, pillar, x, 3.88 + rise, zz, 0.65, 0.34, 0.62)
      }
    if (style === 3) {
      const x = 2.42 * side
      part(g, block, '#fff3de', x, 2.02, 0.78, 1.42, 2.94, 0.23)
      for (const trimX of [-0.59, 0.59]) part(g, block, '#e8ab39', x + trimX, 2.03, 0.923, 0.044, 2.71, 0.043)
      for (let k = -3; k <= 3; k++) {
        part(g, block, '#b63e29', x + k * 0.144, 2.06, 0.918, 0.124, 1.97, 0.086)
        for (let j = 0; j < 4; j++)
          part(g, petal, '#ffcd5c', x + k * 0.144, 1.32 + j * 0.47, 0.98, 0.098, 0.2, 0.04)
      }
      for (const y of [1.04, 3.08]) part(g, block, gold, x, y, 0.96, 1.1, 0.075, 0.082)
    } else if (style > 4) {
      for (let i = 0; i < 5; i++) {
        const x = side * 2.43
        part(g, block, style === 5 ? '#bb6a47' : '#605e5a', x, 0.82 + i * 0.6, 0.73, 1.34, 0.574, 0.39)
        for (let j = -1; j <= 1; j++)
          part(g, petal, i % 2 ? gold : v.roof, x + j * 0.361, 0.82 + i * 0.6, 0.961, 0.242, 0.395, 0.15)
      }
    } else {
      part(
        g,
        block,
        ['#ffe1ad', '#fff0c8', '#ffdfa0', '#ffdc8d', '#ffd197', '#fac590', '#e8c288'][style],
        side * 2.43,
        2,
        0.65,
        1.32,
        2.6,
        0.12,
        true,
      )
      for (let i = -2; i <= 2; i++) part(g, block, pillar, side * 2.43 + i * 0.27, 2, 0.73, 0.045, 2.75, 0.055)
      for (let i = 0; i <= 10; i++) part(g, block, pillar, side * 2.43, 0.72 + i * 0.26, 0.73, 1.41, 0.045, 0.055)
    }
    if (style === 5 || style === 6) {
      for (const x of [2.14, 2.77]) {
        part(g, post, gold, side * x, 3.15, 2.61, 0.019, 0.81, 0.019)
        part(g, skirt, '#b97b32', side * x, 2.76, 2.61, 0.302, 0.114, 0.302).rotation.x = Math.PI
        part(g, globe, '#ffe7a2', side * x, 2.88, 2.61, 0.088, 0.19, 0.088, true)
      }
    } else
      lantern(
        g,
        side * 2.48,
        2.9,
        2.61,
        style === 1 ? 0.519 : 0.61,
        ['#ffbc67', '#fff1cb', '#ff9161', '#fff3cb', '#ec6342'][style],
      )
    for (let i = 0; i < 4; i++) part(g, block, gold, side * (0.4 + i * 0.8), 3.78, 2.21, 0.49, 0.18, 0.36)
  }
  part(canopy, block, pillar, 0, 3.98, 2.1, 7.22, 0.53, 0.45)
  sign(
    canopy,
    p.title,
    p.title.length > 4 ? 2.6 : 2.08,
    3.856,
    style === 2 || style === 5 ? 3.28 : 2.925,
    [v.site === 22 ? '#452036' : '#153930', '#322127', '#1b4846', '#801c1c', '#652623', '#72341f', '#39281d'][
      style
    ],
  )
  pavilionCap(canopy, 4.2, 8.2, 6.4, v)
  if (main && [0, 2, 4].includes(style)) pavilionCap(canopy, 5.56, 5.84, 4.12, v)
  // Painted bracket stacks and coffered soffits change with each architectural family.
  const beam = ['#284b41', '#583323', '#226758', '#934025', '#643728', '#78452c', '#544136'][style]
  const leafGold = ['#e7bd72', '#cf8b49', '#dfae62', '#f3c551', '#e6c67c', '#eabb62', '#cead70'][style]
  for (const dir of [-1, 1])
    for (const offset of [1.68, 3.14]) {
      const x = dir * offset
      for (let j = 0; j < 3; j++) {
        part(
          canopy,
          block,
          j === 1 ? leafGold : beam,
          x,
          3.56 + 0.133 * j,
          2.157 + 0.121 * j,
          0.38 + 0.243 * j,
          0.104,
          0.362 + j * 0.093,
        )
        for (const s of [-1, 1])
          part(
            canopy,
            block,
            j === 1 ? beam : leafGold,
            x + s * (0.187 + 0.082 * j),
            3.617 + 0.126 * j,
            2.29 + 0.122 * j,
            0.155,
            0.094,
            0.133,
          ).rotation.z = s * 0.32
      }
      part(canopy, block, beam, x, 3.803, 1.849, 0.201, 0.152, 1.89)
      for (const y of [0.654, 0.711, 3.316 + rise]) part(g, post, '#bc9155', x, y, 2.05, 0.314, 0.031, 0.314)
    }
  for (let j = -3; j <= 3; j++) {
    const x = j * 0.862
    part(canopy, block, beam, x, 3.96, 0.11, 0.058, 0.086, 3.914)
    if (j % 2 === 0)
      for (let k = -1; k <= 1; k++) {
        part(canopy, block, leafGold, x, 3.905, k * 0.98, 0.119, 0.022, 0.119).rotation.y = Math.PI / 4
      }
  }
  for (let j = -2; j <= 2; j++) part(canopy, block, beam, 0, 3.943, 0.03 + 0.856 * j, 6.58, 0.092, 0.08)
  altar(g, p, v, shrines)
  part(g, block, '#742d20', 0, 0.83, -0.45, 3.3, 0.8, 1.27)
  for (let i = -1; i <= 1; i++) {
    const x = i * 1.049
    part(g, block, beam, x, 0.878, 0.226, 0.968, 0.417, 0.056)
    for (const s of [-1, 1]) {
      part(g, block, leafGold, x + 0.449 * s, 0.876, 0.267, 0.014, 0.36, 0.019)
      part(g, block, leafGold, x, 0.876 + 0.18 * s, 0.267, 0.914, 0.017, 0.019)
      part(g, block, leafGold, x + 0.277 * s, 0.878, 0.274, 0.104, 0.104, 0.016).rotation.z = 0.7854
    }
    for (let k = 0; k < 8; k++) {
      const theta = (k * Math.PI) / 4
      part(
        g,
        petal,
        leafGold,
        x + 0.099 * Math.sin(theta),
        0.875 + 0.077 * Math.cos(theta),
        0.274,
        0.083,
        0.132,
        0.033,
      ).rotation.z = -theta
    }
  }
  part(g, block, gold, 0, 1.28, -0.45, 3.55, 0.13, 1.36)

  for (const side of [-1, 1])
    for (const r of [1.42]) {
      part(g, post, '#dc4841', side * r, 1.59, 0.04, 0.1, 0.49, 0.1)
      part(g, globe, '#fff7ad', side * r, 1.9, 0.04, 0.1, 0.23, 0.1, true)
    }
  for (let j = -1; j < 2; j++) part(g, post, '#c45d43', j * 1.13, 0.56, 1.4, 0.84, 0.14, 0.84)
}
export function courtyard(scene, v, night, low, weather = 0) {
  let seed = v.style * 1583 + v.index * 373 + 91
  const rand = () => (seed = (seed * 16807) % 2147483647) / 2147483647
  const root = group(scene)
  beginBatch(root)
  const avenueLamps = [-9.7, -1.1, 7.5]
  const sky = night
      ? ['#132445', '#413761', '#272e57', '#283f6b', '#123452', '#553253', '#254356'][v.style]
      : '#669ecd',
    mist = night
      ? ['#736686', '#a77381', '#796f8f', '#bc7771', '#5f7789', '#af6760', '#787990'][v.style]
      : '#f6e8d6'
  scene.background = new T.Color(sky)
  scene.fog = new T.FogExp2(mist, night ? 0.016 : 0.012)
  const dome = new T.Mesh(
    new T.SphereGeometry(96, 40, 18),
    new T.ShaderMaterial({
      side: T.BackSide,
      depthWrite: false,
      uniforms: { hi: { value: new T.Color(sky) }, horizon: { value: new T.Color(mist) } },
      vertexShader:
        'varying float h;void main(){h=position.y/96.;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
      fragmentShader:
        'varying float h;uniform vec3 hi;uniform vec3 horizon;void main(){gl_FragColor=vec4(mix(horizon,hi,smoothstep(0.,.52,h)),1.);\n#include <colorspace_fragment>\n}',
    }),
  )
  root.add(dome)
  const light = new T.HemisphereLight(
    night ? '#e2e7ff' : '#fffaf3',
    night ? '#99798f' : '#d9d6d2',
    night ? 1.39 : 2.05,
  )
  root.add(light)
  const sun = new T.DirectionalLight(night ? '#cbe3ff' : '#ffe6c8', night ? 1.145 : 1.42)
  sun.position.set(-10, 26, 11)
  sun.castShadow = !low
  Object.assign(sun.shadow.camera, { left: -24, right: 24, top: 24, bottom: -24, near: 1, far: 70 })
  sun.shadow.mapSize.set(1536, 1536)
  sun.shadow.radius = 2.6
  sun.shadow.normalBias = 0.035
  sun.shadow.bias = -0.00033
  root.add(sun)
  if (night)
    for (const [x, z] of [
      [0, -12],
      [places[6].x, places[6].z],
      [places[7].x, places[7].z],
      [0, 2],
    ]) {
      const light = new T.PointLight('#ffa548', x === 0 ? 32 : 21, 11, 1.8)
      light.position.set(x, 3.15, z)
      root.add(light)
    }
  part(root, post, night ? '#335e59' : '#829c81', 0, -0.24, 0, 66, 0.4, 66)
  part(root, globe, '#ffefc1', -17, 13, -48, 5, 5, 5, true)
  for (let i = 0; i < 80; i++) {
    const a = rand() * Math.PI * 2
    const y = 9 + rand() * 23,
      r = 47 + rand() * 22
    part(root, bud, '#fff7c1', Math.cos(a) * r, y, Math.sin(a) * r, 0.08, 0.08, 0.08, true)
  }
  for (let i = 0; i < 72; i++) {
    const a = i * 0.51,
      r = 34 + rand() * 25
    part(
      root,
      oct,
      night ? '#374262' : '#699999',
      Math.sin(a) * r,
      1,
      Math.cos(a) * r,
      16 + rand() * 16,
      3 + rand() * 5,
      18,
    )
  }
  for (let i = 0; i < 48; i++) {
    const g = group(root)
    g.rotation.y = (Math.PI * 2 * i) / 48
    part(g, block, '#bcad96', 0, 0.85, 23, 3.12, 1.8, 0.3)
    part(g, block, v.roof, 0, 1.79, 23, 3.09, 0.22, 0.58)
    part(g, post, v.pillar, 1.5, 1, 23, 0.21, 2.06, 0.21)
  }
  const tile = night
    ? ['#716f7e', '#75737d', '#74727e', '#706f7e']
    : v.style === 5
      ? ['#d4b497', '#d8b79b', '#e0bea2', '#d8b694']
      : v.style === 6
        ? ['#a2a3a4', '#9ca2a6', '#a7a8aa', '#abaeaf']
        : ['#c4c1bb', '#cac6be', '#c9c6be', '#c7c4bf']
  const tracks = places.filter((p) => !p.hidden).map((p) => Math.atan2(p.z, p.x))
  const courtyardRadius = [5, 4, 6, 5, 4, 6, 5][v.style]
  const ringRadius = [10, 12, 9][v.index]

  for (let i = -20; i <= 20; i++)
    for (let j = -20; j <= 20; j++) {
      const r = Math.hypot(i, j)
      if (r > 21) continue
      const path =
        r < courtyardRadius ||
        (Math.abs(i) < 6.25 && j >= -14 && j < 7) ||
        Math.abs(r - ringRadius) < 1.45 ||
        tracks.some(
          (a) => Math.abs(Math.sin(a) * i - Math.cos(a) * j) < 1.29 && i * Math.cos(a) + j * Math.sin(a) > 0,
        )
      if (path || places.some((p) => !p.hidden && p.id < 6 && Math.hypot(p.x - i, p.z - j) < 4.6)) {
        part(root, block, tile[Math.floor(rand() * 4)], i, -0.067, j, 0.995, 0.12, 0.995)
      } else if (rand() < 0.18) {
        for (let k = 0; k < 4; k++)
          part(root, cone, '#537d55', i + rand() * 0.45, 0.06, j + rand() * 0.5, 0.09, 0.15 + rand() * 0.2, 0.09)
      }
    }
  function tree(x, z, scale, blossoms) {
    const t = group(root, x, 0, z)
    if (blossoms && v.style >= 3 && v.style !== 4 && z < -8) {
      for (let k = 0; k < 4; k++)
        part(t, post, '#645141', Math.sin(k) * 0.16, 1 + k, 0.0, 0.36 - k * 0.04, 2, 0.39 - k * 0.04)
      for (let j = 0; j < 15; j++) {
        const b = group(t, 0, 4.64, 0)
        b.rotation.y = j * 2.4
        for (let f = 0; f < 5; f++) {
          const h = f * 0.46
          part(
            b,
            leaf,
            j % 2 ? '#327764' : '#699a67',
            0.35 + h,
            Math.sin(h * 1.35) * 0.74 - 0.14 * (j % 5) * h,
            0,
            1.34,
            0.202,
            0.75 - f * 0.068,
          ).rotation.z = 0.71 - h * 0.75
        }
      }
      t.scale.setScalar(scale)
      return
    }
    t.scale.setScalar(scale)
    part(t, skirt, '#604130', 0.034, 1.131, 0.02, 0.394, 2.27, 0.38).rotation.z = -0.053
    part(t, skirt, '#714532', 0.023, 2.54, 0.075, 0.32, 1.762, 0.291).rotation.z = 0.134
    for (let i = 0; i < 5; i++) {
      const a = i * 1.257
      bar3(t, [0, 0.48, 0], [0.48 * Math.sin(a), 0.01, 0.45 * Math.cos(a)], 0.086, '#684636')
    }
    if (!blossoms && [3, 5, 6].includes(v.style) && x * x + z * z > 360) {
      for (let j = 0; j < 10; j++) {
        const b = group(t, 0, 3.05, 0)
        b.rotation.y = j * 2.4
        part(b, leaf, j % 2 ? '#296351' : '#478858', 0.93, Math.cos(j) * 0.33, 0, 2.62, 0.23, 0.74).rotation.z =
          0.34 - 0.112 * j
      }
      return
    }
    if (!blossoms && v.style <= 2) {
      for (let j = 0; j < 4; j++)
        part(
          t,
          cone,
          ['#173e39', '#24554b', '#32685a', '#498170'][j],
          0,
          2.55 + j * 0.98,
          0,
          3.56 - j * 0.63,
          2.26,
          3.56 - j * 0.63,
        )
      return
    }
    const palette = blossoms
      ? [
          [
            ['#65764d', '#8b9953', '#c8a969'],
            ['#ae323b', '#cc5133', '#ef9445'],
            ['#a9526d', '#e79191', '#f9bec4'],
            ['#789751', '#347957', '#eb973c'],
            ['#478855', '#a5b556', '#d28a46'],
            ['#cf5d39', '#f6ae4e', '#ad313b'],
            ['#337557', '#719950', '#5f8f67'],
          ][v.style],
          ['#c18ab0', '#fdc6be', '#e3a3b0'],
          ['#e8b655', '#eb9b4a', '#be672f'],
        ][v.index]
      : ['#286455', '#467a59', '#1c534d']
    for (let k = 0; k < 6; k++) {
      const a = k * 2.4,
        h = 2.3 + k * 0.32
      const b = group(t, 0, h - 0.56, 0)
      b.rotation.y = a
      part(b, post, '#725038', 0.57, 0.5, 0, 0.15, 1.73, 0.15).rotation.z = -0.94
      for (const side of [-1, 1]) {
        const x = 1.6 + rand() * 0.46,
          y = 0.93 + rand() * 0.58,
          z = side * 0.53
        bar3(b, [1, 0.87, 0], [x, y, z], 0.078, '#785039')
        for (let j = 0; j < (low ? 4 : 9); j++) {
          const d = Math.sqrt(rand()),
            offset = j * 2.39
          part(
            b,
            oct,
            palette[Math.floor(rand() * 3)],
            x + Math.sin(offset) * d * 0.81,
            y + 0.43 - d * 0.22,
            z + Math.cos(offset) * d * 0.83,
            0.87,
            0.55,
            0.84,
          ).rotation.z = 0.23 * Math.sin(offset)
        }
      }
    }
  }
  for (let i = 0; i < 39; i++) {
    const a = i * 2.4,
      r = 22.9 + rand() * 6
    tree(r * Math.sin(a), r * Math.cos(a), 0.68 + rand() * 0.95, i % 5 === 0)
  }
  for (const side of [-1, 1]) {
    tree(9.6 * side, -18.4, v.style >= 3 ? 1.13 : 0.88, true)
    tree(12 * side, -0.42, 0.83, false)
    tree(side * 6, 12, 1, true)
    for (const j of avenueLamps) {
      const x = side * 3.15
      const pos = group(root, x, 0, j)
      const baseColor = ['#746c65', '#918d85', '#817177', '#d8c3a7', '#7e5a50', '#bb7c54', '#565961'][v.style]
      if (v.style >= 5) {
        for (let k = 0; k < 3; k++)
          part(pos, block, baseColor, 0, 0.06 + 0.115 * k, 0, 0.77 - 0.14 * k, 0.12, 0.77 - 0.14 * k)
        part(pos, post, baseColor, 0, 0.53, 0, 0.27, 0.43, 0.27)
      } else part(pos, stone, baseColor, 0, 0, 0, 0.88, 1.25, 0.88)
      part(pos, block, '#453f3a', 0, 0.876, 0, 0.63, 0.095, 0.62)
      part(pos, post, '#ffe398', 0, 1.08, 0, 0.431, 0.428, 0.431, true)
      for (let k = 0; k < 6; k++)
        part(
          pos,
          post,
          '#574534',
          0.237 * Math.cos(k * 1.047),
          1.08,
          0.237 * Math.sin(k * 1.047),
          0.035,
          0.488,
          0.035,
        )
      part(
        pos,
        v.style === 3 || v.style === 5 ? stupa : eave,
        v.style === 3 ? v.gold : v.roof,
        0,
        1.39,
        0,
        0.75,
        v.style === 3 ? 0.32 : 0.215,
        0.75,
      )
      part(pos, post, '#bc904f', 0, 0.735, 0, 0.4, 0.046, 0.4)
      part(pos, disk, '#bc904f', 0, 0.235, 0, 0.5, 0.052, 0.5)
      part(pos, globe, v.gold, 0, 1.53, 0, 0.12, 0.214, 0.12)
    }
  }
  const shrines = []
  for (const p of places.slice(0, v.chapels?.length ?? 6)) if (!p.hidden) pavilion(root, p, v, shrines)
  const gate = new T.Group()
  beginBatch(gate)
  let bellPivot
  for (const i of [6, 9, 11, 12, 13]) {
    const p = places[i],
      g = group(i === 13 ? gate : root, p.x, 0, p.z)
    if (i !== 13) g.rotation.y = Math.atan2(-p.x, -p.z)
    for (const x of [-1.12, 1.12])
      for (const z of [-0.84, 0.84]) part(g, post, v.pillar, x, 1.49, z, 0.18, 3, 0.18)
    pavilionCap(g, 2.85, 3.3, 2.84, v)
    sign(g, p.title, 1.35, 2.64, 1.16)
    if (i === 13 && v.style === 1) {
      for (const s of [-1, 1]) {
        const x = s * 1.87
        part(g, block, '#79604b', x, 0.075, -0.28, 1.18, 0.154, 0.891)
        part(g, block, '#ae9163', x, 0.167, -0.28, 1.24, 0.034, 0.949)
        part(g, block, '#633628', x, 2.618, -0.22, 1.614, 0.139, 1.082)
        part(g, block, v.roof, x, 2.73, -0.22, 1.75, 0.135, 1.331)
        part(g, post, v.pillar, 2.555 * s, 1.302, -0.27, 0.136, 2.624, 0.136)
      }
    }
    if (i === 6) {
      bellPivot = group(g, 0, 2.58, 0)
      batches.delete(bellPivot)
      part(bellPivot, bellForm, '#975e32', 0, -1.44, 0, 1.14, 1.14, 1.14)
      part(bellPivot, post, '#50301a', 0, -0.85, 0, 0.09, 1.84, 0.09)
      part(bellPivot, globe, '#67452c', 0, -1.49, 0, 0.28, 0.28, 0.28)
      for (const y of [1.27, 1.41, 2.29])
        part(bellPivot, post, v.gold, 0, y - 2.58, 0, y > 2 ? 0.97 : 1.25, 0.07, y > 2 ? 0.97 : 1.25)
    } else if (i !== 13) {
      part(g, block, '#914e30', 0, 0.5, 0, 1.85, 1, 1.1)
      for (let n = 0; n < 5; n++)
        part(
          g,
          i === 9 ? post : block,
          i === 9 ? '#f2dcbe' : v.roof,
          -0.6 + n * 0.3,
          1.09,
          0,
          0.22,
          0.2,
          i === 9 ? 0.22 : 0.65,
        )
    }
  }
  const wish = places[7],
    pool = places[8],
    tower = places[10],
    lamp = places[14],
    burner = places[15]
  const prayerTree = group(root, wish.x, 0, wish.z)
  // Timber tags are scenery. Saved wishes and lanterns are rendered separately below.
  const spring = [0, 1, 2].includes(v.style)
  const blossomPalette = spring
    ? ['#df9296', '#f3bdb5', '#ffe4cd', '#fff1d4']
    : ['#46745d', '#819e65', '#bed08d', '#e2d98a']
  const branchWood = '#674435'
  for (let side = 0; side < 7; side++) {
    const a = side * 2.4
    bar3(prayerTree, [0, 0.32, 0], [0.38 * Math.cos(a), 0, 0.38 * Math.sin(a)], 0.165, branchWood)
  }
  bar3(prayerTree, [0, 0, 0], [-0.13, 1.4, 0.05], 0.31, branchWood)
  bar3(prayerTree, [-0.13, 1.35, 0.05], [0.11, 2.2, 0], 0.26, branchWood)
  for (let j = 0; j < 11; j++) {
    const b = group(prayerTree, 0, 1.53 + (j % 4) * 0.2, 0)
    b.rotation.y = j * 2.398
    const height = 1.05 + (j % 4) * 0.18
    const span = j % 2 === 0 ? 1.83 : 1.47
    bar3(b, [0, 0, 0], [span * 0.53, height * 0.71, -0.1], 0.135, branchWood)
    for (const dir of [-1, 1]) {
      const x = span + dir * 0.19,
        y = height + dir * 0.25
      bar3(b, [span * 0.53, height * 0.71, -0.1], [x, y, dir * 0.38], 0.075, branchWood)
      bar3(b, [x, y, dir * 0.38], [x + 0.24, y + 0.54, dir * 0.42], 0.042, branchWood)
      for (let i = 0; i < (low ? 7 : 15); i++) {
        const a = i * 2.4,
          r = Math.sqrt(rand()) * 0.74
        const h = 0.23 + rand() * 0.45 - 0.23 * r
        const c = blossomPalette[Math.floor(rand() * 3) + (i % 4 === 0 ? 1 : 0)]
        part(b, oct, c, x + r * Math.cos(a), y + h, dir * 0.43 + r * Math.sin(a), 0.48 + rand() * 0.21, 0.39, 0.56)
        if (!low && i % 4 === 0)
          blossom(b, x + r * Math.cos(a), y + h, dir * 0.43 + r * Math.sin(a) + 0.24, 0.187, '#fceed7')
      }
      const tag = group(b, x, y, dir * 0.38)
      tag.rotation.y = rand() - 0.5
      const drop = 0.38 + rand() * 0.46
      part(tag, post, '#91602e', 0, -drop / 2, 0, 0.018, drop, 0.018)
      part(tag, block, (j + dir) % 3 ? '#c04835' : '#e6b963', 0, -drop, 0, 0.15, 0.37, 0.034)
      part(tag, block, '#ffda7b', 0, -drop + 0.073, 0.021, 0.055, 0.055, 0.012, true).rotation.z = Math.PI / 4
      part(tag, block, '#ffcb76', 0, -drop - 0.072, 0.02, 0.012, 0.116, 0.009)
    }
  }
  part(prayerTree, post, '#aa9180', 0, 0.077, 0, 2.02, 0.17, 2.02)
  part(prayerTree, disk, '#6f885e', 0, 0.168, 0, 1.84, 0.022, 1.84)
  part(root, disk, night ? '#276173' : '#4b9c9f', pool.x, 0.017, pool.z, 6, 0.065, 6)
  for (let i = 0; i < 36; i++) {
    const a = (i / 36) * Math.PI * 2
    part(root, oct, '#888885', pool.x + Math.sin(a) * 3, 0.11, pool.z + Math.cos(a) * 3, 0.71, 0.43, 0.68)
    if (i % 4 === 0) {
      const x = pool.x + Math.sin(a) * 2,
        z = pool.z + Math.cos(a) * 2
      part(root, post, '#227d63', x, 0.075, z, 0.69, 0.04, 0.69)
      lotus(root, x, 0.11, z, 0.31)
    }
  }
  for (let i = 0; i < 5; i++) {
    const s = 1.85 - i * 0.19
    part(root, post, '#b3a582', tower.x, 0.54 + i * 0.95, tower.z, s * 0.72, 0.93, s * 0.72)
    part(root, cone, v.roof, tower.x, 1.16 + i * 0.95, tower.z, s * 1.32, 0.75, s * 1.32)
    part(root, post, v.gold, tower.x, 0.87 + i * 0.95, tower.z, s * 1.3, 0.08, s * 1.3)
  }
  part(root, stone, '#905f45', lamp.x, 0, lamp.z, 1, 1.17, 1)
  lotus(root, lamp.x, 0.78, lamp.z, 0.82)
  for (const side of [-1, 1]) {
    for (let i = 0; i < 12; i++) {
      const x = side * (4.2 + rand() * 1.6),
        z = -10.85 - rand() * 3.1
      const h = 1.8 + rand() * 2.4
      if (v.style === 4 || v.index === 1) {
        part(root, post, '#668645', x, h / 2, z, 0.073, h, 0.073)
        for (let a = 1; a < h; a += 0.576) {
          part(root, post, '#afaa68', x, a, z, 0.094, 0.057, 0.094)
          part(root, leaf, '#68995d', x + side * 0.15, a + 0.12, z, 0.54, 0.088, 0.18).rotation.z = side * 0.46
        }
      } else {
        part(root, oct, '#436c50', x, 0.28, z, 0.84, 0.74, 0.76)
        if (!low) blossom(root, x, 0.55, z + 0.29, 0.31, i % 2 ? '#faccc7' : '#fff0a5')
      }
    }
  }
  for (let j = 0; j < 24; j++) {
    const a = (2 * Math.PI * j) / 24
    const x = 18.15 * Math.sin(a),
      z = 18.15 * Math.cos(a)
    if (places.some((p) => Math.hypot(p.x - x, p.z - z) < 5)) continue
    const g = group(root, x, 0, z)
    for (let k = 0; k < 6; k++)
      part(
        g,
        oct,
        ['#4b696a', '#8c8275', '#849787'][v.index],
        rand() * 2 - 0.95,
        0.22,
        rand() - 0.5,
        1,
        rand() * 1.6 + 0.58,
        1,
      )
    part(g, v.style === 6 ? stupa : stone, v.pillar, 0, 0.55, 0, 1, 1.46, 1)
  }
  // Bronze censer beside the processional path.
  const vessel = group(root, burner.x, 0, burner.z)
  part(vessel, block, '#aa967b', 0, 0.105, 0, 1.88, 0.21, 1.58)
  part(vessel, block, '#dbc9a3', 0, 0.244, 0, 1.69, 0.08, 1.45)
  for (let j = 0; j < 3; j++) {
    const a = (j * Math.PI * 2) / 3
    part(vessel, post, '#684535', 0.38 * Math.sin(a), 0.556, 0.38 * Math.cos(a), 0.142, 0.58, 0.142)
  }
  part(vessel, globe, '#684735', 0, 1.002, 0, 1.48, 0.768, 1.48)
  part(vessel, disk, '#86603b', 0, 1.149, 0, 1.56, 0.319, 1.56)
  for (const [y, r] of [
    [0.812, 1.265],
    [1.012, 1.598],
    [1.239, 1.711],
    [1.328, 1.707],
  ])
    part(vessel, band, '#cea85b', 0, y, 0, r, r, 1.12).rotation.x = Math.PI / 2
  part(vessel, disk, '#d1b796', 0, 1.318, 0, 1.532, 0.018, 1.532)
  for (const sign of [-1, 1]) {
    part(vessel, band, '#91683d', sign * 0.91, 1.212, 0, 0.49, 0.61, 1.42)
    part(vessel, post, '#cca76a', sign * 0.784, 1.091, 0, 0.103, 0.282, 0.103).rotation.z = Math.PI / 2
  }
  for (let i = 0; i < 12; i++) {
    const a = (i * Math.PI) / 6
    part(vessel, oct, '#ddb85f', 0.781 * Math.sin(a), 1.119, 0.781 * Math.cos(a), 0.074, 0.117, 0.074)
  }
  stoneWalk(root, places[0].z + 3.91, night, v.style)
  finishBatch(root)
  // The entrance can be between the orbit camera and the visitor. Keep its geometry switchable.
  finishBatch(gate)
  const gateBounds = new T.Box3().setFromObject(gate)
  gateBounds.max.y += 1.35
  const intersection = new T.Vector3()
  root.add(gate)
  const gallery = group(root),
    display = group(root)
  let bellStart = -Infinity
  const circles = Array.from({ length: 5 }, (_, j) => {
    const c = part(
      root,
      band,
      '#90c9bd',
      pool.x + 1.45 * Math.sin(j * 2.399),
      0.094,
      pool.z + 1.32 * Math.cos(j * 2.399),
      0.75,
      0.75,
      0.23,
      true,
    )
    c.rotation.x = Math.PI / 2
    return c
  })
  const aura = new T.Group()
  root.add(aura)
  const glowCanvas = document.createElement('canvas')
  glowCanvas.width = glowCanvas.height = 96
  const ctx = glowCanvas.getContext('2d')
  const glow = ctx.createRadialGradient(48, 48, 0, 48, 48, 48)
  glow.addColorStop(0, 'rgba(255,229,158,.84)')
  glow.addColorStop(0.26, 'rgba(255,196,92,.38)')
  glow.addColorStop(1, 'rgba(255,153,47,0)')
  ctx.fillStyle = glow
  ctx.fillRect(0, 0, 96, 96)
  const auraMap = new T.CanvasTexture(glowCanvas)
  const flame = new T.SpriteMaterial({
    map: auraMap,
    blending: T.AdditiveBlending,
    transparent: true,
    opacity: night ? 0.58 : 0.39,
    depthWrite: false,
  })
  for (const side of [-1, 1]) {
    for (const j of avenueLamps) {
      const a = new T.Sprite(flame)
      a.position.set(side * 3.15, 1.06, j)
      a.scale.setScalar(2.18)
      aura.add(a)
    }
    const a = new T.Sprite(flame)
    a.position.set(side * 2.77, 3.29, places[0].z + 3.25)
    a.scale.setScalar(2)
    aura.add(a)
  }
  for (const p of places.slice(0, v.chapels?.length ?? 6)) {
    if(p.hidden) continue
    const a = new T.Sprite(flame)
    const scale = p.id === 0 ? 1.14 : 0.87
    const r = Math.hypot(p.x, p.z)
    a.position.set(p.x * (1 + (1.18 * scale) / r), 2.68 * scale, p.z * (1 + (1.18 * scale) / r))
    a.scale.setScalar(2.4 * scale)
    aura.add(a)
  }
  for (const p of places.slice(0, v.chapels?.length ?? 6)) {
    if(p.hidden) continue
    const angle = Math.atan2(-p.x, -p.z),
      scale = p.id === 0 ? 1.14 : 0.87
    for (const side of [-1, 1]) {
      const a = new T.Sprite(flame)
      const x = 1.42 * scale * side,
        z = 0.13 * scale
      a.position.set(
        p.x + Math.cos(angle) * x + Math.sin(angle) * z,
        1.9 * scale,
        p.z + Math.cos(angle) * z - Math.sin(angle) * x,
      )
      a.scale.setScalar(0.87 * scale)
      aura.add(a)
    }
  }
  const halo = new T.Sprite(flame)
  root.add(halo)
  halo.scale.setScalar(1.82)
  halo.visible = false
  const fire = new T.BufferGeometry()
  const pointData = new Float32Array(3 * (low ? 100 : 360))
  for (let i = 0; i < pointData.length; i += 3) {
    pointData[i] = rand() * 40 - 20
    pointData[i + 1] = rand() * 8
    pointData[i + 2] = rand() * 40 - 20
  }
  fire.setAttribute('position', new T.BufferAttribute(pointData, 3))
  const motes = new T.Points(
    fire,
    new T.PointsMaterial({ color: '#ffe1a1', size: 0.057, transparent: true, opacity: 0.8 }),
  )
  root.add(motes)
  const lanternFestival = group(root)
  lanternFestival.visible = false
  const lights = group(root)
  let lightLayout
  const drops = new T.BufferGeometry()
  const dropPos = new Float32Array(weather ? (low ? 1250 : 3500) * 6 : 0)
  const dropLen = weather === 1 ? 0.27 : 0.044
  for (let i = 0; i < dropPos.length; i += 6) {
    dropPos[i] = dropPos[i + 3] = rand() * 43 - 21.5
    dropPos[i + 1] = rand() * 16
    dropPos[i + 4] = dropPos[i + 1] + dropLen
    dropPos[i + 2] = dropPos[i + 5] = rand() * 43 - 21.5
  }
  drops.setAttribute('position', new T.BufferAttribute(dropPos, 3))
  const rain = new T.LineSegments(
    drops,
    new T.LineBasicMaterial({ color: '#e8f9ff', opacity: weather === 1 ? 0.34 : 0.91, transparent: true }),
  )
  if (weather) root.add(rain)
  let previous = 0
  const sticks = group(root, burner.x, 1.318, burner.z)
  const incenseSticks = Array.from({ length: 18 }, (_, i) => {
    const angle = i * 2.4,
      radius = 0.088 * Math.sqrt(i)
    const stick = group(sticks, radius * Math.sin(angle), 0, radius * Math.cos(angle))
    stick.rotation.z = Math.sin(angle) * 0.088
    const h = 0.61 + 0.082 * Math.sin(i * 1.34)
    part(stick, post, '#a83e25', 0, h / 2, 0, 0.023, h, 0.023)
    part(stick, globe, '#ff982c', 0, h, 0, 0.043, 0.061, 0.043, true)
    stick.visible = false
    return stick
  })
  // Two strands share the rising column, thinning and drifting as they cool.
  const vapor = new T.ShaderMaterial({
    transparent: true,
    depthWrite: false,
    side: T.DoubleSide,
    forceSinglePass: true,
    uniforms: { time: { value: 0 } },
    vertexShader: `
      varying vec2 st;
      void main(){
        st=uv;
        vec4 p=modelViewMatrix*vec4(0.,position.y,0.,1.);
        p.x+=position.x;
        gl_Position=projectionMatrix*p;
      }`,
    fragmentShader: `
      varying vec2 st;
      uniform float time;
      void main(){
        float h=st.y;
        float theta=10.*h-1.5*time;
        float sway=h*(.194*sin(theta)+.1*cos(h*21.-time*2.1)+.24);
        float w=.009+.088*h*h+.014*h;
        float x=st.x-.5-sway*.63;
        float d=x/w;
        float veil=(x+.041*h*sin(2.*theta))/w;
        float plume=(.50*exp(-d*d)+.21*exp(-veil*veil*.19))*(1.-smoothstep(.07,1.,h));
        gl_FragColor=vec4(.985,.963,.906,plume);
      }`,
  })
  const smoke = new T.Mesh(new T.PlaneGeometry(1.48, 2.25).translate(0, 1.125, 0), vapor)
  smoke.position.set(burner.x, 1.927, burner.z)
  root.add(smoke)
  const marked = new Map()
  const blessing = new T.Sprite(flame)
  root.add(blessing)
  blessing.visible = false
  let smokeUntil = 0,
    glowStart = -Infinity
  let closeHall
  return {
    approach(id) {
      if (low || closeHall === id) return
      const old = shrines[closeHall]
      if (old) {
        old.center.userData.detailRequest?.abort()
        old.fine?.removeFromParent()
        old.fine?.geometry.dispose()
        old.fine = null
        if (old.normal) old.normal.visible = true
      }
      closeHall = id
      const slot = shrines[id]
      if (!slot) return
      const request = new AbortController()
      slot.center.userData.detailRequest = request
      loadAltar(slot.model, 'detail', request.signal, () => null).then((fine) => {
        if (!fine) return
        if (request.signal.aborted) {
          fine.geometry.dispose()
          return
        }
        placeOnAltar(fine)
        if (slot.normal) slot.normal.visible = false
        slot.fine = fine
        slot.center.add(fine)
      })
    },
    ring(silent = false) {
      bellStart = silent ? -Infinity : performance.now() / 1000
    },
    pickOffering(ray) {
      const first = ray.intersectObjects(display.children, true)[0]
      if (!first) return
      let obj = first.object
      while (obj.parent && obj.parent !== display) obj = obj.parent
      return obj.userData.dedication
    },
    focusOffering(key) {
      const target = marked.get(key)
      if (!target) return
      blessing.position.copy(target)
      glowStart = performance.now()
      blessing.visible = true
    },
    offerings(orders) {
      marked.clear()
      blessing.visible = false
      display.traverse((node) => {
        if (node.userData.sign) {
          node.material.map.dispose()
          node.material.dispose()
          node.geometry.dispose()
        }
      })
      display.clear()
      const placed = new Map()
      let incenseIndex = 0
      for (const item of orders) {
        if (item.category === 'incense') {
          if (incenseIndex >= 18) continue
          const a = incenseIndex++ * 2.4
          const stem = group(display, burner.x + 0.51 * Math.sin(a), 1.32, burner.z + 0.51 * Math.cos(a))
          stem.userData.dedication = item.orderNo
          part(stem, post, '#ab3620', 0, 0.529, 0, 0.048, 1.058, 0.048)
          for (const height of [0.25, 0.79, 0.93]) part(stem, post, '#f8cd65', 0, height, 0, 0.052, 0.049, 0.052)
          const plume = new T.Mesh(smoke.geometry, vapor)
          marked.set(item.orderNo, stem.position.clone().add(new T.Vector3(0, 1.06, 0)))
          plume.position.y = 1.06
          stem.add(plume)
          part(stem, globe, '#ffac3b', 0, 1.06, 0, 0.062, 0.092, 0.062, true)
          continue
        }
        if (!['offering', 'memory', 'lamp'].includes(item.category)) continue
        const hall = places[item.hall]
        if (!hall) continue
        const index = placed.get(item.hall) || 0
        if (index >= 6) continue
        placed.set(item.hall, index + 1)
        const angle = Math.atan2(-hall.x, -hall.z)
        // Reserve the central axis for the visitor and keep offerings clear of the face.
        const scale = hall.id === 0 ? 1.14 : 0.87
        const offset = (index % 2 === 0 ? -1 : 1) * (0.88 + 0.455 * (Math.floor(index / 2) % 2)) * scale
        const forward = (index < 4 ? 0.57 : 1.04) * scale
        const shelf = group(
          display,
          hall.x + Math.sin(angle) * forward + Math.cos(angle) * offset,
          (index < 4 ? 1.14 : 0.91) * scale,
          hall.z + Math.cos(angle) * forward - Math.sin(angle) * offset,
        )
        shelf.scale.setScalar(scale)
        shelf.rotation.y = angle
        shelf.userData.dedication = item.orderNo
        const tribute = item.category === 'memory' ? item.details?.name : item.details?.by
        if (tribute) {
          const letters = [...tribute.trim()]
          sign(
            shelf,
            letters.length > 6 ? letters.slice(0, 5).join('') + '…' : letters.join(''),
            0.42,
            -0.151,
            0.196,
            '#4a2418',
          )
        }
        marked.set(item.orderNo, shelf.position.clone().add(new T.Vector3(0, 0.26 * scale, 0)))
        const height = index < 4 ? 0.66 : 0.43
        part(shelf, post, '#7c3526', 0, -height / 2, 0, 0.132, height, 0.132)
        part(shelf, disk, '#79362a', 0, -height + 0.03, 0, 0.342, 0.052, 0.342)
        part(shelf, disk, '#d8a443', 0, -0.031, 0, 0.446, 0.055, 0.446)
        part(shelf, disk, '#722b1e', 0, 0, 0, 0.436, 0.045, 0.436)
        if (item.category === 'lamp') {
          part(shelf, post, '#e3b350', 0, 0.109, 0, 0.089, 0.213, 0.089)
          lotus(shelf, 0, 0.235, 0, 0.36)
          part(shelf, globe, '#fff6ad', 0, 0.471, 0, 0.064, 0.167, 0.064, true)
          const aura = new T.Sprite(flame)
          aura.position.y = 0.448
          aura.scale.setScalar(0.96)
          shelf.add(aura)
        } else if (item.category === 'memory') {
          part(shelf, block, '#6e3327', 0, 0.29, 0, 0.26, 0.53, 0.09)
          part(shelf, block, '#f3cd79', 0, 0.29, 0.049, 0.115, 0.39, 0.01, true)
        } else if (item.sku === 'flowers') {
          part(shelf, vase, '#14635c', 0, 0, 0, 0.236, 0.267, 0.237)
          for (let j = -1; j <= 1; j++) {
            bar3(shelf, [0, 0.16, 0], [j * 0.13, 0.412 - 0.05 * Math.abs(j), 0], 0.014, '#488152')
            blossom(shelf, j * 0.132, 0.448 - 0.065 * Math.abs(j), 0, 0.169, j ? '#ffe0ba' : '#ffa3a7')
          }
        } else if (item.sku === 'fruit') {
          for (let i = 0; i < 3; i++)
            part(
              shelf,
              globe,
              i === 2 ? '#eaa53b' : '#c54c3c',
              Math.sin(i * 2.1) * 0.095,
              0.12,
              Math.cos(i * 2.1) * 0.095,
              0.18,
              0.18,
              0.18,
            )
        } else {
          part(shelf, post, '#80aaa4', 0, 0.095, 0, 0.24, 0.15, 0.24)
          part(shelf, disk, '#64462f', 0, 0.17, 0, 0.2, 0.012, 0.2)
        }
      }
    },
    festival(live) {
      lanternFestival.visible = live
      if (!live || lanternFestival.children.length) return
      beginBatch(lanternFestival)
      for (let i = 0; i < 10; i++) {
        const a = (i * Math.PI) / 5
        lotus(lanternFestival, lamp.x + 1.54 * Math.cos(a), 0.2, lamp.z + 1.54 * Math.sin(a), 0.42)
      }
      finishBatch(lanternFestival)
    },
    lightRecords(records, selected) {
      clearBatch(gallery)
      beginBatch(gallery)
      halo.visible = false
      const show = records.slice(0, 40)
      const focus = records.find((e) => e.id === selected)
      if (focus && !show.includes(focus)) show.push(focus)
      for (const e of show) {
        const p = places[e.spot],
          x = p.x + e.dx,
          z = p.z + e.dz
        if (e.spot === 7) {
          lantern(
            gallery,
            x,
            e.y,
            z,
            e.gold ? 0.56 : 0.399,
            e.gold ? '#ffda58' : e.finished ? '#fff9ea' : colors[e.color]?.[1] || '#ff984d',
          )
          if (e.id === selected) {
            const badge = group(gallery, x, e.y, z)
            badge.rotation.y = Math.atan2(e.dx, e.dz)
            part(
              badge,
              block,
              e.finished ? '#608d77' : '#af3824',
              0,
              0,
              0.214,
              0.135,
              0.135,
              0.02,
              true,
            ).rotation.z = Math.PI / 4
            for (let i = 0; i < 6; i++)
              part(
                badge,
                bud,
                '#ffe5ae',
                0.028 * Math.sin(i * 1.047),
                0.028 * Math.cos(i * 1.047),
                0.23,
                0.026,
                0.026,
                0.012,
                true,
              )
          }
          part(gallery, post, '#b79664', x, (3.27 + e.y) * 0.5, z, 0.012, 3.27 - e.y, 0.012)
          if (e.finished) lotus(gallery, x, e.y - 0.586, z, 0.58)
        } else lotus(gallery, x, e.y, z, 0.43)
        if (e.id === selected) {
          halo.position.set(x, e.y + (e.spot === 7 ? 0 : 0.19), z)
          halo.visible = true
        }
      }
      finishBatch(gallery)
    },
    incense(count, light = true) {
      incenseSticks.forEach((stick, i) => (stick.visible = i < count))
      if (light) smokeUntil = performance.now() + 14000
    },
    update(t, viewRay, radius) {
      gate.visible =
        !viewRay.intersectBox(gateBounds, intersection) || viewRay.origin.distanceTo(intersection) > radius
      if (blessing.visible) {
        const age = (performance.now() - glowStart) / 1000
        blessing.visible = age < 3.45
        blessing.scale.setScalar((1.12 + 0.55 * Math.sin(t * 3)) * Math.min(1, Math.max(0, 3.45 - age)))
      }
      const bellAge = performance.now() / 1000 - bellStart
      bellPivot.rotation.z = bellAge < 5 ? 0.19 * Math.exp(-bellAge * 0.85) * Math.sin(10 * bellAge) : 0
      if (halo.visible) {
        halo.scale.setScalar(1.83 + 0.21 * Math.sin(t * 2.2))
      }
      circles.forEach((o, i) => {
        const r = 0.75 + 0.32 * Math.sin(1.35 * t + i * 2)
        o.scale.set(r, r, 0.19)
      })
      flame.opacity = (night ? 0.64 : 0.52) + Math.sin(t * 2.7) * 0.037
      if (weather && t !== previous) {
        const dy = T.MathUtils.clamp(t - previous, 0, 0.1) * (weather === 1 ? 8.2 : 1.9)
        previous = t
        for (let i = 1; i < dropPos.length; i += 6) {
          dropPos[i] = (dropPos[i] - dy + 16) % 16
          dropPos[i + 3] = dropPos[i] + dropLen
        }
        drops.attributes.position.needsUpdate = true
        rain.position.x = Math.sin(t * 0.5) * 0.7
      }
      smoke.visible = performance.now() < smokeUntil
      vapor.uniforms.time.value = t
      motes.rotation.y = t * 0.014
      motes.position.y = 0.31 * Math.sin(t * 0.78)
    },
    items(n, tiles, wishes = 0, hallLamps = []) {
      const tags = Math.min(16, wishes),
        floating = Math.min(24, n - hallLamps.length),
        placed = Math.min(12, tiles)
      const perHall = []
      for (const { hall } of hallLamps) perHall[hall] = Math.min(20, (perHall[hall] || 0) + 1)
      const next = [tags, floating, placed, ...perHall].join('/')
      if (next === lightLayout) return
      lightLayout = next
      clearBatch(lights)
      beginBatch(lights)
      for (let i = 0; i < tags; i++) {
        const a = i * 2.39
        lantern(
          lights,
          wish.x + Math.sin(a) * 1.77,
          1.35 + (i % 5) * 0.27,
          wish.z + Math.cos(a) * 1.77,
          0.29,
          '#ffe18d',
        )
      }
      const counts = new Map()
      for (const lamp of hallLamps) {
        const p = places[lamp.hall]
        const j = counts.get(p.id) || 0
        if (j >= 20) continue
        counts.set(p.id, j + 1)
        const theta = Math.atan2(-p.x, -p.z),
          scale = p.id === 0 ? 1.14 : 0.87
        const besideAltar = j < 2
        const rack = Math.max(0, j - 2)
        const x = (j % 2 === 0 ? -1 : 1) * (besideAltar ? 1.224 : 1.95 + 0.45 * (Math.floor(rack / 2) % 3)) * scale
        const z = (besideAltar ? 0.212 : 2.28) * scale
        const y = (besideAltar ? 1.39 : 1.25 + 0.425 * Math.floor(rack / 6)) * scale
        const candle = group(
          lights,
          p.x + Math.cos(theta) * x + Math.sin(theta) * z,
          y,
          p.z - Math.sin(theta) * x + Math.cos(theta) * z,
        )
        candle.scale.setScalar(scale)
        candle.rotation.y = theta
        if (!besideAltar) {
          part(candle, block, '#7c3328', 0, -0.048, 0, 0.454, 0.064, 0.37)
          part(candle, block, '#e9b763', 0, -0.012, 0.17, 0.454, 0.012, 0.018)
        }
        lotus(candle, 0, 0.017, 0, 0.28)
        part(candle, globe, '#fff9c9', 0, 0.225, 0, 0.077, 0.166, 0.077, true)
        if (!low) {
          const glow = new T.Sprite(flame)
          glow.position.y = 0.244
          glow.scale.setScalar(0.788)
          candle.add(glow)
        }
      }
      for (let i = 0; i < floating; i++) {
        const a = i * 2.4,
          r = 0.89 + (i % 3) * 0.27
        lotus(lights, lamp.x + Math.sin(a) * r, 0.14, lamp.z + Math.cos(a) * r, 0.25)
      }
      for (let i = 0; i < placed; i++)
        part(lights, block, v.gold, places[12].x - 1.21 + i * 0.22, 1.9, places[12].z, 0.2, 0.09, 1.8)
      finishBatch(lights)
    },
    dispose() {
      flame.dispose()
      auraMap.dispose()
      aura.clear()
      smoke.geometry.dispose()
      vapor.dispose()
      drops.dispose()
      rain.material.dispose()
      root.traverse((n) => {
        if (n.isInstancedMesh) n.dispose()
        n.userData.pendingAltar?.abort()
        n.userData.detailRequest?.abort()
        if (n.userData.carved) n.geometry.dispose()
        if (n.material?.map || n === motes || n === dome) {
          n.material.map?.dispose()
          n.material.dispose()
          n.geometry.dispose()
        }
        if (n.shadow) n.shadow.dispose()
      })
      root.removeFromParent()
    },
  }
}
