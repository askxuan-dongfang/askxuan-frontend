import { Carving, gilt } from './carving.js'
const { cos, sin, PI, exp, abs, sqrt, max } = Math
const turns = 2 * PI
const ink = '#271b1e',
  vermilion = '#b42217',
  jade = '#117569',
  lapis = '#173666',
  cream = '#fff2cb',
  honey = '#e7a446',
  giltEdge = '#ffdb7a'
const pair = [-1, 1],
  soft = (t) => Math.pow(max(0, sin(t * PI)), 0.56)
const bell = (x) => exp(-x * x)
const trail = (b, p, w, c, n = 12, d = 1, sides = 7) => b.cord(p, (t) => w * soft(t), c, d, n, sides)
const circle = (b, x, y, z, r, h, w, c) =>
  b.cord(
    Array.from({ length: 33 }, (_, j) => [x + r * sin((j * PI) / 16), y + h * cos((j * PI) / 16), z]),
    w,
    c,
    1,
    48,
    6,
  )

// The central axis and silhouette are drawn in front elevation. Model units are relative,
// not centimetres. Each row records the head, jaw, eye angle, robe and gesture independently.
const portraits = {
  //                      head Y, radius, face width, jaw, eye cant, skin, textile, curls/cap, hand arrangement
  lingyin: [155, 27, 0.97, 1, 0.045, '#f1b25a', '#ba682c', '#202953', 'turn'],
  medicine: [158, 26, 1, 0.95, 0.025, '#f9c165', '#cf7e30', '#1a3258', 'vessel'],
  budai: [148, 28, 1.15, 1.16, 0.04, '#f4b656', '#923920', '#b97838', 'beads'],
  teacher: [154, 25, 0.95, 0.96, 0.02, '#efb957', '#b88433', '#35251b', 'teach'],
  maitreya: [229, 25, 0.94, 0.93, 0.04, '#ffc65f', '#d88627', '#172e55', 'sash'],
  jade: [156, 26, 1.01, 0.96, 0.07, '#f1b283', '#962521', ink, 'tablet'],
  pure: [156, 26, 0.99, 1, 0.07, '#f6c696', '#c02d29', '#372337', 'pearl'],
  lingbao: [154, 25, 0.96, 0.99, 0.02, '#ebb074', '#126663', ink, 'ruyi'],
  laojun: [154, 26, 1.03, 1, 0.01, '#f7cfa3', '#234777', '#e8ddbc', 'fan'],
  guan: [155, 27, 1.1, 1.12, 0.19, '#b7432b', '#105641', '#20161b', 'beard'],
  guanyin: [156, 26, 0.9, 0.88, 0.09, '#edb057', '#bc5a24', '#211a1d', 'scroll'],
  mazu: [155, 27, 0.99, 1.06, 0.018, '#ffba89', '#b82c1f', ink, 'tablet'],
  wen: [156, 26, 0.94, 0.9, 0.13, '#ffd190', '#1a3464', '#241616', 'beard'],
  amida: [155, 27, 1.06, 1.04, 0.035, '#d4a865', '#775236', '#45382d', 'meditate'],
  yakushi: [155, 25, 0.98, 1.02, 0.055, '#766553', '#584937', '#403a34', 'open'],
  silla: [157, 26, 1.02, 1, 0.04, '#f4bd5c', '#cc7b2b', '#473027', 'earth'],
  amitabha: [152, 28, 0.99, 0.94, 0.04, '#dda150', '#9b5c28', '#69482d', 'open'],
  biro: [153, 27, 1.045, 1.03, 0.055, '#e4af5c', '#b97c39', '#563920', 'wisdom'],
  thai: [158, 25, 0.86, 0.86, 0.12, '#ffd25b', '#e89e26', '#aa641a', 'meditate'],
  viet: [156, 27, 0.95, 0.99, 0.055, '#eabc64', '#ac6326', '#47302a', 'turn'],
  past: [154, 27, 1.05, 1, 0.05, '#dfac52', '#c37d31', '#392833', 'meditate'],
  future: [157, 25, 0.99, 0.97, 0.082, '#f4bd5d', '#b06523', '#593628', 'open'],
  bodhi: [160, 26, 0.92, 0.89, 0.065, '#f5b649', '#ec731b', '#1d2443', 'earth'],
  mendut: [185, 27, 1.04, 1.08, 0.06, '#867362', '#655747', '#544236', 'teach'],
  attendant: [227, 23, 0.93, 0.86, 0.05, '#ffc362', '#c77a2d', '#192844', 'offering'],
}
function head(b, id, y, r, scale, jaw, tilt, f, hair) {
  const isRoyal = ['guan', 'jade', 'wen', 'pure', 'lingbao', 'laojun', 'mazu'].includes(id)
  const budai = id === 'budai',
    thai = id === 'thai'
  const xw = scale * r
  const z0 = id === 'lingyin' ? 7 : 4
  const p = (x, v, z) => [x * xw, y + v * r, z0 + r * (z - (id === 'lingyin' ? v * 0.205 : 0))]
  const rim = ['yakushi', 'mendut'].includes(id) ? '#463228' : id === 'guan' ? '#53182a' : '#924524'
  // Sculpt cheeks, bridge, eyelids, eye sockets, nostrils and chin on one continuous surface.
  function face(x, v) {
    const u = abs(x),
      d = sqrt(max(0, 1 - x * x - 0.88 * v * v))
    return (
      0.83 * d +
      0.04 +
      0.083 * bell((u - 0.41) / 0.31) * bell((v + 0.29) / 0.325) -
      0.043 * bell((u - 0.32) / 0.19) * bell((v + 0.02) / 0.09) +
      0.062 * bell((u - 0.32) / 0.22) * bell((v - 0.14) / 0.08) +
      0.093 * bell(x / 0.091) * bell((v + 0.16) / 0.35) +
      0.185 * bell(x / 0.127) * bell((v + 0.32) / 0.107) +
      0.1 * bell((u - 0.13) / 0.071) * bell((v + 0.34) / 0.06) +
      0.086 * bell(x / 0.28) * bell((v + 0.54) / 0.14) +
      0.061 * bell(x / 0.27) * bell((v + 0.77) / 0.13)
    )
  }
  for (let j = 0; j <= 56; j++) {
    const a = PI * (j / 56 - 0.5),
      v = sin(a),
      w = cos(a) * 0.84 * (1 + (0.955 * jaw - 1) * max(0, -v))
    b.ring(88, b.points.length / 3, j, 1, (t) => {
      const x = sin(t) * w,
        side = cos(t)
      const m = max(0, Math.min(1, side * 2))
      const z = side * cos(a) * 0.9
      const nose = bell((v + 0.375) / 0.025) * bell((abs(x) - 0.112) / 0.04)
      return [...p(x, v, z * (1 - m) + m * face(x, v)), f, (0.86 + 0.14 * side) * (1 - 0.58 * m * nose)]
    })
  }
  const stroke = (path, thick, col, lift = 0.012) =>
    trail(
      b,
      path.map(([x, v]) => p(x, v, face(x, v) + lift)),
      thick * r,
      col,
      18,
      0.75,
    )
  const eye = id === 'guan' ? ink : '#42201b'
  for (const s of pair) {
    b.bead(...p(s * 0.831, -0.15, 0.02), r * 0.128, r * (isRoyal ? 0.27 : 0.377), r * 0.127, f, 14, 12, -s * 0.184)
    trail(
      b,
      [
        p(s * 0.794, 0.058, 0.128),
        p(s * 0.89, 0.1, 0.097),
        p(s * 0.891, -0.093, 0.115),
        p(s * 0.808, -0.372, 0.119),
      ],
      0.041 * r,
      rim,
    )
    const eyelid = [0.096, 0.167, 0.257, 0.368, 0.466, 0.553].map((x, n) => [
      s * x,
      -0.091 + tilt * x * 1.4 - (budai ? -0.055 : 0.042) * sin((n * PI) / 5),
    ])
    stroke(
      eyelid.map(([x, v]) => [x, v + 0.037]),
      0.038,
      f,
      0.012,
    )
    stroke(eyelid, 0.014, eye, 0.019)
    stroke(
      eyelid.map(([x, v]) => [x, v - 0.02]),
      0.009,
      rim,
      0.007,
    )
    stroke(
      [
        [s * 0.068, 0.092],
        [s * 0.181, 0.151],
        [s * 0.321, 0.186 + tilt * 0.4],
        [s * 0.49, 0.18 + tilt * 0.45],
        [s * 0.639, 0.119 + tilt * 0.49],
      ],
      id === 'guan' ? 0.079 : 0.035,
      isRoyal || id === 'teacher' ? ink : rim,
    )
    if (['teacher', 'wen', 'mazu', 'maitreya'].includes(id)) {
      const x = s * 0.287,
        v = -0.096 + tilt * 0.42
      b.bead(...p(x, v, face(x, v) + 0.051), r * 0.061, r * 0.024, r * 0.017, ink)
      b.bead(...p(x + 0.015, v + 0.023, face(x, v) + 0.07), r * 0.011, r * 0.009, r * 0.009, cream, 6, 4)
    }
  }
  const lips = Array.from({ length: 13 }, (_, j) => {
    const x = (j - 6) * (budai ? 0.061 : 0.04)
    return [x, -0.535 + (budai ? 1.01 : 0.77) * x * x + 0.012 * bell((abs(x) - 0.08) / 0.043)]
  })
  stroke(
    lips.map(([x, v]) => [x, v + 0.019]),
    0.041,
    id === 'teacher' || id === 'guanyin' ? vermilion : rim,
    0.01,
  )
  stroke(
    lips.map(([x, v]) => [x, v - 0.036]),
    0.047,
    budai ? cream : f,
    0.036,
  )
  stroke(lips, 0.011, eye, 0.049)
  if (!isRoyal && !thai && !budai && id !== 'teacher')
    b.bead(...p(0, 0.236, 0.876), r * 0.042, r * 0.042, r * 0.03, giltEdge, 12, 8)
  if (budai) return
  const crowned = ['maitreya', 'attendant', 'guanyin'].includes(id)
  if (isRoyal || id === 'teacher' || crowned) {
    b.form(
      [
        [y + r * 0.35, 0.86 * xw, r * 0.9, z0],
        [y + r * 0.74, 0.77 * xw, r * 0.81, z0],
        [y + r, 0.43 * xw, r * 0.45, z0],
        [y + r * 1.02, 0, 0, z0],
      ],
      id === 'laojun' ? ink : hair,
      40,
    )
    return
  }
  b.bead(...p(0, 0.51, -0.13), xw * 0.853, r * 0.695, r * 0.837, hair, 32, 16)
  for (let layer = 0; layer < 9; layer++) {
    const w = [0.871, 0.885, 0.875, 0.812, 0.744, 0.608, 0.48, 0.37, 0.24][layer]
    const n = Math.ceil((turns * w) / 0.191)
    for (let i = 0; i < n; i++) {
      const a = ((i + 0.5 * (layer % 2)) * turns) / n
      const v = 0.38 + layer * 0.123 - (1 - cos(a)) * 0.28 * (1 - layer / 8)
      b.bead(...p(sin(a) * w, v, cos(a) * w - 0.078), r * 0.119, r * 0.122, r * 0.121, hair, 9, 6)
    }
  }
  b.bead(...p(0, 1.22, -0.07), 0.31 * r, 0.249 * r, 0.31 * r, hair, 16, 9)
  if (thai)
    b.form(
      [
        [y + r * 1.37, 4, 4, z0 - 2],
        [y + r * 1.55, 4.85, 4.85, z0 - 2],
        [y + 1.83 * r, 1.9, 1.9, z0 - 3],
        [y + 2.13 * r, 0, 0, z0 - 2],
      ],
      giltEdge,
      18,
    )
}

