export function calendarDate(zone, date = new Date()) {
  return date.toLocaleDateString('sv-SE', { timeZone: zone })
}
export const catalog = [
  { sku: 'visit', name: '支持山院维护', days: 0, cents: 300 },
  { sku: 'night', name: '灯影 · 30 天', days: 30, cents: 399 },
  { sku: 'year', name: '灯影 · 365 天', days: 365, cents: 2499 },
  { sku: 'memorial', name: '追思陈列 · 一年', days: 365, cents: 1699 },
  { sku: 'robe', name: '云纹礼衣 · 一年', days: 365, cents: 299 },
  { sku: 'bell', name: '星辉钟声 · 当天', days: 1, cents: 99 },
]
export function celebration(zone, date = new Date()) {
  const ymd = calendarDate(zone, date)
  const hour = Number(date.toLocaleString('en-GB', { hour: '2-digit', hourCycle: 'h23', timeZone: zone }))
  const lunar = new Intl.DateTimeFormat('en-US-u-ca-chinese', { timeZone: zone, month: 'numeric', day: 'numeric' })
  const lunarDay = (d) =>
    lunar
      .formatToParts(d)
      .filter((t) => ['month', 'day'].includes(t.type))
      .map((t) => t.value)
      .join('-')
  const tomorrow = new Date(date.getTime() + 86400000)
  const east = ['Asia/Shanghai', 'Asia/Seoul', 'Asia/Ho_Chi_Minh'].includes(zone)
  const eve = east ? lunarDay(tomorrow) === '1-1' : ymd.endsWith('-12-31')
  const newyear = east ? lunarDay(date) === '1-1' : ymd.endsWith('-01-01')
  const name = eve
    ? '岁末听钟'
    : newyear
      ? '迎新灯会'
      : { '03-21': '山花节', '06-21': '莲池夜游', '09-23': '秋风茶会', '12-21': '冬日共灯' }[ymd.slice(5)] || ''
  return { name, eve, newyear, hour, ymd, live: !!name && hour === 20, counting: eve && hour === 23 }
}
