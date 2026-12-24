import { wishMenu, hallBar, priceLabel, memorialHall, resumePrayer } from './rites.js'
import {display,installDirectory,languageCodes} from './directory.js'
import { altarStudy, firstRegion, regionalHalls, regionalTemples } from './temples.js'
import { openMuseum } from './museum-view.js'
import { historyVolumes } from './history-volumes.js'
import { distanceFor, cameraOrbit, courtyardLens, nearLimit, farLimit } from './viewpoint.js'
import { deviceMarker, resolveMarker, displayLights } from './lanterns.js'
import { mountOracle } from './oracle.js'
import { label, localize } from './labels.js'
import { prayerDialog } from './prayer.js'
import { figureFor } from './figures.js'
import { pages, api, enterSeat } from './pages.js'
import { validCatalog, liveOrders, presentation, nextMemorial, bellListener } from './courtyard-feed.js'
import { colors, paidLook } from './devotion.js'
import { drawSlipCard, slipAction } from './slips.js'
import { chantPlayer } from './listening.js'
import { practiceJournal, deviceJournal } from './journey.js'
import { celebration } from './seasons.js'
import { landscape, wayfinder, makePortrait } from './illustrations.js'
import * as T from 'three'
import {
  gardens,
  selectLayout,
  visitorSite,
  places,
  outfits,
  lines,
  menuLanguages,
  halls,
  hallFloor,
  walkable,
  pathTo,
  nearPoint,
} from './guide.js'
import { courtyard } from './scene.js'
import { frameBudget } from './rendering.js'
import { pilgrimsReady } from './pilgrims.js'
import { avatarChoice, people, savedAvatar } from './pilgrims/catalog.js'
import { traveller } from './traveller.js'

const $ = (s) => document.querySelector(s),
  canvas = $('#world'),
  panel = $('#panel'),
  content = $('#content')
const scene = new T.Scene(),
  camera = new T.PerspectiveCamera(48, 1, 0.12, 145)
const host = window.frameElement?.wenxuan
const guest = host?.guest === true
const params = new URLSearchParams(location.search)
const base = new URL('./', location.href)
const entryRoute = location.pathname.slice(base.pathname.length)
const office = entryRoute === 'studio'
const usePaper = office || params.has('light') || entryRoute === 'reading'
const gl = usePaper ? null : canvas.getContext('webgl2', { antialias: true, powerPreference: 'high-performance' })
const renderer = gl ? new T.WebGLRenderer({ canvas, context: gl }) : null
if (renderer) {
  renderer.shadowMap.enabled = true
  renderer.shadowMap.autoUpdate = false
  renderer.shadowMap.type = T.PCFShadowMap
} else {
  document.body.classList.add('paper')
  if (office) document.body.classList.add('office')
  if (office && host) document.body.classList.add('embedded')
}
canvas.addEventListener('webglcontextlost', (event) => {
  event.preventDefault()
  location.search = '?site=' + site + '&light=1'
})
const key = 'yunxiu.garden.v1' + (host ? '.' + host.owner : '')
const local = JSON.parse(localStorage.getItem(key) || 'null') || {
  look: {},
  counts: {},
  history: [],
  night: false,
  volume: 55,
  visits: [],
  stamps: {},
  tiles: 0,
}
const { save, saveSoon, flush } = deviceJournal(() => localStorage.setItem(key, JSON.stringify(local)))
const nickname = () =>
  ['松风', '烟岚', '映月', '晴川', '听澜', '见山', '清和', '素心'][Math.floor(Math.random() * 8)] +
  String(10 + Math.floor(Math.random() * 90))
if (!local.alias) {
  local.alias = nickname()
  saveSoon()
}
const localDirectory=globalThis.shifangDirectory
if(localDirectory)installDirectory(localDirectory,languageCodes[local.lang||0])
const requestedSite = Number(params.get('site') ?? local.site ?? firstRegion)
let site
let remoteRevision=display.version
let world,
  avatar,
  region,
  ws,
  myId,
  branch = 1,
  offline = true
let incenseCount = 0,
  offeringProducts = [],
  quickPlace = null,
  quickCount = -1
const lampCounts = []
let stats = { tiles: 0, tea: 0, lights: 0 }
const me = { x: 0, z: -2, yaw: 0, pose: 'idle' },
  others = new Map()
const target = new T.Vector3(),
  view = new T.Vector3()
let desiredDistance = distanceFor(innerWidth, innerHeight)
let activeHall = null,
  voiceHall = null,
  hallBounds = []
let cameraRadius = desiredDistance
let angle = 0,
  arrivalAngle = null,
  dist = distanceFor(innerWidth, innerHeight),
  pitch = 0.262,
  route = [],
  dest = null,
  poseUntil = 0,
  pressed = new Set()
let tick = 0,
  nextSend = 0,
  reach = 0,
  toastTimer,
  calmSince = 0,
  calmLength = 0
let turns = 0,
  lastRing = null
const glyphs = {
  listen:
    'M2 14v-3a10 10 0 0 1 20 0v3M2 14a2 2 0 0 1 2-2h2v8H4a2 2 0 0 1-2-2zM22 14a2 2 0 0 0-2-2h-2v8h2a2 2 0 0 0 2-2zM10 10v4m4-6v8',
  gift: 'M3 11l3-3 6 3 6-3 3 3-3 7H6zM12 11V3m-3 3 3-3 3 3M9 21h6',
  locale: 'M2 12a10 10 0 1 0 20 0 10 10 0 0 0-20 0M2 12h20M12 2c-6 5-6 15 0 20M12 2c6 5 6 15 0 20',
  wood: 'M4 15q0-7 8-7t8 7q0 5-8 5t-8-5zM8 17l8-3M14 7l5-5M17 4l2 2',
  bead: 'M12 3a9 9 0 1 0 .1 0M12 1v4m0 14v4M1 12h4m14 0h4M4 4l3 3m10 10 3 3M4 20l3-3M17 7l3-3',
  meditate: 'M9 5a3 3 0 1 0 6 0 3 3 0 1 0-6 0M3 16q4 0 6-6h6q2 6 6 6M9 15l-5 4q0 2 3 2h10q3 0 3-2l-5-4M10 19h4',

  collection:
    'M12 2Q3 6 4 12q0 6 8 9 8-3 8-9Q21 6 12 2zM9 18c-3-3-1-6 3-6s6 3 3 6M12 6a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5M6 21h12',
  greet: 'M12 3v14M4 21l5-4 1-12Q10 3 12 3Q14 3 14 5l1 12 5 4M2 17l4-4 1-5M22 17l-4-4-1-5',
  bow: 'M9 4a2.5 2.5 0 1 0 5 0 2.5 2.5 0 0 0-5 0M5 19l1-6q2-5 6-4l6 4 3 5M9 14l-2 7h9l-1-6M2 21h20',
  voiceNow: 'M9 6a3 3 0 0 1 6 0v5a3 3 0 0 1-6 0ZM5 10a7 7 0 0 0 14 0M12 17v4M9 21h6',
  library: 'M3 4c3-1 6 0 9 2 3-2 6-3 9-2v15c-4-1-6 0-9 2-3-2-6-3-9-2z M12 6v15M6 9l3 1m6 0 3-1',
  map: 'M2 5l7-3 7 3 6-3v17l-6 3-7-3-7 3z M9 2v17 M16 5v17',
  draw: 'M5 9h14l-2 13H7z M8 9L5 3 M12 9V2 M16 9l3-6 M10 15h4',
  ritual: 'M12 21C4 21 2 16 2 10q7 0 10 9 3-9 10-9 0 11-10 11z M7 11q0-5 5-9 5 4 5 9',
  wish: 'M5 6h14l-1 12H6z M4 6h16 M8 3h8 M12 18v4 M9 18V6 M15 6v12',
  self: 'M8 7a4 4 0 1 0 8 0 4 4 0 1 0-8 0 M4 21c0-10 16-10 16 0z',
  fit: 'M8 3H6L1 8l4 4 2-2v11h10V10l2 2 4-4-5-5h-2q-4 6-8 0z',
  sound: 'M3 9h4l5-5v16l-5-5H3z M16 8q4 4 0 8 M19 5q7 7 0 14',
  mute: 'M3 9h4l5-5v16l-5-5H3z M16 9l6 6 M22 9l-6 6',
  settings:
    'M3 6h10 M17 6h4 M3 12h3 M10 12h11 M3 18h9 M16 18h5 M13 6a2 2 0 1 0 4 0 2 2 0 1 0-4 0 M6 12a2 2 0 1 0 4 0 2 2 0 1 0-4 0 M12 18a2 2 0 1 0 4 0 2 2 0 1 0-4 0',
  help: 'M2 12a10 10 0 1 0 20 0 10 10 0 1 0-20 0 M9 9c0-5 7-4 6 0 0 2-3 2-3 5 M12 17v.5',
  center: 'M3 12a9 9 0 1 0 18 0 9 9 0 1 0-18 0 M15 8l-2 5-5 2 2-5z',
}
const icon = (k) =>
  '<svg viewBox="0 0 24 24" width="21" height="21" stroke="currentColor" stroke-width="1.65" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="' +
  glyphs[k] +
  '"/></svg>'
const button = (act, label, cls = '') =>
  '<button type="button" class="' + cls + '" data-act="' + act + '">' + label + '</button>'
const esc = (text) => String(text).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')
const compact = matchMedia('(max-width: 760px), (max-height: 520px) and (pointer: coarse)')
let practising = false
function bar() {
  document.documentElement.lang = ['zh-CN', 'zh-TW', 'en', 'ja', 'ko', 'vi', 'th', 'hi', 'id', 'ms', 'tl'][
    local.lang || 0
  ]
  if (host && !office) {
    const home = $('#backHome')
    home.hidden = false
    home.title = label('返回首页', local.lang)
    home.setAttribute('aria-label', home.title)
    home.querySelector('span').textContent = compact.matches ? label('首页', local.lang) : home.title
  }
  $('#objectCredit').textContent = label('观像', local.lang)
  const tools = [
    ...(!compact.matches
      ? [
          ['map', '寺院地图'],
          ['locale', '语言'],
        ]
      : []),
    ['listen', '聆听诵经'],
    ...(guest ? [['login', '登录问玄']] : [['voiceNow', '语音祈愿']]),
    ['sound', audio ? '静音' : '开启声音'],
    ['settings', '设置'],
    ...(!compact.matches
      ? [['self', '我的'], ['wish', '祈愿'], ...(host?.payments || guest ? [['gift', '随喜供养']] : [])]
      : []),
  ]
  $('#tools').innerHTML = tools
    .map(
      ([k, t]) =>
        '<button data-act="' +
        (k === 'gift' ? 'giftPick:support.0' : k) +
        '" aria-label="' +
        t +
        '" title="' +
        t +
        '">' +
        (k === 'login' ? '登录' : icon(k === 'sound' && !audio ? 'mute' : k)) +
        '</button>',
    )
    .join('')
  localize($('#tools'), local.lang)
  const actions = [
    ['greet', '合掌'],
    ['bow', '礼拜'],
    ['wood', '木鱼'],
    ['bead', '念珠'],
    ['meditate', '静坐'],
  ]
  const row = (items) =>
    items
      .map(([k, t]) =>
        button(
          k,
          icon(k === 'practice' ? 'greet' : k) +
            '<span>' +
            label(t, local.lang) +
            '</span>' +
            (actions.some(([id]) => id === k)
              ? '<sup data-total-action="' +
                (k === 'meditate' ? 'sit' : k) +
                '">' +
                (local.counts[k === 'meditate' ? 'sit' : k] || '') +
                '</sup>'
              : ''),
        ),
      )
      .join('')
  $('#dock').innerHTML = compact.matches
    ? row([
        ['map', '地图'],
        ['draw', '抽签'],
        ['practice', '修行'],
        ['wish', '祈愿'],
        ['self', '我的'],
      ])
    : row(actions)
  $('#dailyActions').innerHTML = compact.matches ? row(actions) : ''
  $('#dailyActions').hidden = !compact.matches || !practising
  $('#dock [data-act=practice]')?.setAttribute('aria-expanded', String(practising))
}
compact.addEventListener('change', () => {
  practising = false
  bar()
})
function toast(text) {
  const node = $('#toast')
  node.textContent = text
  node.classList.add('show')
  clearTimeout(toastTimer)
  toastTimer = setTimeout(() => node.classList.remove('show'), 2750)
}
function stop() {
  arrivalAngle = null
  if (viewEnd) {
    document.body.classList.remove('inspecting')
    $('#lightDetail').replaceChildren()
    avatar.root.visible = true
    angle = returnAngle
    viewEnd = 0
    target.set(me.x, 2.25, me.z)
  }
  if (focusLight) {
    focusLight = null
    world?.lightRecords(seenLights, null)
  }
  route = []
  dest = null
  pressed.clear()
  pad.x = pad.y = 0
  $('#pad i').style.transform = ''
  if (me.pose === 'walk' || me.pose === 'carry') me.pose = local.carry ? 'tile' : 'idle'
}
let oracle
const libraryBack = $('#libraryBack')
let libraryReturn = ''
function dismissOracle() {
  oracle?.dispose()
  oracle = undefined
}
panel.addEventListener('close', () => {
  if (!panel.open) {
    dismissOracle()
    libraryReturn = ''
  }
})
function panelView(title, html) {
  dismissOracle()
  stop()
  panel.querySelector('h1').textContent = title
  panel.classList.toggle('atlas', title === '选择殿堂')
  panel.classList.toggle('wardrobe', title === '我的形象')
  panel.classList.remove('printing')
  content.innerHTML = html
  const library = content.querySelector('[data-library]')
  libraryBack.hidden = !libraryReturn || !!library
  panel.classList.toggle(
    'devotion',
    !!content.querySelector(
      '.rite-menu,.rite-form,.rite-register,.gift-list,.gift-nav,.prayer-book,.map-route,.chapel-tabs,.daily-slip,.park-settings',
    ),
  )
  localize(panel, local.lang)
  if (!panel.open) panel.showModal()
  panel.scrollTop = 0
  if (library && libraryReturn) {
    const trigger = [...library.querySelectorAll('[data-act]')].find(el => el.dataset.act === libraryReturn)
    const section = trigger?.closest('details')
    if (section) section.open = true
    trigger?.focus()
    libraryReturn = ''
  }
}
function showAction(text, act) {
  const el = $('#focusAction')
  if (el.dataset.action !== act || el.textContent !== text) {
    el.dataset.action = act
    el.innerHTML = act ? button(act, text) : ''
  }
}
let forecast
function sceneConditions() {
  if ((local.weather ?? 3) === 3 && forecast) return forecast
  return { night: local.night, weather: local.weather === 1 || local.weather === 2 ? local.weather : 0 }
}
function clock() {
  const now = new Date()
  const schedule = chant.schedule()
  const festival = celebration(region.zone, now)
  const daily = $('#festival')
  if (schedule.active && !chant.isPlaying()) {
    daily.hidden = false
    daily.dataset.act = 'listen'
    daily.textContent = schedule.occasion + ' · 聆听'
  } else if (festival.counting || festival.newyear) {
    daily.hidden = false
    daily.dataset.act = 'go:6'
    daily.textContent = festival.newyear ? '新年 · 108 响' : '岁末合鸣 ' + (stats.rings || 0) + ' / 108'
  } else daily.hidden = true
  world?.festival(schedule.festival)
  const time = now.toLocaleTimeString('zh-CN', {
    timeZone: region.zone,
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  })
  const city = region.chapels?.[0].city ?? region.country
  const sky = (local.weather ?? 3) === 3 ? forecast : null
  const manual = local.weather === 1 ? '雨' : local.weather === 2 ? '雪' : local.night ? '夜' : '晴'
  const short = innerWidth < 380
  $('#here').textContent =
    city +
    ' · ' +
    time +
    (sky ? ' ' + sky.temperature + '°' + (short ? '' : sky.label) : short ? '' : ' ' + manual)
  $('#here').title = sky
    ? city + ' ' + sky.temperature + '°C ' + sky.label + ' · Open-Meteo'
    : city + ' · 模拟天气'
}
function count() {
  const presence = $('#presence')
  const text = offline ? '独自礼佛' : branch + '号房 · ' + (others.size + 1) + '人'
  if (presence.textContent !== text) {
    presence.classList.toggle('offline', offline)
    presence.textContent = text
  }
}
let audio = null,
  wind = null
