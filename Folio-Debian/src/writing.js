import Quill from 'quill'
import 'quill/dist/quill.core.css'
import { stickers, clone } from './model.js'
import { picture, inlineShape } from './media.js'
import { $, btn, icon, menu, pickSticker, pickShape, divider, spacer, toast } from './ui.js'

class Media extends Quill.import('parchment').EmbedBlot {
  static blotName = 'media'
  static tagName = 'IMG'
  static className = 'folio-media'
  static create(id) {
    const el = super.create()
    el.dataset.id = id
    el.draggable = false
    const sticker = stickers.includes(id)
    el.alt = sticker ? id : 'Picture'
    el.classList.toggle('sticker', sticker)
    picture(id)
      .then((img) => (el.src = img.src))
      .catch(() => {
        el.alt = 'Image unavailable'
      })
    return el
  }
  static value(node) {
    return node.dataset.id
  }
}
Quill.register(Media, true)
const ops = {
  bold: ['bold', 'Bold'],
  italic: ['italic', 'Italic'],
  underline: ['underline', 'Underline'],
  strike: ['strikethrough', 'Strikethrough'],
  bullet: ['list', 'Bulleted list'],
  ordered: ['list-ordered', 'Numbered list'],
  unchecked: ['list-checks', 'Checklist'],
  blockquote: ['quote', 'Quote'],
}
export class Writing {
  constructor({ change, photo }) {
    this.photo = photo
    this.q = new Quill('#editor', {
      placeholder: 'Start writing…',
      formats: [
        'media',
        'header',
        'bold',
        'italic',
        'underline',
        'strike',
        'blockquote',
        'list',
        'indent',
        'align',
        'color',
        'background',
      ],
      modules: {
        toolbar: false,
        history: { userOnly: true, delay: 600 },
        clipboard: { matchers: [['IMG', () => new (Quill.import('delta'))()]] },
      },
    })
    this.q.root.setAttribute('role', 'textbox')
    this.q.root.setAttribute('aria-label', 'Note body')
    this.q.root.setAttribute('aria-multiline', 'true')
    this.q.on('text-change', () => {
      if (!this.note) return
      this.note.ops = this.q.getContents().ops
      change()
      this.update()
    })
    this.q.on('selection-change', (r) => {
      if (r) {
        this.last = r
        this.update()
      }
    })
    const tool = (k) => btn(k, ...ops[k])
    $('#format').innerHTML =
      btn('style', null, 'Paragraph style', '<span>Body</span>' + icon('chevron-down', 13), 'style') +
      divider +
      ['bold', 'italic', 'underline', 'strike'].map(tool).join('') +
      divider +
      ['bullet', 'ordered', 'unchecked', 'blockquote'].map(tool).join('') +
      divider +
      btn('fontColor', 'baseline', 'Text color') +
      btn('align', 'text-align-start', 'Alignment') +
      spacer +
      btn('photo', 'image', 'Insert image') +
      btn('sticker', 'smile', 'Insert sticker') +
      btn('shape', 'shapes', 'Insert shape') +
      divider +
      btn('undo', 'undo-2', 'Undo') +
      btn('redo', 'redo-2', 'Redo')
  }
  open(note) {
    this.note = null
    this.q.enable(!note.trash)
    this.q.setContents(clone(note.ops), 'silent')
    this.q.history.clear()
    this.q.root.scrollTop = 0
    this.q.blur()
    this.last = { index: 0, length: 0 }
    this.note = note
    this.update()
  }
  update() {
    const q = this.q,
      r = q.getSelection() || this.last || { index: 0, length: 0 }
    const f = q.getFormat(r.index, r.length)
    $('#format .style span').textContent =
      ['Body', 'Heading', 'Subhead', 'Section'][f.header || 0] || 'Body'
    for (const [key] of Object.entries(ops)) {
      const enabled = Boolean(f[key] || key === f.list || (key === 'unchecked' && f.list === 'checked'))
      const b = $('#format [data-act="' + key + '"]')
      b.classList.toggle('chosen', enabled)
      b.setAttribute('aria-pressed', enabled)
    }
    for (const key of ['undo', 'redo'])
      $('#format [data-act="' + key + '"]').disabled = !q.history.stack[key].length
    $('#format [data-act="fontColor"]').style.color = typeof f.color === 'string' ? f.color : ''
  }
  range() {
    const r = this.q.getSelection() || this.last
    const index = Math.min(this.q.getLength() - 1, r.index)
    this.q.setSelection(index, Math.min(r.length, this.q.getLength() - index - 1), 'silent')
    return this.q.getSelection() || r
  }
  add(id) {
    const q = this.q,
      { index, length } = this.range()
    q.history.cutoff()
    if (length) q.deleteText(index, length, 'user')
    q.insertEmbed(index, 'media', id, 'user')
    q.setSelection(index + 1, 0)
    q.history.cutoff()
    this.update()
  }
  format(k, v) {
    this.range()
    const f = this.q.getFormat()
    if (k === 'bullet' || k === 'ordered' || k === 'unchecked') {
      v = f.list === k || (k === 'unchecked' && f.list === 'checked') ? false : k
      k = 'list'
    }
    this.q.format(k, v ?? !f[k], 'user')
    this.update()
  }
  action(id, b) {
    if (ops[id]) return this.format(id)
    switch (id) {
      case 'undo':
      case 'redo':
        this.q.history[id]()
        this.update()
        return
      case 'style':
        return menu(
          b,
          [
            ['0', 'type', 'Body', 'Ctrl+0'],
            ['1', 'type', 'Heading', 'Ctrl+1'],
            ['2', 'type', 'Subheading', 'Ctrl+2'],
            ['3', 'type', 'Section'],
          ],
          (v) => this.format('header', +v || false),
        )
      case 'align':
        return menu(
          b,
          [
            ['', 'text-align-start', 'Align left'],
            ['center', 'text-align-center', 'Center'],
            ['right', 'text-align-end', 'Align right'],
          ],
          (v) => this.format('align', v || false),
        )
      case 'fontColor':
        return menu(
          b,
          [
            ['', 'baseline', 'Automatic'],
            ['#c3552d', 'baseline', 'Clay'],
            ['#2866ce', 'baseline', 'Blue'],
            ['#19806d', 'baseline', 'Green'],
            ['#b43656', 'baseline', 'Berry'],
            ['#7450ab', 'baseline', 'Violet'],
          ],
          (v) => this.format('color', v || false),
        )
      case 'photo':
        return this.photo()
      case 'sticker':
        return pickSticker(b, (s) => this.add(s))
      case 'shape':
        return pickShape(b, async (s) => {
          const n = this.note,
            id = await inlineShape(s, '#2872be')
          if (n === this.note && !n.trash && !n.draw) this.add(id)
        })
    }
  }
}
