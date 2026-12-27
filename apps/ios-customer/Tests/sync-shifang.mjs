// Run with Node 22+ after installing the garden dependencies. Decode the project's own
// room meshes at build time so the app never needs a browser engine or JavaScript runtime.
import { readFileSync, writeFileSync } from 'node:fs'
import { deflateRawSync } from 'node:zlib'
import { initialDirectory, visitorDirectory } from '../../web-garden/directory.js'
import * as Three from '../../web-garden/node_modules/three/build/three.module.js'
import { preparePilgrims, newPilgrim } from '../../web-garden/pilgrims.js'
import { people, avatarChoice } from '../../web-garden/pilgrims/catalog.js'
import { linesFor } from '../../web-garden/chant.js'
import { lines, gardens, layouts } from '../../web-garden/guide.js'
import { MeshoptDecoder } from '../../web-garden/node_modules/meshoptimizer/meshopt_decoder.mjs'

const garden = new URL('../../web-garden/', import.meta.url)
const output = new URL('../../../packages/shifang-native/', import.meta.url)
const sources = JSON.parse(readFileSync(new URL('design/altars.json', garden)))
const directory = initialDirectory()
const chunks = []
let offset = 0
const meshes = {}
await MeshoptDecoder.ready
for (const { model } of directory.figures) {
  const {id} = sources[model]
  const bytes = readFileSync(new URL('bronzes/' + id + '-hall.bin', garden))
  const count = bytes.readUInt32LE(12)
  const indices = bytes.readUInt32LE(16)
  const split = bytes.readUInt32LE(20)
  const across = bytes.readUInt32LE(24) / 1024
  if (bytes.readUInt32BE(0) !== 0x57584d32 || bytes.readUInt32LE(4) !== id ||
      bytes.readUInt32LE(28) !== 8 || count > 65535 || indices % 3 !== 0) throw Error(model)
  const vertices = new Uint8Array(count * 16)
  const triangles = new Uint8Array(indices * 2)
  MeshoptDecoder.decodeVertexBuffer(vertices, count, 16, bytes.subarray(32, 32 + split))
  MeshoptDecoder.decodeIndexBuffer(triangles, indices, 2, bytes.subarray(32 + split))
  const part = deflateRawSync(Buffer.concat([vertices, triangles]), { level: 9 })
  meshes[model] = { count, indices, across, offset, length: part.length }
  offset += part.length
  chunks.push(part)
}
// Bake the same eight costumed visitors, retaining separate feet and sleeves for native gestures.
await preparePilgrims(...['A01-Qinghe','A02-Xingke'].map(key => readFileSync(new URL('pilgrims/'+key+'.glb', garden))))
const visitors = people.slice(1).map(({ name, country }, i) => ({ id: i+1, name, country }))
for (const { id } of visitors) {
  const root = new Three.Group(), body = new Three.Group()
  root.add(body)
  const actor = newPilgrim({}, { avatar: id }, root, body, new Three.Group(), () => {})
  for (const pose of ['idle', 'greet']) {
    actor.update(pose, 0.5, 0.5, 0)
    root.updateMatrixWorld(true)
    const parts = new Map()
    root.traverseVisible(mesh => {
      if (!mesh.isMesh) return
      let part = 'body'
      if (pose === 'greet') part = pose
      else if (mesh.name === '左袖' || mesh.name === '右袖') part = mesh.name === '左袖' ? 'armL' : 'armR'
      else if (mesh.parent.parent?.name.endsWith('_foot')) part = mesh.parent.parent.name.includes('Left') ? 'footL' : 'footR'
      if (!parts.has(part)) parts.set(part, {vertices: [], triangles: []})
      const { vertices, triangles } = parts.get(part)
      const base = vertices.length / 16, geo = mesh.geometry, input = geo.attributes
      const normalMatrix = new Three.Matrix3().getNormalMatrix(mesh.matrixWorld)
      const pos = new Three.Vector3(), normal = new Three.Vector3(), color = new Three.Color()
      for (let i=0; i<input.position.count; i++) {
        mesh.getVertexPosition(i, pos).applyMatrix4(mesh.matrixWorld).divideScalar(2.15)
        normal.fromBufferAttribute(input.normal,i).applyNormalMatrix(normalMatrix)
        color.copy(mesh.material.color)
        if (input.color) color.multiply(new Three.Color().fromBufferAttribute(input.color,i))
        color.convertLinearToSRGB()
        const record = Buffer.alloc(16)
        const clamp = x => Math.max(0, Math.min(1,x))
        ;[pos.x+0.5,pos.y,pos.z+0.5].forEach((value,j) => record.writeUInt16LE(Math.round(clamp(value)*65535),j*2))
        ;[color.r,color.g,color.b].forEach((value,j) => record[8+j] = Math.round(clamp(value)*255))
        ;[normal.x,normal.y,normal.z].forEach((value,j) => record[12+j] = Math.round(value*127)+128)
        vertices.push(...record)
      }
      if (geo.index) for (const index of geo.index.array) triangles.push(base + index)
      else for (let i=0; i<input.position.count; i++) triangles.push(base + i)
    })
    for (const [part, { vertices, triangles }] of parts) {
      const count = vertices.length / 16
      if (count > 65535 || triangles.some(i=>i<0 || i>=count)) throw Error('Invalid pilgrim geometry')
      const compressed = deflateRawSync(Buffer.concat([Buffer.from(vertices), Buffer.from(new Uint16Array(triangles).buffer)]))
      meshes['pilgrim-'+id+'-'+part] = {count, indices: triangles.length, across: 1, offset, length: compressed.length}
      chunks.push(compressed)
      offset += compressed.length
    }
  }
  actor.dispose()
}
const tours = directory.rooms.map(({site}) => ({
  site, avatar: avatarChoice({}, gardens[site]), reading: linesFor(site),
  points: layouts[site].filter(p=>!p.hidden).map(({id,title,x,z})=>({id,title,x,z}))
}))
const catalog = visitorDirectory(directory, () => true)
writeFileSync(new URL('Shifang.mesh', output), Buffer.concat(chunks))
writeFileSync(new URL('Shifang.json', output), JSON.stringify({ visitors, tours, lines: lines.map(([title, note]) => ({title, note})), directory: catalog, meshes }, null, 2) + '\n')
console.log(directory.rooms.length, 'rooms,', chunks.length, 'meshes,', offset, 'bytes')
