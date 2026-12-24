import * as T from 'three'
import { Carving } from '../carving.js'

const material = new T.MeshStandardMaterial({ vertexColors: true, side: T.DoubleSide, roughness: 0.72 })
const white = '#fff2d6',
  gold = '#ffbe56',
  dark = '#492633'
const tau = Math.PI * 2

function attach(shape, parent, name) {
  const mesh = shape.build(material)
  mesh.name = name
  mesh.castShadow = false
  mesh.receiveShadow = true
  delete mesh.userData.carved // shared by all clones of this template
  parent.add(mesh)
  return mesh
}

// Sleeve hangs along -Y, pivoting at the shoulder. Local +X points outward.
export function restingSleeve(person) {
  const { sleeve = person.cloth, trim, skin } = person
  const shape = new Carving()
  const wide = person.country === '日本' || person.country === '韩国'
  const r = wide ? 0.109 : 0.086
  shape.form(
    [
      [-0.278, 0.068, 0.067],
      [-0.265, r, 0.095],
      [-0.245, r + 0.002, 0.1],
      [-0.195, r, 0.096],
      [-0.11, 0.079, 0.084],
      [-0.035, 0.078, 0.077],
      [0.009, 0.072, 0.071],
      [0.04, 0.059, 0.058],
      [0.057, 0.039, 0.04],
      [0.064, 0.002, 0.003],
    ],
    sleeve,
    20,
  )
  shape.form(
    [
      [-0.286, 0.053, 0.058],
      [-0.28, 0.074, 0.076],
      [-0.262, 0.078, 0.079],
    ],
    white,
    18,
  )
  shape.form(
    [
      [-0.274, 0.075, 0.078],
      [-0.266, r + 0.002, 0.097],
      [-0.248, r + 0.004, 0.103],
      [-0.244, r, 0.1],
    ],
    trim,
    20,
  )
  shape.bead(0.002, -0.31, 0.003, 0.045, 0.064, 0.049, skin, 15, 11)
  shape.bead(-0.019, -0.315, 0.042, 0.023, 0.035, 0.022, skin, 10, 7, 0.19)
  for (let i = -1; i <= 1; i++)
    shape.bead(0.002, -0.344 + 0.004 * i * i, 0.025 * i, 0.035, 0.031, 0.017, skin, 9, 6)
  const mesh = shape.build(material)
  mesh.castShadow = false
  mesh.receiveShadow = true
  delete mesh.userData.carved
  return mesh
}

// Retain the shading on the sculpt instead of replacing it with a solid colour.
function dye(group, from, to) {
  const src = new T.Color(from),
    dest = new T.Color(to)
  group.traverse((o) => {
    if (!o.isMesh) return
    o.material = o.material.clone()
    o.material.color.setRGB(dest.r / src.r, dest.g / src.g, dest.b / src.b)
  })
}
function petalCluster(shape, x, y, z, r, col) {
  for (let k = 0; k < 5; k++) {
    const a = (k * tau) / 5
    shape.bead(
      x - Math.sin(a) * r * 0.53,
      y + Math.cos(a) * r * 0.53,
      z,
      r * 0.345,
      r * 0.51,
      r * 0.23,
      col,
      10,
      6,
      a,
    )
  }
  shape.bead(x, y, z + r * 0.15, r * 0.28, r * 0.28, r * 0.22, gold, 10, 7)
}
function bun(shape, x, y, z, r, hair) {
  shape.bead(x, y, z, r, 0.88 * r, r, hair, 22, 14)
}
function glasses(shape, x) {
  const line = []
  for (let j = 0; j <= 24; j++) {
    const a = (j / 24) * tau
    line.push([
      x + 0.122 * Math.cos(a),
      -0.013 + 0.111 * Math.sin(a),
      0.349 - 0.029 * Math.sign(x) * Math.cos(a),
    ])
  }
  shape.cord(line, 0.009, '#713917', 1, 38, 7)
}

