// Visitor and room services share a directory. References are stable IDs, never list offsets.
import { regionalHalls, regionalTemples, prayerRooms } from './temples.js'
import { gardens, layouts, layoutFor } from './guide.js'
import { milestones } from './devotion.js'

const base = structuredClone(gardens)
const originals = new Map(prayerRooms.flatMap((room) => room.chapels.map((c) => [c.study, c])))
export const defaultRewards = structuredClone(milestones)
export const display = { rooms: [], areas: [], banners: [], maintenance: false, message: '', version: 0 }
export const languageCodes = ['zh-CN', 'zh-TW', 'en', 'ja', 'ko', 'vi', 'th', 'hi', 'id', 'ms', 'tl']
export function initialDirectory() {
  const regions = regionalTemples.map((_, i) => ({
    id: 'r' + i,
    title: base[i * 3].country,
    country: base[i * 3].country,
    zone: base[i * 3].zone,
    style: i,
    enabled: true,
    sort: i * 10,
  }))
  const venues = [],
    halls = [],
    figures = []
  const rooms = prayerRooms.map((r) => ({
    site: r.site,
    title: r.title,
    region: 'r' + r.style,
    enabled: true,
    capacity: 20,
    minutes: 5,
    festival: 20,
    chant: r.site === 22 ? 'blessing' : 'sutra',
  }))
  for (const r of prayerRooms)
    for (const [slot, c] of r.chapels.entries()) {
      let v = venues.find((x) => x.title === c.reference && x.city === c.city)
      if (!v) {
        v = {
          id: 'v' + venues.length,
          region: 'r' + r.style,
          city: c.city,
          title: c.reference,
          tradition: c.tradition,
          intro: '',
          notice: '',
          enabled: true,
          sort: venues.length * 10,
        }
        venues.push(v)
      }
      const id = 'h' + r.site + '-' + slot
      halls.push({ id, venue: v.id, title: c.title, site: r.site, slot, enabled: true, sort: slot * 10 })
      figures.push({
        id: c.study,
        hall: id,
        title: c.name,
        model: c.study,
        role: c.role,
        note: c.note || '',
        focus: c.focus || '',
        enabled: true,
        sort: 0,
        x: 0,
        y: 0,
        z: 0,
        yaw: 0,
        scale: 1,
      })
    }
  return {
    regions,
    venues,
    halls,
    figures,
    rooms,
    rewards: structuredClone(defaultRewards),
    banners: [],
    translations: [],
    maintenance: false,
    message: '',
  }
}
export const ordered = (a, b) => a.sort - b.sort
export function resolveDirectory(config, lang = 'zh-CN') {
  const translated = new Map(config.translations.filter((t) => t.lang === lang).map((t) => [t.target, t]))
  const local = (row) => {
    const t = translated.get(row.id)
    if (!t) return row
    const result = { ...row }
    for (const key of ['title', 'city', 'intro', 'notice', 'note', 'focus', 'tradition'])
      if (t[key]) result[key] = t[key]
    return result
  }
  const venues = new Map(config.venues.map((v) => [v.id, local(v)]))
  const area = new Map(config.regions.map((r) => [r.id, local(r)]))
  const models = new Map()
  for (const f of config.figures.filter((f) => f.enabled).sort(ordered)) {
    if (!models.has(f.hall)) models.set(f.hall, [])
    models.get(f.hall).push(local(f))
  }
  const rooms = config.rooms.map((room) => {
    const region = area.get(room.region)
    const chapels = config.halls
      .filter((h) => h.site === room.site)
      .sort((a, b) => a.slot - b.slot)
      .map((h) => {
        const v = venues.get(h.venue),
          figures = models.get(h.id) || [],
          f = figures[0]
        const open = room.enabled && region.enabled && h.enabled && v.enabled && !!f
        const entry = (statue) => ({
          ...originals.get(statue.model),
          reference: v.title,
          city: v.city,
          tradition: v.tradition,
          venue: v.id,
          venueIntro: v.intro,
          notice: v.notice,
          hallId: h.id,
          title: local(h).title,
          study: statue.id,
          model: statue.model,
          name: statue.title,
          role: statue.role,
          note: statue.note,
          focus: statue.focus,
          pose: [statue.x, statue.y, statue.z, statue.yaw, statue.scale],
          sort: h.sort,
          closed: !open,
        })
        return f
          ? { ...entry(f), companions: figures.slice(1).map(entry) }
          : { title: '休整中', name: '休整中', role: 0, closed: true, hallId: h.id, venue: v.id }
      })
    return {
      ...room,
      style: region.style,
      zone: region.zone,
      country: region.country === region.title ? region.title : region.country + ' · ' + region.title,
      chapels,
      closed: config.maintenance || !chapels.some((c) => !c.closed),
    }
  })
  return { rooms, area, venues }
}

export function installDirectory(data, lang = 'zh-CN') {
  const { rooms, area, venues } = resolveDirectory(data, lang)
  Object.assign(display, {
    rooms,
    version: data.version,
    maintenance: data.maintenance,
    message: data.message,
    banners: data.banners
      .filter((x) => x.enabled)
      .map((b) => {
        const t = data.translations.find((x) => x.target === b.id && x.lang === lang)
        return t ? { ...b, title: t.title, text: t.text || b.text } : b
      })
      .sort(ordered),
  })
  display.areas = [...area.values()].filter((a) => rooms.some((r) => r.region === a.id && !r.closed)).sort(ordered)
  regionalHalls.length = regionalTemples.length = 0
  for (const r of rooms) {
    const template = base[r.site] || base[r.style * 3]
    const room = { ...template, ...r, area: display.areas.findIndex((a) => a.id === r.region) }
    gardens[r.site] = room
    layouts[r.site] = layoutFor(room)
  }
  for (const [region, a] of display.areas.entries()) {
    const temples = []
    for (const v of [...venues.values()].filter((v) => v.region === a.id && v.enabled).sort(ordered)) {
      const entries = []
      for (const room of rooms.filter((r) => r.region === a.id && !r.closed)) {
        for (const [hall, c] of room.chapels.entries()) {
          if (c.venue !== v.id || c.closed) continue
          for (const item of [c, ...c.companions])
            entries.push({ ...item, site: room.site, hall, id: item.study, region })
        }
      }
      if (entries.length) temples.push({ ...v, halls: entries.sort(ordered) })
    }
    regionalTemples.push(temples)
    regionalHalls.push(temples.flatMap((t) => t.halls))
  }
  milestones.splice(0, milestones.length, ...data.rewards.filter((r) => r.enabled !== false))
}

// The native reader only needs open, published halls and their public descriptions.
// Keep the site/slot identifiers used by attendance, speech and garden orders.
export function visitorDirectory(config, active, language = 'zh-CN') {
  const { rooms } = resolveDirectory(config, language)
  const places = []
  for (const room of rooms) {
    if (room.closed || !active(room.site)) continue
    for (const [hall, main] of room.chapels.entries()) {
      if (main.closed) continue
      for (const figure of [main, ...main.companions]) {
        places.push({
          id: figure.study, site: room.site, hall, room: room.title, region: room.country, zone: room.zone,
          venue: figure.venue, reference: figure.reference, city: figure.city, title: figure.title,
          name: figure.name, note: figure.note, model: figure.model, chant: room.chant,
        })
      }
    }
  }
  return {
    version: config.version ?? 1, maintenance: config.maintenance,
    message: config.maintenance ? config.message : '', places,
  }
}
