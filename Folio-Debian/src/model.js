export const stickers =
  'sun flower heart lightning sprout peach coffee smiley rainbow book pencil shootingStar camera moon checkmark bow'.split(
    ' ',
  )
export const shapes = 'Line Arrow Rectangle Square Circle Ellipse Triangle Diamond Star Sine'.split(' ')
export const papers = ['Blank', 'Dotted', 'Lined', 'Grid']
export const colors = ['#222d35', '#2462d3', '#d83d33', '#098064', '#9149c0', '#eea52b']
export const uid = () => crypto.randomUUID()
export const clone = (v) => structuredClone(v)
export const blank = () => ({ w: 1120, h: 864, paper: 'Blank', marks: [] })
export const note = (title = '', folder = null, ops = [{ insert: '\n' }]) => ({
  id: uid(),
  title,
  folder,
  ops,
  pages: [blank()],
  page: 0,
  draw: false,
  pin: false,
  star: false,
  trash: 0,
  edited: Date.now(),
  created: Date.now(),
})
export const plain = (n) =>
  n.ops
    .map((o) => (typeof o.insert === 'string' ? o.insert : ''))
    .join('')
    .trim()
export const label = (n) =>
  n.title.trim() ||
  plain(n).split('\n')[0].slice(0, 80) ||
  n.pages.find((p) => p.pdf)?.pdf.name ||
  (n.pages.some((p) => p.marks.length)
    ? 'Drawing'
    : n.ops.some((o) => typeof o.insert === 'object')
      ? 'Image note'
      : 'Untitled')
export const refs = (n) =>
  [
    ...n.ops.map((o) => o.insert.media),
    ...n.pages.flatMap((p) => [p.pdf?.id, ...p.marks.map((m) => m.src)]),
  ].filter((s) => s && !stickers.includes(s))
