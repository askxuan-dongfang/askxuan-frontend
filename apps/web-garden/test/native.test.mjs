import { test } from 'node:test'
import assert from 'node:assert/strict'
import { localDictation, narrate, transcribe } from '../mac-voice.mjs'
import { figureFor } from '../figures.js'
test('macOS 中文合成和设备端听写闭环，无需麦克风', { skip: !localDictation, timeout: 45000 }, async () => {
  const signal = new AbortController().signal
  const { audio } = await narrate(
    '你好，我想为家人送上祝福，愿家人平安健康。',
    figureFor(0, 1),
    'tingting',
    signal,
  )
  const { text } = await transcribe(Buffer.from(audio, 'base64'), signal)
  assert.match(text, /家人/)
  assert.match(text, /平安健康/)
})
