import { Writing } from './writing.js'
import { Drawing } from './drawing.js'
import { note, visibleNotes, clone, plain, label, uid } from './model.js'
import { openLibrary, persist, backup, parseBackup, restored, previousLibrary } from './storage.js'
import { download, importPhoto, importPDF, exportPDF, richExport } from './media.js'
import {
  $,
  btn,
  icon,
  menu,
  ask,
  promptText,
  hide,
  run,
  error,
  esc,
  spacer,
  divider,
  pickFile,
  toast,
  initUI,
} from './ui.js'
import './styles.css'

let lib,
  current,
  drawing,
  writing,
  collection = 'all',
  focus = false,
  busy = false,
  dirty = false,
  failed = false,
  rev = 0,
  timer,
  dragNote
let saved = 'Saved on this device'
const isNarrow = () => matchMedia('(max-width: 1190px)').matches
const isMobile = () => matchMedia('(max-width: 910px)').matches
const folder = (id) => lib.folders.find((f) => f.id === id)
const named = (id) =>
  folder(id)?.name || { all: 'All Notes', stars: 'Favorites', trash: 'Trash' }[id] || 'All Notes'
const option = (on) => (on ? 'chosen' : '')
const report = (e) => {
  saved = 'Save failed'
  failed = true
  updateStatus()
  error(e)
}
const dateShort = (d) =>
  new Date(d).toDateString() === new Date().toDateString()
    ? new Date(d).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })
    : new Date(d).toLocaleDateString([], { month: 'short', day: 'numeric' })
const longDate = (d) =>
  new Date(d).toLocaleDateString([], { day: 'numeric', month: 'long', year: 'numeric' }) +
  '   ·   ' +
  new Date(d).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })
