import radii from '../engine/radii.json'
import { clamp, mix, phase, pt, tau, type Point } from '../engine/math'
import { spriteScale } from '../engine/sprite'
import { desktop, mobile, sprites } from './roster'
import { downloadWidths } from './strings'

export interface Seat extends Point {
  d: number
}
export interface Box {
  x: number
  y: number
  w: number
  h: number
}
type Word = Point & { width: number }
const count = 24
const axes = Array.from({ length: count }, (_, i) =>
  pt(Math.cos((i * tau) / count), Math.sin((i * tau) / count))
)
const opposite = (i: number) => (i + count / 2) % count

const support = sprites.map((s) => {
  const profile = radii[s.shape]
  const rim = profile.map((r, j) =>
    pt(
      100 * spriteScale(r) * Math.cos((j * tau) / profile.length),
      100 * spriteScale(r) * Math.sin((j * tau) / profile.length)
    )
  )
  if (s.shape === 'robot') rim.push(pt(0.04, -0.74), pt(0.2, -0.74))
  return axes.map(
    (n) => Math.max(...rim.map((p) => n.x * p.x + n.y * p.y)) + 0.006
  )
})

export interface Insets {
  top: number
  right: number
  bottom: number
}
export const noInsets: Insets = { top: 0, right: 0, bottom: 0 }
export function portraitFooter(h: number, unit: number, safe: number) {
  const expand = phase(h, 650, 835)
  const bottom = safe + mix(2, Math.max(2, h * 0.026 - 6 - safe), expand)
  const dots = mix(20, 36, expand) * unit
  const buttons = Math.max(
    bottom + dots / 2 + 6 * unit + 12,
    mix(safe + 32, h * 0.062, expand)
  )
  return { bottom, dots, buttons }
}

export function tabletWeight(w: number, h: number) {
  const aspect = w / h
  return (
    phase(w, 420, 580) *
    phase(aspect, 0.49, 0.62) *
    (1 - phase(aspect, 1.2, 1.55))
  )
}
function obstacles(
  w: number,
  h: number,
  scale: number,
  word: Word,
  insets: Insets = noInsets
): Box[] {
  const unit = clamp(scale, 1, 1.5),
    portrait = w <= h
  const { mac, store, gap } = downloadWidths(w, true),
    buttons = (mac + store + gap) * unit
  const gh = 44 * unit,
    footer = portraitFooter(h, unit, insets.bottom)
  const y =
    h -
    (portrait
      ? footer.buttons
      : Math.max(insets.bottom, clamp(0.24 * h - 113, 7, 0.048 * h))) -
    45 * unit
  const spans = [
    [0, 0.128, 0],
    [0.128, 0.406, 0.315],
    [0.406, 0.535, 0],
    [0.535, 1, 0.315]
  ]
  const boxes = spans.map(([a, b, drop]) => ({
    x: word.x + a * word.width - word.width * 0.01,
    y: word.y + word.width * 0.189 * drop - word.width * 0.005,
    w: (b - a + 0.02) * word.width,
    h: word.width * (0.189 * (1 - drop) + 0.011)
  }))
  boxes.push(
    {
      x: w - Math.max(insets.right, (portrait ? 0.04 : 0.023) * w) - gh - 2,
      y:
        Math.max(
          insets.top,
          portrait ? 0.055 * h : clamp(0.26 * h - 127, 3, 0.033 * h)
        ) - 3,
      w: gh + 4,
      h: gh + 5
    },
    { x: (w - buttons) / 2 - 4, y: y - 4, w: buttons + 8, h: 45 * unit + 5 }
  )
  boxes.push(
    portrait
      ? {
          x: w / 2 - 42 * unit,
          y: h - footer.bottom - footer.dots,
          w: 84 * unit,
          h: footer.dots
        }
      : {
          x: w * 0.968 - 13 * unit,
          y: h / 2 - 42 * unit,
          w: 26 * unit,
          h: 84 * unit
        }
  )
  return boxes
}
interface Plane {
  a: number
  b: number
  k: number
}
function direction(dx: number, dy: number, span: (k: number) => number) {
  let best = -Infinity,
    axis = 0
  for (let k = 0; k < count; k++) {
    const v = dx * axes[k].x + dy * axes[k].y - span(k)
    if (v > best) {
      best = v
      axis = k
    }
  }
  return axis
}
function rectRadius(b: Box, k: number) {
  const n = axes[k]
  return (Math.abs(n.x) * b.w + Math.abs(n.y) * b.h) / 2
}
function topology(phone: boolean) {
  const [w, h] = phone ? [390, 844] : [1440, 900],
    ref = phone ? mobile : desktop
  const boxes = obstacles(
    w,
    h,
    1,
    phone ? { x: 24, y: 386, width: 312 } : { x: 226, y: 352, width: 1000 }
  )
  const planes: Plane[] = []
  ref.forEach(([x, y, d], a) => {
    if (!d) return
    for (let b = a + 1; b < ref.length; b++) {
      if (!ref[b][2]) continue
      const k = direction(
        x - ref[b][0],
        y - ref[b][1],
        (k) => d * support[a][opposite(k)] + ref[b][2] * support[b][k]
      )
      planes.push({ a, b, k })
    }
    boxes.forEach((_, j) => planes.push({ a, b: -1 - j, k: 0 }))
  })
  return { planes, footerTop: boxes[5].y / h }
}
const portraitPlanes = topology(true),
  landscapePlanes = topology(false)
