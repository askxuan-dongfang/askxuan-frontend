import { lineMs, liturgy } from './chant.js'

export function chantPlayer({ location, api, online, ambient, volume, view, button, record }) {
  let player
  const audio = () => player || ambient()
  const $ = (s) => document.querySelector(s)
  let active = false,
    spoken,
    source,
    timer,
    drift = 0,
    current,
    heard = 0
  const tracks = new Map()
  const time = () => Date.now() + drift
  const schedule = () => liturgy(location().site, location().zone, time())
  function stopSound() {
    if (source) {
      source.stop()
      source.disconnect()
      source = undefined
    }
    if (spoken) {
      window.speechSynthesis?.cancel()
      spoken = undefined
    }
  }
  function stop() {
    clearTimeout(timer)
    active = false
    stopSound()
    $('#chantStrip').hidden = true
    if (player) {
      player.close()
      player = undefined
    }
  }
  async function clip(key, site, line, context) {
    const res = await fetch('./recitation/' + key + '.mp3', { credentials: 'omit' }).catch(() => null)
    if (res?.ok) return context.decodeAudioData(await res.arrayBuffer())
    if (!online) return
    const result = await api('chant', site, { line })
    if (!result.audio) return
    const bytes = Uint8Array.from(atob(result.audio), (c) => c.charCodeAt(0))
    return context.decodeAudioData(bytes.buffer)
  }
  function load(site, line) {
    if (window.location.protocol === 'file:') return
    const key = (site === 22 ? 'prayer-' : 'heart-') + line
    if (!tracks.has(key)) {
      tracks.set(
        key,
        clip(key, site, line, audio()).catch(() => {
          tracks.delete(key)
        }),
      )
    }
    return tracks.get(key)
  }
  function speak(text, context) {
    const voice = window.speechSynthesis?.getVoices().find((v) => v.localService && v.lang.startsWith('zh'))
    if (!voice || !volume()) return false
    spoken = new SpeechSynthesisUtterance(text)
    spoken.voice = voice
    spoken.lang = voice.lang
    spoken.rate = 0.8
    spoken.volume = volume()
    if (context.state === 'running') speechSynthesis.speak(spoken)
    return true
  }
  function pulse(context) {
    const gain = context.createGain(),
      now = context.currentTime
    gain.gain.setValueAtTime(0, now)
    gain.gain.linearRampToValueAtTime(volume() * 0.065, now + 0.01)
    gain.gain.exponentialRampToValueAtTime(0.0001, now + 1.7)
    gain.connect(context.destination)
    for (const f of [309, 621.3, 928]) {
      const node = context.createOscillator()
      node.frequency.value = f
      node.connect(gain)
      node.start(now)
      node.stop(now + 1.72)
    }
  }
  function paint(line, status) {
    for (const node of document.querySelectorAll('[data-verse]')) node.textContent = line
    for (const node of document.querySelectorAll('[data-listening]')) node.textContent = status
  }
  function tick() {
    clearTimeout(timer)
    stopSound()
    if (!active || !audio() || document.hidden) return
    const { site } = location()
    const p = schedule()
    current = p.start + Math.floor((time() - p.start) / lineMs) * lineMs
    const anchor = current,
      context = audio()
    const text = p.lines[p.index]
    const state = p.active ? p.occasion : '随堂诵读'
    paint(text, state)
    if (p.offset < 500) pulse(context)
    if (++heard === 2) record('recite')
    Promise.resolve(load(site, p.index)).then((buffer) => {
      if (!active || current !== anchor || document.hidden || audio() !== context) return
      const offset = (time() - anchor) / 1000
      if (buffer) {
        if (offset < 0 || offset >= buffer.duration) return
        const gain = context.createGain()
        gain.gain.value = volume()
        source = context.createBufferSource()
        source.buffer = buffer
        source.connect(gain).connect(context.destination)
        source.start(0, offset)
        paint(text, p.active ? p.occasion + ' · ' + p.title : p.title + ' · 诵读中')
      } else if (offset < 0.6 && !speak(text, context)) paint(text, state + ' · 默诵')
    })
    load(site, (p.index + 1) % p.lines.length)
    timer = setTimeout(tick, Math.max(30, lineMs - p.offset + 8))
  }
  function open(hall = '') {
    const p = schedule()
    view(
      p.title,
      '<section class="rite-register listen-room"><small data-listening>' +
        (p.active ? p.occasion : '随堂诵读') +
        '</small>' +
        '<p class="verse-lead" data-verse>' +
        p.lines[p.index] +
        '</p><p>' +
        (hall ? hall + ' · ' : '') +
        '每逢整点，同步诵读五分钟。节日当地晚八点共诵二十分钟。</p><div class="listening-actions">' +
        (active
          ? button('stopChant', '结束聆听') + button('close', '边走边听', 'primary')
          : button('close', '稍后') + button('listenNow', '开始聆听', 'primary')) +
        '</div></section>',
    )
  }
  function play() {
    if (!audio()) player = new AudioContext()
    if (audio().state === 'suspended') audio().resume()
    active = true
    heard = 0
    $('#panel').close()
    $('#chantStrip').hidden = false
    tick()
  }
  function synchronize(now) {
    if (!Number.isFinite(now)) return
    drift = now - Date.now()
    if (active) tick()
  }
  document.addEventListener('visibilitychange', () => {
    if (active) tick()
  })
  window.addEventListener('pagehide', stop)
  return { open, play, stop, synchronize, schedule, isPlaying: () => active }
}
