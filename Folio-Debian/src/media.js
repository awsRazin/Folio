import { file, putFile } from './storage.js'
import { stickers, blank } from './model.js'
import { box, ink, line, wave, clamp } from './geometry.js'
import { PDFDocument } from 'pdf-lib'
import { zipSync, strToU8 } from 'fflate'

const pictures = new Map()
export async function picture(id) {
  if (!pictures.has(id)) {
    const load = async () => {
      const img = new Image()
      img.src = stickers.includes(id) ? 'art/' + id + '.png' : URL.createObjectURL(await file(id))
      await img.decode()
      return img
    }
    pictures.set(id, load())
    if (pictures.size > 80) {
      const key = pictures.keys().next().value
      pictures
        .get(key)
        .then((i) => URL.revokeObjectURL(i.src))
        .catch(() => {})
      pictures.delete(key)
    }
  }
  return pictures.get(id)
}
export function canvas(w, h) {
  const c = document.createElement('canvas')
  c.width = Math.ceil(w)
  c.height = Math.ceil(h)
  return c
}
export function blobOf(c, type = 'image/png', q = 0.93) {
  return new Promise((res, rej) =>
    c.toBlob((b) => (b ? res(b) : rej(Error('Image could not be encoded.'))), type, q),
  )
}
export function download(blob, name) {
  const a = document.createElement('a'),
    url = URL.createObjectURL(blob)
  a.href = url
  a.download = name
  a.rel = 'noopener'
  document.body.append(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 90000)
}
export async function importPhoto(blob) {
  const img = new Image()
  const url = URL.createObjectURL(blob)
  try {
    img.src = url
    await img.decode()
    const scale = Math.min(1, 1800 / Math.max(img.naturalWidth, img.naturalHeight))
    const c = canvas(img.naturalWidth * scale, img.naturalHeight * scale)
    c.getContext('2d').drawImage(img, 0, 0, c.width, c.height)
    return await putFile(await blobOf(c, blob.type === 'image/jpeg' ? 'image/jpeg' : 'image/png'))
  } finally {
    URL.revokeObjectURL(url)
  }
}
export function shapePath(m) {
  const { x, y, r, b, w, h, cx, cy } = box(m.pts),
    [a, z] = m.pts
  const path = new Path2D()
  function polygon(pts) {
    pts.forEach(([x, y], i) => (i ? path.lineTo(x, y) : path.moveTo(x, y)))
    path.closePath()
  }
  if (m.vertices) {
    polygon(m.vertices.map(([u, v]) => [x + w * u, y + h * v]))
    return path
  }
  switch (m.type) {
    case 'Line':
    case 'Arrow': {
      path.moveTo(a[0], a[1])
      path.lineTo(z[0], z[1])
      if (m.type === 'Arrow') {
        const t = Math.atan2(a[1] - z[1], a[0] - z[0]),
          length = Math.min(Math.hypot(w, h) * 0.45, 17 + m.width * 2)
        for (const ang of [t - 0.48, t + 0.48]) {
          path.moveTo(z[0], z[1])
          path.lineTo(z[0] + length * Math.cos(ang), z[1] + length * Math.sin(ang))
        }
      }
      break
    }
    case 'Sine':
      for (let i = 0; i <= 400; i++) {
        const u = i / 400
        path.lineTo(x + w * u, wave(m, { h, cy }, u))
      }
      break
    case 'Star':
      polygon(
        Array.from({ length: 10 }, (_, i) => {
          const t = (Math.PI * i) / 5 - Math.PI / 2,
            k = i % 2 ? 0.23 : 0.5
          return [cx + w * k * Math.cos(t), cy + h * k * Math.sin(t)]
        }),
      )
      break
    case 'Diamond':
      polygon([
        [cx, y],
        [r, cy],
        [cx, b],
        [x, cy],
      ])
      break
    case 'Triangle':
      polygon([
        [cx, y],
        [r, b],
        [x, b],
      ])
      break
    case 'Circle':
    case 'Ellipse':
      path.ellipse(cx, cy, w / 2, h / 2, 0, 0, 2 * Math.PI)
      break
    default:
      path.rect(x, y, w, h)
  }
  return path
}
export async function inlineShape(type, color) {
  const c = canvas(['Circle', 'Square', 'Star'].includes(type) ? 260 : 400, 260)
  drawMark(c.getContext('2d'), {
    type,
    color,
    pts: [
      [15, 15],
      [c.width - 15, c.height - 15],
    ],
    width: 7,
  })
  return putFile(await blobOf(c))
}
export function drawMark(ctx, m, images) {
  const { x, y, w, h } = box(m.pts)
  ctx.save()
  ctx.strokeStyle = ctx.fillStyle = m.color || '#26292a'
  ctx.lineCap = ctx.lineJoin = 'round'
  ctx.lineWidth = m.width || 4
  if (m.type === 'Image') {
    const img = images.get(m.src)
    if (img) ctx.drawImage(img, x, y, w, h)
  } else if (m.type === 'Text') {
    const font = m.font || 32
    ctx.font = (m.bold ? 'bold ' : '') + font + 'px system-ui, sans-serif'
    ctx.textBaseline = 'top'
    m.text.split('\n').forEach((t, i) => ctx.fillText(t, x, y + i * font * 1.24, Math.max(2, w)))
  } else if (ink(m)) {
    const pts = m.pts
    if (m.type === 'Highlight') ctx.globalAlpha = 0.4
    if (pts.length === 1) {
      ctx.beginPath()
      ctx.arc(x, y, m.width / 2, 0, Math.PI * 2)
      ctx.fill()
    } else if (m.type === 'Highlight' || !pts.some((p) => p[2] && p[2] !== 1)) {
      ctx.beginPath()
      ctx.moveTo(...pts[0].slice(0, 2))
      for (let i = 1; i < pts.length - 1; i++) {
        const [a, b] = pts[i],
          q = pts[i + 1]
        ctx.quadraticCurveTo(a, b, (a + q[0]) / 2, (b + q[1]) / 2)
      }
      ctx.lineTo(...pts.at(-1).slice(0, 2))
      ctx.stroke()
    } else {
      for (let i = 1; i < pts.length; i++) {
        const [a, b, p] = pts[i - 1],
          [u, v, q] = pts[i]
        ctx.lineWidth = Math.max(0.4, (m.width * ((p || 1) + (q || 1))) / 2)
        ctx.beginPath()
        ctx.moveTo(a, b)
        ctx.lineTo(u, v)
        ctx.stroke()
      }
    }
  } else {
    const path = shapePath(m)
    if (m.fill && !line(m) && m.type !== 'Sine') {
      ctx.globalAlpha = 0.18
      ctx.fill(path)
      ctx.globalAlpha = 1
    }
    ctx.stroke(path)
  }
  ctx.restore()
}
// Release old workers only once every paint using that PDF has finished.
let lastPDF
const painting = new Map()
function useDocument(id, doc) {
  const old = lastPDF?.doc
  lastPDF = { id, doc }
  if (old && old !== doc && !painting.has(old)) old.loadingTask.destroy().catch(() => {})
}
async function pdfDocument(blob) {
  const pdf = await import('./pdf.js')
  pdf.GlobalWorkerOptions.workerSrc = new URL('pdf.worker.js', document.baseURI).href
  const task = pdf.getDocument({
    data: new Uint8Array(await blob.arrayBuffer()),
    isEvalSupported: false,
    enableScripting: false,
    enableXfa: false,
    cMapUrl: new URL('cmaps/', document.baseURI).href,
    cMapPacked: true,
    standardFontDataUrl: new URL('standard_fonts/', document.baseURI).href,
    wasmUrl: new URL('wasm/', document.baseURI).href,
    iccUrl: new URL('iccs/', document.baseURI).href,
  })
  let doc
  try {
    doc = await task.promise
  } catch (e) {
    await task.destroy().catch(() => {})
    throw e
  }
  const permissions = await doc.getPermissions()
  if (
    permissions &&
    (!permissions.includes(pdf.PermissionFlag.COPY) ||
      !permissions.includes(pdf.PermissionFlag.MODIFY_ANNOTATIONS))
  ) {
    await doc.loadingTask.destroy()
    throw Error('Choose a PDF that permits copying and annotations.')
  }
  return doc
}
export async function importPDF(blob, progress) {
  const doc = await pdfDocument(blob),
    pages = []
  try {
    for (let i = 1; i <= doc.numPages; i++) {
      const pdfPage = await doc.getPage(i)
      const { width, height } = pdfPage.getViewport({ scale: 1 })
      if (!(width > 0 && height > 0)) throw Error('The PDF contains an invalid page.')
      const scale = Math.min((width > height ? 1120 : 864) / width, 1536 / height)
      pages.push({ ...blank(), w: width * scale, h: height * scale, pdf: { index: i, name: blob.name } })
      progress?.(i, doc.numPages)
    }
    if (!pages.length) throw Error('This PDF has no pages.')
    const id = await putFile(blob)
    for (const page of pages) page.pdf.id = id
    useDocument(id, doc)
    return pages
  } catch (e) {
    await doc.loadingTask.destroy()
    throw e
  }
}
export async function drawPaper(page) {
  const { w, h, paper, pdf } = page
  const scale = Math.min(2.5, 2320 / Math.max(w, h)),
    c = canvas(w * scale, h * scale),
    ctx = c.getContext('2d')
  ctx.fillStyle = 'white'
  ctx.fillRect(0, 0, c.width, c.height)
  if (pdf) {
    const doc = lastPDF?.id === pdf.id ? lastPDF.doc : await pdfDocument(await file(pdf.id))
    useDocument(pdf.id, doc)
    painting.set(doc, (painting.get(doc) || 0) + 1)
    try {
      const p = await doc.getPage(pdf.index)
      const viewport = p.getViewport({ scale: c.width / p.getViewport({ scale: 1 }).width })
      await p.render({ canvasContext: ctx, viewport, canvas: c }).promise
      p.cleanup()
    } finally {
      const pending = painting.get(doc) - 1
      if (pending) painting.set(doc, pending)
      else {
        painting.delete(doc)
        if (lastPDF.doc !== doc) doc.loadingTask.destroy().catch(() => {})
      }
    }
  } else {
    ctx.scale(scale, scale)
    ctx.fillStyle = '#bed2e1'
    ctx.strokeStyle = '#dce5ee'
    ctx.lineWidth = 1
    if (paper === 'Dotted')
      for (let a = 24; a < w; a += 32)
        for (let b = 24; b < h; b += 32) {
          ctx.beginPath()
          ctx.arc(a, b, 1.6, 0, Math.PI * 2)
          ctx.fill()
        }
    if (paper === 'Grid' || paper === 'Lined') {
      ctx.beginPath()
      for (let b = 32; b < h; b += 32) {
        ctx.moveTo(0, b)
        ctx.lineTo(w, b)
      }
      if (paper === 'Grid')
        for (let a = 32; a < w; a += 32) {
          ctx.moveTo(a, 0)
          ctx.lineTo(a, h)
        }
      ctx.stroke()
    }
  }
  return c
}
export async function imagesOn(page) {
  const ids = [...new Set(page.marks.map((m) => m.src).filter(Boolean))]
  return new Map(await Promise.all(ids.map(async (id) => [id, await picture(id)])))
}
export async function exportPDF(pages, progress) {
  const pdf = await PDFDocument.create()
  for (let i = 0; i < pages.length; i++) {
    const p = pages[i],
      img = await imagesOn(p),
      paper = await drawPaper(p)
    const ctx = paper.getContext('2d')
    ctx.setTransform(paper.width / p.w, 0, 0, paper.height / p.h, 0, 0)
    for (const m of p.marks) drawMark(ctx, m, img)
    const jpeg = await blobOf(paper, 'image/jpeg', 0.94)
    paper.width = 1
    paper.height = 1
    const photo = await pdf.embedJpg(await jpeg.arrayBuffer())
    const width = p.w * 0.72,
      height = p.h * 0.72
    pdf.addPage([width, height]).drawImage(photo, { x: 0, y: 0, width, height })
    await pdf.flush()
    progress?.(i + 1, pages.length)
  }
  return new Blob([await pdf.save()], { type: 'application/pdf' })
}
const escapeRTF = (s) =>
  s.replace(/[^\x20-\x7e]|[{}\\]/g, (c) =>
    c === '\n'
      ? '\\par\n'
      : c === '\t'
        ? '\\tab '
        : c.charCodeAt(0) < 128
          ? '\\' + c
          : '\\u' + ((c.charCodeAt(0) << 16) >> 16) + '?',
  )