// Coordinates are relative to the eye line and follow the head through bows.
function hairStyle(head, node, id, person) {
  const { hair } = person
  const shape = new Carving()
  node('Chignon_·_发髻').visible = false
  node('Knot_·_发绳').visible = false
  const bow = node('Streamers_·_发带')
  if (bow) bow.visible = false
  const flower = node('Magnolia_·_玉兰')
  if (flower) flower.visible = false
  const fringe = node('Fringe_·_刘海')
  const source = person.base === 2 ? '#42292d' : '#683426'
  dye(node('Cap_·_发底'), source, hair)
  dye(fringe, source, hair)
  if (id === 3) {
    // Tucked sides, a gilt comb and plum blossom.
    fringe.scale.set(-0.94, 0.98, 0.98)
    bun(shape, 0.17, -0.038, -0.35, 0.186, hair)
    for (const side of [-1, 1])
      shape.bead(side * 0.325, 0.155, 0.035, 0.123, 0.213, 0.209, hair, 21, 15, -0.245 * side)
    for (let i = 0; i < 4; i++)
      shape.cord(
        [
          [0.245 + 0.035 * i, 0.39, 0.313],
          [0.259 + 0.032 * i, 0.285, 0.309],
          [0.269 + 0.031 * i, 0.229, 0.277],
        ],
        0.009,
        gold,
        1,
        6,
      )
    petalCluster(shape, 0.283, 0.385, 0.335, 0.097, white)
    petalCluster(shape, 0.372, 0.321, 0.267, 0.057, '#ffaea6')
    petalCluster(shape, 0.213, 0.397, 0.366, 0.044, '#f89b9c')
  } else if (id === 4) {
    // Short, side-parted fringe with one lifted wave.
    fringe.scale.set(-0.945, 0.932, 0.973)
    fringe.position.y = 0.06
    shape.cord(
      [
        [-0.218, 0.392, 0.216],
        [-0.168, 0.504, 0.205],
        [-0.043, 0.564, 0.124],
        [0.071, 0.571, 0.048],
        [0.136, 0.629, -0.001],
      ],
      (t) => 0.055 * Math.sin(Math.PI * t) ** 0.85,
      hair,
      1.02,
      26,
      12,
    )
    shape.cord(
      [
        [0.124, 0.35, 0.306],
        [0.221, 0.326, 0.346],
        [0.265, 0.249, 0.307],
        [0.246, 0.174, 0.274],
      ],
      (t) => 0.047 * Math.sin(Math.PI * t) ** 0.67,
      hair,
      0.96,
      22,
      10,
    )
  } else if (id === 5) {
    // Low swept bun with a single jasmine flower.
    fringe.scale.set(0.969, 0.943, 1)
    fringe.position.y = 0.04
    bun(shape, -0.333, -0.045, -0.192, 0.164, hair)
    shape.cord(
      [
        [-0.31, 0.276, 0.202],
        [-0.363, 0.103, 0.153],
        [-0.394, 0.007, 0.061],
        [-0.389, -0.108, 0.065],
      ],
      (t) => 0.055 * Math.sin(Math.PI * t) ** 0.4,
      hair,
      1,
      15,
      9,
    )
    petalCluster(shape, -0.366, 0.103, 0.23, 0.105, white)
    shape.bead(0.339, -0.116, 0.087, 0.025, 0.026, 0.022, gold)
  } else if (id === 6) {
    // A nón lá with a curved brim, fine ribs and a dark binding.
    fringe.scale.set(0.937, 0.862, 0.925)
    fringe.position.y = 0.015
    shape.form(
      [
        [0.369, 0.56, 0.565, -0.026],
        [0.382, 0.578, 0.58, -0.026],
        [0.436, 0.489, 0.494, -0.026],
        [0.606, 0.199, 0.197, -0.026],
        [0.701, 0.042, 0.044, -0.026],
        [0.708, 0.008, 0.009, -0.026],
      ],
      '#eabb70',
      58,
    )
    shape.form(
      [
        [0.362, 0.005, 0.006, -0.026],
        [0.36, 0.556, 0.56, -0.026],
        [0.372, 0.585, 0.586, -0.026],
        [0.387, 0.581, 0.584, -0.026],
        [0.391, 0.561, 0.566, -0.026],
      ],
      '#ad612d',
      58,
    )
    for (let i = 0; i < 14; i++) {
      const a = (i * tau) / 14
      shape.cord(
        [
          [0.03 * Math.sin(a), 0.707, 0.03 * Math.cos(a) - 0.026],
          [0.334 * Math.sin(a), 0.53, 0.342 * Math.cos(a) - 0.026],
          [0.565 * Math.sin(a), 0.394, 0.571 * Math.cos(a) - 0.026],
        ],
        0.0034,
        '#f7db9d',
        1,
        6,
        4,
      )
    }
    shape.bead(0, 0.709, -0.026, 0.039, 0.022, 0.039, '#b36539', 14, 8)
  } else if (id === 7) {
    fringe.scale.set(-0.973, 0.995, 0.965)
    shape.bead(0, 0.209, 0.348, 0.021, 0.024, 0.018, '#b72631', 14, 9)
    for (const s of [-1, 1]) {
      shape.bead(s * 0.34, -0.102, 0.083, 0.035, 0.035, 0.027, gold, 12, 8)
      shape.bead(s * 0.343, -0.148, 0.083, 0.02, 0.03, 0.02, '#ffda81')
    }
    shape.bead(-0.301, 0.024, -0.091, 0.13, 0.25, 0.183, hair, 18, 12)
    for (let k = 0; k < 5; k++) {
      const x = -0.342 + 0.028 * k + (k % 2) * 0.026
      shape.bead(
        x,
        -0.104 - 0.073 * k,
        0.066 + 0.033 * k,
        0.069 - k * 0.004,
        0.084,
        0.063,
        hair,
        14,
        9,
        k % 2 ? 0.4 : -0.46,
      )
    }
    for (let j = 0; j < 3; j++)
      petalCluster(shape, -0.32 + j * 0.03, -0.135 - 0.065 * j, 0.165 + 0.036 * j, 0.05, white)
  } else if (id === 8) {
    fringe.visible = false
    // Rolled batik cloth, a folded knot, round spectacles and silver moustache.
    shape.form(
      [
        [0.274, 0.32, 0.335, -0.037],
        [0.296, 0.421, 0.412, -0.036],
        [0.406, 0.423, 0.405, -0.036],
        [0.49, 0.361, 0.338, -0.04],
        [0.562, 0.232, 0.24, -0.045],
        [0.598, 0.065, 0.068, -0.047],
        [0.604, 0.004, 0.004, -0.046],
      ],
      dark,
      42,
    )
    for (const s of [-1, 1]) {
      shape.bead(s * 0.329, 0.11, 0.137, 0.099, 0.158, 0.088, hair, 16, 11, s * 0.26)
      shape.cord(
        [
          [s * 0.256, 0.253, 0.237],
          [s * 0.335, 0.166, 0.215],
          [s * 0.373, 0.094, 0.157],
          [s * 0.394, 0.039, 0.103],
        ],
        (t) => 0.042 * Math.sin(Math.PI * t) ** 0.66,
        '#fff1d6',
        1,
        16,
        8,
      )
      const curve = (y, z, x) => [s * x, y, z]
      const wrap = [
        curve(0.429, -0.29, 0.231),
        curve(0.356, -0.205, 0.344),
        curve(0.326, -0.053, 0.395),
        curve(0.334, 0.172, 0.358),
        curve(0.369, 0.297, 0.231),
        curve(0.421, 0.364, 0),
        curve(0.473, 0.293, -0.222),
        curve(0.453, 0.14, -0.31),
        curve(0.403, -0.073, -0.334),
      ]
      shape.cord(wrap, (t) => 0.064 * Math.sin(Math.PI * t) ** 0.45, '#984822', 0.78, 32, 12)
      shape.cord(
        wrap.map(([x, y, z]) => [x, y - 0.043, z + 0.019]),
        0.0085,
        '#f6a342',
        1,
        32,
      )
      for (let k = 0; k < 3; k++)
        shape.bead(
          s * (0.135 + 0.081 * k),
          0.388 - 0.016 * k,
          0.397 - 0.036 * k,
          0.011,
          0.018,
          0.012,
          gold,
          8,
          5,
          s * 0.57,
        )

      shape.bead(s * 0.038, 0.516, 0.314, 0.044, 0.119, 0.063, '#a0522e', 14, 12, -s * 0.45)
      shape.cord(
        [
          [s * 0.257, 0.0, 0.309],
          [s * 0.322, 0.04, 0.191],
          [s * 0.35, 0.012, 0.041],
        ],
        0.008,
        '#713917',
        1,
        9,
      )
      glasses(shape, s * 0.147)
      shape.cord(
        [
          [0, -0.086, 0.353],
          [s * 0.037, -0.091, 0.367],
          [s * 0.087, -0.112, 0.338],
          [s * 0.132, -0.095, 0.308],
        ],
        (t) => 0.025 * Math.sin(Math.PI * t) ** 0.62,
        hair,
        0.78,
        15,
        9,
      )
      dye(node((s === 1 ? 'Far' : 'Near') + '_brow_·_眉梢'), '#412016', '#dcc6aa')
    }
    shape.cord(
      [
        [-0.027, 0, 0.381],
        [0, 0.012, 0.394],
        [0.027, 0, 0.381],
      ],
      0.007,
      '#78451f',
    )
    shape.bead(0, 0.462, 0.407, 0.033, 0.036, 0.031, gold, 14, 8)
  }
  attach(shape, head, '发式与佩饰')
}