function sound(k = 'bell') {
  if (!audio) return
  const now = audio.currentTime
  const instrument = k === 'bowl' ? (local.bowl ?? 75) : (local.instrument ?? 82)
  const [freq, len] = {
    bell: [294, 3.7],
    wood: earnedLook.wood ? [370, 0.34] : ownedLook.wood ? [673, 0.76] : [478, 0.19],
    bead: [960, 0.092],
    tea: [515, 0.6],
    bowl: [349, 2.8],
  }[k] || [660, 0.38]
  for (const [i, h] of [1, 1.507, 2.015, 2.96].entries()) {
    const osc = audio.createOscillator(),
      amp = audio.createGain()
    osc.frequency.value = freq * h
    const end = now + len / (1 + i * 0.34)
    amp.gain.setValueAtTime(0.0001, now)
    amp.gain.exponentialRampToValueAtTime(0.0001 + (local.volume * instrument * 0.0000155) / (i + 1), now + 0.008)
    amp.gain.exponentialRampToValueAtTime(0.0001, end)
    osc.connect(amp).connect(audio.destination)
    osc.start()
    osc.stop(end + 0.02)
  }
}
function toggleAudio() {
  if (audio) {
    chant.stop()
    audio.close()
    audio = null
    clearInterval(wind)
    bar()
    return
  }
  audio = new AudioContext()
  sound('bowl')
  let beat = 0
  const buffer = audio.createBuffer(1, 2 * audio.sampleRate, audio.sampleRate)
  const samples = buffer.getChannelData(0)
  for (let i = 0; i < samples.length; i++) samples[i] = Math.random() * 2 - 1
  const breeze = audio.createBufferSource(),
    wash = audio.createBiquadFilter(),
    level = audio.createGain()
  breeze.buffer = buffer
  breeze.loop = true
  wash.type = 'lowpass'
  wash.frequency.value = 470
  level.gain.value = 0
  breeze.connect(wash).connect(level).connect(audio.destination)
  breeze.start()
  wind = setInterval(() => {
    if (document.hidden) return
    level.gain.setTargetAtTime(
      (local.breeze ?? 32) * local.volume * 0.000016 * (1 + 0.2 * Math.sin(beat)),
      audio.currentTime,
      0.5,
    )
    if (beat % 5 === 0 && local.ambient) sound('bowl')
    if (local.music ?? 35) {
      const osc = audio.createOscillator(),
        amp = audio.createGain(),
        t = audio.currentTime
      osc.frequency.value = [220, 329.63, 440, 392, 293.66, 246.94, 220, 329.63][(beat + region.style) % 8]
      amp.gain.setValueAtTime(0, t)
      amp.gain.linearRampToValueAtTime((local.music ?? 35) * local.volume * 0.000011, t + 0.23)
      amp.gain.exponentialRampToValueAtTime(0.0001, t + 3.75)
      osc.connect(amp).connect(audio.destination)
      osc.start()
      osc.stop(t + 3.9)
    }
    beat++
  }, 2300)
  bar()
}
document.addEventListener('visibilitychange', () => {
  if (document.hidden) {
    journal.flush()?.catch(() => {})
    flush()
  }
  if (audio) {
    if (document.hidden) audio.suspend()
    else audio.resume()
  }
})
function animate(pose, ms = 1300) {
  stop()
  me.pose = pose
  poseUntil = performance.now() + ms
  local.counts[pose] = (local.counts[pose] || 0) + 1
  const counter = document.querySelector('[data-total-action="' + pose + '"]')
  if (counter) counter.textContent = local.counts[pose]
  saveSoon()
  sendMove()
}
let earnedLook = {},
  ownedLook = {},
  decorations = [],
  privateItems = [],
  sharedItems = [],
  listenForBells = bellListener(),
  reminders = []
let catalogMode = 'mock',
  galleryRevision = 0
function updateDisplays() {
  const next = [...privateItems, ...sharedItems].filter((item) => item.expires * 1000 > Date.now())
  if (
    next.length === decorations.length &&
    next.every((item, i) => item.orderNo === decorations[i].orderNo && item.expires === decorations[i].expires)
  )
    return
  decorations = next
  quickCount = -1
  updateLights()
  world?.offerings(decorations)
}
function setGardenBenefits(orders, products, mode = 'mock') {
  catalogMode = mode
  if (products) offeringProducts = products
  const active = liveOrders(orders, mode)
  const next = paidLook(active)
  privateItems = active.filter((o) => o.expires && o.site === site)
  reminders = active
    .filter((o) => o.reminders)
    .map((item) => ({ item, date: nextMemorial(item) }))
    .filter((x) => x.date && x.date.remaining <= 3)
  for (const { item, date } of reminders) {
    const stamp = date.date + '-' + date.remaining
    if ((local.reminded ??= {})[item.orderNo] !== stamp) {
      toast(date.remaining ? '三日内有纪念日 · 在我的祈愿簿查看' : '今日有一份追思 · 在我的祈愿簿查看')
      local.reminded[item.orderNo] = stamp
      save()
    }
  }
  if (JSON.stringify(ownedLook) !== JSON.stringify(next)) {
    ownedLook = next
    changeModel()
    sendMove()
  }
  updateDisplays()
}
async function refreshDisplays() {
  if (!host?.payments?.hall || office) return []
  const ticket = ++galleryRevision
  const data = await host.payments.hall(site)
  if (ticket !== galleryRevision) return data.displays
  sharedItems = data.displays.filter((item) => !item.mine && item.expires).map(presentation)
  updateDisplays()
  for (const bell of listenForBells(data)) {
    world?.ring(local.still)
    sound('bell')
    toast(
      '祈福钟 · ' + (bell.details.by || '一位善友') + (bell.details.caption ? ' · ' + bell.details.caption : ''),
    )
  }
  return data.displays
}
function syncDisplays() {
  if (!host?.payments?.hall || office || document.hidden) return
  const origin = site
  refreshDisplays().catch(() => {
    if (origin === site) {
      sharedItems = []
      updateDisplays()
    }
  })
}
function refreshOwn() {
  if (office || !host?.payments || document.hidden) return
  const origin = site
  host.payments.list().then(
    (result) => {
      if (origin === site && validCatalog(result)) setGardenBenefits(result.orders, result.products, result.mode)
    },
    () => {},
  )
}
let avatarLook
function changeModel() {
  if (!renderer) return
  const look = { ...local.look, ...ownedLook, ...earnedLook }
  const signature = JSON.stringify([site, look])
  if (avatarLook === signature) return
  avatarLook = signature
  avatar?.dispose()
  avatar = traveller(region, look)
  avatar.root.scale.setScalar(0.78)
  scene.add(avatar.root)
}
let seenLights = [],
  accountLights = [],
  focusLight = null,
  viewEnd = 0,
  returnAngle = 0
