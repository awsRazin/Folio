import test from 'node:test'
import assert from 'node:assert/strict'
import { uid, starter, visibleNotes, blank } from '../src/model.js'
import { recognize, resize, box, translate } from '../src/geometry.js'
import { backup, parseBackup, restored } from '../src/storage.js'
import { unzipSync, zipSync, strToU8 } from 'fflate'
const series = (fn) => Array.from({ length: 121 }, (_, i) => fn(i / 120))
test('Recognize single strokes, including reverse and phase-shifted waves', () => {
  for (const [kind, pts] of Object.entries({
    Line: [
      [30, 30],
      [70, 70],
      [181, 179],
    ],
    Circle: series((t) => [200 + 80 * Math.cos(t * 2 * Math.PI), 200 + 80 * Math.sin(t * 2 * Math.PI)]),
    Ellipse: series((t) => [
      200 + 100 * Math.cos(t * 2 * Math.PI),
      140 + 53 * Math.sin(t * 2 * Math.PI),
    ]),
    Rectangle: [
      [20, 10],
      [220, 14],
      [220, 109],
      [20, 105],
      [19, 11],
    ],
    Square: [
      [10, 10],
      [109, 11],
      [108, 110],
      [9, 110],
      [10, 10],
    ],
    Triangle: [
      [30, 204],
      [128, 30],
      [230, 200],
      [31, 204],
    ],
    Diamond: [
      [210, 105],
      [110, 190],
      [10, 102],
      [111, 21],
      [210, 105],
    ],
    Sine: series((t) => [410 - 350 * t, 130 + 43 * Math.sin(4 * Math.PI * t + 0.4)]),
  })) {
    const match = recognize(pts, blank())
    assert.equal(match?.type, kind, kind)
    if (kind === 'Sine') assert.ok(Math.abs(match.cycles - 2) < 0.05)
  }
  assert.equal(
    recognize(
      [
        [0, 0],
        [8, 10],
        [8, 0],
        [0, 0],
      ],
      blank(),
    ),
    undefined,
  )
  assert.equal(
    recognize(
      [
        [90, 60],
        [30, 98],
        [170, 20],
        [210, 220],
        [55, 160],
        [230, 230],
      ],
      blank(),
    ),
    undefined,
  )
})
test('Group translations stay on paper, resize handles preserve direction', () => {
  const marks = [
    {
      type: 'Arrow',
      pts: [
        [20, 10],
        [115, 80],
      ],
    },
    {
      type: 'Text',
      text: 'A',
      font: 30,
      pts: [
        [20, 50],
        [100, 90],
      ],
    },
  ]
  translate(marks, -30, 1000, blank())
  const b = box(marks.flatMap((m) => m.pts))
  assert.equal(b.x, 0)
  assert.equal(b.b, 864)
  resize([marks[0]], 1, [66, 710], blank(), false)
  assert.deepEqual(marks[0].pts[1], [66, 710])
})
test('Sort, pin, filter and search across typed notes, drawing labels and PDF names', () => {
  const lib = starter(),
    n = lib.notes[1]
  n.pages[0].marks.push({
    type: 'Text',
    text: 'Gravity',
    pts: [
      [20, 20],
      [80, 55],
    ],
  })
  n.pages[0].pdf = { name: 'Physics.PDF', index: 1, id: uid() }
  assert.equal(visibleNotes(lib, 'all', '')[0].pin, true)
  assert.deepEqual(visibleNotes(lib, n.folder, 'physics gravity priority'.replace('priority', 'week')), [
    n,
  ])
  n.trash = Date.now()
  assert.deepEqual(visibleNotes(lib, 'trash', 'gravity'), [n])
  assert.equal(visibleNotes(lib, 'all', 'gravity').length, 0)
})
test('A web backup restores drawings, attachments and inline images. Merge keeps existing IDs and remaps incoming files.', async () => {
  const lib = starter(),
    img = uid(),
    pdf = uid(),
    n = lib.notes[0]
  n.pages[0].pdf = { name: 'Handout', index: 1, id: pdf }
  n.ops.unshift({ insert: { media: img } })
  n.pages[0].marks.push({
    type: 'Image',
    src: img,
    pts: [
      [50, 60],
      [130, 145],
    ],
  })
  const files = new Map([
    [pdf, new Blob(['%PDF-1.7'])],
    [img, new Blob([new Uint8Array([137, 80, 78, 71])])],
  ])
  const data = new Uint8Array(await (await backup(lib, (id) => files.get(id))).arrayBuffer())
  const pack = parseBackup(data)
  assert.deepEqual(pack.lib, lib)
  const merged = restored(lib, pack, true)
  assert.equal(merged.lib.notes.length, 8)
  assert.equal(merged.lib.folders.length, 3)
  assert.equal(new Set(merged.lib.notes.map((n) => n.id)).size, 8)
  const next = merged.lib.notes[0]
  assert.notEqual(next.id, n.id)
  assert.notEqual(next.pages[0].pdf.id, pdf)
  assert.equal(next.pages[0].marks.at(-1).src, next.ops[0].insert.media)
  assert.equal(merged.files.size, 2)
  assert.equal(restored(lib, pack, false).lib.notes.length, 4)
  const broken = unzipSync(data)
  delete broken['files/' + pdf]
  assert.throws(() => parseBackup(zipSync(broken)), /missing or invalid/)
  assert.throws(
    () => parseBackup(zipSync({ 'library.json': strToU8('{"version":100}') })),
    /incompatible/,
  )
})
