export type Cue = 'coins' | 'bamboo' | 'shuffle' | 'turn'
let context: AudioContext | undefined
let enabled = true
const key = 'askxuan.casting.sound'
try { enabled = sessionStorage.getItem(key) !== 'off' } catch { /* Session storage may be restricted. */ }

export function soundEnabled() { return enabled }
export function setSound(next: boolean) {
  enabled = next
  try { sessionStorage.setItem(key, next ? 'on' : 'off') } catch { /* Keep the in-memory preference. */ }
  if (next) unlockSound()
  else if (context) {
    const previous = context
    context = undefined
    void previous.close().catch(() => {})
  }
}

// Unlock from the initiating tap, not from a later motion event.
export function unlockSound() {
  if (!enabled) return
  try {
    const Audio = window.AudioContext || (window as Window & {webkitAudioContext?: typeof AudioContext}).webkitAudioContext
    if (!Audio) return
    context ??= new Audio()
    if (context.state !== 'running') void context.resume().catch(() => {})
  } catch {
    // Some mobile webviews expose an AudioContext that cannot be opened.
    context = undefined
  }
}

function strike(ctx: AudioContext, start: number, pitch: number, decay: number, level: number) {
  const tone = ctx.createOscillator()
  const envelope = ctx.createGain()
  tone.frequency.value = pitch
  envelope.gain.setValueAtTime(0,start)
  envelope.gain.linearRampToValueAtTime(level,start+0.002)
  envelope.gain.exponentialRampToValueAtTime(0.0001,start+decay)
  tone.connect(envelope).connect(ctx.destination)
  tone.start(start)
  tone.stop(start+decay+0.005)
}

function brush(ctx: AudioContext, start: number, seconds: number, pitch: number, level: number) {
  const noise = ctx.createBuffer(1,Math.ceil(ctx.sampleRate*seconds),ctx.sampleRate)
  const data = noise.getChannelData(0)
  for (let i=0;i<data.length;i++) data[i] = Math.random()*2-1
  const paper = ctx.createBufferSource()
  const filter = ctx.createBiquadFilter()
  const envelope = ctx.createGain()
  paper.buffer = noise
  filter.type = 'bandpass'
  filter.frequency.setValueAtTime(pitch,start)
  filter.frequency.exponentialRampToValueAtTime(pitch*0.46,start+seconds)
  envelope.gain.setValueAtTime(0,start)
  envelope.gain.linearRampToValueAtTime(level,start+seconds*0.16)
  envelope.gain.exponentialRampToValueAtTime(0.0001,start+seconds)
  paper.connect(filter).connect(envelope).connect(ctx.destination)
  paper.start(start)
}

export function playCue(cue: Cue, volume = 1) {
  const ctx = context
  if (!enabled || !ctx || ctx.state === 'closed' || !volume) return
  const now = ctx.currentTime
  if (cue === 'coins') {
    // Three slightly detuned impacts land in the same order as the coins.
    for (const [i,pitch] of [1370,1630,1490].entries()) {
      const hit = now + 0.18 + i*0.03
      strike(ctx,hit,pitch,0.23,0.075*volume)
      strike(ctx,hit,pitch*2.37,0.09,0.04*volume)
      strike(ctx,hit+0.052,pitch*0.97,0.11,0.026*volume)
    }
  } else if (cue === 'bamboo') {
    for (const [i,pitch] of [665,910,730,1030,705,867,489].entries()) {
      const hit = now + [0,0.038,0.085,0.142,0.21,0.25,0.412][i]
      strike(ctx,hit,pitch,0.086,0.15*volume)
      brush(ctx,hit,0.047,pitch*2.5,0.2*volume)
    }
  } else if (cue === 'shuffle') {
    for (let i=0;i<9;i++) brush(ctx,now+i*0.037,0.095,2450+i*180,0.26*volume)
    strike(ctx,now+0.39,318,0.092,0.1*volume)
  } else {
    brush(ctx,now,0.16,3500,0.28*volume)
    strike(ctx,now+0.13,395,0.075,0.08*volume)
  }
}
