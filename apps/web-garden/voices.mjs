import { narrate, localDictation, transcribe } from './mac-voice.mjs'
import { figureFor, roleMessage } from './figures.js'
import { gardens } from './guide.js'

export function createVoices(env = process.env) {
  const services = {}
  for (const [kind, path] of [
    ['chat', 'chat/completions'],
    ['audioModel', 'chat/completions'],
    ['stt', 'audio/transcriptions'],
    ['tts', 'audio/speech'],
  ]) {
    const prefix = 'GARDEN_' + (kind === 'audioModel' ? 'AUDIO' : kind.toUpperCase())
    const base = env[prefix + '_BASE_URL'] || env.GARDEN_AI_BASE_URL
    if (!base) continue
    const url = new URL(base.replace(/\/+$/, '') + '/' + path)
    if (
      url.protocol !== 'https:' &&
      !(url.protocol === 'http:' && ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname))
    )
      throw Error('模型服务仅支持 HTTPS 或本机地址')
    if (url.username || url.password || url.search || url.hash) throw Error('模型地址仅填写服务根路径')
    services[kind] = { url, token: env[prefix + '_KEY'] || env.GARDEN_AI_KEY }
  }
  if (!services.audioModel && services.chat) services.audioModel = services.chat
  const endpoints = Object.fromEntries(Object.entries(services).map(([k, v]) => [k, v.url.host]))
  return {
    endpoints,
    mac: process.platform === 'darwin',
    localDictation,
    async reply(input, config, signal) {
      const { site, hall } = input,
        role = figureFor(site, hall)
      const kind = { ask: 'chat', listen: 'stt', speak: 'tts', talk: 'audioModel' }[input.action]
      const service = services[kind]
      if (!config.enabled) throw Error('此处暂未开放回应。')
      if (kind === 'tts' && process.platform === 'darwin' && (!config.tts || config.tts === 'macos')) {
        if (typeof input.text !== 'string' || !input.text.trim() || input.text.length > 1800)
          throw Error('内容超出语音长度')
        return narrate(input.text, role, config.voice, signal)
      }
      if (kind === 'stt' && localDictation && (!config.stt || config.stt === 'macos')) {
        if (typeof input.audio !== 'string' || input.audio.length > 3600000) throw Error('录音过长')
        return transcribe(Buffer.from(input.audio, 'base64'), signal)
      }
      if (!service || !config[kind]) throw Error('尚未接通这项服务，请使用其他输入或播放方式。')
      const headers = {}
      if (service?.token) headers.Authorization = 'Bearer ' + service.token
      let body
      if (kind === 'stt') {
        const format = String(input.format || '').split(';')[0]
        const ext = {
          'audio/mpeg': 'mp3',
          'audio/webm': 'webm',
          'audio/mp4': 'mp4',
          'audio/wav': 'wav',
          'audio/ogg': 'ogg',
        }[format]
        if (!ext || typeof input.audio !== 'string' || input.audio.length > 6 * 1024 * 1024)
          throw Error('请使用支持的录音格式，时长不超过 45 秒。')
        const raw = Buffer.from(input.audio, 'base64')
        if (raw.length < 100) throw Error('录音太短，请再试一次。')
        body = new FormData()
        body.append('model', config.stt)
        body.append('file', new Blob([raw], { type: format }), 'voice.' + ext)
        body.append('response_format', 'json')
      } else {
        const content = input.text
        if (kind === 'audioModel' && input.audio) {
          if (typeof input.audio !== 'string' || input.audio.length > 3600000 || !config.audioVoice)
            throw new RangeError('请检查语音长度或音色设置。')
          const raw = Buffer.from(input.audio, 'base64')
          if (
            raw.length < 100 ||
            raw.toString('ascii', 0, 4) !== 'RIFF' ||
            raw.toString('ascii', 8, 12) !== 'WAVE'
          )
            throw new RangeError('需要可用的 WAV 录音。')
        } else if (
          typeof content !== 'string' ||
          !content.trim() ||
          content.length > (kind === 'tts' ? 1800 : 800)
        )
          throw Error('请检查本次发送的文字。')
        headers['Content-Type'] = 'application/json'
        if (kind === 'tts') {
          if (!config.voice) throw Error('后台尚未配置合成音色。')
          body = JSON.stringify({ model: config.tts, voice: config.voice, input: content, response_format: 'mp3' })
        } else {
          const turns = (Array.isArray(input.turns) ? input.turns : []).slice(-8)
          const messages = [
            {
              role: 'system',
              content:
                roleMessage +
                ' 所在山院为' +
                gardens[site].title +
                '，地点为' +
                role.place +
                '。角色名称为' +
                config.name +
                '。' +
                role.guide +
                ' ' +
                config.prompt +
                ' 直接回答访客的问题。只说一到三句能读出来的日常话，尽量在八十个字以内。不要自称神灵，不提角色名，不说自己可以保佑、守护或改变结果。若访客索要祝福语，就直接给出祝福语。',
            },
          ]
          for (const turn of turns)
            if (['user', 'assistant'].includes(turn?.role) && typeof turn.content === 'string')
              messages.push({ role: turn.role, content: turn.content.slice(0, 1200) })
          if (kind === 'audioModel') {
            if (!config.audioVoice) throw new RangeError('请先配置语音模型的音色。')
            messages.push({
              role: 'user',
              content: input.audio
                ? [{ type: 'input_audio', input_audio: { data: input.audio, format: 'wav' } }]
                : content.trim(),
            })
            body = JSON.stringify({
              model: config.audioModel,
              messages,
              modalities: ['text', 'audio'],
              audio: { format: 'wav', voice: config.audioVoice },
              stream: false,
            })
          } else {
            messages.push({ role: 'user', content: content.trim() })
            body = JSON.stringify({ model: config.chat, messages, stream: false })
          }
        }
      }
      const response = await fetch(service.url, {
        method: 'POST',
        redirect: 'error',
        headers,
        body,
        signal: AbortSignal.any([signal, AbortSignal.timeout(45000)]),
      })
      if (!response.ok) {
        await response.body?.cancel()
        throw Error('服务未完成本次请求，请检查模型设置或稍后重试。')
      }
      if (kind === 'tts') {
        if (!response.headers.get('content-type')?.startsWith('audio/')) throw Error('语音服务未返回音频。')
        return { audio: Buffer.from(await response.arrayBuffer()).toString('base64') }
      }
      const data = await response.json()
      if (kind === 'audioModel') {
        const message = data.choices?.[0]?.message
        if (!message?.audio?.data) throw Error('服务没有返回语音')
        return {
          audio: message.audio.data,
          mime: 'audio/wav',
          text: message.audio.transcript || message.content || '',
        }
      }
      const text = kind === 'stt' ? data.text : data.choices?.[0]?.message?.content
      if (typeof text !== 'string' || !text.trim())
        throw Error(kind === 'stt' ? '没有听清，请重新说一次。' : '模型没有返回文字，请稍后再试。')
      return { text: text.trim().slice(0, kind === 'stt' ? 800 : 1800) }
    },
  }
}
