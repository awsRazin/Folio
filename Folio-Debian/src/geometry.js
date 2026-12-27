export const clamp = (x, lo, hi) => Math.max(lo, Math.min(x, hi))
export const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1])
export const ink = (m) => ['Pen', 'Highlight'].includes(m.type)
export const line = (m) => ['Line', 'Arrow'].includes(m.type)
export const regular = (t) => ['Circle', 'Square', 'Star'].includes(t)
export const bound = (p, page) => [clamp(p[0], 0, page.w), clamp(p[1], 0, page.h)]
export function box(pts) {
  let x = Infinity,
    y = Infinity,
    r = -Infinity,
    b = -Infinity
  for (const p of pts) {
    x = Math.min(x, p[0])
    y = Math.min(y, p[1])
    r = Math.max(r, p[0])
    b = Math.max(b, p[1])
  }
  return { x, y, r, b, w: r - x, h: b - y, cx: (x + r) / 2, cy: (y + b) / 2 }
}
export const corners = (b) => [
  [b.x, b.y],
  [b.r, b.y],
  [b.r, b.b],
  [b.x, b.b],
]
export const handles = (m) => (line(m) ? m.pts : corners(box(m.pts)))
export function segment(p, a, b) {
  const dx = b[0] - a[0],
    dy = b[1] - a[1]
  const k = clamp(((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy || 1), 0, 1)
  return dist(p, [a[0] + dx * k, a[1] + dy * k])
}
export function inside(p, b, d = 0) {
  return p[0] >= b.x - d && p[0] <= b.r + d && p[1] >= b.y - d && p[1] <= b.b + d
}
export function hit(m, p, d) {
  const b = box(m.pts),
    pad = d + (m.width || 0) / 2
  if (!inside(p, b, pad)) return false
  if (ink(m) || line(m)) return m.pts.some((q, i) => segment(p, q, m.pts[i - 1] || q) <= pad)
  if (m.type === 'Sine') return Math.abs(p[1] - wave(m, b, (p[0] - b.x) / (b.w || 1))) <= pad * 2
  if (['Circle', 'Ellipse'].includes(m.type))
    return Math.hypot((p[0] - b.cx) / (b.w / 2 + pad), (p[1] - b.cy) / (b.h / 2 + pad)) <= 1
  return true
}
export function wave(m, b, t) {
  return b.cy + (Math.sin((m.phase || 0) + Math.PI * 2 * (m.cycles || 2) * t) * b.h) / 2
}
export function adjusted(a, p, type, shift, page) {
  const dx = p[0] - a[0],
    dy = p[1] - a[1]
  if (regular(type)) {
    const side = Math.min(
      Math.max(Math.abs(dx), Math.abs(dy)),
      dx < 0 ? a[0] : page.w - a[0],
      dy < 0 ? a[1] : page.h - a[1],
    )
    return [a[0] + (dx < 0 ? -side : side), a[1] + (dy < 0 ? -side : side)]
  }
  if (shift && line({ type })) return Math.abs(dx) > Math.abs(dy) ? [p[0], a[1]] : [a[0], p[1]]
  return p
}
export function translate(marks, dx, dy, page) {
  if (!marks.length) return
  const b = box(marks.flatMap((m) => m.pts))
  dx = clamp(dx, -b.x, page.w - b.r)
  dy = clamp(dy, -b.y, page.h - b.b)
  for (const m of marks)
    for (const p of m.pts) {
      p[0] += dx
      p[1] += dy
    }
}
export function resize(marks, index, point, page, shift) {
  if (marks.length === 1 && line(marks[0])) {
    const pts = marks[0].pts
    pts[index] = adjusted(pts[1 - index], point, marks[0].type, shift, page)
    return
  }
  const b = box(marks.flatMap((m) => m.pts)),
    cs = corners(b),
    a = cs[(index + 2) % 4],
    c = cs[index]
  let sx = b.w ? Math.max(0.03, (point[0] - a[0]) / (c[0] - a[0])) : 1
  let sy = b.h ? Math.max(0.03, (point[1] - a[1]) / (c[1] - a[1])) : 1
  if (shift || (marks.length === 1 && (regular(marks[0].type) || marks[0].type === 'Image'))) {
    sx = sy = Math.min(
      Math.max(sx, sy),
      (a[0] > c[0] ? a[0] : page.w - a[0]) / (b.w || 1),
      (a[1] > c[1] ? a[1] : page.h - a[1]) / (b.h || 1),
    )
  }
  for (const m of marks) {
    for (const p of m.pts) {
      p[0] = a[0] + (p[0] - a[0]) * sx
      p[1] = a[1] + (p[1] - a[1]) * sy
    }
    if (m.type === 'Text') m.font = clamp(m.font * sy, 6, 240)
  }
}
// Sample by distance, so tablet event rate and pauses do not bias fitting.
function loop(points) {
  let prev = points[0],
    offset = 0
  const result = []
  for (const q of [...points.slice(1), points[0]]) {
    const length = dist(prev, q)
    while (offset < length) {
      if (result.length > 146) return []
      result.push([
        prev[0] + ((q[0] - prev[0]) * offset) / length,
        prev[1] + ((q[1] - prev[1]) * offset) / length,
      ])
      offset += 0.05
    }
    offset -= length
    prev = q
  }
  return result
}
function fitWave(raw) {
  const points = raw.at(-1)[0] < raw[0][0] ? [...raw].reverse() : raw
  const left = points[0][0],
    w = points.at(-1)[0] - left
  if (w < 90 || points.length < 8) return
  const ys = [],
    steps = 128
  let last = points[0]
  for (const p of points.slice(1)) {
    if (p[0] < last[0] - Math.min(9, w * 0.04)) return
    if (p[0] <= last[0]) continue
    while (ys.length <= steps) {
      const x = left + (w * ys.length) / steps
      if (x > p[0] + 1e-6) break
      ys.push(last[1] + ((p[1] - last[1]) * (x - last[0])) / (p[0] - last[0]))
    }
    last = p
  }
  const hi = Math.max(...ys),
    lo = Math.min(...ys),
    n = ys.length
  if (n !== steps + 1 || hi - lo < 22) return
  const mean = ys.reduce((a, b) => a + b, 0) / n
  const total = ys.reduce((a, y) => a + (y - mean) ** 2, 0)
  let best = 0,
    fit
  // Fit the vertical offset, phase and amplitude of each candidate frequency.
  for (let k = 24; k <= Math.min(8, points.length / 7, w / 40) * 32; k++) {
    const theta = (Math.PI * k) / 32
    let ysine = 0,
      ycos = 0,
      ss = 0,
      cs = 0
    ys.forEach((y, i) => {
      const t = theta * ((i * 2) / steps - 1),
        s = Math.sin(t),
        c = Math.cos(t)
      ysine += (y - mean) * s
      ycos += (y - mean) * c
      ss += s * s
      cs += c
    })
    const a = ysine / ss,
      b = ycos / (n - ss - (cs * cs) / n),
      power = a * ysine + b * ycos
    if (power > best) {
      best = power
      fit = {
        cycles: k / 32,
        phase: Math.atan2(b, a) - theta,
        mid: mean - (b * cs) / n,
        amp: Math.hypot(a, b),
      }
    }
  }
  if (!fit || best < 0.91 * total || fit.cycles < 0.875) return
  const { cycles, phase, mid, amp } = fit
  if (
    mid - lo < 0.75 * amp ||
    hi - mid < 0.75 * amp ||
    ys.some(
      (y, i) =>
        Math.abs(y - mid - amp * Math.sin(phase + (2 * Math.PI * cycles * i) / steps)) > 0.55 * amp,
    )
  )
    return
  return {
    type: 'Sine',
    cycles,
    phase,
    pts: [
      [left, mid - amp],
      [left + w, mid + amp],
    ],
  }
}
export function recognize(raw, page) {
  if (raw.length < 2) return
  const start = raw[0],
    end = raw.at(-1),
    span = dist(start, end)
  if (span >= 60) {
    const tolerance = clamp(span * 0.053, 3.8, 8)
    let max = 0,
      sum = 0
    for (const p of raw) {
      const e = segment(p, start, end)
      max = Math.max(e, max)
      sum += e * e
    }
    if (max < tolerance * 2.3 && sum < raw.length * tolerance * tolerance)
      return { type: 'Line', pts: [start.slice(0, 2), end.slice(0, 2)] }
  }
  if (raw.length < 4) return
  const sine = fitWave(raw)
  if (sine) {
    sine.pts = sine.pts.map((p) => bound(p, page))
    return sine
  }
  let points = raw
  if (raw.length > 8 && span > 8) {
    const jump = Math.max(1, Math.floor(raw.length / 180))
    let gap = span
    for (let i = 0; i < raw.length * 0.21; i += jump)
      for (let j = raw.length - 1; j > raw.length * 0.79; j -= jump) {
        const g = dist(raw[i], raw[j])
        if (g < gap && j - i > raw.length * 0.74) {
          points = raw.slice(i, j + 1)
          gap = g
        }
      }
  }
  const { x, y, r, b, w, h, cx, cy } = box(points),
    short = Math.min(w, h),
    long = Math.max(w, h)
  if (
    short < 34 ||
    long > 9 * short ||
    dist(points[0], points.at(-1)) > Math.min(long * 0.3, short * 0.45)
  )
    return
  const normalized = points.map(([px, py]) => [(px - x) / w, (py - y) / h])
  const outline = loop(normalized)
  if (!outline.length) return
  let sum = 0,
    swept = 0
  outline.forEach(([a, b], i) => {
    const [c, d] = outline.at(i - 1),
      cross = (a - 0.5) * (d - 0.5) - (b - 0.5) * (c - 0.5)
    sum += cross
    swept += Math.abs(cross)
  })
  const area = Math.abs(sum) / 2
  if (area < 0.18 || area > 1.06 || Math.abs(sum) < 0.78 * swept) return
  const fits = (fn, t) =>
    outline.reduce((v, [a, b]) => {
      const d = fn(Math.abs(2 * a - 1), Math.abs(2 * b - 1))
      return Math.abs(d) > 2.4 * t ? Infinity : v + d * d
    }, 0) <
    outline.length * t * t
  const regularSize = long <= 1.22 * short
  let type, vertices
  const cornersHit = new Set(
    outline
      .filter(([a, b]) => Math.abs(a - 0.5) + Math.abs(b - 0.5) > 0.78)
      .map(([a, b]) => +(a > 0.5) + 2 * (b > 0.5)),
  )
  if (area >= 0.7 && cornersHit.size >= 3 && fits((a, b) => Math.max(a, b) - 1, 0.16))
    type = regularSize ? 'Square' : 'Rectangle'
  else if (area < 0.62 && fits((a, b) => a + b - 1, 0.115)) type = 'Diamond'
  else {
    const far = (p) => normalized.reduce((a, b) => (dist(p, a) > dist(p, b) ? a : b))
    const a = far(normalized[0]),
      z = far(a),
      cross = (p) => (p[0] - a[0]) * (z[1] - a[1]) - (p[1] - a[1]) * (z[0] - a[0])
    const c = normalized.reduce((p, q) => (cross(p) > cross(q) ? p : q)),
      d = normalized.reduce((p, q) => (cross(p) < cross(q) ? p : q))
    const test = (vs) =>
      outline.reduce((s, p) => {
        const gap = Math.min(...vs.map((v, i) => segment(p, v, vs.at(i - 1))))
        return gap > 0.13 ? Infinity : s + gap * gap
      }, 0) <
      outline.length * 0.055 ** 2
    if (area < 0.62 && Math.min(cross(c), -cross(d)) < 0.15) {
      const snap = (v) => (v < 0.09 ? 0 : v > 0.91 ? 1 : Math.abs(v - 0.5) < 0.05 ? 0.5 : v)
      vertices = [a, z, cross(c) > -cross(d) ? c : d].map((p) => p.map(snap))
      if (!test(vertices)) return
      type = 'Triangle'
    } else if (
      area >= 0.59 &&
      area <= 0.9 &&
      points.length >= 7 &&
      fits((a, b) => Math.hypot(a, b) - 1, 0.14)
    )
      type = regularSize ? 'Circle' : 'Ellipse'
    else if (
      test([a, c, z, d]) &&
      Math.hypot(a[0] + z[0] - d[0] - c[0], a[1] + z[1] - d[1] - c[1]) < 0.24
    ) {
      const u = [w * (c[0] - a[0]), h * (c[1] - a[1])],
        v = [w * (d[0] - a[0]), h * (d[1] - a[1])],
        l = Math.hypot(...u),
        k = Math.hypot(...v)
      if (Math.abs(u[0] * v[0] + u[1] * v[1]) > 0.25 * l * k) return
      type = Math.max(l, k) < Math.min(l, k) * 1.22 ? 'Square' : 'Rectangle'
      vertices = [a, c, z, d]
    } else return
  }
  const side = Math.min(page.w, page.h, (w + h) / 2)
  const ox = clamp(cx - side / 2, 0, page.w - side),
    oy = clamp(cy - side / 2, 0, page.h - side)
  const pts =
    !vertices && regular(type)
      ? [
          [ox, oy],
          [ox + side, oy + side],
        ]
      : [
          [x, y],
          [r, b],
        ]
  return vertices ? { type, pts, vertices } : { type, pts }
}
