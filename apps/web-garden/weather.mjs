// Coordinates are the centers of the cities in the selected collection.
// Never request the visitor's geolocation or forward browser headers.
const centers = {
  杭州: [30.27, 120.15],
  北京: [39.9, 116.4],
  台北: [25.04, 121.56],
  台南: [22.99, 120.2],
  宇治: [34.89, 135.8],
  奈良: [34.68, 135.81],
  庆州: [35.86, 129.22],
  曼谷: [13.75, 100.5],
  宁平: [20.25, 105.97],
  鹿野苑: [25.38, 83.02],
  三宝垄: [-6.97, 110.42],
}
export function conditions(code) {
  if (code === 0) return ['晴', 0]
  if (code <= 3) return ['多云', 0]
  if (code === 45 || code === 48) return ['雾', 0]
  if ([71, 73, 75, 77, 85, 86].includes(code)) return ['雪', 2]
  if (code >= 95) return ['雷雨', 1]
  return ['雨', 1]
}

export function cityWeather(request = fetch, now = Date.now) {
  const cache = new Map()
  return async function weather(city) {
    const center = centers[city]
    if (!Array.isArray(center)) return
    const old = cache.get(city)
    if (old?.until > now()) return old.result
    const url = new URL('https://api.open-meteo.com/v1/forecast')
    url.search = new URLSearchParams({
      latitude: center[0],
      longitude: center[1],
      current: 'temperature_2m,weather_code,is_day',
    })
    const result = request(url, { redirect: 'error', signal: AbortSignal.timeout(6000) })
      .then(async (response) => {
        if (!response.ok) return
        const { current } = await response.json()
        if (!Number.isFinite(current?.temperature_2m) || !Number.isInteger(current?.weather_code)) return
        const [label, weather] = conditions(current.weather_code)
        return {
          city,
          label,
          weather,
          temperature: Math.round(current.temperature_2m),
          night: current.is_day === 0,
        }
      })
      .catch(() => undefined)
    cache.set(city, { until: now() + 15 * 60000, result })
    return result
  }
}
