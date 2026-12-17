import * as T from 'three'
const tau = Math.PI * 2
const vector = (p) => new T.Vector3(...p)
const colorCache = new Map()
function dye(key) {
  if (!colorCache.has(key)) colorCache.set(key, new T.Color(key))
  return colorCache.get(key)
}

// The sculpture is one indexed surface, with bands of pigment baked into the vertices.
export class Carving {
  points = []
  colors = []
  faces = []
  ring(count, start, connect, shade, point) {
    for (let j = 0; j < count; j++) {
      const angle = (j * tau) / count,
        i = start + j,
        next = start + ((j + 1) % count)
      const [x, y, z, pigment, light = 1] = point(angle, j)
      const c = dye(pigment)
      this.points.push(x, y, z)
      this.colors.push(c.r * shade * light, c.g * shade * light, c.b * shade * light)
      if (connect) this.faces.push(i - count, next - count, i, next - count, next, i)
    }
  }
  // [height, radius, depth radius, forward offset, x offset]. Positive Z faces the devotee.
  form(rows, color, count = 28, relief = null) {
    rows.forEach(([y, w, d = w, z = 0, x = 0], i) => {
      this.ring(count, this.points.length / 3, i, 1, (a) => {
        const bump = relief?.(a, y, i) ?? 0
        return [
          x + Math.sin(a) * (w + bump),
          y,
          z + Math.cos(a) * (d + bump),
          color,
          0.84 + 0.16 * Math.cos(a) + bump * 3,
        ]
      })
    })
  }
  bead(x, y, z, w, h, d, color, sides = 9, rows = 6, tilt = 0) {
    const sn = Math.sin(tilt),
      cs = Math.cos(tilt)
    for (let i = 0; i <= rows; i++) {
      const a = Math.PI * (i / rows - 0.5),
        r = Math.cos(a),
        v = h * Math.sin(a)
      this.ring(sides, this.points.length / 3, i, 0.92 + 0.08 * Math.sin(a), (b) => {
        const u = r * w * Math.sin(b)
        return [x + u * cs - v * sn, y + u * sn + v * cs, z + d * r * Math.cos(b), color]
      })
    }
  }
  // Smooth tapered trails used for drapery seams, fingers, stems and engraved filigree.
  cord(path, radius, color, depth = 1, steps = 10, sides = 6) {
    const curve = new T.CatmullRomCurve3(path.map(vector))
    const v = new T.Vector3(),
      u = new T.Vector3(),
      ref = new T.Vector3(0, 0, 1)
    for (let i = 0; i <= steps; i++) {
      const t = i / steps,
        p = curve.getPoint(t),
        tangent = curve.getTangent(t)
      if (Math.abs(tangent.dot(ref)) > 0.988) ref.set(0, 1, 0)
      u.crossVectors(ref, tangent).normalize()
      v.crossVectors(tangent, u).normalize()
      ref.copy(v)
      const r = typeof radius === 'number' ? radius : radius(t)
      this.ring(sides, this.points.length / 3, i, 1, (a) => {
        const c = r * Math.cos(a),
          s = r * depth * Math.sin(a)
        return [p.x + u.x * c + v.x * s, p.y + u.y * c + v.y * s, p.z + u.z * c + v.z * s, color]
      })
    }
  }
  build(material) {
    const geo = new T.BufferGeometry()
    geo.setAttribute('position', new T.Float32BufferAttribute(this.points, 3))
    geo.setAttribute('color', new T.Float32BufferAttribute(this.colors, 3))
    geo.setIndex(this.faces)
    geo.computeVertexNormals()
    const mesh = new T.Mesh(geo, material)
    mesh.userData.carved = true
    mesh.castShadow = true
    return mesh
  }
}

export const gilt = new T.ShaderMaterial({
  vertexColors: true,
  side: T.DoubleSide,
  vertexShader: `
    varying vec3 n; varying vec3 tint; varying vec3 eye; varying vec3 positionLocal;
    void main(){vec4 p=modelViewMatrix*vec4(position,1.); n=normalMatrix*normal;
      positionLocal=position; tint=color; eye=-p.xyz; gl_Position=projectionMatrix*p;}`,
  fragmentShader: `
    varying vec3 n; varying vec3 tint; varying vec3 eye; varying vec3 positionLocal;
    void main(){
      vec3 N=normalize(n);vec3 V=normalize(eye);
      if(dot(V,N)<0.)N=-N;
      vec3 L=normalize(vec3(-.46,.72,.76));
      vec3 R=reflect(-V,N);
      float f=max(0.,dot(N,V));
      float key=max(dot(L,N),0.);
      float shine=pow(max(dot(R,L),0.),24.)+.42*pow(max(dot(R,normalize(vec3(.9,.24,.15))),0.),12.);
      float rim=pow(1.-f,3.);
      float gold=smoothstep(.13,.62,tint.r);
    float grain=fract(sin(dot(floor(positionLocal*360.),vec3(12.921,78.233,45.77)))*434.52);
      float luster=.16*smoothstep(.08,.19,R.y)+.25*smoothstep(.64,.9,R.y)+.32*exp(-abs(R.y+.32)*19.);
      vec3 warm=vec3(1.,.86,.58);
      vec3 c=tint*(vec3(.31,.176,.125)+vec3(1.,.97,.86)*(.17+.76*key)+luster*gold)
        +warm*(shine*(.034+.69*gold)+rim*(.035+.53*gold));
      c*=.88+.12*smoothstep(.08,.55,positionLocal.y);
      c*=.962+.055*grain;
      c=mix(c,c*vec3(.52,.38,.26),.38*pow(1.-f,5.));
      gl_FragColor=vec4(c,1.);
      #include <colorspace_fragment>
    }`,
})
const light = '#ffe3a0',
  gold = '#edb252',
  bronze = '#a25426',
  ink = '#442421',
  copper = '#b45730'
