// Project acceleration onto the first stroke. A change of orientation or a single
// bump shouldn't count: require a deliberate return stroke, then wait for rest.
type Vector = {x: number; y: number; z: number}
export function shakeDetector() {
  let stroke: Vector | undefined
  let started = 0
  let quietUntil = 0
  let cooling = false

  function suppress(at: number) {
    stroke = undefined
    cooling = true
    quietUntil = at + 850
  }

  function sample(point: Vector, at: number) {
    const {x,y,z} = point
    const magnitude = Math.hypot(x,y,z)
    if (cooling) {
      if (at < quietUntil) {
        if (magnitude > 4) quietUntil = Math.max(quietUntil, at + 380)
        return false
      }
      cooling = false
    }
    if (magnitude < 9) return false
    if (stroke && at - started <= 430) {
      if (at - started < 55) return false
      const projection = (x*stroke.x + y*stroke.y + z*stroke.z) / magnitude
      if (projection < -0.45) {
        suppress(at)
        return true
      }
    }
    stroke = {x:x/magnitude, y:y/magnitude, z:z/magnitude}
    started = at
    return false
  }
  return {sample, suppress}
}

function vector(value: DeviceMotionEventAcceleration | null): Vector | undefined {
  if (!value) return
  const {x,y,z} = value
  if (x == null || y == null || z == null || !Number.isFinite(x+y+z)) return
  return {x,y,z}
}

export type MotionStatus = 'off' | 'asking' | 'waiting' | 'ready' | 'denied' | 'unavailable'

// Use the hosting window when 十方 runs in the same-origin H5 frame. iOS asks
// the top document for permission. No readings leave the current page.
export function watchShake(onShake: () => void, status: (value: MotionStatus) => void) {
  const source = window.frameElement ? window.parent as Window & typeof globalThis : window
  let detector = shakeDetector()
  let gravity: Vector | undefined
  let last = 0
  let timeout: number | undefined
  let pending = false
  let watching = false
  let generation = 0

  function stop(next: MotionStatus = 'off') {
    generation++
    pending = watching = false
    source.removeEventListener('devicemotion', read)
    if (source !== window) source.removeEventListener('pagehide', leave)
    document.removeEventListener('visibilitychange', hide)
    window.removeEventListener('pagehide', leave)
    window.clearTimeout(timeout)
    timeout = undefined
    status(next)
  }
  function leave() { stop() }
  function hide() { if (document.hidden) stop() }

  function read(event: DeviceMotionEvent) {
    if (!watching || document.hidden) return
    const now = performance.now()
    let point = vector(event.acceleration)
    if (!point) {
      const raw = vector(event.accelerationIncludingGravity)
      if (!raw) return
      // Gravity follows slow hand movements but not the short shaking impulse.
      if (!gravity || now - last > 500) gravity = {...raw}
      const k = 1 - Math.exp(-(now-last)/320)
      point = {x:raw.x-gravity.x, y:raw.y-gravity.y, z:raw.z-gravity.z}
      gravity.x += point.x*k
      gravity.y += point.y*k
      gravity.z += point.z*k
      last = now
    }
    if (timeout !== undefined) {
      window.clearTimeout(timeout)
      timeout = undefined
      status('ready')
    }
    if (detector.sample(point,now)) onShake()
  }

  async function start() {
    if (watching || pending || document.hidden) return
    const motion = source.DeviceMotionEvent as (typeof DeviceMotionEvent & {requestPermission?: () => Promise<string>}) | undefined
    if (!source.isSecureContext || !motion) return stop('unavailable')
    const session = ++generation
    pending = true
    if (source !== window) source.addEventListener('pagehide', leave)
    window.addEventListener('pagehide', leave)
    document.addEventListener('visibilitychange', hide)
    if (motion.requestPermission) {
      status('asking')
      let permission: string
      try {
        // Must run synchronously from the user's tap, before any await.
        permission = await motion.requestPermission()
      } catch {
        if (session === generation) stop('denied')
        return
      }
      if (session !== generation) return
      if (permission !== 'granted') return stop('denied')
    }
    pending = false
    watching = true
    gravity = undefined
    detector = shakeDetector()
    status('waiting')
    timeout = window.setTimeout(() => stop('unavailable'), 3200)
    source.addEventListener('devicemotion', read)
  }

  return {start, stop, suppress: () => detector.suppress(performance.now())}
}
