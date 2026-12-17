import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join, dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const source = join(root, 'packages/brand/web')
const write = process.argv.includes('--write')
if (write === process.argv.includes('--check')) throw Error('Use --write or --check')
const targets = {
  'web-platform-admin': ['platform', 'shop'],
  'web-temple-admin': ['temple'],
}
if (existsSync(join(root, 'apps/web-h5/package.json'))) targets['web-h5'] = ['customer', 'master', 'atelier']
const changed = []
for (const [app, roles] of Object.entries(targets)) {
  const h5 = app === 'web-h5'
  const output = join(root, 'apps', app, 'public', h5 ? 'brand' : 'logos', 'cinnabar-v1')
  for (const role of roles) {
    const files = [role + '.svg', role + '-small.svg']
    if (role !== 'atelier') files.push(role + '-180.png')
    if (h5 && role !== 'atelier') files.push(role + '-192.png', role + '-512.png')
    for (const file of files) {
      const data = readFileSync(join(source, file))
      const dest = join(output, file)
      if (existsSync(dest) && readFileSync(dest).equals(data)) continue
      changed.push(app + '/' + file)
      if (write) {
        mkdirSync(output, { recursive: true })
        writeFileSync(dest, data)
      }
    }
  }
}
if (!write && changed.length) throw Error('Web artwork differs: ' + changed.join(', '))
console.log('Web seals: ' + Object.keys(targets).join(', ') + ' / ' + changed.length + ' updates')
