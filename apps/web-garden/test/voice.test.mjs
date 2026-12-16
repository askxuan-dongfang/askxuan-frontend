import test from 'node:test'
import assert from 'node:assert/strict'
import { once } from 'node:events'
import { createServer } from 'node:http'
import { createVoices } from '../voices.mjs'
import { community } from '../community.mjs'

test('实际 HTTP 对接本机模拟供应商，转写、按造像对话与音频响应', async (t) => {
  const calls = []
  const mock = createServer(async (req, res) => {
    const chunks = []
    for await (const chunk of req) chunks.push(chunk)
    const raw = Buffer.concat(chunks)
    if (req.url === '/v1/audio/transcriptions') {
      calls.push([req.url, req.headers['content-type'], raw.toString().includes('garden-test-input')])
      res.end(JSON.stringify({ text: '今天想静一静' }))
    } else if (req.url === '/v1/chat/completions') {
      const data = JSON.parse(raw)
      calls.push([req.url, data])
      if (data.modalities?.includes('audio')) {
        res.end(
          JSON.stringify({
            choices: [
              {
                message: {
                  audio: { data: Buffer.from('voice reply test').toString('base64'), transcript: '山间有风' },
                },
              },
            ],
          }),
        )
      } else
        res.end(JSON.stringify({ choices: [{ message: { role: 'assistant', content: '晚风很轻，先听一听。' } }] }))
    } else if (req.url === '/v1/audio/speech') {
      calls.push([req.url, JSON.parse(raw)])
      res.writeHead(200, { 'Content-Type': 'audio/mpeg' })
      res.end(Buffer.from('local-audio-protocol-test'))
    } else res.writeHead(404).end()
  })
  mock.listen(0, '127.0.0.1')
  await once(mock, 'listening')
  const provider = createVoices({ GARDEN_AI_BASE_URL: 'http://127.0.0.1:' + mock.address().port + '/v1' })
  const data = community(':memory:', Date.now, provider)
  const host = createServer(data.route)
  host.listen(0, '127.0.0.1')
  await once(host, 'listening')
  t.after(() => {
    host.close()
    mock.close()
    data.close()
  })
  const address = 'http://127.0.0.1:' + host.address().port + '/api'
  const { session } = data.handle({ action: 'setup', name: 'localtest', pass: 'local-only-test' })
  const admin = (d) => data.handle({ site: 0, hall: 5, ...d }, 'yx_sid=' + session)
  const request = async (action, props = {}) => {
    const r = await fetch(address, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ action, site: 0, hall: 5, ...props }),
    })
    assert.ok(r.ok, action + ' failed ' + r.status)
    return r.json()
  }
  admin({
    action: 'setVoice',
    global: true,
    enabled: true,
    chat: 'global',
    stt: 'mock-stt',
    tts: 'mock-voice',
    voice: 'wind',
  })
  admin({ action: 'setVoice', enabled: true, chat: 'local-5', prompt: '来自山巅', voice: 'cloud' })
  const info = await request('voiceInfo')
  assert.equal(info.name, '守信财神')
  assert.equal(info.admin, null)
  assert.equal(info.tts, true)
  const stt = await request('listen', {
    format: 'audio/webm;codecs=opus',
    audio: Buffer.from('garden-test-input'.repeat(9)).toString('base64'),
  })
  assert.equal(stt.text, '今天想静一静')
  assert.match(calls[0][1], /multipart\/form-data/)
  assert.ok(calls[0][2])
  const answer = await request('ask', {
    text: stt.text,
    turns: [
      { role: 'user', content: '你好' },
      { role: 'assistant', content: '你好。' },
    ],
  })
  assert.equal(calls[1][1].model, 'local-5')
  assert.match(calls[1][1].messages[0].content, /守信财神.+来自山巅/)
  assert.equal(calls[1][1].messages.length, 4)
  const clip = await request('speak', { text: answer.text })
  assert.equal(Buffer.from(clip.audio, 'base64').toString(), 'local-audio-protocol-test')
  assert.equal(calls[2][1].voice, 'cloud')
  await request('ask', { hall: 1, text: '今天想静一静' })
  assert.equal(calls[3][1].model, 'global')
  assert.doesNotMatch(calls[3][1].messages[0].content, /来自山巅/)
  assert.equal(calls[3][1].messages.length, 2)
  admin({ action: 'setVoice', enabled: true, audioModel: 'mock-native-audio', audioVoice: 'spring' })
  assert.equal((await request('voiceInfo')).nativeAudio, true)
  const wav = Buffer.alloc(1024)
  wav.write('RIFF')
  wav.write('WAVE', 8)
  const spoken = await request('talk', { audio: wav.toString('base64') })
  assert.equal(calls.length, 5)
  assert.equal(calls[4][0], '/v1/chat/completions')
  assert.equal(calls[4][1].model, 'mock-native-audio')
  assert.deepEqual(calls[4][1].modalities, ['text', 'audio'])
  assert.equal(calls[4][1].messages.at(-1).content[0].type, 'input_audio')
  assert.equal(calls[4][1].messages.at(-1).content[0].input_audio.format, 'wav')
  assert.equal(calls[4][1].audio.voice, 'spring')
  assert.equal(Buffer.from(spoken.audio, 'base64').toString(), 'voice reply test')
  assert.equal(spoken.text, '山间有风')
  assert.equal(spoken.mime, 'audio/wav')
  admin({ action: 'setVoice', enabled: false })
  assert.throws(() => admin({ action: 'ask', text: '测试' }))
  assert.equal(calls.length, 5)
})
test('无服务配置时不伪造模型应答', async (t) => {
  const db = community(':memory:', Date.now, createVoices({}))
  t.after(() => db.close())
  const info = db.handle({ action: 'voiceInfo', site: 19, hall: 0 })
  assert.equal(info.chat, false)
  await assert.rejects(db.handle({ action: 'ask', site: 19, hall: 0, text: '本地' }))
})

