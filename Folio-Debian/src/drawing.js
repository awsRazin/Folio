import { blank, clone, colors, papers, shapes, stickers } from './model.js'
import {
  box,
  inside,
  ink,
  line,
  dist,
  hit,
  adjusted,
  bound,
  translate,
  resize,
  recognize,
  handles,
  clamp,
} from './geometry.js'
import { drawPaper, drawMark, imagesOn, picture, canvas, exportPDF } from './media.js'
import {
  $,
  btn,
  icon,
  divider,
  spacer,
  toast,
  run,
  menu,
  pickShape,
  pickSticker,
  promptText,
  ask,
  shapeIcon,
  shapeName,
} from './ui.js'
const tools = {
  Select: 'mouse-pointer-2',
  Pen: 'pencil',
  Highlight: 'highlighter',
  Eraser: 'eraser',
  Text: 'type',
  Pan: 'hand',
  Laser: 'laser',
}
const custom = ['Pen', 'Highlight', 'Line', 'Arrow', ...shapes]
function state(toggle) {
  return toggle ? 'chosen' : ''
}
function disabled(value) {
  return value ? 'disabled' : ''
}
function pressed(value) {
  return 'aria-pressed="' + value + '"'
}
export class Drawing {
  constructor({ onchange, onphoto, onpdf, onexport }) {
    Object.assign(this, { onchange, onphoto, onpdf, onexport })
    this.stage = $('#stage')
    this.tool = 'Pen'
    this.prev = 'Pen'
    this.pen = 4
    this.fat = 25
    this.color = colors[0]
    this.laser = '#ec2735'
    this.high = '#f9c32d'
    this.trailTime = 1200
    this.trail = []
    this.multi = false
    this.auto = true
    this.fill = false
    this.font = 34
    this.bold = false
    this.cycles = 2
    this.stylus = false
    this.selected = new Set()
    this.pointers = new Map()
    this.images = new Map()
    this.ticket = 0
    this.undo = []
    this.redo = []
    this.zoom = 1
    this.offset = [0, 0]
    new ResizeObserver(() => this.layout()).observe(this.stage)
    for (const type of [
      'pointerdown',
      'pointerup',
      'pointermove',
      'pointercancel',
      'pointerleave',
      'lostpointercapture',
    ]) {
      this.stage.addEventListener(type, (e) => run(() => this.pointer(e, type)))
    }
    this.stage.addEventListener(
      'wheel',
      (e) => {
        if (!this.page) return
        e.preventDefault()
        if (e.ctrlKey || e.metaKey) this.magnify(this.zoom * Math.exp(-e.deltaY * 0.006), this.screen(e))
        else if (this.zoom > 1) {
          this.offset[0] -= e.deltaX
          this.offset[1] -= e.deltaY
          this.layout()
        }
      },
      { passive: false },
    )
    $('#props').addEventListener('input', (e) => this.property(e.target))
    $('#props').addEventListener('change', () => {
      this.sliding = false
      this.toolbar()
    })
  }
  get page() {
    return this.note?.pages[this.note.page]
  }
  get marks() {
    return this.page.marks
  }
  get picks() {
    return [...this.selected].map((i) => this.marks[i]).filter(Boolean)
  }
  get one() {
    return this.selected.size === 1 ? this.picks[0] : null
  }
  get tint() {
    return this.tool === 'Laser' ? this.laser : this.tool === 'Highlight' ? this.high : this.color
  }
  get scale() {
    return this.fit * this.zoom
  }
  enter(note) {
    if (this.note !== note) {
      this.note = note
      this.tool = 'Pen'
      this.multi = false
      this.undo = []
      this.redo = []
    }
    this.showPage()
  }
  exit() {
    this.cancel()
    this.clearLaser()
    this.selected.clear()
    this.note = null
    this.ticket++
    this.images.clear()
    this.paper = null
    this.undo = []
    this.redo = []
    for (const id of ['base', 'marks', 'overlay']) $('#' + id).width = 1
  }
  async showPage(reset = true) {
    const p = this.page,
      token = ++this.ticket
    this.cancel()
    this.selected.clear()
    this.clearLaser()
    if (reset) {
      this.zoom = 1
      this.offset = [0, 0]
      this.undo = []
      this.redo = []
    }
    this.loading = true
    this.sketch = null
    $('#canvasStatus').textContent = 'Preparing page…'
    $('#canvasStatus').hidden = false
    $('#page').style.visibility = 'hidden'
    this.toolbar()
    this.layout()
    try {
      const [paper, images] = await Promise.all([drawPaper(p), imagesOn(p)])
      if (token !== this.ticket) return
      this.images = images
      const c = $('#base')
      c.width = paper.width
      c.height = paper.height
      c.getContext('2d').drawImage(paper, 0, 0)
      paper.width = 1
      paper.height = 1
      for (const id of ['marks', 'overlay']) {
        const c = $('#' + id),
          scale = Math.min(2.4, 2400 / Math.max(p.w, p.h))
        c.width = Math.ceil(p.w * scale)
        c.height = Math.ceil(p.h * scale)
      }
      this.loading = false
      $('#page').style.visibility = 'visible'
      $('#canvasStatus').hidden = true
      this.layout()
      this.paint()
    } catch (e) {
      if (token !== this.ticket) return
      $('#canvasStatus').textContent = 'Unable to display this page. ' + e.message
    }
  }
  layout() {
    if (!this.page || !this.stage.clientWidth || !this.stage.clientHeight) return
    const { w, h } = this.page,
      vw = this.stage.clientWidth,
      vh = this.stage.clientHeight
    this.fit = Math.max(0.001, Math.min((vw - 26) / w, (vh - 26) / h))
    const cw = w * this.scale,
      ch = h * this.scale
    this.offset = this.offset.map((v, i) => {
      const limit = Math.max(0, ((i ? ch : cw) - (i ? vh : vw)) / 2 + 13)
      return clamp(v, -limit, limit)
    })
    Object.assign($('#page').style, {
      width: cw + 'px',
      height: ch + 'px',
      left: (vw - cw) / 2 + this.offset[0] + 'px',
      top: (vh - ch) / 2 + this.offset[1] + 'px',
    })
    const el = $('#pager [data-act="zoom"]')
    if (el) el.textContent = Math.round(this.zoom * 100) + '%'
    if (!this.loading) this.overlay()
  }
  magnify(value, anchor = [0, 0]) {
    const next = clamp(value, 1, 10)
    this.offset = this.offset.map((x, i) => anchor[i] + ((x - anchor[i]) * next) / this.zoom)
    this.zoom = next
    this.layout()
  }
  screen(e) {
    const r = this.stage.getBoundingClientRect()
    return [e.clientX - r.left - r.width / 2, e.clientY - r.top - r.height / 2]
  }
  position(e) {
    const rect = $('#page').getBoundingClientRect()
    return [(e.clientX - rect.left) / this.scale, (e.clientY - rect.top) / this.scale]
  }
  context(id) {
    const c = $('#' + id),
      ctx = c.getContext('2d')
    ctx.setTransform(c.width / this.page.w, 0, 0, c.height / this.page.h, 0, 0)
    ctx.clearRect(0, 0, this.page.w, this.page.h)
    return ctx
  }
  paint() {
    if (!this.page || this.loading) return
    const ctx = this.context('marks')
    for (const m of this.marks) drawMark(ctx, m, this.images)
    this.overlay()
  }
  overlay() {
    if (!this.page || this.loading || !this.scale) return
    const ctx = this.context('overlay'),
      u = 1 / this.scale
    if (this.draft) drawMark(ctx, this.draft, this.images)
    ctx.save()
    ctx.strokeStyle = '#2275cd'
    ctx.fillStyle = 'rgba(64,145,220,.11)'
    ctx.lineWidth = 1.5 * u
    ctx.setLineDash([5 * u, 3 * u])
    if (this.marquee) {
      const b = box(this.marquee)
      ctx.fillRect(b.x, b.y, b.w, b.h)
      ctx.strokeRect(b.x, b.y, b.w, b.h)
    }
    if (this.picks.length) {
      for (const m of this.picks) {
        const b = box(m.pts)
        ctx.strokeRect(b.x - 2 * u, b.y - 2 * u, b.w + 4 * u, b.h + 4 * u)
      }
      ctx.setLineDash([])
      ctx.fillStyle = 'white'
      for (const [x, y] of this.grips()) {
        ctx.beginPath()
        ctx.arc(x, y, 5 * u, 0, Math.PI * 2)
        ctx.fill()
        ctx.stroke()
      }
    }
    ctx.restore()
    if (this.tool === 'Laser') {
      const now = performance.now()
      this.trail = this.trail.filter((t) => now - t.time < this.trailTime)
      ctx.save()
      ctx.strokeStyle = ctx.fillStyle = ctx.shadowColor = this.laser
      ctx.lineWidth = 4 * u
      ctx.lineCap = 'round'
      ctx.shadowBlur = 10 * u
      this.trail.forEach(({ p, time, start }, i) => {
        if (i === 0 || start) return
        ctx.globalAlpha = 1 - (now - time) / this.trailTime
        ctx.beginPath()
        ctx.moveTo(...this.trail[i - 1].p)
        ctx.lineTo(...p)
        ctx.stroke()
      })
      if (this.head) {
        ctx.globalAlpha = 1
        ctx.beginPath()
        ctx.arc(...this.head, 6 * u, 0, 2 * Math.PI)
        ctx.fill()
        ctx.fillStyle = 'white'
        ctx.beginPath()
        ctx.arc(...this.head, 2.2 * u, 0, 2 * Math.PI)
        ctx.fill()
      }
      ctx.restore()
      if (this.trail.length && !this.frame)
        this.frame = requestAnimationFrame(() => {
          this.frame = 0
          this.overlay()
        })
    }
  }
  clearLaser() {
    this.head = null
    this.trail = []
    cancelAnimationFrame(this.frame)
    this.frame = 0
  }
  grips() {
    return this.one ? handles(this.one) : handles({ pts: this.picks.flatMap((m) => m.pts) })
  }
  stack(snapshot = clone(this.marks)) {
    this.undo.push(snapshot)
    if (this.undo.length > 40) this.undo.shift()
    this.redo = []
    this.sketch = null
  }
  commit() {
    this.onchange()
    this.toolbar()
    this.paint()
  }
  edit(fn) {
    this.stack()
    fn()
    this.commit()
  }
  history(redo) {
    const from = redo ? this.redo : this.undo,
      to = redo ? this.undo : this.redo
    if (!from.length) return
    to.push(this.marks)
    this.page.marks = from.pop()
    this.selected.clear()
    this.sketch = null
    this.commit()
  }
  toolTo(t) {
    if (!this.page) return
    this.cancel()
    this.clearLaser()
    if (t === 'Laser') {
      if (this.tool === 'Laser') t = this.prev
      else this.prev = this.tool
    }
    if (t !== 'Select') {
      this.selected.clear()
      this.multi = false
    }
    this.tool = t
    this.toolbar()
    $('#props').scrollLeft = 0
    this.overlay()
    this.stage.focus({ preventScroll: true })
  }
  add(m, select = true) {
    this.edit(() => {
      this.marks.push(m)
      this.selected.clear()
      if (select) {
        this.selected.add(this.marks.length - 1)
        this.tool = 'Select'
        this.clearLaser()
      }
    })
  }
  async addPicture(src, p) {
    const page = this.page
    const img = await picture(src)
    if (page !== this.page) return
    this.images.set(src, img)
    const k = Math.min(
      (stickers.includes(src) ? 166 : page.w * 0.52) / img.width,
      (page.h * 0.7) / img.height,
    )
    const w = k * img.width,
      h = k * img.height
    const x = clamp((p?.[0] ?? page.w / 2) - w / 2, 0, page.w - w),
      y = clamp((p?.[1] ?? page.h / 2) - h / 2, 0, page.h - h)
    this.add({
      type: 'Image',
      src,
      pts: [
        [x, y],
        [x + w, y + h],
      ],
    })
  }
  async text(p, m) {
    const page = this.page
    const text = await promptText(m ? 'Edit text box' : 'Add text box', m?.text || '', true)
    if (!text || this.page !== page) return
    const bold = m?.bold ?? this.bold,
      font = m?.font || this.font
    const obj = {
      type: 'Text',
      font,
      bold,
      color: m?.color || this.color,
      text,
      pts: this.textBounds(p, text, font, bold),
    }
    if (m) this.edit(() => Object.assign(m, obj))
    else this.add(obj)
  }
  textBounds(p, text, font, bold) {
    const ctx = canvas(1, 1).getContext('2d')
    ctx.font = (bold ? 'bold ' : '') + font + 'px system-ui,sans-serif'
    const lines = text.split('\n')
    const w = Math.min(
        this.page.w,
        lines.reduce((s, t) => Math.max(s, ctx.measureText(t).width + 6), 24),
      ),
      h = Math.min(this.page.h, lines.length * font * 1.24 + 5)
    const x = clamp(p[0], 0, this.page.w - w),
      y = clamp(p[1], 0, this.page.h - h)
    return [
      [x, y],
      [x + w, y + h],
    ]
  }
  erase(p) {
    const before = this.marks.length
    this.page.marks = this.marks.filter((m) => !ink(m) || !hit(m, p, 10 / this.scale))
    if (before !== this.marks.length) {
      this.gesture.dirty = true
      this.paint()
    }
  }
  selectStart(p, e, g) {
    const existing = this.picks,
      grips = existing.length ? this.grips() : []
    const index = grips.findIndex((q) => dist(q, p) < 12 / this.scale)
    if (index >= 0 && !e.altKey) {
      g.resize = index
      return
    }
    const id = this.marks.findLastIndex((m) => hit(m, p, 6 / this.scale))
    if (id >= 0 && !e.altKey) {
      const m = this.marks[id]
      if (m.type === 'Text' && this.tap?.m === m && performance.now() - this.tap.time < 390) {
        this.gesture = null
        this.tap = null
        run(() => this.text(cornersOf(m), m))
        return
      }
      this.tap = { m, time: performance.now() }
      if (this.multi || e.shiftKey) {
        if (this.selected.has(id)) this.selected.delete(id)
        else this.selected.add(id)
      } else if (!this.selected.has(id)) {
        this.selected.clear()
        this.selected.add(id)
      }
      g.move = this.selected.has(id)
    } else if (
      !e.altKey &&
      !e.shiftKey &&
      !this.multi &&
      existing.length > 1 &&
      inside(p, box(existing.flatMap((m) => m.pts)))
    )
      g.move = true
    else {
      if (!e.shiftKey && !this.multi) this.selected.clear()
      this.marquee = [p, p]
    }
    this.toolbar()
    this.overlay()
  }
  cancel() {
    if (this.gesture?.dirty && this.gesture.page === this.page) this.page.marks = this.gesture.before
    this.gesture = null
    this.draft = null
    this.marquee = null
    this.pinch = null
    this.pointers.clear()
    if (this.page && !this.loading) this.paint()
  }
  pointer(e, type) {
    if (!this.page || this.loading || this.note.trash) return
    const p = bound(this.position(e), this.page),
      id = e.pointerId,
      t = this.tool
    if (type === 'pointerleave') {
      if (!this.gesture) {
        this.head = null
        this.overlay()
      }
      return
    }
    if (type === 'lostpointercapture' && !this.pointers.has(id)) return
    if (type === 'pointercancel' || type === 'lostpointercapture') {
      if (this.pointers.has(id)) this.cancel()
      return
    }
    if (type === 'pointerdown') {
      if (e.button > 0) return
      if (e.pointerType === 'touch' && this.gesture?.pen) return
      if (e.pointerType === 'pen' && this.pointers.size) this.cancel()
      e.preventDefault()
      this.stage.focus({ preventScroll: true })
      this.stage.setPointerCapture(id)
      this.pointers.set(id, this.screen(e))
      if (this.pointers.size === 2) {
        const [a, b] = this.pointers.values()
        if (this.gesture?.dirty) this.page.marks = this.gesture.before
        this.pinch = {
          dist: Math.max(1, dist(a, b)),
          center: mid(a, b),
          zoom: this.zoom,
          offset: this.offset.slice(),
        }
        this.gesture = null
        this.draft = null
        this.marquee = null
        this.paint()
        return
      }
      if (this.pointers.size > 2) return
      const touchPan =
        e.pointerType === 'touch' && this.stylus && ['Pen', 'Highlight', 'Eraser'].includes(t)
      if (t !== 'Pan' && !touchPan && e.target === this.stage) return
      const g = (this.gesture = {
        id,
        page: this.page,
        start: p,
        pen: e.pointerType === 'pen',
        dirty: false,
      })
      if (t === 'Pan' || touchPan) {
        g.pan = this.screen(e)
        g.offset = [...this.offset]
        return
      }
      if (t === 'Laser') {
        this.head = p
        this.trail.push({ p, time: performance.now(), start: true })
        this.overlay()
        return
      }
      if (t === 'Text') {
        this.gesture = null
        return this.text(p)
      }
      if (t === 'Select' || t === 'Eraser') g.before = clone(this.marks)
      if (t === 'Eraser') return this.erase(p)
      if (t === 'Select') return this.selectStart(p, e, g)
      this.draft = {
        type: t,
        color: this.tint,
        width: t === 'Highlight' ? this.fat : this.pen,
        pts: shapes.includes(t) ? [p, p] : [[...p, pressure(e)]],
      }
      if (shapes.includes(t)) {
        this.draft.fill = this.fill
        this.draft.cycles = this.cycles
      }
      this.overlay()
      return
    }
    const up = type === 'pointerup'
    if (this.pointers.has(id)) this.pointers.set(id, this.screen(e))
    if (this.pinch) {
      if (up) {
        this.pointers.delete(id)
        if (this.pointers.size < 2) this.pinch = null
        return
      }
      const [a, b] = this.pointers.values(),
        o = this.pinch
      this.zoom = clamp((o.zoom * dist(a, b)) / o.dist, 1, 10)
      this.offset = mid(a, b).map((x, i) => x + ((o.offset[i] - o.center[i]) * this.zoom) / o.zoom)
      return this.layout()
    }
    if (up) this.pointers.delete(id)
    const g = this.gesture
    if (!g || g.id !== id) {
      if (!up && t === 'Laser' && e.pointerType !== 'touch') {
        this.head = e.target === this.stage ? null : p
        this.overlay()
      }
      return
    }
    if (g.pan) {
      this.offset = this.screen(e).map((x, i) => x - g.pan[i] + g.offset[i])
      this.layout()
    } else if (t === 'Laser') {
      this.head = up ? null : p
      this.trail.push({ p, time: performance.now() })
    } else if (t === 'Eraser') this.erase(p)
    else if (t === 'Select') {
      if (this.marquee) this.marquee[1] = p
      else if ((g.move || g.resize !== undefined) && dist(g.start, p) > 1 / this.scale) {
        g.dirty = true
        for (const i of this.selected) this.marks[i] = clone(g.before[i])
        if (g.move) translate(this.picks, p[0] - g.start[0], p[1] - g.start[1], this.page)
        else resize(this.picks, g.resize, p, this.page, e.shiftKey)
        this.paint()
      }
    } else if (this.draft) {
      if (shapes.includes(t)) this.draft.pts[1] = adjusted(g.start, p, t, e.shiftKey, this.page)
      else {
        for (const ev of [...(e.getCoalescedEvents?.() || []), e]) {
          const point = bound(this.position(ev), this.page)
          if (dist(point, this.draft.pts.at(-1)) > 0.25) this.draft.pts.push([...point, pressure(ev)])
        }
      }
    }
    if (!up) {
      this.overlay()
      return
    }
    this.gesture = null
    if (g.pan) return
    if (this.marquee) {
      const b = box(this.marquee)
      this.marks.forEach((m, i) => {
        if (m.pts.every((q) => inside(q, b, 1))) this.selected.add(i)
      })
      this.marquee = null
      this.toolbar()
    }
    if (g.dirty) {
      this.stack(g.before)
      this.commit()
    }
    const draft = this.draft
    this.draft = null
    if (draft) {
      if (shapes.includes(t) && dist(...draft.pts) < 4) {
        const w = Math.min(192, this.page.w * 0.5),
          h = Math.min(134, this.page.h * 0.5)
        const a = [Math.min(g.start[0], this.page.w - w), Math.min(g.start[1], this.page.h - h)]
        draft.pts = [a, adjusted(a, [a[0] + w, a[1] + h], t, false, this.page)]
      }
      const fit = this.auto && t === 'Pen' && recognize(draft.pts, this.page)
      this.add(fit ? { ...draft, ...fit } : draft, false)
      if (fit) {
        this.sketch = draft
        this.toolbar()
        $('#props').scrollLeft = 0
      }
    }
    this.overlay()
  }
  turn(i) {
    i = clamp(i, 0, this.note.pages.length - 1)
    if (i === this.note.page) return
    this.cancel()
    this.note.page = i
    this.onchange(false)
    this.showPage()
  }
  insert(pages) {
    this.cancel()
    const n = this.note,
      replace = n.pages.length === 1 && !this.page.pdf && !this.marks.length
    n.page = replace ? 0 : n.page + 1
    n.pages.splice(n.page, replace ? 1 : 0, ...pages)
    this.onchange()
    this.showPage()
  }
  remove() {
    if (this.selected.size)
      this.edit(() => {
        this.page.marks = this.marks.filter((m, i) => !this.selected.has(i))
        this.selected.clear()
      })
  }
  duplicate() {
    if (this.selected.size)
      this.edit(() => {
        const next = clone(this.picks)
        translate(next, 20, 20, this.page)
        this.selected.clear()
        for (const m of next) {
          this.marks.push(m)
          this.selected.add(this.marks.length - 1)
        }
      })
  }
  key(e) {
    if (!this.page || this.loading) return false
    const key = e.key.toLowerCase(),
      cmd = e.metaKey || e.ctrlKey
    if (cmd) {
      if (key === 'z') this.history(e.shiftKey)
      else if (key === 'y') this.history(true)
      else if (key === 'a') {
        this.toolTo('Select')
        this.marks.forEach((_, i) => this.selected.add(i))
        this.overlay()
        this.toolbar()
      } else if (key === 'd' && !e.shiftKey && this.selected.size) this.duplicate()
      else return false
    } else if (['v', 't', 'l', 'escape'].includes(key)) {
      this.toolTo(
        { v: 'Select', t: 'Text', l: 'Laser', escape: this.tool === 'Laser' ? this.prev : 'Pen' }[key],
      )
    } else if (key === 'delete' || key === 'backspace') this.remove()
    else if (key.startsWith('arrow')) {
      const [x, y] = { arrowleft: [-1, 0], arrowright: [1, 0], arrowup: [0, -1], arrowdown: [0, 1] }[
          key
        ],
        d = e.shiftKey ? 10 : 1
      if (this.selected.size) this.edit(() => translate(this.picks, x * d, y * d, this.page))
      else this.turn(this.note.page + x + y)
    } else if (key === 'pagedown' || key === 'pageup')
      this.turn(this.note.page + (key === 'pageup' ? -1 : 1))
    else return false
    return true
  }

