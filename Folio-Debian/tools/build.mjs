import * as fs from 'node:fs'
import { build } from 'esbuild'

const out = 'dist'
fs.rmSync(out, { force: true, recursive: true })
fs.cpSync('public', out, { recursive: true })
const pdf = 'node_modules/pdfjs-dist'
for (const file of ['pdf', 'pdf.worker', 'pdf.renderer'])
  fs.copyFileSync(pdf + '/legacy/build/' + file + '.min.mjs', out + '/' + file + '.js')
for (const dir of ['cmaps', 'standard_fonts', 'wasm', 'iccs']) {
  fs.cpSync(pdf + '/' + dir, out + '/' + dir, { recursive: true })
}
import * as I from 'lucide'
const glyphs = {}
for (const key of fs.readFileSync('src/icons.txt', 'utf8').trim().split(/\s+/)) {
  const mod =
    I[
      key
        .split('-')
        .map((s) => s[0].toUpperCase() + s.slice(1))
        .join('')
    ]
  if (!mod) throw Error(key)
  glyphs[key] = mod
    .map(
      ([name, attrs]) =>
        '<' +
        name +
        ' ' +
        Object.entries(attrs)
          .filter(([k]) => k !== 'key')
          .map(([k, v]) => k + '="' + v + '"')
          .join(' ') +
        '/>',
    )
    .join('')
}
const options = { bundle: true, minify: true, target: ['safari16', 'chrome108'], legalComments: 'eof' }
await build({
  ...options,
  entryPoints: ['src/app.js'],
  outdir: out,
  format: 'esm',
  external: ['./pdf.js'],
  define: { FOLIO_ICONS: JSON.stringify(glyphs) },
})
let licenses = ''
for (const [dir, meta] of Object.entries(JSON.parse(fs.readFileSync('package-lock.json')).packages)) {
  if (!dir || meta.dev || meta.optional || !fs.existsSync(dir)) continue
  const pkg = dir.split('node_modules/').at(-1)
  const name = fs.readdirSync(dir).find((f) => /^licen[sc]e(\.|$)/i.test(f))
  if (name) licenses += '\n\n' + pkg + '\n\n' + fs.readFileSync(dir + '/' + name, 'utf8')
}
fs.writeFileSync(out + '/licenses.txt', licenses)
console.log('Prepared Folio for offline installation.')