function clothBand(shape, y, h, rx, rz, col) {
  shape.form(
    [
      [y - h / 2, rx - 0.006, rz - 0.006],
      [y - h * 0.39, rx, rz],
      [y + h * 0.39, rx, rz],
      [y + h / 2, rx - 0.006, rz - 0.006],
    ],
    col,
    36,
  )
}

// A diagonal wrap across the chest, slightly proud of the moving tunic.
function drape(shape, side, col) {
  const path = [
    [0.137 * side, 0.607, 0.012],
    [0.131 * side, 0.601, 0.112],
    [0.043 * side, 0.528, 0.169],
    [-0.07 * side, 0.447, 0.16],
    [-0.163 * side, 0.404, 0.101],
    [-0.167 * side, 0.395, 0.016],
  ]
  const strip = (offset, radius, color) => {
    shape.cord(
      path.map(([x, y, z]) => [x, y + offset, z + (0.079 - radius) * 0.361]),
      radius,
      color,
      0.43,
      26,
      10,
    )
  }
  strip(0, 0.079, col)
  strip(0.053, 0.0075, gold)
  strip(-0.05, 0.0075, gold)
}
function diamond(shape, x, y, z, size, c) {
  shape.cord(
    [
      [x, y + size, z],
      [x + size * 0.76, y, z],
      [x, y - size, z],
      [x - size * 0.76, y, z],
      [x, y + size, z],
    ],
    0.0045,
    c,
    1,
    12,
    5,
  )
  shape.bead(x, y, z, 0.0055, 0.008, 0.0055, c)
}

