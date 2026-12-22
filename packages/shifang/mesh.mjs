export async function decodeMesh(T, MeshoptDecoder, item, buffer) {
  const header = new DataView(buffer)
  if (
    header.byteLength < 32 ||
    header.getUint32(0) !== (item.key ? 0x57584d32 : 0x57584d31) ||
    header.getUint32(4, true) !== item.id ||
    header.getUint32(8, true) !== (item.key ? Math.round((item.mm || 0) * 1000) : item.mm)
  )
    throw Error('造像资料不匹配')
  const count = header.getUint32(12, true),
    elements = header.getUint32(16, true),
    split = header.getUint32(20, true)
  const stride = header.getUint32(28, true)
  const sculpted = stride === 8
  if (sculpted !== !!item.sculpted) throw Error('造像格式不匹配')
  const v = new Uint16Array(count * stride),
    f = count <= 65535 ? new Uint16Array(elements) : new Uint32Array(elements)
  await MeshoptDecoder.ready
  MeshoptDecoder.decodeVertexBuffer(new Uint8Array(v.buffer), count, stride * 2, new Uint8Array(buffer, 32, split))
  MeshoptDecoder.decodeIndexBuffer(
    new Uint8Array(f.buffer),
    elements,
    f.BYTES_PER_ELEMENT,
    new Uint8Array(buffer, 32 + split),
  )
  const xyz = new Float32Array(3 * count),
    detail = new Uint8Array(count)
  const color = new Uint8Array(count * 3)
  const normals = sculpted ? new Int8Array(count * 3) : null
  const coating = sculpted ? new Uint8Array(count * 2) : null
  const step = (item.mm || 1000) / 1000 / 65535,
    across = item.key ? (step * header.getUint32(24, true)) / 1024 : step
  for (let i = 0; i < count; i++) {
    xyz[i * 3] = (v[i * stride] - 32767) * across
    xyz[i * 3 + 1] = v[i * stride + 1] * step
    xyz[i * 3 + 2] = (v[i * stride + 2] - 32767) * across
    detail[i] = v[stride * i + 3]
    if (stride >= 6) {
      color[3 * i] = v[i * stride + 4] & 255
      color[3 * i + 1] = v[i * stride + 4] >> 8
      color[3 * i + 2] = v[i * stride + 5] & 255
    }
    if (sculpted) {
      const base = stride * i
      normals[i * 3] = (v[base + 6] & 255) - 128
      normals[i * 3 + 1] = (v[base + 6] >> 8) - 128
      normals[i * 3 + 2] = (v[base + 7] & 255) - 128
      coating[i * 2] = v[base + 3]
      coating[i * 2 + 1] = v[base + 5] >> 8
    }
  }
  const mesh = new T.BufferGeometry()
  mesh.setIndex(new T.BufferAttribute(f, 1))
  mesh.setAttribute('position', new T.BufferAttribute(xyz, 3))
  mesh.setAttribute('relief', new T.BufferAttribute(detail, 1, true))
  mesh.setAttribute('finish', new T.BufferAttribute(color, 3, true))
  if (sculpted) {
    mesh.setAttribute('normal', new T.BufferAttribute(normals, 3, true))
    mesh.setAttribute('surface', new T.BufferAttribute(coating, 2, true))
  } else mesh.computeVertexNormals()
  mesh.computeBoundingBox()
  mesh.computeBoundingSphere()
  return mesh
}

// Only local binary triangle meshes, without URLs, scripts or external textures.
export function bronzeSTL(T, buffer) {
  const header = new DataView(buffer)
  const n = header.getUint32(80, true)
  if (!n || buffer.byteLength !== 84 + n * 50 || n > 30000) throw Error('请检查二进制 STL 文件')
  const vertices = new Float32Array(n * 9)
  for (let i = 0; i < n; i++)
    for (let j = 0; j < 9; j++) vertices[i * 9 + j] = header.getFloat32(96 + i * 50 + j * 4, true)
  const mesh = new T.BufferGeometry()
  mesh.setAttribute('position', new T.BufferAttribute(vertices, 3))
  mesh.computeVertexNormals()
  mesh.computeBoundingBox()
  const box = mesh.boundingBox,
    center = box.getCenter(new T.Vector3())
  const height = box.max.y - box.min.y
  if (!Number.isFinite(height) || height < 1e-6) throw Error('模型没有高度')
  mesh.translate(-center.x, -box.min.y, -center.z)
  mesh.scale(1 / height, 1 / height, 1 / height)
  const finish = new Uint8Array(n * 9),
    surface = new Uint8Array(n * 6)
  for (let i = 0; i < n * 3; i++) {
    finish.set([206, 152, 76], i * 3)
    surface.set([190, 105], i * 2)
  }
  mesh.setAttribute('finish', new T.BufferAttribute(finish, 3, true))
  mesh.setAttribute('surface', new T.BufferAttribute(surface, 2, true))
  mesh.setAttribute('relief', new T.BufferAttribute(new Uint8Array(n * 3), 1, true))
  mesh.computeBoundingBox()
  mesh.computeBoundingSphere()
  return mesh
}
