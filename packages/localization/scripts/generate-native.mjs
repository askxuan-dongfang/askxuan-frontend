// Keep Apple-only copy independent of the mirrored web catalogue.
import { execFileSync } from 'node:child_process'
import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import path from 'node:path'
import { Converter } from 'opencc-js'

const root = fileURLToPath(new URL('../../../', import.meta.url))
const directory = path.join(root, 'packages/localization')
const sdk = execFileSync('xcode-select', ['-p'], {encoding: 'utf8'}).trim()
const host = path.join(sdk, 'Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host')
const phrases = JSON.parse(execFileSync('xcrun', [
  'swift', '-I', host, '-L', host, '-lSwiftSyntax', '-lSwiftParser',
  path.join(directory, 'scripts/extract-native.swift'), root
], {encoding:'utf8', maxBuffer:8*1024*1024}))
const shared = JSON.parse(readFileSync(path.join(directory, 'zh-Hant.json'), 'utf8'))
const convert = Converter({from: 'cn', to: 't'})
const native = Object.fromEntries(phrases.filter(key => !(key in shared))
  .map(key => [key, convert(key)]).filter(([key, value]) => value !== key))
writeFileSync(path.join(directory, 'native/Native-zh-Hant.json'), JSON.stringify(native, null, 2)+'\n')
console.log(Object.keys(native).length, 'additional Traditional Chinese messages for Apple clients')
