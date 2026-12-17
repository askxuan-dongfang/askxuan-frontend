export const day = 86400000

// Device records stay in this browser. Their text never goes through the room connection.
export function deviceMarker(kind, now = Date.now()) {
  return {
    id: crypto.randomUUID(),
    kind,
    created: now,
    finished: 0,
    expires: now + (kind === '明灯' ? 1 : 14) * day,
  }
}
export function resolveMarker(entry, now = Date.now()) {
  if (entry.finished || entry.kind !== '心愿') return false
  entry.finished = now
  entry.expires = now + 30 * day
  return true
}
export function displayLights(site, history, records, now = Date.now()) {
  const mine = history.flatMap(({ site: n, marker, text }) =>
    n === site && marker ? [{ ...marker, body: text, from: 'device', mine: true }] : [],
  )
  const data = [...mine, ...records.filter((e) => e.site === site)]
    .filter((e) => e.expires > now)
    .sort((a, b) => b.created - a.created || a.id.localeCompare(b.id))
  return data.map((o) => {
    // The key is kept when a wish is fulfilled, so the lamp changes in its original place.
    let seed = 13
    for (const char of o.id) seed = (31 * seed + char.charCodeAt(0)) >>> 0
    const angle = ((seed % 4096) * Math.PI) / 2048
    const tree = o.kind === '心愿',
      level = (seed >>> 13) % 5
    const radius = tree ? 1.47 + level * 0.15 : 1.1 + 0.121 * level
    return {
      ...o,
      spot: tree ? 7 : 14,
      dx: Math.sin(angle) * radius,
      dz: Math.cos(angle) * radius,
      y: tree ? 1.34 + 0.27 * level : 0.14,
    }
  })
}
