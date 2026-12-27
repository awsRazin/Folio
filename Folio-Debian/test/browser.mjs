import assert from 'node:assert/strict'
import fs from 'node:fs'
import { PDFDocument, rgb } from 'pdf-lib'
import { chromium, webkit } from 'playwright'
import { parseBackup } from '../src/storage.js'
import { unzipSync } from 'fflate'
const url = process.env.URL || 'http://127.0.0.1:4173/Folio/'
const engine = process.env.WEBKIT ? 'webkit' : 'chromium'
const browser =
  engine === 'webkit'
    ? await webkit.launch()
    : await chromium.launch({ executablePath: process.env.FOLIO_BROWSER })
const folder = 'test-results/' + engine + '/'
fs.mkdirSync(folder, { recursive: true })
const errors = []
async function open() {
  const ctx = await browser.newContext({ viewport: { width: 1320, height: 875 }, acceptDownloads: true })
  const p = await ctx.newPage()
  p.setDefaultTimeout(12000)
  p.on('pageerror', (e) => {
    console.error(e.stack?.slice(0, 320))
    errors.push(e.message)
  })
  p.on('console', (m) => {
    if (['error', 'warning'].includes(m.type())) {
      console.log('Console', m.type(), m.text().slice(0, 320))
      if (m.type() === 'error') errors.push(m.text())
    }
  })
  p.on('requestfailed', (r) => console.log('Failed', r.url().slice(0, 105), r.failure()))
  await p.goto(url)
  await p
    .locator('#settings')
    .getByText('Offline ready', { exact: true })
    .waitFor({ state: 'attached', timeout: 90000 })
  return p
}
const pdf = await PDFDocument.create()
for (const [width, height] of [
  [720, 420],
  [420, 630],
]) {
  const page = pdf.addPage([width, height])
  page.drawText('Lecture ' + pdf.getPageCount(), {
    x: 40,
    y: height - 110,
    size: 44,
    color: rgb(0.1, 0.2, 0.4),
  })
  page.drawRectangle({ x: 40, y: height - 150, width: 210, height: 12, color: rgb(0.8, 0.3, 0.15) })
}
const lecture = {
  name: 'Mechanics.pdf',
  mimeType: 'application/pdf',
  buffer: Buffer.from(await pdf.save()),
}
let p
const find = (s) => p.locator(s)
const action = (id, scope = '') =>
  find(scope + ' [data-act="' + id + '"]:visible')
    .first()
    .click()
