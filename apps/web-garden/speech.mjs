import { fork } from 'node:child_process'
import { fileURLToPath } from 'node:url'

export function samplesOf(recording) {
  if (typeof recording !== 'string' || recording.length > 1963000) throw new RangeError('请说一段 45 秒内的心愿。')
  const wave = Buffer.from(recording, 'base64')
  if (
    wave.length < 8044 ||
    wave.length > 1472044 ||
    wave.length % 2 ||
    wave.toString('ascii', 0, 4) !== 'RIFF' ||
    wave.toString('ascii', 8, 16) !== 'WAVEfmt ' ||
    wave.readUInt32LE(16) !== 16 ||
    wave.readUInt16LE(20) !== 1 ||
    wave.readUInt16LE(22) !== 1 ||
    wave.readUInt32LE(24) !== 16000 ||
    wave.readUInt16LE(34) !== 16 ||
    wave.toString('ascii', 36, 40) !== 'data' ||
    wave.readUInt32LE(40) !== wave.length - 44
  )
    throw new RangeError('请重新录一段清晰的语音。')
  const samples = new Float32Array((wave.length - 44) / 2)
  let power = 0
  for (let i = 0; i < samples.length; i++) {
    samples[i] = wave.readInt16LE(i * 2 + 44) / 32768
    power += samples[i] ** 2
  }
  if (power / samples.length < 0.000009) throw new RangeError('没有听到声音，请靠近麦克风再说一次。')
  return samples
}

// The native speech library runs outside the real-time room server and cannot see platform credentials.
export function templeSpeech(directory) {
  let id = 0,
    available = false
  const waiting = new Map()
  const worker = fork(fileURLToPath(new URL('./speech-worker.cjs', import.meta.url)), [], {
    cwd: directory,
    env: { LANG: 'C.UTF-8' },
    execArgv: [],
    serialization: 'advanced',
    stdio: ['ignore', 'ignore', 'ignore', 'ipc'],
  })
  worker.on('message', (packet) => {
    if (packet.ready) available = true
    else waiting.get(packet.id)?.(packet.value)
  })
  function offline() {
    available = false
    for (const done of waiting.values()) done(null)
  }
  worker.on('error', offline)
  worker.on('exit', offline)
  function run(request, signal) {
    signal.throwIfAborted()
    if (!available || waiting.size >= 5) return Promise.resolve(null)
    return new Promise((resolve) => {
      const key = ++id
      const done = (value) => {
        waiting.delete(key)
        clearTimeout(timer)
        signal.removeEventListener('abort', cancel)
        resolve(value)
      }
      const cancel = () => done(null)
      const timer = setTimeout(cancel, request.kind === 'recognize' ? 9500 : 23000)
      signal.addEventListener('abort', cancel, { once: true })
      waiting.set(key, done)
      worker.send({ ...request, id: key }, (err) => {
        if (err) cancel()
      })
    })
  }
  return {
    get ready() {
      return available
    },
    close() {
      worker.kill()
    },
    recognize: (audio, signal) => run({ kind: 'recognize', samples: samplesOf(audio) }, signal),
    synthesize: (text, role, voice, signal) =>
      run(
        {
          kind: 'synthesize',
          text: text.replace(/[*#_`~<>]/g, '').trim(),
          sid: voice ? Number(voice) : role.speaker,
          speed: Math.min(1.1, role.rate + 0.085),
        },
        signal,
      ),
  }
}

export async function spokenReply(speech, identity, input, role, config, signal) {
  const text = await speech.recognize(input.audio, signal)
  signal.throwIfAborted()
  if (text === null) throw new RangeError('语音正忙，请稍后再试。')
  if (!text) throw new RangeError('没有听清，请再说一次。')
  const result = await identity.ask({ site: role.site, hall: role.hall, text, turns: input.turns }, config)
  signal.throwIfAborted()
  const audio = result.text.length <= 120 ? await speech.synthesize(result.text, role, config.voice, signal) : null
  signal.throwIfAborted()
  return { ...result, heard: text, ...(audio ? { audio, mime: 'audio/wav' } : {}) }
}