function updateLights() {
  const gold = decorations
    .filter((o) => o.category === 'lantern')
    .map((o) => ({
      id: o.orderNo,
      site: o.site,
      kind: '心愿',
      gold: true,
      body: o.details.caption || '金灯笼',
      created: o.paid * 1000,
      expires: o.expires * 1000,
      mine: !o.shared,
      signature: o.details.by || '善友',
      from: 'garden',
    }))
  seenLights = displayLights(site, local.history, accountLights.concat(gold))
  if (focusLight && !seenLights.some((item) => item.id === focusLight)) stop()
  world?.lightRecords(seenLights, focusLight)
}
let requestLights
function refreshLights() {
  if (!focusLight) {
    accountLights = []
    updateLights()
  }
  if (location.protocol === 'file:' || office || guest) return
  const request = api('lights', site)
  requestLights = request
  return request.then(
    (rows) => {
      if (requestLights !== request) return
      accountLights = rows
      updateLights()
      const list = content.querySelector('[data-tree-list]')
      if (panel.open && list) {
        list.innerHTML = wishList()
        localize(list, local.lang)
      }
    },
    () => {
      if (requestLights === request) {
        accountLights = []
        updateLights()
      }
    },
  )
}
async function locateLight(id, where = site) {
  panel.close()
  if (where !== site) enter(where)
  await refreshLights()
  const entry = seenLights.find((row) => row.id === id)
  if (!entry) return toast('这盏灯已经到期或撤回')
  if (!renderer) return lightList(entry.spot)
  walk(places[entry.spot])
  focusLight = id
  world.lightRecords(seenLights, focusLight)
}
function wishList() {
  const rows = seenLights.filter((e) => e.spot === 7)
  return (
    rows
      .map((item) => {
        const shade = item.gold ? '#ffd668' : item.finished ? '#fff6de' : colors[item.color ?? 0]?.[1] || '#ef8b63'
        const label = item.gold ? '金灯笼' : item.finished ? '还愿白莲' : colors[item.color ?? 0]?.[0] + '灯'
        let actions = renderer ? button('locate:' + item.id, '寻灯') : ''
        if (item.mine && !item.finished && !item.gold)
          actions += button(
            item.from === 'device'
              ? 'done:' + local.history.findIndex((x) => x.marker?.id === item.id)
              : 'resolve:' + item.id,
            '还愿',
          )
        if (!item.mine && !item.gold)
          actions +=
            (item.blessed ? '<small>已随喜</small>' : button('blessLight:' + item.id, '随喜')) +
            button('report:' + item.id, '举报')
        if (item.status === 'link' || item.status === 'public') actions += button('sharePost:' + item.id, '分享')
        if (item.status === 'room' && item.mine) actions += button('withdraw:' + item.id, '撤回')
        return (
          '<article class="wish-note"><div class="wish-caption"><i style="--shade:' +
          shade +
          '"></i>' +
          label +
          '<small>' +
          (item.mine ? '我的灯' : esc(item.signature || '善友')) +
          ' · 至 ' +
          new Date(item.expires).toLocaleDateString('zh-CN') +
          '</small></div>' +
          '<p>' +
          esc(item.body) +
          '</p>' +
          (item.gratitude ? '<p>还愿 · ' + esc(item.gratitude) + '</p>' : '') +
          '<div class="wish-buttons">' +
          (item.blessings ? '<small>' + item.blessings + ' 人随喜</small>' : '') +
          actions +
          '</div></article>'
        )
      })
      .join('') || '<p class="empty-tree">还没有愿灯。可以为自己或想念的人挂一盏。</p>'
  )
}
function lightList(spot) {
  if (spot === 7)
    return panelView(
      '许愿树',
      '<div class="rite-register wish-tree">' +
        primary('lightWish', '挂一盏许愿灯') +
        '<div data-tree-list>' +
        wishList() +
        '</div></div>',
    )

  const rows = seenLights.filter((e) => e.spot === spot)
  panelView(
    '灯台 · 寄语',
    primary('compose:lamp', '写明灯寄语') +
      (rows.length
        ? rows
            .map(
              (item) =>
                '<div class="note"><small>' +
                esc(item.mine ? '我的灯' : item.signature) +
                ' · ' +
                (item.finished ? '已还愿 · ' : '') +
                '至 ' +
                new Date(item.expires).toLocaleDateString('zh-CN') +
                '</small><p>' +
                esc(item.body) +
                '</p>' +
                (renderer ? button('locate:' + item.id, '看这盏灯') : '') +
                '</div>',
            )
            .join('')
        : '<small>在这里留下一盏灯，日后可以从祈愿簿找回。</small>') +
      button('wall', '查看心愿墙'),
  )
}
function refreshWorld() {
  if (!renderer) return
  world?.dispose()
  const sky = sceneConditions()
  world = courtyard(scene, region, sky.night, local.low, sky.weather)
  renderer.shadowMap.needsUpdate = true
  world.incense(incenseCount, false)
  world.offerings(decorations)
  updateLights()
  refreshRites()
}
function refreshRites() {
  lampCounts.length = 0
  for (const lamp of stats.hallLamps ?? []) lampCounts[lamp.hall] = (lampCounts[lamp.hall] || 0) + 1
  world?.items(stats.lights, stats.tiles, stats.wishes?.length || 0, stats.hallLamps)
}
function net(kind, hall) {
  if (guest) return
  journal.record(kind)
  if (ws?.readyState === 1) ws.send(JSON.stringify({ kind, hall }))
  else {
    if (kind === 'tea') stats.tea++
    if (kind === 'drink' && stats.tea) stats.tea--
    if (kind === 'tile') stats.tiles++
    if (kind === 'lamp') {
      stats.lights++
      if (hall != null) (stats.hallLamps ??= []).push({ hall, expires: Date.now() + 86400000 })
    }
    if (kind === 'incense') incenseCount++
    if (kind === 'wish') (stats.wishes ??= []).push(Date.now() + 14 * 86400000)
    if (location.protocol === 'file:') {
      ;(local.offlineWorlds ??= {})[site] = stats
      save()
    }
    refreshRites()
  }
}
function sendMove() {
  if (ws?.readyState === 1)
    ws.send(JSON.stringify({ kind: 'move', ...me, look: { ...local.look, ...ownedLook }, alias: local.alias }))
}
let connection = 0
// A page retained for Back/Forward navigation must not keep a duplicate visitor in the room.
window.addEventListener('pagehide', () => {
  connection++
  journal.flush()?.catch(() => {})
  flush()
  const previous = ws
  enterSeat()
  ws = undefined
  previous?.close()
})
window.addEventListener('pageshow', (event) => {
  if (event.persisted && renderer && !office) connect()
})
async function connect() {
  if (!/^https?:$/.test(location.protocol)) return
  const current = ++connection
  let roomReady = false
  const url = new URL('garden?site=' + site, base).href.replace(/^http/, 'ws')
  let socket
  if (host) {
    const result = await api(guest ? 'tour' : 'room', site, { dressed: !!host.payments }).catch(() => null)
    if (connection !== current) return
    if (!result) {
      toast('暂时无法加入同游，正在重连')
      setTimeout(() => {
        if (connection === current) connect()
      }, 5000)
      return
    }
    socket = new WebSocket(url, ['yunxiu', result.pass])
  } else socket = new WebSocket(url)
  ws = socket
  socket.onmessage = (e) => {
    if (socket !== ws) return
    const packet = JSON.parse(e.data)
    if(packet.kind==='catalog'){remoteRevision=packet.version;if(remoteRevision!==display.version)toast('殿堂信息已更新，请刷新后查看')}
    if (packet.kind === 'refreshLights') refreshLights()
    if (packet.kind === 'refreshOffering') {
      syncDisplays()
      if (privateItems.length) refreshOwn()
    }
    if (packet.kind === 'weather') {
      const old = sceneConditions()
      forecast = packet.info
      const sky = sceneConditions()
      if (old.weather !== sky.weather || old.night !== sky.night) refreshWorld()
      clock()
    }
    if (packet.kind === 'midnight') {
      sound('bell')
      toast('新年好 · 第 108 声钟响')
    }
    if (packet.incense != null) {
      incenseCount = packet.incense
      world?.incense(incenseCount, packet.kind === 'incense')
    }
    if (packet.kind === 'welcome') {
      if (myId === undefined && me.x === 0 && me.z === -2) Object.assign(me, packet.spawn)
      myId = packet.id
      branch = packet.branch
      chant.synchronize(packet.now)
      enterSeat(packet.seatKey)
      if (packet.seatKey) {
        refreshLights()
        const select = content.querySelector('.lamp-shades')?.form?.elements.visibility
        if (select && !select.querySelector('[value="room"]'))
          select.add(new Option('本分房可见 · 仅登录访客', 'room'), 1)
      }
      offline = false
      sendMove()
      count()
    }
    if (packet.world) {
      stats = packet.world
      clock()
      refreshRites()
    }
    if (packet.kind === 'empty') toast('这杯茶刚好被领走了')
    if (packet.kind === 'inviteTea') {
      $('#teaNotice').hidden = false
      $('#teaNotice').textContent = packet.alias + ' 请你喝茶'
    }
    if (packet.kind === 'teaSent') {
      animate('tea', 1850)
      sound('tea')
      toast('给' + packet.alias + '送了一杯茶')
    }
    if (packet.kind === 'teaThanks') toast(packet.alias + ' 收下了茶')
    if (packet.kind === 'teaUnavailable') toast('同伴已离开、手中有茶，或你离茶亭太远了')
    if (packet.kind === 'teaReturned' || packet.kind === 'acceptedTea') {
      $('#teaNotice').hidden = true
      if (packet.kind === 'acceptedTea') {
        animate('tea', 1850)
        sound('tea')
        toast('收到了' + packet.alias + '的茶')
        remember('收下同伴的一杯茶')
      } else toast('这杯茶已留在茶亭')
    }
    if (packet.kind === 'received') {
      animate('tea', 1500)
      remember('喝了一杯同伴留下的茶')
      toast('茶是暖的')
      sound('tea')
    }
    if (packet.kind === 'occupied' && calmSince) {
      act('stop')
      toast('这个坐垫已有同伴，请换一个位置')
    }
    if (packet.kind === 'room') {
      const ids = new Set(packet.people.map((p) => p.id))
      for (const [id, item] of others)
        if (!ids.has(id)) {
          item.tag.remove()
          item.figure?.dispose()
          others.delete(id)
        }
      if (!local.hideMarkers && others.size < packet.people.length - 1 && roomReady && !panel.open) {
        const joined = packet.people.filter((p) => p.id !== myId && !others.has(p.id)).length
        if (joined > 0) toast(joined === 1 ? '一位香客走进了殿前' : joined + ' 位香客来到这里')
      }
      roomReady = true
      for (const p of packet.people) {
        if (p.id === myId) continue
        const outfit = JSON.stringify(p.look)
        let other = others.get(p.id)
        if (!other) {
          const tag = document.createElement('button')
          tag.hidden = true
          tag.className = 'visitorName'
          tag.dataset.act = 'salute:' + p.id
          tag.type = 'button'
          $('#others').append(tag)
          other = { tag }
          others.set(p.id, other)
        }
        other.outfit = outfit
        const incoming =
          (p.pose === 'greet' || p.pose === 'wave') &&
          other.p?.pose !== p.pose &&
          Math.hypot(p.x - me.x, p.z - me.z) < 5
        if (incoming) other.replyUntil = performance.now() + 5200
        if (!other.p || other.p.x !== p.x || other.p.z !== p.z || other.p.pose !== p.pose || other.p.yaw !== p.yaw)
          activeUntil = performance.now() + 700
        if (other.p?.alias !== p.alias) other.tag.title = '向' + (p.alias || '善友') + '合掌'
        other.p = p
      }
      count()
    }
    if (packet.id !== myId && ['bell', 'incense', 'wish'].includes(packet.kind)) {
      if (packet.kind === 'bell') {
        sound()
        world?.ring(local.still)
      }
      toast({ bell: '远处传来一声钟鸣', wish: '树上多了一份心愿', incense: '院中升起一缕香烟' }[packet.kind])
    }
  }
  socket.onclose = (event) => {
    if (ws !== socket) return
    $('#teaNotice').hidden = true
    offline = true
    enterSeat()
    if (host && !guest) refreshLights()
    for (const other of others.values()) {
      other.tag.remove()
      other.figure?.dispose()
    }
    others.clear()
    count()
    if(event.code===4003){toast('本次同游已由管理员结束');return}
    if (event.code === 4004) {
      if (display.version !== remoteRevision) {location.reload();return}
      toast('寺院暂时休整，请切换院落')
      siteList()
      return
    }
    setTimeout(() => {
      if (ws === socket) connect()
    }, 3200)
  }
}
function enter(id) {
  chant.stop()
  const n = office && gardens[id] ? id : visitorSite(id)
  stop()
  $('#teaNotice').hidden = true
  $('#hallActions').hidden = true
  ws?.close()
  enterSeat()
  ws = null
  for (const o of others.values()) {
    o.tag.remove()
    o.figure?.dispose()
  }
  others.clear()
  offline = true
  stats = structuredClone(local.offlineWorlds?.[n] || { tiles: 0, tea: 0, lights: 0 })
  myId = undefined
  site = n
  focusLight = null
  accountLights = []
  viewEnd = 0
  selectLayout(site)
  hallBounds = halls.map(
    (h) => new T.Box3(new T.Vector3(h.x - 3.4, 0, h.z - 3.4), new T.Vector3(h.x + 3.4, 5.5, h.z + 3.4)),
  )
  region = gardens[n]
  forecast = undefined
  if (local.site !== n || local.carry || !local.visits.includes(site)) {
    local.site = n
    local.carry = false
    if (!local.visits.includes(site)) local.visits.push(site)
    saveSoon()
  }
  if (location.protocol !== 'file:' && !office)
    history.replaceState({}, '', base.pathname + '?site=' + n + (renderer ? '' : '&light=1'))
  host?.changeSite?.(location.search)
  Object.assign(me, { x: 0, z: -2, yaw: 0, pose: 'idle' })
  angle = 0
  arrivalAngle = null
  pitch = 0.262
  dist = desiredDistance = cameraRadius = distanceFor(innerWidth, innerHeight)
  activeHall = null
  quickPlace = null
  quickCount = -1
  galleryRevision++
  listenForBells = bellListener()
  privateItems = []
  sharedItems = []
  decorations = []
  incenseCount = 0
  turns = 0
  lastRing = null
  $('#name').textContent = region.title
  $('#objectCredit').hidden = !renderer
  $('#objectCredit').dataset.act = 'sanctuary'
  $('#objectCredit').textContent = label('观像', local.lang)
  $('#objectCredit').title = '观像 · ' + halls.length + ' 殿'
  $('#seal').textContent = region.title
  document.documentElement.style.setProperty('--accent', region.gold)
  document.title = region.title + ' · 问玄·十方'
  $('#cues').innerHTML = places
    .map((p) => (p.hidden ? '<span hidden></span>' : button('go:' + p.id, label(p.title, local.lang))))
    .join('')
  refreshWorld()
  clock()
  changeModel()
  count()
  refreshLights()
  if (host?.payments && !office) {
    const current = site
    decorations = []
    offeringProducts = []
    syncDisplays()
    host.payments.list().then(
      (result) => {
        if (site !== current || !validCatalog(result)) return
        setGardenBenefits(result.orders, result.products, result.mode)
        const menu = content.querySelector('.rite-menu')
        if (panel.open && menu?.querySelector('[data-act=unavailable]')) {
          const fresh = document.createElement('template')
          fresh.innerHTML = wishMenu(halls, offeringProducts, activeHall?.id ?? 0, catalogMode)
          menu.lastElementChild.replaceWith(fresh.content.firstChild.lastElementChild)
          localize(menu.lastElementChild, local.lang)
        }
      },
      () => {},
    )
  }
  if (renderer) connect()
  else {
    $('#reading').innerHTML =
      landscape(n) +
      '<h1>' +
      region.title +
      '</h1><p>' +
      region.country +
      ' · ' +
      region.theme +
      '</p><div class="grid two">' +
      button('wish', '祈愿') +
      button('voices', '有求必应') +
      button('listen', '聆听诵经') +
      (guest ? button('login', '登录问玄') : button('self', '我的')) +
      button('gardens', '选择殿堂') +
      button('three', '进入 3D') +
      (office ? button('studio', '打开工作台') : '') +
      '</div>'
  }
  target.set(me.x, 1.45, me.z)
}
const pad = new T.Vector2(),
  drag = new Map()
let padFinger,
  padBounds,
  span = 0,
  padStart = 0,
  activeUntil = 0,
  lastTouch = Date.now()
for (const event of ['pointerdown', 'keydown', 'wheel'])
  window.addEventListener(
    event,
    () => {
      lastTouch = Date.now()
      activeUntil = performance.now() + 700
    },
    { capture: true },
  )
const disc = $('#pad')
function steer(e) {
  const b = (padBounds ??= disc.getBoundingClientRect())
  pad
    .set(
      (e.clientX - b.left - b.width / 2) / (b.width * 0.31),
      (e.clientY - b.top - b.height / 2) / (b.height * 0.31),
    )
    .clampLength(0, 1)
  if (pad.length() < 0.16) pad.set(0, 0)
  disc.querySelector('i').style.transform = 'translate(' + pad.x * 24 + 'px,' + pad.y * 24 + 'px)'
}
disc.onpointerdown = (e) => {
  stop()
  padBounds = undefined
  padFinger = e.pointerId
  padStart = performance.now()
  disc.setPointerCapture(e.pointerId)
  steer(e)
}
disc.onpointermove = (e) => {
  if (e.pointerId === padFinger) steer(e)
}
disc.onpointerup = () => {
  if (performance.now() - padStart < 125 && pad.length() > 0.45) {
    const x = me.x + (pad.x * Math.cos(angle) + pad.y * Math.sin(angle)) * 0.48
    const z = me.z + (pad.y * Math.cos(angle) - pad.x * Math.sin(angle)) * 0.48
    if (walkable(x, z)) route = [{ x, z }]
  }
}
disc.onlostpointercapture = () => {
  padFinger = null
  pad.set(0, 0)
  disc.querySelector('i').style.transform = ''
}
function walk(p) {
  if (p?.hidden) return walk(places[0])
  if (!renderer) return act('place:' + p.id)
  stop()
  me.pose = local.carry ? 'tile' : 'idle'
  route = pathTo(me, nearPoint(p))
  dest = p
  if (p.id < 6) {
    if (desiredDistance > 18) desiredDistance = distanceFor(innerWidth, innerHeight)
    const k = 1 - 1.63 / Math.hypot(p.x, p.z)
    route.push({ x: p.x * k, z: p.z * k })
  }
  if (route.length === 0 && Math.hypot(p.x - me.x, p.z - me.z) > 5) {
    dest = null
    toast('换一条路试试')
  }
}
function zoom(d) {
  desiredDistance = T.MathUtils.clamp(d, nearLimit, farLimit)
}
function pinch() {
  const [a, b] = drag.values()
  return Math.hypot(a.x - b.x, a.y - b.y)
}
canvas.onpointerdown = (e) => {
  if (viewEnd) {
    stop()
    return
  }
  canvas.setPointerCapture(e.pointerId)
  drag.set(e.pointerId, { x: e.clientX, y: e.clientY, d: 0 })
  if (drag.size === 2) {
    span = pinch()
    for (const i of drag.values()) i.d = 99
  }
}
canvas.onpointermove = (e) => {
  const a = drag.get(e.pointerId)
  if (!a) return
  const x = e.clientX - a.x,
    y = e.clientY - a.y
  a.x += x
  a.y += y
  a.d += Math.abs(x) + Math.abs(y)
  if (drag.size === 2) {
    const s = pinch()
    if (s > 0 && span > 0) zoom((desiredDistance * span) / s)
    span = s
    return
  }
  if (a.d > 5) {
    arrivalAngle = null
    angle -= x * 0.006
    pitch = T.MathUtils.clamp(pitch + y * 0.004, 0.08, 1.12)
  }
}
canvas.onpointerup = (e) => {
  const a = drag.get(e.pointerId)
  drag.delete(e.pointerId)
  if (!a || a.d > 6) return
  const ray = new T.Raycaster()
  ray.setFromCamera(new T.Vector2((e.clientX / innerWidth) * 2 - 1, 1 - (e.clientY / innerHeight) * 2), camera)
  if (decorations.length) {
    const target = world.pickOffering(ray)
    const gift = target && decorations.find((o) => o.orderNo === target)
    if (gift) {
      const place = places[gift.category === 'incense' ? 15 : gift.hall]
      if (Math.hypot(me.x - place.x, me.z - place.z) > 5) return walk(place)
      const caption = gift.details.caption
      const person = gift.details.name || gift.details.by
      return panelView(
        gift.title,
        '<div class="rite-register"><small>' +
          esc(place.title) +
          '</small>' +
          (person ? '<h2>' + esc(person) + '</h2>' : '') +
          (caption ? '<p>' + esc(caption) + '</p>' : '') +
          '<small>至 ' +
          new Date(gift.expires * 1000).toLocaleDateString('zh-CN') +
          '</small>' +
          (gift.shared && gift.category === 'memory' ? primary('giftVisit:' + gift.id, '瞻念与上香') : '') +
          (gift.shared ? '' : button('giftHistory:' + gift.orderNo, '我的记录')) +
          button('close', '回到殿前') +
          '</div>',
      )
    }
  }
  for (const hall of halls) {
    const pivot = new T.Vector3(hall.x * 0.965, 2.63, hall.z * 0.965)
    if (
      ray.ray.intersectsSphere(new T.Sphere(pivot, 1.03)) &&
      camera.position.distanceTo(pivot) < 30 &&
      dist < 21
    ) {
      if (Math.hypot(me.x - hall.x, me.z - hall.z) < 4.8) act('prayer:' + hall.id)
      else walk(hall)
      return
    }
  }
  // Physical targets are taller than their ground footprints.
  for (const [id, y, radius] of [
    [15, 1, 0.98],
    [14, 0.82, 0.65],
    [6, 1.74, 1.21],
    [7, 2.5, 1.34],
  ]) {
    const place = places[id]
    if (ray.ray.intersectsSphere(new T.Sphere(new T.Vector3(place.x, y, place.z), radius))) return walk(place)
  }
  // A tap on the doorway or plaque should lead to the mat, not to the ground behind the building.
  for (const hall of halls) {
    if (Math.hypot(me.x - hall.x, me.z - hall.z) < 4.8) continue
    const normal = new T.Vector3(-hall.x, 0, -hall.z).normalize()
    if (ray.ray.direction.dot(normal) > -0.18) continue
    const size = hall.id === 0 ? 1.14 : 0.87
    const face = new T.Vector3(hall.x, 0, hall.z).addScaledVector(normal, 2.22 * size)
    const point = ray.ray.intersectPlane(
      new T.Plane().setFromNormalAndCoplanarPoint(normal, face),
      new T.Vector3(),
    )
    if (
      point &&
      point.y > 0.12 &&
      point.y < (hall.id === 0 ? 4.8 : 4.65) * size &&
      Math.hypot(point.x - face.x, point.z - face.z) < 3.37 * size
    )
      return walk(hall)
  }
  const goal = ray.ray.intersectPlane(new T.Plane(new T.Vector3(0, 1, 0)), new T.Vector3())
  if (!goal) return
  const place = places.find((p) => !p.hidden && Math.hypot(goal.x - p.x, goal.z - p.z) < (p.id < 6 ? 3.8 : 1.25))
  if (place) return walk(place)
  stop()
  if (!walkable(goal.x, goal.z)) {
    toast('请点院内的路面')
    return
  }
  me.pose = 'idle'
  route = pathTo(me, goal)
}
canvas.onpointercancel = (e) => drag.delete(e.pointerId)
canvas.onwheel = (e) => {
  e.preventDefault()
  zoom(desiredDistance * Math.exp(e.deltaY * (e.deltaMode === 1 ? 0.029 : 0.0014)))
}
const dirs = { arrowup: 'w', arrowleft: 'a', arrowdown: 's', arrowright: 'd', a: 'a', d: 'd', s: 's', w: 'w' }
window.addEventListener('keydown', (e) => {
  if (panel.open && $('#beats') && [' ', 'Enter'].includes(e.key) && !e.repeat) {
    e.preventDefault()
    act('beat')
    return
  }
  if (panel.open || document.getElementById('bronzeView') || calmSince) return
  const k = dirs[e.key.toLowerCase()]
  if (k) {
    e.preventDefault()
    pressed.add(k)
    dest = null
    route = []
  }
  if (e.key === 'Escape') stop()
})
window.addEventListener('keyup', (e) => pressed.delete(dirs[e.key.toLowerCase()]))
window.addEventListener('blur', () => {
  stop()
  drag.clear()
})
const budget = frameBudget()
function resize() {
  if (!renderer) return
  padBounds = undefined
  camera.aspect = innerWidth / innerHeight
  camera.fov = courtyardLens(camera.aspect, dist, 0)
  camera.updateProjectionMatrix()
  renderer.setDrawingBufferSize(innerWidth, innerHeight, budget.ratio(compact.matches, local.low, devicePixelRatio))
  last = 0
}
window.addEventListener('resize', resize)
const labels = $('#cues').children
const screenPos = new T.Vector3()
const myMarker = $('#myMarker')
myMarker.textContent = local.alias + ' · 我'
const camRay = new T.Ray()
let walkSpeed = 0
let last = 0,
  lastStudio = 0,
  lastShadow = 0,
  lastSecond = -1
