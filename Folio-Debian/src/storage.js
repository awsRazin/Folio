import { openDB } from 'idb'
import { zipSync, unzipSync, strToU8, strFromU8 } from 'fflate'
import { z } from 'zod'
import { uid, clone, refs, stickers, papers, shapes, starter } from './model.js'
let db,
  revision = 0,
  queue = Promise.resolve()
export async function openLibrary(notify = () => {}) {
  db = await openDB('folio-web-v1', 1, {
    upgrade(d) {
      d.createObjectStore('library')
      d.createObjectStore('files')
    },
  })
  const found = await db.get('library', 'current')
  revision = found?.revision ?? 0
  if (found?.data?.version > 1) throw Error('This library needs a newer version of Folio.')
  if (usable(found?.data)) return found.data
  const previous = await db.get('library', 'previous')
  if (usable(previous?.data)) {
    await persist(previous.data)
    notify('Recovered your previous save. Please make a backup now.')
    return previous.data
  }
  if (found || previous) throw Error('Folio could not read the current or previous library.')
  const lib = starter()
  await persist(lib)
  return lib
}
function usable(lib) {
  return (
    lib?.version === 1 &&
    Array.isArray(lib.folders) &&
    Array.isArray(lib.notes) &&
    lib.notes.some((n) => n?.id === lib.current) &&
    lib.notes.every((n) => n && Array.isArray(n.ops) && Array.isArray(n.pages) && n.pages[n.page]?.marks)
  )
}
// WebKit can reject Blob writes, especially in private browser sessions.
// Store raw bytes in IndexedDB and create a Blob when reading an attachment.
const encode = async (blob) => ({ type: blob.type, bytes: await blob.arrayBuffer() })
export async function file(id) {
  const result = await db.get('files', id)
  return result?.bytes instanceof ArrayBuffer ? new Blob([result.bytes], { type: result.type }) : result
}
export async function putFile(blob) {
  const id = uid()
  await db.put('files', await encode(blob), id)
  return id
}
export function persist(lib, files = new Map(), remember = false) {
  const data = clone(lib)
  const run = async () => {
    const attachments = []
    for (const [key, blob] of files) attachments.push([key, await encode(blob)])
    const tx = db.transaction(['library', 'files'], 'readwrite')
    const store = tx.objectStore('library'),
      old = await store.get('current')
    if ((old?.revision ?? 0) !== revision) {
      await tx.done
      throw Error('Another instance changed this library. Back up your work, then reopen Folio.')
    }
    if (usable(old?.data)) store.put(old, 'previous')
    if (remember && old) store.put(old, 'before-restore')
    for (const [key, data] of attachments) tx.objectStore('files').put(data, key)
    store.put({ revision: revision + 1, data }, 'current')
    await tx.done
    revision++
  }
  const next = queue.then(run)
  queue = next.catch(() => {})
  return next
}
export async function previousLibrary() {
  return (await db.get('library', 'before-restore'))?.data
}
const id = z.string().uuid()
const media = z.union([id, z.enum(stickers)])
const number = z.number().min(-100000).max(100000)
const pt = z.union([z.tuple([number, number]), z.tuple([number, number, number])])
const hex = z.string().regex(/^#[a-f\d]{6}$/i)
const mark = z
  .object({
    type: z.enum([...shapes, 'Image', 'Text', 'Pen', 'Highlight']),
    pts: z.array(pt).min(1),
    color: hex.optional(),
    width: number.positive().optional(),
    src: media.optional(),
    text: z.string().optional(),
    bold: z.boolean().optional(),
    font: number.positive().optional(),
    cycles: number.optional(),
    phase: number.optional(),
    fill: z.boolean().optional(),
    vertices: z.array(pt).optional(),
  })
  .refine((m) => ['Pen', 'Highlight'].includes(m.type) || m.pts.length === 2)
  .refine((m) =>
    m.type === 'Image' ? !!m.src : m.type === 'Text' ? typeof m.text === 'string' : !!m.color,
  )
const attrs = z
  .object({
    bold: z.boolean(),
    italic: z.boolean(),
    underline: z.boolean(),
    strike: z.boolean(),
    blockquote: z.boolean(),
    header: z.number().int().min(1).max(6),
    list: z.enum(['bullet', 'ordered', 'checked', 'unchecked']),
    align: z.enum(['center', 'right', 'justify']),
    color: hex.catch(undefined),
    background: hex.catch(undefined),
    indent: z.number().int().min(1).max(9),
  })
  .partial()
const ops = z
  .array(z.object({ insert: z.union([z.string(), z.object({ media })]), attributes: attrs.optional() }))
  .min(1)
const page = z.object({
  paper: z.enum(papers),
  w: z.number().min(1).max(2500),
  h: z.number().min(1).max(3000),
  marks: z.array(mark),
  pdf: z.object({ id, name: z.string(), index: z.number().int().min(1) }).optional(),
})
const note = z.object({
  id,
  title: z.string(),
  folder: id.nullable(),
  ops,
  pages: z.array(page).min(1),
  page: z.number().int().nonnegative(),
  draw: z.boolean(),
  pin: z.boolean(),
  star: z.boolean(),
  edited: z.number(),
  created: z.number(),
  trash: z.number(),
})
const schema = z.object({
  version: z.literal(1),
  notes: z.array(note).min(1),
  folders: z.array(z.object({ id, name: z.string() })),
  current: id,
  sort: z.enum(['title', 'created', 'edited']),
  theme: z.enum(['light', 'dark', 'system']),
})
export async function backup(lib, read = file) {
  const data = clone(lib)
  const entries = { 'library.json': strToU8(JSON.stringify(data)) }
  const ids = new Set(data.notes.flatMap(refs))
  let total = entries['library.json'].length
  if (total > 512 * 1024 * 1024) throw Error('Library exceeds the 512 MB backup limit.')
  for (const key of ids) {
    const b = await read(key)
    if (!b) throw Error('A file is missing. Backup cancelled.')
    total += b.size
    if (total > 512 * 1024 * 1024)
      throw Error('Library exceeds the 512 MB backup limit. Export individual notes first.')
    entries['files/' + key] = [new Uint8Array(await b.arrayBuffer()), { level: 0 }]
  }
  return new Blob([zipSync(entries, { level: 2 })], { type: 'application/zip' })
}
export function parseBackup(bytes) {
  let total = 0
  const seen = new Set()
  const archive = unzipSync(bytes, {
    filter: (f) => {
      if (f.name !== 'library.json' && !/^files\/[a-f0-9-]{36}$/i.test(f.name)) return false
      if (seen.has(f.name)) throw Error('The backup has duplicate files.')
      seen.add(f.name)
      total += f.originalSize
      if (total > 512 * 1024 * 1024) throw Error('This backup is too large.')
      return true
    },
  })
  if (!archive['library.json']) throw Error('Select a Folio backup ZIP.')
  const result = schema.safeParse(JSON.parse(strFromU8(archive['library.json'])))
  if (!result.success) throw Error('Invalid or incompatible Folio backup.')
  const lib = result.data,
    files = new Map(),
    ids = new Set(lib.notes.map((n) => n.id)),
    folders = new Set(lib.folders.map((f) => f.id))
  if (ids.size !== lib.notes.length || folders.size !== lib.folders.length || !ids.has(lib.current))
    throw Error('Invalid library index.')
  const pdfs = new Set()
  for (const n of lib.notes) {
    if (n.page >= n.pages.length || (n.folder && !folders.has(n.folder)))
      throw Error('Invalid page or folder.')
    for (const p of n.pages) if (p.pdf) pdfs.add(p.pdf.id)
  }
  for (const ref of new Set(lib.notes.flatMap(refs))) {
    const b = archive['files/' + ref],
      pdf = pdfs.has(ref)
    if (
      !b ||
      (pdf
        ? !strFromU8(b.subarray(0, 1024), true).includes('%PDF-')
        : !((b[0] === 137 && b[1] === 80) || (b[0] === 255 && b[1] === 216)))
    )
      throw Error('The backup has missing or invalid attachments.')
    files.set(
      ref,
      new Blob([b], { type: pdf ? 'application/pdf' : b[0] === 137 ? 'image/png' : 'image/jpeg' }),
    )
  }
  return { lib, files }
}
// Remap every restored reference, even on replacement, so undo never
// depends on a blob overwritten by a different backup.
export function restored(current, pack, merge) {
  const incoming = clone(pack.lib),
    files = new Map(),
    map = new Map()
  const remap = (key) => {
    if (!map.has(key)) map.set(key, uid())
    return map.get(key)
  }
  for (const [key, blob] of pack.files) files.set(remap(key), blob)
  for (const f of incoming.folders) {
    const existing = merge && current.folders.find((g) => g.name === f.name)
    if (existing) map.set(f.id, existing.id)
    f.id = remap(f.id)
  }
  for (const n of incoming.notes) {
    n.id = remap(n.id)
    if (n.folder) n.folder = remap(n.folder)
    for (const op of n.ops) if (map.has(op.insert.media)) op.insert.media = remap(op.insert.media)
    for (const p of n.pages) {
      if (p.pdf) p.pdf.id = remap(p.pdf.id)
      for (const m of p.marks) if (m.src && !stickers.includes(m.src)) m.src = remap(m.src)
    }
  }
  incoming.current = remap(incoming.current)
  if (merge) {
    incoming.notes.push(...current.notes)
    incoming.folders = [
      ...new Map([...incoming.folders, ...current.folders].map((f) => [f.id, f])).values(),
    ]
    incoming.theme = current.theme
  }
  return { lib: incoming, files }
}