// Double lotus courses with a center rib, separate tips and a tucked return at the rim.
function pedestal(b, w, h, c, edge, lotus = true) {
  b.form(
    [
      [0, 0],
      [0, w, 0.73 * w],
      [h * 0.14, w * 1.02, w * 0.748],
      [h * 0.21, w * 0.94, w * 0.66],
      [h * 0.37, w * 0.88, w * 0.624],
      [h * 0.53, w * 0.854, w * 0.59],
      [h * 0.85, w * 0.973, w * 0.686],
      [h * 0.98, w * 0.964, w * 0.684],
      [h, w * 0.831, w * 0.61],
      [h, 0],
    ],
    c,
    56,
  )
  for (const [y, r] of [
    [0.08, 1.02],
    [0.19, 0.99],
    [0.49, 0.88],
    [0.91, 0.979],
  ])
    b.form(
      [
        [y * h - 1, w * r, w * r * 0.736],
        [y * h + 1, w * r, w * r * 0.736],
      ],
      edge,
      60,
    )
  for (let i = 0; i < 24; i++) {
    const a = (i * PI) / 12
    b.bead(sin(a) * w * 0.91, 0.423 * h, cos(a) * w * 0.65, 1.7, 1.7, 1.7, edge, 7, 4)
    if (!lotus) continue
    for (const layer of [0, 1]) {
      const t = a + layer * 0.13
      const p = (r, y) => [w * sin(t) * r, h * y, 0.71 * w * cos(t) * r]
      const curve = layer
        ? [p(0.83, 0.49), p(1, 0.65), p(1.042, 0.84), p(0.983, 1.02)]
        : [p(0.88, 0.5), p(0.987, 0.39), p(1.027, 0.26), p(1.054, 0.15)]
      b.cord(curve, (t) => w * 0.132 * soft(t), layer ? c : edge, 0.46, 13, 12)
      trail(
        b,
        curve.map(([x, y, z]) => [x + sin(t) * w * 0.048, y, z + cos(t) * w * 0.051]),
        0.77,
        layer ? edge : c,
        7,
      )
    }
  }
}
function halo(b, id, y, edge) {
  const standing = y > 205,
    ornate = ['teacher', 'amida', 'guanyin'].includes(id)
  const Y = standing ? y - 46 : y - 25,
    W = standing ? 51 : ornate ? 70 : 64,
    H = standing ? 92 : ornate ? 82 : 73
  const z = -38
  const cloth =
    id === 'teacher' ? '#922524' : id === 'guanyin' ? '#b3381f' : id === 'amida' ? '#70502c' : '#9a5b2e'
  if (id !== 'amida') b.bead(0, Y, z - 3, W - 2, H - 1, 3, id === 'teacher' ? '#e6ad46' : cloth, 54, 19)
  for (const k of [0.67, 0.74, 0.95, 1]) circle(b, 0, Y, z, W * k, H * k, k === 1 ? 1.84 : 1.04, edge)
  for (const r of [33, 36]) circle(b, 0, y, z + 3, r, r, 1.24, edge)
  for (let j = 0; j < 32; j++) {
    const a = (j * PI) / 16
    const p = (r, t = 0, d = 0) => [sin(a + t) * r * W, Y + cos(a + t) * r * H, z + d]
    trail(
      b,
      [p(0.67, -0.09), p(0.79, -0.052, 1.4), p(0.87, 0.021, 2.1), p(0.97, 0.06)],
      ornate ? 3.4 : 2.2,
      edge,
      10,
    )
    if (id === 'guanyin') trail(b, [p(1), p(1.107, 0.012, 1), p(1.172, -0.014), p(1.26, 0.01)], 3.1, '#ea7434')
    if (ornate) {
      b.cord(
        [p(0.69), p(0.78, 0.072, 2), p(0.895, 0.01, 2), p(0.84, -0.052, 2), p(0.819, 0.001, 2)],
        1.24,
        edge,
        1,
        14,
      )
      b.bead(...p(0.85, -0.006, 4), 2.65, 2.65, 1.5, id === 'teacher' ? (j % 2 ? lapis : vermilion) : honey)
    }
  }
}
function dressHead(b, id, y, f, hair) {
  const mazu = id === 'mazu',
    royal = ['jade', 'pure', 'lingbao', 'laojun', 'wen', 'guan', 'mazu'].includes(id)
  const hat = id === 'guan' ? '#0a5140' : id === 'wen' ? vermilion : id === 'jade' ? ink : honey
  if (id === 'teacher') {
    b.form(
      [
        [y + 9, 24, 25, 4],
        [y + 16, 24, 25, 4],
        [y + 26, 17, 19, 1],
        [y + 36, 8, 12, 0],
        [y + 45, 0, 0, -5],
      ],
      '#ffcb49',
      32,
    )
    for (const s of pair) {
      const path = [
        [0, y + 38, 6],
        [s * 19, y + 16, 13],
        [s * 24, y, 6],
        [s * 32, y - 23, 1],
        [s * 48, y - 38, -7],
      ]
      trail(b, path, 5, vermilion, 19, 1.42)
      trail(
        b,
        path.map(([x, y, z]) => [x, y + 2, z + 5]),
        1.87,
        giltEdge,
        16,
      )
      trail(
        b,
        [
          [s * 3, 95, 43],
          [s * 29, 78, 38],
          [s * 53, 80, 22],
          [s * 52, 136, -8],
          [s * 49, 151, -10],
        ],
        1.46,
        jade,
        22,
      )
      for (let k = 0; k < 7; k++)
        b.bead(
          s * 49 + 3 * (k - 3),
          151 + 5 * sin((k * PI) / 6),
          -9,
          3.4,
          9,
          4,
          k % 2 ? jade : '#319690',
          10,
          6,
          (3 - k) * 0.45,
        )
      b.bead(s * 49, 156, -6, 4, 5, 4, vermilion)
      if (s < 0) {
        trail(
          b,
          [
            [-49, 154, -6],
            [-48, 174, -5],
            [-53, 192, -6],
          ],
          2.45,
          giltEdge,
        )
        b.bead(-49, 167, -5, 7, 1.3, 1.4, honey)
      } else for (let k = 0; k < 3; k++) b.bead(50, 165 + 2 * k, -9, 11, 1.8, 6, k === 1 ? cream : vermilion)
    }
    return
  }
  b.form(
    [
      [y + 10, 23, 24, 4],
      [y + 14, 24, 24, 4],
      [y + 23, 23, 22, 2],
      [y + 31, 18, 19, 0],
      [y + 34, 0],
    ],
    hat,
    32,
  )
  for (const v of [10, 13, 27])
    b.form(
      [
        [y + v, 24, 25, 4],
        [y + v + 1.24, 24.25, 25, 4],
      ],
      giltEdge,
      36,
    )
  if (id === 'jade' || mazu) {
    b.form(
      [
        [y + 31, 0],
        [y + 32, 45, 42, 4],
        [y + 35, 46, 42, 4],
        [y + 36, 0],
      ],
      mazu ? honey : ink,
      mazu ? 30 : 4,
    )
    for (let j = -6; j <= 6; j++) {
      const X = j * 4.8
      const count = mazu ? 9 + Math.floor((j * j) / 3) : 6 + Math.floor((j * j) / 4)
      const z = 35 - 0.006 * X * X
      b.cord(
        [
          [X, y + 34, z],
          [X, y + 31 - 2.15 * count, z],
        ],
        0.42,
        giltEdge,
        1,
        3,
      )
      for (let i = 0; i < count; i++)
        b.bead(X, y + 31 - 2.15 * i, z, 1.08, 1.24, 1.08, i % 4 ? giltEdge : cream, 7, 5)
    }
  }
  if (!royal || mazu || id === 'pure' || id === 'lingbao' || id === 'laojun') {
    const h = mazu ? 40 : 25
    for (let j = -5; j <= 5; j++) {
      const a = j * 0.347,
        x = sin(a),
        z = cos(a),
        height = h + (j % 2 ? 6 : 12)
      const p = (w, v) => [x * w, y + v, z * w + 4]
      trail(b, [p(21, h - 13), p(26, h), p(30, height)], 7, honey, 15, 0.64)
      circle(b, ...p(30, h), 4.7, 7.2, 1.1, giltEdge)
      b.bead(...p(31, h), 2.47, 3.5, 2.2, j % 2 ? vermilion : jade)
      b.bead(...p(30, height), 1.8, 1.8, 1.8, cream)
    }
    b.bead(0, y + h + 1, 37, 3.9, 5.45, 3.3, mazu ? cream : vermilion)
  } else b.bead(0, y + 18, 28, 5.9, 4, 1.8, giltEdge)
  for (const s of pair) {
    if (id === 'wen' || mazu || id === 'maitreya' || id === 'guanyin') {
      trail(
        b,
        [
          [s * 23, y + 10, 6],
          [s * 26, y - 25, 11],
          [s * 36, y - 40, 18],
          [s * 36, y - 76, 31],
        ],
        1.4,
        honey,
      )
      b.bead(s * 28, y - 27, 14, 3, 3, 3, jade)
      for (let j = -4; j <= 4; j++)
        trail(
          b,
          [
            [s * 28, y - 29, 14],
            [s * (33 + j * 0.62), y - 48, 26],
            [s * (37 + j), y - 83, 33],
          ],
          0.81,
          id === 'wen' ? '#e78723' : giltEdge,
        )
    }
    if (mazu)
      for (let i = 0; i < 17; i++) {
        const a = (i * PI) / 13
        b.bead(
          s * (29 + 9 * sin(a)),
          y + 13 + 30 * cos(a),
          9,
          3.36,
          3.36,
          3.36,
          [vermilion, giltEdge, cream][i % 3],
        )
      }
  }
  if (royal && !mazu) {
    const c = id === 'laojun' ? '#fff1cc' : hair
    for (let j = -8; j <= 8; j++) {
      const v = j / 8,
        side = j < 0 ? -1 : 1,
        offset = abs(v)
      const length = id === 'guan' ? 94 : id === 'wen' ? 91 : id === 'laojun' ? 82 : 52
      const z = id === 'guan' || id === 'wen' ? 48 : 34
      const xStart = abs(v) > 0.77 ? 18 * v : 9 * v
      const tip = (id === 'guan' ? 12 : 0) + v * (id === 'wen' ? 14 : 7) + 6 * sin(8 * v)
      trail(
        b,
        [
          [xStart, y - 14, 22 - 4 * offset],
          [v * 17, y - 28, 31],
          [v * 14 + 3 * sin(v * 4), y - 48, z],
          [tip, y - length * 0.96, z + 3],
          [tip - 5 * side, y - length - 16 + offset * 11, z],
        ],
        3.59,
        j % 3 ? c : id === 'laojun' ? '#c7b891' : '#422625',
        21,
        1.24,
      )
    }
    for (const side of pair)
      trail(
        b,
        [
          [0, y - 11, 27],
          [side * 8, y - 12, 26],
          [side * 16, y - 21, 25],
          [side * 22, y - 20, 25],
        ],
        2.7,
        c,
      )
  }
}

