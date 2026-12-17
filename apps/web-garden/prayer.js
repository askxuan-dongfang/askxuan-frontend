import { figureFor } from './figures.js'
import { api } from './pages.js'
const $ = (s) => document.querySelector(s)
const demoReplies = [
  '先慢慢呼一口气。把今天能做到的那件小事说给自己听，别急着一次解决所有事。',
  '牵挂一个人时，可以在今天发一句问候。你愿意把这份温柔，也留一点给自己吗？',
  '先把困惑拆成一个小问题。给自己十分钟，只做第一步。',
  '山路再长，也是一步一步走过来的。此刻，哪一步最容易迈出去？',
  '想念是相处过的痕迹。如果愿意，可以记下一件你们一起经历的小事。',
  '慢一点做决定。把眼前需要的和以后想要的分开写下来，先照顾日常。',
  '从一件你愿意尝试的小事开始。第一步不需要完美。',
  '给今天的一份善意留个位置。也许是一顿饭，或者一次耐心的倾听。',
  '试着把已经知道的和仍然担心的分成两列。先看清事实，再想下一步。',
  '让肩膀放松，留意身旁的声音。你也可以选择安静地坐一会儿。',
  '寻找一点能让自己微笑的小事吧。你的烦恼也值得好好被倾听。',
  '有些话夜里很难说出口。先照顾好此刻的自己，允许明天再想。',
]
// WebM and MP4 are decoded in the user's browser. Native transcription expects mono 16 kHz PCM.
export async function voiceWave(data) {
  const rate = 16000
  const converter = new OfflineAudioContext(1, rate, rate)
  const audio = await converter.decodeAudioData(await data.arrayBuffer())
  if (audio.duration > 46) throw Error('请使用 45 秒内的语音')
  const samples = audio.getChannelData(0)
  const buf = new ArrayBuffer(44 + samples.length * 2),
    view = new DataView(buf)
  const put = (i, s) => [...s].forEach((ch, j) => view.setUint8(i + j, ch.charCodeAt(0)))
  put(0, 'RIFF')
  view.setUint32(4, buf.byteLength - 8, true)
  put(8, 'WAVEfmt ')
  view.setUint32(16, 16, true)
  view.setUint16(20, 1, true)
  view.setUint16(22, 1, true)
  view.setUint32(24, rate, true)
  view.setUint32(28, rate * 2, true)
  view.setUint16(32, 2, true)
  view.setUint16(34, 16, true)
  put(36, 'data')
  view.setUint32(40, buf.byteLength - 44, true)
  for (let i = 0; i < samples.length; i++)
    view.setInt16(i * 2 + 44, Math.max(-1, Math.min(1, samples[i])) * 32767, true)
  return new Blob([buf], { type: 'audio/wav' })
}
// Ignore isolated taps and stop at a natural pause, leaving a manual finish action.
export function speechBoundary() {
  let loud = 0,
    lastVoice = 0,
    heard = false
  return (level, elapsed) => {
    if (level > 0.018) {
      if (elapsed - lastVoice > 230) loud = 0
      lastVoice = elapsed
      if (++loud >= 3) heard = true
    }
    if (heard && (elapsed - lastVoice >= 1250 || elapsed >= 45000)) return 'finish'
    if (!heard && elapsed >= 9000) return 'silent'
    return 'listen'
  }
}