export function visibleNotes(lib, collection, query) {
  const words = query.toLowerCase().trim().split(/\s+/)
  return lib.notes
    .filter((n) => {
      if (
        collection === 'trash'
          ? !n.trash
          : n.trash ||
            (collection === 'stars' && !n.star) ||
            (!['all', 'stars', 'trash'].includes(collection) && collection !== n.folder)
      )
        return false
      if (!query.trim()) return true
      const text = [
        n.title,
        plain(n),
        ...n.pages.map((p) => [p.pdf?.name, ...p.marks.map((m) => m.text)].join(' ')),
      ]
        .join(' ')
        .toLowerCase()
      return words.every((w) => text.includes(w))
    })
    .sort((a, b) =>
      collection === 'trash'
        ? b.trash - a.trash
        : b.pin - a.pin ||
          (lib.sort === 'title' ? label(a).localeCompare(label(b)) : b[lib.sort] - a[lib.sort]),
    )
}
export function starter() {
  const folders = ['Personal', 'Work', 'Ideas'].map((name) => ({ name, id: uid() }))
  const para = (text, attributes = {}) => [{ insert: text }, { insert: '\n', attributes }]
  const head = (t) => para(t, { header: 2 })
  const task = (t, on = false) => para(t, { list: on ? 'checked' : 'unchecked' })
  const start = note('Welcome to Folio', null, [
    ...para('A quiet place for your thoughts. Your notes save automatically on this device.'),
    ...head('Make it yours'),
    ...task('Open your first notebook', true),
    ...task('Write a note or paste a picture'),
    ...task('Switch to Draw and try the pen'),
    ...head('Teaching with slides'),
    { insert: 'Choose ' },
    { insert: 'Import PDF', attributes: { bold: true } },
    {
      insert:
        ' to open your slides. Write on a page or point with the laser. Only your annotations appear in the exported PDF.\n',
    },
    ...head('Keep a copy'),
    { insert: 'Use ' },
    { insert: 'Back up & restore', attributes: { bold: true } },
    { insert: ' to save your library to a file before changing devices.\n' },
  ])
  start.pin = true
  start.pages[0] = samplePage()
  const weekly = note('Weekly plan', folders[0].id, [
    ...para('What would make this a good week?'),
    ...head('Priorities'),
    ...task('Choose three priorities'),
    ...task('Block time for focused work'),
    ...head('Monday'),
    ...para(''),
    ...head('Tuesday'),
    ...para(''),
    ...head('Wednesday'),
    ...para(''),
    ...head('Thursday'),
    ...para(''),
    ...head('Friday'),
    ...para(''),
  ])
  const ideas = note('Project ideas', folders[2].id, [
    ...para('A place to collect sparks for the next project.'),
    ...head('The idea'),
    ...para(''),
    ...head('What to explore'),
    ...para(''),
    ...head('First experiment'),
    ...para(''),
  ])
  const meeting = note('Meeting notes', folders[1].id, [
    ...para('Date and attendees'),
    ...head('Agenda'),
    ...para('', { list: 'bullet' }),
    ...head('Decisions'),
    ...para(''),
    ...head('Next steps'),
    ...task(''),
  ])
  const notes = [start, weekly, ideas, meeting]
  notes.forEach((n, i) => {
    n.edited = n.created = Date.now() - i * 60000
  })
  return { version: 1, folders, notes, current: start.id, sort: 'edited', theme: 'system' }
}
function samplePage() {
  const marks = []
  function stroke(coords, color = '#395667', width = 5, type = 'Pen') {
    const pts = coords.map(([x, y]) => [x, y, 1])
    marks.push({ type, pts, color, width })
  }
  stroke([
    [54, 495],
    [135, 430],
    [222, 347],
    [259, 288],
    [308, 354],
    [381, 420],
    [445, 452],
  ])
  stroke([
    [360, 457],
    [422, 377],
    [469, 346],
    [538, 246],
    [564, 184],
    [587, 242],
    [651, 326],
    [760, 416],
  ])
  stroke([
    [564, 192],
    [581, 304],
    [607, 322],
    [580, 331],
    [618, 377],
    [605, 374],
    [691, 465],
  ])
  stroke([
    [668, 455],
    [739, 377],
    [818, 263],
    [876, 346],
    [932, 388],
    [1072, 523],
  ])
  stroke(
    [
      [96, 524],
      [222, 474],
      [354, 456],
      [505, 449],
      [690, 467],
      [875, 533],
      [1040, 557],
    ],
    '#779389',
  )
  stroke(
    [
      [76, 631],
      [209, 601],
      [309, 558],
      [384, 558],
      [449, 584],
      [527, 592],
      [590, 578],
      [717, 573],
      [868, 637],
      [994, 654],
    ],
    '#779389',
  )
  const pts = Array.from({ length: 100 }, (_, i) => [
    542 + Math.sin(i * 0.108) * (63 + i * 1.75),
    456 + i * 3.48,
    1,
  ])
  stroke(pts, '#71bcdd', 30, 'Highlight')
  stroke(pts, '#4d9bc5', 4)
  for (const [x, y, s] of [
    [122, 579, 0.76],
    [192, 550, 1.1],
    [265, 573, 0.62],
    [867, 583, 0.65],
    [952, 604, 1.04],
    [1027, 631, 0.72],
  ]) {
    stroke(
      [
        [x, y],
        [x, y - 160 * s],
      ],
      '#276659',
      6,
    )
    for (let k = 1; k < 5; k++)
      stroke(
        [
          [x - (14 + 8 * k) * s, y - (152 - 25 * k) * s],
          [x, y - (187 - 26 * k) * s],
          [x + (12 + 8 * k) * s, y - (153 - 25 * k) * s],
        ],
        '#276659',
        6,
      )
  }
  marks.push(
    {
      type: 'Image',
      src: 'sun',
      pts: [
        [802, 65],
        [961, 224],
      ],
    },
    {
      type: 'Image',
      src: 'camera',
      pts: [
        [77, 79],
        [196, 198],
      ],
    },
  )
  return { ...blank(), paper: 'Dotted', marks }
}