function updateTimer() {
  if (calmSince) {
    const elapsed = Math.floor((Date.now() - calmSince) / 1000)
    if (lastSecond === elapsed) return
    lastSecond = elapsed
    const time = calmLength ? Math.max(0, calmLength - elapsed) : elapsed
    $('#calm span').textContent = elapsed % 10 < 4 ? '吸气' : '呼气'
    $('#calm strong').textContent =
      String(Math.floor(time / 60)).padStart(2, '0') + ':' + String(time % 60).padStart(2, '0')
    if (calmLength && time === 0) act('stop')
  }
}
function frame(now) {
  requestAnimationFrame(frame)
  if (document.hidden || document.getElementById('bronzeView')) {
    last = lastStudio = now
    return
  }
  if (
    !panel.open &&
    !calmSince &&
    !pressed.size &&
    !pad.length() &&
    !route.length &&
    Date.now() - lastTouch > 180000
  ) {
    lastTouch = Date.now()
    panelView(
      '静坐片刻',
      '<p>歇一会儿，或继续在院中走走。</p>' + primary('close', '回到寺院') + button('meditate', '安静坐一会儿'),
    )
  }
  if (
    studio &&
    panel.open &&
    studio.shot.domElement.isConnected &&
    !local.still &&
    !panel.classList.contains('printing') &&
    now - lastStudio >= (compact.matches ? 32 : 15)
  ) {
    studio.model.update(studio.pose, now / 1000, Math.min((now - lastStudio) / 1000, 0.05))
    lastStudio = now
    studio.shot.render(studio.backdrop, studio.eye)
  }
  const moving = pressed.size || pad.lengthSq() || route.length || drag.size
  if (moving) activeUntil = now + 500
  const active = !!(moving || dest || arrivalAngle !== null || now < activeUntil || (!calmSince && now < poseUntil))
  const mobile = compact.matches
  budget.sample(now, mobile && active && !panel.open)
  const interval = renderer ? budget.interval(active, panel.open, local.still, mobile, local.low) : 200
  if (last && now - last < interval - 1) return
  const dt = Math.min((now - last) / 1000, panel.open ? 0.125 : 0.05)
  last = now
  if (!renderer) {
    updateTimer()
    return
  }
  const t = now / 1000,
    dx = pad.x + Number(pressed.has('d')) - Number(pressed.has('a')),
    dz = pad.y + Number(pressed.has('s')) - Number(pressed.has('w'))
  let vx = 0,
    vz = 0
  if (dx || dz) {
    arrivalAngle = null
    route = []
    dest = null
    vx = dx * Math.cos(angle) + dz * Math.sin(angle)
    vz = dz * Math.cos(angle) - dx * Math.sin(angle)
  } else if (route.length) {
    vx = route[0].x - me.x
    vz = route[0].z - me.z
  }
  const lastX = me.x,
    lastZ = me.z
  if ((dx || dz) && viewEnd) stop()
  const len = Math.hypot(vx, vz)
  const remaining = route.length === 1 ? Math.min(1, 0.27 + len * 1.4) : 1
  walkSpeed = len ? Math.min(remaining * 3.15, walkSpeed + dt * 15) : 0
  const step = walkSpeed * dt
  if (route.length && len === 0) route.shift()
  if (len > 0) {
    const d = route.length ? Math.min(1, step / len) : step / Math.max(1, len)
    const x = me.x + vx * d,
      z = me.z + vz * d
    if (walkable(x, z)) {
      me.x = x
      me.z = z
    } else if (walkable(x, me.z)) me.x = x
    else if (walkable(me.x, z)) me.z = z
    else if (route.length) {
      route = []
      dest = null
    }
    me.yaw = Math.atan2(vx, vz)
    me.pose = local.carry ? 'carry' : 'walk'
    if (route.length && len <= step + 0.015) route.shift()
  } else if (me.pose === 'walk' || me.pose === 'carry' || now > poseUntil) {
    me.pose = local.carry ? 'tile' : 'idle'
  }
  if (!route.length && dest && focusLight && seenLights.find((l) => l.id === focusLight)?.spot === dest.id) {
    const sel = seenLights.find((l) => l.id === focusLight)
    stamp(dest)
    const p = places[sel.spot]
    me.yaw = Math.atan2(p.x + sel.dx - me.x, p.z + sel.dz - me.z)
    returnAngle = me.yaw + Math.PI
    angle = Math.atan2(sel.dx, sel.dz)
    viewEnd = Infinity
    document.body.classList.add('inspecting')
    avatar.root.visible = false
    dest = null
    const title = sel.finished ? '还愿花开' : sel.spot === 7 ? '心愿灯' : '明灯寄语'
    const remaining = Math.max(1, Math.ceil((sel.expires - Date.now()) / 86400000))
    $('#lightDetail').innerHTML =
      '<small>' +
      region.title +
      '　/　' +
      p.title +
      '</small><h2>' +
      title +
      '</h2><p>' +
      esc(sel.body) +
      (sel.gratitude ? '<br>还愿 · ' + esc(sel.gratitude) : '') +
      '</p><small>还会亮 ' +
      remaining +
      ' 天</small><div>' +
      button('halt', '回到寺院', 'primary') +
      '</div>'
    sound('bowl')
  }
  if (!route.length && dest) {
    const p = dest
    dest = null
    me.yaw = Math.atan2(p.x - me.x, p.z - me.z)
    if (p.kind !== 'tower') {
      arrivalAngle = me.yaw + Math.PI
      if (p.id < 6) {
        stamp(p)
        pitch = 0.262
        desiredDistance = distanceFor(innerWidth, innerHeight)
        me.yaw = Math.atan2(p.x, p.z)
      } else if (p.kind === 'censer') {
        arrivalAngle = Math.atan2(-p.x, -p.z) - 0.28
        desiredDistance = compact.matches ? 8.6 : 9.5
        pitch = 0.236
      } else if (p.kind !== 'bell') act('place:' + p.id)
      if (p.offeringKey) {
        const facing = arrivalAngle
        animate(p.kind === 'censer' ? 'incense' : 'greet', 1670)
        arrivalAngle = facing
        if (p.kind === 'bell') world.ring(local.still)
        world.focusOffering(p.offeringKey)
        toast(p.title + ' · ' + p.offeringTitle)
      }
    } else toast('沿塔外侧绕行，顺时针走三圈')
  }
  const tower = places[10],
    x = me.x - tower.x,
    z = me.z - tower.z
  const r = Math.hypot(x, z)
  if (r < 3.35 && r > 1) {
    const a = Math.atan2(z, x)
    if (lastRing !== null) {
      const prev = Math.floor(turns / (Math.PI * 2))
      turns = Math.max(0, turns + Math.atan2(Math.sin(a - lastRing), Math.cos(a - lastRing)))
      if (Math.floor(turns / (Math.PI * 2)) > prev) {
        toast('绕塔 ' + (prev + 1) + ' / 3')
        if (prev >= 2) {
          remember('绕塔三圈')
          turns = 0
          sound('bowl')
        }
      }
    }
    lastRing = a
  } else {
    lastRing = null
  }
  if (t > nextSend) {
    const signature = [me.x, me.z, me.yaw, me.pose].join('/')
    if (signature !== tick) {
      sendMove()
      tick = signature
    }
    nextSend = t + 0.1
  }
  const elevation = hallFloor(me.x, me.z) + (me.seat != null ? 0.112 : 0)
  avatar.root.position.set(me.x, elevation, me.z)
  const bodyScale = 0.78 - 0.09 * T.MathUtils.smoothstep(elevation, 0.01, 0.5)
  avatar.root.scale.setScalar(bodyScale)
  avatar.root.rotation.y +=
    Math.atan2(Math.sin(me.yaw - avatar.root.rotation.y), Math.cos(me.yaw - avatar.root.rotation.y)) *
    Math.min(1, dt * 14)
  avatar.update(me.pose, local.still ? 0.5 : t, dt, local.still ? 0 : Math.hypot(me.x - lastX, me.z - lastZ))
  // Room packets update names, seats and gestures immediately. A full room can contain
  // 19 other visitors, so create at most one new outfit on each rendered frame.
  let dressed = false
  for (const other of others.values()) {
    const { p } = other
    if (!dressed && other.renderedOutfit !== other.outfit) {
      other.figure?.dispose()
      other.figure = traveller(region, p.look)
      other.figure.ring.visible = false
      other.figure.root.position.set(p.x, 0, p.z)
      scene.add(other.figure.root)
      other.renderedOutfit = other.outfit
      dressed = true
    }
    const { figure } = other
    if (!figure) continue
    const beforeX = figure.root.position.x,
      beforeZ = figure.root.position.z
    const delta = p.yaw - figure.root.rotation.y
    figure.root.position.lerp(
      view.set(p.x, hallFloor(p.x, p.z) + (p.seat != null ? 0.112 : 0), p.z),
      Math.min(1, dt * 11),
    )
    figure.root.scale.setScalar(0.78 - 0.09 * T.MathUtils.smoothstep(figure.root.position.y, 0.01, 0.5))
    figure.root.visible = !viewEnd
    figure.root.rotation.y += Math.atan2(Math.sin(delta), Math.cos(delta)) * Math.min(1, dt * 14)
    figure.update(
      p.pose,
      local.still ? 0.5 : t,
      dt,
      local.still ? 0 : Math.hypot(figure.root.position.x - beforeX, figure.root.position.z - beforeZ),
    )
  }
  dist = local.still ? desiredDistance : T.MathUtils.damp(dist, desiredDistance, 19, dt)
  if (arrivalAngle !== null) {
    const turn = arrivalAngle - angle
    const delta = Math.atan2(Math.sin(turn), Math.cos(turn))
    angle += local.still ? delta : delta * (1 - Math.exp(-8 * dt))
    if (Math.abs(delta) < 0.001 || local.still) arrivalAngle = null
  }
  const hallScale = elevation > 0 && Math.hypot(me.x - halls[0].x, me.z - halls[0].z) < 4.8 ? 1.14 : 0.89
  const orbit = cameraOrbit(dist, pitch, elevation, hallScale)
  const offCenter =
    compact.matches && innerWidth / innerHeight < 0.85
      ? 0.36 * T.MathUtils.smoothstep(elevation, 0.05, 0.42) * (1 - T.MathUtils.smoothstep(dist, 18, 30))
      : 0
  target.lerp(
    view.set(me.x + Math.cos(angle) * offCenter, orbit.targetHeight, me.z - Math.sin(angle) * offCenter),
    local.still ? 1 : Math.min(1, dt * 15),
  )
  const slope = orbit.incline
  view.set(Math.sin(angle) * Math.cos(slope), Math.sin(slope), Math.cos(angle) * Math.cos(slope))
  let radius = orbit.radius
  camRay.set(target, view)
  for (const box of hallBounds) {
    if (!box.containsPoint(target) && camRay.intersectBox(box, screenPos))
      radius = Math.min(radius, Math.max(2.45, target.distanceTo(screenPos) - 0.48))
  }
  cameraRadius = local.still ? radius : T.MathUtils.damp(cameraRadius, radius, 15, dt)
  radius = Math.min(cameraRadius, radius + (radius === orbit.radius ? 0.85 : 0))
  if (viewEnd > now && focusLight) {
    const selected = seenLights.find((l) => l.id === focusLight)
    const p = places[selected.spot]
    const distance = selected.spot === 7 ? 2.68 : 2.48
    view.set(Math.sin(angle) * distance, selected.spot === 7 ? 0.61 : 1.5, Math.cos(angle) * distance)
    camera.position.set(p.x + selected.dx, selected.y + 0.12, p.z + selected.dz)
    target.copy(camera.position)
    target.y -= selected.spot === 7 ? 0.424 : 0.29
    camera.position.add(view)
  } else camera.position.copy(target).addScaledVector(view, radius)
  const prayerOpen = voiceHall && panel.open && $('#prayer')
  if (prayerOpen) {
    const p = voiceHall,
      size = p.id === 0 ? 1.14 : 0.87
    const r = Math.hypot(p.x, p.z),
      nx = -p.x / r,
      nz = -p.z / r
    const narrow = innerWidth < 740 || innerWidth / innerHeight < 0.96
    const offset = narrow ? 0 : Math.min(1.14, ((innerWidth * 0.04 + 177) * 3.136) / innerHeight)
    const altarDistance = narrow ? 4.46 : 4.12
    target.set(
      p.x + size * (nx * -0.57 + nz * offset),
      size * (narrow ? 1.344 : 2.351),
      p.z + size * (nz * -0.57 - nx * offset),
    )
    camera.position.set(
      p.x + size * (nx * altarDistance + nz * offset),
      size * (narrow ? 2.33 : 2.745),
      p.z + size * (nz * altarDistance - nx * offset),
    )
    avatar.root.visible = false
    for (const { figure } of others.values()) if (figure) figure.root.visible = false
  } else if (voiceHall) {
    voiceHall = null
    avatar.root.visible = !viewEnd
  }
  camera.lookAt(target)
  const overview = T.MathUtils.smoothstep(dist, 18, 36)
  const lens = prayerOpen
    ? innerWidth < 740 || innerWidth / innerHeight < 0.96
      ? 55
      : 37
    : courtyardLens(camera.aspect, dist, elevation)
  // A bell pavilion or a tree can sit between a side hall's doorway and the
  // third-person camera. Once on the raised floor, keep the near plane just outside the doorway.
  const clip = prayerOpen
    ? 1.1
    : viewEnd
      ? 0.12
      : 0.12 + Math.max(0, radius - 2.58) * T.MathUtils.smoothstep(elevation, 0.05, 0.42) * (1 - overview)
  if (Math.abs(camera.fov - lens) > 0.02 || Math.abs(camera.near - clip) > 0.001) {
    camera.near = clip
    camera.fov = lens
    camera.updateProjectionMatrix()
  }
  camera.updateMatrixWorld()
  const hideSelf =
    local.hideMarkers ||
    panel.open ||
    !avatar.root.visible ||
    elevation > 0.02 ||
    !!calmSince ||
    dist < 9 ||
    dist > 25 ||
    !!dest ||
    !!route.length
  if (myMarker.hidden !== hideSelf) myMarker.hidden = hideSelf
  if (!hideSelf) {
    screenPos.copy(avatar.root.position)
    screenPos.y += bodyScale * 2.25 + 0.105
    screenPos.project(camera)
    positionMarker(myMarker, screenPos)
  }
  for (const { figure, tag, p, replyUntil } of others.values()) {
    if (!figure) continue
    const reply = replyUntil > now && Math.hypot(p.x - me.x, p.z - me.z) < 5
    const label =
      (p.alias || '善友') + (reply ? ' · 回礼' : p.pose === 'bow' ? ' · 礼拜' : p.pose === 'sit' ? ' · 静坐' : '')
    if (tag.textContent !== label) tag.textContent = label
    tag.classList.toggle('reply', reply)
    screenPos.copy(figure.root.position)
    screenPos.y += figure.height ? figure.root.scale.y * figure.height + 0.11 : 2.36
    screenPos.project(camera)
    const show =
      !local.hideMarkers &&
      !panel.open &&
      screenPos.z < 1 &&
      screenPos.z > 0 &&
      Math.abs(screenPos.x) < 0.89 &&
      Math.abs(screenPos.y) < 0.64
    if (tag.hidden === show) tag.hidden = !show
    if (show) positionMarker(tag, screenPos)
  }
  world.update(local.still ? 0 : t, camRay, radius)
  let closest = null,
    min = Infinity
  for (const p of places) {
    if (p.hidden) continue
    const distP = Math.hypot(me.x - p.x, me.z - p.z)
    const near = distP - (p.id < 6 ? 3.2 : p.kind === 'pond' ? 2.6 : 0.97)
    if (near < min) {
      min = near
      closest = p
    }
    const el = labels[p.id]
    screenPos
      .set(p.x, p.id < 6 ? 4.82 : p.kind === 'wish' ? 3.2 : p.kind === 'lamp' ? 1.61 : 3.37, p.z)
      .project(camera)
    const left = ((1 + screenPos.x) * innerWidth) / 2,
      top = ((1 - screenPos.y) * innerHeight) / 2
    const visible =
      !local.hideMarkers &&
      screenPos.z < 1 &&
      screenPos.z > 0 &&
      (dist > 22 ? distP < 34 : p.id >= 6 && distP < 4.25) &&
      left > 48 &&
      left < innerWidth - 48 &&
      top > 110 &&
      top < innerHeight - 132 &&
      distP > 2.5 &&
      !panel.open &&
      (p.id !== 0 || distP < 9 || dist > 24)
    if (el.hidden === visible) el.hidden = !visible
    if (visible) positionMarker(el, screenPos)
  }
  const chosen = closest && closest.id < 6 && min < 1.23 && !route.length ? closest : null
  activeHall = chosen
  world.approach(voiceHall?.id ?? chosen?.id)
  const place =
    chosen || (!route.length && min < 1.76 && ['censer', 'bell'].includes(closest?.kind) ? closest : null)
  const num = chosen ? lampCounts[chosen.id] || 0 : incenseCount
  if (quickPlace !== place || quickCount !== num) {
    quickPlace = place
    quickCount = num
    const strip = $('#hallActions')
    if (place) {
      strip.innerHTML = hallBar({
        place,
        figure: chosen ? figureFor(site, place.id) : null,
        paid: guest || !!host?.payments,
        lights: num,
        longLights: chosen
          ? decorations.filter((item) => item.category === 'lamp' && item.hall === place.id).length
          : 0,
        incense: incenseCount,
        folk: site === 22,
      })
      localize(strip, local.lang)
    }
    strip.hidden = !place
  }
  if (place) showAction('', '')
  else if (route.length) showAction((dest ? '前往' + dest.title : '行走中') + ' · 停下', 'halt')
  else if (closest && min < 1.83) showAction(closest.title + ' · ' + closest.call, 'place:' + closest.id)
  else showAction('', '')
  updateTimer()
  const ratio = budget.ratio(mobile, local.low, devicePixelRatio)
  if (ratio !== renderer.getPixelRatio()) renderer.setDrawingBufferSize(innerWidth, innerHeight, ratio)
  if (renderer.shadowMap.needsUpdate || now - lastShadow >= (active ? 48 : 200)) {
    renderer.shadowMap.needsUpdate = true
    lastShadow = now
  }
  renderer.render(scene, camera)
}
function positionMarker(element, point) {
  const x = Math.round(((1 + point.x) * innerWidth) / 2)
  const y = Math.round(((1 - point.y) * innerHeight) / 2)
  element.style.transform = `translate(${x}px, ${y}px) translate(-50%, -100%)`
}
function remember(text, kind) {
  const marker = kind ? deviceMarker(kind) : null
  local.history.unshift({ site, date: new Date().toLocaleString('zh-CN'), text, marker })
  if (marker) updateLights()
  local.history = local.history.slice(0, 100)
  save()
}
function stamp(place) {
  const stamps = (local.stamps[site] ??= [])
  if (!stamps.includes(place.id)) {
    stamps.push(place.id)
    saveSoon()
  }
}
function map() {
  const seen = local.stamps[site] || []
  const toHall = (p) =>
    button(
      'go:' + p.id,
      p.title + '<small>' + figureFor(site, p.id).name + '</small>',
      activeHall === p ? 'current' : '',
    )
  const locations = places.filter((p) => !p.hidden && p.id >= 6)
  panelView(
    region.title + ' · 地图',
    '<div class="map-route">' +
      wayfinder(region, me, seen) +
      '<div class="destinations"><div class="hall-choices">' +
      halls.filter(h=>!h.hidden).map(toHall).join('') +
      '</div>' +
      '<div class="place-choices">' +
      locations.map((p) => button('go:' + p.id, p.title)).join('') +
      '</div></div></div>',
  )
}
function today() {
  const date = new Date().toLocaleDateString('sv-SE', { timeZone: region.zone })
  return Math.floor(Date.parse(date) / 86400000)
}
function logbook(review = false) {
  if (!review) {
    const counts = [
      ['greet', '合掌'],
      ['bow', '礼拜'],
      ['wood', '木鱼'],
      ['bead', '念珠'],
      ['sit', '静坐'],
    ]
    const group = (name, items) =>
      '<details><summary>' +
      name +
      '</summary><div class="rite-grid">' +
      items.map(([k, t]) => button(k, t)).join('') +
      '</div></details>'
    return panelView(
      '我的祈愿簿',
      '<div class="prayer-book"><h2>' +
        esc(local.alias) +
        '</h2><p>' +
        region.title +
        '</p>' +
        '<div class="practice-counts">' +
        counts
          .map(([k, t]) => '<div><strong>' + (local.counts[k] || 0) + '</strong><small>' + t + '</small></div>')
          .join('') +
        '</div>' +
        reminders
          .map(({ item, date }) =>
            button(
              'giftHistory:' + item.orderNo,
              (date.remaining ? '还有 ' + date.remaining + ' 天' : '今日') +
                ' · ' +
                esc(item.details.name) +
                ' 纪念日',
              'row',
            ),
          )
          .join('') +
        group('祈愿与记录', [
          ['myLights', '我的灯'],
          ...(host?.payments
            ? [
                ['giftHistory', '供奉记录'],
                ['giftShelf', '我的陈列'],
                ['gift', '随喜供养'],
              ]
            : []),
          ['today', '今日一愿'],
          ['write', '写愿笺'],
          ['compose:lamp', '明灯寄语'],
          ['bless', '为谁祈愿'],
          ['wall', '心愿墙'],
          ['voices', '有求必应'],
        ]) +
        group('礼佛与静修', [
          ['draw', '今日签'],
          ['ritual', '修行与练习'],
          ['counter', '定数练习'],
          ['calendar', '节日日历'],
          ['collection', '造像史册'],
          ['library', '祈福堂'],
          ['book', '文化手记'],
          ['help', '礼佛指南'],
        ]) +
        group('我的形象与账号', [
          ['fit', '更换造型'],
          ['rename', '换个别名'],
          ['share', '邀友祈福'],
          ['center', '镜头归位'],
          ['account', host ? '问玄账号' : '独立账号'],
        ]) +
        '<div class="book-actions">' +
        button('settings', '设置') +
        button('review', '修行回顾') +
        button('retreat', '共修小组') +
        button('memorial:' + memorialHall(halls).id, '追思堂') +
        (host?.payments ? button('giftPick:support.0', '随喜供养') : '') +
        '</div></div>',
    )
  }
  panelView(
    '修行回顾',
    '<div class="prayer-book"><h2>本机记录</h2>' +
      (local.history.length
        ? local.history
            .map(
              (e, i) =>
                '<div class="note"><small>' +
                gardens[e.site].title +
                ' · ' +
                esc(e.date) +
                '</small>' +
                esc(e.text) +
                ' ' +
                (gardens[e.site].chapels && e.marker?.expires > Date.now()
                  ? button('locate:' + e.marker.id + ':' + e.site, '看这盏灯')
                  : '') +
                button('remove:' + i, '删除') +
                (e.text.startsWith('心愿') ? button('done:' + i, '还愿') : '') +
                '</div>',
            )
            .join('')
        : '<p>在树下留一份心愿，随时回来看看。</p>') +
      button('self', '返回我的祈愿簿') +
      '</div>',
  )
}
function field(label, key, items, chosen) {
  return (
    '<label>' +
    label +
    '<select name="' +
    key +
    '">' +
    items
      .map((v, i) => '<option value="' + i + '" ' + (i === chosen ? 'selected' : '') + '>' + v + '</option>')
      .join('') +
    '</select></label>'
  )
}
let studio
function previewLook() {
  // The reading view has no world renderer. Only create the small preview when dressing.
  const mirror = $('#mirror')
  if (!studio) {
    const canvas = document.createElement('canvas')
    const context = canvas.getContext('webgl2', { alpha: true, antialias: true })
    if (!context) {
      const note = document.createElement('p')
      note.textContent = label('当前设备无法预览人物', local.lang)
      const selection = document.createElement('small')
      selection.textContent = [...content.querySelectorAll('.looks select')]
        .map(el => el.selectedOptions[0]?.textContent).filter(Boolean).join(' · ')
      mirror.replaceChildren(note, selection)
      mirror.classList.add('mirror-unavailable')
      return
    }
    const shot = new T.WebGLRenderer({ canvas, context, alpha: true, antialias: true })
    shot.setSize(512, 528, false)
    const backdrop = new T.Scene()
    const eye = new T.PerspectiveCamera(32, 320 / 330, 0.1, 25)
    eye.position.set(0, 1.44, 4.24)
    eye.lookAt(0, 1.07, 0)
    backdrop.add(new T.HemisphereLight('#fff5e2', '#d8c9b5', 1.78))
    const main = new T.DirectionalLight('#fff3d4', 1.95)
    main.position.set(3, 4, 5)
    backdrop.add(main)
    const back = new T.DirectionalLight('#fff2c9', 1.33)
    back.position.set(-3, 3, -2)
    backdrop.add(back)
    studio = { shot, eye, backdrop, angle: 0 }
    shot.domElement.setAttribute('aria-label', '拖动旋转香客')
    shot.domElement.onpointerdown = (e) => shot.domElement.setPointerCapture(e.pointerId)
    shot.domElement.onpointermove = (e) => {
      if (!shot.domElement.hasPointerCapture(e.pointerId)) return
      studio.angle += e.movementX * 0.02
      studio.model.root.rotation.y = studio.angle
      shot.render(backdrop, eye)
    }
  }
  const { shot, eye, backdrop } = studio
  studio.model?.dispose()
  const look = fitValues()
  studio.model = traveller(region, look)
  studio.pose = ['idle', 'walk', 'greet', 'bow', 'bead', 'wood', 'incense', 'sit', 'carry', 'tea', 'wave'][
    look.demo
  ]
  studio.model.update(studio.pose, 0.52, 1)
  studio.model.ring.visible = false
  studio.model.root.rotation.y = studio.angle
  backdrop.add(studio.model.root)
  $('#mirror').append(shot.domElement)
  $('#mirror').dataset.pose = studio.pose
  shot.render(backdrop, eye)
}
const sets = [
  [
    '礼佛',
    '#367968',
    { outfit: 0, color: 0, hair: 2, hairColor: 0, face: 1, cheeks: 1, bag: 1, ornament: 1, beads: 2 },
  ],
  [
    '供花',
    '#b66b82',
    { outfit: 0, color: 5, hair: 5, hairColor: 1, face: 2, cheeks: 2, bag: 2, ornament: 1, beads: 3 },
  ],
  [
    '听雨',
    '#3d5c7f',
    { outfit: 0, color: 2, hair: 3, hairColor: 4, face: 0, cheeks: 0, bag: 1, ornament: 0, beads: 4 },
  ],
  [
    '晚照',
    '#b85f39',
    { outfit: 0, color: 3, hair: 1, hairColor: 3, face: 3, cheeks: 3, bag: 0, ornament: 1, beads: 1 },
  ],
]
function selectAvatar(id) {
  const custom = id === 0
  $('#mirror').dataset.avatar = String(id ?? 'auto')
  for (const b of content.querySelectorAll('.avatars button'))
    b.setAttribute('aria-pressed', String(b.dataset.act === 'avatar:' + (id ?? 'auto')))
  $('#content .customLook').hidden = !custom
  const list = $('#content .people')
  if (list) list.hidden = custom
  $('#content [data-act=random]').hidden = !custom
  for (const el of content.querySelectorAll('[data-look]')) el.hidden = Number(el.dataset.look) !== (custom ? 0 : 3)
  for (const el of content.querySelectorAll('.lookWays button'))
    el.classList.toggle('selected', el.dataset.act === 'lookTab:0')
  previewLook()
}
function fit() {
  const active = savedAvatar(local.look ?? {})
  const a = (active === 0 ? local.look : local.customLook) ?? {}
  const regional = people[avatarChoice({}, region)]
  const available = pilgrimsReady()
  if (studio) studio.angle = 0
  panelView(
    '我的形象',
    '<div id="mirror">' +
      button('portrait', '留影', 'snap') + button('turn', '看背面', 'turn') +
      '</div>' +
      (available
        ? '<div class="avatars" role="group" aria-label="香客"><div class="modes">' +
          button('avatar:auto', label('随地区', local.lang) + ' · ' + label(regional.name, local.lang)) +
          button('avatar:0', '自定义') +
          '</div><div class="people">' +
          people.slice(1).map(({ country, name }, index) =>
            button('avatar:' + (index + 1), '<small>' + label(country, local.lang) + '</small>' + label(name, local.lang)),
          ).join('') + '</div></div>'
        : '') +
      (earnedLook.robe || ownedLook.brocade ? '<small>' + label('当前优先显示已装备的服饰，卸下后显示所选形象。', local.lang) + '</small>' : '') +
      '<div class="customLook"><div class="presetRow">' +
      sets
        .map(([name, color], i) => button('preset:' + i, '<i style="background:' + color + '"></i>' + name))
        .join('') +
      '</div>' +
      '<div class="lookWays">' +
      ['衣履', '面容', '发饰', '动作']
        .map((n, i) => button('lookTab:' + i, n, i === 0 ? 'selected' : ''))
        .join('') +
      '</div>' +
      '<div class="looks" data-look="0">' +
      field('衣装', 'outfit', outfits, a.outfit || 0) +
      field('衣色', 'color', ['随寺配色', '松石', '晴蓝', '朱红', '秋黄', '紫藤', '墨青', '米白'], a.color || 0) +
      field('行囊', 'bag', ['轻装', '卷轴包', '采花篓'], a.bag ?? 1) +
      field('手串', 'beads', ['不戴', '檀木', '翡翠', '紫檀', '黑曜'], a.beads || 0) +
      '</div>' +
      '<div class="looks" data-look="1" hidden>' +
      field('表情', 'face', ['安静', '微笑', '欢喜', '弯眼笑'], a.face ?? 1) +
      field('面饰', 'cheeks', ['素颜', '红晕', '雀斑', '星点'], a.cheeks ?? 1) +
      field('肤色', 'skin', ['一', '二', '三', '四', '五', '六'], a.skin || 0) +
      '</div>' +
      '<div class="looks" data-look="2" hidden>' +
      field('发型', 'hair', ['短发', '齐耳', '发髻', '马尾', '长发', '编发', '光头'], a.hair ?? 2) +
      field(
        '发色',
        'hairColor',
        ['深棕', '栗色', '浅栗', '棕金', '紫黑', '赤棕', '墨色', '银白'],
        a.hairColor || 0,
      ) +
      field('饰品', 'ornament', ['不戴', '佩戴'], a.ornament ?? 1) +
      '</div>' +
      '</div><div class="looks" data-look="3" hidden>' +
      field(
        '动作预览',
        'demo',
        ['站立', '走路', '合掌', '礼拜', '念珠', '木鱼', '敬香', '静坐', '搬瓦', '奉茶', '招手'],
        0,
      ) +
      field('木鱼', 'wood', ['原木', '红木', '暖铜'], local.look?.wood || 0) +
      '</div>' +
      '<div class="tryon">' +
      (host?.payments ? button('gift:outfit', '织锦装束') + button('giftShelf', '我的陈列') : '') +
      button('random', '随机试穿') +
      button('wear', '穿这一套', 'primary') +
      '</div>',
  )
  selectAvatar(available ? active : 0)
}
content.addEventListener('change', () => {
  if ($('#mirror')) previewLook()
})
function fitValues() {
  const choice = $('#mirror').dataset.avatar
  const fields = choice === '0' ? '.looks select' : '[data-look="3"] select'
  const look = Object.fromEntries([...content.querySelectorAll(fields)].map((s) => [s.name, Number(s.value)]))
  if (choice !== 'auto') look.avatar = Number(choice)
  return look
}
function siteList() {
  showRegion(region.area??region.style)
}
function showRegion(style) {
  const tabs = regionalHalls
    .map(([first], i) => button('area:' + i, gardens[first.site].country, i === style ? 'selected' : ''))
    .join('')
  const hallRow = (entry) =>
    '<div>' +
    button(
      'attend:' + entry.study,
      entry.title + '<small>' + entry.name + '</small>',
      entry.site === site && activeHall?.id === entry.hall ? 'current' : '',
    ) +
    (renderer ? button('study:' + entry.study, '观像') : '') +
    '</div>'
  const list = regionalTemples[style]
    .map(
      ({ title, city, halls, intro, notice }) =>
        '<h3>' + title + '<small>' + city + '</small></h3>' + (intro?'<p>'+intro+'</p>':'')+(notice?'<p>'+notice+'</p>':'') + halls.map(hallRow).join(''),
    )
    .join('')
  const banners=display.banners.filter(b=>b.start<=Date.now()&&b.end>Date.now()&&(!b.venue||regionalTemples[style].some(v=>v.id===b.venue))).map(b=>'<h3>'+b.title+'</h3><p>'+b.text+'</p>').join('')
  panelView('选择殿堂', banners+'<div class="chapel-tabs">' + tabs + '</div><div class="chapel-list">' + list + '</div>')
}
function attend(entry) {
  if (panel.open) panel.close()
  if (entry.site !== site) enter(entry.site)
  walk(places[entry.hall])
}
function primary(k, text) {
  return button(k, text, 'primary')
}
function labelPeople() {
  if (location.protocol === 'file:' || guest) return
  const origin = site
  const labels = [...content.querySelectorAll('[data-person]')]
  api('personas', origin)
    .then((people) => {
      if (origin !== site) return
      for (const el of labels)
        if (el.isConnected) {
          const p = people[Number(el.dataset.person)]
          if (p) el.textContent = p.name + (p.enabled ? '' : ' · 休息中')
        }
    })
    .catch(() => {})
}
function inviteUrl() {
  return host ? location.origin + '/yunxiu/?site=' + site : location.href
}
let returnAfterLogin = ''
function visitorPrompt(key, command = key) {
  const destination = new URLSearchParams({ site: String(site) })
  const intent = resumePrayer(command, halls)
  if (!renderer) destination.set('light', '1')
  if (intent) {
    destination.set('view', 'wish')
    destination.set('resume', intent)
  } else if (key === 'oracle') destination.set('view', 'oracle')
  else if (params.has('shared')) destination.set('shared', params.get('shared'))
  else if (params.has('tablet')) destination.set('tablet', params.get('tablet'))
  else if (['receipts', 'offerings'].includes(params.get('view'))) {
    destination.set('view', params.get('view'))
    if (params.has('order')) destination.set('order', params.get('order'))
  } else if (['self', 'account', 'mine'].includes(key)) destination.set('view', 'self')
  else if (['voiceNow', 'prayer', 'voices'].includes(key)) {
    destination.set('view', 'voices')
  } else if (activeHall) destination.set('hall', String(activeHall.id))
  else if (
    ['wish', 'use', 'lightHall', 'lightWish', 'unavailable', 'memorial', 'expandRite', 'lamp'].includes(key)
  )
    destination.set('view', 'wish')
  returnAfterLogin = destination.toString()
  return panelView(
    '登录问玄',
    '<div class="rite-register visitor-invite"><p>现在可以游览、观像、合掌和礼拜。登录后可以点灯、写愿和参加共修。</p>' +
      primary('signIn', '登录后回来') +
      button('close', '继续游览') +
      '</div>',
  )
}
const touringActions = new Set([
  'login',
  'close',
  'halt',
  'gardens',
  'area',
  'attend',
  'study',
  'sanctuary',
  'collection',
  'three',
  'paper',
  'map',
  'go',
  'place',
  'salute',
  'greet',
  'bow',
  'practice',
  'wish',
  'sound',
  'settings',
  'apply',
  'locale',
  'switchLanguage',
  'center',
  'about',
  'help',
  'zoomOut',
  'zoomIn',
  'draw',
  'saveSlip',
  'book',
  'ritual',
  'dailyShare',
  'slipSave',
  'slipShare',
  'copyInvitation',
  'copy',
  'listen',
  'listenNow',
  'stopChant',
  'card',
  'share',
])
function act(command) {
  const [k, val] = command.split(':'),
    n = Number(val)
  const close = () => panel.close()
  if (guest) {
    if (k === 'signIn') return host.signIn(returnAfterLogin)
    if (k === 'login')
      return host.signIn(
        new URLSearchParams({ site: String(site), ...(!renderer ? { light: '1' } : {}) }).toString(),
      )
    if (!touringActions.has(k)) return visitorPrompt(k, command)
  }
  if (k === 'groupVisit') {
    close()
    if (site !== n) enter(n)
    return act('ritual')
  }
  if (k === 'area') return showRegion(n)
  if (k === 'attend') return attend(regionalHalls.flat().find((entry) => entry.study === val))
  if (k === 'sanctuary' || k === 'study') {
    const hall = val === undefined ? (activeHall?.id ?? 0) : n
    const key = k === 'study' ? val : altarStudy(region, hall, figureFor(site, hall).index)?.study
    stop()
    if (panel.open) panel.close()
    openMuseum(key ?? regionalHalls[region.area??region.style][0].study, false, attend)
    return
  }
  if (k === 'collection') {
    stop()
    if (panel.open) panel.close()
    openMuseum(historyVolumes[region.style][0].id)
    return
  }

  if (k === 'zoomOut' || k === 'zoomIn') {
    zoom(desiredDistance * (k === 'zoomOut' ? 1.32 : 1 / 1.32))
    return
  }
  if (k === 'practice') {
    practising = !practising
    bar()
    return
  }
  if (k === 'locale') {
    return panelView(
      '语言',
      '<div class="grid two">' +
        menuLanguages
          .map(([name], id) => button('switchLanguage:' + id, name, local.lang === id ? 'selected' : ''))
          .join('') +
        '</div>',
    )
  }
  if (k === 'switchLanguage') {
    local.lang = n
    save()
    if(localDirectory){location.reload();return}
    bar()
    quickCount = -1
    for (const [i, el] of [...$('#cues').children].entries())
      if (!places[i].hidden) el.textContent = label(places[i].title, n)
    return close()
  }
  if (k === 'salute') {
    const other = others.get(n)
    if (!other || calmSince || local.carry) return
    const { p } = other
    me.yaw = Math.atan2(p.x - me.x, p.z - me.z)
    other.replyUntil = 0
    journal.record('greet')
    animate('greet', 1630)
    return
  }
  if (k === 'unavailable') return toast(host?.payments ? '供奉项目暂不可用' : '请从问玄登录后使用')
  if (k === 'lightHall') {
    const hall = halls[n]
    if (!hall||hall.hidden) return
    close()
    net('lamp', n)
    animate('greet', 1600)
    sound('bowl')
    const text = hall.title + ' · 已点亮一盏灯'
    remember(text)
    toast(text)
    return
  }
  if (k === 'expandRite') {
    const box = document.getElementById('choose-' + val)
    box.hidden = !box.hidden
    const toggle = box.previousElementSibling
    toggle.setAttribute('aria-expanded', String(!box.hidden))
    toggle.querySelector('small').textContent =
      box.hidden && val !== 'free' ? priceLabel(offeringProducts, val) : '选一座殿'
    if (!box.hidden) box.scrollIntoView({ block: 'nearest' })
    return
  }
  if (k === 'memorial') {
    if (host?.payments) return extras('giftMemorial:' + n)
    const listed = decorations.filter((o) => o.category === 'memory' && o.hall === n)
    return panelView(
      '追思堂',
      '<div class="rite-register"><p>' +
        halls[n].title +
        ' · 追念亲人或爱宠</p>' +
        (host?.payments ? primary('giftPick:memory.' + n, '立一个牌位') : '') +
        '<h2>我的牌位</h2>' +
        (listed.map((o) => button('giftHistory:' + o.orderNo, esc(o.details.name), 'row')).join('') ||
          '<p>还没有立牌。</p>') +
        button('memory', '写下追思') +
        '<small>模拟牌位仅本人可见。</small></div>',
    )
  }
  if (k === 'recite' || k === 'listen') return chant.open(k === 'recite' ? halls[n].title : '')
  if (k === 'listenNow') {
    chant.play()
    return clock()
  }
  if (k === 'stopChant') {
    chant.stop()
    close()
    return clock()
  }
  if (k === 'voiceNow') return act('prayer:' + (activeHall?.id ?? 0))
  if (k === 'prayer') {
    chant.stop()
    voiceHall = halls[n]
    return prayer.open(n)
  }
  if (k === 'voices') {
    prayer.dismiss?.()
    panelView(
      '有求必应',
      landscape(site) +
        '<small>选择殿堂，说出心愿。回应由问玄 AI 生成。</small>' +
        halls
          .map((p) => {
            const f = figureFor(site, p.id)
            return button(
              'prayer:' + p.id,
              '<span data-person="' +
                p.id +
                '">' +
                esc(f.name) +
                '</span><small>' +
                p.title +
                ' · ' +
                f.focus +
                '</small>',
              'row',
            )
          })
          .join(''),
    )
    return labelPeople()
  }
  if (k === 'defaultPlace') return act('place:' + n + ':action')
  if (k === 'three' || k === 'paper') {
    if (k === 'three' && !canvas.getContext('webgl2')) return toast('此设备未提供 3D 加速，可继续图文游览。')
    const dest = new URL(location.href)
    if (office) dest.pathname = base.pathname
    dest.search = '?site=' + site + (k === 'paper' ? '&light=1' : '')
    location.assign(dest)
    return
  }
  if (k === 'today') {
    const recent = local.history.find((e) => e.tag === today())
    return panelView(
      '今日一愿',
      recent
        ? '<div class="note">' + esc(recent.text) + '</div>' + primary('self', '查看祈愿簿')
        : '<p>今天想为谁留一盏灯？</p><div class="grid">' +
            ['自己', '父母', '子女', '伴侣', '朋友', '家人']
              .map((label, i) => button('daily:' + i, label))
              .join('') +
            '</div>',
    )
  }
  if (k === 'daily') {
    const whom = ['自己', '父母', '子女', '伴侣', '朋友', '家人'][n]
    return panelView(
      '留给' + whom,
      '<textarea rows="3" maxlength="60" placeholder="愿平安常伴"></textarea><small>只保存在本机祈愿簿。灯光在本机寺院保留一天。</small>' +
        primary('dailySave:' + n, '点亮今日灯'),
    )
  }
  if (k === 'dailySave') {
    const whom = ['自己', '父母', '子女', '伴侣', '朋友', '家人'][n]
    remember('心愿 · 给' + whom + ' · ' + (content.querySelector('textarea').value.trim() || '愿平安常伴'), '明灯')
    local.history[0].tag = today()
    save()
    updateLights()
    close()
    sound('bowl')
    toast('心愿已留在今天的祈愿簿里')
    return
  }
  if (k === 'counter') {
    const current = local.practice || 0,
      goal = local.goal || 108
    return panelView(
      '木鱼 · 计数',
      '<div class="practice-counter">' +
        '<div class="grid counter-targets">' +
        [21, 108, 1080].map((i) => button('goal:' + i, i + ' 声', goal === i ? 'selected' : '')).join('') +
        '</div><div class="counter-number"><span id="beats">' +
        current +
        '</span> / ' +
        goal +
        '</div>' +
        primary('beat', '敲一下') +
        '<small>点击、空格或回车。记录保存在本机。</small>' +
        '<div class="counter-tools">' + button('zero', '本轮归零') + button('write', '留个愿望') + '</div></div>',
    )
  }
  if (k === 'zero' || k === 'goal') {
    if (k === 'goal') local.goal = n
    local.practice = 0
    save()
    return act('counter')
  }
  if (k === 'beat') {
    journal.record('wood')
    animate('wood', 420)
    sound('wood')
    local.practice = (local.practice || 0) + 1
    $('#beats').textContent = local.practice
    saveSoon()
    if (local.practice === (local.goal || 108)) {
      sound('bowl')
      remember('完成 ' + local.practice + ' 声木鱼练习')
      panelView(
        '本轮完成',
        '<div class="note">静下来的这段时间已记入祈愿簿。</div>' +
          primary('write', '写下心愿') +
          button('zero', '再来一轮'),
      )
      local.practice = 0
      save()
    }
    return
  }
  if (k === 'close') return close()
  if (k === 'halt') return stop()
  if (k === 'gardens') return siteList()
  if (k === 'site') {
    close()
    if (office) {
      location.href = base.pathname + '?site=' + n
      return
    }
    enter(n)
    toast(region.title + ' · ' + region.cut)
    return
  }
  if (k === 'map') return map()
  if (k === 'locate') return locateLight(val, Number(command.split(':')[2] ?? site))
  if (k === 'myLights')
    return panelView(
      '我的灯',
      landscape(site) +
        '<h2>' +
        region.title +
        '</h2><div class="grid two">' +
        button('browse:7', '祈愿树') +
        button('browse:14', '明灯寄语') +
        '</div>' +
        button('mine', '账号记录'),
    )
  if (k === 'browse') return lightList(n)
  if (k === 'go') {
    close()
    walk(places[n])
    return
  }
  if (k === 'place') {
    const p = places[n]
    stamp(p)
    if (p.id < 6 && !command.endsWith(':action')) {
      const f = figureFor(site, p.id)
      panelView(
        p.title,
        landscape(site) +
          '<h2 data-person="' +
          p.id +
          '">' +
          esc(f.name) +
          '</h2><small>祈愿 · ' +
          f.focus +
          '</small>' +
          primary('prayer:' + p.id, '有求必应　·　语音或文字') +
          '<div class="grid two">' +
          button('lightHall:' + p.id, '点灯') +
          (host?.payments || guest
            ? button('giftPick:offering.' + p.id, '供奉供品') + button('giftPick:lamp.' + p.id, '长明灯')
            : '') +
          button('meditate', '坐下静心') +
          '</div>',
      )
      return labelPeople()
    }
    if (p.kind === 'incense') return act('go:15')
    if (p.kind === 'home') return act('self')
    if (p.kind === 'wish') return guest ? visitorPrompt('lightWish') : lightList(7)
    if (p.kind === 'tower') return toast('沿塔外侧顺时针绕行三圈')
    if (p.kind === 'draw' || p.kind === 'book' || p.kind === 'memory') return act(p.kind)
    if (['sit', 'pond'].includes(p.kind)) return act('meditate')
    const options = {
      lamp: ['灯台已有 ' + stats.lights + ' 盏灯。', '点亮一盏'],
      censer: ['香炉 · 本房已上 ' + incenseCount + ' 炷香', '上香'],
      bell: ['钟声在同寺香客之间传递。', '敲响晚钟'],
      tea: ['茶桌有 ' + stats.tea + ' 杯待领的茶。', '为下一位煮茶'],
      tile: ['带一片瓦去共建雨廊。', local.carry ? '前往雨廊' : '拾取瓦片'],
      repair: ['大家已添 ' + stats.tiles + ' 片瓦。', local.carry ? '放下瓦片' : '去陶坊取瓦'],
    }
    const [info, title] = options[p.kind]
    return panelView(
      p.title,
      '<p>' +
        info +
        '</p>' +
        primary('use:' + n, title) +
        ((host?.payments || guest) && ['lamp', 'bell', 'censer', 'repair'].includes(p.kind)
          ? button(
              {
                lamp: 'gift:lamp',
                bell: 'giftPick:bell.0',
                censer: 'giftPick:incense.0',
                repair: 'giftPick:support.0',
              }[p.kind],
              { lamp: '长明灯', bell: '祈福钟', censer: '上高香', repair: '随喜供养' }[p.kind] +
                (guest ? ' · 登录' : catalogMode === 'mock' ? ' · 模拟' : ''),
            )
          : '') +
        (p.kind === 'lamp' ? button('browse:14', '查看灯上寄语') : '') +
        (p.kind === 'tea' && others.size ? button('selectTea', '请同寺的朋友喝茶', 'row') : '') +
        (p.kind === 'tea' && stats.tea ? primary('drink', '喝一杯茶') : '') +
        (p.id < 6 ? button('meditate', '静坐') : ''),
    )
  }
  if (k === 'selectTea') {
    return panelView(
      '请同伴喝茶',
      [...others.values()]
        .map(({ p }) => button('offerTea:' + p.id, esc(p.alias) + '<small>香客 ' + p.id + '</small>', 'row'))
        .join('') || '<p>这座寺院暂时只有你。</p>',
    )
  }
  if (k === 'inviteTea')
    return panelView(
      '一杯温茶',
      '<p>' +
        esc($('#teaNotice').textContent) +
        '</p>' +
        primary('acceptTea', '收下这杯茶') +
        button('returnTea', '留给下一位'),
    )
  if (['offerTea', 'acceptTea', 'returnTea'].includes(k)) {
    close()
    if (ws?.readyState !== 1) return toast('同伴已经离线')
    ws.send(JSON.stringify({ kind: k, to: n }))
    return
  }
  if (k === 'drink') {
    close()
    net('drink')
    if (ws?.readyState === 1) return
    animate('tea', 1500)
    sound('tea')
    remember('喝了一杯同伴留下的茶')
    toast('茶是暖的')
    return
  }
  if (k === 'use') {
    const p = places[n]
    close()
    if (p.kind === 'tile') {
      local.carry = true
      animate('tile')
      toast('取到一片瓦，正走向雨廊')
      return walk(places[12])
    }
    if (p.kind === 'repair' && !local.carry) return walk(places[11])
    if (p.kind === 'repair') {
      local.carry = false
      net('tile')
    } else net(p.kind === 'censer' ? 'incense' : p.kind)
    const msg = {
      lamp: '点亮一盏莲花灯',
      censer: '已在香炉上一炷香',
      tea: '为后来的人留了一杯茶',
      bell: '敲响了晚钟',
      repair: '为雨廊添了一片瓦',
    }[p.kind]
    animate(
      p.kind === 'censer' ? 'incense' : p.kind === 'tea' ? 'tea' : 'greet',
      p.kind === 'censer' ? 2100 : 1600,
    )
    if (p.kind === 'censer') world?.incense(incenseCount)
    if (p.kind === 'bell') world?.ring(local.still)
    sound(p.kind)
    remember(msg)
    toast(msg)
    return
  }
  if (k === 'fit') return fit()
  if (k === 'portrait' && studio) {
    const card = makePortrait(studio, site, local.stamps[site]?.length || 0)
    $('#content').insertAdjacentHTML(
      'beforeend',
      '<section id="portrait"><img src="' +
        card +
        '" alt="' +
        region.title +
        '香客留影"><div class="grid two">' +
        button('retake', '继续试穿') +
        '<a download="' +
        region.title +
        '-香客留影.png" href="' +
        card +
        '">保存图片</a></div></section>',
    )
    panel.classList.add('printing')
    panel.scrollTop = 0
    return
  }
  if (k === 'retake') {
    $('#portrait')?.remove()
    panel.classList.remove('printing')
    return
  }
  if (k === 'turn' && studio) {
    const back = Math.cos(studio.angle) > 0
    studio.angle = back ? Math.PI : 0
    studio.model.root.rotation.y = studio.angle
    studio.shot.render(studio.backdrop, studio.eye)
    $('#mirror .turn').textContent = back ? '看正面' : '看背面'
    return
  }
  if (k === 'avatar') return selectAvatar(val === 'auto' ? undefined : n)
  if (k === 'lookTab') {
    for (const el of content.querySelectorAll('[data-look]')) el.hidden = Number(el.dataset.look) !== n
    for (const el of content.querySelectorAll('.lookWays button'))
      el.classList.toggle('selected', el.dataset.act === command)
    return
  }
  if (k === 'preset') {
    for (const [name, value] of Object.entries(sets[n][2]))
      content.querySelector('[name="' + name + '"]').value = String(value)
    previewLook()
    return
  }
  if (k === 'rename') {
    local.alias = nickname()
    myMarker.textContent = local.alias + ' · 我'
    save()
    sendMove()
    return logbook()
  }
  if (k === 'random') {
    for (const s of content.querySelectorAll('select:not([name=demo])'))
      s.selectedIndex = Math.floor(Math.random() * s.options.length)
    previewLook()
    return
  }
  if (k === 'wear') {
    const chosen = fitValues()
    if (chosen.avatar !== 0 && savedAvatar(local.look ?? {}) === 0) local.customLook = local.look
    delete chosen.demo
    local.look = chosen
    save()
    changeModel()
    sendMove()
    close()
    return
  }
  if (k === 'lamp') return act('lightHall:' + (activeHall?.id ?? 0))
  if (k === 'center') {
    close()
    arrivalAngle = activeHall ? Math.atan2(-activeHall.x, -activeHall.z) : 0
    pitch = 0.262
    desiredDistance = distanceFor(innerWidth, innerHeight)
    return
  }
  if (k === 'sound') return toggleAudio()
  if (k === 'settings')
    return panelView(
      '礼佛设置',
      '<div class="park-settings">' +
        field(
          '菜单语言',
          'lang',
          menuLanguages.map((l) => l[0]),
          local.lang || 0,
        ) +
        '<small>菜单与常用操作可切换语言，正文及工作台主要为中文。</small>' +
        field('天气', 'weather', ['晴', '雨', '雪', '跟随当地'], local.weather ?? 3) +
        (forecast
          ? '<small>' +
            forecast.city +
            ' ' +
            forecast.temperature +
            '℃ ' +
            forecast.label +
            ' · <a href="https://open-meteo.com/" target="_blank" rel="noreferrer">Open-Meteo</a></small>'
          : '<small>未收到当地气象时，使用园区画面。无需定位。</small>') +
        '<label>声音强度<input id="vol" type="range" value="' +
        local.volume +
        '"></label>' +
        '<details><summary>分组音量</summary>' +
        [
          ['music', '梵音', 35],
          ['breeze', '风声', 32],
          ['bowl', '钵声', 75],
          ['chantVolume', '诵读', 75],
          ['instrument', '钟与器物', 82],
        ]
          .map(
            ([name, title, fallback]) =>
              '<label>' +
              title +
              '<input type="range" id="' +
              name +
              '" value="' +
              (local[name] ?? fallback) +
              '"></label>',
          )
          .join('') +
        '</details>' +
        [
          ['night', '暮色灯影'],
          ['hideMarkers', '隐藏地点标记'],
          ['still', '减少动效'],
          ['ambient', '间歇钵声'],
          ['low', '轻量画质'],
        ]
          .map(
            ([name, label]) =>
              '<label>' +
              label +
              '<input id="' +
              name +
              '" type="checkbox" ' +
              (local[name] ? 'checked' : '') +
              '></label>',
          )
          .join('') +
        primary('apply', '应用') +
        '<div class="aux-actions">' +
        button('fit', '装束') +
        button('center', '镜头归位') +
        button('library', '图文与活动') +
        button('help', '操作说明') +
        button(renderer ? 'paper' : 'three', renderer ? '图文模式' : '进入 3D') +
        '</div></div>',
    )
  if (k === 'apply') {
    const previous = sceneConditions()
    local.volume = Number($('#vol').value)
    for (const key of ['music', 'breeze', 'bowl', 'instrument', 'chantVolume'])
      local[key] = Number($('#' + key).value)
    const previousLanguage=local.lang
    local.lang = Number(content.querySelector('[name=lang]').value)
    if(localDirectory&&local.lang!==previousLanguage){save();location.reload();return}
    for (const [i, el] of [...$('#cues').children].entries())
      if (!places[i].hidden) el.textContent = label(places[i].title, local.lang)
    local.weather = Number(content.querySelector('[name=weather]').value)
    for (const name of ['night', 'hideMarkers', 'still', 'ambient']) local[name] = $('#' + name).checked
    const low = $('#low').checked
    const qualityChanged = !!local.low !== low
    if (qualityChanged) local.low = low
    bar()
    save()
    const sky = sceneConditions()
    if (qualityChanged || previous.night !== sky.night || previous.weather !== sky.weather) refreshWorld()
    clock()
    close()
    return
  }
  if (k === 'about' || k === 'help')
    return panelView(
      '问玄·十方',
      '<p>在佛前合掌，为自己或牵挂的人祈福。</p><div class="note">点殿堂或在寺院地图中选择去处。靠近后轻触造像，可以说出心愿，听问玄 AI 回应。</div><p>拖动环顾，滚轮或双指缩放。可用方向键或左下方的方向盘行走。</p><small>线上寺院为原创虚拟场景，不代表实体寺院。AI 回应仅供陪伴。</small>' +
        primary('map', '打开地图'),
    )
  if (k === 'self' || k === 'recordList') return logbook(k === 'recordList')
  if (k === 'review' || k === 'wearReward') {
    const task = k === 'review' ? journal.sync() : journal.wear(n)
    const previous = panel.querySelector('h1').textContent
    return task.then(
      () => {
        if (panel.open && panel.querySelector('h1').textContent === previous) panelView('修行回顾', journal.view())
      },
      () => toast('未能同步修行记录，请稍后重试'),
    )
  }
  if (k === 'retreat') {
    const work = journal.flush()
    return work
      ? work.then(
          () => extras('circles'),
          () => toast('修行暂未同步，请稍后重试'),
        )
      : extras('circles')
  }
  if (k === 'remove') {
    local.history.splice(n, 1)
    updateLights()
    save()
    return logbook(true)
  }
  if (k === 'finishHere') {
    const item = local.history[n]
    if (item.marker) item.marker.gratitude = content.querySelector('[name=gratitude]').value.trim()
    item.text = item.text.replace(/^心愿/, '已还愿')
    if (item.marker?.kind === '心愿') resolveMarker(item.marker)
    save()
    updateLights()
    if (gardens[item.site].chapels && item.marker?.kind === '心愿') return locateLight(item.marker.id, item.site)
    return logbook(true)
  }
  if (k === 'share')
    return panelView(
      '邀友祈福',
      '<p>' +
        region.title +
        ' · ' +
        region.city +
        '</p><div class="note">' +
        esc(inviteUrl()) +
        '</div><small>将寺院地址发给有访问权限的朋友即可同游。链接不含个人记录。</small>' +
        primary('copy', '复制地址') +
        '<h2>祈福寄语</h2><textarea rows="2" maxlength="40" placeholder="邀请语只写入图片"></textarea>' +
        primary('card', '保存园景卡片'),
    )
  if (k === 'copyInvitation') {
    const field = $('#invitation')
    field.select()
    if (!navigator.clipboard) return toast('已选中，请复制链接')
    return navigator.clipboard.writeText(field.value).then(
      () => toast('已复制邀请链接'),
      () => toast('已选中，请复制链接'),
    )
  }
  if (k === 'copy') {
    navigator.clipboard.writeText(inviteUrl()).then(
      () => {
        close()
        toast('地址已复制')
      },
      () => {
        content.querySelector('.note').textContent = inviteUrl() + '　请选取链接复制'
      },
    )
    return
  }
  if (k === 'book')
    return panelView(
      '文化手记',
      '<div class="passage">' +
        region.title +
        '<br>' +
        region.theme +
        '</div><p>' +
        [
          '交领、长衫与束带，青色檐瓦映着暖色灯火。',
          '木构与深檐环抱寺院，宽袖收在一道深色腰带之上。',
          '彩色檐下与衣裙明暗相衬，看看腰线上的系带。',
          '层檐上挑，金边披肩在日光里转动。',
          '红柱与斜襟，走到树旁看斗笠落下的影子。',
          '暖色石材层层收起，披纱与额饰相呼应。',
          '灰色叠塔与纹样围裙，让人想起层层山坡。',
        ][region.style] +
        '</p>' +
        primary('gardens', '选择其他殿堂'),
    )
  if (k === 'card') {
    if (!renderer) {
      document.querySelector('#content small').textContent = '请进入 3D 园区后制作园景卡片'
      return
    }
    const pic = document.createElement('canvas')
    pic.width = 920
    pic.height = 1200
    const ctx = pic.getContext('2d')
    renderer.render(scene, camera)
    ctx.fillStyle = '#f6f3ec'
    ctx.fillRect(0, 0, 920, 1200)
    const width = Math.min(canvas.width, canvas.height * 1.1)
    ctx.drawImage(canvas, (canvas.width - width) / 2, 0, width, canvas.height, 42, 42, 836, 760)
    ctx.fillStyle = '#26483c'
    ctx.font = '600 52px "Songti SC",serif'
    ctx.fillText(region.title, 64, 912)
    ctx.font = '36px "Songti SC",serif'
    const note = content.querySelector('textarea').value.trim() || '愿你所念皆安，所行皆顺。'
    const chars = [...note]
    for (let i = 0; i < chars.length; i += 20)
      ctx.fillText(chars.slice(i, i + 20).join(''), 64, 993 + (56 * i) / 20, 790)
    ctx.fillStyle = '#77623b'
    ctx.font = '26px system-ui'
    ctx.fillText(
      '问玄·十方   /   ' + region.city + '    ' + new Date().toLocaleDateString('zh-CN'),
      64,
      1130,
    )
    const a = document.createElement('a')
    a.download = region.title + '-祈福寄语.png'
    a.href = pic.toDataURL()
    a.click()
    return
  }
  if (k === 'dailyShare') {
    const index = lines[n] ? n : today() % lines.length
    const card = drawSlipCard(index, region.title)
    card.id = 'dailyCard'
    const href =
      location.protocol === 'file:'
        ? ''
        : new URL((host ? '/yunxiu/' : './') + '?site=' + site + '&slip=' + index, location.href).href
    panelView(
      '分享日签',
      '<div class="daily-slip"><div id="postcard"></div><div class="gift-nav">' +
        button('slipSave', '保存图片') +
        (href ? button('copyInvitation', '复制链接') : '') +
        (href && navigator.share ? button('slipShare:' + index, '分享') : '') +
        '</div>' +
        (href ? '<textarea id="invitation" rows="2" readonly>' + esc(href) + '</textarea>' : '') +
        '</div>',
    )
    $('#postcard').append(card)
    return
  }
  if (k === 'slipSave') {
    const file = document.createElement('a')
    file.href = $('#dailyCard').toDataURL('image/png')
    file.download = '问玄·十方-日签.png'
    file.click()
    return
  }
  if (k === 'slipShare')
    return navigator
      .share({ title: '问玄·十方 · 日签', text: lines[n][0], url: $('#invitation').value })
      .catch((e) => {
        if (e.name !== 'AbortError') toast('可复制链接分享')
      })
  if (k === 'saveSlip') {
    remember('日签 · ' + lines[lines[n] ? n : today() % lines.length][0])
    return guest ? toast('已存入本机') : logbook()
  }
  if (k === 'draw') {
    const index = lines[n] ? n : today() % lines.length
    const line = lines[index]
    return panelView(
      val === undefined ? '今日一签' : '一签相赠',
      '<div class="daily-slip"><div class="slip-verse">' +
        icon('draw') +
        '<blockquote>' +
        line[0] +
        '</blockquote></div><p>' +
        line[1] +
        '</p>' +
        primary(slipAction(index, places), '循签前往') +
        '<div class="rite-grid">' +
        button('saveSlip:' + index, '收入祈愿簿') +
        button('dailyShare:' + index, '分享日签') +
        '</div>' +
        button('oracle', '摇签与掷筊') +
        '<small>静心一语，每天更新。</small></div>',
    )
  }
  if (k === 'ritual')
    return panelView(
      '静心',
      '<div class="grid">' +
        [
          ['draw', '今日签'],
          ['library', '祈福堂'],
          ['voices', '选择礼佛对象'],
          ['greet', '合掌'],
          ['bow', '礼拜'],
          ['wave', '招手'],
          ['wood', '木鱼'],
          ['bead', '念珠'],
          ['meditate', '静坐'],
          ['go:10', '绕塔'],
          ['counter', '定数练习'],
        ]
          .map(([a, t]) => button(a, t))
          .join('') +
        '</div><small>木鱼 ' +
        (local.counts.wood || 0) +
        ' 下　念珠 ' +
        (local.counts.bead || 0) +
        ' 颗</small>',
    )
  if (['greet', 'bow', 'wood', 'bead', 'wave'].includes(k)) {
    journal.record(k)
    if (k === 'wood' || k === 'bead') {
      animate(k, 400)
      sound(k)
      if (!panel.open) return
      const total = local.counts[k]
      return panelView(
        k === 'wood' ? '敲木鱼' : '拨念珠',
        '<div class="note passage">' +
          total +
          '<br><small>本轮 ' +
          (((total - 1) % 108) + 1) +
          ' / 108</small></div>' +
          primary(k, k === 'wood' ? '再敲一下' : '再拨一颗') +
          button('ritual', '其他动作'),
      )
    }
    close()
    if (k === 'bow' || k === 'greet') {
      const p = activeHall || places[0]
      me.yaw = Math.atan2(p.x - me.x, p.z - me.z)
    }
    animate(k, k === 'wave' ? 2100 : 1850)
    return
  }
  if (k === 'meditate')
    return panelView(
      '静坐',
      '<p>跟随呼吸，随时可以结束。</p><div class="grid">' +
        [1, 5, 10, 20, 30, 0].map((i) => button('time:' + i, i ? i + ' 分钟' : '不限时')).join('') +
        '</div>',
    )
  if (k === 'time') {
    close()
    calmSince = Date.now()
    lastSecond = -1
    calmLength = n * 60
    me.seat = null
    for (const h of halls) {
      if (Math.hypot(h.x - me.x, h.z - me.z) > 3.4) continue
      const seats = [0, -1, 1].map((offset, i) => ({ slot: h.id * 3 + i, offset }))
      const seat = seats.find((s) => ![...others.values()].some(({ p }) => p.seat === s.slot))
      if (!seat) {
        calmSince = 0
        toast('本殿坐垫已满')
        return
      }
      me.seat = seat.slot
      const facing = Math.atan2(-h.x, -h.z),
        scale = h.id === 0 ? 1.14 : 0.87
      me.x = h.x + scale * (1.4 * Math.sin(facing) + seat.offset * 1.13 * Math.cos(facing))
      me.z = h.z + scale * (1.4 * Math.cos(facing) - seat.offset * 1.13 * Math.sin(facing))
      me.yaw = facing + Math.PI
      break
    }
    animate('sit', Infinity)
    sound('bowl')
    document.body.classList.add('resting')
    $('#calm').hidden = false
    return
  }
  if (k === 'stop') {
    if (calmSince && Date.now() - calmSince >= 3000) journal.record('sit')
    remember('静坐 ' + Math.floor((Date.now() - calmSince) / 1000) + ' 秒')
    calmSince = 0
    me.seat = null
    me.pose = 'idle'
    sendMove()
    poseUntil = 0
    document.body.classList.remove('resting')
    $('#calm').hidden = true
    sound('bowl')
    return
  }
  if (k === 'wish')
    return panelView('祈愿', wishMenu(halls, host?.payments ? offeringProducts : null, activeHall?.id ?? 0, catalogMode))
  return extras(command)
}
const journal = practiceJournal({
  local,
  save,
  saveSoon,
  remote: !!host && !guest && location.protocol !== 'file:' && !office,
  api,
  current: () => ({ site, zone: (region ?? gardens[firstRegion]).zone }),
  changed(gear) {
    earnedLook = gear
    changeModel()
    sendMove()
  },
  button,
  toast,
})
const chant = chantPlayer({
  location: () => ({ site, zone: region.zone }),
  api,
  online: !!host && !guest && !office && location.protocol !== 'file:',
  ambient: () => audio,
  volume: () => (local.volume * (local.chantVolume ?? 75)) / 10000,
  view: panelView,
  button,
  record: journal.record,
})
const prayer = prayerDialog({ view: panelView, site: () => site })
const extras = pages({
  startOracle(complete, repeat) {
    oracle = mountOracle(content.querySelector('.oracle'), local, complete)
    if (repeat) oracle.draw(true)
  },
  view: panelView,
  button,
  primary,
  go: act,
  state: () => ({ site, region, stats, catalogMode }),
  remember,
  save,
  restore: (snapshot) => {
    Object.assign(local, snapshot)
    save()
    updateLights()
    changeModel()
    sendMove()
  },
  net,
  refreshLights,
  setGardenBenefits,
  wishList,
  recordPractice: journal.record,
  refreshDisplays,
  announce(item) {
    if (location.protocol !== 'file:')
      api('refreshOffering', site, { orderNo: item.orderNo }).catch(() => toast('记录已更新，同游陈列稍后刷新'))
  },
  visitOffering(item) {
    if (panel.open) panel.close()
    if (item.site !== site) enter(item.site)
    if (item.category === 'lantern') return locateLight(item.orderNo, item.site)
    const p = places[item.category === 'incense' ? 15 : item.category === 'bell' ? 6 : item.hall]
    if (!renderer) return act('place:' + p.id)
    if (item.category === 'bell' && quickPlace === p) world.ring(local.still)
    if (decorations.some((o) => o.orderNo === item.orderNo)) {
      world.offerings([item, ...decorations.filter((o) => o.orderNo !== item.orderNo)])
    }
    const fromHere = activeHall === p || (quickPlace === p && !route.length)
    if (fromHere) {
      animate(item.category === 'incense' ? 'incense' : 'greet', 1650)
      world.focusOffering(item.orderNo)
      toast(p.title + ' · ' + item.title)
    } else {
      walk(p)
      if (dest) dest = { ...p, offeringKey: item.orderNo, offeringTitle: item.title }
    }
  },
  locateLight,
  sound,
  local,
})
document.addEventListener('click', (e) => {
  const control = e.target.closest('[data-act]')
  if (practising && !e.target.closest('#dailyActions') && control?.dataset.act !== 'practice') {
    practising = false
    $('#dailyActions').hidden = true
    $('#dock [data-act=practice]')?.setAttribute('aria-expanded', 'false')
  }
  if (control?.closest('[data-library]')) libraryReturn = control.dataset.act
  if (control) act(control.dataset.act)
  if (e.target === panel && !(host && office)) panel.close()
})
bar()
resize()
const initialPath = '/' + entryRoute
enter(requestedSite)
if (!office && !guest) journal.sync().catch(() => {})
if (office && host) panel.addEventListener('cancel', (event) => event.preventDefault())
if (params.get('view') === 'wish' && !office) {
  const intent = site === requestedSite && host?.payments && resumePrayer(params.get('resume'), halls)
  act(intent || 'wish')
} else if (params.has('slip') && !office && lines[Number(params.get('slip'))])
  act('draw:' + Number(params.get('slip')))
