import { visitorDirectory } from './directory.js'
import { cityWeather } from './weather.mjs'
import { createHash, randomBytes } from 'node:crypto'
import { templeSpeech } from './speech.mjs'
import { platform } from './platform.mjs'
import { gzipSync } from 'node:zlib'
import { createServer } from 'node:http'
import { WebSocketServer } from 'ws'
import { readFileSync, createReadStream } from 'node:fs'
import { community } from './community.mjs'
import { celebration } from './seasons.js'
import { mkdirSync } from 'node:fs'
import { gardens, walkable, layouts, hallCount } from './guide.js'

export function hostedSettings(env) {
  if (!env.GARDEN_PUBLIC_URL && !env.GARDEN_PLATFORM_API && !env.GARDEN_ADMIN_ORIGIN) return null
  const url = new URL(env.GARDEN_PUBLIC_URL)
  if (
    url.protocol !== 'https:' ||
    url.username ||
    url.password ||
    url.search ||
    url.hash ||
    !/^\/(?:[a-zA-Z0-9_-]+\/)*$/.test(url.pathname)
  )
    throw Error('GARDEN_PUBLIC_URL requires an HTTPS directory URL ending in /')
  const shared = platform(env.GARDEN_PLATFORM_API, env.GARDEN_ADMIN_ORIGIN)
  if (shared.adminOrigin === url.origin) throw Error('管理端需要单独的来源')
  if (env.GARDEN_SPEECH_DIR) shared.speech = templeSpeech(env.GARDEN_SPEECH_DIR)
  return {
    origin: url.origin,
    path: url.pathname,
    platform: shared,
    weather: env.GARDEN_CITY_WEATHER === 'open-meteo' ? cityWeather() : null,
  }
}
export function gardenServer(html, file = ':memory:', hosting = null) {
  const rooms = new Map(),
    worlds = new Map()
  const seats = new Map()
  const data = community(
    file,
    undefined,
    undefined,
    (site, event = { kind: 'refreshLights' }) => {
      for (const [name, room] of rooms) if (name.startsWith(site + '-')) {
        send(room,event)
        if (event.kind==='catalog' && !data.active(site))for(const p of room.values())p.ws.close(4004,'closed')
      }
    },
    hosting,
    (user, site, key) => {
      const seat = seats.get(key)
      if (seat && seat.user === user && seat.site === site) return seat
    },
    (site,id)=>{
      const list=[]
      for(const [name,room] of rooms){
        const [key,branch]=name.split('-').map(Number)
        if(id&&key===site&&room.has(id)){
          room.get(id).ws.close(4003,'moderation')
          return true
        }
        list.push({site:key,branch,count:room.size,connections:[...room.values()].map(v=>({id:v.guest.id,alias:v.guest.alias,guest:v.touring}))})
      }
      return id?false:list
    },
  )
  const liveWorld = (key) => {
    if (!worlds.has(key)) worlds.set(key, data.loadWorld(key))
    const w = worlds.get(key)
    const time = Date.now()
    w.lamps = (w.lamps || []).filter((exp) => exp > time)
    // Existing lamps belong to the common stand. Only new hall lamps carry a destination.
    w.hallLamps = (w.hallLamps || []).filter((lamp) => lamp.expires > time)
    w.lights = w.lamps.length + w.hallLamps.length
    w.wishes = (w.wishes || []).filter((exp) => exp > time)
    return w
  }
  const pages = new Map()
  const server = createServer((req, res) => {
    res.setHeader('Cache-Control', 'no-store')
    const path = req.url.split('?')[0]
    if (path === '/directory.json') {
      if (req.method !== 'GET' && req.method !== 'HEAD') return res.writeHead(405).end()
      const language = new URL(req.url, 'http://localhost').searchParams.get('lang') || 'zh-CN'
      const catalog = visitorDirectory(data.ops.pub.catalog(), data.active, language)
      return res.writeHead(200, { 'Content-Type': 'application/json;charset=utf-8' }).end(JSON.stringify(catalog))
    }
    const asset=path.match(/^\/sculpture\/(stl-[a-f0-9-]+)$/)
    if(asset){
      const bytes=data.ops.pub.mesh(asset[1])
      if(!bytes)return res.writeHead(404).end()
      return res.writeHead(200,{'Content-Type':'application/octet-stream','Cache-Control':'private,max-age=300'}).end(bytes)
    }
    const reading = /^\/recitation\/(heart-[0-9]|prayer-[0-5])\.mp3$/.test(path)
    if (reading || /^\/bronzes\/\d{3,7}-(hall|detail)\.bin$/.test(path)) {
      const file = createReadStream('dist' + path)
      file.once('error', () => {
        if (!res.headersSent) res.writeHead(404)
        res.end()
      })
      file.once('open', () => {
        res.setHeader('Content-Type', reading ? 'audio/mpeg' : 'application/octet-stream')
        res.setHeader('Cache-Control', 'public,max-age=3600')
        file.pipe(res)
      })
      return
    }
    if (path === '/api') return data.route(req, res)
    if (path === '/studio' && hosting?.platform && data.ops.pub.version()>1 && req.headers.host===new URL(hosting.platform.adminOrigin).host){
      // Preserve direct bookmarks; the hosted workbench now lives in the console.
      return res.writeHead(302,{Location:'/admin/marketing/garden'}).end()
    }
    if (!['/', '/studio', '/reading'].includes(path)) {
      res.writeHead(404).end()
      return
    }
    if(path!=='/studio'&&data.ops.pub.active().maintenance){
      const note=data.ops.pub.active().message||'当前正在维护，请稍后再来。'
      res.writeHead(200,{'Content-Type':'text/html;charset=utf-8'})
      return res.end('<!doctype html><meta name="viewport" content="width=device-width"><main style="padding:12%;font:18px/1.8 serif"><h1>问玄·十方</h1>'+note+'<p><a href="/c/" target="_top">返回首页</a></p></main>')
    }
    const page = typeof html === 'function' ? html() : html
    if (hosting?.platform) {
      res.setHeader('Content-Security-Policy', "frame-ancestors 'self'")
      if (
        path === '/studio'
          ? req.headers.host !== new URL(hosting.platform.adminOrigin).host
          : req.headers.host !== new URL(hosting.origin).host
      )
        return res.writeHead(404).end()
    }
    // Only the public HTML template is cached. The admin return route has its own entry.
    const target = path === '/studio' ? '/admin/marketing/garden' : hosting?.path
    const input = Buffer.isBuffer(page) ? page : Buffer.from(page)
    let entry = pages.get(target)
    const revision=data.ops.pub.version()
    if (!entry || entry.revision!==revision || !entry.input.equals(input)) {
      let body = hosting?.platform
        ? Buffer.from(
            input
              .toString('utf8')
              .replace(
                '<head>',
                '<head><script>if(!window.frameElement?.wenxuan)location.replace("' +
                  target +
                  '"+location.search)</script>',
              ),
          )
        : input
      if(path!=='/studio'&&revision>1){
        const config=JSON.stringify(data.ops.pub.catalog()).replaceAll('<','\\u003c')
        body=Buffer.from(body.toString().replace('<head>',()=>'<head><script>window.shifangDirectory='+config+'</script>'))
      }
      entry = { input, body, revision, tag: 'W/"' + createHash('sha256').update(body).digest('hex') + '"' }
      pages.set(target, entry)
    }
    // Only the visitor shell is shared across visits. Player state stays in the live API.
    if (path !== '/studio' && (req.method === 'GET' || req.method === 'HEAD')) {
      res.setHeader('Cache-Control', 'private, no-cache')
      res.setHeader('Vary', 'Accept-Encoding')
      res.setHeader('ETag', entry.tag)
      const tags = req.headers['if-none-match']?.split(',').map(tag => tag.trim().replace(/^W\//, ''))
      if (tags?.includes(entry.tag.slice(2)) || tags?.includes('*')) return res.writeHead(304).end()
    }
    const accept = req.headers['accept-encoding'] || ''
    const compress = accept.split(',').some((item) => {
      const [codec, quality] = item
        .trim()
        .toLowerCase()
        .split(/\s*;\s*q\s*=\s*/)
      return codec === 'gzip' && (quality === undefined || Number(quality) > 0)
    })
    let body = entry.body
    if (compress) {
      body = entry.gzip ??= gzipSync(body, { level: 6 })
      res.setHeader('Content-Encoding', 'gzip')
    }
    res
      .writeHead(200, {
        'Content-Type': 'text/html; charset=utf-8',
        Vary: 'Accept-Encoding',
        'Content-Length': body.length,
      })
      .end(body)
  })
  const hub = new WebSocketServer({
    server,
    path: '/garden',
    maxPayload: 2048,
    verifyClient: hosting
      ? ({ origin, req }) => origin === hosting.origin && (!hosting.platform || hosting.platform.accept(req))
      : undefined,
  })
  const sweep = setInterval(() => {
    for (const [key, world] of worlds) {
      const { newyear, ymd } = celebration(gardens[key].zone)
      const oldLights = world.lights,
        oldWishes = world.wishes.length
      const final = newyear && world.finale !== ymd
      liveWorld(key)
      if (!final && oldLights === world.lights && oldWishes === world.wishes.length) continue
      if (final) {
        world.finale = ymd
        world.rings = 108
      }
      data.saveWorld(key, world)
      for (const [n, r] of rooms)
        if (n.startsWith(key + '-')) {
          if (final) send(r, { kind: 'midnight' })
          send(r, { kind: 'world', world })
        }
    }
  }, 5000)
  sweep.unref()
  let stopped=false
  server.on('close', () => {
    stopped=true
    hosting?.platform?.speech?.close()
    clearInterval(sweep)
    data.close()
  })
  function attendance() {
    const counts = {}
    for (const [n, r] of rooms) {
      const site = n.split('-')[0]
      counts[site] = (counts[site] || 0) + r.size
    }
    for (const room of rooms.values()) send(room, { kind: 'occupancy', counts })
  }
  let serial = 0
  function send(room, event) {
    const packet = JSON.stringify(event)
    for (const visitor of room.values()) visitor.ws.send(packet)
  }
  hub.on('connection', (ws, req) => {
    const key = Number(new URL(req.url, 'http://localhost').searchParams.get('site'))
    if (!gardens[key] || !data.active(key)) return ws.close(4004, 'closed')
    let branch = 1
    while (rooms.get(key + '-' + branch)?.size >= (gardens[key].capacity||20)) branch++
    const name = key + '-' + branch
    if (!rooms.has(name)) rooms.set(name, new Map())
    const room = rooms.get(name)
    const world = liveWorld(key),
      id = ++serial
    const used = new Set([...room.values()].map((i) => i.slot))
    let slot = 0
    while (used.has(slot)) slot++
    const spawn = { x: [0, -1.65, 1.65, -3.6, 3.6][slot % 5], z: -2 + 1.55 * Math.floor(slot / 5) }
    const guest = { id, ...spawn, yaw: 0, pose: 'idle', look: {}, alias: '善友' + id }
    const ticket = req.gardenTicket
    const touring = ticket?.user === null
    const seatKey = ticket?.user ? randomBytes(18).toString('hex') : undefined
    let extra = ticket?.look ?? {}
    let baseLook = {}
    const visitor = { ws, guest, slot, teacup: null, touring }
    room.set(id, visitor)
    const joinedAt=Date.now()
    data.ops.visit(key,ticket?.user)
    ws.send(
      JSON.stringify({
        kind: 'welcome',
        id,
        branch,
        world,
        spawn,
        incense: room.incense || 0,
        seatKey,
        now: Date.now(),
      }),
    )
    const city = gardens[key].chapels?.[0].city
    function tellWeather() {
      if (!hosting?.weather || !city) return
      hosting.weather(city).then((info) => {
        if (ws.readyState === 1) ws.send(JSON.stringify({ kind: 'weather', info, now: Date.now() }))
      })
    }
    tellWeather()
    const snapshot = () => send(room, { kind: 'room', people: [...room.values()].map((p) => p.guest) })
    let purchased = {}
    if (seatKey) {
      purchased = ticket.purchased ?? {}
      seats.set(seatKey, {
        user: ticket.user,
        site: key,
        branch,
        dress(items, gear) {
          if (items) purchased = items
          extra = { ...purchased, ...gear }
          guest.look = { ...baseLook, ...extra }
          snapshot()
        },
      })
    }
    snapshot()
    attendance()
    ws.on('message', (buf) => {
      let d
      try {
        d = JSON.parse(buf.toString())
      } catch {
        return
      }
      if (d?.kind === 'weather') {
        tellWeather()
        return
      }
      if (touring && (d?.kind !== 'move' || !['walk', 'greet', 'bow', 'idle'].includes(d.pose))) return
      if (d?.kind === 'move' && [d.x, d.z, d.yaw].every(Number.isFinite) && walkable(d.x, d.z, layouts[key])) {
        const pose = [
          'idle',
          'walk',
          'bow',
          'sit',
          'greet',
          'bead',
          'wood',
          'incense',
          'tile',
          'carry',
          'tea',
          'wave',
        ].includes(d.pose)
          ? d.pose
          : 'idle'
        const look = {}
        for (const [field, limit] of Object.entries({
          avatar: 8,
          outfit: 7,
          color: 7,
          hair: 6,
          skin: 5,
          face: 3,
          bag: 2,
          cheeks: 3,
          ornament: 1,
          hairColor: 7,
          beads: 4,
          wood: 2,
        })) {
          const val = d.look?.[field]
          if (Number.isInteger(val) && val >= 0 && val <= limit) look[field] = val
        }
        const seat =
          pose === 'sit' && Number.isInteger(d.seat) && d.seat >= 0 && d.seat < hallCount(key) * 3 ? d.seat : null
        if (seat !== null) {
          const h = layouts[key][Math.floor(seat / 3)]
          const dist = Math.hypot(h.x - d.x, h.z - d.z)
          if (dist > 2.85) {
            ws.send(JSON.stringify({ kind: 'occupied' }))
            return
          }
        }
        if (seat !== null && [...room.values()].some((i) => i.guest.id !== id && i.guest.seat === seat)) {
          ws.send(JSON.stringify({ kind: 'occupied' }))
          return
        }
        if (!touring && typeof d.alias === 'string' && d.alias.trim().length <= 10)
          guest.alias = d.alias.trim() || '善友' + id
        baseLook = look
        Object.assign(guest, { x: d.x, z: d.z, yaw: d.yaw, pose, look: { ...look, ...extra }, seat })
        snapshot()
      } else if (d?.kind === 'offerTea') {
        const other = room.get(d.to)
        if (
          !other ||
          other.touring ||
          other === visitor ||
          other.teacup ||
          Math.hypot(guest.x - layouts[key][9].x, guest.z - layouts[key][9].z) > 3.35
        ) {
          ws.send(JSON.stringify({ kind: 'teaUnavailable' }))
          return
        }
        other.teacup = { from: id, alias: guest.alias }
        other.ws.send(JSON.stringify({ kind: 'inviteTea', alias: guest.alias }))
        ws.send(JSON.stringify({ kind: 'teaSent', alias: other.guest.alias }))
      } else if (d?.kind === 'acceptTea' || d?.kind === 'returnTea') {
        if (!visitor.teacup) return
        const cup = visitor.teacup
        visitor.teacup = null
        if (d.kind === 'returnTea') {
          setAside()
          ws.send(JSON.stringify({ kind: 'teaReturned' }))
        } else {
          ws.send(JSON.stringify({ kind: 'acceptedTea', alias: cup.alias }))
          room.get(cup.from)?.ws.send(JSON.stringify({ kind: 'teaThanks', alias: guest.alias }))
        }
      } else if (['bell', 'tea', 'drink', 'lamp', 'tile', 'incense', 'wish'].includes(d?.kind)) {
        liveWorld(key)
        if (d.kind === 'drink' && !world.tea) {
          ws.send(JSON.stringify({ kind: 'empty' }))
          return
        }
        if (d.kind === 'tea') world.tea++
        if (d.kind === 'drink') {
          world.tea--
          ws.send(JSON.stringify({ kind: 'received' }))
        }
        if (d.kind === 'tile') world.tiles++
        if (d.kind === 'lamp') {
          const expires = Date.now() + 86400000
          if (d.hall == null) world.lamps.push(expires)
          else if (Number.isInteger(d.hall) && d.hall >= 0 && d.hall < hallCount(key) && !layouts[key][d.hall].hidden)
            world.hallLamps.push({ hall: d.hall, expires })
          else return
        }
        if (d.kind === 'incense') room.incense = (room.incense || 0) + 1
        if (d.kind === 'wish') world.wishes.push(Date.now() + 14 * 86400000)
        if (d.kind === 'bell') {
          const season = celebration(gardens[key].zone)
          if (season.counting) {
            if (world.eve !== season.ymd) {
              world.eve = season.ymd
              world.rings = 0
            }
            world.rings = Math.min(107, world.rings + 1)
          }
        }
        if (['bell', 'incense', 'wish'].includes(d.kind))
          send(room, { kind: d.kind, id, incense: d.kind === 'incense' ? room.incense : undefined })
        if (d.kind !== 'incense') {
          liveWorld(key)
          data.saveWorld(key, world)
          for (const [n, r] of rooms) if (n.startsWith(key + '-')) send(r, { kind: 'world', world })
        }
      }
    })
    function setAside() {
      world.tea++
      data.saveWorld(key, world)
      for (const [n, r] of rooms) if (n.startsWith(key + '-')) send(r, { kind: 'world', world })
    }
    ws.on('close', () => {
      if (seatKey) seats.delete(seatKey)
      room.delete(id)
      if(stopped)return
      data.ops.stat(key,'staySeconds',Math.max(0,Math.round((Date.now()-joinedAt)/1000)))
      data.ops.stat(key,'departures')
      if (visitor.teacup) setAside()
      if (!room.size) rooms.delete(name)
      else snapshot()
      attendance()
    })
  })
  return server
}
if (import.meta.main) {
  const port = Number(process.env.PORT || 5198)
  if (!process.env.GARDEN_STORE) mkdirSync('.local', { recursive: true })
  gardenServer(
    () => readFileSync('dist/index.html'),
    process.env.GARDEN_STORE || '.local/garden.sqlite',
    hostedSettings(process.env),
  ).listen(port, '127.0.0.1', () => console.log('http://127.0.0.1:' + port + '/'))
}
