import { MathUtils } from 'three'
export const nearLimit = 3.4,
  farLimit = 42
export function distanceFor(screenWidth, screenHeight) {
  return screenWidth / screenHeight < 0.78 ? 15.35 : 14.55
}
export function cameraOrbit(distance, incline, elevation, hallScale = 1) {
  const lift = MathUtils.smoothstep(distance, 10, 33)
  const inside = MathUtils.smoothstep(elevation, 0.01, 0.5)
  const overview = MathUtils.smoothstep(distance, 18, 30)
  const close = inside * (1 - overview)
  return {
    incline:
      MathUtils.clamp(incline + lift * 0.68, 0.075, 1.27) * (1 - close) +
      close * MathUtils.clamp(incline - 0.033, 0.09, 0.36),
    radius: MathUtils.lerp(distance, Math.min(7.92 * hallScale, distance), close),
    targetHeight: MathUtils.lerp(1.62, 1.88 * hallScale, close) + 0.24 * lift,
  }
}

// Keep the player and the shrine legible on arrival. Widen the view when surveying the grounds.
export function courtyardLens(aspect, distance, elevation) {
  const phone = 1 - MathUtils.smoothstep(aspect, 0.58, 1.12)
  const doorway = Math.max(MathUtils.smoothstep(elevation, 0.01, 0.45), 1 - MathUtils.smoothstep(distance, 8, 14))
  const overview = MathUtils.smoothstep(distance, 16, 30)
  const normal = MathUtils.lerp(38.5 + phone, 43 + 11 * phone, doorway)
  return MathUtils.lerp(normal, 49 + 19 * phone, overview)
}