else if (params.get('view') === 'oracle' && !office) act('oracle')
else if (params.get('view') === 'listen' && !office) act('listen')
else if (params.get('view') === 'self' && !office) act('self')
else if (params.get('view') === 'voices' && !office) act('voices')
else if (params.get('view') === 'halls' && !office && renderer) {
  const chosen = regionalHalls[region.area??region.style].find(
    (entry) => entry.site === site && entry.study === params.get('study'),
  )
  act(chosen ? 'study:' + chosen.study : 'sanctuary')
} else if (params.has('hall') && !office && site === requestedSite && halls[Number(params.get('hall'))]&&!halls[Number(params.get('hall'))].hidden)
  walk(halls[Number(params.get('hall'))])
else if (['history', 'bronzes'].includes(params.get('view')) && !office) act('collection')
else if (initialPath === '/studio') act('studio')
else if (!office && params.has('tablet')) act('giftVisit:' + params.get('tablet'))
else if (!office && params.get('view') === 'receipts')
  act(params.has('order') ? 'giftReceipt:' + params.get('order') : 'giftHistory')
else if (!office && params.get('view') === 'offerings') act('gift')
else if (params.has('shared')) act('shared:' + params.get('shared'))
else if (initialPath === '/reading' && !guest) act('library')
else if (params.has('go') && site === requestedSite && places.some((p) => p.kind === params.get('go')))
  walk(places.find((p) => p.kind === params.get('go')))
