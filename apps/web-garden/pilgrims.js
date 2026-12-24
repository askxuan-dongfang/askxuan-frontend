import * as T from 'three'
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js'
import { MeshoptDecoder } from 'three/addons/libs/meshopt_decoder.module.js'
import { part, shapes } from './scene.js'
import { people, avatarChoice } from './pilgrims/catalog.js'
import { makeCostume, restingSleeve } from './pilgrims/clothing.js'

const cast = []
export { avatarChoice }
export const pilgrimsReady = () => Boolean(cast[1] && cast[2])
const { globe, post } = shapes
const down = new T.Vector3(0, -1, 0)

export async function preparePilgrims(qinghe, xingke) {
  const loader = new GLTFLoader().setMeshoptDecoder(MeshoptDecoder)
  const pair = await Promise.all(
    [qinghe, xingke].map(async (data) => {
      const { scene, animations } = await loader.parseAsync(
        data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength),
        '',
      )
      scene.traverse((mesh) => {
        if (!mesh.isMesh) return
        mesh.material.roughness = Math.max(0.43, mesh.material.roughness)
        mesh.receiveShadow = !/iris|ink/.test(mesh.material.name)
      })
      return { scene, clip: animations[0] }
    }),
  )
  // Reuse the sculpted hands for both gestures, without changing the source
  // materials shared by everyone else in the room.
  for (const [index, source] of pair.entries()) {
    const alternate = source.scene.getObjectByName('A0' + (index + 1) + '_|_Gesture').clone()
    const sleeve = new T.Color(index ? '#89bea5' : '#8596c9')
    const from = new T.Color(index ? '#8596c9' : '#89bea5')
    alternate.traverse((mesh) => {
      if (!mesh.isMesh || !/silk|skin/.test(mesh.material.name)) return
      mesh.material = mesh.material.clone()
      if (mesh.material.name.endsWith('silk'))
        mesh.material.color.setRGB(sleeve.r / from.r, sleeve.g / from.g, sleeve.b / from.b)
      else if (index) mesh.material.color.setRGB(1.04, 1.2, 1.35)
      else mesh.material.color.setRGB(0.96, 0.84, 0.73)
    })
    pair[1 - index].alternate = alternate
  }
  // Build variants on their first visit. Clones share materials and meshes but
  // keep separate joints, morph weights and clocks.
  cast.length = 0
  for (const id of [1, 2]) cast[id] = { ...pair[id - 1], sleeve: restingSleeve(people[id]) }
}

function template(id) {
  if (!cast[id]) {
    const person = people[id]
    const base = cast[person.base]
    const scene = base.scene.clone()
    const alternate = base.alternate.clone()
    makeCostume(scene, alternate, id, person)
    cast[id] = { scene, alternate, clip: base.clip, sleeve: restingSleeve(person) }
  }
  return cast[id]
}