const taper = (t) => Math.pow(Math.max(0, Math.sin(t * Math.PI)), 0.6)
// Sculpted from observed proportions, not projected textures. Nara-style seated and
// Korean pensive works are separate silhouettes with their own side and back geometry.
function bronzeStudy() {
  const b = new Carving(),
    surface = '#bf9454',
    gown = '#986237',
    edge = '#f2ca79',
    dark = '#593821',
    jade = '#3d7664'
  const loop = (x, y, z, w, h, wire, c) =>
    b.cord(
      Array.from({ length: 25 }, (_, i) => [
        x + w * Math.sin((i * tau) / 24),
        y + h * Math.cos((i * tau) / 24),
        z,
      ]),
      wire,
      c,
      1,
      28,
    )
  // Crescent crown, downward gaze, fingertip to cheek and one foot resting on a separate lotus.
  b.form(
    [
      [0, 0],
      [0.006, 0.38, 0.274],
      [0.04, 0.402, 0.29],
      [0.064, 0.384, 0.264],
      [0.772, 0.31, 0.186],
      [0.793, 0.357, 0.25],
      [0.829, 0.355, 0.231],
      [0.834, 0.01],
    ],
    gown,
    40,
  )
  b.form(
    [
      [0.089, 0.334, 0.263],
      [0.145, 0.36, 0.262],
      [0.285, 0.329, 0.256],
      [0.605, 0.303, 0.243],
      [0.753, 0.37, 0.251],
      [0.878, 0.35, 0.23],
      [0.946, 0.26, 0.197],
      [1.024, 0.144, 0.132],
      [1.138, 0.128, 0.112],
      [1.397, 0.177, 0.121],
      [1.516, 0.206, 0.115],
      [1.581, 0.11, 0.085],
      [1.615, 0.066, 0.068],
      [1.68, 0.066, 0.073],
    ],
    surface,
    36,
    (a, y) => (y < 0.73 ? 0.013 * Math.sin(14 * a + y * 4) : 0),
  )
  for (let j = 0; j < 4; j++)
    b.cord(
      [
        [-0.333, 0.559 - 0.1 * j, 0.114],
        [-0.237, 0.481 - 0.095 * j, 0.197],
        [-0.166, 0.497 - 0.102 * j, 0.221],
        [-0.066, 0.414 - 0.101 * j, 0.287],
        [0.079, 0.42 - 0.094 * j, 0.251],
      ],
      (t) => 0.01 * taper(t),
      edge,
      1,
      16,
    )
  for (const s of [-1, 1]) {
    b.cord(
      [
        [0.07 * s, 1.567, 0.014],
        [0.193 * s, 1.522, 0.058],
        [0.254 * s, 1.445, 0.096],
        [0.31 * s, 1.438, 0.092],
      ],
      (t) => 0.064 * taper(t),
      surface,
      1.28,
      12,
      8,
    )
    b.cord(
      [
        [s * 0.101, 1.523, 0.014],
        [s * 0.163, 1.477, 0.088],
        [s * 0.219, 1.404, 0.079],
        [s * 0.32, 1.428, 0.097],
      ],
      (t) => 0.01 * taper(t),
      edge,
    )
    b.cord(
      [
        [s * 0.154, 1.42, 0.096],
        [s * 0.096, 1.209, 0.106],
        [s * 0.136, 1.039, 0.122],
        [s * 0.243, 0.963, 0.151],
      ],
      (t) => 0.009 * taper(t),
      edge,
    )
    b.cord(
      [
        [s * 0.165, 1.506, 0.004],
        [s * 0.135, 1.427, -0.092],
        [s * 0.103, 1.147, -0.109],
        [s * 0.186, 0.938, -0.162],
      ],
      (t) => 0.013 * taper(t),
      edge,
    )
  }
  for (let i = 0; i < 13; i++)
    b.bead(
      0.138 * Math.sin((i * Math.PI) / 12 - Math.PI / 2),
      1.523 - 0.057 * Math.sin((i * Math.PI) / 12),
      0.102,
      0.012,
      0.012,
      0.013,
      edge,
      8,
      6,
    )
  b.cord(
    [
      [0.088, 0.86, 0],
      [0.211, 0.816, 0.211],
      [0.239, 0.46, 0.226],
      [0.241, 0.185, 0.244],
    ],
    (t) => 0.089 + 0.051 * Math.sin(t * Math.PI),
    gown,
    1.15,
    19,
    15,
  )
  for (let j = 0; j < 5; j++)
    b.cord(
      [
        [0.14, 0.35 + 0.092 * j, 0.244],
        [0.21, 0.284 + 0.092 * j, 0.362],
        [0.278, 0.281 + 0.092 * j, 0.353],
        [0.344, 0.326 + 0.091 * j, 0.246],
      ],
      (t) => 0.01 * taper(t),
      edge,
    )
  b.bead(0.241, 0.117, 0.265, 0.143, 0.077, 0.143, gown, 20, 9)
  for (let i = 0; i < 12; i++)
    b.bead(
      0.241 + 0.117 * Math.cos((i * tau) / 12),
      0.102,
      0.265 + 0.11 * Math.sin((i * tau) / 12),
      0.039,
      0.066,
      0.04,
      edge,
    )
  b.bead(0.24, 0.191, 0.321, 0.071, 0.059, 0.102, surface, 12, 9)
  b.cord(
    [
      [-0.139, 0.924, 0.032],
      [-0.287, 0.985, 0.252],
      [-0.159, 0.91, 0.392],
      [0.081, 0.865, 0.365],
      [0.327, 0.809, 0.295],
    ],
    (t) => 0.084 + 0.036 * Math.sin(t * 4.13),
    surface,
    0.941,
    23,
    15,
  )
  b.bead(0.363, 0.786, 0.293, 0.095, 0.046, 0.051, surface, 14, 8, -0.32)
  for (let j = 0; j < 4; j++)
    b.cord(
      [
        [-0.34, 0.928 + j * 0.023, 0.327],
        [-0.266, 0.914 + j * 0.019, 0.413],
        [-0.144, 0.838 + j * 0.02, 0.481],
        [-0.027, 0.822 + j * 0.027, 0.45],
      ],
      (t) => 0.009 * taper(t),
      j % 2 ? edge : gown,
    )
  b.cord(
    [
      [0.16, 1.479, 0],
      [0.221, 1.149, 0.065],
      [0.207, 1.011, 0.236],
      [0.181, 0.924, 0.369],
    ],
    (t) => 0.053 + 0.011 * Math.sin(t * 5),
    surface,
    1,
    21,
    11,
  )
  b.bead(0.177, 0.916, 0.387, 0.051, 0.07, 0.024, surface, 11, 8, -0.362)
  for (let j = 0; j < 4; j++)
    b.cord(
      [
        [0.143 + 0.021 * j, 0.916, 0.406],
        [0.128 + 0.021 * j, 0.869, 0.424],
        [0.122 + 0.021 * j, 0.843, 0.404],
      ],
      (t) => 0.011 * (1 - t ** 6),
      surface,
    )
  b.cord(
    [
      [-0.176, 1.508, 0],
      [-0.298, 1.069, 0.184],
      [-0.243, 1.156, 0.235],
      [-0.129, 1.471, 0.21],
    ],
    (t) => 0.055 + 0.009 * Math.sin(7 * t),
    surface,
    0.95,
    24,
    12,
  )
  b.bead(-0.12, 1.496, 0.208, 0.048, 0.085, 0.036, surface, 14, 9, -0.215)
  for (let j = 0; j < 3; j++)
    b.cord(
      [
        [-0.151 + 0.023 * j, 1.518, 0.219],
        [-0.134 + 0.025 * j, 1.6, 0.207],
        [-0.124 + 0.025 * j, 1.647 + 0.017 * j, 0.174],
      ],
      (t) => 0.0125 * (1 - t ** 6),
      surface,
      1,
      12,
    )
  b.cord(
    [
      [-0.081, 1.505, 0.209],
      [-0.06, 1.566, 0.219],
      [-0.025, 1.549, 0.204],
    ],
    0.014,
    surface,
  )
  const start = b.points.length
  b.form(
    [
      [1.593, 0.009, 0.026, 0.061],
      [1.611, 0.065, 0.069, 0.054],
      [1.659, 0.112, 0.105, 0.046],
      [1.726, 0.138, 0.135, 0.032],
      [1.821, 0.148, 0.138, 0.025],
      [1.88, 0.146, 0.129],
      [1.926, 0.12, 0.112],
      [1.962, 0.03],
    ],
    surface,
    38,
  )
  for (const s of [-1, 1]) {
    for (const [height, hue] of [
      [1.775, dark],
      [1.711, ink],
    ]) {
      b.cord(
        [
          [0.014 * s, height, 0.169],
          [0.056 * s, height + (height > 1.75 ? 0.021 : -0.01), 0.157],
          [0.108 * s, height + 0.012, 0.121],
        ],
        (t) => 0.008 * taper(t),
        hue,
      )
    }
    b.bead(s * 0.137, 1.69, 0.008, 0.026, 0.079, 0.034, surface)
    b.cord(
      [
        [0.131 * s, 1.873, 0.012],
        [0.153 * s, 1.731, -0.022],
        [0.157 * s, 1.558, -0.068],
        [0.219 * s, 1.482, -0.093],
      ],
      (t) => 0.032 * taper(t),
      gown,
      1.5,
    )
  }
  b.cord(
    [
      [0, 1.781, 0.154],
      [0, 1.683, 0.176],
      [0, 1.661, 0.16],
    ],
    (t) => 0.02 * taper(t),
    surface,
    1.2,
  )
  b.cord(
    [
      [-0.044, 1.655, 0.145],
      [0, 1.644, 0.154],
      [0.044, 1.655, 0.145],
    ],
    (t) => 0.008 * taper(t),
    dark,
  )
  b.form(
    [
      [1.822, 0.146, 0.149],
      [1.851, 0.154, 0.15],
      [1.862, 0.162, 0.162],
      [1.878, 0.142, 0.14],
      [1.934, 0.121, 0.122],
      [1.941, 0.01],
    ],
    gown,
    32,
  )
  for (let j = 0; j < 9; j++) {
    const a = (tau * j) / 9,
      x = 0.147 * Math.sin(a),
      z = 0.15 * Math.cos(a)
    b.cord(
      [
        [x, 1.839, z],
        [x * 1.12, 1.906, z * 1.12],
        [x * 1.28, 1.981, z * 1.28],
      ],
      (t) => 0.033 * taper(t),
      edge,
      0.58,
    )
    b.bead(x, 1.901, z, 0.016, 0.016, 0.017, j % 2 ? jade : edge)
  }
  for (let i = -1; i <= 1; i++) {
    const height = i ? 1.966 : 2.007
    loop(i * 0.106, height, 0.121, 0.041, 0.041, 0.008, edge)
    b.cord(
      [
        [i * 0.106 - 0.061, height, 0.11],
        [i * 0.106 - 0.035, height - 0.052, 0.112],
        [i * 0.106 + 0.038, height - 0.052, 0.115],
        [i * 0.106 + 0.063, height, 0.113],
      ],
      0.009,
      surface,
    )
  }
  for (let i = start; i < b.points.length; i += 3) {
    const x = b.points[i],
      y = b.points[i + 1] - 1.6
    b.points[i] = x * 0.989 - y * 0.137
    b.points[i + 1] = 1.6 + y * 0.99 + x * 0.137
    b.points[i + 2] += 0.031 + 0.15 * y
  }
  const mesh = b.build(gilt)
  mesh.name = '思惟菩萨 · 日月冠'
  return mesh
}