const option = (id) => find('[data-option="' + id + '"]').click()
const choice = (v) => find('#dialog button[value="' + v + '"]').click()
const screen = (name) => p.screenshot({ path: folder + name + '.png' })
const saved = () => p.getByText('Saved on this device', { exact: true }).waitFor({ state: 'attached' })
const input = (s, value) => find(s).fill(value)
const canvasReady = async () => {
  await find('#canvasStatus').waitFor({ state: 'hidden', timeout: 20000 })
  await find('#overlay').waitFor({ state: 'visible', timeout: 20000 })
}
const chooseFile = async (fn, file) => {
  const [picker] = await Promise.all([p.waitForEvent('filechooser'), fn()])
  await picker.setFiles(file)
}
const saveAs = async (fn, name) => {
  const [d] = await Promise.all([p.waitForEvent('download', { timeout: 30000 }), fn()])
  console.log('Received', d.suggestedFilename())
  await d.saveAs(folder + name)
  return fs.readFileSync(folder + name)
}
const draw = async (from, to) => {
  const b = await find('#overlay').boundingBox()
  await p.mouse.move(b.x + from[0] * b.width, b.y + from[1] * b.height)
  await p.mouse.down()
  await p.mouse.move(b.x + to[0] * b.width, b.y + to[1] * b.height, { steps: 22 })
  await p.mouse.up()
}
async function disconnect() {
  await p.context().route('**/*', (route) => {
    const request = new URL(route.request().url())
    if (request.protocol === 'blob:' || request.origin === new URL(url).origin) return route.continue()
    errors.push('Unexpected external request')
    return route.abort()
  })
  await p.reload({ waitUntil: 'domcontentloaded' })
  await find('#workspace').waitFor()
  console.log('Local resources only OK')
}
try {
  p = await open()
  await screen('home')
  await disconnect()
  await action('newFolder')
  await input('#dialog input', 'School')
  await choice('ok')
  await action('new')
  await input('#title', 'Dynamics')
  await find('#title').press('Enter')
  await p.keyboard.type('Acceleration and velocity')
  await p.keyboard.press('Enter')
  await action('bold', '#format')
  await p.keyboard.type('Key ideas')
  await action('bold', '#format')
  await p.keyboard.press('Enter')
  await p.keyboard.type('Solve for time')
  await action('unchecked', '#format')
  await find('.ql-editor li[data-list=unchecked]').waitFor()
  await action('sticker', '#format')
  await option('coffee')
  await chooseFile(() => action('photo', '#format'), 'public/art/book.png')
  await find('.ql-editor img').nth(1).waitFor()
  await action('star', '#top')
  await saved()
  await screen('writing')
  await action('export', '#top')
  await saveAs(() => option('txt'), 'text.txt')
  assert.match(fs.readFileSync(folder + 'text.txt', 'utf8'), /Acceleration/)
  await action('export', '#top')
  const rich = await saveAs(() => option('rich'), 'rich.zip')
  assert.equal(Object.keys(unzipSync(rich)).length, 3)
  await action('draw', '#top')
  await canvasReady()
  await draw([0.15, 0.2], [0.54, 0.5])
  await find('[data-act=keep]').waitFor()
  await action('keep')
  await action('undo', '#sketch')
  await action('redo', '#sketch')
  await action('shape', '#sketch')
  await option('Triangle')
  await draw([0.6, 0.25], [0.82, 0.46])
  await action('tool-Text')
  await find('#overlay').click({ position: { x: 95, y: 80 } })
  await input('textarea', 'Potential energy')
  await choice('ok')
  await action('sticker', '#sketch')
  await option('sun')
  await find('[data-act=duplicate]').waitFor()
  await draw([0.5, 0.5], [0.61, 0.65])
  await p.keyboard.press('Control+a')
  await p.keyboard.press('ArrowRight')
  await screen('group')
  await action('tool-Laser')
  await draw([0.2, 0.65], [0.5, 0.6])
  await action('add')
  await canvasReady()
  assert.equal(await find('[data-act=tool-Laser]').getAttribute('aria-pressed'), 'true')
  await action('paper')
  await option('Grid')
  await canvasReady()
  await action('prev')
  await canvasReady()
  await action('focus', '#top')
  await find('#sidebar').waitFor({ state: 'hidden' })
  await action('focus', '#top')
  await input('#search', 'potential energy')
  assert.equal(await find('.tile').count(), 1)
  await input('#search', '')
  await saved()
  console.log('Writing, drawing, search, pages and focus OK')
  await chooseFile(() => action('import'), lecture)
  await find('.tile[aria-current] strong').filter({ hasText: 'Mechanics' }).waitFor()
  assert.equal(await find('#title').inputValue(), 'Mechanics')
  await p
    .getByRole('button', { name: 'Go to page' })
    .filter({ hasText: 'Page 1 of 2' })
    .waitFor({ timeout: 22000 })
  await canvasReady()
  await screen('slides')
  await draw([0.08, 0.59], [0.53, 0.67])
  await action('tool-Laser')
  await draw([0.3, 0.23], [0.5, 0.34])
  await action('next')
  await canvasReady()
  await screen('slide2')
  await action('prev')
  await canvasReady()
  const bytes = await saveAs(() => action('export', '#sketch'), 'annotated.pdf')
  const exported = await PDFDocument.load(bytes)
  assert.equal(exported.getPageCount(), 2)
  assert.ok(exported.getPage(0).getWidth() > exported.getPage(0).getHeight())
  assert.ok(exported.getPage(1).getWidth() < exported.getPage(1).getHeight())
  console.log('Offline PDF import, annotation and export OK')
  await action('backup', '#settings')
  const bytes2 = await saveAs(() => choice('backup'), 'backup.zip')
  const result = parseBackup(bytes2)
  const dyn = result.lib.notes.find((n) => n.title === 'Dynamics'),
    paper = result.lib.notes.find((n) => n.title === 'Mechanics')
  assert.equal(dyn.pages[0].marks.length, 4)
  assert.equal(
    dyn.pages[0].marks.some((m) => m.type === 'Triangle'),
    true,
  )
  assert.equal(dyn.pages[1].paper, 'Grid')
  assert.equal(paper.pages.length, 2)
  assert.equal(paper.pages[0].marks.length, 1)
  assert.equal(dyn.star, true)
  assert.equal(result.files.size, 2)
  assert.deepEqual(
    Buffer.from(await result.files.get(paper.pages[1].pdf.id).arrayBuffer()),
    lecture.buffer,
  )
  await p.context().close()
  p = await open()
  await disconnect()
  await action('backup', '#settings')
  await chooseFile(() => choice('restore'), folder + 'backup.zip')
  await choice('replace')
  await choice('yes')
  await p.getByText('Library restored', { exact: true }).waitFor()
  await canvasReady()
  await screen('restored')
  await p.reload()
  await canvasReady()
  assert.equal(await find('#title').inputValue(), 'Mechanics')
  await action('filter:stars')
  await canvasReady()
  assert.equal(await find('#title').inputValue(), 'Dynamics')
  await action('text', '#top')
  await find('.ql-editor img').nth(1).waitFor()
  await action('more', '#top')
  await option('trash')
  await action('filter:trash')
  await action('trash', '#top')
  assert.equal(await find('#title').inputValue(), 'Dynamics')
  await action('backup', '#settings')
  await choice('undo')
  await choice('yes')
  await p.getByText('Library restored', { exact: true }).waitFor()
  await find('.tile').nth(4).waitFor({ state: 'detached' })
  assert.equal(await find('.tile').count(), 4)
  await action('backup', '#settings')
  await chooseFile(() => choice('restore'), folder + 'backup.zip')
  await choice('merge')
  await p.getByText('Library restored', { exact: true }).waitFor()
  await find('.tile').nth(9).waitFor()
  assert.equal(await find('.tile').count(), 10)
  console.log('Fresh library restore, offline reload, trash, undo restore and merge OK')
  assert.deepEqual(errors, [])
  console.log(engine, 'PASS')
} catch (e) {
  console.log(
    'UI state',
    await p
      ?.locator('body')
      .innerText()
      .then((s) => s.slice(-550))
      .catch(() => 'unavailable'),
  )
  await screen('failed').catch(() => {})
  throw e
} finally {
  await browser.close()
}