export function prayerDialog({ view, site }) {
  const panel = $('#panel')
  let endActive
  function dismiss() {
    endActive?.()
    endActive = undefined
  }
  panel.addEventListener('close', dismiss)
  window.addEventListener('pagehide', dismiss)
  document.addEventListener('visibilitychange', () => {
    if (document.hidden && endActive) {
      dismiss()
      panel.close()
    }
  })
  async function open(hall) {
    dismiss()
    const current = site(),
      person = figureFor(current, hall)
    const turns = []
    let active = true,
      recording,
      recognition,
      stream,
      timer,
      monitor,
      meter,
      player,
      synthesis,
      playback,
      source,
      lastReply
    let pending = new AbortController(),
      state = 'loading',
      continuous = false,
      again
    let settings = { enabled: true, name: person.name, endpoints: {} }
    view(
      '有求必应',
      '<div id="prayer"><div class="avatarSeal">' +
        person.name[0] +
        '</div>' +
        '<div class="speaker"><b id="voiceName">' +
        person.name +
        '</b><small>' +
        person.place +
        ' · ' +
        person.focus +
        '</small></div>' +
        '<div id="voiceMode">正在准备…</div></div>' +
        '<div id="thread" role="log" aria-live="polite"></div>' +
        '<div id="voiceMain"><button type="button" id="mic" disabled><svg viewBox="0 0 24 24" stroke="currentColor" stroke-width="1.55" fill="none" stroke-linecap="round"><rect x="8.5" y="2" width="7" height="13" rx="3.5"/><path d="M5 10a7 7 0 0 0 14 0M12 17v5m-4 0h8"/></svg><span>说出心愿</span></button></div>' +
        '<div id="speechState" role="status"></div>' +
        '<div class="voiceFoot"><button type="button" id="keyboardMode">打字</button><button type="button" id="readAgain" disabled>重听</button><button type="button" id="silence" disabled>停止</button></div>' +
        '<div id="typing" hidden><textarea id="spoken" maxlength="800" rows="2" placeholder="也可以写下来"></textarea><button id="sendVoice" type="button" class="primary">发送</button></div>' +
        '<label id="continuous" hidden><span>连续对话</span><input id="handsfree" type="checkbox"></label>' +
        '<div class="voiceFoot"><button type="button" id="clearTalk">清空这次对话</button><button id="useClip" type="button" hidden>导入短语音</button><input type="file" id="clip" accept="audio/wav,audio/webm,audio/mp4,audio/mpeg" hidden></div>' +
        '<small id="voicePrivacy"></small>',
    )
    const input = $('#spoken'),
      mic = $('#mic'),
      stop = $('#silence'),
      send = $('#sendVoice'),
      read = $('#readAgain'),
      thread = $('#thread'),
      status = $('#speechState')
    const toggle = $('#keyboardMode'),
      clip = $('#clip'),
      handsfree = $('#handsfree')
    function setState(next, note = '') {
      if (!active) return
      state = next
      const locked = ['waiting', 'thinking'].includes(next)
      const noMic = !settings.enabled || next === 'loading'
      mic.disabled = noMic || locked
      mic.classList.toggle('listening', next === 'listening')
      mic.dataset.stage = next
      mic.querySelector('span').textContent =
        next === 'listening'
          ? '说完了'
          : next === 'talking'
            ? '打断'
            : mic.classList.contains('sample')
              ? '试听示例'
              : '说出心愿'
      input.disabled = send.disabled = toggle.disabled = locked || noMic || next === 'listening'
      read.disabled = !lastReply || next !== 'idle'
      stop.disabled = !['waiting', 'listening', 'thinking', 'talking'].includes(next)
      $('#useClip').disabled = locked || noMic || next !== 'idle'
      status.textContent = note
    }
    function release() {
      clearTimeout(timer)
      clearInterval(monitor)
      meter?.close()
      meter = null
      stream?.getTracks().forEach((t) => t.stop())
      stream = null
    }
    function unlock() {
      if (!settings.templeVoice || !window.AudioContext) return
      playback ??= new AudioContext()
      if (playback.state === 'suspended') void playback.resume().catch(() => {})
    }
    function stopAudio() {
      if (source) {
        source.onended = null
        source.stop()
        source = null
      }
      if (synthesis) {
        synthesis.onend = synthesis.onerror = null
        window.speechSynthesis.cancel()
        synthesis = null
      }
      if (player) {
        player.onended = player.onerror = null
        player.pause()
        player.removeAttribute('src')
        player = null
      }
    }
    function cancel(note = '已停止') {
      pending.abort()
      pending = new AbortController()
      clearTimeout(again)
      if (recognition) {
        recognition.onend = recognition.onerror = recognition.onresult = null
        recognition.abort()
        recognition = null
      }
      if (recording) {
        recording.onstop = recording.onerror = null
        if (recording.state !== 'inactive') recording.stop()
        recording = null
      }
      continuous = false
      handsfree.checked = false
      release()
      stopAudio()
      setState('idle', note)
    }
    endActive = () => {
      active = false
      cancel()
      playback?.close()
      playback = null
      turns.length = 0
      lastReply = null
      input.value = ''
      thread.replaceChildren()
    }
    const run = (operation) => {
      const signal = pending.signal
      operation(signal).catch((e) => {
        if (signal.aborted || !active) return
        const message =
          e.name === 'NotAllowedError'
            ? state === 'talking'
              ? '请点重听播放。'
              : '未获麦克风许可，可以打字提问。'
            : e.message
        cancel(message || '未完成这次对话，请再试一次。')
      })
    }
    async function post(action, data, signal) {
      const host = window.frameElement?.wenxuan
      if (host) return host.request({ action, site: current, hall, ...data }, signal)
      const response = await fetch('./api', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        signal,
        body: JSON.stringify({ action, site: current, hall, ...data }),
      })
      const result = await response.json()
      signal.throwIfAborted()
      if (!response.ok) throw Error(result.error || '服务暂不可用')
      return result
    }
    function line(role, text) {
      const node = document.createElement('div')
      node.className = 'line ' + role
      node.textContent = text
      thread.append(node)
      thread.scrollTop = thread.scrollHeight
    }
    function ended() {
      stopAudio()
      setState('idle', '')
      if (continuous && handsfree.checked && active && !document.hidden && panel.open) {
        setState('waiting', '准备听下一句…')
        again = setTimeout(() => {
          if (active && continuous && !document.hidden) run(listen)
        }, 350)
      }
    }
    async function play(answer, signal) {
      stopAudio()
      if (!answer.audio && settings.tts) {
        setState('thinking', '正在准备语音…')
        Object.assign(answer, await post('speak', { text: answer.text }, signal))
      }
      signal.throwIfAborted()
      setState('talking', '正在回应 · 合成语音')
      if (answer.audio && playback?.state === 'running') {
        const wave = await playback.decodeAudioData(
          Uint8Array.from(atob(answer.audio), (c) => c.charCodeAt(0)).buffer,
        )
        signal.throwIfAborted()
        source = playback.createBufferSource()
        source.buffer = wave
        source.connect(playback.destination)
        source.onended = () => {
          source = null
          ended()
        }
        source.start()
      } else if (answer.audio) {
        player = new Audio(
          'data:' + (answer.mime === 'audio/wav' ? 'audio/wav' : 'audio/mpeg') + ';base64,' + answer.audio,
        )
        player.onended = ended
        player.onerror = () => cancel('未能播放，请点重听。')
        await player.play()
      } else if (window.speechSynthesis && answer.text) {
        synthesis = new SpeechSynthesisUtterance(answer.text)
        synthesis.lang = 'zh-CN'
        synthesis.pitch = person.pitch
        synthesis.rate = person.rate
        const voices = speechSynthesis.getVoices().filter((v) => v.lang.startsWith('zh') && v.localService)
        if (voices.length) synthesis.voice = voices[person.index % voices.length]
        synthesis.onend = ended
        synthesis.onerror = () => cancel('系统无法朗读，文字已保留。')
        speechSynthesis.speak(synthesis)
      } else cancel('此浏览器不支持朗读。')
    }
    async function ask(signal, { text, audio, format }, fromVoice) {
      stopAudio()
      setState('thinking', '正在回应…')
      const history = turns.slice(-8)
      let answer
      if (settings.nativeAudio || (settings.templeVoice && audio)) {
        answer = await post('talk', { text, audio, turns: history }, signal)
      } else {
        if (audio) text = (await post('listen', { audio, format }, signal)).text.trim()
        if (!text) throw Error('没听清，请再说一次。')
        answer = await post('ask', { text, turns: history }, signal)
      }
      signal.throwIfAborted()
      if (!fromVoice) input.value = ''
      line('user', fromVoice ? '我的心愿 · 语音' : text)
      if (text || answer.heard) turns.push({ role: 'user', content: text || answer.heard })
      delete answer.heard
      if (answer.text) turns.push({ role: 'assistant', content: answer.text })
      line('assistant', answer.text || '语音回答')
      lastReply = answer
      await play(answer, signal)
    }
    async function convert(blob, signal) {
      setState('thinking', '正在听你的心愿…')
      if (blob.size > 4.5 * 1024 * 1024) throw Error('请使用 45 秒以内的语音。')
      const file =
        settings.templeVoice || settings.offlineSTT || settings.nativeAudio ? await voiceWave(blob) : blob
      signal.throwIfAborted()
      const audio = await new Promise((resolve, reject) => {
        const reader = new FileReader()
        reader.onload = () => resolve(String(reader.result).split(',')[1])
        reader.onerror = () => reject(Error('无法读取录音。'))
        reader.readAsDataURL(file)
      })
      signal.throwIfAborted()
      await ask(signal, { audio, format: file.type }, true)
    }

    function finish() {
      if (recording?.state === 'recording') recording.stop()
      else recognition?.stop()
    }
    async function listen(signal) {
      if (!active || document.hidden || !panel.open) return
      clearTimeout(again)
      stopAudio()
      setState('waiting', '正在打开麦克风…')
      if (settings.templeVoice || settings.nativeAudio || settings.stt) {
        if (!navigator.mediaDevices?.getUserMedia || !window.MediaRecorder)
          throw Error('此浏览器不支持录音，可以切换到打字。')
        const captured = await navigator.mediaDevices.getUserMedia({
          audio: { echoCancellation: true, noiseSuppression: true },
        })
        if (signal.aborted || !active) {
          captured.getTracks().forEach((t) => t.stop())
          return
        }
        stream = captured
        const chunks = []
        const capture = new MediaRecorder(stream)
        recording = capture
        capture.ondataavailable = (e) => {
          if (e.data.size) chunks.push(e.data)
        }
        capture.onerror = () => cancel('录音失败，请再试一次。')
        capture.onstop = () => {
          recording = null
          release()
          if (active && !signal.aborted) run((s) => convert(new Blob(chunks, { type: capture.mimeType }), s))
        }
        capture.start()
        if (window.AudioContext) {
          meter = new AudioContext()
          const analyser = meter.createAnalyser()
          meter.createMediaStreamSource(stream).connect(analyser)
          analyser.fftSize = 1024
          const samples = new Float32Array(analyser.fftSize),
            decide = speechBoundary()
          const start = performance.now()
          monitor = setInterval(() => {
            if (!meter || meter.state !== 'running') return
            analyser.getFloatTimeDomainData(samples)
            let energy = 0
            for (const sample of samples) energy += sample * sample
            const step = decide(Math.sqrt(energy / samples.length), performance.now() - start)
            if (step === 'silent') cancel('没有听到说话，已关闭麦克风。')
            if (step === 'finish') finish()
          }, 75)
          if (meter.state === 'suspended') meter.resume().catch(() => {})
        }
      } else {
        const Recognition = window.SpeechRecognition || window.webkitSpeechRecognition
        if (!Recognition) throw Error('本机没有可用的语音识别，可以打字提问。')
        recognition = new Recognition()
        let text = ''
        recognition.lang = 'zh-CN'
        recognition.onresult = (e) => {
          text = Array.from(e.results)
            .map((r) => r[0].transcript)
            .join('')
            .trim()
            .slice(0, 800)
        }
        recognition.onerror = () => cancel('没有听清，检查权限后再试一次。')
        recognition.onend = () => {
          recognition = null
          release()
          if (!text) return cancel('未听到问题。')
          if (!signal.aborted && active) run((s) => ask(s, { text }, true))
        }
        recognition.start()
      }
      setState('listening', '正在听 · 停顿后自动回答')
      timer = setTimeout(finish, 45000)
    }
    if (/^https?:$/.test(location.protocol)) {
      settings = await api('voiceInfo', current, { hall }).catch(() => null)
      if (!settings) {
        status.textContent = '无法读取语音设置，请稍后再试。'
        return
      }
    }
    if (!active) return
    const live = settings.templeVoice || settings.nativeAudio || settings.chat
    $('#voiceName').textContent = settings.name
    $('#prayer .avatarSeal').textContent = [...settings.name][0]
    $('#voiceMode').textContent = !settings.enabled
      ? '暂未开放'
      : settings.templeVoice
        ? '问玄 AI · 合成语音'
        : settings.nativeAudio
          ? '原生语音 · AI 生成'
          : settings.chat
            ? 'AI 回应 · 合成语音'
            : '尚未接入对话服务'
    if (!settings.enabled) {
      $('#voiceMain').hidden = true
      return
    }
    setState('idle')
    if (!live) {
      toggle.hidden = true
      $('#voicePrivacy').textContent = '当前仅可试听固定寄语，不采集声音。'
      mic.querySelector('span').textContent = '试听示例'
      mic.classList.add('sample')
      mic.onclick = () => {
        if (state === 'talking') {
          cancel()
          return
        }
        thread.replaceChildren()
        lastReply = { text: demoReplies[person.index] }
        line('assistant', lastReply.text)
        run((signal) => play(lastReply, signal))
      }
    } else {
      $('#voicePrivacy').textContent =
        (settings.templeVoice
          ? '问玄将语音转为文字后交给后台模型回应。'
          : settings.nativeAudio
            ? '录音直接交给 ' + settings.endpoints.audioModel + ' 回答，不另行听写。'
            : (settings.stt
                ? '语音由 ' + settings.endpoints.stt + ' 识别。'
                : '语音识别可能使用浏览器提供商的服务。') +
              '对话由 ' +
              settings.endpoints.chat +
              ' 处理，朗读使用 ' +
              (settings.tts ? settings.endpoints.tts : '系统语音') +
              '。') +
        (window.frameElement?.wenxuan ? '使用每日免费次数。寺院不保存录音或对话。' : '本站不留存录音或对话。')
      $('#continuous').hidden = false
      $('#useClip').hidden = !(settings.templeVoice || settings.stt || settings.nativeAudio)
      $('#useClip').onclick = () => {
        unlock()
        clip.click()
      }
      clip.onchange = (e) => {
        const file = e.target.files?.[0]
        clip.value = ''
        if (file && state === 'idle') {
          continuous = false
          run((s) => convert(file, s))
        }
      }
      mic.onclick = () => {
        if (state === 'listening') {
          finish()
          return
        }
        if (state === 'talking') {
          cancel()
          return
        }
        unlock()
        continuous = handsfree.checked
        run(listen)
      }
      handsfree.onchange = () => {
        if (!handsfree.checked) {
          continuous = false
          clearTimeout(again)
          if (state === 'waiting') cancel()
        }
      }
      toggle.onclick = () => {
        $('#typing').hidden = !$('#typing').hidden
        toggle.textContent = $('#typing').hidden ? '打字' : '收起键盘'
        if (!$('#typing').hidden) input.focus()
      }
      send.onclick = () => {
        const text = input.value.trim()
        if (!text) {
          input.focus()
          return
        }
        continuous = false
        run((signal) => ask(signal, { text }, false))
      }
      input.onkeydown = (e) => {
        if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) {
          e.preventDefault()
          send.click()
        }
      }
    }
    read.onclick = () => {
      unlock()
      if (lastReply) {
        continuous = false
        run((s) => play(lastReply, s))
      }
    }
    stop.onclick = () => cancel()
    $('#clearTalk').onclick = () => {
      lastReply = null
      turns.length = 0
      input.value = ''
      thread.replaceChildren()
      cancel('已清空')
    }
  }
  return { open, dismiss }
}