test('语音停顿自动结束，环境静音或一次轻响不能发送', async () => {
  const { speechBoundary } = await import('../prayer.js')
  const decide = speechBoundary()
  assert.equal(decide(0.004, 200), 'listen')
  assert.equal(decide(0.08, 300), 'listen')
  assert.equal(decide(0.004, 1700), 'listen')
  assert.equal(decide(0.05, 1920), 'listen')
  assert.equal(decide(0.04, 1995), 'listen')
  assert.equal(decide(0.04, 2070), 'listen')
  assert.equal(decide(0.003, 3210), 'listen')
  assert.equal(decide(0.003, 3360), 'finish')
  assert.equal(speechBoundary()(0.002, 9100), 'silent')
})

test('六殿配置检查区分关闭、未配置、音频直连和分段语音，不访问供应商',t=>{
  const provider=createVoices({GARDEN_AI_BASE_URL:'https://example.invalid/v1'})
  const app=community(':memory:',Date.now,provider)
  t.after(()=>app.close())
  const {session}=app.handle({action:'setup',name:'studio-test',pass:'test-setting-only'})
  const admin=values=>app.handle({site:0,...values},'yx_sid='+session)
  assert.throws(()=>app.handle({action:'voiceBoard'}))
  assert.equal(admin({action:'voiceBoard'}).setup.filter(h=>h.mode==='none').length,6)
  admin({action:'setVoice',hall:0,enabled:true,audioModel:'sample',audioVoice:'wave'})
  admin({action:'setVoice',hall:1,enabled:true,chat:'text'})
  admin({action:'setVoice',hall:2,enabled:false})
  admin({action:'setVoice',hall:3,enabled:true,audioModel:'sample'})
  const {setup}=admin({action:'voiceBoard'})
  assert.deepEqual(setup.map(s=>s.mode),['native','text','closed','none','none','none'])
  assert.deepEqual(setup[3].missing,['语音音色'])
  assert.equal(admin({action:'voiceBoard',site:4}).setup[0].mode,'none')
})