  property(el) {
    const k = el.dataset.prop,
      value = el.type === 'color' ? el.value : Number(el.value)
    if (!k) return
    if (this.one && !this.sliding) {
      this.stack()
      this.sliding = true
    }
    if (k === 'color') {
      if (this.tool === 'Laser') this.laser = value
      else if (this.tool === 'Highlight') this.high = value
      else this.color = value
    } else this[k] = value
    if (this.one) {
      this.one[k === 'pen' || k === 'fat' ? 'width' : k] = value
      if (k === 'font')
        this.one.pts = this.textBounds(cornersOf(this.one), this.one.text, value, this.one.bold)
      this.onchange()
      this.paint()
    }
    const out = el.parentElement.querySelector('output')
    if (out) out.textContent = value
  }
  async action(id, b) {
    if (!this.page || this.note.trash) return
    if (id.startsWith('tool-')) return this.toolTo(id.slice(5))
    const n = this.note,
      t = this.tool,
      m = this.one
    switch (id) {
      case 'shape':
        return pickShape(b, (s) => this.toolTo(s))
      case 'photo':
        return this.onphoto()
      case 'sticker':
        return pickSticker(b, (s) => this.addPicture(s))
      case 'pdf':
        return this.onpdf()
      case 'export':
        return this.onexport()
      case 'auto':
        this.auto = !this.auto
        break
      case 'stylus':
        this.stylus = !this.stylus
        break
      case 'multi':
        this.multi = !this.multi
        break
      case 'delete':
        return this.remove()
      case 'duplicate':
        return this.duplicate()
      case 'edit':
        return this.text(cornersOf(m), m)
      case 'front':
      case 'back': {
        const stack = this.picks
        this.edit(() => {
          const rest = this.marks.filter((_, i) => !this.selected.has(i))
          this.page.marks = id === 'front' ? [...rest, ...stack] : [...stack, ...rest]
          this.selected.clear()
          stack.forEach((item) => this.selected.add(this.marks.indexOf(item)))
        })
        return
      }
      case 'accept':
        this.sketch = null
        break
      case 'keep':
        if (this.sketch) {
          const raw = this.sketch
          this.edit(() => this.marks.splice(-1, 1, raw))
        }
        return
      case 'undo':
        return this.history(false)
      case 'redo':
        return this.history(true)
      case 'bold':
      case 'fill':
        if (m)
          this.edit(() => {
            m[id] = !m[id]
            if (m.type === 'Text') m.pts = this.textBounds(cornersOf(m), m.text, m.font, m.bold)
          })
        else this[id] = !this[id]
        break
      case 'paper':
        return menu(
          b,
          papers.map((p) => [p, this.page.paper === p ? 'check' : 'file-text', p]),
          (p) => {
            this.page.paper = p
            this.onchange()
            this.showPage(false)
          },
        )
      case 'add':
        this.cancel()
        n.pages.splice(++n.page, 0, { ...blank(), paper: n.pages[n.page - 1].paper })
        this.onchange()
        return this.showPage()
      case 'prev':
        return this.turn(n.page - 1)
      case 'next':
        return this.turn(n.page + 1)
      case 'goto': {
        const target = await promptText('Page number (1–' + n.pages.length + ')', String(n.page + 1))
        if (target && Number.isInteger(+target) && +target >= 1 && +target <= n.pages.length)
          this.turn(+target - 1)
        else if (target) toast('Enter a valid page number.')
        return
      }
      case 'pages':
        return menu(
          b,
          [
            ['dup', 'copy', 'Duplicate page'],
            ['clear', 'eraser', 'Clear annotations'],
            ['remove', 'trash-2', 'Delete page', '', true],
          ],
          async (option) => {
            if (option === 'dup') {
              this.cancel()
              const copy = clone(this.page)
              n.pages.splice(++n.page, 0, copy)
            } else if (option === 'clear') {
              if (
                await ask('Clear annotations?', {
                  body: '<p>The paper or slide will stay in place.</p>',
                  choices: [['yes', 'Clear', 'danger']],
                })
              ) {
                this.edit(() => {
                  this.selected.clear()
                  this.page.marks = []
                })
              }
              return
            } else {
              if (
                !(await ask('Delete this page?', {
                  body: '<p>This removes the page and its annotations from this note.</p>',
                  choices: [['yes', 'Delete page', 'danger']],
                }))
              )
                return
              n.pages.splice(n.page, 1)
              if (!n.pages.length) n.pages.push(blank())
              n.page = Math.min(n.page, n.pages.length - 1)
            }
            this.onchange()
            this.showPage()
          },
        )
      case 'zoom':
        return this.magnify((this.stage.clientWidth - 26) / (this.page.w * this.fit))
      case 'fit':
        return this.magnify(1)
      case 'larger':
        return this.magnify(this.zoom * 1.25)
      case 'smaller':
        return this.magnify(this.zoom / 1.25)
      default:
        if (id.startsWith('color-')) {
          this.property({
            type: 'color',
            dataset: { prop: 'color' },
            value: id.slice(6),
            parentElement: b,
          })
          this.sliding = false
        } else if (id.startsWith('trail-')) this.trailTime = +id.slice(6)
    }
    this.toolbar()
  }
  toolbar() {
    if (!this.page) return
    const n = this.note,
      t = this.tool,
      m = this.one,
      selection = this.selected.size
    const tool = (k) => btn('tool-' + k, tools[k], k, '', state(t === k), pressed(t === k))
    const toggle = (id, key, title, on, text = '') => btn(id, key, title, text, state(on), pressed(on))
    const top = $('#drawbar'),
      props = $('#props'),
      pager = $('#pager')
    $('#page').style.cursor =
      t === 'Pan'
        ? 'grab'
        : t === 'Text'
          ? 'text'
          : t === 'Select'
            ? 'default'
            : t === 'Laser'
              ? 'none'
              : 'crosshair'
    top.innerHTML =
      tool('Select') +
      tool('Pen') +
      tool('Highlight') +
      tool('Eraser') +
      divider +
      tool('Text') +
      btn('photo', 'image', 'Add image') +
      btn('sticker', 'smile', 'Stickers') +
      btn(
        'shape',
        shapeIcon(t) || 'shapes',
        'Shapes',
        icon('chevron-down', 12),
        state(shapes.includes(t)),
      ) +
      divider +
      tool('Pan') +
      tool('Laser') +
      spacer +
      toggle(
        'auto',
        'wand-sparkles',
        'Auto Shapes',
        this.auto,
        '<span class="autolabel">Auto Shapes</span>',
      ) +
      divider +
      btn('undo', 'undo-2', 'Undo', '', '', disabled(!this.undo.length)) +
      btn('redo', 'redo-2', 'Redo', '', '', disabled(!this.redo.length))
    let row = ''
    const info = (s) => '<span class="hint">' + s + '</span>'
    if (t === 'Select') {
      row += toggle('multi', 'copy-plus', 'Select multiple objects', this.multi)
      if (selection) {
        row +=
          btn('duplicate', 'copy', 'Duplicate selection') +
          btn('delete', 'trash', 'Delete selection') +
          btn('front', 'arrow-up-from-line', 'Bring to front') +
          btn('back', 'arrow-down-to-line', 'Send to back') +
          divider
        if (m?.type === 'Text') row += btn('edit', 'square-pen', 'Edit text box', 'Edit')
        if (!m) row += info(selection + ' selected')
      } else row += info('Tap an item or drag around a group.')
    }
    const target = m?.type || t
    const tint = m?.color || this.tint
    if (target !== 'Select' && !['Image', 'Pan', 'Eraser'].includes(target)) {
      for (const color of t === 'Highlight'
        ? ['#ffdb34', '#f58c47', '#72db99', '#5ea9fa', '#ea74b0']
        : t === 'Laser'
          ? ['#ec2735', '#2878ff', '#13b964', '#e56c18']
          : colors.slice(0, 5)) {
        row +=
          '<button class="swatch ' +
          state(color === tint) +
          '" data-act="color-' +
          color +
          '" style="--swatch:' +
          color +
          '" title="Use ' +
          color +
          '" aria-label="Use ' +
          color +
          '"></button>'
      }
      row +=
        '<label class="customColor" style="--swatch:' +
        tint +
        '"><input type="color" data-prop="color" aria-label="Custom color" value="' +
        tint +
        '"></label>' +
        divider
    }
    function slider(key, label, value, min, max, step = 1) {
      return (
        '<label class="slider">' +
        label +
        '<input type="range" aria-label="' +
        label +
        '" data-prop="' +
        key +
        '" min="' +
        min +
        '" max="' +
        max +
        '" step="' +
        step +
        '" value="' +
        value +
        '"><output>' +
        value +
        '</output></label>'
      )
    }
    if (custom.includes(target))
      row +=
        target === 'Highlight'
          ? slider('fat', 'Width', m?.width ?? this.fat, 6, 75)
          : slider('pen', 'Width', m?.width ?? this.pen, 1, 22)
    if (target === 'Text')
      row +=
        toggle('bold', 'bold', 'Bold text', m?.bold ?? this.bold) +
        slider('font', 'Size', Math.round(m?.font ?? this.font), 10, 110)
    if (shapes.includes(target)) {
      if (!m) row += info(shapeName(t))
      if (target === 'Sine') row += slider('cycles', 'Cycles', m?.cycles ?? this.cycles, 0.5, 12, 0.25)
      else if (!line({ type: target }))
        row += toggle('fill', null, 'Fill shape', m?.fill ?? this.fill, 'Fill')
    }
    if (['Pen', 'Highlight', 'Eraser'].includes(t)) {
      row += divider + toggle('stylus', 'pen-line', 'Stylus only for ink', this.stylus, 'Stylus only')
      if (t === 'Eraser') row += info('Drag over ink to erase it.')
    }
    if (t === 'Laser') {
      row += info('Trail')
      for (const [duration, title] of [
        [600, 'Short'],
        [1200, 'Medium'],
        [2500, 'Long'],
      ])
        row += toggle(
          'trail-' + duration,
          null,
          title + ' laser trail',
          this.trailTime === duration,
          title,
        )
    }
    if (t === 'Pan') row += info('Pinch to zoom or drag to move the page.')
    if (this.sketch)
      row =
        info(shapeName(this.marks.at(-1).type) + ' recognized') +
        btn('keep', 'undo-2', 'Keep sketch', 'Keep sketch', 'chosen') +
        btn('accept', 'x', 'Accept shape') +
        divider +
        row
    props.innerHTML = row
    pager.innerHTML =
      btn('prev', 'chevron-left', 'Previous page', '', '', disabled(n.page === 0)) +
      btn('goto', null, 'Go to page', 'Page ' + (n.page + 1) + ' of ' + n.pages.length) +
      btn('next', 'chevron-right', 'Next page', '', '', disabled(n.page === n.pages.length - 1)) +
      btn('add', 'file-plus-2', 'Add page') +
      btn('pages', 'ellipsis', 'Page options') +
      divider +
      btn('pdf', 'file-up', 'Insert PDF') +
      (!this.page.pdf
        ? btn(
            'paper',
            'grid-3x3',
            'Paper style',
            '<span class="paperLabel">' + this.page.paper + '</span>',
          )
        : '') +
      spacer +
      btn('smaller', 'minus', 'Zoom out') +
      btn('zoom', null, 'Fit width', Math.round(this.zoom * 100) + '%') +
      btn('larger', 'plus', 'Zoom in') +
      btn('fit', 'scan', 'Fit page') +
      divider +
      btn('export', 'download', 'Export annotated PDF')
  }
}
function pressure(e) {
  return e.pointerType === 'pen' && e.pressure > 0 ? 0.42 + e.pressure * 1.22 : 1
}
function mid(a, b) {
  return [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]
}
function cornersOf(m) {
  const b = box(m.pts)
  return [b.x, b.y]
}
