// Measure animation callbacks, not our intentionally slower idle or panel paints.
export function frameBudget() {
  let previous = 0,
    samples = 0,
    slow = 0,
    reduced = false
  return {
    sample(now, active) {
      const gap = now - previous
      previous = now
      if (!active || gap > 250) {
        samples = slow = 0
        return
      }
      if (gap > (reduced ? 23 : 38)) slow++
      if (++samples < (reduced ? 120 : 24)) return
      reduced = reduced ? slow > 2 : slow >= 4
      samples = slow = 0
    },
    ratio(compact, low, deviceRatio) {
      const automatic = compact && low == null
      return Math.min(deviceRatio, low ? 0.83 : automatic ? (reduced ? 1 : 1.25) : 1.5)
    },
    interval(active, panel, still, compact, low) {
      if (panel) return 125
      if (!active) return still ? 200 : compact ? 50 : 1000 / 30
      return low || (compact && reduced) ? 1000 / 30 : 1000 / 60
    },
  }
}