if (!office && renderer)
  setInterval(() => {
    if (!document.hidden && ws?.readyState === 1) ws.send(JSON.stringify({ kind: 'weather' }))
  }, 15 * 60000)
if (host?.payments?.hall && !office) {
  setInterval(syncDisplays, 30000)
  document.addEventListener('visibilitychange', syncDisplays)
  document.addEventListener('visibilitychange', refreshOwn)
  setInterval(() => {
    if (privateItems.length || reminders.length || Object.keys(ownedLook).length) refreshOwn()
  }, 60000)
}
setInterval(() => {
  if (decorations.some((o) => o.expires * 1000 <= Date.now())) {
    decorations = decorations.filter((o) => o.expires * 1000 > Date.now())
    quickCount = -1
    world?.offerings(decorations)
    updateLights()
  }
  if (offline && stats.hallLamps?.some((l) => l.expires <= Date.now())) {
    const remain = stats.hallLamps.filter((l) => l.expires > Date.now())
    stats.lights -= stats.hallLamps.length - remain.length
    stats.hallLamps = remain
    refreshRites()
    if (location.protocol === 'file:') {
      local.offlineWorlds[site] = stats
      save()
    }
  }
  clock()
  if (seenLights.some((e) => e.expires <= Date.now())) updateLights()
}, 15000)
$('#loading').remove()
requestAnimationFrame(frame)
