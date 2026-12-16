import { build } from 'esbuild'
import { mkdir, readFile, writeFile } from 'node:fs/promises'

export async function bundle() {
  const [shell, styles, license, js] = await Promise.all([
    readFile('index.html', 'utf8'),
    readFile('garden.css', 'utf8'),
    readFile('node_modules/three/LICENSE', 'utf8'),
    build({
      entryPoints: ['garden.js'],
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
}
