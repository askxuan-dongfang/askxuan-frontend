import * as T from 'three'
import { Carving } from './carving.js'

// Soft ceramic colours with an ink edge in screen space. Silhouettes stay legible at walking scale.
const painted = new T.ShaderMaterial({
  vertexColors: true,
  side: T.DoubleSide,
  vertexShader: `
  varying vec3 shade;varying vec3 nv;varying vec3 look;
  void main(){ vec4 p=modelViewMatrix*vec4(position,1.); gl_Position=projectionMatrix*p;
    nv=normalMatrix*normal;look=-p.xyz;shade=color; }`,
  fragmentShader: `
   varying vec3 shade;varying vec3 nv;varying vec3 look;
   void main(){
    vec3 v=normalize(look),n=normalize(nv);
    if(dot(n,v)<0.)n=-n;
    float f=max(dot(n,v),.0),key=max(0.,dot(n,normalize(vec3(-.35,.7,.72))));
    vec3 col=shade*(vec3(.72,.61,.62)+.24*key+.10*max(n.y,0.)+.14*smoothstep(.3,.5,key));
    col+=.040*pow(max(dot(reflect(-v,n),normalize(vec3(-.6,.8,.35))),0.),16.);
    col=mix(col,vec3(.049,.018,.016),.58*(1.-smoothstep(.10,.35,f)));
    gl_FragColor=vec4(col,1.);
    #include <colorspace_fragment>
   }`,
})
const inkMat = new T.ShaderMaterial({
  side: T.BackSide,
  vertexShader: `
void main(){ vec4 pos=modelViewMatrix*vec4(position,1.);
 pos.xyz+=normalize(normalMatrix*normal)*clamp(-pos.z*.00096,.006,.016);
 gl_Position=projectionMatrix*pos;}`,
  fragmentShader: `
 void main(){gl_FragColor=vec4(.066,.028,.021,1.);
 #include <colorspace_fragment>
 }`,
})
function finish(b, group, outline = false) {
  const mesh = b.build(painted)
  if (outline) {
    const edge = new T.Mesh(mesh.geometry, inkMat)
    edge.renderOrder = 1
    edge.name = '墨边'
    mesh.add(edge)
  }
  group.add(mesh)
  return mesh
}
const tau = 2 * Math.PI
const arc = (t) => Math.sin(Math.PI * t) ** 0.68
export function devoteeFace(head, look, style, skin, hair, trim, gem, border) {
  const face = new Carving(),
    ht = look.hair ?? 2
  const cheeks = look.cheeks ?? 1
  const rows = []
  for (let i = 0; i <= 38; i++) {
    const a = -Math.PI / 2 + (Math.PI * i) / 38
    const y = Math.sin(a) * 0.41,
      w = Math.pow(Math.cos(a), 0.8)
    rows.push([y < 0 ? y * 0.89 : y, w * 0.449, w * 0.41, 0.014])
  }
  face.form(rows, skin, 56)
  const rose = new T.Color('#ef846e'),
    honey = new T.Color('#e3976a'),
    p = new T.Color()
  for (let i = 0; i < face.points.length; i += 3) {
    const x = face.points[i],
      y = face.points[i + 1],
      z = face.points[i + 2]
    const flush = Math.exp(-(((Math.abs(x) - 0.238) / 0.105) ** 2 + ((y + 0.131) / 0.047) ** 2))
    p.set(skin).lerp(honey, y > 0.114 ? 0.085 : 0)
    if (z > 0 && cheeks) p.lerp(rose, 0.8 * flush)
    p.toArray(face.colors, i)
  }
  for (const s of [-1, 1]) {
    face.bead(0.427 * s, -0.074, 0.008, 0.078, 0.086, 0.072, skin, 15, 10)
    face.bead(0.469 * s, -0.072, 0.051, 0.025, 0.042, 0.024, '#df8e73')
  }
  finish(face, head, true)
  const eyes = [],
    brows = [],
    detail = new Carving(),
    ink = '#382022'
  for (const side of [-1, 1]) {
    const eye = new T.Group()
    eye.position.set(0.163 * side, -0.069, 0.391)
    eye.rotation.y = side * 0.36
    eye.rotation.x = 0.145
    head.add(eye)
    eyes.push(eye)
    const iris = new Carving()
    iris.bead(0, 0, 0.002, 0.065, 0.082, 0.021, '#fff7e6', 19, 11)
    iris.bead(-side * 0.006, 0.001, 0.016, 0.054, 0.074, 0.019, ink, 20, 12)
    iris.bead(-side * 0.006, -0.028, 0.025, 0.044, 0.04, 0.012, '#a35b36', 18, 9)
    iris.bead(-side * 0.006, 0.011, 0.033, 0.043, 0.052, 0.008, '#301e26', 14, 8)
    iris.bead(-0.02, 0.035, 0.043, 0.017, 0.019, 0.007, '#fff9e9')
    iris.bead(0.023, -0.025, 0.043, 0.009, 0.008, 0.006, '#fff2c1')
    iris.cord(
      [
        [-0.067 * side, 0.004, 0.02],
        [-0.05 * side, 0.054, 0.031],
        [0.002, 0.076, 0.031],
        [0.057 * side, 0.056, 0.025],
        [0.086 * side, 0.058, 0.006],
      ],
      (t) => 0.012 * arc(t),
      ink,
      0.68,
      15,
    )
    finish(iris, eye)
    const brow = new Carving()
    brow.cord(
      [
        [-side * 0.054, -0.001, 0.02],
        [0, 0.016, 0],
        [side * 0.065, 0.006, -0.033],
      ],
      (t) => 0.011 * arc(t),
      hair,
      0.76,
      10,
    )
    const arch = finish(brow, head)
    arch.position.set(0.168 * side, 0.066, 0.388)
    brows.push(arch)
    if (cheeks === 2)
      for (let j = 0; j < 3; j++)
        detail.bead(
          side * (0.22 + 0.028 * j),
          -0.128 - (j % 2) * 0.013,
          0.351 - 0.016 * j,
          0.008,
          0.008,
          0.008,
          '#b26944',
        )
    if (cheeks === 3) detail.bead(side * 0.26, -0.131, 0.332, 0.016, 0.023, 0.011, trim)
    if (look.ornament !== 0 && [1, 2, 3, 5].includes(style)) {
      detail.bead(0.457 * side, -0.14, 0.051, 0.021, 0.023, 0.022, trim)
      detail.bead(0.457 * side, -0.18, 0.05, 0.017, 0.028, 0.017, gem)
    }
  }
  const smile = look.face === 0 ? 0.007 : 0.029
  detail.cord(
    [
      [-0.054, -0.192, 0.38],
      [0, -0.192 - smile, 0.371],
      [0.054, -0.192, 0.38],
    ],
    (t) => 0.011 * (0.42 + arc(t)),
    '#923e31',
    0.7,
    15,
  )
  if (look.face === 2) {
    detail.bead(0, -0.213, 0.364, 0.047, 0.03, 0.012, '#95393c', 12)
    detail.bead(0, -0.224, 0.374, 0.029, 0.014, 0.006, '#ff9a86', 12)
  }
  finish(detail, head)
  if (ht === 6) return { eyes, brows }
  const mane = new Carving()
  const accent = new T.Color(hair).lerp(new T.Color('#b78056'), 0.14).getHex()
  const highlight = new T.Color(hair).lerp(new T.Color('#dbae7c'), 0.25).getHex()
  // The hairline rises over the face and falls into a rounded nape at the back.
  for (let i = 0; i <= 21; i++) {
    mane.ring(52, mane.points.length / 3, i, 1, (a) => {
      const fringe = 0.184 + 0.026 * Math.sin(a * 3 + 0.6) + 0.016 * Math.sin(a * 6)
      const back = ht === 4 || ht === 1 ? -0.325 : -0.21
      const bottom = T.MathUtils.lerp(back, fringe, T.MathUtils.smoothstep(Math.cos(a), 0.27, 0.68))
      const t = i / 21,
        bend = t < 0.07 ? 0.82 + t * 2.54 : 1
      const angle =
        Math.asin(bottom / 0.458) + (Math.PI / 2 - Math.asin(bottom / 0.458)) * Math.max(0, (t - 0.07) / 0.93)
      const r = Math.pow(Math.max(0, Math.cos(angle)), 0.78) * bend * (1 + 0.006 * Math.cos(a * 21))
      return [
        0.491 * r * Math.sin(a),
        0.458 * Math.sin(angle),
        0.474 * r * Math.cos(a) - 0.032,
        hair,
        0.92 + 0.16 * Math.cos(a * 14 + angle * 1.4),
      ]
    })
  }
  for (const side of [-1, 1]) {
    for (let j = 0; j < 4; j++) {
      const f = j / 4
      const length = ht === 1 ? 0.026 : ht === 0 ? 0.049 : 0.07
      mane.cord(
        [
          [0.016 * side, 0.395, 0.186],
          [(0.14 + f * 0.134) * side, 0.315, 0.326 - 0.082 * f],
          [(0.269 + 0.118 * f) * side, 0.225 - 0.049 * f, 0.309 - 0.121 * f],
          [(0.34 + 0.077 * f) * side, 0.125 - length * f, 0.254 - 0.156 * f],
        ],
        (t) => (0.056 + 0.014 * f) * arc(t),
        j === 2 ? accent : hair,
        0.61,
        16,
        9,
      )
    }
    mane.cord(
      [
        [0.332 * side, 0.246, 0.203],
        [0.408 * side, 0.136, 0.169],
        [0.425 * side, -0.018, 0.128],
        [0.39 * side, -0.149, 0.109],
      ],
      (t) => 0.05 * arc(t),
      hair,
      0.84,
      15,
      8,
    )
    for (let j = 0; j < 6; j++) {
      const a = 0.255 * j + 0.09
      mane.cord(
        Array.from({ length: 6 }, (_, i) => {
          const phi = 0.339 * i + 1.41,
            theta = a + 0.074 * Math.cos(phi * 2)
          const r = Math.pow(Math.sin(phi), 0.78)
          return [side * 0.492 * r * Math.sin(theta), -0.451 * Math.cos(phi), -0.033 - 0.475 * r * Math.cos(theta)]
        }),
        (t) => 0.006 * arc(t),
        j % 2 ? accent : highlight,
        0.54,
        16,
        5,
      )
    }
  }
  const bang = ht === 1 ? 6 : 3
  for (let i = 0; i < bang; i++) {
    const f = i / (bang - 1) - 0.5
    mane.cord(
      [
        [0.18 * f, 0.41, 0.18],
        [0.37 * f + 0.022, 0.327, 0.336 - 0.1 * f * f],
        [0.54 * f, 0.239, 0.415 - 0.213 * f * f],
        [0.57 * f - (ht === 1 ? 0.004 : 0.106), 0.126 + 0.062 * f, 0.4 - 0.2 * f * f],
      ],
      (t) => (ht === 1 ? 0.068 : 0.104) * Math.pow(Math.sin(t * Math.PI), 0.5),
      i % 2 ? hair : accent,
      0.5,
      14,
      10,
    )
  }
  if (ht === 2 && style !== 4) {
    mane.bead(0, 0.493, -0.128, 0.169, 0.167, 0.174, hair, 22, 15)
    for (let i = 0; i < 8; i++) {
      const a = (tau * i) / 8
      mane.cord(
        [
          [0, 0.359, -0.118],
          [0.145 * Math.sin(a), 0.461, -0.121 + 0.149 * Math.cos(a)],
          [0.127 * Math.sin(a + 0.5), 0.585, -0.125 + 0.119 * Math.cos(a + 0.5)],
          [0, 0.652, -0.129],
        ],
        (t) => 0.037 * arc(t),
        i % 3 ? hair : accent,
        0.87,
        12,
        8,
      )
    }
  }
  if (ht === 3 || ht === 4) {
    for (const side of [-1, 1])
      mane.cord(
        [
          [0, 0.249, -0.351],
          [0.127 * side, 0.012, -0.413],
          [0.15 * side, -0.267, -0.385],
          [0.109 * side, -0.603, -0.308],
        ],
        (t) => (ht === 4 ? 0.215 : 0.117) * arc(t),
        hair,
        1,
        15,
        10,
      )
  }
  if (ht === 5)
    for (const s of [-1, 1])
      for (let i = 0; i < 6; i++)
        mane.bead(
          s * (0.391 - 0.01 * i),
          -0.046 - i * 0.094,
          0.016,
          0.094 - i * 0.007,
          0.099,
          0.095,
          hair,
          11,
          8,
          i % 2 ? 0.4 : -0.4,
        )
  if (look.ornament !== 0 && style !== 4) {
    const x = 0.365,
      y = 0.184,
      z = 0.272
    for (let i = 0; i < 5; i++) {
      const a = (tau * i) / 5
      mane.bead(
        x + 0.052 * Math.sin(a),
        y + 0.052 * Math.cos(a),
        z,
        0.036,
        0.056,
        0.025,
        style === 1 ? '#fea097' : style === 2 ? '#ffedbc' : trim,
        11,
        8,
        -a,
      )
    }
    mane.bead(x, y, z + 0.021, 0.033, 0.033, 0.026, border)
    mane.bead(x, y, z + 0.041, 0.019, 0.019, 0.021, gem)
  }
  finish(mane, head, true)
  return { eyes, brows }
}
export function sashKnot(group, trim, gem, cloth) {
  const b = new Carving()
  for (const s of [-1, 1]) {
    b.cord(
      [
        [0, 0, -0.065],
        [0.115 * s, 0.082, -0.076],
        [0.178 * s, 0.017, -0.055],
        [0.099 * s, -0.041, -0.07],
        [0, 0, -0.066],
      ],
      (t) => 0.037 * (0.84 + 0.16 * arc(t)),
      trim,
      0.45,
      19,
      8,
    )
    b.cord(
      [
        [0.022 * s, 0, -0.057],
        [0.062 * s, -0.126, -0.104],
        [0.116 * s, -0.241, -0.081],
        [0.092 * s, -0.325, -0.066],
      ],
      (t) => 0.033 * (1 - 0.25 * t),
      cloth,
      0.34,
      14,
      7,
    )
    b.bead(0.092 * s, -0.325, -0.066, 0.018, 0.023, 0.022, trim)
  }
  b.bead(0, 0, -0.082, 0.049, 0.047, 0.047, gem, 12, 8)
  finish(b, group)
}
export function embroidery(parent, tint, dye, style) {
  const b = new Carving()
  for (const side of [-1, 1]) {
    b.cord(
      [
        [-side * 0.18, 1.015, 0.105],
        [-side * 0.127, 0.936, 0.196],
        [side * 0.025, 0.796, 0.246],
        [side * 0.16, 0.694, 0.21],
      ],
      0.045,
      '#fff2d8',
      0.32,
      15,
    )
    b.cord(
      [
        [-side * 0.211, 1.012, 0.106],
        [-side * 0.159, 0.943, 0.196],
        [-side * 0.007, 0.795, 0.259],
        [side * 0.127, 0.696, 0.23],
      ],
      0.01,
      tint,
      1,
      15,
    )
  }
  for (let i = 0; i < 18; i++) {
    const a = (i * tau) / 18,
      k = style === 2 ? 1.21 : 1
    const px = (t, r, h) => [k * r * Math.sin(t), h, r * 0.77 * Math.cos(t)]
    b.cord(
      [px(a - 0.17, 0.369, 0.24), px(a, 0.35, 0.294), px(a + 0.17, 0.369, 0.24)],
      (t) => 0.008 * arc(t),
      tint,
      1,
      7,
      5,
    )
    b.bead(...px(a, 0.372, 0.248), 0.011, 0.018, 0.011, dye)
  }
  finish(b, parent)
}
