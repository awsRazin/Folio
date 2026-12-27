import { chromium, webkit } from 'playwright'
import { mkdirSync } from 'node:fs'
const web = !!process.env.WEBKIT
const b = web
  ? await webkit.launch()
  : await chromium.launch({ executablePath: process.env.FOLIO_BROWSER })
const folder = 'test-results/'
mkdirSync(folder, { recursive: true })
try {
  const ctx = await b.newContext({ viewport: { width: 1280, height: 820 }, hasTouch: !!web })
  const p = await ctx.newPage()
  p.on('console', (m) => {
    if (m.type() !== 'debug') console.log(m.type(), m.text().slice(0, 270))
  })
  p.on('pageerror', (e) => console.log('ERR', e.stack?.slice(0, 450)))
  p.on('requestfailed', (req) => console.log('failed', req.url(), req.failure()))
  p.on('response', (r) => {
    if (r.status() >= 400) console.log('http', r.status(), r.url())
  })
  await p.goto(process.env.URL || 'http://127.0.0.1:4173/Folio/')
  p.setDefaultTimeout(6000)
  await p.waitForTimeout(1350)
  console.log((await p.locator('body').innerText()).slice(-400))
  const show = async (name) => p.screenshot({ path: folder + name + '.png' })
  await show('welcome')
  await p.locator('#top [data-act=draw]').click()
  await p.waitForTimeout(500)
  await show('draw')
  for (const [width, height] of [
    [1024, 768],
    [768, 1024],
    [390, 840],
    [320, 570],
    [1440, 900],
  ]) {
    await p.setViewportSize({ width, height })
    await p.waitForTimeout(150)
    await show('draw' + width)
    await p.locator('#top [data-act=text]').click()
    await show('write' + width)
    await p.locator('#top [data-act=draw]').click()
  }
} finally {
  await b.close()
}