function openwork(b) {
  // Beaded foliage around a tapered aureole, behind the shoulders.
  for (const s of [-1, 1]) {
    for (let j = 0; j < 3; j++) {
      const x = 0.908 - 0.043 * j
      b.cord(
        [
          [0.569 * s, 0.202, -0.366],
          [x * s, 0.934, -0.416],
          [x * 0.961 * s, 1.649, -0.415],
          [0.661 * s, 1.985 - 0.024 * j, -0.386],
          [0, 2.241 - 0.037 * j, -0.369],
        ],
        j === 1 ? 0.012 : 0.019,
        j === 1 ? bronze : gold,
        1.06,
        38,
        7,
      )
    }
    for (let j = 0; j < 10; j++) {
      const y = 0.35 + j * 0.158,
        x = s * (0.525 + 0.19 * Math.sin(0.24 + j * 0.298))
      b.cord(
        Array.from({ length: 21 }, (_, k) => [
          x + (0.088 - k * 0.0031) * Math.cos(k * 0.39),
          y + (0.104 - k * 0.0035) * Math.sin(k * 0.39),
          -0.382,
        ]),
        0.01,
        gold,
        1,
        20,
        5,
      )
      b.bead(x, y, -0.366, 0.024, 0.023, 0.024, light, 7, 5)
    }
    for (let j = 0; j < 15; j++) {
      const a = j * 0.119
      b.bead(s * 0.826 * Math.sin(a), 1.254 + 0.819 * Math.cos(a), -0.371, 0.031, 0.031, 0.029, light, 7, 5)
    }
  }
  for (const radius of [0.38, 0.419]) {
    const path = Array.from({ length: 41 }, (_, i) => [
      Math.cos((i * tau) / 40) * radius,
      1.586 + Math.sin((i * tau) / 40) * radius,
      -0.271,
    ])
    b.cord(path, 0.014, light, 1, 46, 6)
  }
}

