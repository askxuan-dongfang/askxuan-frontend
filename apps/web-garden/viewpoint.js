import { MathUtils } from 'three'
export const nearLimit = 3.4,
  farLimit = 42
export function distanceFor(screenWidth, screenHeight) {
  return screenWidth / screenHeight < 0.78 ? 16.8 : 15.1
}
export function cameraOrbit(distance, incline, elevation) {
  const lift = MathUtils.smoothstep(distance, 10, 33)
  const inside = MathUtils.smoothstep(elevation, 0.01, 0.5)
  const overview = MathUtils.smoothstep(distance, 18, 30)
  const close = inside * (1 - overview)
  return {
    incline:
      MathUtils.clamp(incline + lift * 0.68, 0.075, 1.27) * (1 - close) +
      close * MathUtils.clamp(incline - 0.033, 0.09, 0.36),
    radius: MathUtils.lerp(distance, Math.min(6.85, distance), close),
    targetHeight: MathUtils.lerp(1.82, 1.86, close) + 0.24 * lift,
  }
}