function garment(node, id, person) {
  const hem = node('Bell_hem_·_下裳'),
    sash = node('Sash_·_腰封')
  const top = new Carving(),
    lower = new Carving(),
    belt = new Carving()
  const { cloth, skirt, trim } = person
  const jacket = node('Jacket')
  const male = person.base === 2
  const pants = id === 4 || id === 6

  // Only tint the fabric. Leave the lining, socks and shoe soles their own colours.
  function fabric(piece, paint) {
    piece.traverse((mesh) => {
      if (!mesh.isMesh) return
      mesh.geometry = mesh.geometry.clone()
      const colors = mesh.geometry.attributes.color,
        point = mesh.geometry.attributes.position
      const c = new T.Color()
      for (let i = 0; i < colors.count; i++) {
        c.fromBufferAttribute(colors, i)
        const pigment = paint(c, point.getY(i) * mesh.scale.y + mesh.position.y)
        if (pigment) {
          c.set(pigment)
          colors.setXYZ(i, c.r, c.g, c.b)
        }
      }
    })
  }
  fabric(node('Tunic_·_短衫'), (c, y) => (y > 0.591 && id !== 6 && id !== 8 ? white : cloth))
  fabric(node('Facing_·_交领'), (c) => (c.r > 0.34 ? white : trim))
  for (const shoe of ['Slipper_·_布履', 'Slipper_·_布履001'])
    fabric(node(shoe), (c, y) => (y > 0.024 && y < 0.095 && c.r < 0.39 ? (id === 5 ? '#c68438' : skirt) : null))
  if (!male) {
    node('Sash_tails_·_垂带').visible = false
    node('Knot_·_金扣').visible = false
  }
  // Each garment has a different silhouette, including the colours at its edge.
  hem.children[0].visible = false
  sash.children[0].visible = false
  if (pants) {
    for (const sign of [-1, 1]) {
      const f = id === 6 ? 0.78 : 1
      lower.form(
        [
          [0.056, 0.071 * f, 0.082, 0.014, sign * 0.094],
          [0.106, 0.09 * f, 0.111, 0.01, sign * 0.099],
          [0.168, 0.107 * f, 0.116, 0, sign * 0.1],
          [0.247, 0.101 * f, 0.101, 0, sign * 0.092],
          [0.32, 0.07, 0.09, 0, sign * 0.083],
        ],
        white,
        22,
      )
    }
  }
  const edge = [0, 0, 0, 0.094, 0.183, 0.091, 0.119, 0.088, 0.092][id]
  const w = [0, 0, 0, 0.218, 0.244, 0.224, 0.208, 0.262, 0.235][id]
  const h = w * 0.795
  const folds = (a) => (id === 7 ? 0.007 : 0.003) * Math.cos(12 * a)
  lower.form(
    [
      [edge, 0.15, 0.12],
      [edge, w - 0.009, h - 0.009],
      [edge + 0.012, w, h],
      [edge + 0.041, w - 0.002, h - 0.001],
      [0.28, w * 0.66 + 0.069, h * 0.65 + 0.06],
      [0.337, 0.195, 0.158],
      [0.378, 0.171, 0.136],
    ],
    skirt,
    50,
    folds,
  )
  clothBand(
    lower,
    edge + 0.021,
    0.013,
    w + 0.005,
    h + 0.005,
    id === 3 ? '#efa98c' : id === 6 ? '#5f9eaa' : gold,
  )
  clothBand(belt, 0.357, id === 3 ? 0.095 : 0.058, 0.203, 0.171, person.belt)
  if (id === 3) {
    clothBand(belt, 0.354, 0.011, 0.207, 0.175, trim)
    belt.bead(0, 0.355, 0.179, 0.026, 0.018, 0.012, white)
    for (const s of [-1, 1])
      belt.bead(s * 0.063, 0.373, -0.179, 0.084, 0.066, 0.042, person.belt, 13, 10, s * 0.22)
    for (const [x, y, z, r] of [
      [-0.096, 0.165, 0.17, 0.037],
      [-0.134, 0.217, 0.151, 0.022],
      [0.113, 0.244, 0.156, 0.029],
      [0.129, 0.189, 0.151, 0.016],
    ])
      petalCluster(lower, x, y, z, r, '#ffdec4')
    lower.cord(
      [
        [-0.17, 0.107, 0.116],
        [-0.09, 0.136, 0.173],
        [-0.052, 0.236, 0.178],
        [0.001, 0.314, 0.167],
      ],
      0.005,
      '#ffcfa6',
    )
  } else if (id === 4) {
    node('Facing_·_交领').visible = false
    for (const s of [-1, 1]) {
      top.cord(
        [
          [s * 0.113, 0.626, 0.098],
          [s * 0.086, 0.567, 0.151],
          [s * 0.054, 0.511, 0.155],
          [0, 0.45, 0.162],
        ],
        0.023,
        '#f6f3e9',
        0.48,
        14,
        8,
      )
      belt.bead(s * 0.046, 0.392, 0.185, 0.051, 0.021, 0.011, trim, 14, 8, s * 0.28)
      lower.cord(
        [
          [s * 0.172, 0.232, 0.145],
          [s * 0.111, 0.269, 0.18],
          [s * 0.057, 0.234, 0.194],
        ],
        0.005,
        '#edba60',
        1,
        12,
      )
    }
    belt.bead(0, 0.372, 0.19, 0.022, 0.027, 0.015, gold)
    belt.cord(
      [
        [0.005, 0.354, 0.195],
        [0.021, 0.291, 0.193],
        [0.05, 0.242, 0.196],
      ],
      0.019,
      trim,
      0.32,
      13,
      8,
    )
  } else if (id === 5) {
    node('Facing_·_交领').visible = false
    drape(top, -1, '#e79c36')
    for (const x of [-0.149, -0.075, 0, 0.075, 0.149])
      diamond(lower, x, 0.167, 0.189 * Math.sqrt(1 - (x / 0.229) ** 2), 0.034, '#ffd787')
    for (let k = -1; k <= 1; k++) belt.bead(k * 0.043, 0.36, 0.175, 0.017, 0.022, 0.014, gold)
  } else if (id === 6) {
    node('Facing_·_交领').visible = false
    clothBand(top, 0.639, 0.057, 0.12, 0.109, skirt)
    top.cord(
      [
        [0.008, 0.644, 0.113],
        [-0.059, 0.576, 0.162],
        [-0.12, 0.553, 0.139],
        [-0.152, 0.501, 0.1],
      ],
      0.006,
      trim,
      1,
      13,
    )
    for (const [x, y, z] of [
      [0, 0.637, 0.116],
      [-0.058, 0.58, 0.156],
      [-0.121, 0.546, 0.135],
      [-0.137, 0.493, 0.122],
      [-0.138, 0.436, 0.12],
    ])
      top.bead(x, y, z, 0.012, 0.012, 0.012, gold)
    lower.cord(
      [
        [0.122, 0.148, 0.153],
        [0.088, 0.211, 0.17],
        [0.092, 0.307, 0.158],
      ],
      0.004,
      '#86b7aa',
    )
    for (let i = 0; i < 3; i++)
      lower.bead(
        0.076 + (i % 2 ? -0.02 : 0.05),
        0.217 + i * 0.027,
        0.16,
        0.012,
        0.045,
        0.006,
        '#8cc0b1',
        10,
        7,
        i % 2 ? 0.9 : -0.9,
      )
  } else if (id === 7) {
    node('Facing_·_交领').visible = false
    drape(top, 1, '#c33239')
    for (const d of [0, 0.018]) {
      lower.cord(
        [
          [-0.202, 0.304 - d, 0.116],
          [-0.107, 0.247 - d, 0.18],
          [0.017, 0.195 - d, 0.212],
          [0.151, 0.151 - d, 0.17],
          [0.239, 0.123 - d, 0.095],
        ],
        0.006,
        gold,
        1,
        24,
      )
    }
    top.bead(0.128, 0.594, 0.172, 0.025, 0.025, 0.014, '#fdda74')
  } else if (id === 8) {
    node('Facing_·_交领').visible = false
    clothBand(top, 0.64, 0.043, 0.116, 0.112, dark)
    for (let i = 0; i < 4; i++)
      top.bead(0, 0.61 - 0.064 * i, i === 0 ? 0.143 : 0.16, 0.015, 0.015, 0.012, gold, 12, 8)
    for (let k = 0; k < 2; k++) {
      for (let i = -2; i <= 2; i++) {
        const x = i * 0.077 + k * 0.021
        diamond(
          lower,
          x,
          0.177 + 0.082 * k,
          (0.199 - 0.009 * k) * Math.sqrt(1 - (x / (0.237 - 0.012 * k)) ** 2),
          0.034,
          k ? '#ec9a42' : '#ffce72',
        )
      }
    }
    clothBand(lower, 0.303, 0.021, 0.222, 0.176, dark)
  }
  attach(lower, hem, '地区下裳')
  attach(belt, sash, '腰带')
  if (top.points.length) attach(top, jacket, '披帛与衣领')
}

export function makeCostume(scene, alternate, id, person) {
  const { base, skin, sleeve = person.cloth } = person
  const node = (name) => scene.getObjectByName('A0' + base + '_|_' + name)
  const face = node('Head')
  const original = base === 2 ? '#fac190' : '#ffdbb8'
  for (const name of ['Head_sculpt_·_面颊与耳朵', 'Near_lid_·_上眼睑', 'Far_lid_·_上眼睑', 'Throat_·_颈'])
    dye(node(name), original, skin)
  for (const [arms, b] of [
    [node('Gesture'), base],
    [alternate, 3 - base],
  ]) {
    for (const piece of arms.children) {
      if (piece.name.includes('袖身')) dye(piece, b === 2 ? '#8596c9' : '#89bea5', sleeve)
      if (/合掌|持珠/.test(piece.name)) dye(piece, b === 2 ? '#fac190' : '#ffdbb8', skin)
    }
  }
  hairStyle(face, node, id, person)
  garment(node, id, person)
}