export function statue(index, style = 0, variant = 0) {
  if (index === 12) return bronzeStudy()
  const b = new Carving()
  const monk = [3, 4, 9].includes(index),
    joy = index === 10,
    lord = index === 5,
    scholar = index === 16
  const teaching = index === 8 || index === 16,
    reclined = index === 14,
    walking = index === 13
  const earth = index === 0 && [0, 2, 3, 5, 6].includes(style)
  const crowned = [1, 2, 11, 12, 15].includes(index)
  const face = monk ? '#efba80' : joy ? '#ffca65' : '#ffcc74'
  const robe =
    index === 6
      ? '#386d83'
      : index === 7
        ? '#d68324'
        : index === 12
          ? '#ab7745'
          : index === 15
            ? '#e2a952'
            : monk
              ? index === 9
                ? '#a7673c'
                : '#ad5331'
              : lord
                ? '#b33624'
                : index === 1
                  ? '#f1dfb4'
                  : index === 4
                    ? '#bc6530'
                    : ['#e9a033', '#d99841', '#e6a64d', '#f8b431', '#d68921', '#ffbb40', '#bf7e43'][style]
  const enamel = ['#1f7661', '#514982', '#286f75', '#b94a20', '#3d7858', '#b43c41', '#224b50'][style]
  const gem = [enamel, '#a83523', '#29857e'][variant]
  const hair = monk ? '#6e4936' : lord ? '#392527' : style === 6 ? '#573a2a' : '#62402a'
  // Paired carved lotus petals and a scalloped rim, fitted to the dais.
  b.form(
    [
      [0, 0],
      [0.01, 0.68, 0.51],
      [0.066, 0.735, 0.55],
      [0.105, 0.704, 0.53],
      [0.14, 0.623, 0.515],
      [0.212, 0.61, 0.46],
      [0.272, 0.66, 0.5],
      [0.3, 0.61, 0.48],
      [0.305, 0],
    ],
    gold,
    48,
  )
  for (const [y, r, d] of [
    [0.068, 0.741, 0.556],
    [0.111, 0.694, 0.539],
    [0.283, 0.655, 0.501],
  ])
    b.form(
      [
        [y - 0.01, r, d],
        [y + 0.012, r, d],
      ],
      light,
      52,
    )
  for (let j = 0; j < 20; j++) {
    const a = (tau * j) / 20,
      s = Math.sin(a),
      c = Math.cos(a)
    b.cord(
      [
        [s * 0.55, 0.11, c * 0.43],
        [s * 0.686, 0.207, c * 0.503],
        [s * 0.711, 0.326, c * 0.532],
      ],
      (t) => 0.107 * taper(t),
      j % 2 ? gold : light,
      0.56,
      6,
      7,
    )
    b.cord(
      [
        [s * 0.64, 0.152, c * 0.495],
        [s * 0.718, 0.211, c * 0.556],
        [s * 0.71, 0.318, c * 0.538],
      ],
      (t) => 0.011 * taper(t),
      bronze,
      1,
      4,
      4,
    )
  }
  const bodyStart = b.points.length
  // Seated body and gathered cloth.
  b.form(
    [
      [0.275, 0.03],
      [0.316, walking ? 0.303 : 0.478, walking ? 0.282 : 0.37],
      [0.41, walking ? 0.322 : 0.535, walking ? 0.281 : 0.37],
      [0.522, walking ? 0.352 : 0.415, 0.345],
      [0.682, joy ? 0.42 : 0.29, 0.284],
      [0.84, joy ? 0.44 : 0.313, 0.238],
      [1.07, 0.356, 0.228],
      [1.148, 0.418, 0.206],
      [1.213, 0.326, 0.173],
      [1.28, 0.151, 0.137],
      [1.29, 0.015],
    ],
    robe,
    40,
    (a, y) => 0.012 * Math.cos(9 * a + 6 * y) * Math.max(0, 1 - y),
  )
  for (const s of [-1, 1]) {
    const withoutCrossedLegs = walking
    if (!withoutCrossedLegs) {
      b.bead(0.322 * s, 0.455, 0.108, 0.345, 0.162, 0.319, robe, 20, 12, -s * 0.105)
      b.cord(
        [
          [s * 0.619, 0.47, 0.22],
          [s * 0.51, 0.436, 0.361],
          [s * 0.354, 0.44, 0.43],
          [s * 0.096, 0.453, 0.415],
          [s * -0.079, 0.54, 0.382],
        ],
        (t) => 0.058 * taper(t),
        gold,
        1.25,
        14,
        7,
      )
      for (let j = 0; j < 3; j++)
        b.cord(
          [
            [s * 0.616, 0.495 + j * 0.014, 0.218],
            [s * 0.523, 0.422 + j * 0.045, 0.364],
            [s * 0.35, 0.37 + j * 0.044, 0.41],
            [s * 0.061, 0.408 + j * 0.043, 0.416],
          ],
          (t) => 0.012 * taper(t),
          j === 1 ? bronze : light,
          0.85,
          11,
          5,
        )
      b.bead(0.142 * s, 0.564, 0.354, 0.143, 0.053, 0.076, face, 14, 8, s * 0.25)
    }
    const raised = s === -1 && ([1, 2, 6, 11, 13, 15].includes(index) || (index === 0 && !earth))
    if (s === -1 && earth) {
      b.cord(
        [
          [-0.294, 1.12, 0.025],
          [-0.393, 0.91, 0.071],
          [-0.402, 0.716, 0.193],
          [-0.393, 0.62, 0.347],
        ],
        (t) => 0.123 - 0.07 * t * t,
        robe,
        1,
        18,
        12,
      )
      b.bead(-0.384, 0.568, 0.391, 0.067, 0.102, 0.052, face, 14, 9, 0.05)
      for (let j = 0; j < 5; j++) {
        const x = -0.432 + j * 0.026
        b.cord(
          [
            [x, 0.541, 0.427],
            [x, 0.486, 0.465],
            [x + 0.009, 0.408 + 0.013 * Math.abs(j - 2), 0.474],
          ],
          (t) => 0.014 * (1 - t ** 6),
          face,
          1,
          9,
        )
      }
      continue
    }
    if (teaching || index === 15) {
      const y = index === 15 ? 1.006 : s < 0 ? 1.068 : 0.962
      const x = s * (index === 15 ? 0.045 : 0.092)
      b.cord(
        [
          [s * 0.282, 1.1, 0.015],
          [s * 0.426, 0.925, 0.05],
          [s * 0.373, 0.737, 0.19],
          [s * 0.23, 0.825, 0.312],
          [x, y, 0.356],
        ],
        (t) => 0.066 + 0.075 * Math.sin(Math.PI * (t * 0.87 + 0.16)),
        robe,
        1,
        18,
        12,
      )
      b.bead(x, y + 0.017, 0.374, 0.069, 0.075, 0.041, face, 13, 9, s * 0.24)
      for (let j = 0; j < 4; j++) {
        const u = x + (j - 1.5) * 0.028
        b.cord(
          [
            [u, y + 0.037, 0.395],
            [u - s * 0.017, y + 0.1, 0.395],
            [u - s * (index === 15 ? 0.014 : 0.058), y + 0.167 - 0.012 * Math.abs(j - 2), 0.376],
          ],
          (t) => 0.015 * (1 - t ** 7),
          face,
          1,
          8,
        )
      }
      b.cord(
        [
          [x - 0.034 * s, y + 0.015, 0.416],
          [x - 0.087 * s, y + 0.062, 0.422],
          [x - 0.05 * s, y + 0.111, 0.419],
        ],
        0.017,
        face,
      )
      continue
    }

    const wrist = raised ? [s * 0.33, 1, 0.33] : [s * (lord ? 0.219 : 0.118), joy ? 0.682 : 0.695, 0.371]
    const shoulder = [s * 0.282, 1.094, -0.018]
    const elbow = [s * 0.436, 0.756, 0.12]
    b.cord(
      [
        shoulder,
        [s * 0.391, 0.988, 0.05],
        elbow,
        [s * (raised ? 0.405 : 0.33), raised ? 0.808 : 0.67, raised ? 0.272 : 0.28],
        wrist,
      ],
      (t) => 0.075 + 0.078 * Math.sin(Math.PI * (t * 0.86 + 0.14)),
      robe,
      0.92,
      19,
      14,
    )
    for (let i = 0; i < 3; i++) {
      b.cord(
        [
          [s * (0.285 + i * 0.018), 1.2 - i * 0.016, 0.035],
          [s * (0.397 + i * 0.04), 1.02 - i * 0.052, 0.159],
          [s * (0.421 + i * 0.04), 0.81 - i * 0.03, 0.24],
          [s * 0.34, 0.654 - i * 0.016, 0.293],
        ],
        (t) => 0.014 * taper(t),
        i === 1 ? bronze : gold,
        1,
        11,
        6,
      )
    }
    if (raised) {
      b.bead(s * 0.327, 1.051, 0.338, 0.072, 0.1, 0.048, face, 13, 9)
      for (let j = 0; j < 4; j++) {
        const x = s * 0.327 + (j - 1.5) * 0.032
        b.cord(
          [
            [x, 1.085, 0.348],
            [x + 0.005, 1.164, 0.349],
            [x + (j - 1) * 0.009, 1.225 - 0.013 * (j - 1.4) ** 2, 0.333],
          ],
          (t) => 0.017 * (1 - t ** 8),
          face,
          1,
          7,
          6,
        )
      }
      b.bead(-0.267, 1.067, 0.365, 0.023, 0.071, 0.026, face, 9, 6, -0.61)
      b.bead(-0.329, 1.053, 0.386, 0.02, 0.02, 0.003, bronze)
    } else {
      const x = wrist[0],
        y = wrist[1]
      b.bead(x, y, 0.384, 0.104, 0.056, 0.07, face, 14, 8, s * 0.12)
      for (let j = 0; j < 4; j++)
        b.bead(
          x - s * 0.062,
          y + 0.01 * j,
          0.4 + 0.016 * j,
          0.094 - j * 0.004,
          0.015,
          0.017,
          face,
          9,
          6,
          -s * 0.19,
        )
      b.bead(x + s * 0.038, y + 0.035, 0.417, 0.026, 0.065, 0.03, face, 10, 6, s * 0.74)
    }
  }

  if (walking) {
    for (const s of [-1, 1]) {
      b.cord(
        [
          [s * 0.15, 0.543, 0],
          [s * 0.165, 0.01, 0.22 * s],
          [s * 0.184, -0.44, 0.233 * s],
          [s * 0.19, -0.603, 0.29 * s],
        ],
        (t) => 0.182 - 0.109 * t,
        face,
        1,
        18,
        12,
      )
      b.bead(0.189 * s, -0.643, 0.204 * s + 0.106, 0.088, 0.067, 0.176, face, 16)
    }
    b.form(
      [
        [-0.503, 0.24, 0.236],
        [-0.398, 0.304, 0.211],
        [-0.137, 0.312, 0.251],
        [0.302, 0.375, 0.33],
        [0.58, 0.383, 0.35],
      ],
      robe,
      32,
      (a, y) => 0.024 * Math.cos(a * 11 + y * 4),
    )
    for (let k = 0; k < 6; k++)
      b.cord(
        [
          [-0.283, 0.46 - k * 0.133, 0.124],
          [-0.102, 0.31 - k * 0.13, 0.325 - 0.011 * k],
          [0.167, 0.217 - k * 0.12, 0.264 - 0.011 * k],
          [0.303, 0.285 - k * 0.125, 0.135],
        ],
        (t) => 0.019 * taper(t),
        gold,
        1,
        14,
      )
  }
  // Hand-cut folds ride over the raised knee and trail back from the shoulder.
  if (!reclined && !walking && !joy) {
    for (const side of [-1, 1]) {
      for (let i = 0; i < 4; i++) {
        const x = i * 0.016,
          delta = 0.013 * i
        b.cord(
          [
            [side * (0.43 - x), 0.54 + delta, 0.36],
            [side * (0.48 - x), 0.471 + delta, 0.4],
            [side * (0.54 - x), 0.406 + delta, 0.375],
            [side * (0.6 - x), 0.375 + delta, 0.269],
          ],
          (t) => 0.006 * taper(t),
          i % 2 ? light : bronze,
          0.68,
          10,
          5,
        )
      }
      b.cord(
        [
          [side * 0.118, 1.241, -0.089],
          [side * 0.197, 1.157, -0.169],
          [side * 0.278, 1.012, -0.156],
          [side * 0.268, 0.835, -0.158],
          [side * 0.313, 0.672, -0.094],
        ],
        (t) => 0.038 * taper(t),
        robe,
        0.8,
        16,
      )
    }
    for (let i = 0; i < 5; i++) {
      b.cord(
        [
          [-0.29, 1.126 - i * 0.058, -0.114],
          [-0.15, 1.063 - i * 0.06, -0.213],
          [0.035, 0.991 - i * 0.059, -0.244],
          [0.215, 1.045 - i * 0.06, -0.177],
          [0.305, 1.161 - i * 0.047, -0.1],
        ],
        (t) => 0.014 * taper(t),
        i % 2 ? gold : robe,
        0.8,
        14,
      )
    }
  }
  if (joy) b.bead(0, 0.837, 0.206, 0.336, 0.322, 0.201, face, 32, 21)
  else
    for (let i = 0; i < 6; i++) {
      const h = 0.79 + i * 0.064
      b.cord(
        [
          [-0.277, h + 0.11, 0.1],
          [-0.19, h + 0.025, 0.212],
          [0.026, h - 0.012, 0.253],
          [0.247, h + 0.091, 0.178],
          [0.268, h + 0.165, 0.071],
        ],
        (t) => (i === 5 ? 0.027 : 0.017) * taper(t),
        i === 5 ? light : i % 2 ? gold : bronze,
        1,
        14,
        6,
      )
    }
  // Cloth crosses the chest, with a narrow gold selvage.
  if (!joy && !walking)
    for (let j = 0; j < 3; j++) {
      const off = j * 0.044
      b.cord(
        [
          [0.239 + off, 1.211, 0.048],
          [0.159 + off, 1.118, 0.208],
          [0.002 + off, 0.964, 0.255],
          [-0.22 + off, 0.807, 0.203],
          [-0.306, 0.75 - 0.03 * j, 0.12],
        ],
        (t) => (j === 1 ? 0.04 : 0.012) * taper(t),
        j === 1 ? (monk ? '#843728' : gem) : light,
        0.57,
        19,
        7,
      )
    }
  if (monk || crowned || joy || lord || scholar)
    for (let i = 0; i <= 22; i++) {
      const a = (1.28 * (i - 11)) / 11
      const r = monk ? 0.026 : 0.017
      b.bead(
        0.238 * Math.sin(a),
        1.28 - (joy ? 0.232 : 0.35) * Math.cos(a),
        0.094 + 0.194 * Math.cos(a),
        r,
        r,
        r,
        monk ? '#5a2d20' : i % 3 ? gold : gem,
        8,
        5,
      )
    }
  b.form(
    [
      [1.158, 0.155, 0.123],
      [1.32, 0.148, 0.143],
      [1.44, 0.157, 0.16],
    ],
    face,
  )
  // Oval jaw, full cheeks, lower lip, brow and swept eyelids.
  const headStart = b.points.length
  const scale = joy ? 1.12 : monk ? 0.94 : crowned ? 0.92 : style === 3 ? 0.9 : 1
  const shape = [
    [1.267, 0.018, 0.028, 0.084],
    [1.281, 0.091, 0.081, 0.094],
    [1.307, 0.133, 0.122, 0.062],
    [1.347, 0.178, 0.163, 0.044],
    [1.411, 0.222, 0.19, 0.036],
    [1.483, 0.24, 0.209, 0.031],
    [1.561, 0.238, 0.216, 0.017],
    [1.643, 0.235, 0.21, 0.003],
    [1.714, 0.216, 0.193, -0.015],
    [1.77, 0.164, 0.162, -0.016],
    [1.806, 0.102, 0.112, -0.023],
    [1.826, 0.003, 0.001, 0],
  ]
  b.form(
    shape.map(([y, w, d, z]) => [y, w * scale, d * (joy ? 1.05 : 1), z]),
    face,
    46,
    (a, y) => 0.005 * Math.cos(2 * a),
  )
  const browColor = monk && index === 9 ? '#f5d89b' : ink
  for (const s of [-1, 1]) {
    const ex = 0.232 * s * scale
    b.bead(ex, 1.442, 0.015, 0.054, 0.139, 0.061, face, 16, 10, -s * 0.12)
    b.bead(ex + s * 0.016, 1.446, 0.063, 0.016, 0.076, 0.014, bronze, 9, 6, -s * 0.14)
    const lid = joy ? 0.042 : crowned ? 0.007 : 0.009
    b.cord(
      [
        [s * 0.034, 1.493, 0.239],
        [s * 0.086, 1.475 + lid, 0.236],
        [s * 0.135, 1.483 + lid * 0.57, 0.212],
        [s * 0.173, 1.501, 0.191],
      ],
      (t) => 0.011 * taper(t),
      ink,
      0.84,
      16,
      7,
    )
    b.cord(
      [
        [s * 0.041, 1.518, 0.231],
        [s * 0.114, 1.512 + lid, 0.217],
        [s * 0.174, 1.518, 0.183],
      ],
      (t) => 0.008 * taper(t),
      bronze,
      0.57,
      12,
      6,
    )
    b.cord(
      [
        [s * 0.033, 1.552, 0.239],
        [s * 0.084, 1.585, 0.226],
        [s * 0.149, 1.59, 0.192],
        [s * 0.189, 1.568, 0.16],
      ],
      (t) => (lord ? 0.029 : 0.013) * taper(t),
      browColor,
      0.85,
      12,
      7,
    )
    b.bead(s * 0.034, 1.411, 0.245, 0.019, 0.014, 0.022, face)
    if (crowned || lord || scholar) {
      b.bead(ex, 1.309, 0.05, 0.032, 0.047, 0.032, gold)
      b.bead(ex, 1.256, 0.058, 0.023, 0.037, 0.024, gem)
    }
  }
  b.cord(
    [
      [0, 1.56, 0.226],
      [0, 1.473, 0.241],
      [0, 1.422, 0.25],
      [0, 1.405, 0.238],
    ],
    (t) => 0.011 + 0.02 * taper(t),
    face,
    1.17,
    14,
    10,
  )
  {
    const span = joy ? 0.126 : monk ? 0.074 : crowned ? 0.064 : 0.075
    b.cord(
      [
        [-span, joy ? 1.393 : 1.361, 0.208],
        [-span * 0.45, 1.355, 0.219],
        [0, 1.348, 0.22],
        [span * 0.45, 1.355, 0.219],
        [span, joy ? 1.393 : 1.361, 0.208],
      ],
      (t) => (joy ? 0.028 : 0.01) * taper(t),
      '#903822',
      0.68,
      18,
      8,
    )
    b.bead(0, 1.337, 0.207, 0.037, 0.009, 0.013, copper)
    if (joy) b.bead(0, 1.366, 0.229, 0.066, 0.009, 0.008, '#fff3cf')
  }
  if (!monk) b.bead(0, 1.604, 0.232, 0.015, 0.019, 0.012, crowned ? gem : light, 10)
  if (!monk && !joy && !lord && !crowned && !scholar) {
    b.bead(0, 1.739, -0.03, 0.264, 0.154, 0.248, hair, 21, 10)
    for (let j = 0; j < 5; j++) {
      const r = 0.238 - 0.011 * j * j,
        n = 23 - 3 * j
      for (let i = 0; i < n; i++) {
        const a = (tau * (i + 0.5 * (j % 2))) / n
        b.bead(
          r * Math.sin(a),
          1.666 + 0.052 * j - 0.055 * (1 - Math.cos(a)),
          r * Math.cos(a) - 0.022,
          0.036,
          0.04,
          0.036,
          j % 2 ? hair : '#70412b',
          7,
          5,
        )
      }
    }
    b.bead(0, 1.907, -0.02, 0.107, 0.115, 0.099, hair, 15, 9)
    if (style === 3)
      b.form(
        [
          [1.98, 0.075],
          [2.049, 0.046],
          [2.156, 0],
        ],
        light,
        18,
      )
    else b.bead(0, 2.008, -0.015, 0.037, 0.041, 0.034, gold)
  }
  if (crowned || scholar) {
    b.bead(0, 1.73, -0.03, 0.262, 0.188, 0.25, hair, 25, 15)
    b.form(
      [
        [1.652, 0.259, 0.235],
        [1.685, 0.268, 0.248],
        [1.73, 0.26, 0.24],
        [1.834, 0.18, 0.188],
        [1.94, 0.096, 0.113],
        [2.014, 0.01],
      ],
      gold,
      36,
    )
    for (let j = -4; j <= 4; j++) {
      const a = j * 0.43,
        s = Math.sin(a),
        c = Math.cos(a)
      b.cord(
        [
          [s * 0.26, 1.663, c * 0.238],
          [s * 0.267, 1.759, c * 0.237],
          [s * 0.241, 1.93 - Math.abs(j) * 0.041, c * 0.225],
        ],
        (t) => 0.052 * taper(t),
        light,
        0.49,
        9,
        7,
      )
      b.bead(0.27 * s, 1.737, 0.251 * c, 0.025, j === 0 ? 0.056 : 0.033, 0.018, gem)
    }
    for (const s of [-1, 1])
      b.cord(
        [
          [s * 0.196, 1.743, -0.022],
          [s * 0.303, 1.491, -0.09],
          [s * 0.271, 1.247, -0.116],
          [s * 0.437, 1.138, -0.126],
          [s * 0.548, 0.848, -0.095],
          [s * 0.496, 0.71, 0.075],
        ],
        (t) => 0.064 * taper(t),
        index === 1 ? '#fff4d9' : light,
        0.65,
        18,
        8,
      )
  }

  // Shape all facial features together so the cheek, lid and ear remain aligned.
  const jaw = [
    0.972, 0.94, 0.96, 0.99, 0.99, 1.075, 0.985, 0.958, 1.015, 0.938, 1.024, 0.943, 1, 0.92, 0.966, 0.939, 0.982,
  ][index]
  const elongated = [
    0.976, 0.995, 1.012, 0.981, 0.969, 1, 1.015, 0.981, 1.033, 1.035, 0.952, 1.021, 1, 1.054, 0.985, 0.982, 1.02,
  ][index]
  for (let k = headStart; k < b.points.length; k += 3) {
    const h = b.points[k + 1],
      chin = Math.max(0, 1 - Math.abs(h - 1.358) / 0.18)
    b.points[k] *= 1 + (jaw - 1) * chin
    b.points[k + 1] = 1.271 + (h - 1.271) * elongated
    if (h < 1.58 && b.points[k + 2] > 0) b.points[k + 2] += chin * 0.014
  }
  if (index === 4) {
    // Pilgrim's staff with loose rings and a luminous jewel.
    b.cord(
      [
        [-0.469, 0.18, 0.237],
        [-0.471, 1.544, 0.237],
      ],
      0.021,
      bronze,
    )
    for (let j = 0; j < 2; j++) {
      const path = []
      for (let k = 0; k <= 28; k++)
        path.push([
          -0.47 + (0.11 - 0.04 * j) * Math.sin((k * tau) / 28),
          1.662 + (0.146 - 0.037 * j) * Math.cos((k * tau) / 28),
          0.239,
        ])
      b.cord(path, 0.014, light, 1, 32)
    }
    for (const side of [-1, 1])
      for (let j = 0; j < 3; j++)
        b.bead(-0.466 + side * (0.074 + j * 0.029), 1.573 - 0.017 * j, 0.254, 0.014, 0.044, 0.023, gold)
    b.bead(0.173, 0.743, 0.446, 0.089, 0.104, 0.086, '#79c4c0', 18, 12)
  }
  if (index === 2) {
    b.cord(
      [
        [-0.342, 0.735, 0.352],
        [-0.544, 1.219, 0.331],
      ],
      0.023,
      bronze,
    )
    b.cord(
      [
        [-0.567, 1.198, 0.322],
        [-0.59, 1.53, 0.299],
        [-0.661, 1.878, 0.297],
      ],
      (t) => 0.047 * (1 - t ** 7),
      '#faebbe',
      0.5,
      12,
      5,
    )
    b.cord(
      [
        [-0.662, 1.171, 0.367],
        [-0.547, 1.217, 0.363],
        [-0.446, 1.232, 0.342],
      ],
      0.022,
      light,
    )
  }
  if (index === 6) {
    b.form(
      [
        [0.687, 0.079, 0.073, 0.408],
        [0.71, 0.114, 0.108, 0.408],
        [0.827, 0.118, 0.111, 0.408],
        [0.851, 0.081, 0.074, 0.408],
        [0.871, 0.062, 0.062, 0.408],
        [0.903, 0.101, 0.089, 0.408],
      ],
      '#387c82',
      18,
    )
    b.bead(0, 0.923, 0.41, 0.061, 0.039, 0.064, light, 12)
    b.bead(0, 0.981, 0.41, 0.021, 0.045, 0.021, gold)
  }
  if (index === 15) {
    for (const s of [-1, 1])
      for (let i = 0; i < 8; i++) {
        const a = 1.995 - i * 0.349,
          x = s * (0.877 * Math.sin(a) + 0.34),
          y = 1.17 + 0.816 * Math.cos(a)
        const elbow = [s * (0.56 + 0.136 * Math.sin(a)), 1.129 + 0.352 * Math.cos(a), -0.138]
        b.cord(
          [[s * 0.212, 1.07, -0.142], elbow, [x * 0.91, y * 0.92 + 0.08, -0.204]],
          (t) => 0.069 - 0.04 * t,
          face,
          1,
          12,
          8,
        )
        b.bead(x * 0.917, y * 0.912 + 0.094, -0.192, 0.049, 0.094, 0.047, face, 11, 6, -s * a)
        for (let f = 0; f < 4; f++)
          b.bead(
            x * 0.91 + s * 0.077 * Math.sin(a) + (f - 1.5) * 0.014,
            y * 0.921 + 0.09 + 0.069 * Math.cos(a),
            -0.165,
            0.011,
            0.058,
            0.012,
            light,
            7,
            4,
            -s * a,
          )
      }
  }
  if (lord || index === 9) {
    for (const s of [-1, 1])
      b.cord(
        [
          [0, 1.392, 0.231],
          [s * 0.076, 1.364, 0.233],
          [s * 0.148, 1.305, 0.245],
        ],
        (t) => 0.024 * taper(t),
        browColor,
        1,
        10,
      )
    b.cord(
      [
        [0, 1.32, 0.13],
        [0.024, 1.232, 0.188],
        [-0.017, 1.051, 0.308],
      ],
      (t) => 0.126 * (1 - t * t),
      browColor,
      0.58,
      15,
      12,
    )
    if (lord) {
      b.form(
        [
          [1.638, 0.255, 0.227],
          [1.798, 0.294, 0.26],
          [1.887, 0.211, 0.185],
          [1.956, 0.151, 0.125],
          [1.957, 0.01],
        ],
        '#ae2f23',
      )
      for (const s of [-1, 1]) b.bead(0.382 * s, 1.78, 0.01, 0.25, 0.053, 0.045, gold, 17, 8, s * 0.13)
      b.bead(0, 1.772, 0.273, 0.061, 0.074, 0.033, gem)
      b.form(
        [
          [0.654, 0.07, 0.041, 0.421],
          [0.702, 0.207, 0.115, 0.421],
          [0.799, 0.244, 0.131, 0.421],
          [0.812, 0.23, 0.121, 0.421],
        ],
        light,
      )
      b.bead(0, 0.802, 0.42, 0.12, 0.083, 0.095, gold)
    }
  }
  if ([1, 2].includes(index)) {
    const x = 0.504
    b.cord(
      [
        [0.224, 0.676, 0.353],
        [0.406, 0.834, 0.31],
        [x, 1.255, 0.254],
      ],
      0.013,
      '#678057',
    )
    for (let j = 0; j < 9; j++) {
      const a = (j * tau) / 9
      b.bead(
        x + 0.072 * Math.sin(a),
        1.274,
        0.257 + 0.073 * Math.cos(a),
        0.041,
        0.098,
        0.042,
        j % 2 ? '#feab94' : '#fff0bf',
        10,
        6,
        -0.71 * Math.sin(a),
      )
    }
    b.bead(x, 1.32, 0.26, 0.055, 0.068, 0.054, light)
  }
  if ([2, 3, 9].includes(index)) {
    for (let j = 0; j < 3; j++)
      b.cord(
        [
          [-0.236, 0.773 + 0.013 * j, 0.42],
          [-0.106, 0.758 + 0.013 * j, 0.441],
          [0, 0.734 + 0.013 * j, 0.45],
          [0.106, 0.758 + 0.013 * j, 0.441],
          [0.236, 0.773 + 0.013 * j, 0.42],
        ],
        0.012,
        j ? '#ffefc2' : ink,
        4.9,
        12,
        6,
      )
  }
  if ([10, 11].includes(index)) {
    b.form(
      [
        [0.649, 0.064, 0.064, 0.396],
        [0.697, 0.116, 0.113, 0.396],
        [0.758, 0.134, 0.133, 0.396],
        [0.769, 0.136, 0.135, 0.396],
        [0.78, 0.126, 0.125, 0.396],
      ],
      joy ? light : enamel,
      20,
    )
    b.bead(0, 0.775, 0.397, 0.13, 0.017, 0.128, light, 16, 5)
  }
  if (index === 1) {
    b.form(
      [
        [0.667, 0.064, 0.055, 0.402],
        [0.701, 0.079, 0.073, 0.402],
        [0.8, 0.046, 0.045, 0.402],
        [0.845, 0.022, 0.028, 0.402],
        [0.88, 0.049, 0.052, 0.402],
      ],
      '#f8ead4',
      18,
    )
    b.cord(
      [
        [0, 0.812, 0.4],
        [0.069, 1.016, 0.42],
        [0.228, 1.17, 0.412],
      ],
      0.008,
      '#528577',
    )
    for (let j = 0; j < 4; j++)
      b.bead(0.061 + j * 0.035, 1.015 + j * 0.035, 0.422, 0.052, 0.012, 0.022, '#68a178', 8, 4, 0.34)
  }
  if (index === 7) {
    for (const side of [-1, 1]) {
      const loop = []
      for (let k = 0; k <= 20; k++)
        loop.push([
          side * 0.049 + 0.038 * Math.sin((tau * k) / 20),
          0.765 + 0.051 * Math.cos((tau * k) / 20),
          0.447,
        ])
      b.cord(loop, 0.012, face, 1, 21)
    }
  }
  if (index === 11) {
    for (let i = 0; i < 2; i++) {
      const path = Array.from({ length: 35 }, (_, j) => [
        -0.515 + (0.139 - 0.041 * i) * Math.sin((tau * j) / 34),
        1.344 + (0.139 - 0.041 * i) * Math.cos((tau * j) / 34),
        0.301,
      ])
      b.cord(path, 0.011, light, 1, 34)
    }
    b.cord(
      [
        [-0.276, 0.81, 0.166],
        [-0.451, 0.941, 0.246],
        [-0.517, 1.205, 0.298],
      ],
      0.014,
      gold,
    )
  }
  if (walking)
    for (let i = bodyStart; i < b.points.length; i += 3) {
      b.points[i] *= 0.81
      b.points[i + 1] = 0.304 + (b.points[i + 1] + 0.716) * 0.694
    }
  if (reclined) {
    // The recumbent figure is constructed horizontally, supported by its right hand and a brocade bolster.
    const crown = b.points.slice(headStart),
      pigment = b.colors.slice(headStart)
    const faces = b.faces.filter((n, i, f) => f[i - (i % 3)] >= headStart / 3).map((n) => n - headStart / 3)
    b.points = []
    b.colors = []
    b.faces = []
    for (let i = 0; i < crown.length; i += 3) {
      const x = crown[i],
        y = crown[i + 1] - 1.5
      b.points.push(
        -0.82 + 0.71 * (x * 0.323 - y * 0.945),
        0.992 + 0.71 * (x * 0.945 + y * 0.323),
        crown[i + 2] * 0.75,
      )
    }
    b.colors.push(...pigment)
    b.faces.push(...faces)
    for (const j of [0, 1, 2])
      b.cord(
        [
          [-1.04, 0.092 + 0.063 * j, 0],
          [1.06, 0.092 + 0.063 * j, 0],
        ],
        0.109,
        j === 1 ? bronze : gold,
        2.94,
        5,
        10,
      )
    b.bead(-0.708, 0.885, 0.018, 0.14, 0.097, 0.095, face, 18, 10, -0.35)
    b.bead(-0.89, 0.455, 0.006, 0.282, 0.198, 0.293, '#ac4321', 20, 12)
    b.cord(
      [
        [-0.716, 0.843, 0.017],
        [-0.53, 0.764, -0.008],
        [-0.195, 0.565, 0.006],
        [0.148, 0.549, -0.005],
        [0.608, 0.478, -0.02],
        [1.01, 0.408, -0.025],
      ],
      (t) => 0.132 + 0.132 * Math.sin(t * Math.PI),
      robe,
      1.13,
      34,
      24,
    )
    b.cord(
      [
        [-0.566, 0.708, 0.01],
        [-0.934, 0.565, 0.186],
        [-0.895, 0.851, 0.238],
        [-0.834, 0.935, 0.184],
      ],
      (t) => 0.068 + 0.018 * Math.sin(t * Math.PI),
      face,
      0.89,
      17,
      10,
    )
    b.cord(
      [
        [-0.519, 0.926, 0.084],
        [-0.335, 0.864, 0.173],
        [-0.169, 0.724, 0.251],
        [0.231, 0.626, 0.273],
      ],
      (t) => 0.106 - 0.063 * t,
      face,
      0.946,
      18,
      12,
    )
    for (let i = 0; i < 5; i++) b.bead(0.22, 0.601 + 0.018 * i, 0.267, 0.127, 0.013, 0.017, face, 13, 7, -0.215)
    for (let i = 0; i < 8; i++)
      b.cord(
        [
          [-0.229 + i * 0.123, 0.732, -0.08],
          [-0.21 + i * 0.122, 0.661, 0.176],
          [0.081 + i * 0.094, 0.389, 0.216],
          [0.171 + i * 0.086, 0.328, 0.08],
        ],
        (t) => 0.012 * taper(t),
        light,
        1,
        12,
      )
    for (const s of [-1, 1]) b.bead(1.02 + s * 0.037, 0.42, 0.084 * s, 0.091, 0.192, 0.093, face, 16, 9, 0.215)
  }
  if (style === 6)
    for (let i = 0; i < b.colors.length; i += 3) {
      const c = 0.07 + b.colors[i] * 0.206 + b.colors[i + 1] * 0.31
      b.colors[i] = c * 1.17
      b.colors[i + 1] = c
      b.colors[i + 2] = c * 0.843
    }
  if (index === 0 && style === 0) {
    openwork(b)
    for (let j = 0; j < 6; j++) {
      b.cord(
        [
          [-0.21, 0.78 + 0.031 * j, 0.179],
          [-0.05, 0.814 + 0.036 * j, 0.24],
          [0.137, 0.921 + 0.036 * j, 0.249],
          [0.279, 1.179, 0.112],
        ],
        (t) => 0.012 * taper(t),
        j % 2 ? light : bronze,
        1,
        17,
      )
    }
  }
  const mesh = b.build(gilt)
  mesh.name = 'consecration-' + index
  return mesh
}
