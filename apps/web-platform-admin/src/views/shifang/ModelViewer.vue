<script setup lang="ts">
import { ref, watch, onMounted, onBeforeUnmount } from 'vue'
import { request, type Row } from './api'
import * as T from 'three'
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js'
import { MeshoptDecoder } from 'three/examples/jsm/libs/meshopt_decoder.module.js'
import { bronzeSTL, decodeMesh } from '../../../../../packages/shifang/mesh.mjs'
const props = defineProps<{ model: Row; pose?: Row }>()
const host = ref<HTMLDivElement>()
const error = ref(''),
  loading = ref(false)
let renderer: T.WebGLRenderer,
  controls: OrbitControls,
  mesh: T.Mesh<T.BufferGeometry, T.MeshStandardMaterial> | undefined,
  watcher: ResizeObserver,
  serial = 0
const scene = new T.Scene(),
  camera = new T.PerspectiveCamera(36, 1, 0.01, 100)
function draw() {
  renderer?.render(scene, camera)
}
function place() {
  if (!mesh) return
  const p = props.pose || {}
  mesh.rotation.y = ((p.yaw || 0) * Math.PI) / 180
  mesh.position.set(p.x || 0, (p.y || 0) - 0.5, p.z || 0)
  mesh.scale.setScalar(p.scale || 1)
  draw()
}
function clear() {
  if (mesh) {
    scene.remove(mesh)
    mesh.geometry.dispose()
    mesh.material.dispose()
    mesh = undefined
  }
}
async function load() {
  const key = ++serial
  clear()
  loading.value = true
  error.value = ''
  try {
    const row = props.model
    const { file, asset } = await request(row.asset ? 'opsModel' : 'model', { id: row.id })
    const bytes = Uint8Array.from(atob(file), (c) => c.charCodeAt(0)).buffer
    const geo = asset
      ? await decodeMesh(T, MeshoptDecoder, { id: asset, sculpted: true, key: row.id }, bytes)
      : bronzeSTL(T, bytes)
    if (key !== serial) {
      geo.dispose()
      return
    }
    mesh = new T.Mesh(
      geo as T.BufferGeometry,
      new T.MeshStandardMaterial({ color: 0xc79a52, roughness: 0.53, metalness: 0.36, side: T.DoubleSide }),
    )
    scene.add(mesh)
    place()
  } catch {
    if (key === serial) error.value = '模型预览加载失败，请检查资源'
  } finally {
    if (key === serial) loading.value = false
  }
}
onMounted(() => {
  const el = host.value!
  const canvas = document.createElement('canvas'),
    context = canvas.getContext('webgl2', { antialias: true, alpha: true })
  if (!context) {
    error.value = '当前设备无法使用 WebGL 2'
    return
  }
  renderer = new T.WebGLRenderer({ canvas, context, alpha: true })
  renderer.setPixelRatio(Math.min(2, devicePixelRatio))
  el.appendChild(canvas)
  camera.position.set(0, 0.12, 2.6)
  controls = new OrbitControls(camera, canvas)
  controls.minDistance = 0.45
  controls.maxDistance = 9
  controls.addEventListener('change', draw)
  scene.add(new T.HemisphereLight(0xfff7e7, 0x706759, 1.85))
  const light = new T.DirectionalLight(0xfff5dd, 2.3)
  light.position.set(2, 4, 3)
  scene.add(light)
  const grid = new T.GridHelper(4, 12, 0x93805c, 0x998f7d)
  grid.position.y = -0.5
  grid.material.transparent = true
  grid.material.opacity = 0.24
  scene.add(grid)
  watcher = new ResizeObserver(() => {
    camera.aspect = el.clientWidth / Math.max(1, el.clientHeight)
    camera.updateProjectionMatrix()
    renderer.setSize(el.clientWidth, el.clientHeight)
    draw()
  })
  watcher.observe(el)
  load()
})
watch(
  () => props.model.id,
  () => {
    if (renderer) load()
  },
)
watch(() => props.pose, place, { deep: true })
onBeforeUnmount(() => {
  serial++
  clear()
  watcher?.disconnect()
  controls?.dispose()
  for (const obj of scene.children)
    if (obj instanceof T.GridHelper) {
      obj.geometry.dispose()
      obj.material.dispose()
    }
  renderer?.dispose()
})
</script>
<template>
  <div class="sf-viewer" ref="host">
    <span v-if="error || loading">{{ error || '正在载入模型…' }}</span>
  </div>
  <button type="button" @click="controls?.reset()">恢复视角</button>
</template>
