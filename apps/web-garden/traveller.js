import * as T from 'three'
import { part, shapes } from './scene.js'
import { tones } from './guide.js'
const { globe, cone, block, post, skirt, band } = shapes
const jewel = new T.OctahedronGeometry(0.5)
const dot = new T.SphereGeometry(0.5, 8, 6)

// Rounded, asymmetric locks and stitched trim share geometry across all people.
const curl = new T.TorusGeometry(0.5, 0.067, 6, 18, Math.PI * 1.16)
const eyeShell = new T.SphereGeometry(0.5, 16, 12)
const softHead = new T.SphereGeometry(0.5, 30, 22)
const positions = softHead.getAttribute('position')
for (let n = 0; n < positions.count; n++) {
  const y = positions.getY(n)
  const taper = y < -0.2 ? 1 + (y + 0.2) * 0.38 : 1
  positions.setX(n, positions.getX(n) * taper)
  if (y < -0.22) positions.setY(n, -0.22 + (y + 0.22) * 0.87)
}
softHead.computeVertexNormals()
const skirtFold = new T.LatheGeometry(
  [
    [0, 0.17],
    [0.36, 0.17],
    [0.388, 0.195],
    [0.36, 0.24],
    [0.325, 0.36],
    [0.296, 0.475],
    [0.27, 0.635],
    [0.278, 0.7],
    [0.31, 0.852],
    [0.295, 0.95],
    [0.244, 1.021],
    [0.1, 1.08],
  ].map(([x, y]) => new T.Vector2(x, y)),
  48,
)
const skirtPoints = skirtFold.attributes.position
for (let n = 0; n < skirtPoints.count; n++) {
  const x = skirtPoints.getX(n),
    z = skirtPoints.getZ(n),
    y = skirtPoints.getY(n)
  const a = Math.atan2(x, z)
  const wave = Math.max(0, 0.63 - y) * 0.079 * Math.cos(a * 12)
  skirtPoints.setX(n, x * (1 + wave))
  skirtPoints.setZ(n, z * (1 + wave))
}
skirtFold.computeVertexNormals()
const cord = new T.CylinderGeometry(0.5, 0.5, 1, 8)
const pointy = new T.ConeGeometry(0.5, 1, 8)
const roundPanel = new T.LatheGeometry(
  [
    [0, -0.5],
    [0.43, -0.5],
    [0.5, -0.41],
    [0.5, 0.29],
    [0.395, 0.46],
    [0.24, 0.5],
    [0, 0.5],
  ].map(([x, y]) => new T.Vector2(x, y)),
  16,
)
function stitch(obj, from, to, c, width) {
  const v = new T.Vector3(...from),
    b = new T.Vector3(...to)
  const delta = b.clone().sub(v)
  const p = part(obj, cord, c, ...v.lerp(b, 0.5).toArray(), width, delta.length(), width)
  p.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), delta.normalize())
  return p
}
function outfitAccessories(body, style, look, trim, gem, border, cloth) {
  const token = new T.Group()
  body.add(token)
  const leather = new T.Color(border).lerp(new T.Color('#653c21'), 0.41).getHex()
  const bag = look.bag ?? 1
  // A wrapped scroll case or travelling satchel reads clearly while walking away.
  if (bag) {
    const pack = new T.Group()
    body.add(pack)
    pack.position.set(bag === 2 ? -0.17 : -0.062, bag === 2 ? 0.675 : 0.757, bag === 2 ? -0.354 : -0.283)
    pack.rotation.x = -0.07
    part(pack, roundPanel, leather, 0, 0, 0, 0.506, 0.416, 0.254)
    part(pack, roundPanel, trim, 0, 0.136, -0.02, 0.525, 0.109, 0.256)
    part(pack, roundPanel, cloth, 0, 0.083, -0.042, 0.52, 0.259, 0.234)
    part(pack, block, leather, 0, 0.028, -0.162, 0.073, 0.2, 0.022)
    part(pack, jewel, trim, 0, -0.037, -0.185, 0.091, 0.116, 0.045)
    part(pack, dot, gem, 0, -0.039, -0.209, 0.052, 0.054, 0.047)
    if (bag === 1) {
      part(pack, post, '#e0c69b', 0, 0.256, -0.028, 0.144, 0.597, 0.144).rotation.z = Math.PI / 2
      for (const k of [-1, 1]) {
        part(pack, post, leather, k * 0.22, 0.256, -0.028, 0.16, 0.045, 0.16).rotation.z = Math.PI / 2
        part(pack, post, '#b2884b', k * 0.308, 0.256, -0.028, 0.128, 0.023, 0.128).rotation.z = Math.PI / 2
      }
    } else {
      for (let i = 0; i < 7; i++) {
        part(
          pack,
          post,
          i % 2 ? '#956138' : '#ce9354',
          0,
          -0.16 + i * 0.057,
          -0.03,
          0.512 + i * 0.018,
          0.063,
          0.349 + i * 0.009,
        )
      }
      for (const side of [-1, 1]) part(pack, block, leather, side * 0.137, 0.011, -0.199, 0.025, 0.385, 0.029)
      for (let j = 0; j < 6; j++) {
        const x = 0.27 - j * 0.124,
          y = 0.25 + (j % 3) * 0.061,
          z = -0.26 - Math.sin(j * 2.4) * 0.047
        stitch(pack, [x * 0.48, 0.06, -0.114], [x, y, z], '#467258', 0.018)
        part(pack, globe, '#68935e', x + 0.049, y - 0.043, z, 0.14, 0.064, 0.074).rotation.z = 0.57
        if (j % 2) part(pack, globe, '#95b475', x, y + 0.03, z, 0.062, 0.185, 0.054).rotation.z = 0.36
        else {
          for (let k = 0; k < 5; k++) {
            const a = (k * 2 * Math.PI) / 5
            part(
              pack,
              dot,
              ['#ffac93', '#fff0bd', '#ef9cbd'][j / 2],
              x + 0.057 * Math.cos(a),
              y + 0.052 * Math.sin(a),
              z - 0.028,
              0.088,
              0.093,
              0.054,
            )
          }
          part(pack, globe, '#ffcb51', x, y, z - 0.051, 0.069, 0.069, 0.055)
        }
      }
    }
    for (const side of [-1, 1]) {
      stitch(body, [side * 0.207, 1.005, -0.176], [side * 0.224, 0.841, -0.27], leather, 0.044)
      stitch(body, [side * 0.21, 1.01, -0.15], [side * 0.205, 0.991, 0.137], leather, 0.038)
    }
  }
  token.position.set(0.247, style === 2 ? 0.842 : 0.676, 0.164)
  if (look.ornament !== 0) {
    part(token, cord, trim, 0, -0.072, 0.02, 0.018, 0.164, 0.018)
    part(token, band, trim, 0, -0.141, 0.07, 0.126, 0.126, 0.09)
    part(token, globe, gem, 0, -0.143, 0.075, 0.084, 0.084, 0.048)
    for (let i = -2; i <= 2; i++)
      part(token, pointy, i % 2 ? '#e97343' : trim, i * 0.018, -0.264, 0.075, 0.025, 0.146, 0.038).rotation.z =
        -i * 0.11
  }
  const sash = new T.Group()
  body.add(sash)
  sash.position.set(0, 0.69, -0.29)
  if (style !== 1) {
    for (const side of [-1, 1]) {
      part(sash, globe, border, side * 0.105, 0.007, 0, 0.244, 0.125, 0.081).rotation.z = side * 0.4
      part(sash, block, trim, 0.048 * side, -0.177, -0.031, 0.045, 0.38, 0.025).rotation.z = 0.196 * side
    }
  }
  return { token, sash }
}
function portrait(head, style, look, hair, skin, gem, trim) {
  const cheeks = look.cheeks ?? 1,
    shape = look.face ?? 1
  const express = shape === 2
  const eyes = [],
    brows = []
  for (const side of [-1, 1]) {
    const eye = new T.Group()
    eye.position.set(side * 0.166, -0.046, 0.375)
    eye.rotation.y = side * 0.313
    head.add(eye)
    eyes.push(eye)
    part(eye, eyeShell, '#fff7df', 0, 0, 0, 0.121, 0.149, 0.061)
    part(eye, eyeShell, '#572f24', -side * 0.003, 0.002, 0.014, 0.112, 0.144, 0.06)
    part(eye, eyeShell, '#251a20', -side * 0.004, 0.013, 0.024, 0.098, 0.111, 0.061)
    part(eye, dot, '#fff9ea', -0.019, 0.034, 0.056, 0.037, 0.041, 0.014, true)
    part(eye, dot, '#d9914a', 0.014, -0.034, 0.044, 0.022, 0.02, 0.012, true)
    const lid = part(eye, curl, '#361d24', 0, 0.008, 0.016, 0.122, 0.139, 0.139)
    lid.rotation.z = -0.24
    const brow = part(head, globe, hair, side * 0.168, 0.083, 0.367, 0.127, 0.026, 0.026)
    brow.rotation.z = side * (shape === 0 ? 0.126 : -0.102)
    brows.push(brow)
    if (cheeks) {
      const blush = part(head, globe, '#f29878', side * 0.255, -0.119, 0.323, 0.134, 0.062, 0.037)
      blush.rotation.y = side * 0.51
      if (cheeks === 2)
        for (let i = -1; i <= 1; i++)
          part(
            head,
            dot,
            '#935536',
            side * (0.246 + i * 0.028),
            -0.102 + Math.abs(i) * 0.011,
            0.348 - i * 0.02,
            0.014,
            0.017,
            0.013,
          )
      if (cheeks === 3) {
        part(head, jewel, trim, side * 0.273, -0.117, 0.34, 0.028, 0.082, 0.024)
        part(head, jewel, '#ffffe1', side * 0.273, -0.117, 0.338, 0.078, 0.027, 0.022)
      }
    }
    part(head, globe, skin, side * 0.409, -0.042, -0.008, 0.181, 0.201, 0.137)
  }
  part(head, dot, skin, 0, -0.106, 0.391, 0.049, 0.031, 0.04)
  const smile = part(head, curl, '#7f3330', 0, -0.134, 0.381, 0.109, shape === 0 ? 0.013 : 0.073, 0.173)
  smile.rotation.z = Math.PI * 0.922
  if (express) {
    part(head, globe, '#682d2a', 0, -0.151, 0.381, 0.104, 0.077, 0.021)
    part(head, globe, '#fb9181', 0, -0.164, 0.396, 0.076, 0.039, 0.011)
  }
  return { eyes, brows }
}
const ribbon = new T.TorusGeometry(0.48, 0.032, 6, 32)
function details(head, body, style, ht, hair, skin, cloth, trim, look, border, gem) {
  const ornate = look.ornament !== 0
  if (ht !== 6) {
    const streak = new T.Color(hair).lerp(new T.Color('#ba8556'), 0.079)
    const bangs = ht === 1 ? 7 : 5
    for (let j = 0; j < bangs; j++) {
      const k = (j / (bangs - 1) - 0.5) * 2,
        x = k * 0.32
      const z = 0.312 - 0.15 * k * k
      const strand = part(
        head,
        globe,
        j % 2 ? hair : streak.getHex(),
        x,
        0.242 - 0.037 * Math.abs(k),
        z,
        ht === 1 ? 0.151 : 0.234,
        ht === 1 ? 0.269 : 0.213 + 0.099 * Math.abs(k),
        0.183,
      )
      strand.rotation.z = ht === 1 ? k * 0.29 : 0.69 + k * 0.36
      strand.rotation.y = k * 0.55
    }
    if (ht === 3 || ht === 2) {
      for (const side of [-1, 1]) {
        const loose = part(head, globe, hair, side * 0.346, 0.064, 0.19, 0.117, 0.407, 0.161)
        loose.rotation.z = side * 0.21
      }
    }
    if (ht === 2 && style !== 4) {
      for (let k = 0; k < 8; k++) {
        const a = (k * Math.PI) / 4
        const twist = part(
          head,
          globe,
          k % 2 ? hair : streak.getHex(),
          0.124 * Math.sin(a),
          0.516,
          -0.123 + 0.123 * Math.cos(a),
          0.171,
          0.322,
          0.162,
        )
        twist.rotation.z = 0.26 * Math.sin(a)
      }
      if (ornate) {
        part(head, globe, gem, 0.345, 0.642, -0.13, 0.094, 0.11, 0.106)
        for (const side of [-1, 1])
          part(head, globe, trim, -0.164 * side, 0.423, 0.077, 0.21, 0.113, 0.085).rotation.z = side * 0.281
      }
    }
    if (ht === 3)
      for (let i = 0; i < 6; i++)
        part(
          head,
          globe,
          hair,
          0,
          0.17 - i * 0.123,
          -0.489 - 0.083 * Math.sin(i * 0.6),
          0.297 - i * 0.026,
          0.294,
          0.211,
        )
    if (ht === 5)
      for (const side of [-1, 1])
        for (let i = 0; i < 5; i++)
          part(head, globe, hair, side * (0.361 + i * 0.012), -0.06 - i * 0.133, 0.008, 0.184, 0.223, 0.231)
    if (ht === 2 && style !== 4) {
      for (let j = 0; j < 3; j++)
        part(head, ribbon, j % 2 ? border : trim, 0, 0.427 + j * 0.033, -0.119, 0.426, 0.426, 0.56).rotation.x =
          Math.PI / 2
      if (ornate) part(head, post, trim, 0.043, 0.512, -0.13, 0.029, 0.669, 0.029).rotation.z = -1.18
    }
  }
  if (style === 4 && ornate) {
    part(head, cone, '#ecc895', 0, 0.55, 0, 1.48, 0.52, 1.48)
    for (let i = 0; i < 6; i++) {
      const w = 1.51 - i * 0.209
      part(head, band, i === 0 ? '#784530' : '#c48c4b', 0, 0.298 + i * 0.071, 0, w, w, 0.387).rotation.x =
        Math.PI / 2
    }
    for (const side of [-1, 1])
      part(head, post, border, side * 0.397, 0.002, 0.053, 0.023, 0.64, 0.023).rotation.z = -side * 0.34
  }
  if (style === 5 && ornate) {
    part(head, globe, cloth, 0, 0.05, -0.21, 1.076, 1.01, 0.78)
    for (let i = -5; i <= 5; i++)
      part(
        head,
        dot,
        trim,
        0.468 * Math.sin(i * 0.277),
        0.432 * Math.cos(i * 0.277) + 0.04,
        0.066,
        0.071,
        0.066,
        0.061,
      )
  }
  if (style === 3 && ornate)
    for (const s of [-1, 1])
      for (let i = 0; i < 4; i++)
        part(head, jewel, trim, s * (0.385 + 0.016 * i), 0.147 + i * 0.069, 0.18, 0.061, 0.121, 0.06).rotation.z =
          -s * 0.48
  if (style === 6 && ornate)
    for (let i = -2; i <= 2; i++)
      part(head, jewel, i % 2 ? trim : gem, i * 0.068, 0.397 + 0.031 * Math.cos(i), 0.199, 0.092, 0.157, 0.048)
  if (ornate)
    for (const side of [-1, 1]) {
      part(head, globe, skin, side * 0.417, -0.026, 0, 0.13, 0.168, 0.132)
      part(head, dot, trim, side * 0.439, -0.082, 0.049, 0.073, 0.073, 0.073)
      part(head, jewel, gem, side * 0.441, -0.151, 0.046, 0.068, 0.109, 0.069)
    }
  const hemWidth = style === 2 ? 0.947 : 0.783
  for (const [i, c] of [border, trim, border].entries())
    part(body, post, c, 0, 0.18 + 0.021 * i, 0, hemWidth * 1.051 - i * 0.01, 0.0215, 0.636 - i * 0.007)
  for (let i = 0; i < 20; i++) {
    const a = (i * Math.PI) / 10
    part(
      body,
      jewel,
      i % 2 ? gem : trim,
      Math.sin(a) * (hemWidth * 0.45),
      0.271 + (i % 2) * 0.04,
      Math.cos(a) * 0.277,
      0.054,
      i % 2 ? 0.077 : 0.054,
      0.036,
    ).rotation.y = a
  }
  if (style === 1)
    for (const side of [-1, 1]) {
      part(body, globe, border, side * 0.151, 0.741, -0.242, 0.337, 0.216, 0.22).rotation.z = side * 0.35
      part(body, block, '#f7ddd6', side * 0.089, 0.537, -0.267, 0.13, 0.303, 0.061).rotation.z = 0.183 * side
    }
  if (style === 2) {
    part(body, block, border, 0.059, 0.68, 0.257, 0.046, 0.312, 0.051).rotation.z = 0.303
    part(body, block, border, -0.026, 0.669, 0.264, 0.046, 0.364, 0.047).rotation.z = 0.08
  }
  if (style === 5 || style === 3) {
    for (const side of [-1, 1])
      part(body, block, border, side * 0.067, 0.853, 0.27, 0.019, 0.72, 0.047).rotation.z = -0.815
    part(body, globe, cloth, 0.323, 0.695, -0.187, 0.23, 0.775, 0.18)
  }
  if (style === 4 || style === 0)
    for (let i = 0; i < 3; i++) part(body, dot, trim, 0.103, 0.91 - i * 0.068, 0.238, 0.039, 0.042, 0.036)
  if (style === 6)
    for (let j = -3; j <= 3; j++)
      part(body, jewel, gem, 0.089 * j, 0.391, 0.306 - 0.014 * j * j, 0.066, 0.12, 0.04)
  part(body, globe, trim, 0.009, style === 2 ? 0.816 : 0.688, 0.266, 0.111, 0.133, 0.041)
  part(body, jewel, gem, 0.009, style === 2 ? 0.816 : 0.688, 0.297, 0.064, 0.101, 0.036)
}
export function traveller(v, look = {}) {
  const style = look.outfit ? look.outfit - 1 : v.style
  const cloth = tones[look.color - 1] || v.coat
  const skin = ['#ffddbd', '#f0c49c', '#d9a47d', '#bd845f', '#926041', '#634535'][look.skin || 0]
  const hair = ['#39231f', '#573d33', '#8c6048', '#aa7345', '#352f45', '#985539', '#202636', '#bfbbbb'][
    look.hairColor || 0
  ]
  const trim = ['#fad28a', '#394269', '#f7bb86', '#edb449', '#efca80', '#ffd16a', '#f1bc6c'][style]
  const border = ['#1f4f51', '#eee2cb', '#943356', '#c7893c', '#144e49', '#722349', '#48332a'][style]
  const gem = ['#71decb', '#e6808d', '#d88158', '#98dbe1', '#fff9d9', '#ba3162', '#77dbd8'][style]
  const root = new T.Group(),
    body = new T.Group()
  root.add(body)
  const ring = part(root, band, '#ffedb1', 0, 0.03, 0, 1.18, 1.18, 0.95, true)
  ring.rotation.x = -Math.PI / 2
  const head = new T.Group()
  body.add(head)
  head.position.y = 1.39
  part(head, softHead, skin, 0, 0, 0, 0.902, 0.833, 0.815)
  head.scale.setScalar(1.064)
  const { eyes, brows } = portrait(head, style, look, hair, skin, gem, trim)
  const { token, sash } = outfitAccessories(body, style, look, trim, gem, border, cloth)
  const legs = [],
    arms = [],
    forearms = [],
    wrists = []
  const down = new T.Vector3(0, -1, 0),
    axis = new T.Vector3()
  function segment(bone, start, end) {
    axis.subVectors(end, start)
    bone.position.copy(start)
    bone.scale.y = axis.length()
    bone.quaternion.setFromUnitVectors(down, axis.normalize())
  }
  const ht = look.hair ?? 2
  if (ht !== 6) {
    part(head, globe, hair, 0, 0.15, -0.095, 0.989, 0.741, 0.917)
    part(head, globe, hair, 0, 0.011, -0.218, 0.846, 0.77, 0.556)
    part(head, globe, hair, -0.135, 0.25, 0.241, 0.63, 0.245, 0.323).rotation.z = 0.28
  }
  if (ht === 2 || ht === 3)
    part(head, globe, hair, 0, ht === 2 ? 0.514 : 0.17, ht === 2 ? -0.11 : -0.43, 0.4, 0.37, 0.4)
  if (ht === 4 || ht === 5) part(head, globe, hair, 0, -0.04, -0.32, 0.89, 0.98, 0.44)
  details(head, body, style, ht, hair, skin, cloth, trim, look, border, gem)
  if (style === 5) part(head, globe, '#bd2e2f', 0, 0.047, 0.413, 0.057, 0.074, 0.042)
  if (look.ornament !== 0 && style < 3) {
    for (let i = 0; i < 5; i++)
      part(
        head,
        globe,
        style === 1 ? '#ffa3b9' : style === 2 ? '#f8e3ea' : trim,
        0.355 + 0.06 * Math.cos(i * 1.257),
        0.185 + 0.06 * Math.sin(i * 1.257),
        0.266,
        0.09,
        0.09,
        0.09,
      )
    part(head, globe, trim, 0.355, 0.185, 0.302, 0.082, 0.082, 0.08)
  }
  const robe = part(
    body,
    skirtFold,
    style === 3 && !look.color ? '#fff3dc' : cloth,
    0,
    0.011,
    0,
    style === 2 ? 1.21 : 1,
    0.936,
    0.77,
  )
  if (style === 2) part(body, skirt, '#efe6d6', 0, 0.93, 0, 0.645, 0.274, 0.5)
  if (style === 6)
    for (let i = 0; i < 4; i++)
      part(
        body,
        post,
        i % 2 ? '#f7c47e' : '#614133',
        0,
        0.288 + 0.081 * i,
        0,
        0.755 - i * 0.022,
        0.084,
        0.59 - i * 0.018,
      )
  part(
    body,
    post,
    trim,
    0,
    style === 2 ? 0.828 : 0.686,
    0,
    style === 2 ? 0.737 : 0.649,
    style === 1 ? 0.145 : 0.078,
    0.5,
  )
  const laces = []
  for (const side of [-1, 1]) {
    if (ht !== 6) part(head, globe, hair, 0.383 * side, 0.041, -0.03, 0.172, ht === 1 ? 0.63 : 0.41, 0.52)
    const leg = new T.Group()
    leg.position.set(0.148 * side, 0.43, 0)
    root.add(leg)
    legs.push(leg)
    part(leg, post, '#4c4444', 0, -0.171, 0, 0.126, 0.319, 0.12)
    part(leg, globe, border, 0, -0.329, 0.053, 0.232, 0.177, 0.341)
    part(leg, globe, '#ecd2a9', 0, -0.385, 0.049, 0.233, 0.081, 0.345)
    part(leg, dot, trim, 0, -0.307, 0.186, 0.081, 0.071, 0.081)
    part(leg, globe, cloth, 0, -0.295, 0.078, 0.227, 0.129, 0.216)
    const arm = new T.Group(),
      forearm = new T.Group(),
      wrist = new T.Group()
    body.add(arm, forearm, wrist)
    arms.push(arm)
    forearms.push(forearm)
    wrists.push(wrist)
    const dye = style === 2 ? '#eee6d6' : cloth
    const width = style === 1 ? 0.306 : 0.238
    part(arm, globe, dye, 0, 0, 0, 0.226, 0.79, 0.25)
    part(arm, roundPanel, dye, 0, -0.55, 0, 0.241, 1.27, 0.251)
    part(forearm, roundPanel, dye, 0, -0.41, 0, width, 1.33, 0.269)
    part(forearm, post, border, 0, -0.668, 0, width + 0.014, 0.123, 0.281)
    part(forearm, post, trim, 0, -0.84, 0, width + 0.009, 0.09, 0.28)
    part(wrist, globe, skin, 0, 0, 0, 0.151, 0.187, 0.154)
    part(wrist, globe, skin, -side * 0.055, -0.006, 0.052, 0.077, 0.107, 0.071)
    if (style === 1) part(forearm, block, cloth, 0, -0.48, -0.063, 0.269, 0.66, 0.223)
    if (style === 0 || style === 1 || style === 2 || style === 4 || style === 6) {
      const sash = part(
        body,
        block,
        style === 1 ? '#f5f0de' : trim,
        0.098 * side,
        0.889,
        0.237,
        0.053,
        0.34,
        0.047,
      )
      sash.rotation.z = -side * 0.59
    }
    laces.push(part(body, block, trim, side * 0.033, 0.58, 0.293, 0.043, 0.221, 0.04))
  }
  if (style === 3 || style === 5)
    part(body, block, trim, 0.018, 0.85, 0.25, 0.14, 0.738, 0.057).rotation.z = -0.883
  if (look.beads)
    for (let j = 0; j < 9; j++)
      part(
        wrists[1],
        globe,
        ['', '#855229', '#368578', '#612b25', '#362328'][look.beads],
        0.09 * Math.cos(j * 0.698),
        0.055,
        0.09 * Math.sin(j * 0.698),
        0.056,
        0.056,
        0.056,
      )
  const tray = new T.Group()
  body.add(tray)
  const tool = new T.Group(),
    cup = new T.Group()
  tray.add(tool, cup)
  for (let n = -3; n <= 3; n++) {
    const tile = part(
      tool,
      block,
      n === -3 || n === 3 ? trim : '#326057',
      n * 0.069,
      0.007 * n * n,
      0,
      0.075,
      0.056,
      0.393,
    )
    tile.rotation.z = 0.18 * n
  }
  part(tool, cord, trim, 0, 0.024, 0, 0.036, 0.398, 0.036).rotation.x = Math.PI / 2
  tool.rotation.x = 0.28
  part(cup, skirt, '#dfead4', 0, 0.078, 0, 0.245, 0.165, 0.245).rotation.z = Math.PI
  part(cup, post, '#98562f', 0, 0.164, 0, 0.208, 0.012, 0.208)
  part(cup, band, trim, 0, 0.165, 0, 0.246, 0.246, 0.216).rotation.x = Math.PI / 2
  part(cup, post, '#714231', 0, -0.034, 0, 0.41, 0.045, 0.41)
  const handsStart = [-1, 1].map((s) => new T.Vector3(s * 0.27, 0.934, 0.006))
  const joints = [new T.Vector3(), new T.Vector3()],
    palms = [new T.Vector3(), new T.Vector3()]
  const held = new T.Group()
  body.add(held)
  for (let j = 0; j < 3; j++) part(held, post, '#994c27', (j - 1) * 0.063, 1.18, 0.521, 0.022, 0.603, 0.022)
  for (let j = 0; j < 3; j++) part(held, dot, '#ffbc3c', (j - 1) * 0.063, 1.482, 0.521, 0.032, 0.043, 0.032, true)
  const fish = part(
    body,
    globe,
    ['#a56137', '#662d21', '#a6814b'][look.wood || 0],
    0,
    0.804,
    0.492,
    0.493,
    0.374,
    0.402,
  )
  const mallet = part(wrists[1], post, trim, -0.121, 0.046, 0.011, 0.045, 0.331, 0.045)
  mallet.rotation.z = 1.21
  const prayer = new T.Group()
  body.add(prayer)
  for (let j = 0; j < 14; j++) {
    const a = j * 0.4488
    part(
      prayer,
      dot,
      ['#5c4230', '#855229', '#368578', '#612b25', '#362328'][look.beads || 0],
      Math.sin(a) * 0.174,
      0.823 + 0.19 * Math.cos(a),
      0.483,
      0.071,
      0.071,
      0.071,
    )
  }
  const hairBow = new T.Group()
  hairBow.position.set(0, 0.344, -0.403)
  head.add(hairBow)
  if ([2, 3, 5].includes(ht) && style !== 4 && look.ornament !== 0) {
    for (const side of [-1, 1]) {
      part(hairBow, globe, trim, 0.112 * side, 0.013, 0, 0.278, 0.122, 0.093).rotation.z = side * 0.46
      part(hairBow, block, border, side * 0.083, -0.174, -0.081, 0.068, 0.39, 0.055).rotation.z = side * 0.216
      part(hairBow, dot, gem, side * 0.129, -0.374, -0.083, 0.083, 0.085, 0.068)
    }
  }
  const cushion = new T.Group()
  root.add(cushion)
  part(cushion, post, border, 0, 0.067, 0, 1.095, 0.134, 0.886)
  part(cushion, band, trim, 0, 0.097, 0, 1.13, 0.902, 0.54).rotation.x = Math.PI / 2
  const folded = new T.Group()
  root.add(folded)
  for (const side of [-1, 1]) {
    part(folded, globe, cloth, side * 0.274, 0.245, 0.155, 0.582, 0.235, 0.413).rotation.y = side * 0.49
    part(folded, globe, border, side * 0.105, 0.251, 0.32, 0.592, 0.157, 0.239).rotation.z = side * 0.09
    part(folded, globe, trim, side * 0.229, 0.235, 0.374, 0.134, 0.092, 0.082)
  }
  let stride = 0,
    lean = 0,
    seated = 0,
    hands = 0,
    previous = '',
    elapsed = 0,
    phase = 0
  return {
    root,
    ring,
    dispose() {
      root.removeFromParent()
    },
    update(pose, t, dt, distance) {
      if (previous !== pose) {
        previous = pose
        elapsed = 0
      }
      elapsed += dt
      const gait = pose === 'walk' || pose === 'carry'
      const cargo = pose === 'carry' || pose === 'tile'
      const pouring = pose === 'tea'
      const bowing = pose === 'bow' || pose === 'incense'
      const easing = Math.min(1, elapsed * 2.3)
      const dip = bowing
        ? Math.sin(Math.PI * Math.min(1, (distance === undefined ? elapsed % 2.55 : elapsed) / 1.64)) ** 2
        : 0
      stride = T.MathUtils.damp(stride, gait ? 1 : 0, 15, dt)
      seated = T.MathUtils.damp(seated, pose === 'sit' ? 1 : 0, 8, dt)
      lean = T.MathUtils.damp(lean, dip * (pose === 'bow' ? 0.78 : 0.38), 16, dt)
      hands = T.MathUtils.damp(
        hands,
        cargo || pouring || ['bow', 'greet', 'incense', 'bead', 'wood', 'sit'].includes(pose) ? 1 : 0,
        17,
        dt,
      )
      if (gait) phase += distance === undefined ? dt * 11 : Math.min(0.34, distance) * 4.84
      const cycle = phase
      const breathing = Math.sin(t * 2.05) * 0.009
      body.position.y = Math.abs(Math.cos(cycle)) * 0.032 * stride - seated * 0.174 + breathing - 0.071 * lean
      body.rotation.x = lean * 0.75
      head.rotation.x = lean * 0.55 + Math.sin(t * 1.8) * 0.022 + (pouring ? 0.112 : 0)
      head.rotation.z = Math.sin(t * 1.32) * 0.026
      const blink = pose === 'sit' || pose === 'bow' || look.face === 3 || t % 4.33 < 0.139
      for (const eye of eyes) {
        const sy = blink ? 0.095 : look.face === 0 ? 0.77 : 1
        eye.scale.y = T.MathUtils.damp(eye.scale.y, sy, 48, dt)
      }
      brows.forEach((b, j) => {
        b.position.y = 0.08 + 0.009 * Math.sin(t * 1.9) + (look.face === 2 ? 0.016 : 0)
      })
      head.rotation.y = 0.042 * Math.sin(t * 1.83) + stride * 0.043 * Math.sin(cycle)
      token.rotation.z = 0.09 + 0.07 * Math.sin(t * 2.2) + stride * 0.27 * Math.sin(cycle - 0.63)
      sash.rotation.z = stride * 0.23 * Math.sin(cycle - 0.37)
      hairBow.rotation.z = 0.07 * Math.sin(t * 1.43) + stride * 0.18 * Math.sin(cycle - 0.47)
      held.visible = pose === 'incense'
      prayer.visible = pose === 'bead'
      fish.visible = mallet.visible = pose === 'wood'
      prayer.rotation.z = Math.sin(14 * elapsed) * 0.17
      head.position.y = 1.39 + stride * 0.028 * Math.sin(cycle)
      body.rotation.z = stride * 0.04 * Math.sin(cycle)
      body.rotation.y = stride * 0.103 * Math.sin(cycle)
      robe.scale.x = (style === 2 ? 1.21 : 1) + seated * 0.28
      folded.visible = cushion.visible = seated > 0.46
      if (folded.visible) {
        folded.scale.y = seated
        cushion.scale.y = seated
      }
      tray.visible = cargo || pouring
      tool.visible = cargo
      cup.visible = pouring
      const palmY = pouring ? 0.81 + 0.14 * Math.sin((easing * Math.PI) / 2) : 0.811
      tray.position.set(0, palmY + 0.01, 0.454)
      const clap = ['wood', 'bead'].includes(pose)
      const wave = pose === 'wave'
      const lift = wave ? Math.min(1, elapsed * 3) * Math.min(1, Math.max(0, 2 - elapsed) * 2.5) : 0
      arms.forEach((arm, j) => {
        const side = j * 2 - 1,
          step = side * stride * Math.sin(cycle)
        const swing = step * (1 - hands) * 0.256
        const waving = lift * j
        let span = 0.069,
          height = 1.006,
          front = 0.392
        if (cargo || pouring) {
          span = cargo ? 0.227 : 0.154
          height = palmY
          front = 0.459
        } else if (clap) {
          span = 0.177
          height = 0.926 + (j && pose === 'wood' ? 0.121 * Math.cos(15 * elapsed) : 0.031 * Math.sin(12 * elapsed))
          front = 0.45
        } else if (seated > 0.1) {
          span = 0.2
          height = 0.569
          front = 0.35
        }
        const palm = palms[j].set(
          side * (0.369 + (span - 0.369) * hands + 0.246 * waving),
          0.486 +
            (height - 0.486) * hands +
            Math.abs(swing) * 0.286 +
            waving * (0.69 + 0.088 * Math.sin(14 * elapsed)),
          0.063 + (front - 0.063) * hands + swing + 0.085 * waving,
        )
        palm.x += waving * 0.114 * Math.sin(12 * elapsed)
        const elbow = joints[j].set(
          side * (0.338 + 0.022 * hands + 0.248 * waving),
          0.722 + (0.08 - 0.191 * seated) * hands + 0.111 * waving,
          -0.027 + 0.202 * hands + swing * 0.53,
        )
        segment(arm, handsStart[j], elbow)
        segment(forearms[j], elbow, palm)
        wrists[j].position.copy(palm)
        wrists[j].rotation.x = -0.17 * hands + step * 0.16
        const travel = Math.cos(cycle) * side
        const footLift = Math.max(0, travel) * stride
        legs[j].visible = !folded.visible
        legs[j].position.set(
          side * (0.148 + seated * 0.095),
          0.43 + 0.118 * footLift - 0.201 * seated,
          -0.133 * step * (1 - seated) + seated * 0.141,
        )
        legs[j].rotation.x = -0.24 * step - 1.08 * seated
        legs[j].rotation.z = side * 0.63 * seated
        laces[j].rotation.z = step * 0.22 + side * 0.24
      })
    },
  }
}
