import { gardens } from './guide.js'
import { occasion } from './devotion.js'

export function validCatalog(result) {
  const mode =
    result.channel === 'mock'
      ? !result.mode || result.mode === 'mock'
      : result.channel === 'stripe' && ['stripe_test', 'stripe_live'].includes(result.mode)
  return result.currency === 'CNY' && mode && Array.isArray(result.orders) && Array.isArray(result.products)
}

export function presentation(item) {
  return { ...item, orderNo: 'display-' + item.id, status: 'paid', visibility: 'public', shared: true }
}

export function liveOrders(orders, mode, now = Date.now()) {
  return orders.filter(
    (o) => (o.mode ?? 'mock') === mode && o.status === 'paid' && (!o.expires || o.expires * 1000 > now),
  )
}

export function nextMemorial(item, now = Date.now()) {
  if (item.category !== 'memory' || !item.details.died || item.status !== 'paid') return null
  const date = occasion(item.details.died, gardens[item.site].zone, now)
  if (
    !date ||
    date.date > new Date(item.expires * 1000).toLocaleDateString('sv-SE', { timeZone: gardens[item.site].zone })
  )
    return null
  return date
}

export function reminderCalendar(item, now = Date.now()) {
  const next = nextMemorial(item, now)
  if (!next) return null
  const stamp = new Date(now).toISOString().slice(0, 19).replace(/[-:]/g, '') + 'Z'
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Wenxuan//Remembrance//ZH',
    'BEGIN:VEVENT',
    'UID:' + item.publicId + '-' + next.date + '@wenxuan',
    'DTSTAMP:' + stamp,
    'DTSTART;VALUE=DATE:' + next.date.replaceAll('-', ''),
    'SUMMARY:问玄 · 追思纪念日',
    'BEGIN:VALARM',
    'TRIGGER:-P3D',
    'ACTION:DISPLAY',
    'DESCRIPTION:三天后是追思纪念日',
    'END:VALARM',
    'END:VEVENT',
    'END:VCALENDAR',
    '',
  ].join('\r\n')
}

// A bell is heard once by people who were already here. A later visitor
// still sees the inscription but does not replay prior payments.
export function bellListener() {
  let joined
  const heard = new Set()
  return (snapshot) => {
    const bells = snapshot.displays.filter((row) => row.category === 'bell')
    const fresh = bells.filter(
      (row) => joined !== undefined && row.paid >= joined && row.paid >= snapshot.now - 90 && !heard.has(row.id),
    )
    heard.clear()
    for (const item of bells) heard.add(item.id)
    joined ??= snapshot.now
    return fresh
  }
}