function schedule() {
  dirty = true
  rev++
  saved = 'Saving…'
  updateStatus()
  clearTimeout(timer)
  timer = setTimeout(() => run(flush), 230)
}
async function flush() {
  clearTimeout(timer)
  if (!lib || !dirty) return
  const version = rev
  try {
    await persist(lib)
    if (version === rev) {
      dirty = false
      failed = false
      saved = 'Saved on this device'
      updateStatus()
    }
  } catch (e) {
    report(e)
    throw e
  }
}
function updateStatus() {
  const el = $('#save-state')
  el.innerHTML = icon(failed ? 'circle-alert' : 'circle-check', 15) + esc(saved)
  el.className = failed ? 'danger' : ''
  const small = $('#miniStatus')
  if (small) {
    small.title = saved
    small.setAttribute('aria-label', saved)
    small.innerHTML = icon(failed ? 'circle-alert' : 'circle-check', 15)
    small.className = el.className
  }
}
function info() {
  if (!current) return
  const s = plain(current)
  $('#counts').textContent = (s ? s.split(/\s+/).length : 0) + ' words   ·   ' + s.length + ' characters'
  $('#date').innerHTML = icon('calendar-days', 14) + '<span>' + esc(longDate(current.edited)) + '</span>'
}
function changed(touch = true) {
  if (!current) return
  if (touch) current.edited = Date.now()
  schedule()
  if (!current.draw || touch) info()
  list()
  document.title = label(current) + ' — Folio'
}
function theme() {
  document.documentElement.dataset.theme = lib.theme
  $('#appearance').innerHTML = btn(
    'theme',
    { system: 'contrast', dark: 'moon', light: 'sun' }[lib.theme],
    'Appearance',
  )
}
function sidebar() {
  const count = (id) =>
    lib.notes.filter((n) =>
      id === 'trash'
        ? n.trash
        : !n.trash && (id === 'all' || (id === 'stars' && n.star) || id === n.folder),
    ).length
  const link = (id, key) =>
    '<div class="row ' +
    option(id === collection) +
    '" data-dest="' +
    id +
    '">' +
    btn(
      'filter:' + id,
      key,
      named(id),
      '<span>' + esc(named(id)) + '</span><small>' + count(id) + '</small>',
      'navbtn',
      collection === id ? 'aria-current="true"' : '',
    ) +
    (folder(id)
      ? btn('folder:' + id, 'ellipsis', 'Folder options for ' + named(id), '', 'folderMore')
      : '') +
    '</div>'
  $('#collections').innerHTML =
    link('all', 'files') +
    link('stars', 'star') +
    link('trash', 'trash-2') +
    '<div class="caption">Folders' +
    btn('newFolder', 'plus', 'New folder') +
    '</div>' +
    lib.folders.map((f) => link(f.id, 'folder')).join('')
  $('#collection').textContent = named(collection)
  $('#collection').title = named(collection)
}
function list() {
  const query = $('#search').value
  const filtered = visibleNotes(lib, collection, query)
  let lastPinned = false
  const markup = filtered
    .map((n, i) => {
      const title = label(n),
        folderName = folder(n.folder)?.name || ''
      const text = plain(n)
      const preview =
        n.draw && n.pages.some((p) => p.pdf || p.marks.length)
          ? n.pages.length +
            ' ' +
            (n.pages.some((p) => p.pdf) ? 'slide' : 'drawing page') +
            (n.pages.length === 1 ? '' : 's')
          : text || 'No text'
      const section =
        collection === 'trash'
          ? ''
          : n.pin && i === 0
            ? '<div class="caption">' + icon('pin', 13) + 'Pinned</div>'
            : !n.pin && (!i || lastPinned)
              ? '<div class="caption">Notes</div>'
              : ''
      lastPinned = n.pin
      return (
        section +
        '<button class="tile ' +
        option(current === n) +
        '" ' +
        (n.trash ? '' : 'draggable="true"') +
        ' data-id="' +
        n.id +
        '" data-act="open:' +
        n.id +
        '" ' +
        (current === n ? 'aria-current="true"' : '') +
        '><div class="tileTitle"><strong>' +
        esc(title) +
        '</strong>' +
        (n.star ? icon('star', 14) : '') +
        (n.draw ? icon('pencil', 14) : '') +
        '</div><span class="preview">' +
        esc(preview.slice(0, 160)) +
        '</span><div class="meta">' +
        (folderName ? icon('folder', 13) + '<span>' + esc(folderName) + '</span>' : '') +
        '<time>' +
        esc(dateShort(n.edited)) +
        '</time></div></button>'
      )
    })
    .join('')
  $('#results').innerHTML =
    markup ||
    '<div class="noresults">' +
      icon('search', 25) +
      '<p>' +
      (query ? 'No matching notes' : 'No notes here') +
      '</p>' +
      btn(
        query ? 'clear' : 'new',
        query ? 'x' : 'plus',
        query ? 'Clear search' : 'New note',
        query ? 'Clear search' : 'New note',
      ) +
      '</div>'
}
function top() {
  const n = current
  const start =
    btn('library', 'panel-left', 'Show library', '', 'showLibrary') +
    (n
      ? btn(
          'move',
          n.folder ? 'folder' : 'inbox',
          'Move to folder',
          '<span>' + esc(named(n.folder || 'all')) + '</span>',
          'crumb',
          n.trash ? 'disabled' : '',
        )
      : '') +
    (n?.draw ? '<span id="miniStatus" role="status"></span>' : '') +
    spacer
  $('#top').innerHTML =
    start +
    (n
      ? (n.trash
          ? btn('trash', 'archive-restore', 'Restore note', 'Restore', 'primary')
          : '<div class="switch">' +
            btn(
              'text',
              'text-align-start',
              'Text',
              'Text',
              option(!n.draw),
              'aria-pressed="' + !n.draw + '"',
            ) +
            btn('draw', 'pen-line', 'Draw', 'Draw', option(n.draw), 'aria-pressed="' + n.draw + '"') +
            '</div>' +
            btn(
              'pin',
              'pin',
              n.pin ? 'Unpin' : 'Pin',
              '',
              'pin ' + option(n.pin),
              'aria-pressed="' + n.pin + '"',
            ) +
            btn(
              'star',
              'star',
              n.star ? 'Remove favorite' : 'Favorite',
              '',
              'star ' + option(n.star),
              'aria-pressed="' + n.star + '"',
            ) +
            btn('export', 'share', 'Export note', '', 'headExport')) +
        btn('more', 'ellipsis', 'Note options') +
        divider +
        btn('focus', focus ? 'minimize-2' : 'maximize-2', focus ? 'Exit focus mode' : 'Focus mode')
      : '')
  updateStatus()
}
function display(n, remember = true) {
  if (drawing.note) drawing.exit()
  current = n
  if (!n && focus) toggleFocus()
  if (!n) document.title = 'Folio — Notes & Drawing'
  $('#note').hidden = !n
  $('#empty').hidden = !!n
  $('#main').classList.toggle('drawing', !!n?.draw)
  $('#main').classList.toggle('trashed', !!n?.trash)
  if (n) {
    lib.current = n.id
    $('#title').value = n.title
    $('#title').readOnly = !!n.trash
    $('#writing').hidden = n.draw
    $('#sketch').hidden = !n.draw
    if (n.draw) drawing.enter(n)
    else writing.open(n)
    document.title = label(n) + ' — Folio'
    info()
    if (remember) schedule()
  } else {
    $('#empty').innerHTML =
      icon('notebook-pen', 36) +
      '<h2>' +
      esc(named(collection)) +
      '</h2><p>No notes in this collection.</p>' +
      btn('new', 'square-pen', 'New note', 'New note', 'primary')
  }
  sidebar()
  top()
  list()
  $('#results .chosen')?.scrollIntoView({ block: 'nearest' })
}
function mode(draw) {
  if (!current || current.draw === draw) return
  document.activeElement?.blur()
  current.draw = draw
  display(current)
  if (draw) drawing.stage.focus({ preventScroll: true })
  else writing.q.focus({ preventScroll: true })
}
function drawers(which = '') {
  document.body.dataset.drawer = which
}
function toggleFocus() {
  focus = !focus
  document.body.classList.toggle('focus', focus)
  drawers()
  top()
}
function create(n) {
  const f = folder(collection)
  if (f) n.folder = f.id
  if (collection === 'stars') n.star = true
  if (collection === 'trash') collection = 'all'
  $('#search').value = ''
  lib.notes.unshift(n)
  display(n)
  drawers()
  if (!n.draw) {
    $('#title').focus()
    $('#title').select()
  }
}
function chooseFilter(id) {
  collection = id
  $('#search').value = ''
  const notes = visibleNotes(lib, id, '')
  display(notes.includes(current) ? current : notes[0] || null)
  if (isMobile()) drawers('list')
  else drawers('')
}
function moveTo(n, id) {
  const f = folder(id)
  n.folder = f?.id || null
  if (n === current && folder(collection) && collection !== id) collection = 'all'
  sidebar()
  top()
  list()
  schedule()
  toast('Moved to ' + (f?.name || 'All Notes'))
}
function trash() {
  const n = current
  if (!n) return
  if (n.trash) {
    n.trash = 0
    collection = 'all'
    $('#search').value = ''
    display(n)
    toast('Note restored')
    return
  }
  n.trash = Date.now()
  display(visibleNotes(lib, collection, $('#search').value)[0] || null)
  schedule()
  toast('Moved to Trash', 4800, 'Undo', () => {
    n.trash = 0
    collection = 'all'
    display(n)
  })
}
async function deleteNote() {
  if (!current?.trash) return
  if (
    !(await ask('Delete permanently?', {
      body: '<p>This removes “' + esc(label(current)) + '” from your library. You cannot undo this.</p>',
      choices: [['delete', 'Delete note', 'danger']],
    }))
  )
    return
  lib.notes = lib.notes.filter((n) => n !== current)
  if (!lib.notes.length) lib.notes.push(note())
  lib.current = lib.notes[0].id
  display(visibleNotes(lib, 'trash', '')[0] || null)
  schedule()
}
async function folderAction(action, id) {
  const f = folder(id)
  if (action === 'remove') {
    if (
      !(await ask('Remove folder?', {
        body: '<p>The notes in “' + esc(f.name) + '” will stay in All Notes.</p>',
        choices: [['yes', 'Remove folder', 'danger']],
      }))
    )
      return
    lib.notes.forEach((n) => {
      if (n.folder === id) n.folder = null
    })
    lib.folders = lib.folders.filter((x) => x !== f)
    chooseFilter('all')
    schedule()
    return
  }
  const name = await promptText(f ? 'Rename folder' : 'New folder', f?.name)
  if (!name) return
  const names = [
    'All Notes',
    'Favorites',
    'Trash',
    ...lib.folders.filter((g) => g !== f).map((g) => g.name),
  ]
  if (names.some((s) => s.toLowerCase() === name.toLowerCase()))
    return toast('That folder name is already in use.')
  if (f) f.name = name
  else {
    const next = { id: uid(), name }
    lib.folders.push(next)
    chooseFilter(next.id)
  }
  sidebar()
  top()
  list()
  schedule()
}
function pickMove(b) {
  menu(
    b,
    [
      ['all', 'inbox', 'All Notes'],
      ...lib.folders.map((f) => [f.id, 'folder', f.name]),
      null,
      ['new', 'folder-plus', 'New folder'],
    ],
    async (id) => {
      const n = current
      if (id === 'new') {
        const count = lib.folders.length
        await folderAction('new')
        if (lib.folders.length === count) return
        id = lib.folders.at(-1).id
        moveTo(n, id)
        display(n)
        return
      }
      moveTo(n, id)
    },
  )
}
async function progress(start, fn) {
  if (busy) return
  busy = true
  toast(start, 0)
  try {
    const end = await fn()
    if (end) toast(end)
    else $('#toast').hidden = true
  } finally {
    busy = false
  }
}
async function pdf(blob, insert) {
  const from = current
  await progress('Opening PDF…', async () => {
    const pages = await importPDF(blob, (i, total) => toast('Reading slide ' + i + ' of ' + total, 0))
    if (insert && from === current && current?.draw && !current.trash) drawing.insert(pages)
    else create({ ...note(blob.name.replace(/\.pdf$/i, '')), draw: true, pages })
    return 'Imported ' + pages.length + (pages.length === 1 ? ' page' : ' pages')
  })
}
function selectPDF(insert = false) {
  pickFile('#pdfInput', null, (f) => pdf(f, insert))
}
async function image(blob, pos) {
  if (!current || current.trash) return
  const from = current
  const id = await importPhoto(blob)
  if (current !== from || current.trash) return
  if (from.draw) await drawing.addPicture(id, pos)
  else writing.add(id)
}
function selectPhoto() {
  pickFile('#photoInput', null, (f) => image(f))
}
async function paste() {
  try {
    for (const item of await navigator.clipboard.read())
      for (const type of item.types)
        if (type.startsWith('image/')) return image(await item.getType(type))
  } catch {}
  toast('Paste a copied picture with Ctrl+V, or choose Add image.')
}
function safeName(n) {
  return label(n)
    .replace(/[/\\:*?"<>|\x00-\x1f]/g, '_')
    .slice(0, 95)
}
async function exportNote(type) {
  const n = clone(current),
    name = safeName(n)
  await progress('Preparing export…', async () => {
    if (type === 'pdf') {
      const blob = await exportPDF(n.pages, (i, total) =>
        toast('Exporting page ' + i + ' of ' + total, 0),
      )
      download(blob, name + '.pdf')
    } else if (type === 'rich') {
      const [blob, ext] = await richExport(n, label(n))
      download(blob, name + ext)
    } else
      download(
        new Blob([[n.title, plain(n)].filter(Boolean).join('\n\n')], {
          type: 'text/plain;charset=utf-8',
        }),
        name + '.txt',
      )
    return 'Export ready'
  })
}
function exportMenu(b) {
  menu(
    b,
    [
      ['pdf', 'file-down', 'Annotated PDF'],
      ['rich', 'type', 'Rich text', 'Ctrl+Shift+E'],
      ['txt', 'file-text', 'Plain text'],
    ],
    exportNote,
  )
}
async function backupNow() {
  await progress('Packing your notes and files…', async () => {
    const zip = await backup(lib)
    download(zip, 'Folio-Linux-' + new Date().toISOString().slice(0, 10) + '.zip')
    return 'Backup ready. Keep the ZIP in a safe place.'
  })
}
async function recover(f) {
  if (f.size > 530 * 1024 * 1024) throw Error('Choose a Folio backup smaller than 530 MB.')
  const pack = parseBackup(new Uint8Array(await f.arrayBuffer()))
  const { notes, folders } = pack.lib
  const choice = await ask('Restore this backup?', {
    body:
      '<p><b>' +
      notes.length +
      ' notes · ' +
      folders.length +
      ' folders · ' +
      pack.files.size +
      ' files</b></p><p>Merge adds copies alongside your notes. Replace swaps the entire library. You can undo your most recent restore.</p>',
    choices: [
      ['replace', 'Replace', 'danger'],
      ['merge', 'Merge'],
    ],
  })
  if (!choice) return
  if (
    choice === 'replace' &&
    !(await ask('Replace all current notes?', {
      body: '<p>Only the notes and files from this backup will appear in your library.</p>',
      choices: [['yes', 'Replace library', 'danger']],
    }))
  )
    return
  await flush()
  const data = restored(lib, pack, choice === 'merge')
  await swap(data)
}
async function swap({ lib: next, files }) {
  $('#workspace').inert = true
  try {
    await persist(next, files, true)
    lib = next
    collection = 'all'
    $('#search').value = ''
    theme()
    const active = lib.notes.find((n) => n.id === lib.current) || lib.notes[0]
    if (active.trash) collection = 'trash'
    drawers()
    display(active, false)
    toast('Library restored')
  } finally {
    $('#workspace').inert = false
  }
}
async function backups() {
  const previous = await previousLibrary()
  const result = await ask('Back up & restore', {
    body:
      '<p>Your ' +
      lib.notes.length +
      ' notes are stored on this computer. Save a ZIP before changing devices or removing Folio. Backups work with Folio for Linux and Folio Web.</p><p>The ZIP includes every note, folder, drawing, image and original PDF, including notes in Trash. It is not encrypted.</p>' +
      (previous
        ? '<button value="undo" class="btn secondary">' + icon('undo-2') + ' Undo last restore</button>'
        : ''),
    choices: [
      ['restore', 'Restore ZIP', 'secondary'],
      ['backup', 'Save backup'],
    ],
  })
  if (result === 'backup') return backupNow()
  if (result === 'restore') pickFile('#upload', '.zip,application/zip', recover)
  if (
    result === 'undo' &&
    (await ask('Undo the last restore?', {
      body: '<p>Replace this library with the copy saved just before the last restore?</p>',
      choices: [['yes', 'Undo restore']],
    }))
  ) {
    await flush()
    await swap({ lib: previous })
  }
}

function footer() {
  const about = btn('about', 'circle-check', 'About Folio for Linux', 'Offline ready')
  $('#availability').innerHTML = about
  $('#settings').innerHTML =
    btn('backup', 'database-backup', 'Back up & restore', 'Back up & restore') +
    about +
    btn('help', 'circle-help', 'Help & shortcuts', 'Help & shortcuts')
}
function about() {
  return ask('Folio for Linux 1.3', {
    body: '<p>Folio works offline, including PDF import and export. Your library stays in your Linux user account.</p><p>Save a ZIP in Back up & restore to move your notes between Folio for Linux and Folio Web. The two libraries are independent.</p><p>Press F11 to present in full screen. Use Ctrl+O to import slides and L in Draw to toggle the laser.</p>',
    choices: [],
    cancel: 'Close',
  })
}
function help() {
  const keys = [
    ['New note / new folder', 'Ctrl+N / Ctrl+Shift+N'],
    ['Find notes / open PDF', 'Ctrl+F / Ctrl+O'],
    ['Text or Draw / focus', 'Ctrl+Shift+K / Ctrl+Shift+F'],
    ['Bold / italic / underline', 'Ctrl+B / Ctrl+I / Ctrl+U'],
    ['Checklist / strike', 'Ctrl+Shift+L / Ctrl+Shift+X'],
    ['Body / heading / subheading', 'Ctrl+0 / Ctrl+1 / Ctrl+2'],
    ['Select / text box / laser', 'V / T / L'],
    ['Return to the pen or stop laser', 'Esc'],
    ['Previous / next slide', 'Page Up / Down'],
    ['Add to selection', 'Shift + click'],
    ['Select over an image', 'Alt + drag'],
    ['Nudge selection', 'Arrows'],
    ['Undo / redo', 'Ctrl+Z / Ctrl+Shift+Z'],
    ['Duplicate / favorite / pin', 'Ctrl+D / Ctrl+Shift+D / Ctrl+Shift+P'],
    ['Export rich text', 'Ctrl+Shift+E'],
  ]
  return ask('Using Folio', {
    body:
      '<p>Scroll along the toolbar for more tools. In Draw, use the wand for single-stroke shapes. Use Pan to zoom or pinch with two fingers. The laser never becomes part of the page.</p><p>Use F11 for full screen. Press Ctrl+Q to save and quit.</p>' +
      keys
        .map(
          ([label, keys]) =>
            '<div class="keyrow"><span>' + label + '</span><kbd>' + keys + '</kbd></div>',
        )
        .join(''),
    choices: [],
    cancel: 'Done',
  })
}
async function action(id, el) {
  if (el.closest('#sketch')) {
    if (!current?.trash) return drawing.action(id, el)
    return
  }
  if (el.closest('#format')) {
    if (!current?.trash) return writing.action(id, el)
    return
  }
  const [key, arg] = id.split(':')
  switch (key) {
    case 'new':
      return create(note())
    case 'filter':
      return chooseFilter(arg)
    case 'open':
      display(lib.notes.find((n) => n.id === arg))
      drawers()
      return
    case 'clear':
      $('#search').value = ''
      list()
      return
    case 'newFolder':
      return folderAction('new')
    case 'folder':
      return menu(
        el,
        [
          ['rename', 'folder-pen', 'Rename folder'],
          ['remove', 'trash-2', 'Remove folder', '', true],
        ],
        (v) => folderAction(v, arg),
      )
    case 'library':
      if (focus) toggleFocus()
      else drawers(isMobile() ? 'list' : 'nav')
      return
    case 'nav':
      drawers('nav')
      return
    case 'sort':
      return menu(
        el,
        [
          ['edited', 'clock-3', 'Last edited'],
          ['created', 'calendar-days', 'Date created'],
          ['title', 'type', 'Title'],
        ].map(([v, k, name]) => [v, lib.sort === v ? 'check' : k, name]),
        (v) => {
          lib.sort = v
          schedule()
          list()
        },
      )
    case 'theme':
      return menu(
        el,
        ['system', 'light', 'dark'].map((t, i) => [
          t,
          lib.theme === t ? 'check' : ['sun-moon', 'sun', 'moon'][i],
          ['System', 'Light', 'Dark'][i],
        ]),
        (v) => {
          lib.theme = v
          theme()
          schedule()
        },
      )
    case 'import':
      return selectPDF(false)
    case 'backup':
      return backups()
    case 'about':
      return about()
    case 'help':
      return help()
    case 'focus':
      return toggleFocus()
  }
  if (!current) return
  if (key === 'trash') return trash()
  if (key === 'delete') return deleteNote()
  if (key === 'more')
    return menu(
      el,
      current.trash
        ? [
            ['trash', 'archive-restore', 'Restore note'],
            ['delete', 'trash', 'Delete permanently', '', true],
          ]
        : [
            ['pin', 'pin', current.pin ? 'Unpin' : 'Pin', 'Ctrl+Shift+P'],
            ['star', 'star', current.star ? 'Remove favorite' : 'Favorite', 'Ctrl+Shift+D'],
            ['duplicate', 'copy', 'Duplicate', 'Ctrl+D'],
            ['move', 'folder-input', 'Move to folder'],
            ['paste', 'clipboard-paste', 'Paste image'],
            null,
            ['export', 'share', 'Export note'],
            ['backup', 'database-backup', 'Back up & restore'],
            ['help', 'circle-help', 'Help & shortcuts'],
            null,
            ['trash', 'trash-2', 'Move to Trash', 'Ctrl+Backspace', true],
          ],
      (v) => action(v, el),
    )
  if (current.trash) return
  switch (key) {
    case 'text':
    case 'draw':
      return mode(key === 'draw')
    case 'pin':
    case 'star':
      current[key] = !current[key]
      sidebar()
      top()
      changed(false)
      return
    case 'duplicate': {
      const next = {
        ...clone(current),
        id: uid(),
        edited: Date.now(),
        created: Date.now(),
        title: label(current) + ' copy',
        pin: false,
      }
      create(next)
      return
    }
    case 'paste':
      return paste()
    case 'export':
      return exportMenu(el)
    case 'move':
      return pickMove(el)
  }
}
function keys(e) {
  if ($('#dialog').open || e.isComposing) return
  const k = e.key.toLowerCase(),
    cmd = e.metaKey || e.ctrlKey,
    shift = e.shiftKey
  const input = e.target.matches('input,textarea')
  const call = (fn) => {
    e.preventDefault()
    e.stopPropagation()
    hide()
    run(fn)
  }
  if (k === 'escape' && document.body.dataset.drawer) return call(() => drawers())
  if (cmd && k === 'f' && !shift)
    return call(() => {
      if (focus) toggleFocus()
      if (isMobile()) drawers('list')
      $('#search').focus()
      $('#search').select()
    })
  if (cmd && k === 'o') return call(() => selectPDF())
  if (cmd && k === 'n') return call(() => (shift ? folderAction('new') : create(note())))
  if (!current) return
  if (cmd && shift && k === 'f') return call(toggleFocus)
  if (cmd && (k === 'backspace' || k === 'delete') && !input && !e.target.isContentEditable)
    return call(trash)
  if (current.trash) return
  if (cmd && shift && k === 'k') return call(() => mode(!current.draw))
  if (cmd && shift && k === 'e') return call(() => exportNote('rich'))
  if (!input && current.draw && drawing.key(e)) return call(() => {})
  if (cmd && (k === 'd' || (k === 'p' && shift)))
    return call(() => action(k === 'd' ? (shift ? 'star' : 'duplicate') : 'pin'))
  if (!current.draw && !input && cmd) {
    if (shift && (k === 'l' || k === 'x'))
      return call(() => writing.format(k === 'l' ? 'unchecked' : 'strike'))
    if (['0', '1', '2'].includes(k)) return call(() => writing.format('header', Number(k) || false))
  }
  if (k === 'escape' && focus) return call(toggleFocus)
}
function bind() {
  initUI()
  $('#create').innerHTML =
    btn('new', 'square-pen', 'New note', 'New Note' + spacer + '<kbd>Ctrl+N</kbd>', 'primary') +
    btn('import', 'file-up', 'Import PDF', 'Import PDF' + spacer + '<kbd>Ctrl+O</kbd>', 'pdf')
  $('#openNav').innerHTML = btn('nav', 'menu', 'Folders and settings')
  $('#sort').innerHTML = btn('sort', 'arrow-up-down', 'Sort notes')
  $('#searchIcon').innerHTML = icon('search', 17)
  $('#listActions').innerHTML =
    btn('new', 'square-pen', 'New note', 'New Note', 'primary') +
    btn('import', 'file-up', 'Import PDF', 'Import PDF') +
    btn('backup', 'database-backup', 'Back up & restore')
  $('#search').oninput = list
  $('#scrim').onclick = () => drawers()
  document.body.addEventListener('click', (e) => {
    const el = e.target.closest('[data-act]')
    if (el && !el.closest('#dialog')) run(() => action(el.dataset.act, el))
  })
  $('#title').oninput = (e) => {
    current.title = e.target.value
    changed()
  }
  $('#title').onkeydown = (e) => {
    if (e.key === 'Enter') {
      e.preventDefault()
      if (current.draw) drawing.stage.focus()
      else writing.q.focus()
    }
  }
  document.addEventListener('keydown', keys, true)
  document.addEventListener(
    'paste',
    (e) => {
      if ($('#dialog').open || !current || current.trash) return
      const photo = Array.from(e.clipboardData.files).find((f) => f.type.startsWith('image/'))
      if (photo) {
        e.preventDefault()
        e.stopPropagation()
        run(() => image(photo))
      }
    },
    true,
  )
  document.addEventListener('dragstart', (e) => {
    const tile = e.target.closest('[data-id]')
    if (tile?.classList.contains('tile')) {
      dragNote = lib.notes.find((n) => n.id === tile.dataset.id)
      e.dataTransfer.setData('text/folio-note', dragNote.id)
      e.dataTransfer.effectAllowed = 'move'
    }
  })
  const clearDrop = () =>
    document.querySelectorAll('.dropping').forEach((el) => el.classList.remove('dropping'))
  document.addEventListener(
    'dragover',
    (e) => {
      clearDrop()
      const row = e.target.closest('[data-dest]')
      if (dragNote && row) {
        e.preventDefault()
        row.classList.add('dropping')
      } else if (e.dataTransfer.types.includes('Files')) {
        e.preventDefault()
        $('#main').classList.add('dropping')
      }
    },
    true,
  )
  document.addEventListener('dragleave', clearDrop)
  document.addEventListener('dragend', () => {
    dragNote = null
    clearDrop()
  })
  document.addEventListener(
    'drop',
    (e) => {
      clearDrop()
      if (dragNote) {
        e.preventDefault()
        const dest = e.target.closest('[data-dest]')?.dataset.dest
        if (dest === 'all' || folder(dest)) moveTo(dragNote, dest)
        else if (dest === 'stars') {
          dragNote.star = true
          sidebar()
          top()
          list()
          schedule()
        }
        dragNote = null
        return
      }
      const f = e.dataTransfer.files[0]
      if (!f) return
      e.preventDefault()
      e.stopPropagation()
      if ($('#dialog').open) return
      if (f.type === 'application/pdf' || /\.pdf$/i.test(f.name))
        run(() => pdf(f, !!e.target.closest('#sketch')))
      else if (f.type.startsWith('image/'))
        run(() => image(f, e.target.closest('#page') ? drawing.position(e) : undefined))
      else if (/\.zip$/i.test(f.name)) run(() => recover(f))
      else toast('Choose a photo, PDF or Folio Web backup.')
    },
    true,
  )
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) run(flush)
  })
  window.addEventListener('pagehide', () => run(flush))
  window.addEventListener('beforeunload', (e) => {
    if (dirty) {
      run(flush)
      if (failed) e.preventDefault()
    }
  })
  window.addEventListener('resize', () => {
    if (!isNarrow()) drawers()
  })
}
// The desktop window waits for pending IndexedDB writes before it closes.
function bindDesktop() {
  const bridge = window.webkit?.messageHandlers?.folio
  if (!bridge) return
  window.folioRequestClose = async () => {
    if (busy) {
      bridge.postMessage('busy')
      return
    }
    document.body.inert = true
    try {
      await flush()
      bridge.postMessage('saved')
    } catch {
      document.body.inert = false
      bridge.postMessage('failed')
    }
  }
  window.folioOpenPDF = async (path, name) => {
    try {
      const res = await fetch(path)
      if (!res.ok) throw Error('Could not read this PDF.')
      await pdf(new File([await res.blob()], name, { type: 'application/pdf' }), false)
    } catch (e) {
      error(e)
    } finally {
      bridge.postMessage('opened')
    }
  }
  bridge.postMessage('ready')
}
async function start() {
  lib = await openLibrary((message) => toast(message, 12000))
  writing = new Writing({ change: changed, photo: selectPhoto })
  drawing = new Drawing({
    onchange: changed,
    onphoto: selectPhoto,
    onpdf: () => selectPDF(true),
    onexport: () => exportNote('pdf'),
  })
  bind()
  footer()
  theme()
  const n = lib.notes.find((n) => n.id === lib.current) || lib.notes[0]
  if (n.trash) collection = 'trash'
  $('#workspace').hidden = false
  $('#loading').hidden = true
  display(n, false)
  updateStatus()
  bindDesktop()
}
start().catch((e) => {
  console.error(e)
  $('#loading').hidden = false
  $('#workspace').hidden = true
  $('#loading').textContent = 'Folio could not open its local library. ' + e.message
})