function hand(b, s, gesture, f, Y) {
  const down = (gesture === 'earth' && s < 0) || gesture === 'hang'
  const fold = ['teach', 'wisdom', 'tablet', 'pearl', 'fan', 'ruyi'].includes(gesture)
  const upright =
    fold || (s < 0 && ['turn', 'vessel', 'scroll', 'open', 'sash'].includes(gesture)) || gesture === 'offering'
  const x = down ? s * 46 : fold ? s * 6 : upright ? s * 31 : gesture === 'meditate' ? s * 8 : s * 13
  const y = Y - 155 + (down ? 53 : fold ? 99 : upright ? 108 : s === 1 ? 72 : 68)
  const z = down ? 41 : fold ? 46 : upright ? 44 : 42
  const P = (u, v, w) => [
    x + (upright || down ? s * u : -s * v),
    y + (upright ? v : down ? -v : u * 0.41),
    z + w + (upright ? 0 : down ? 0.12 * v : u * 0.72),
  ]
  b.bead(...P(0, 0, 0), upright || down ? 7.3 : 10.8, upright || down ? 10 : 4, 5.4, f, 14, 9)
  const mudra = ['turn', 'sash', 'vessel', 'scroll', 'teach'].includes(gesture) && upright
  for (let k = 0; k < 4; k++) {
    const u = -5 + k * 3.3
    const path =
      mudra && k === 0
        ? [P(u, 4, 0), P(-7, 11, 3), P(-6, 13, 7), P(-4, 12, 10)]
        : gesture === 'wisdom' && !(s === -1 && k === 0)
          ? [P(u, 4, 1), P(u, 8, 4), P(u - 1, 4, 7), P(u, 0, 6)]
          : [P(u, 4, 0), P(u * 1.1, 11, 1), P(u * 1.2, 15, 1), P(u * 1.32, 18 - abs(k - 1) * 2, 0)]
    b.cord(path, (t) => 1.78 * (1 - 0.24 * t), f, 1, 8, 7)
    b.bead(...path.at(-1), 1.39, 1.43, 1.52, f)
  }
  b.cord(
    mudra ? [P(-4, -4, 0), P(-9, 0, 4), P(-9, 7, 8), P(-4, 12, 10)] : [P(-3, -4, 0), P(-9, 1, 3), P(-9.7, 7, 5)],
    2.02,
    f,
    1,
    9,
    7,
  )
  return P(0, -6, 0)
}
function figure(b, id, side = 0, parent = '') {
  const [y, r, width, jaw, tilt, skin, cloth, curls, pose] = portraits[id]
  const stand = ['attendant', 'maitreya'].includes(id),
    shift = y - 155
  const china = parent === 'medicine' && id === 'attendant',
    nara = id === 'yakushi' || parent === 'yakushi',
    stone = id === 'mendut' || parent === 'mendut'
  const f = nara ? '#827461' : stone ? '#918572' : skin,
    c = nara ? '#645949' : stone ? '#776a58' : cloth
  const edge = stone ? '#b39e86' : nara ? '#978563' : giltEdge
  const budai = id === 'budai',
    formal = ['jade', 'pure', 'lingbao', 'laojun', 'guan', 'mazu', 'wen'].includes(id)
  const regal = formal || id === 'guanyin' || stand
  const ornament = regal || id === 'teacher'
  const g = stone && side ? (side < 0 ? 'turn' : 'earth') : pose
  const W = stand ? 31 : formal ? 70 : 76
  if (!formal && !budai && id !== 'thai' && !stone) halo(b, id, y, id === 'amida' ? '#d1a65c' : giltEdge)
  if (id === 'thai') {
    for (let k = 0; k < 3; k++) {
      const start = b.points.length
      pedestal(b, 86 - k * 6, 10, c, edge, false)
      for (let j = start + 1; j < b.points.length; j += 3) b.points[j] += k * 10
    }
  } else
    pedestal(
      b,
      W,
      stand ? 21 : stone ? 15 : 30,
      nara || stone ? c : formal ? '#69261b' : '#bc6424',
      edge,
      !formal && !nara,
    )
  if (stand) {
    b.form(
      [
        [16, 21, 17],
        [22, 32, 24],
        [32, 30, 18],
        [73, 25, 17, 0, side * 5],
        [103, 30, 22, 0, side * 7],
        [134, 32, 23, 0, side * 5],
        [155, 26, 21],
      ],
      c,
      44,
    )
    for (let j = -7; j <= 7; j++) {
      const a = j * 0.21
      trail(
        b,
        [
          [30 * sin(a), 18, 23 * cos(a)],
          [26 * sin(a) + side * 5, 72 + 7 * cos(a), 18 * cos(a)],
          [31 * sin(a) + side * 5, 106 + 10 * sin(a), 22 * cos(a)],
          [22 * sin(a), 148, 20 * cos(a)],
        ],
        2.2,
        j % 3 ? c : edge,
        23,
      )
    }
  } else if (stone || formal) {
    b.form(
      [
        [13, 0],
        [14, 56, 39],
        [26, 58, 38],
        [67, 53, 34],
        [84, 37, 29],
      ],
      c,
      40,
    )
    for (const s of pair) {
      b.cord(
        [
          [s * 18, 76, 0],
          [s * 29, 71, 24],
          [s * 32, 66, 42],
          [s * 30, 42, 47],
          [s * 30, 24, 46],
        ],
        (t) => 18 - 9 * t,
        c,
        1.12,
        14,
        18,
      )
      b.bead(s * 30, 21, 51, 10, 6, 16, stone ? f : ink, 16, 8)
      for (let j = -3; j < 4; j++)
        trail(
          b,
          [
            [s * 29 + j * 3, 25, 54 - j * j * 0.43],
            [s * 31 + 4 * j, 51, 60 - j * j * 0.44],
            [s * 31 + 3 * j, 67, 57 - j * j * 0.42],
          ],
          1.43,
          j === -3 ? edge : c,
        )
    }
  } else {
    b.form(
      [
        [28, 0],
        [29, 64, 43],
        [37, 71, 45],
        [49, 66, 41],
        [63, 38, 28],
        [68, 0],
      ],
      c,
      46,
    )
    for (const s of pair) {
      b.bead(s * 38, 49, 16, 36, 17, 27, c, 26, 15, s * 0.065)
      b.bead(s * 19, 47, 32, 42, 12, 15, c, 28, 12, s * 0.125)
      b.bead(s * 22, 60, 30, 19, 7, 10, f, 19, 9, s * 0.15)
      for (let j = 0; j < 4; j++) {
        let a = 31 + j * 3
        trail(
          b,
          [
            [s * 65, a + 11, 31],
            [s * 54, a + 1, 41],
            [s * 34, a - 1, 46],
            [s * 19, a + 3, 46],
            [s * 9, a + 13, 37],
          ],
          1.43,
          j === 0 ? edge : c,
          17,
        )
      }
    }
  }
  b.form(
    [
      [y - 38, 21, 17],
      [y - 26, 16, 17, 3],
      [y - 9, 15, 15, 4],
    ],
    f,
  )
  const contour = [
    [55, 36, 26],
    [68, 33, 25],
    [80, 30, 24],
    [95, 33, 25],
    [110, 39, 28],
    [119, 39, 27],
    [124, 35, 21],
    [129, 22, 17],
    [132, 13, 14],
  ]

  // A continuous garment edge follows the sloping shoulder. The pleats fade into the collar.
  const torso = (Y, a, puff = 0) => {
    let k = 1
    while (k < contour.length - 1 && Y > contour[k][0]) k++
    const left = contour[k - 1],
      right = contour[k],
      v = (Y - left[0]) / (right[0] - left[0])
    const w = left[1] * (1 - v) + right[1] * v,
      d = left[2] * (1 - v) + right[2] * v
    return [sin(a) * (w + puff), Y + shift, cos(a) * (d + puff)]
  }
  const hem = (a) =>
    formal || regal ? 106 + 24 * abs(sin(a)) : id === 'biro' ? 110 + 17 * abs(sin(a)) : 102 + 27 * sin(a)
  for (let j = 0; j <= 34; j++) {
    b.ring(70, b.points.length / 3, j, 1, (a) => [...torso(55 + (77 * j) / 34, a), f, 0.98])
  }
  for (let j = 0; j <= 48; j++) {
    b.ring(100, b.points.length / 3, j, 1, (a) => {
      const top = hem(a),
        t = j / 48,
        Y = 55 + (top - 55) * t
      const wave = sin(0.502 * (top - Y) + sin(a * 2))
      const lift = (1 - t) * 1.9 + 1.05 + 1.29 * wave * soft(t)
      return [...torso(Y, a, lift), j > 46 ? edge : c, 0.86 + wave * 0.146]
    })
  }
  for (const i of [0, 3.2, 11.1, 24, 36]) {
    const path = Array.from({ length: 32 }, (_, j) => {
      const a = (j / 31 - 0.5) * 2.64
      return torso(max(56, hem(a) - i), a, i === 0 ? 1.66 : 2.97)
    })
    trail(b, path, i === 0 ? 1.76 : 1.16, i === 0 || i === 11.1 ? edge : c, 34)
  }
  if (stand)
    for (const h of [0, 7, 14]) {
      trail(
        b,
        [
          [-29, 129 - h, 6],
          [-19, 115 - h, 20],
          [6, 106 - h, 24],
          [21, 107 - h, 18],
          [31, 117 - h, 0],
        ],
        1.8,
        edge,
        18,
      )
    }
  if (budai) b.bead(0, 76, 16, 38, 32, 27, f, 38, 20)
  if (budai) b.bead(0, 70, 43, 1.33, 1.68, 0.72, '#904626')
  for (const s of pair) {
    const y0 = shift
    const sleeve = [
      [s * 26, 117 + y0, 0],
      [s * 37, 111 + y0, 0],
      [s * 45, 90 + y0, 3],
      [s * 47, 74 + y0, 14],
    ]
    const sleeveColor =
      formal || s > 0 || regal || ['lingyin', 'biro', 'medicine', 'teacher', 'amida', 'silla'].includes(id) ? c : f
    b.cord(sleeve, (t) => 14 - 3 * t + 3 * sin(t * PI), sleeveColor, 1, 18, 21)
    b.bead(s * 28, 114 + y0, 0, 15.2, 13, 14.8, sleeveColor, 22, 14)
    const gesture = id === 'attendant' ? (china ? 'offering' : s === side ? 'hang' : 'offering') : g
    const wrist = hand(b, s, gesture, f, y)
    const elbow = sleeve.at(-1)
    const mid = [(elbow[0] + wrist[0]) * 0.51, (wrist[1] + elbow[1]) * 0.47, 32]
    b.cord([elbow, mid, wrist], (t) => 13 - 7 * t, f, 1, 14, 14)
    if (
      formal ||
      (!nara && s === 1 && id !== 'thai') ||
      ['biro', 'lingyin', 'silla', 'guanyin', 'teacher', 'amida', 'medicine'].includes(id)
    ) {
      const cuff = mid.map((a, i) => a * 0.54 + wrist[i] * 0.46)
      const path = [sleeve[0], sleeve[1], sleeve[2], elbow, mid, cuff]
      b.cord(path, (t) => 14 - 2 * t + 3 * soft(t), c, 1, 26, 22)
      b.bead(...cuff, 12.2, 11.7, 9.3, c, 19, 10)
      for (let j = 0; j < 4; j++) {
        const a = j * 3
        trail(
          b,
          [
            [s * (36 + j * 1.7), 111 - j * 5 + y0, 13],
            [s * (49 + j * 0.95), 88 - a + y0, 20],
            [s * 45, 70 - a * 0.42 + y0, 30],
            [cuff[0] + s * (7 + j), cuff[1] - 4 - j * 2, cuff[2] + 5],
          ],
          1.97,
          j === 0 ? edge : c,
          17,
        )
      }
    }
    if (regal || budai || id === 'bodhi') {
      const necklace = [
        [s * 20, y - 31, 12],
        [s * 24, y - 46, 25],
        [s * 19, y - 65, 30],
        [0, y - 78, budai ? 45 : 32],
      ]
      b.cord(necklace, 1.1, edge, 1, 15)
      for (let i = 0; i < 14; i++) {
        const t = (i / 14) * 3,
          k = Math.floor(t),
          q = t - k
        b.bead(
          ...necklace[k].map((a, j) => a * (1 - q) + necklace[k + 1][j] * q),
          2.1,
          2.1,
          2.1,
          budai ? '#583126' : i % 3 ? edge : id === 'bodhi' ? vermilion : jade,
          8,
          5,
        )
      }
    }
    if (formal || id === 'guanyin') {
      for (let j = 0; j < 3; j++) {
        const X = s * (44 - j * 6),
          Y = 103 - j * 17
        for (let k = 0; k < 6; k++)
          b.bead(
            X + 4 * sin((k * PI) / 3),
            Y + 4 * cos((k * PI) / 3),
            j ? 42 : 19,
            1.55,
            3.27,
            1.52,
            edge,
            7,
            4,
            (-k * PI) / 3,
          )
        b.bead(X, Y, j ? 42 : 19, 2.8, 2.8, 2.3, jade)
      }
    }
  }
  if (g === 'vessel')
    b.form(
      [
        [72, 0, 0, 43, 8],
        [75, 7, 7, 43, 8],
        [81, 9, 9, 43, 8],
        [83, 9.6, 9.6, 43, 8],
        [84, 0, 0, 43, 8],
      ],
      '#af5d1c',
    )
  if (g === 'scroll')
    b.cord(
      [
        [4, 73, 45],
        [24, 83, 45],
      ],
      3.23,
      cream,
    )
  if (g === 'pearl') b.bead(0, 106, 54, 8, 8, 8, cream)
  if (g === 'tablet')
    b.form(
      [
        [86, 6, 2, 52],
        [105, 7, 2, 53],
        [126, 7, 2, 56],
        [134, 0, 0, 56],
      ],
      id === 'mazu' ? jade : cream,
      10,
    )
  if (g === 'ruyi' || g === 'fan') {
    b.cord(
      [
        [0, 88, 50],
        [19, 117, 52],
        [22, 134, 50],
      ],
      2.4,
      jade,
    )
    if (g === 'fan') b.bead(24, 134, 49, 13, 17, 1.6, cream, 20, 10, -0.31)
    else for (let j = -1; j <= 1; j++) b.bead(22 + j * 5, 137 - j * j * 4, 50, 5, 6, 4, jade)
  }
  if (formal) {
    b.form(
      [
        [18, 16, 9, 50],
        [21, 43, 12, 49],
        [32, 48, 12, 47],
        [53, 49, 15, 45],
        [64, 51, 19, 38],
        [70, 43, 19, 30],
        [82, 31, 17, 13],
        [83, 0, 0, 12],
      ],
      c,
      54,
    )
    for (let i = -4; i <= 4; i++) {
      const x = i * 9
      trail(
        b,
        [
          [x, 22, 62 - i * i * 0.29],
          [x * 1.15, 39, 61 - i * i * 0.39],
          [x, 55, 60 - i * i * 0.32],
          [x * 0.7, 73, 46 - i * i * 0.32],
        ],
        1.43,
        i % 3 ? c : edge,
      )
    }
    b.form(
      [
        [19, 19, 1, 62],
        [22, 20, 2, 62],
        [66, 16, 2, 62],
        [79, 12, 1, 49],
      ],
      id === 'guan' ? jade : vermilion,
      28,
    )
    for (const s of pair)
      trail(
        b,
        [
          [s * 17, 18, 63],
          [s * 18, 25, 63],
          [s * 14, 63, 63],
          [s * 9, 79, 49],
        ],
        1.24,
        edge,
      )
    for (const rad of [9, 12]) circle(b, 0, 43, 65, rad, rad, 1, edge)
    for (let j = 0; j < 8; j++)
      b.bead(5 * sin((j * PI) / 4), 43 + 5 * cos((j * PI) / 4), 65, 1.65, 3.74, 1.65, edge, 7, 4, (-j * PI) / 4)
  }
  if (id === 'maitreya')
    b.cord(
      [
        [-32, 179, 51],
        [-13, 163, 43],
        [17, 143, 34],
        [45, 114, 40],
      ],
      3.31,
      vermilion,
    )
  if (china) {
    const X = side * 24
    b.cord(
      [
        [X, 174, 50],
        [X, 187, 51],
      ],
      1.45,
      honey,
    )
    b.bead(X, 194, 53, 9, 9, 4, side === -1 ? '#cf3426' : cream, 16, 9)
    circle(b, X, 194, 53, 9, 9, 1.12, edge)
  }
  head(b, stone && side ? 'guanyin' : id, y, r, width, jaw, tilt, f, nara || stone ? c : curls)
  if (stone && side) {
    b.form(
      [
        [y + 8, 24, 26, 4],
        [y + 12, 25, 26, 4],
        [y + 14, 23, 25, 4],
        [y + 27, 17, 18, 4],
        [y + 36, 15, 15],
        [y + 40, 13, 13],
        [y + 53, 4, 4],
        [y + 57, 0],
      ],
      c,
      26,
    )
    for (const s of pair) {
      circle(b, 23 * s, y - 9, 9, 4, 8, 1.4, edge)
      for (const a of [0, 6])
        trail(
          b,
          [
            [14 * s, y - 25, 18],
            [25 * s, y - 39 - a, 25],
            [17 * s, y - 47 - a, 29],
            [0, y - 54 - a, 28],
          ],
          1.84,
          edge,
        )
    }
    if (side === -1) {
      b.cord(
        [
          [-42, 93, 18],
          [-57, 121, 27],
          [-53, 152, 15],
        ],
        1.86,
        c,
      )
      for (let i = -3; i <= 3; i++) b.bead(-53 + 3 * i, 151 + 6 * cos(i * 0.68), 17, 3, 9, 3, f, 9, 6, -i * 0.43)
    } else {
      b.cord(
        [
          [36, 63, 44],
          [44, 97, 43],
          [41, 135, 34],
        ],
        2.8,
        c,
      )
      b.bead(41, 136, 34, 8, 16, 8, f)
    }
  }
  if (ornament && !stone && !nara) dressHead(b, id, y, f, curls)
  if (nara && stand) b.bead(0, y + 26, 0, 14, 18, 14, c)
}