export function newPilgrim(region, look, root, body, ring, implementsFor) {
  const id = avatarChoice(look, region)
  // Equipped brocade or a practice robe takes precedence until taken off.
  if (!pilgrimsReady() || !people[id] || look.brocade || look.robe) return null
  const person = people[id]
  const male = person.base === 2
  const source = template(id)
  const model = source.scene.clone()
  const node = (name) => model.getObjectByName('A0' + person.base + '_|_' + name)
  const feet = [node('Right_foot'), node('Left_foot')]
  const waist = node('Waist'),
    neck = node('Neck'),
    head = node('Head'),
    arms = node('Gesture')
  const alternate = source.alternate.clone()
  alternate.visible = false
  const hem = node('Bell_hem_·_下裳')
  const belt = [node('Sash_·_腰封')]
  if (!male) belt.push(node('Knot_·_金扣'), node('Sash_tails_·_垂带'))
  const beltY = belt.map((piece) => piece.position.y)
  const hip = waist.position.y
  const mixer = new T.AnimationMixer(model)
  mixer.clipAction(source.clip).play()
  arms.parent.add(alternate)
  body.add(model)
  body.scale.setScalar(1.22)
  root.name = person.name
  const natural = new T.Group()
  natural.name = '日常'
  body.add(natural)
  const hangingArms = [-1, 1].map((side) => {
    const sleeve = source.sleeve.clone()
    sleeve.name = side === 1 ? '左袖' : '右袖'
    sleeve.scale.x = side
    sleeve.position.set(side * 0.161, 0.555, 0)
    natural.add(sleeve)
    return sleeve
  })

  const { sleeve: cloth = person.cloth, trim: border, skin } = person
  const tools = new T.Group()
  const free = new T.Group()
  const palms = [new T.Group(), new T.Group()]
  const sleeves = []
  const bracelet = new T.Group()
  body.add(bracelet)
  const shoulder = new T.Vector3(),
    elbow = new T.Vector3(),
    delta = new T.Vector3()
  const hanging = new T.Group()
  body.add(tools, free, hanging)
  tools.scale.setScalar(0.693)
  tools.position.set(0, -0.05, 0.085)
  let props
  function equip() {
    if (props) return
    for (const palm of palms) {
      const arm = part(free, globe, cloth, 0, 0, 0, 0.157, 1, 0.164)
      const cuff = part(free, globe, cloth, 0, 0, 0, 0.171, 1, 0.188)
      const edge = part(free, post, border, 0, 0, 0, 0.143, 0.023, 0.15)
      sleeves.push({ arm, cuff, edge })
      free.add(palm)
      part(palm, globe, skin, 0, 0, 0, 0.095, 0.122, 0.1)
      part(palm, globe, skin, palm === palms[0] ? 0.035 : -0.035, 0, 0.024, 0.05, 0.074, 0.06)
    }
    props = implementsFor(hanging, tools, [palms[0], bracelet], look, '#e6ab50', border, cloth)
    palms[1].add(props.mallet)
    bracelet.scale.setScalar(0.65)
    props.folded.scale.setScalar(0.65)
    props.cushion.scale.setScalar(0.81)
    props.fish.scale.set(0.34, 0.29, 0.37)
    props.fish.position.set(-0.055, 0.725, 0.468)
    props.mallet.scale.set(0.036, 0.29, 0.036)
    props.mallet.position.set(-0.064, -0.012, 0.04)
    props.mallet.rotation.z = -0.99
    part(props.mallet, globe, '#d2a062', 0, -0.46, 0, 1.62, 0.2, 1.62)
  }
  function link(piece, a, b) {
    piece.position.lerpVectors(a, b, 0.5)
    piece.scale.y = delta.subVectors(b, a).length() + 0.094
    piece.quaternion.setFromUnitVectors(down, delta.normalize())
  }
  const direction = new T.Vector3(),
    raised = new T.Quaternion()
  let handLift = 0
  function gesture(pose, t, seated, swing, lift, dt) {
    const cargo = pose === 'carry' || pose === 'tile'
    const tea = pose === 'tea',
      wood = pose === 'wood',
      wave = pose === 'wave'
    const incense = pose === 'incense'
    const action = cargo || tea || wood || wave || incense
    const palmsTogether = pose === 'greet' || pose === 'bow'
    const mala = pose === 'bead'
    // Keep the hands at the chest only for the selected ritual. Bring them up
    // and back down through the same shoulder arc on entry and exit.
    const praying = palmsTogether || mala
    handLift = T.MathUtils.clamp(handLift + (praying ? 1 : -1) * dt * 4.6, 0, 1)
    const joined = praying && handLift === 1
    alternate.visible = joined && (male ? palmsTogether : mala)
    arms.visible = joined && !alternate.visible
    natural.visible = !joined && !action
    if (natural.visible) {
      natural.position.y = seated ? -0.115 : lift
      for (let i = 0; i < 2; i++) {
        const side = i * 2 - 1
        const arm = hangingArms[i]
        // Opposite arm and foot advance together. Swing fades as motion stops.
        arm.rotation.set(
          seated ? -0.72 : -0.14 + side * swing * 0.54,
          0,
          side * (seated ? -0.13 : 0.295 + 0.047 * Math.abs(swing)),
          'ZXY',
        )
        if (handLift > 0) {
          direction.set(-side * 0.103, -0.05, 0.267).normalize()
          raised.setFromUnitVectors(down, direction)
          arm.quaternion.slerp(raised, T.MathUtils.smoothstep(handLift, 0, 1))
        }
      }
    }
    const strand = male ? arms : alternate
    strand.rotation.z = pose === 'bead' ? 0.024 * Math.sin(t * 9) : 0
    tools.visible = free.visible = action
    if (action || seated || look.beads) equip()
    if (!props) return
    props.cushion.visible = props.folded.visible = seated
    if (look.beads && !action) {
      const arm = natural.visible ? hangingArms[1] : body
      if (bracelet.parent !== arm) arm.add(bracelet)
      if (natural.visible) bracelet.position.set(0, -0.299, 0.004)
      else bracelet.position.set(mala ? 0.1 : 0.059, mala ? 0.51 : 0.52, mala ? 0.271 : 0.257)
      bracelet.rotation.z = natural.visible ? 0 : -1.3
    }
    bracelet.visible = !action
    if (!action) return
    const raise = tea ? 0.04 * (1 - Math.cos(4 * t)) : 0
    props.tray.visible = cargo || tea
    props.tray.position.set(0, 0.79 + raise, 0.455)
    props.tool.visible = cargo
    props.cup.visible = tea
    props.fish.visible = props.mallet.visible = wood
    props.held.visible = incense
    props.prayer.visible = false
    props.held.position.set(0, -0.055, 0.165)
    for (let i = 0; i < 2; i++) {
      const s = i * 2 - 1
      const { arm, cuff, edge } = sleeves[i]
      const hand = palms[i].position
      shoulder.set(s * 0.151, 0.552, 0.016)
      elbow.set(s * 0.211, 0.404, 0.154)
      if (wave) {
        elbow.set(s * 0.256, i ? 0.559 : 0.445, 0.097)
        hand.set(i ? 0.374 + 0.052 * Math.sin(12 * t) : -0.245, i ? 0.713 : 0.307, 0.15)
      } else if (incense) {
        hand.set(s * 0.048, 0.548, 0.504)
      } else if (cargo || tea) {
        hand.set(s * (cargo ? 0.184 : 0.128), 0.5 + raise * 0.693, 0.395)
      } else {
        hand.set(i ? 0.157 : -0.147, i ? 0.617 + 0.055 * Math.cos(t * 15) : 0.444, 0.434)
      }
      link(arm, shoulder, elbow)
      link(cuff, elbow, hand)
      cuff.position.addScaledVector(delta, -0.038)
      hand.addScaledVector(delta, 0.018)
      edge.quaternion.copy(cuff.quaternion)
      edge.position.copy(hand).addScaledVector(delta, -0.071)
    }
  }

  let previous,
    time = 0,
    distance = 0,
    stride = 0
  return {
    root,
    ring,
    height: [3, 5, 7].includes(id) ? 1.83 : 2.05,
    dispose() {
      mixer.stopAllAction()
      root.removeFromParent()
    },
    update(pose, t, dt, step) {
      if (previous !== pose) time = 0
      previous = pose
      time += dt
      const walking = pose === 'walk' || pose === 'carry'
      const seated = pose === 'sit'
      const beat = step === undefined ? time % 2.55 : time
      const progress = Math.min(1, beat / 1.8)
      const blink = (t + id * 0.8) % 4.36
      // Fit the six-second authored clip to the garden's existing gesture window.
      const frame =
        pose === 'bow' || pose === 'incense'
          ? Math.min(5.5, 0.92 + 4.48 * progress)
          : pose === 'greet'
            ? 0.97 + 0.67 * Math.sin(Math.PI * progress)
            : seated
              ? 1.5
              : Math.min(0.97, blink)
      mixer.setTime(frame)
      if (pose === 'incense') {
        const dip = Math.sin(Math.PI * progress)
        waist.rotation.x = 0.096 * dip
        neck.rotation.x = 0.013 * dip
      }
      if (walking) distance += step === undefined ? dt * 9 : Math.min(0.34, step) * 4.3
      stride = T.MathUtils.damp(stride, walking ? 1 : 0, 16, dt)
      const swing = Math.sin(distance) * stride
      const drop = seated ? 0.115 : 0
      const lift = 0.018 * Math.abs(swing)
      gesture(pose, time, seated, swing, lift, dt)
      waist.position.y = hip + lift - drop
      head.rotation.y = 0.045 * swing
      body.rotation.z = 0.027 * swing
      hem.scale.set(seated ? 1.24 : 1, seated ? 0.53 : 1, seated ? 1.23 : 1)
      hem.position.y = seated ? 0.075 : lift
      for (let i = 0; i < belt.length; i++) belt[i].position.y = beltY[i] + lift - drop
      for (let i = 0; i < 2; i++) {
        const foot = feet[i],
          s = 2 * i - 1
        foot.visible = !seated
        foot.position.z = 0.092 * s * swing
        foot.position.y = 0.062 * Math.max(0, s * Math.cos(distance)) * stride + 0.019 * Math.abs(swing)
        foot.rotation.x = -0.14 * s * swing
      }
    },
  }
}
