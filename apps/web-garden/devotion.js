import { calendarDate } from './seasons.js'

export const colors = [
  ['朱砂', '#e95942'],
  ['杏黄', '#f2b650'],
  ['桃粉', '#eb81a0'],
  ['松青', '#50bdac'],
  ['青蓝', '#73a8ed'],
  ['藤紫', '#b095dc'],
]
export const exercises = {
  greet: '合掌',
  bow: '礼拜',
  wood: '木鱼',
  bead: '念珠',
  sit: '静坐',
  recite: '诵经',
  lamp: '点灯',
  incense: '上香',
  bell: '敲钟',
  wish: '许愿',
  tea: '奉茶',
  tile: '添瓦',
}
export const milestones = [
  { days: 7, title: '菩提子念珠', part: 'beads', value: 7 },
  { days: 21, title: '红木木鱼', part: 'wood', value: 4 },
  { days: 49, title: '海青', part: 'robe', value: 1 },
  { days: 108, title: '沉香念珠', part: 'beads', value: 8 },
  { days: 365, title: '袈裟', part: 'robe', value: 2 },
]

export function paidLook(orders, now = Date.now()) {
  const outfit = ['han', 'kimono', 'hanbok', 'thai', 'aodai', 'sari', 'kebaya']
  const look = {}
  for (const item of orders) {
    if (!item.equipped || item.status !== 'paid' || (item.expires && item.expires * 1000 <= now)) continue
    if (item.category === 'outfit' && outfit.includes(item.sku)) {
      look.outfit = outfit.indexOf(item.sku) + 1
      look.color = [4, 1, 5, 7, 3, 6, 2][look.outfit - 1]
      look.brocade = true
    }
    if (item.sku === 'rosewood') look.beads = 5
    if (item.sku === 'rudraksha') look.beads = 6
    if (item.sku === 'bronze') look.wood = 3
  }
  return look
}

// Calendar days use the account's first temple zone, even when a visit crosses borders.
export function progress(rows, today, gear = {}) {
  const dates = new Map()
  const totals = {}
  for (const row of rows) {
    if (row.day > today || !Object.hasOwn(exercises, row.kind) || row.n < 1) continue
    dates.set(row.day, (dates.get(row.day) || 0) + row.n)
    totals[row.kind] = (totals[row.kind] || 0) + row.n
  }
  const day = 86400000
  const todayMs = Date.parse(today)
  let previous = -Infinity,
    streak = 0,
    longest = 0
  for (const date of [...dates.keys()].sort()) {
    const at = Date.parse(date)
    streak = at - previous === day ? streak + 1 : 1
    previous = at
    longest = Math.max(streak, longest)
  }
  if (todayMs - previous > day) streak = 0
  const recent = Array.from({ length: 35 }, (_, i) => {
    const date = new Date(todayMs + (i - 34) * day).toISOString().slice(0, 10)
    return { date, count: dates.get(date) || 0 }
  })
  const equipped = {}
  for (const { part, value, days } of milestones) {
    if (longest >= days && gear[part] === value) equipped[part] = value
  }
  return { today, totalDays: dates.size, streak, longest, totals, recent, equipped }
}

export function practiceDate(zone, timestamp) {
  return calendarDate(zone, new Date(timestamp))
}

export function occasion(date, zone, now) {
  if (!date) return null
  const today = practiceDate(zone, now)
  const year = Number(today.slice(0, 4))
  const suffix = date.slice(4)
  for (let y = year; y <= year + 4; y++) {
    const value = y + suffix
    const ms = Date.parse(value)
    if (value > date && value >= today && Number.isFinite(ms) && new Date(ms).toISOString().slice(0, 10) === value)
      return { date: value, remaining: (ms - Date.parse(today)) / 86400000 }
  }
  return null
}
