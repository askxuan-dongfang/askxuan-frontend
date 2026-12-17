// Two entirely new meshes. Normalized outlines based on the published front elevations.
// The backs and hidden planes are interpretations. The photographs are not used as textures.
import { Carving } from '../carving.js'
import { writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { Color } from 'three'
const tau = 2 * Math.PI
const petal = (t) => Math.sin(t * Math.PI) ** 0.62
const copper = '#9e512a',
  umber = '#50231c',
  lacquer = '#6a3024',
  gold = '#d7934f',
  pale = '#f2b76d',
  black = '#34241d'
function effigy(b, x, y, z, size, tone, shadow) {
  // The brow and eyelids sit just above the cheek surface rather than floating in front of it.
  const p = (u, v, w) => [x + u * size, y + v * size, z + w * size]
  b.form(
    [
      [-0.95, 0.1, 0.19, 0.21],
      [-0.87, 0.34, 0.37, 0.13],
      [-0.68, 0.575, 0.536, 0.077],
      [-0.39, 0.717, 0.674, 0.036],
      [-0.074, 0.753, 0.73, 0.032],
      [0.205, 0.744, 0.732, 0.01],
      [0.57, 0.695, 0.641, -0.017],
      [0.842, 0.476, 0.455, -0.049],
      [0.961, 0.032, 0.03, -0.04],
    ].map(([a, c, d, e]) => [y + size * a, c * size, d * size, z + e * size, x]),
    tone,
    32,
  )
  for (const side of [-1, 1]) {
    b.bead(...p(0.75 * side, -0.164, 0), 0.118 * size, 0.331 * size, 0.114 * size, tone, 10, 8, -side * 0.134)
    b.cord(
      [
        p(side * 0.075, 0.074, 0.767),
        p(side * 0.246, 0.14, 0.724),
        p(side * 0.38, 0.142, 0.651),
        p(side * 0.547, 0.075, 0.508),
      ],
      (t) => size * 0.039 * petal(t),
      shadow,
      0.54,
      13,
    )
    b.cord(
      [
        p(side * 0.077, -0.149, 0.766),
        p(side * 0.24, -0.17, 0.724),
        p(side * 0.388, -0.128, 0.655),
        p(side * 0.485, -0.092, 0.595),
      ],
      (t) => size * 0.027 * petal(t),
      black,
      0.73,
      12,
    )
    b.cord(
      [p(side * 0.093, -0.127, 0.755), p(side * 0.243, -0.103, 0.717), p(side * 0.414, -0.073, 0.641)],
      (t) => size * 0.034 * petal(t),
      tone,
      1,
      10,
    )
    b.bead(...p(side * 0.113, -0.376, 0.701), size * 0.076, size * 0.046, size * 0.072, tone)
  }
  b.cord(
    [p(0, 0.117, 0.742), p(0, -0.136, 0.767), p(0, -0.336, 0.76), p(0, -0.394, 0.692)],
    (t) => size * (0.047 + petal(t) * 0.06),
    tone,
    1.35,
    13,
    10,
  )
  b.cord(
    [p(-0.213, -0.515, 0.633), p(0, -0.554, 0.653), p(0.213, -0.515, 0.633)],
    (t) => size * 0.026 * petal(t),
    shadow,
    1,
    13,
  )
  b.bead(...p(0, -0.575, 0.628), 0.125 * size, 0.031 * size, 0.036 * size, tone)
  b.bead(...p(0, 0.206, 0.763), 0.026 * size, 0.026 * size, 0.02 * size, gold)
}
function javanese() {
  const b = new Carving()
  const base = '#6c6951',
    alloy = '#8e886a',
    rim = '#a39472',
    dark = '#3f4335'
  b.form(
    [
      [0, 0.01],
      [0.002, 0.32, 0.267],
      [0.017, 0.329, 0.274],
      [0.05, 0.325, 0.267],
      [0.058, 0.306, 0.245],
      [0.084, 0.311, 0.25],
      [0.088, 0.287, 0.223],
      [0.134, 0.24, 0.193],
      [0.163, 0.235, 0.186],
      [0.25, 0.288, 0.248],
      [0.279, 0.282, 0.245],
      [0.286, 0.04],
    ],
    base,
    64,
  )
  for (const [h, w] of [
    [0.025, 0.326],
    [0.056, 0.322],
    [0.081, 0.313],
    [0.167, 0.254],
    [0.244, 0.294],
    [0.279, 0.287],
  ])
    b.form(
      [
        [h - 0.003, w, w * 0.83],
        [h, w + 0.003, w * 0.83 + 0.003],
        [h + 0.005, w, w * 0.83],
      ],
      rim,
      48,
    )
  for (let i = 0; i < 20; i++) {
    const a = (i * tau) / 20,
      s = Math.sin(a),
      c = Math.cos(a)
    for (const sign of [-1, 1]) {
      b.cord(
        [
          [s * 0.239, 0.159, c * 0.192],
          [s * 0.286, 0.165 + sign * 0.039, c * 0.229],
          [s * (sign === -1 ? 0.313 : 0.302), 0.165 + sign * 0.086, c * 0.252],
        ],
        (t) => 0.049 * petal(t),
        sign === 1 ? alloy : base,
        0.42,
        8,
        8,
      )
      b.cord(
        [
          [s * 0.264, 0.166 + sign * 0.009, c * 0.21],
          [s * 0.302, 0.165 + sign * 0.041, c * 0.247],
          [s * 0.309, 0.165 + sign * 0.078, c * 0.251],
        ],
        (t) => 0.0038 * petal(t),
        rim,
        0.67,
        8,
        5,
      )
    }
  }
  for (let j = 0; j < 80; j++) {
    const a = (j * tau) / 80
    b.bead(0.289 * Math.sin(a), 0.257, 0.241 * Math.cos(a), 0.008, 0.008, 0.008, rim, 7, 4)
  }
  b.form(
    [
      [0.312, 0.101, 0.072],
      [0.409, 0.094, 0.084],
      [0.479, 0.078, 0.062],
      [0.546, 0.089, 0.077],
      [0.619, 0.125, 0.083],
      [0.659, 0.123, 0.079],
      [0.693, 0.088, 0.061],
      [0.708, 0.046, 0.041],
      [0.755, 0.04, 0.039],
    ],
    alloy,
    42,
  )
  for (const s of [-1, 1]) {
    b.bead(s * 0.122, 0.338, 0.015, 0.147, 0.072, 0.152, alloy, 27, 14, -s * 0.08)
    b.cord(
      [
        [s * 0.215, 0.393, 0.019],
        [s * 0.114, 0.398, 0.097],
        [s * 0.012, 0.347, 0.103],
        [-s * 0.134, 0.298, 0.139],
      ],
      (t) => 0.031 * petal(t),
      alloy,
      1.1,
      22,
      12,
    )
    b.bead(0.083 * s, 0.605, 0.058, 0.049, 0.047, 0.022, alloy, 14, 8)
    b.bead(0.056 * s, 0.614, 0.079, 0.006, 0.005, 0.005, dark, 9, 7)
    b.cord(
      [
        [s * 0.058, 0.699, -0.021],
        [s * 0.127, 0.65, -0.039],
        [s * 0.093, 0.538, -0.072],
        [s * 0.031, 0.411, -0.063],
      ],
      (t) => 0.005 * petal(t),
      rim,
      1,
      14,
    )
  }
  for (let i = 0; i < 4; i++)
    b.cord(
      [
        [0.097 + i * 0.009, 0.677, 0.033],
        [0.044 + i * 0.012, 0.606, 0.083],
        [-0.034 + i * 0.01, 0.562 - i * 0.003, 0.072],
        [-0.077, 0.527 - 0.012 * i, 0.024],
      ],
      (t) => 0.004 * petal(t),
      i === 0 ? rim : base,
      0.81,
      18,
    )
  b.cord(
    [
      [-0.071, 0.657, 0],
      [-0.123, 0.647, -0.002],
      [-0.151, 0.58, 0.011],
      [-0.173, 0.545, 0.048],
      [-0.181, 0.571, 0.132],
    ],
    (t) => 0.034 + 0.013 * Math.sin(t * tau * 0.64 + 0.46),
    alloy,
    0.92,
    22,
    16,
  )
  b.cord(
    [
      [0.078, 0.656, 0],
      [0.132, 0.625, 0.012],
      [0.151, 0.467, 0.038],
      [0.115, 0.44, 0.101],
      [0.051, 0.448, 0.145],
    ],
    (t) => 0.036 + 0.012 * Math.sin(t * Math.PI + 0.54),
    alloy,
    1,
    22,
    15,
  )
  b.bead(0.034, 0.449, 0.146, 0.053, 0.018, 0.034, alloy, 16, 9, -0.12)
  for (let i = 0; i < 4; i++) b.bead(-0.004, 0.452, 0.125 + 0.013 * i, 0.042, 0.009, 0.01, alloy, 11, 6, 0.07)
  b.bead(0.051, 0.474, 0.156, 0.03, 0.011, 0.012, alloy, 12, 7, -0.46)
  b.bead(-0.177, 0.575, 0.137, 0.032, 0.049, 0.019, alloy, 16, 9, 0.11)
  for (let i = 0; i < 3; i++)
    b.cord(
      [
        [-0.201 + i * 0.014, 0.599, 0.142],
        [-0.21 + i * 0.015, 0.634, 0.15],
        [-0.216 + i * 0.016, 0.657 + 0.01 * i, 0.156],
      ],
      (t) => 0.008 * (1 - t ** 6),
      alloy,
      1,
      11,
      7,
    )
  b.cord(
    [
      [-0.164, 0.604, 0.147],
      [-0.164, 0.634, 0.145],
      [-0.147, 0.64, 0.143],
      [-0.143, 0.613, 0.146],
      [-0.153, 0.592, 0.157],
    ],
    0.0065,
    alloy,
    1,
    14,
    8,
  )
  b.cord(
    [
      [0, 0.046, -0.185],
      [0, 0.375, -0.151],
      [0, 0.612, -0.122],
      [0, 0.758, -0.107],
    ],
    0.011,
    base,
  )
  b.cord(
    Array.from({ length: 49 }, (_, j) => [
      0.131 * Math.sin((j * tau) / 48),
      0.834 + 0.161 * Math.cos((j * tau) / 48),
      -0.094,
    ]),
    0.011,
    base,
    1,
    56,
    9,
  )
  effigy(b, 0, 0.785, 0.004, 0.086, alloy, dark)
  for (const s of [-1, 1])
    b.cord(
      [
        [s * 0.062, 0.802, 0.005],
        [s * 0.074, 0.769, 0.002],
        [s * 0.069, 0.724, 0.006],
        [s * 0.056, 0.751, 0.008],
      ],
      0.0068,
      alloy,
      1,
      16,
    )
  for (let j = 0; j < 7; j++) {
    const n = 24 - j * 3,
      r = 0.063 - 0.00148 * j * j
    for (let i = 0; i < n; i++) {
      const a = ((i + j * 0.41) * tau) / n
      b.bead(
        r * Math.sin(a),
        0.821 + j * 0.014 - 0.014 * (1 - Math.cos(a)),
        r * Math.cos(a) - 0.004,
        0.011,
        0.012,
        0.011,
        base,
        8,
        5,
      )
    }
  }
  return b
}
function butThap() {
  const b = new Carving()
  b.form(
    [
      [0, 0.15, 0.099],
      [0.02, 0.207, 0.122],
      [0.06, 0.2, 0.13],
      [0.12, 0.144, 0.101],
      [0.141, 0.173, 0.119],
      [0.165, 0.164, 0.107],
      [0.179, 0.116, 0.093],
      [0.204, 0.124, 0.097],
      [0.228, 0.096, 0.078],
      [0.249, 0.076, 0.061],
      [0.282, 0.173, 0.13],
      [0.313, 0.179, 0.146],
      [0.337, 0.141, 0.11],
    ],
    lacquer,
    8,
  )
  for (const [y, r] of [
    [0.032, 0.214],
    [0.118, 0.163],
    [0.15, 0.181],
    [0.2, 0.128],
    [0.281, 0.18],
    [0.312, 0.188],
    [0.334, 0.163],
  ]) {
    b.form(
      [
        [y - 0.004, r, r * 0.784],
        [y, r + 0.005, r * 0.784 + 0.004],
        [y + 0.004, r, r * 0.784],
      ],
      gold,
      32,
    )
  }
  for (const s of [-1, 1])
    for (let j = 0; j < 3; j++)
      b.cord(
        [
          [s * 0.031, 0.211, 0.029],
          [s * (0.052 + j * 0.011), 0.228, 0.073],
          [s * (0.072 + j * 0.011), 0.245, 0.058],
          [s * 0.115, 0.265, 0.039],
        ],
        (t) => 0.014 * petal(t),
        gold,
        1,
        10,
      )
  for (let j = 0; j < 22; j++) {
    const a = (tau * j) / 22,
      si = Math.sin(a),
      co = Math.cos(a)
    for (const level of [0, 1]) {
      const r = 0.162 + level * 0.014,
        h = 0.265 + level * 0.026
      b.bead(r * si, h, r * 0.804 * co, 0.023, 0.026, 0.024, level ? gold : copper, 9, 7)
      b.bead((r + 0.019) * si, h, (r * 0.804 + 0.019) * co, 0.009, 0.013, 0.011, level ? pale : gold, 7, 5)
    }
    b.cord(
      [
        [si * 0.17, 0.034, co * 0.136],
        [0.177 * si, 0.079, 0.14 * co],
        [si * 0.14, 0.116, co * 0.106],
      ],
      (t) => 0.015 * petal(t),
      gold,
      0.55,
      8,
    )
  }
  // A field of small gilt palm motifs, separate from the 42 arm silhouettes.
  const cy = 0.636,
    rad = 0.305
  for (let ring = 0; ring < 3; ring++) {
    const r = rad - ring * 0.007
    b.cord(
      Array.from({ length: 73 }, (_, j) => [
        r * Math.sin((j * tau) / 72),
        cy + r * Math.cos((j * tau) / 72),
        -0.083,
      ]),
      0.004,
      ring === 1 ? gold : umber,
      1,
      84,
    )
  }
  for (let j = 0; j < 12; j++) {
    const n = 48 + j * 6,
      r = 0.09 + j * 0.0181
    for (let i = 0; i < n; i++) {
      const a = (tau * (i + j * 0.25)) / n
      const si = Math.sin(a),
        co = Math.cos(a)
      b.cord(
        [
          [si * (r - 0.016), cy + co * (r - 0.016), -0.085],
          [si * r, cy + co * r, -0.066],
          [si * (r + 0.009), cy + co * (r + 0.009), -0.067],
        ],
        (t) => 0.006 * (0.82 + petal(t) * 0.41),
        j % 3 ? copper : gold,
        0.79,
        4,
        5,
      )
      b.bead(si * r, cy + co * r, -0.059, 0.0035, 0.0034, 0.0038, pale, 5, 3)
    }
  }
  for (const side of [-1, 1]) {
    for (let j = 0; j < 19; j++) {
      const a = 0.4 + (2.09 * j) / 18,
        r = 0.248 + 0.014 * Math.cos(j * 1.25),
        x = side * Math.sin(a) * r,
        y = 0.589 + Math.cos(a) * r
      const joint = [side * (0.095 + 0.078 * Math.sin(a)), 0.56 + 0.153 * Math.cos(a), -0.006 + (j % 3) * 0.03]
      const hand = [x, y, 0.019 + (j % 3) * 0.027]
      b.cord(
        [[side * 0.064, 0.545, -0.035], joint, hand],
        (t) => 0.009 + 0.008 * Math.sin(t * Math.PI),
        copper,
        1,
        13,
        8,
      )
      b.bead(x, y, hand[2], 0.014, 0.019, 0.009, gold, 9, 7, -side * a)
      for (let f = 0; f < 4; f++) {
        const u = x + 0.006 * (f - 1.5) * Math.cos(a)
        b.cord(
          [
            [u, y, hand[2]],
            [u + side * 0.021 * Math.sin(a), y + 0.019 * Math.cos(a), hand[2] + 0.005],
            [u + side * 0.034 * Math.sin(a), y + 0.033 * Math.cos(a) + 0.006 * (f % 2), hand[2] + 0.015],
          ],
          (t) => 0.003 * (1 - t ** 6),
          gold,
          1,
          6,
          5,
        )
      }
    }
    b.bead(0.076 * side, 0.375, 0.003, 0.103, 0.059, 0.109, copper, 24, 12)
    b.cord(
      [
        [side * 0.062, 0.595, 0.009],
        [side * 0.099, 0.502, 0.012],
        [side * 0.074, 0.433, 0.069],
        [0, 0.418, 0.101],
      ],
      0.018,
      copper,
      0.91,
      14,
    )
    b.cord(
      [
        [side * 0.075, 0.579, 0.012],
        [side * 0.101, 0.495, 0.087],
        [side * 0.011, 0.538, 0.126],
      ],
      0.019,
      gold,
      0.93,
      13,
    )
    b.bead(0.011 * side, 0.557, 0.127, 0.01, 0.027, 0.016, gold, 12, 9)
    for (let k = 0; k < 4; k++)
      b.bead(0.008 * side, 0.581, 0.115 + k * 0.008, 0.004, 0.023 - k * 0.001, 0.005, gold, 7, 5)
    for (let i = 0; i < 6; i++)
      b.cord(
        [
          [side * 0.035, 0.413, 0.121],
          [side * (0.068 + i * 0.009), 0.374, 0.107],
          [side * (0.101 + i * 0.009), 0.342, 0.085],
        ],
        (t) => 0.005 * petal(t),
        gold,
        1,
        9,
      )
  }
  b.form(
    [
      [0.346, 0.047, 0.041],
      [0.392, 0.087, 0.052],
      [0.484, 0.066, 0.053],
      [0.554, 0.082, 0.058],
      [0.598, 0.097, 0.059],
      [0.624, 0.043, 0.038],
      [0.644, 0.022, 0.021],
      [0.676, 0.025, 0.023],
    ],
    copper,
    32,
  )
  for (const s of [-1, 1])
    for (let i = 0; i < 6; i++)
      b.cord(
        [
          [s * (0.056 + i * 0.007), 0.614, 0.017],
          [s * (0.051 + i * 0.006), 0.549, 0.048],
          [s * (0.041 + i * 0.006), 0.461, 0.049],
          [s * (0.09 + i * 0.005), 0.38, 0.07],
        ],
        (t) => 0.004 * petal(t),
        i % 2 ? gold : umber,
        1,
        13,
      )
  effigy(b, 0, 0.677, 0.029, 0.059, gold, umber)
  for (const s of [-1, 1]) effigy(b, 0.048 * s, 0.679, 0, 0.038, copper, umber)
  for (let i = 0; i < 3; i++) {
    const h = 0.733 + 0.064 * i,
      r = 0.055 - 0.013 * i
    b.form(
      [
        [h, r * 0.88, 0.066],
        [h + 0.026, r, 0.065],
        [h + 0.04, r * 0.63, 0.045],
      ],
      lacquer,
      18,
    )
    const n = 3 - i
    for (let k = 0; k < n; k++) effigy(b, (k - (n - 1) / 2) * 0.042, h + 0.041, 0.029, 0.026, gold, umber)
    for (const k of [-1, 1]) b.bead(k * r, h + 0.026, 0.063, 0.012, 0.019, 0.015, gold)
  }
  for (let i = 0; i < 2; i++) effigy(b, 0, 0.942 + i * 0.033, 0.003, 0.017, gold, umber)
  b.form(
    [
      [0.929, 0.043, 0.038],
      [0.942, 0.091, 0.071],
      [0.959, 0.063, 0.049],
      [0.981, 0.019, 0.018],
      [0.995, 0],
    ],
    copper,
    20,
  )
  return b
}
for (const [key, sculpt] of [
  ['java194', javanese],
  ['viet370', butThap],
]) {
  const b = sculpt(),
    v = Float32Array.from(b.points),
    faces = Uint32Array.from(b.faces)
  const c = new Color(),
    colors = new Uint8Array(v.length)
  for (let i = 0; i < v.length; i += 3) {
    c.fromArray(b.colors, i).convertLinearToSRGB()
    colors[i] = Math.min(255, c.r * 255 + 0.5)
    colors[i + 1] = Math.min(255, c.g * 255 + 0.5)
    colors[i + 2] = Math.min(255, c.b * 255 + 0.5)
    const y = v[i + 1]
    v[i + 1] = -v[i + 2]
    v[i + 2] = y
  }
  writeFileSync(
    join(process.argv[2], key + '.study'),
    Buffer.concat([
      Buffer.from(Uint32Array.of(v.length / 3, faces.length / 3).buffer),
      Buffer.from(v.buffer),
      Buffer.from(faces.buffer),
      Buffer.from(colors),
    ]),
  )
}