export interface Constraint {
  a: number
  b: number
  nx: number
  ny: number
  gap: number
  fixed: number
  ra: number
  rb: number
}
function interpolated(table: number[], nx: number, ny: number) {
  const t = (Math.atan2(ny, nx) / tau + 1) * table.length,
    i = Math.floor(t),
    u = t - i
  return (
    (table[i % table.length] * (1 - u) + table[(i + 1) % table.length] * u) /
    Math.cos(Math.PI / table.length)
  )
}
const values = new Float64Array(count)
function obstacleAxis(s: Seat, id: number, r: Box, scale: number) {
  const dx = s.x - r.x - r.w / 2,
    dy = s.y - r.y - r.h / 2
  let best = -Infinity
  for (let k = 0; k < count; k++) {
    const n = axes[k]
    values[k] =
      dx * n.x + dy * n.y - s.d * support[id][opposite(k)] - rectRadius(r, k)
    best = Math.max(best, values[k])
  }
  let x = 0,
    y = 0
  for (let i = 0; i < count; i++) {
    const weight = Math.exp((values[i] - best) / Math.max(1, 3 * scale))
    x += axes[i].x * weight
    y += axes[i].y * weight
  }
  const length = Math.hypot(x, y) || 1
  return pt(x / length, y / length)
}
export interface HomePlan {
  roster: Seat[]
  constraints: Constraint[]
  boxes: Box[]
  phone: boolean
}
const tabletSeats: Record<number, [number, number]> = {
  0: [0.807, 0.816],
  1: [0.48, 0.085],
  2: [0.79, 0.16],
  3: [0.51, 0.25],
  4: [0.14, 0.3],
  5: [0.113, 0.56],
  6: [0.856, 0.31],
  7: [0.399, 0.636],
  8: [0.508, 0.823],
  10: [0.176, 0.835],
  11: [0.85, 0.55],
  12: [0.19, 0.14]
}
export function homePlan(
  w: number,
  h: number,
  scale: number,
  word: Word,
  insets: Insets = noInsets
): HomePlan {
  const phone = w <= h,
    ref = phone ? mobile : desktop
  const rw = phone ? 390 : 1440,
    rh = phone ? 844 : 900,
    unit = Math.min(w / rw, h / rh)
  const weight = tabletWeight(w, h)
  const roster = ref.map(([x, y, d], i) => ({
    x: mix(x / rw, tabletSeats[i]?.[0] ?? x / rw, phone ? weight : 0) * w,
    y:
      h *
      (phone
        ? mix(y / rh, tabletSeats[i]?.[1] ?? y / rh, weight)
        : 0.49 + (y / rh - 0.49) * (1 - 0.18 * weight)),
    d: d * unit * (1 + (phone ? 0.25 : 0.18) * weight)
  }))
  const boxes = obstacles(w, h, scale, word, insets),
    reference = phone ? portraitPlanes : landscapePlanes
  for (const s of roster) s.y *= boxes[5].y / h / reference.footerTop
  const constraints = reference.planes.map(({ a, b, k }) => {
    const r = boxes[-1 - b],
      s = roster[a]
    let n = b < 0 ? obstacleAxis(s, a, r, scale) : axes[k]
    if (b >= 0 && phone && weight > 0) {
      const dx = s.x - roster[b].x,
        dy = s.y - roster[b].y
      const length = Math.hypot(dx, dy) || 1
      const nx = mix(n.x, dx / length, weight),
        ny = mix(n.y, dy / length, weight)
      const norm = Math.hypot(nx, ny)
      n = pt(nx / norm, ny / norm)
    }
    return {
      a,
      b,
      nx: n.x,
      ny: n.y,
      gap: (b < 0 ? 12 : 16) * scale + 0.5,
      ra:
        b < 0 || (phone && weight > 0)
          ? interpolated(support[a], -n.x, -n.y)
          : support[a][opposite(k)],
      rb:
        b < 0
          ? 0
          : phone && weight > 0
            ? interpolated(support[b], n.x, n.y)
            : support[b][k],
      fixed:
        b < 0
          ? (r.x + r.w / 2) * n.x +
            (r.y + r.h / 2) * n.y +
            (Math.abs(n.x) * r.w + Math.abs(n.y) * r.h) / 2
          : 0
    }
  })
  const base = roster.map((s) => ({ ...s }))
  const designDistance = Math.max(
    Math.abs(Math.log(w / rw)),
    Math.abs(Math.log(h / rh))
  )
  const driftRoom =
    (9 - (phone ? 4 * weight : 0)) * scale * Math.min(1, 3 * designDistance)
  const maxMove = Math.min(w, h) * (0.0098 + 0.5 * Math.min(1, designDistance))
  for (let pass = 0; pass < 12; pass++) {
    let worst = 0
    for (const c of constraints) {
      const a = roster[c.a],
        b = roster[c.b]
      if (!a.d || (b && !b.d)) continue
      const g =
        c.gap +
        driftRoom * (b ? 2 : 1) +
        c.fixed +
        a.d * c.ra +
        (b ? b.d * c.rb : 0)
      const error = g - (a.x - (b?.x ?? 0)) * c.nx - (a.y - (b?.y ?? 0)) * c.ny
      if (error <= 0.005) continue
      worst = Math.max(worst, error)
      const v = error * (b ? 0.5 : 1)
      a.x += v * c.nx
      a.y += v * c.ny
      if (b) {
        b.x -= v * c.nx
        b.y -= v * c.ny
      }
    }
    for (let i = 0; i < roster.length; i++) {
      const s = roster[i],
        p = base[i],
        dx = s.x - p.x,
        dy = s.y - p.y
      const k = Math.min(1, maxMove / (Math.hypot(dx, dy) || 1))
      s.x = clamp(p.x + k * dx, s.d * support[i][12], w - s.d * support[i][0])
      s.y = clamp(p.y + k * dy, s.d * support[i][18], h - s.d * support[i][6])
    }
    if (worst < 0.02) break
  }
  function capacity() {
    let fit = 1
    for (const c of constraints) {
      const a = roster[c.a],
        b = roster[c.b]
      if (!a.d || (b && !b.d)) continue
      const span = a.d * c.ra + (b ? b.d * c.rb : 0)
      fit = Math.min(
        fit,
        ((a.x - (b?.x ?? 0)) * c.nx +
          (a.y - (b?.y ?? 0)) * c.ny -
          c.gap -
          driftRoom * (b ? 2 : 1) -
          c.fixed) /
          span
      )
    }
    return fit
  }
  let factor = capacity()
  for (const id of [9, 8, 1]) {
    if (factor >= 0.55) break
    roster[id].d = 0
    factor = capacity()
  }
  for (const s of roster)
    s.d = Math.max(
      s.d * clamp(factor),
      s.d
        ? Math.max(
            0,
            s.d - 0.0098 * Math.min(w, h) - 2.5 * designDistance * s.d
          )
        : 0
    )
  return { roster, constraints, boxes, phone }
}
