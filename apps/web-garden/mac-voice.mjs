import { existsSync } from 'node:fs'
import { writeFile } from 'node:fs/promises'
import { fileURLToPath } from 'node:url'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

export const chineseVoices = {
  tingting: 'Tingting',
  meijia: 'Meijia',
  elder: 'Grandpa (中文（中国大陆）)',
  reed: 'Reed (中文（中国大陆）)',
  sandy: 'Sandy (中文（中国大陆）)',
  eddy: 'Eddy (中文（中国大陆）)',
}
export async function narrate(text, role, voice, signal) {
  const fallback = [
    'tingting',
    'meijia',
    'tingting',
    'tingting',
    'meijia',
    'meijia',
    'tingting',
    'meijia',
    'tingting',
    'meijia',
    'tingting',
    'meijia',
  ][role.index]
  const selected = Object.hasOwn(chineseVoices, voice) ? voice : fallback
  const dir = await mkdtemp(join(tmpdir(), 'yx-voice-'))
  const path = join(dir, 'reply.wav')
  try {
    const job = spawn(
      '/usr/bin/say',
      [
        '-v',
        chineseVoices[selected],
        '-r',
        String(Math.round(171 * role.rate)),
        '-o',
        path,
        '--data-format=LEI16@22050',
      ],
      { stdio: ['pipe', 'ignore', 'ignore'], signal, timeout: 30000 },
    )
    const done = once(job, 'close')
    job.stdin.on('error', () => {})
    job.stdin.end(text.replaceAll('[', '（').replaceAll(']', '）'))
    if ((await done)[0] !== 0) throw Error('本机语音合成未完成')
    const bytes = await readFile(path)
    if (bytes.length <= 4096 || bytes.toString('ascii', 0, 4) !== 'RIFF') throw Error('本机语音暂不可用')
    return { audio: bytes.toString('base64'), mime: 'audio/wav' }
  } finally {
    await rm(dir, { recursive: true, force: true })
  }
}

const executable = fileURLToPath(new URL('./.local/transcribe', import.meta.url))
export const localDictation = process.platform === 'darwin' && existsSync(executable)
export async function transcribe(bytes, signal) {
  if (bytes.toString('ascii', 0, 4) !== 'RIFF' || bytes.toString('ascii', 8, 12) !== 'WAVE')
    throw Error('请发送 WAV 格式的语音。')
  const dir = await mkdtemp(join(tmpdir(), 'yx-stt-'))
  const path = join(dir, 'message.wav')
  try {
    await writeFile(path, bytes, { mode: 0o600 })
    const job = spawn(executable, [path], { stdio: ['ignore', 'pipe', 'ignore'], signal, timeout: 45000 })
    const done = once(job, 'close')
    const outputs = []
    job.stdout.on('data', (d) => outputs.push(d))
    if ((await done)[0] !== 0) throw Error('本机听写未能完成')
    const text = Buffer.concat(outputs)
      .toString('utf8')
      .trim()
      .replace(/\s+([，。！？])/gu, '$1')
      .slice(0, 800)
    if (!text) throw Error('未听清，请重试。')
    return { text }
  } finally {
    await rm(dir, { force: true, recursive: true })
  }
}
