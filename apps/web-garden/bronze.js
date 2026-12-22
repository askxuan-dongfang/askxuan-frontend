import * as T from 'three'
import { MeshoptDecoder } from 'three/addons/libs/meshopt_decoder.module.js'
import sources from './design/museum.json' with { type: 'json' }
import globe from './design/region-sources.json' with { type: 'json' }
export const countries = ['中国', '日本', '韩国', '泰国', '越南', '印度', '印度尼西亚']
export const museum = [...sources.map((item) => ({ ...item, region: 2 })), ...globe]
export const regionalCatalog = countries.map((_, region) => {
  const entries = museum.filter((m) => m.region === region)
  return region === 2
    ? [4358, 1256, 767, 768, 1978, 1255, 1191].map((id) => entries.find((m) => m.id === id))
    : entries
})
export const unitHeight = (entry) => (entry.mm || 1000) / 1000
export const museumCredit = '韩国国立中央博物馆 · 국립중앙박물관'
export const licenseURL = 'https://www.kogl.or.kr/info/licenseType1.do'
// A region may also have objects for study only. Never attach a fragment or relief to an unrelated altar.
export const museumWorks = {
  0: [20116, 20100],
  1: [null, 20103, null, null, null, 20119],
  2: [null, 20100],
  3: [20107, null, null, null, 20106],
  4: [null, null, null, null, 20106],
  5: [null, null, null, null, 20106],
  6: [768, 1978, 1256, null, null, 1191],
  7: [767, 1255, null, 4358],
  8: [null, 1191, 4358, null, null, 1978],
  9: [20120, 20108, null, null, 20109],
  10: [20108, 20120, null, null, null, 20109],
  11: [20120, 20109, null, null, 20108],
  12: [null, 20123],
  13: [20110],
  14: [null, 20123],
  15: [20111],
  16: [null, 20111],
  17: [null, null, 20111],
  18: [20122],
  19: [null, 20122],
  20: [null, 20122],
}
export function originalAt(site, hall) {
  const id = museumWorks[site]?.[hall]
  return id && museum.find((entry) => entry.id === id)
}
export async function decodeSurface(item, buffer) {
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
  const step = unitHeight(item) / 65535,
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

// Start downloads together, then unpack one model per frame, including the offline fallback.
const ready = []
function nextSurface() {
  while (ready.length) {
    const { signal, resolve } = ready.shift()
    resolve()
    if (!signal.aborted) break
  }
  if (ready.length) requestAnimationFrame(nextSurface)
}
export async function getSurface(entry, quality, signal) {
  const packed = window.bronzePack?.[entry.id]
  let bytes
  try {
    if (!packed) {
      const filename = entry.id + '-' + quality + '.bin'
      const res = await fetch(new URL('./bronzes/' + filename, location.href), { signal })
      if (!res.ok) throw Error('暂时无法载入造像')
      bytes = await res.arrayBuffer()
    }
  } finally {
    if (typeof requestAnimationFrame === 'function' && !signal.aborted)
      await new Promise((resolve) => {
        if (!ready.length) requestAnimationFrame(nextSurface)
        ready.push({ signal, resolve })
      })
  }
  if (signal.aborted) throw signal.reason
  if (packed) bytes = Uint8Array.from(atob(packed), (c) => c.charCodeAt(0)).buffer
  return decodeSurface(entry, bytes)
}

// The measured relief catches the key light. The rotating view changes the reflection, not the gilding.
export function metalFor(entry) {
  const gold = entry.metal === '金'
  const deep = entry.id === 4358 || entry.id === 1256
  return new T.ShaderMaterial({
    defines: [767, 768, 1978].includes(entry.id) ? {} : { PIGMENT: 1, STUDY: entry.license === 'study' ? 1 : 0 },
    uniforms: {
      exposure: {
        value:
          {
            20100: 0.86,
            20102: 0.68,
            20110: 0.71,
            20114: 0.72,
            20116: 0.94,
            20119: 0.88,
            20120: 1.28,
            20117: 0.73,
          }[entry.id] || 1,
      },
      specular: { value: entry.key && !entry.metal?.includes('铜') ? 0.21 : 1 },
      tint: { value: new T.Color(gold ? '#e7aa52' : deep ? '#be8544' : '#d49a4e') },
      oxide: { value: new T.Color(deep ? '#2e3b31' : '#582711') },
      scale: { value: 1 / unitHeight(entry) },
    },
    side: T.DoubleSide,
    vertexShader: `
      varying vec3 n, eye, p;
      varying float cavity;
      attribute float relief;attribute vec3 finish;varying vec3 pigment;
      uniform float scale;
      void main(){
        vec4 world = modelViewMatrix * vec4(position,1.);
        eye=-world.xyz;n=normalMatrix*normal;p=position*scale;
        cavity=relief;pigment=finish;
        gl_Position=projectionMatrix*world;
      }`,
    fragmentShader: `
      uniform float exposure,specular;uniform vec3 tint,oxide; varying vec3 pigment;
      varying float cavity; varying vec3 n,eye,p;
      float fleck(vec3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}
      float grain(vec3 p){
        vec3 g=floor(p);vec3 t=fract(p);t=t*t*(3.-2.*t);
        return mix(mix(mix(fleck(g),fleck(g+vec3(1,0,0)),t.x),mix(fleck(g+vec3(0,1,0)),fleck(g+vec3(1,1,0)),t.x),t.y),
        mix(mix(fleck(g+vec3(0,0,1)),fleck(g+vec3(1,0,1)),t.x),mix(fleck(g+vec3(0,1,1)),fleck(g+vec3(1)),t.x),t.y),t.z);
      }
      void main(){
        vec3 N=normalize(n);vec3 V=normalize(eye);if(dot(N,V)<0.)N=-N;
        vec3 R=reflect(-V,N);float rim=pow(1.-max(0.,dot(N,V)),3.);
        float patina=grain(p*21.)*.5+grain(p*85.)*.31+grain(p*280.)*.19;
        float polish=smoothstep(.28,.82,cavity*.66+patina*.34);
        float key=max(0.,dot(N,normalize(vec3(-.38,.71,.65))));
        float bounce=max(0.,dot(N,normalize(vec3(.77,-.4,.47))));
        float strip=pow(clamp(dot(R,normalize(vec3(-.57,.27,.72))),0.,1.),22.);
        float edge=pow(clamp(dot(R,normalize(vec3(.84,.19,-.44))),0.,1.),11.);
        float gloss=pow(clamp(dot(R,normalize(vec3(.05,.91,.3))),0.,1.),8.);
        vec3 alloy=mix(oxide,tint,polish);
        vec3 c=alloy*(.115+.87*key+.17*bounce+.19*max(0.,N.y))*(.72+.46*patina);
        c+=vec3(1.,.861,.55)*(strip*.67+edge*.74+gloss*.32+rim*.075)*polish;
        c*=pow(clamp(cavity*1.13,.21,1.),1.8);
        #ifdef PIGMENT
          vec3 coating=pow(pigment,vec3(2.04));
          vec3 patinated=coating*(.52+1.38*key+.34*bounce)+alloy*.061;
          patinated+=vec3(1.,.87,.64)*(.127*strip+.187*edge+.077*gloss+.026*rim)*polish;
          c=patinated*(.53+.48*cavity);
          float sun=.70+.7*key+.14*bounce;
          vec3 diffuse=coating*(sun*(.61+.44*cavity)) + vec3(.12,.083,.052)*rim;
          c=exposure*mix(diffuse,c,specular);
          #if STUDY
            float sheen=pow(max(dot(R,normalize(vec3(-.38,.73,.65))),0.),16.);
            float etched=grain(p*575.)*.08+grain(p*117.)*.26+grain(p*33.)*.66;
            vec3 surfaceMetal=coating*(.32+.90*key+.28*bounce+.32*gloss);
            vec3 weathered=mix(vec3(.055,.048,.024),surfaceMetal,smoothstep(.06,.64,etched+.19));
            c=(weathered*(.69+.53*etched)+vec3(1.,.85,.6)*(.29*strip+.41*edge+.48*sheen+.15*rim+.1*gloss))*(.37+.76*cavity);
          #endif
          c=c/(1.+max(0.,max(max(c.r,c.g),c.b)-.68)*.67);
        #endif
        gl_FragColor=vec4(c,1.);
        #include <colorspace_fragment>
      }`,
  })
}
