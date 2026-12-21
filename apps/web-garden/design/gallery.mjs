import { build } from 'esbuild'
import { readFileSync, writeFileSync } from 'node:fs'
const virtual = process.argv.includes('--halls')
const source = virtual
  ? Object.values(JSON.parse(readFileSync('design/altars.json')))
  : ['museum', 'region-sources'].flatMap((n) => JSON.parse(readFileSync('design/' + n + '.json')))
const packed = Object.fromEntries(
  source.map((entry) => [entry.id, readFileSync('bronzes/' + entry.id + '-detail.bin').toString('base64')]),
)
const result = await build({
  stdin: {
    contents: virtual
      ? "import{openMuseum} from './museum-view.js';openMuseum('lingyin',true)"
      : "import{openMuseum} from './museum-view.js';openMuseum(20100,true)",
    resolveDir: process.cwd(),
  },
  bundle: true,
  write: false,
  minify: true,
  target: 'es2022',
})
const style = readFileSync('museum.css', 'utf8')
const script = result.outputFiles[0].text.replaceAll('</script', '<\\/script')
writeFileSync(
  process.argv[2] || 'dist/museum.html',
  `<!doctype html><html lang="zh-CN"><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><title>${virtual ? '各地殿堂' : '造像鉴赏'} · 问玄·十方</title><style>body{margin:0;background:#18120f}${style}</style><body><script>window.bronzePack=${JSON.stringify(packed)};</script><script>${script}</script></body></html>`,
)