export async function richExport(n, title) {
  const palette = [
    ...new Set(
      n.ops
        .flatMap((op) => [op.attributes?.color, op.attributes?.background])
        .filter((c) => /^#[0-9a-f]{6}$/i.test(c)),
    ),
  ]
  const shades =
    '{\\colortbl ;' +
    palette
      .map(
        (c) =>
          '\\red' +
          parseInt(c.slice(1, 3), 16) +
          '\\green' +
          parseInt(c.slice(3, 5), 16) +
          '\\blue' +
          parseInt(c.slice(5, 7), 16) +
          ';',
      )
      .join('') +
    '}'
  let line = '',
    idx = 0,
    items = {},
    out =
      '{\\rtf1\\ansi\\uc1{\\fonttbl{\\f0 Helvetica;}}' +
      shades +
      '\\f0{\\b\\fs40 ' +
      escapeRTF(title) +
      '}\\par\n',
    ordered = 0
  for (const op of n.ops) {
    const a = op.attributes || {}
    if (typeof op.insert === 'object') {
      const img = await picture(op.insert.media),
        c = canvas(img.naturalWidth, img.naturalHeight)
      c.getContext('2d').drawImage(img, 0, 0)
      const name = 'Picture' + ++idx + '.png',
        w = Math.min(6500, c.width * 14)
      items[name] = new Uint8Array(await (await blobOf(c)).arrayBuffer())
      line +=
        '{\\NeXTGraphic ' +
        name +
        ' \\width' +
        w +
        ' \\height' +
        Math.round((w * c.height) / c.width) +
        ' ' +
        String.fromCharCode(0xfffc) +
        '}'
      continue
    }
    const style =
      (palette.includes(a.color) ? '\\cf' + (palette.indexOf(a.color) + 1) : '') +
      (palette.includes(a.background) ? '\\highlight' + (palette.indexOf(a.background) + 1) : '') +
      ['bold', 'italic', 'strike', 'underline']
        .map((k, i) => (a[k] ? ['\\b', '\\i', '\\strike', '\\ul'][i] : ''))
        .join('')
    const pieces = op.insert.split('\n')
    pieces.forEach((p, i) => {
      if (i) {
        ordered = a.list === 'ordered' ? ordered + 1 : 0
        const prefix =
          { checked: '[x] ', unchecked: '[ ] ', bullet: '• ', ordered: ordered + '. ' }[a.list] || ''
        out +=
          '{\\pard' +
          ({ right: '\\qr', center: '\\qc', justify: '\\qj' }[a.align] || '') +
          (a.blockquote ? '\\li480\\i' : '') +
          (a.header ? '\\b\\fs' + [0, 36, 30, 26, 25, 24, 23][a.header] : '\\fs24') +
          ' ' +
          escapeRTF(prefix) +
          line +
          '\\par}\n'
        line = ''
      }
      if (p) line += '{' + style + ' ' + escapeRTF(p) + '}'
    })
  }
  const bytes = strToU8((out + line + '}').replaceAll('\uFFFC', '\\u-4?'))
  if (!idx) return [new Blob([bytes], { type: 'application/rtf' }), '.rtf']
  const zip = { 'Folio.rtfd/TXT.rtf': bytes }
  for (const [name, data] of Object.entries(items)) zip['Folio.rtfd/' + name] = data
  return [new Blob([zipSync(zip, { level: 1 })], { type: 'application/zip' }), '.rtfd.zip']
}
