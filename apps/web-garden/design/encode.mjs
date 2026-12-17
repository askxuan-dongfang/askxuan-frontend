// Produce the hall and inspection meshes from the same metre-scale vertex data.
import { existsSync, readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { join } from 'node:path'
import { MeshoptEncoder as encoder, MeshoptSimplifier as simplify } from 'meshoptimizer'
await Promise.all([encoder.ready, simplify.ready])
const directory = process.argv[2]
mkdirSync('bronzes', { recursive: true })
const subset = process.argv.slice(3)
for (const { id } of JSON.parse(readFileSync('design/museum.json'))) {
  if (subset.length && !subset.includes(String(id))) continue
  const bytes = readFileSync(
    join(directory, id + (existsSync(join(directory, id + '.paint')) ? '.paint' : '.raw')),
  )
  const start = 4 + bytes.readUInt32LE(0)
  const meta = JSON.parse(bytes.subarray(4, start))
  const data = Uint8Array.from(bytes.subarray(start)).buffer
  const point = new Float32Array(data, 0, meta.vertices * 3)
  const faces = new Uint32Array(data, meta.vertices * 12, meta.faces * 3)
  const value = new Uint8Array(data, (meta.vertices + meta.faces) * 12)
  const stride = meta.pigment ? 6 : 4
  const scale = meta.mm / 1000
  // Keep all six extrema while simplifying so the small hall mesh retains its measured span.
  const locks = new Uint8Array(meta.vertices)
  for (let axis = 0; axis < 3; axis++) {
    let low = 0,
      high = 0
    for (let k = 1; k < meta.vertices; k++) {
      if (point[3 * k + axis] < point[3 * low + axis]) low = k
      if (point[3 * k + axis] > point[3 * high + axis]) high = k
    }
    locks[low] = locks[high] = 1
  }
  for (const quality of ['hall', 'detail']) {
    const indices =
      quality === 'hall'
        ? simplify.simplifyWithAttributes(faces, point, 3, new Float32Array(0), 0, [], locks, 27500 * 3, 0.0025, [
            'Regularize',
          ])[0]
        : faces.slice()
    const [remap, count] = encoder.reorderMesh(indices, true, true)
    const vertices = new Uint16Array(count * stride)
    for (let i = 0; i < meta.vertices; i++) {
      const k = remap[i]
      if (k >= count) continue
      const q = stride * k
      vertices[q] = Math.round(32767 + (point[3 * i] / scale) * 65535)
      vertices[q + 1] = Math.min(65535, Math.round((point[3 * i + 2] / scale) * 65535))
      vertices[q + 2] = Math.round(32767 - (point[3 * i + 1] / scale) * 65535)
      vertices[q + 3] = value[i]
      if (meta.pigment) {
        const col = meta.vertices + i * 3
        vertices[q + 4] = value[col] + (value[col + 1] << 8)
        vertices[q + 5] = value[col + 2]
      }
    }
    const v = encoder.encodeGltfBuffer(new Uint8Array(vertices.buffer), count, stride * 2, 'ATTRIBUTES', 0)
    const t = encoder.encodeIndexBuffer(new Uint8Array(indices.buffer), indices.length, 4)
    const file = Buffer.alloc(32 + v.length + t.length)
    file.write('WXM1')
    ;[id, meta.mm, count, indices.length, v.length, t.length, stride].forEach((n, j) =>
      file.writeUInt32LE(n, 4 + j * 4),
    )
    file.set(v, 32)
    file.set(t, 32 + v.length)
    const out = 'bronzes/' + id + '-' + quality + '.bin'
    writeFileSync(out, file)
    console.log(out, count, indices.length / 3, file.length)
  }
}
