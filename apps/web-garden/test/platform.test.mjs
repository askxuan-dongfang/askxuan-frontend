import { test } from 'node:test'
import assert from 'node:assert/strict'
import { once } from 'node:events'
import { createServer } from 'node:http'
import { WebSocket } from 'ws'
import { gardenServer, hostedSettings } from '../server.mjs'

const user = 'https://users.example.test',
  admin = 'https://console.example.test'
test('问玄统一身份、权限、档案、模型和同游', async (t) => {
  const accounts = new Map([
    ['visitor', { userId: 17, clientId: 'customer', roles: ['customer'] }],
    ['other', { userId: 18, clientId: 'customer', roles: ['customer'] }],
    ['manager', { userId: 17, clientId: 'platform-admin', authzScope: 'platform', roles: ['platform_super'] }],
    ['staff', { userId: 19, clientId: 'platform-admin', authzScope: 'platform', roles: ['platform_service'] }],
  ])
  let question
  const upstream = createServer(async (req, res) => {
    const id = accounts.get(req.headers.authorization?.slice(7))
    if (!id) return res.end(JSON.stringify({ code: 40105 }))
    if (req.url === '/api/v1/auth/access') return res.end(JSON.stringify({ code: 0, data: id }))
    if (req.url === '/api/v1/ai/garden/reply') {
      let body = ''
      for await (const chunk of req) body += chunk
      question = JSON.parse(body)
      return res.end(JSON.stringify({ code: 0, data: { text: '一路平安' } }))
    }
    res.writeHead(404).end()
  })
  upstream.listen(0, '127.0.0.1')
  await once(upstream, 'listening')
  const settings = hostedSettings({
    GARDEN_PUBLIC_URL: user + '/yunxiu/',
    GARDEN_ADMIN_ORIGIN: admin,
    GARDEN_PLATFORM_API: 'http://127.0.0.1:' + upstream.address().port,
  })
  const server = gardenServer('<head></head>', ':memory:', settings)
  server.listen(0, '127.0.0.1')
  await once(server, 'listening')
  t.after(() => {
    server.close()
    upstream.close()
  })
  const base = 'http://127.0.0.1:' + server.address().port
  const post = async (action, extra = {}, account = 'visitor', origin = user, status = 200) => {
    const response = await fetch(base + '/api', {
      method: 'POST',
      headers: {
        origin,
        ...(account ? { authorization: 'Bearer ' + account } : {}),
        'content-type': 'application/json',
      },
      body: JSON.stringify({ action, site: 0, ...extra }),
    })
    const body = await response.json()
    assert.equal(response.status, status, action + ' ' + JSON.stringify(body))
    assert.equal(response.headers.has('set-cookie'), false)
    if (status === 200) assert.equal(body.code, 0)
    return body.data
  }
  await post('open', {}, null, user, 401)
  assert.equal((await post('open', { scope: -1, userId: 33 })).user.id, 'customer:17')
  await post('manage', {}, 'visitor', user, 400)
  await post('manage', {}, 'visitor', admin, 403)
  await post('manage', {}, 'manager', user, 403)
  await post('manage', {}, 'staff', admin, 403)
  await post('manage', {}, 'manager', admin)
  assert.equal((await post('opsAccess', {}, 'staff', admin)).granted, false)
  await post('opsGrant', { site: 21, account: '19', job: 'review' }, 'manager', admin)
  assert.equal((await post('opsAccess', {}, 'staff', admin)).granted, true)
  assert.equal((await post('opsHome', {}, 'staff', admin)).rooms.length, 1)
  await post('opsRecords', { site: 22 }, 'staff', admin, 400)
  await post('opsLedger', {}, 'staff', admin, 400)
  await post('opsGrant', { site: 21, account: '19', job: 'remove' }, 'manager', admin)
  await post('opsHome', {}, 'staff', admin, 400)
  for (const action of [
    'setup',
    'signup',
    'signin',
    'appoint',
    'signout',
    'orders',
    'trial',
    'trialResult',
    'talk',
  ])
    await post(action, {}, 'visitor', user, 400)
  const profile = { history: ['灯'], counts: {} }
  await post('backup', { profile })
  assert.deepEqual(await post('restore'), profile)
  assert.equal(await post('restore', {}, 'other'), null)
  await post(
    'setVoice',
    { hall: 0, enabled: true, name: '青松', prompt: '轻声', chat: 'no-override' },
    'manager',
    admin,
  )
  const v = await post('voiceBoard', {}, 'manager', admin)
  assert.equal(v.setup[0].name, '青松')
  assert.equal((await post('personas'))[0].name, '青松')
  assert.equal((await post('ask', { hall: 0, text: '你好', character: '替换' })).text, '一路平安')
  assert.match(question.character, /青松/)
  assert.doesNotMatch(question.character, /替换|no-override/)
  settings.platform.speech = {
    ready: true,
    close() {},
    recognize: async () => '愿全家平安',
    synthesize: async (text, role, voice) => {
      assert.equal(role.index, 0)
      assert.equal(voice, '49')
      assert.equal(text, '一路平安')
      return 'test-wav'
    },
  }
  await post('setVoice', { hall: 0, enabled: true, voice: '49' }, 'manager', admin)
  await post('setVoice', { hall: 0, enabled: true, voice: '1024' }, 'manager', admin, 400)
  assert.equal((await post('voiceInfo', { hall: 0 })).templeVoice, true)
  const spoken = await post('talk', { hall: 0, audio: 'test-audio', text: '不可替代语音' })
  assert.equal(spoken.audio, 'test-wav')
  assert.equal(question.text, '愿全家平安')
  assert.equal(question.audio, undefined)
  await post('setVoice', { hall: 0, enabled: false }, 'manager', admin)
  await post('ask', { hall: 0, text: '你好' }, 'visitor', user, 400)
  await post('talk', { hall: 0, audio: 'test' }, 'visitor', user, 400)
  // Region IDs are internal to virtual prayer. Only send the selected figure and hall to the shared model.
  const board = await post('voiceBoard', { site: 22 }, 'manager', admin)
  assert.equal(board.setup.length, 5)
  assert.equal(board.setup[3].name, '天上圣母')
  await post('voiceInfo', { site: 22, hall: 5 }, 'visitor', user, 400)
  settings.platform.speech.synthesize = async (text, role) => {
    assert.equal(role.place, '法轮殿')
    assert.equal(role.name, '宗喀巴大师')
    return 'reply'
  }
  assert.equal((await post('talk', { site: 21, hall: 3, audio: 'test-audio' })).audio, 'reply')
  assert.match(question.character, /法轮殿.*宗喀巴大师/)
  assert.doesNotMatch(question.character, /雍和宫|灵隐寺/)
  for (const site of [21, 22, 23, 24, 25, 26, 27, 28]) {
    const { pass } = await post('room', { site })
    const peer = new WebSocket(base.replace('http', 'ws') + '/garden?site=' + site, ['yunxiu', pass], {
      origin: user,
    })
    t.after(() => peer.terminate())
    const [joined] = await once(peer, 'message')
    assert.equal(JSON.parse(joined).kind, 'welcome')
    peer.close()
  }
  const { pass } = await post('room')
  const ws = new WebSocket(base.replace('http', 'ws') + '/garden?site=0', ['yunxiu', pass], { origin: user })
  t.after(() => ws.terminate())
  const [welcome] = await once(ws, 'message')
  assert.equal(JSON.parse(welcome).kind, 'welcome')
  ws.close()
  assert.equal(
    settings.platform.accept({ url: '/garden?site=0', headers: { 'sec-websocket-protocol': 'yunxiu, ' + pass } }),
    false,
  )
  accounts.delete('visitor')
  await post('mine', {}, 'visitor', user, 401)
})
