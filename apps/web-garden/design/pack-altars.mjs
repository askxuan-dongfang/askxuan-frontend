// Convert approved Blender GLB exports to the same indexed surface container as the gallery.
// Only transforms, vertex normals and material factors enter the release. No photos or extras.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { join } from 'node:path'
import { createHash } from 'node:crypto'
import { Box3, Vector3 } from 'three'
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js'
import { MeshoptEncoder as encoder, MeshoptSimplifier as simplify } from 'meshoptimizer'
import { regionalHalls, extraFigures } from '../temples.js'

const dir = process.argv[2]
if (!dir) throw Error('Pass the root directory of the approved Blender exports')
const manifest = {}
await Promise.all([encoder.ready, simplify.ready])
mkdirSync('bronzes', { recursive: true })
const hash = (b) => createHash('sha256').update(b).digest('hex')
const byte = (v) => Math.max(0, Math.min(255, Math.round(255 * v)))
const short = (v) => Math.max(0, Math.min(65535, Math.round(65535 * v)))
const names = regionalHalls.flat().map((entry) => entry.study)
for (const study of [...names, ...extraFigures]) {
  const input = readFileSync(join(dir, study, study + '.glb'))
  const header = JSON.parse(input.toString('utf8', 20, 20 + input.readUInt32LE(12)))
  if (header.images?.length || header.buffers.some((b) => b.uri))
    throw Error('Only geometry-only GLB exports can be packed')
  const { scene } = await new GLTFLoader().parseAsync(Uint8Array.from(input).buffer, '')
  const box = new Box3().setFromObject(scene, true)
  const size = box.getSize(new Vector3())
  const origin = box.getCenter(new Vector3())
  origin.y = box.min.y
  const across = Math.ceil(1024 * Math.max(1, size.x / size.y, size.z / size.y)) + 1
  const parts = []
  let vertices = 0,
    elements = 0
  scene.traverse((o) => {
    if (!o.isMesh) return
    const g = o.geometry.clone().applyMatrix4(o.matrixWorld)
    vertices += g.attributes.position.count
    elements += g.index.count
    parts.push({ g, mat: o.material, facial: /眼|眉|唇|睑|鼻孔|瞳|虹膜/.test(o.name) })
  })
  const point = new Float32Array(vertices * 3)
  const shade = new Float32Array(vertices * 3)
  const color = new Uint8Array(vertices * 5)
  // Thin separate lids, lips and eyebrows otherwise disappear in the face close-up.
  const lock = new Uint8Array(vertices)
  const faces = new Uint32Array(elements)
  let offset = 0,
    start = 0
  for (const { g, mat, facial } of parts) {
    const { position, normal } = g.attributes
    const c = mat.color.clone().convertLinearToSRGB()
    const pigment = [byte(c.r), byte(c.g), byte(c.b), byte(mat.metalness), byte(mat.roughness)]
    for (let i = 0; i < position.count; i++) {
      const j = offset + i
      point[3 * j] = (position.getX(i) - origin.x) / size.y
      point[3 * j + 1] = (position.getY(i) - origin.y) / size.y
      point[3 * j + 2] = (position.getZ(i) - origin.z) / size.y
      color.set(pigment, j * 5)
    }
    if (facial) lock.fill(1, offset, offset + position.count)
    shade.set(normal.array, offset * 3)
    for (let i = 0; i < g.index.count; i++) faces[start++] = g.index.array[i] + offset
    offset += position.count
    g.dispose()
  }
  const meta = { source: hash(input) }
  const ids = []
  for (const level of ['hall', 'detail']) {
    const hall = level === 'hall'
    const target = hall ? 34000 : 228000
    const indices =
      elements <= target * 3
        ? faces.slice()
        : simplify.simplifyWithAttributes(
            faces,
            point,
            3,
            shade,
            3,
            [0.005, 0.005, 0.005],
            hall ? null : lock,
            target * 3,
            hall ? 0.013 : 0.0026,
            ['Regularize', 'Prune'],
          )[0]
    const [remap, count] = encoder.reorderMesh(indices, true, true)
    const buffer = new Uint16Array(count * 8)
    const scale = 1024 / across
    for (let i = 0; i < vertices; i++) {
      const j = remap[i]
      if (j >= count) continue
      const u = j * 8,
        b = i * 5,
        n = i * 3
      buffer[u] = short(0.5 + point[n] * scale)
      buffer[u + 1] = short(point[n + 1])
      buffer[u + 2] = short(0.5 + point[n + 2] * scale)
      buffer[u + 3] = color[b + 3]
      buffer[u + 4] = color[b] | (color[b + 1] << 8)
      buffer[u + 5] = color[b + 2] | (color[b + 4] << 8)
      buffer[u + 6] = byte(0.5 + shade[n] * 0.5) | (byte(0.5 + shade[n + 1] * 0.5) << 8)
      buffer[u + 7] = byte(0.5 + shade[n + 2] * 0.5)
    }
    const v = encoder.encodeGltfBuffer(new Uint8Array(buffer.buffer), count, 16, 'ATTRIBUTES', 0)
    const t = encoder.encodeIndexBuffer(new Uint8Array(indices.buffer), indices.length, 4)
    const file = Buffer.alloc(32 + v.length + t.length)
    file.write('WXM2')
    ;[0, 0, count, indices.length, v.length, across, 8].forEach((x, i) => file.writeUInt32LE(x, 4 + i * 4))
    file.set(v, 32)
    file.set(t, 32 + v.length)
    meta[level] = { triangles: indices.length / 3, bytes: file.length }
    ids.push([level, file])
  }
  const id = 6000000 + (parseInt(hash(Buffer.concat(ids.map(([, buf]) => buf))).slice(0, 9), 16) % 3900000)
  if (Object.values(manifest).some((o) => o.id === id)) throw Error('Duplicate model identifier')
  for (const [level, file] of ids) {
    file.writeUInt32LE(id, 4)
    meta[level].sha256 = hash(file)
    writeFileSync('bronzes/' + id + '-' + level + '.bin', file)
  }
  manifest[study] = { id, ...meta }
  console.log(study, id, meta.hall.triangles, meta.detail.triangles, meta.hall.bytes, meta.detail.bytes)
}
for (const [file, ids] of [
  ['altars', names],
  ['courtyard-statues', extraFigures],
]) {
  const rows = Object.fromEntries(ids.map((key) => [key, manifest[key]]))
  writeFileSync('design/' + file + '.json', JSON.stringify(rows, null, 2) + '\n')
}
