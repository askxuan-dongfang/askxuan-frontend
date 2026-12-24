import qinghe from './pilgrims/A01-Qinghe.glb'
import xingke from './pilgrims/A02-Xingke.glb'
import { preparePilgrims } from './pilgrims.js'

// Keep the standalone page usable offline. Load both shared templates once,
// before the first visitor or fitting-room preview is created.
async function start() {
  if (!location.pathname.endsWith('/studio')) {
    try {
      await preparePilgrims(qinghe, xingke)
    } catch (error) {
      console.warn('香客模型加载失败，使用原有自定义形象', error)
    }
  }
  await import('./garden.js')
}
start()
