import { test } from 'node:test'
import assert from 'node:assert/strict'
import { gardens, layouts } from '../guide.js'
import { figureFor, characters } from '../figures.js'
import { statue } from '../carving.js'
import { traveller } from '../traveller.js'
import { cameraOrbit, farLimit, nearLimit } from '../viewpoint.js'
import { samplesOf, spokenReply } from '../speech.mjs'

test('21 座寺院 126 个殿位，17 种造像都有有效网格和音色', () => {
  const seen = new Set()
  assert.equal(gardens.filter((g) => !g.chapels).length, 21)
  gardens.slice(0, 21).forEach((g, site) => {
    const roles = new Set()
    for (let hall = 0; hall < 6; hall++) {
      const role = figureFor(site, hall)
      assert.equal(role.place, layouts[site][hall].title)
      assert.ok(role.speaker >= 45 && role.speaker <= 52)
      assert.ok(Number.isFinite(role.rate) && Number.isFinite(role.pitch))
      const model = statue(role.index, g.style, g.index)
      model.geometry.computeBoundingBox()
      assert.ok(model.geometry.boundingBox.max.y <= 2.5)
      assert.ok(model.geometry.attributes.color.array.every(Number.isFinite))
      assert.ok(model.geometry.attributes.normal.array.every(Number.isFinite))
      assert.ok(model.geometry.index.array.every((i) => i < model.geometry.attributes.position.count))
      model.geometry.dispose()
      roles.add(role.index)
      seen.add(role.index)
    }
    assert.equal(roles.size, 6)
  })
  assert.equal(seen.size, characters.length)
})

test('每种地区的香客发型、描边和衣饰都没有无效顶点', () => {
  for (let i = 0; i < 7; i++)
    for (let hair = 0; hair <= 6; hair++) {
      const avatar = traveller(gardens[i * 3], { hair })
      avatar.root.traverse((node) => {
        if (node.isMesh) assert.ok(node.geometry.attributes.position.array.every(Number.isFinite))
      })
      avatar.dispose()
    }
})
test('殿内礼佛近景可继续拉远，最远距离为原先三倍以上', () => {
  assert.ok(farLimit > 12.5 * 3)
  for (const floor of [0, 0.2, 0.51, 0.72]) {
    let previous = nearLimit
    for (let z = nearLimit; z <= farLimit; z += 0.1) {
      const view = cameraOrbit(z, 0.26, floor)
      assert.ok(view.radius >= previous - 1e-5)
      previous = view.radius
    }
    assert.equal(cameraOrbit(farLimit, 0.26, floor).radius, farLimit)
  }
})
test('语音祈愿只将听到的文字送到后台，不向模型传录音，打断即停止', async () => {
  const role = figureFor(7, 0)
  for (const a of [null, 'Bad', Buffer.alloc(10000).toString('base64')]) assert.throws(() => samplesOf(a))
  const voice = {
    recognize: async () => '愿家人平安',
    synthesize: async (text, r, v) => {
      assert.equal(text, '测试回应')
      assert.equal(r.name, role.name)
      assert.equal(v, '49')
      return 'testaudio'
    },
  }
  const identity = {
    ask: async ({ text, audio, site, hall }) => {
      assert.equal(text, '愿家人平安')
      assert.equal(audio, undefined)
      assert.equal(site, 7)
      assert.equal(hall, 0)
      return { text: '测试回应' }
    },
  }
  const abort = new AbortController()
  const reply = await spokenReply(voice, identity, { audio: 'clip' }, role, { voice: '49' }, abort.signal)
  assert.equal(reply.audio, 'testaudio')
  assert.equal(reply.mime, 'audio/wav')
  abort.abort()
  await assert.rejects(spokenReply(voice, identity, { audio: 'clip' }, role, { voice: '49' }, abort.signal))
})
