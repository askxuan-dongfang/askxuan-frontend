import {gardens} from './guide.js'
import { celebration } from './seasons.js'

const sutra = [
  '观自在菩萨',
  '行深般若波罗蜜多时',
  '照见五蕴皆空',
  '度一切苦厄',
  '舍利子，色不异空',
  '空不异色',
  '色即是空',
  '空即是色',
  '受想行识',
  '亦复如是',
]
const blessing = [
  '愿今日心静如水',
  '愿所行常怀善意',
  '愿亲人平安',
  '愿远行有归期',
  '愿一言一行皆有分寸',
  '愿所遇皆得安宁',
]
export const lineMs = 5000
export const linesFor = (site) => ((gardens[site]?.chant??(site===22?'blessing':'sutra'))==='blessing'?blessing:sutra)
export function liturgy(site, zone, now) {
  const date = new Date(now)
  const festival = celebration(zone, date)
  const localMinute = Number(date.toLocaleString('en-GB', { timeZone: zone, minute: '2-digit' }))
  const offset = localMinute * 60000 + date.getUTCSeconds() * 1000 + date.getUTCMilliseconds()
  const duration = (festival.live ? gardens[site]?.festival??20 : gardens[site]?.minutes??5)*60000
  const lines = linesFor(site)
  return {
    title: lines===blessing ? '平安祈愿文' : '心经节选',
    occasion: festival.live ? festival.name : '整点共诵',
    festival: festival.live,
    active: offset < duration,
    start: now - offset,
    end: now - offset + duration,
    index: Math.floor(offset / lineMs) % lines.length,
    offset: offset % lineMs,
    lines,
  }
}

// Only the fixed lines above can be read. Readers share one in-memory audio buffer per line.
export function liturgyAudio(speech) {
  const cache = new Map()
  return async function voice(site, line) {
    if (!Number.isInteger(line) || !linesFor(site)[line]) throw new RangeError('请选择经文')
    const text = linesFor(site)[line]
    if (!speech?.ready) return { available: false }
    if (!cache.has(text)) {
      const result = speech.synthesize(text + '。', { speaker: 47, rate: 0.69 }, '47', AbortSignal.timeout(25000))
      cache.set(text, result)
    }
    const pending = cache.get(text)
    try {
      const audio = await pending
      if (!audio) cache.delete(text)
      return audio ? { audio } : { available: false }
    } catch (error) {
      cache.delete(text)
      throw error
    }
  }
}
