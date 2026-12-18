import { altarStudy } from './temples.js'
import { loadAltar } from './altar-model.js'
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
const eave = new T.CylinderGeometry(0.29, 0.707, 1, 4, Math.PI / 4)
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
export function part(root, geo, c, x, y, z, w, h, d, lit = false) {
  const node = new T.Mesh(geo, mat(c, lit))
  node.position.set(x, y, z)
  node.scale.set(w, h, d)
  node.castShadow = node.receiveShadow = !lit
  root.add(node)
  return node
}
function group(parent, x = 0, y = 0, z = 0) {
  const obj = new T.Group()
  obj.position.set(x, y, z)
  parent.add(obj)
  return obj
}
function batch(root) {
  root.updateMatrixWorld(true)
  const buckets = new Map()
  root.traverse((o) => {
    if (!o.isMesh || o.userData.carved || o.material.map || !o.material.color) return
    const key = o.geometry.id + ':' + o.material.type
    if (!buckets.has(key)) buckets.set(key, [])
    buckets.get(key).push(o)
  })
  for (const chunks of buckets.values()) {
    const inst = new T.InstancedMesh(
      chunks[0].geometry,
      mat('#ffffff', !!chunks[0].material.isMeshBasicMaterial),
      chunks.length,
    )
    inst.castShadow = inst.receiveShadow = !inst.material.isMeshBasicMaterial
    chunks.forEach((node, i) => {
      inst.setMatrixAt(i, node.matrixWorld)
      inst.setColorAt(i, node.material.color)
      node.removeFromParent()
    })
    root.add(inst)
  }
}
function sign(parent, text, w, y, z) {
  const canvas = document.createElement('canvas')
  canvas.width = 512
  canvas.height = 148
  const c = canvas.getContext('2d')
  c.fillStyle = '#16342f'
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
  piece.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), delta.normalize())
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
function altar(g, p, v) {
  const amber = '#ffd981',
    lacquer = ['#89261c', '#793326', '#912f2a', '#ad3a1c', '#8b2419', '#842b25', '#805337'][v.style]
  const role = figureFor(v.site ?? v.style * 3 + v.index, p.id).index
  const study = altarStudy(v, p.id, role)
  const center = group(g, 0, 1.348, -0.575)
  if (study) {
    const pending = new AbortController()
    center.userData.pendingAltar = pending
    loadAltar(study.study, 'hall', pending.signal).then((mesh) => {
      delete center.userData.pendingAltar
      if (!mesh) return
      if (pending.signal.aborted) {
        mesh.geometry.dispose()
        return
      }
      if (!mesh.userData.edition && mesh.geometry.boundingBox.max.y > 2) mesh.scale.setScalar(0.925)
      center.add(mesh)
    })
  } else {
    const form = statue(role, v.style, v.index)
    form.scale.setScalar(1.045)
    center.add(form)
  }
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
  part(g, vase, '#7c4c2a', 0, 1.347, 0.105, 0.56, 0.196, 0.537)
  for (let j = -1; j <= 1; j++) {
    part(g, post, '#70331c', j * 0.049, 1.64, 0.105, 0.02, 0.301, 0.02)
    part(g, bud, '#ff9353', j * 0.049, 1.798, 0.105, 0.027, 0.038, 0.028, true)
  }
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
function pavilion(root, p, v) {
  const g = group(root, p.x, 0, p.z)
  g.rotation.y = Math.atan2(-p.x, -p.z)
  const { pillar, gold, style } = v
  const main = p.id === 0
  if (style === 4)
    for (const side of [-1, 1])
      for (let i = 0; i < 3; i++) {
        part(g, cone, gold, side * (3.76 + i * 0.13), 4.73 + 0.27 * i, 2.52, 0.16, 0.66, 0.18).rotation.z =
          -side * 0.5
      }
  if (style === 2)
    for (let i = 0; i < 18; i++)
      if (Math.abs(i * 0.4 - 3.4) > 1.16)
        part(g, block, i % 2 ? '#429c87' : '#eac064', i * 0.4 - 3.4, 3.88, 2.43, 0.23, 0.16, 0.23).rotation.z =
          0.785
  if (style === 5)
    for (let i = -3; i <= 3; i++) {
      part(g, globe, v.roof, i * 0.95, 4.45, 2.88, 0.56, 0.92, 0.68)
      part(g, cone, gold, i * 0.95, 5, 2.88, 0.13, 0.44, 0.13)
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
  for (let i = 0; i < 3; i++) part(g, block, '#bba794', 0, 0.065 + i * 0.11, 3.23 - i * 0.32, 3.35, 0.15, 0.5)
  part(g, block, '#c7956f', 0, 0.41, 0, 7.05, 0.13, 5.13)
  part(g, block, '#6f3323', 0, 2.15, -1.95, 6.65, 3.55, 0.26)
  for (const side of [-1, 1]) {
    for (const zz of [-1.8, 0, 2.05])
      for (const xx of [1.68, 3.14]) {
        const x = side * xx
        part(g, post, pillar, x, 2.24, zz, 0.28, 3.75, 0.28)
        for (const y of [0.55, 3.47, 3.69]) part(g, post, gold, x, y, zz, 0.36, 0.12, 0.36)
        part(g, block, pillar, x, 3.88, zz, 0.65, 0.34, 0.62)
      }
    if (style > 4) {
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
        ['#f6b273', '#f4d9a6', '#f2c989', '#ffbe61', '#ffc27e', '#f3a075', '#e8c288'][style],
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
    lantern(g, side * 2.48, 2.9, 2.61, 0.61, style === 1 ? '#ffecd2' : '#ff8450')
    for (let i = 0; i < 4; i++) part(g, block, gold, side * (0.4 + i * 0.8), 3.78, 2.21, 0.49, 0.18, 0.36)
  }
  part(g, block, pillar, 0, 3.98, 2.1, 7.22, 0.53, 0.45)
  sign(g, p.title, p.title.length > 4 ? 2.6 : 2.08, 3.856, 2.925)
  pavilionCap(g, 4.2, 8.2, 6.4, v)
  if (main && [0, 2, 4].includes(style)) pavilionCap(g, 5.56, 5.84, 4.12, v)
  // Painted bracket stacks and coffered soffits change with each architectural family.
  const beam = ['#284b41', '#583323', '#226758', '#934025', '#643728', '#78452c', '#544136'][style]
  const leafGold = ['#e7bd72', '#cf8b49', '#dfae62', '#f3c551', '#e6c67c', '#eabb62', '#cead70'][style]
  for (const dir of [-1, 1])
    for (const offset of [1.68, 3.14]) {
      const x = dir * offset
      for (let j = 0; j < 3; j++) {
        part(
          g,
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
            g,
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
      part(g, block, beam, x, 3.803, 1.849, 0.201, 0.152, 1.89)
      for (const y of [0.654, 0.711, 3.316]) part(g, post, '#bc9155', x, y, 2.05, 0.314, 0.031, 0.314)
    }
  for (let j = -3; j <= 3; j++) {
    const x = j * 0.862
    part(g, block, beam, x, 3.96, 0.11, 0.058, 0.086, 3.914)
    if (j % 2 === 0)
      for (let k = -1; k <= 1; k++) {
        part(g, block, leafGold, x, 3.905, k * 0.98, 0.119, 0.022, 0.119).rotation.y = Math.PI / 4
      }
  }
  for (let j = -2; j <= 2; j++) part(g, block, beam, 0, 3.943, 0.03 + 0.856 * j, 6.58, 0.092, 0.08)
  altar(g, p, v)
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
    night ? '#e2e7ff' : '#fff4df',
    night ? '#99798f' : '#b9b1a0',
    night ? 1.39 : 1.86,
  )
  root.add(light)
  const sun = new T.DirectionalLight(night ? '#cbe3ff' : '#ffe1ab', night ? 1.145 : 2.06)
  sun.position.set(-12, 22, 13)
  sun.castShadow = !low
  Object.assign(sun.shadow.camera, { left: -24, right: 24, top: 24, bottom: -24, near: 1, far: 70 })
  sun.shadow.mapSize.set(1536, 1536)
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
  part(root, post, night ? '#335e59' : '#78a585', 0, -0.24, 0, 66, 0.4, 66)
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
  const tile =
    v.style >= 5
      ? night
        ? ['#827777', '#726f70', '#68666b', '#747376']
        : ['#bdb2a6', '#ada798', '#c4b9ad', '#9d9385']
      : v.style === 1 || v.style === 4
        ? ['#918886', '#897b76', '#887974', '#998c85']
        : night
          ? ['#758093', '#838a9b', '#6b7686', '#7b8597']
          : ['#c9bdaa', '#cec4b5', '#d0c4b4', '#d7cdbd']
  const tracks = places.filter((p) => !p.hidden).map((p) => Math.atan2(p.z, p.x))
  const courtyardRadius = [5, 4, 6, 5, 4, 6, 5][v.style]
  const ringRadius = [10, 12, 9][v.index]

  for (const r of [3.56, 3.82])
    part(root, band, night ? '#cab588' : '#ae9162', 0, 0.017, -2, r, r, 0.16).rotation.x = Math.PI / 2
  for (let k = 0; k < 16; k++) {
    const a = (Math.PI * 2 * k) / 16
    part(
      root,
      petal,
      k % 2 ? '#cec099' : '#54656a',
      1.441 * Math.sin(a),
      0.015,
      -2 + 1.441 * Math.cos(a),
      0.242,
      0.024,
      0.421,
    ).rotation.y = a
  }
  for (let i = -20; i <= 20; i++)
    for (let j = -20; j <= 20; j++) {
      const r = Math.hypot(i, j)
      if (r > 21) continue
      const path =
        r < courtyardRadius ||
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
            ['#bd5346', '#db7741', '#e8a14c'],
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
      for (let j = 0; j < 4; j++)
        part(
          b,
          bud,
          palette[Math.floor(rand() * 3)],
          1.1 + rand() * 1.1,
          0.85 + rand() * 0.64,
          rand() * 1.5 - 0.75,
          1.61,
          1.18 + rand() * 0.56,
          1.5,
        )
      if (blossoms && k % 2 === 0) lantern(b, 1.76, 0.16, 0, 0.32)
      if (!low && blossoms)
        for (let j = 0; j < 26; j++) {
          const x = 1.1 + rand() * 1.72,
            y = 0.83 + rand() * 0.98,
            z = rand() * 1.74 - 0.87
          part(b, bud, palette[Math.floor(rand() * 3)], x, y, z, 0.26 + rand() * 0.44, 0.274, 0.414).rotation.z =
            rand() * 2 - 1
        }
    }
  }
  for (let i = 0; i < 39; i++) {
    const a = i * 2.4,
      r = 22.9 + rand() * 6
    tree(r * Math.sin(a), r * Math.cos(a), 0.68 + rand() * 0.95, i % 5 === 0)
  }
  for (const side of [-1, 1]) {
    tree(6.55 * side, -13.2, v.style >= 3 ? 1.64 : 1.19, true)
    tree(12 * side, -0.42, 0.83, false)
    tree(side * 6, 12, 1, true)
    for (let j = -10.5; j <= 11; j += 5.2) {
      const x = side * 2.67
      const pos = group(root, x, 0, j)
      part(pos, stone, '#69635f', 0, 0, 0, 0.88, 1.25, 0.88)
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
      part(pos, eave, v.roof, 0, 1.39, 0, 0.75, 0.215, 0.75)
      part(pos, globe, v.gold, 0, 1.53, 0, 0.12, 0.214, 0.12)
    }
  }
  for (const p of places.slice(0, v.chapels?.length ?? 6)) pavilion(root, p, v)
  let bellPivot
  for (const i of [6, 9, 11, 12, 13]) {
    const p = places[i],
      g = group(root, p.x, 0, p.z)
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
  tree(wish.x, wish.z, 1, true)
  for (let i = 0; i < 26; i++) {
    const a = i * 2.4,
      r = 1.2 + rand()
    part(
      root,
      block,
      i % 2 ? '#d34a35' : '#ffd487',
      wish.x + Math.sin(a) * r,
      1.8 + rand() * 1.25,
      wish.z + Math.cos(a) * r,
      0.13,
      0.46,
      0.04,
      true,
    ).rotation.z = rand() * 0.35
  }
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
      const x = side * (3.55 + rand() * 1.6),
        z = -8 - rand() * 4.2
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
    for (let j = 0; j < 12; j++) {
      const x = side * (4.2 + Math.sin(j) * 0.54),
        z = 1 - j * 0.71
      part(root, leaf, '#3d6044', x, 0.128, z, 0.45, 0.32, 0.34)
      if (!low)
        for (let k = 0; k < 4; k++) {
          const y = 0.16 + rand() * 0.24
          part(
            root,
            leaf,
            '#619658',
            x + (rand() - 0.5) * 0.5,
            y,
            z + rand() * 0.28,
            0.089,
            y * 2,
            0.182,
          ).rotation.z = rand() * 1.6 - 0.8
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
  const bellHome = bellPivot.parent
  bellPivot.removeFromParent()
  // Bronze censer on the processional path. The sticks and smoke share the same origin.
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
  batch(root)
  bellHome.add(bellPivot)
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
    opacity: night ? 0.53 : 0.24,
    depthWrite: false,
  })
  for (const side of [-1, 1]) {
    for (let j = -10.5; j <= 11; j += 5.2) {
      const a = new T.Sprite(flame)
      a.position.set(side * 2.67, 1.06, j)
      a.scale.setScalar(1.45)
      aura.add(a)
    }
    const a = new T.Sprite(flame)
    a.position.set(side * 2.77, 3.29, places[0].z + 3.25)
    a.scale.setScalar(2)
    aura.add(a)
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
  const lights = group(root),
    progress = group(root)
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
  const smoke = group(root, burner.x, 1.53, burner.z)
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
  const vapor = new T.MeshBasicMaterial({ color: '#ffeed4', transparent: true, opacity: 0.19, depthWrite: false })
  const wisps = Array.from({ length: 21 }, () => {
    const puff = new T.Mesh(globe, vapor)
    smoke.add(puff)
    return puff
  })
  let smokeUntil = 0
  return {
    ring(silent = false) {
      bellStart = silent ? -Infinity : performance.now() / 1000
    },
    offerings(orders) {
      display.clear()
      const placed = new Map()
      let incenseIndex = 0
      for (const item of orders) {
        if (item.category === 'incense') {
          const a = incenseIndex++ * 2.4
          const stem = group(display, burner.x + 0.51 * Math.sin(a), 1.32, burner.z + 0.51 * Math.cos(a))
          part(stem, post, '#ab3620', 0, 0.529, 0, 0.048, 1.058, 0.048)
          for (const height of [0.25, 0.79, 0.93]) part(stem, post, '#f8cd65', 0, height, 0, 0.052, 0.049, 0.052)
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
        const offset = ((index % 3) - 1) * 0.52
        const shelf = group(
          display,
          hall.x + Math.sin(angle) * 2.55 + Math.cos(angle) * offset,
          0.89 + 0.75 * Math.floor(index / 3),
          hall.z + Math.cos(angle) * 2.55 - Math.sin(angle) * offset,
        )
        shelf.rotation.y = angle
        part(shelf, post, '#8b553a', 0, -0.4, 0, 0.105, 0.8, 0.105)
        part(shelf, disk, '#cda36b', 0, 0, 0, 0.46, 0.05, 0.46)
        if (item.category === 'lamp') lantern(shelf, 0, 0.25, 0, 0.32, '#ffde79')
        else if (item.category === 'memory') {
          part(shelf, block, '#6e3327', 0, 0.29, 0, 0.26, 0.53, 0.09)
          part(shelf, block, '#f3cd79', 0, 0.29, 0.049, 0.115, 0.39, 0.01, true)
        } else if (item.sku === 'flowers') lotus(shelf, 0, 0.11, 0, 0.22)
        else if (item.sku === 'fruit') {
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
    lightRecords(records, selected) {
      gallery.traverse((node) => {
        if (node.isInstancedMesh) node.dispose()
      })
      gallery.clear()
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
            e.gold ? '#ffda58' : e.finished ? '#fff9ea' : '#ff984d',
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
      batch(gallery)
    },
    incense(count, light = true) {
      incenseSticks.forEach((stick, i) => (stick.visible = i < count))
      if (light) smokeUntil = performance.now() + 14000
    },
    update(t) {
      const bellAge = performance.now() / 1000 - bellStart
      bellPivot.rotation.z = bellAge < 5 ? 0.19 * Math.exp(-bellAge * 0.85) * Math.sin(10 * bellAge) : 0
      if (halo.visible) {
        halo.scale.setScalar(1.83 + 0.21 * Math.sin(t * 2.2))
      }
      circles.forEach((o, i) => {
        const r = 0.75 + 0.32 * Math.sin(1.35 * t + i * 2)
        o.scale.set(r, r, 0.19)
      })
      flame.opacity = (night ? 0.49 : 0.23) + Math.sin(t * 2.7) * 0.058
      if (weather) {
        const dy = Math.min(0.1, t - previous) * (weather === 1 ? 8.2 : 1.9)
        previous = t
        for (let i = 1; i < dropPos.length; i += 6) {
          dropPos[i] = (dropPos[i] - dy + 16) % 16
          dropPos[i + 3] = dropPos[i] + dropLen
        }
        drops.attributes.position.needsUpdate = true
        rain.position.x = Math.sin(t * 0.5) * 0.7
      }
      smoke.visible = performance.now() < smokeUntil
      if (smoke.visible)
        wisps.forEach((p, i) => {
          const y = (i / 21 + t * 0.29) % 1
          p.position.set(Math.sin(6 * y + t) * y * 0.28, 0.5 + 1.9 * y, Math.cos(8 * y) * 0.17)
          p.scale.setScalar(0.05 + y * 0.19)
        })
      motes.rotation.y = t * 0.014
      motes.position.y = 0.31 * Math.sin(t * 0.78)
    },
    items(n, tiles, wishes = 0, hallLamps = []) {
      lights.clear()
      progress.clear()
      for (let i = 0; i < Math.min(16, wishes); i++) {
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
        if (j >= 18) continue
        counts.set(p.id, j + 1)
        const theta = Math.atan2(-p.x, -p.z),
          scale = p.id === 0 ? 1.14 : 0.87
        const x = (j % 2 === 0 ? 1 : -1) * (2.06 + 0.34 * (Math.floor(j / 2) % 3)) * scale,
          z = -0.82 * scale
        lotus(
          lights,
          p.x + Math.cos(theta) * x + Math.sin(theta) * z,
          (1.1 + 0.612 * Math.floor(j / 6)) * scale,
          p.z - Math.sin(theta) * x + Math.cos(theta) * z,
          0.274 * scale,
        )
      }
      for (let i = 0; i < Math.min(24, n - hallLamps.length); i++) {
        const a = i * 2.4,
          r = 0.89 + (i % 3) * 0.27
        lotus(lights, lamp.x + Math.sin(a) * r, 0.14, lamp.z + Math.cos(a) * r, 0.25)
      }
      for (let i = 0; i < Math.min(12, tiles); i++)
        part(progress, block, v.gold, places[12].x - 1.21 + i * 0.22, 1.9, places[12].z, 0.2, 0.09, 1.8)
    },
    dispose() {
      flame.dispose()
      auraMap.dispose()
      aura.clear()
      vapor.dispose()
      drops.dispose()
      rain.material.dispose()
      root.traverse((n) => {
        if (n.isInstancedMesh) n.dispose()
        n.userData.pendingAltar?.abort()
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
