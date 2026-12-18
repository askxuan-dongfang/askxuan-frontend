import { lineMs, liturgy } from './chant.js'

export function chantPlayer({ location, api, online, audio, enableAudio, volume, view, button, record }) {
  const $ = (s) => document.querySelector(s)
  let active = false,
    builtIn = false,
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
  }
  function load(site, line) {
    if (!online || builtIn) return
    const key = (site === 22 ? 'pray' : 'read') + line
    if (!tracks.has(key))
      tracks.set(
        key,
        api('chant', site, { line })
          .then(async (result) => {
            if (!result.audio) {
              builtIn = true
              return
            }
            const bytes = Uint8Array.from(atob(result.audio), (c) => c.charCodeAt(0))
            return audio()?.decodeAudioData(bytes.buffer)
          })
          .catch(() => {
            tracks.delete(key)
          }),
      )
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
        '每逢整点，同步诵读五分钟。节日当地晚八点共诵二十分钟。</p>' +
        (active
          ? button('stopChant', '结束聆听') + button('close', '边走边听', 'primary')
          : button('listenNow', '开始聆听', 'primary') + button('close', '稍后')) +
        '</section>',
    )
  }
  function play() {
    if (!audio()) enableAudio()
    if (!audio()) return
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
