import { shapes, stickers } from './model.js'
export const $ = (s) => document.querySelector(s)
export const esc = (t) =>
  String(t ?? '').replace(
    /[&<>"']/g,
    (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c],
  )
export function icon(key, size = 18) {
  const paths = FOLIO_ICONS[key]
  if (!paths) throw Error('Missing icon ' + key)
  return (
    '<svg aria-hidden="true" width="' +
    size +
    '" height="' +
    size +
    '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' +
    paths +
    '</svg>'
  )
}
export function btn(id, key, label, text = '', cls = '', attrs = '') {
  return (
    '<button type="button" class="btn ' +
    cls +
    '" data-act="' +
    esc(id) +
    '" title="' +
    esc(label) +
    '" aria-label="' +
    esc(label) +
    '" ' +
    attrs +
    '>' +
    (key ? icon(key) : '') +
    text +
    '</button>'
  )
}
export const divider = '<span class="divider"></span>'
export const spacer = '<span class="spacer"></span>'
export const shapeIcon = (t) =>
  ({
    Line: 'minus',
    Arrow: 'move-up-right',
    Triangle: 'triangle',
    Square: 'square',
    Circle: 'circle',
    Rectangle: 'rectangle-horizontal',
    Ellipse: 'circle',
    Diamond: 'diamond',
    Star: 'star',
    Sine: 'waves',
  })[t]
export const shapeName = (t) => (t === 'Sine' ? 'Sine wave' : t)
let timer
export function toast(text, ms = 3400, button, fn) {
  clearTimeout(timer)
  const el = $('#toast')
  el.textContent = text
  el.hidden = false
  if (button) {
    const b = document.createElement('button')
    b.textContent = button
    b.onclick = () => {
      el.hidden = true
      run(fn)
    }
    el.append(b)
  }
  if (ms) timer = setTimeout(() => (el.hidden = true), ms)
}
export function run(fn) {
  try {
    Promise.resolve(fn()).catch(error)
  } catch (e) {
    error(e)
  }
}
export function error(e) {
  console.error(e)
  toast(
    e?.name === 'QuotaExceededError'
      ? 'Storage full. Back up your notes to a file.'
      : e.message || 'Unable to complete that action.',
    6500,
  )
}
export function hide() {
  const p = $('#pop')
  p.hidden = true
  p.replaceChildren()
  p.onclick = null
}
export function pop(anchor, html, fn, cls = '') {
  const p = $('#pop'),
    r = anchor.getBoundingClientRect()
  hide()
  p.className = cls
  p.innerHTML = html
  p.hidden = false
  const b = p.getBoundingClientRect()
  p.style.left = Math.max(8, Math.min(r.left, innerWidth - b.width - 8)) + 'px'
  p.style.top =
    Math.max(
      8,
      Math.min(
        innerHeight - b.height - 8,
        r.bottom + b.height + 8 <= innerHeight ? r.bottom + 6 : r.top - b.height - 6,
      ),
    ) + 'px'
  p.onclick = (e) => {
    const el = e.target.closest('[data-option]')
    if (!el) return
    const value = el.dataset.option
    hide()
    run(() => fn(value))
  }
}
export function menu(anchor, items, fn) {
  pop(
    anchor,
    items
      .map((it) =>
        it === null
          ? '<hr>'
          : '<button data-option="' +
            esc(it[0]) +
            '" ' +
            (it[4] ? 'class="danger"' : '') +
            '>' +
            icon(it[1], 17) +
            '<span>' +
            esc(it[2]) +
            '</span>' +
            (it[3] ? '<kbd>' + esc(it[3]) + '</kbd>' : '') +
            '</button>',
      )
      .join(''),
    fn,
  )
}
export function pickShape(b, fn) {
  menu(
    b,
    shapes.map((s) => [s, shapeIcon(s), shapeName(s)]),
    fn,
  )
}
export function pickSticker(b, fn) {
  pop(
    b,
    stickers
      .map(
        (s) =>
          '<button data-option="' +
          s +
          '" title="' +
          s +
          '" aria-label="' +
          s +
          ' sticker"><img src="art/' +
          s +
          '.png" alt=""></button>',
      )
      .join(''),
    fn,
    'stickers',
  )
}
export function ask(
  title,
  {
    body = '',
    input,
    lines = false,
    placeholder = '',
    choices = [['ok', 'Save']],
    cancel = 'Cancel',
  } = {},
) {
  hide()
  const d = $('#dialog')
  if (d.open) return Promise.resolve(null)
  const field =
    input === undefined
      ? ''
      : lines
        ? '<textarea aria-label="' +
          esc(title) +
          '" autofocus rows="5" placeholder="' +
          esc(placeholder) +
          '"></textarea>'
        : '<input aria-label="' +
          esc(title) +
          '" type="text" autofocus placeholder="' +
          esc(placeholder) +
          '" autocomplete="off">'
  d.innerHTML =
    '<header><h2 id="dialogTitle">' +
    esc(title) +
    '</h2>' +
    btn('cancel', 'x', 'Close dialog') +
    '</header><div class="dialog-body">' +
    body +
    field +
    '</div><footer><button value="" class="btn">' +
    esc(cancel) +
    '</button>' +
    choices
      .map(
        ([id, name, cls]) =>
          '<button value="' +
          esc(id) +
          '" class="btn ' +
          (cls || 'primary') +
          '">' +
          esc(name) +
          '</button>',
      )
      .join('') +
    '</footer>'
  const editor = d.querySelector('input,textarea')
  if (editor) editor.value = input
  d.returnValue = ''
  d.onclick = (e) => {
    const b = e.target.closest('button')
    if (!b) return
    if (editor && b.value && !editor.value.trim()) {
      editor.focus()
      return
    }
    d.close(b.value)
  }
  d.onkeydown = (e) => {
    if (e.key === 'Enter' && editor && (!lines || e.ctrlKey || e.metaKey)) {
      e.preventDefault()
      if (editor.value.trim()) d.close('ok')
    }
  }
  d.showModal()
  if (editor) {
    editor.focus()
    editor.select()
  }
  return new Promise((res) => {
    d.onclose = () => {
      const value = d.returnValue
      res(value ? (editor ? editor.value.trim() : value) : null)
      d.replaceChildren()
    }
  })
}
export async function promptText(title, input = '', lines = false) {
  return ask(title, { input, lines, placeholder: lines ? 'Type your text…' : title })
}
export function pickFile(id, accept, fn) {
  const el = $(id)
  if (accept) el.accept = accept
  el.value = ''
  el.onchange = () => {
    const f = el.files[0]
    if (f) run(() => fn(f))
  }
  el.click()
}
export function initUI() {
  document.addEventListener(
    'pointerdown',
    (e) => {
      if (!$('#pop').contains(e.target)) hide()
    },
    true,
  )
  window.addEventListener('resize', hide)
  document.addEventListener(
    'keydown',
    (e) => {
      if (e.key === 'Escape' && !$('#pop').hidden) {
        hide()
        e.preventDefault()
        e.stopPropagation()
      }
    },
    true,
  )
  for (const strip of document.querySelectorAll('.strip')) {
    strip.addEventListener(
      'wheel',
      (e) => {
        if (
          !e.ctrlKey &&
          strip.scrollWidth > strip.clientWidth &&
          Math.abs(e.deltaY) > Math.abs(e.deltaX)
        ) {
          strip.scrollLeft += e.deltaY
          e.preventDefault()
        }
      },
      { passive: false },
    )
    strip.addEventListener('mousedown', (e) => {
      if (e.target.closest('button')) e.preventDefault()
    })
  }
}
