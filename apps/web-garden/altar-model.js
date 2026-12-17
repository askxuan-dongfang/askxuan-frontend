import * as T from 'three'
import packed from './design/altars.json' with { type: 'json' }
import { getSurface } from './bronze.js'
import { consecratedModel } from './sanctuary.js'

// Offsets in units of the exported model's height. Multi-figure groups frame the middle face.
const focalPoints = {
  lingyin: [0, 0.65, 3.5],
  medicine: [0, 0.716, 4.45],
  budai: [0, 0.735, 2.96],
  teacher: [0.013, 0.735, 3.67],
  maitreya: [0, 0.875, 4.75],
  guanyin: [0, 0.65, 3.49],
  jade: [0, 0.747, 3.45],
  threePure: [0, 0.795, 4.34],
  guan: [0, 0.749, 3.55],
  mazu: [0.002, 0.664, 4.05],
  wen: [0.023, 0.741, 4.11],
  amida: [0, 0.65, 3.56],
  yakushi: [0, 0.65, 4.2],
  silla: [0, 0.811, 3.38],
  amitabha: [0, 0.798, 3.21],
  biro: [0, 0.783, 3.36],
  thai: [0, 0.648, 4.32],
  reclining: [-1.071, 0.739, 4.74],
  viet: [0, 0.711, 3.52],
  threeTimes: [0, 0.677, 5.02],
  bodhi: [0, 0.721, 3.33],
  mendut: [0, 0.75, 4.43],
}

// A single draw per altar. The same view-space studio lighting works in both renderers.
// Finish is sRGB, surface contains the original metalness and perceptual roughness.
const studio = new T.ShaderMaterial({
  side: T.DoubleSide,
  vertexShader: `
 attribute vec3 finish;
 attribute vec2 surface;
 varying vec3 N,V,C;
 varying vec2 coat;
 void main(){
   vec4 p=modelViewMatrix*vec4(position,1.);
   N=normalMatrix*normal;
   V=isOrthographic?vec3(0.,0.,1.):-p.xyz;
   C=pow(finish,vec3(2.2));
   coat=surface;
   gl_Position=projectionMatrix*p;
 }`,
  fragmentShader: `
 varying vec3 N,V,C;
 varying vec2 coat;
 float softbox(vec3 r,vec3 light,float power){
   return pow(clamp(dot(r,normalize(light)),0.,1.),power);
 }
 void main(){
  vec3 n=normalize(N),v=normalize(V);
  if(dot(n,v)<0.)n=-n;
  float metal=coat.x,rough=coat.y;
  vec3 r=reflect(-v,n);
  float key=clamp(dot(n,normalize(vec3(-.49,.76,.58))),0.,1.);
  float fill=clamp(dot(n,normalize(vec3(.78,.24,.54))),0.,1.);
  float rim=pow(1.-clamp(dot(n,v),0.,1.),3.);
  float exponent=mix(65.,6.,rough);
  float boxes=softbox(r,vec3(-.65,.72,.52),exponent*.54)
    +.66*softbox(r,vec3(.49,.38,.82),exponent)
    +.52*softbox(r,vec3(-.92,-.35,.11),exponent*.7)
    +.48*softbox(r,vec3(.86,.13,-.55),exponent*.4);
  float horizon=.049+.205*smoothstep(-.08,.19,r.y)+.25*smoothstep(.39,.86,r.y)
    +.46*exp(-abs(r.y+.36)*mix(21.,7.,rough));
  vec3 reflection=mix(vec3(.039),C,metal);
  vec3 base=C*(.28+.91*key+.32*fill+.12*n.y)*(1.-.78*metal);
  vec3 light=base+reflection*(horizon+boxes*(2.96-rough))+.28*rim*mix(vec3(.18),C,metal);
  light=light*(1.+light*.20)/(1.+light*.74);
  gl_FragColor=vec4(light,1.);
  #include <colorspace_fragment>
 }`,
})

export const surfaceFor = (study) => ({ id: packed[study].id, key: study, sculpted: true })
export async function loadAltar(study, quality, signal) {
  const asset = surfaceFor(study)
  const geometry = await getSurface(asset, quality, signal).catch(() => null)
  if (signal.aborted) {
    geometry?.dispose()
    return null
  }
  if (!geometry) return consecratedModel(study)
  const [x, y, zoom] = focalPoints[study]
  const mesh = new T.Mesh(geometry, studio)
  mesh.name = study
  mesh.userData = { carved: true, face: { x, y, zoom }, edition: 'blender' }
  mesh.castShadow = true
  if (quality === 'hall') {
    const size = geometry.boundingBox.getSize(new T.Vector3())
    mesh.scale.setScalar(Math.min(2.055 / size.y, 2.64 / size.x, 1.49 / size.z))
  }
  return mesh
}
