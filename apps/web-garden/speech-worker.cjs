const speech = require(process.cwd() + '/node_modules/sherpa-onnx-node')
const asr = 'sherpa-onnx-zipformer-ctc-small-zh-int8-2025-07-16',
  tts = 'kokoro-int8-multi-lang-v1_0'
const listener = new speech.OfflineRecognizer({
  featConfig: { sampleRate: 16000, featureDim: 80 },
  modelConfig: {
    zipformerCtc: { model: asr + '/model.int8.onnx' },
    tokens: asr + '/tokens.txt',
    numThreads: 2,
    provider: 'cpu',
    debug: 0,
  },
  decodingMethod: 'greedy_search',
})
const voice = new speech.OfflineTts({
  model: {
    kokoro: {
      model: tts + '/model.int8.onnx',
      tokens: tts + '/tokens.txt',
      voices: tts + '/voices.bin',
      lexicon: tts + '/lexicon-us-en.txt,' + tts + '/lexicon-zh.txt',
    },
    numThreads: 4,
    provider: 'cpu',
    debug: 0,
  },
  ruleFsts: ['date-zh', 'number-zh', 'phone-zh'].map((n) => tts + '/' + n + '.fst').join(','),
  maxNumSentences: 1,
})
// Only mono audio samples cross this private, in-memory channel. No recordings are written.
process.on('message', ({ id, kind, samples, text, sid, speed }) => {
  if (kind === 'recognize') {
    const stream = listener.createStream()
    stream.acceptWaveform({ sampleRate: 16000, samples })
    listener.decode(stream)
    process.send({ id, value: listener.getResult(stream).text.trim() })
  } else {
    const wave = voice.generate({ text, sid, speed })
    const size = wave.samples.length * 2
    const data = Buffer.alloc(44 + size)
    data.write('RIFF')
    data.writeUInt32LE(size + 36, 4)
    data.write('WAVEfmt ', 8)
    data.writeUInt32LE(16, 16)
    data.writeUInt16LE(1, 20)
    data.writeUInt16LE(1, 22)
    data.writeUInt32LE(wave.sampleRate, 24)
    data.writeUInt32LE(wave.sampleRate * 2, 28)
    data.writeUInt16LE(2, 32)
    data.writeUInt16LE(16, 34)
    data.write('data', 36)
    data.writeUInt32LE(size, 40)
    for (let i = 0; i < wave.samples.length; i++)
      data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, wave.samples[i])) * 32767), 44 + i * 2)
    process.send({ id, value: size ? data.toString('base64') : '' })
  }
})
process.send({ ready: true })