function sleeping(b) {
  const c = '#e4a030',
    f = '#ffc954'
  b.form(
    [
      [0, 0],
      [1, 235, 47],
      [7, 232, 46],
      [14, 227, 42],
      [17, 0],
    ],
    '#944622',
    54,
  )
  for (let j = 0; j < 70; j++)
    b.bead(227 * sin((j * turns) / 70), 11, 45 * cos((j * turns) / 70), 7, 4.8, 4.8, giltEdge)
  b.cord(
    [
      [-124, 56, 2],
      [-66, 52, -2],
      [10, 44, -1],
      [85, 38, -3],
      [191, 32, -4],
    ],
    (t) => 34 - 18 * t,
    c,
    1.04,
    30,
    28,
  )
  b.bead(-108, 56, 2, 56, 42, 38, c, 30, 16, 0.09)
  b.cord(
    [
      [-112, 81, 1],
      [-42, 69, 24],
      [36, 58, 24],
      [97, 48, 22],
    ],
    (t) => 12 - 5 * t,
    f,
    1,
    20,
    16,
  )
  b.bead(109, 47, 22, 20, 6, 8, f, 16, 10, -0.09)
  for (let i = 0; i < 4; i++)
    b.cord(
      [
        [108, 48, 16 + i * 3],
        [137 - i, 45, 16 + i * 3],
      ],
      1.65,
      f,
    )
  for (let i = 0; i < 14; i++)
    trail(
      b,
      [
        [-111 + 16 * i, 80 - 2 * i, -17],
        [-122 + 16 * i, 59 - i, 37 - i],
        [-109 + 16 * i, 29, 17 - i],
      ],
      2.09,
      c,
    )
  for (const h of [26, 52]) {
    b.cord(
      [
        [69, h, -4],
        [135, h, -5],
        [190, h, -5],
      ],
      (t) => 15 - 6 * t,
      c,
      1,
      16,
      14,
    )
    b.bead(201, h, 9, 13, 12, 29, f, 20, 10)
    b.bead(212, h, 9, 2, 10, 24, ink, 18, 9)
    for (let i = 0; i < 5; i++) b.bead(202, h - 7 + i * 3.8, 37, 9, 2.23, 5 - i * 0.6, f)
    for (let i = -2; i <= 2; i++)
      for (let j = -1; j <= 1; j++) b.bead(214, h + j * 4, 9 + 8 * i, 1, 1.6, 2.9, cream, 7, 5)
  }
  b.bead(-174, 28, 0, 32, 15, 29, '#d0882a', 20, 9)
  b.cord(
    [
      [-116, 49, 3],
      [-143, 25, 27],
      [-183, 45, 33],
      [-171, 59, 11],
    ],
    10,
    f,
    1,
    19,
    14,
  )
  b.bead(-137, 70, 4, 30, 24, 23, f)
  b.bead(-174, 56, 18, 12, 6, 14, f, 16, 9, 0.37)
  for (let j = 0; j < 4; j++)
    trail(
      b,
      [
        [-180 + j * 2, 51, 21],
        [-181 + j * 2, 59, 25],
        [-172 + j * 2, 65, 25],
      ],
      1.7,
      f,
    )

  const start = b.points.length
  head(b, 'thai', 0, 31, 0.9, 0.83, 0.09, f, c)
  for (let i = start; i < b.points.length; i += 3) {
    const [x, y] = [b.points[i], b.points[i + 1]]
    b.points[i] = -161 + 0.38 * x - 0.925 * y
    b.points[i + 1] = 78 + 0.925 * x + 0.38 * y
  }
}
export function consecratedModel(study) {
  const b = new Carving()
  const triad = ['medicine', 'yakushi', 'threePure', 'threeTimes', 'mendut'].includes(study)
  const parts = []
  const member = (id, scale, dx, side) => {
    const start = b.points.length
    if (id === 'reclining') sleeping(b)
    else figure(b, id, side, study)
    for (let i = start; i < b.points.length; i += 3) {
      b.points[i] = dx + scale * b.points[i]
      b.points[i + 1] *= scale
      b.points[i + 2] *= scale
    }
    parts.push({ id, side, start: start / 3, count: (b.points.length - start) / 3 })
  }
  member(study === 'threePure' ? 'pure' : study === 'threeTimes' ? 'viet' : study, 1, 0, 0)
  if (triad) {
    const types = {
      threePure: ['lingbao', 'laojun'],
      threeTimes: ['past', 'future'],
      mendut: ['mendut', 'mendut'],
    }
    for (const s of pair) {
      const secondary = types[study]?.[s < 0 ? 0 : 1] ?? 'attendant'
      member(
        secondary,
        study === 'mendut' ? 0.74 : secondary === 'attendant' ? 0.697 : 0.91,
        s * (secondary === 'attendant' ? 114 : study === 'mendut' ? 139 : 154),
        s,
      )
    }
  }
  const mesh = b.build(gilt)
  const geo = mesh.geometry
  geo.computeBoundingBox()
  const bounds = geo.boundingBox
  const w = bounds.max.x - bounds.min.x,
    h = bounds.max.y - bounds.min.y
  const scale = Math.min(2.22 / h, 2.64 / w)
  geo.translate(-(bounds.min.x + bounds.max.x) / 2, -bounds.min.y, 0)
  geo.scale(scale, scale, scale)
  geo.computeBoundingBox()
  mesh.name = study
  mesh.userData.members = parts
  const profile = portraits[parts[0].id]
  mesh.userData.face =
    study === 'reclining'
      ? { x: -162 / h, y: 78 / h, zoom: 5.1 }
      : { x: 0, y: profile[0] / h, zoom: triad ? 4.35 : profile[0] > 200 ? 3.9 : 3.15 }
  return mesh
}
