import { build } from 'esbuild'
import { cp, mkdir, readFile, writeFile } from 'node:fs/promises'

export async function bundle() {
  const [shell, styles, license, js] = await Promise.all([
    readFile('index.html', 'utf8'),
    Promise.all([
      readFile('garden.css', 'utf8'),
      readFile('rites.css', 'utf8'),
      readFile('courtyard.css', 'utf8'),
      readFile('museum.css', 'utf8'),
    ]).then((s) => s.join('\n')),
    readFile('node_modules/three/LICENSE', 'utf8'),
    build({
      entryPoints: ['start.js'],
      loader: { '.glb': 'binary' },
      bundle: true,
      minify: true,
      write: false,
      format: 'iife',
      target: 'es2022',
      legalComments: 'inline',
    }),
  ])
  return shell
    .replace('<!--STYLE-->', () => '<!--' + license + '--><style>' + styles + '</style>')
    .replace(
      '<!--GAME-->',
      () => '<script>' + js.outputFiles[0].text.replaceAll('</script', '<\\/script') + '</script>',
    )
}
if (import.meta.main) {
  await mkdir('dist', { recursive: true })
  await writeFile('dist/index.html', await bundle())
  await cp('bronzes', 'dist/bronzes', { recursive: true })
  await cp('recitation', 'dist/recitation', { recursive: true })
}
