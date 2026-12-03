import { wordBoundary } from './word-boundary'
import radii from '../engine/radii.json'
import { clamp, pt, tau, type Point } from '../engine/math'
import type { SpriteFrame } from '../engine/sprite'
import { sprites } from './roster'
import type { Layout } from './layout'

const samples = 128
const tables = Object.fromEntries(
  Object.entries(radii).map(([shape, r]) => {
    const rim = r.map((v, i) =>
      pt(
        100 * v * Math.cos((tau * i) / r.length),
        100 * v * Math.sin((tau * i) / r.length)
      )
    )
    return [
      shape,
      Array.from({ length: samples }, (_, i) => {
        const x = Math.cos((i * tau) / samples),
          y = Math.sin((i * tau) / samples)
        const v = rim.map((p) => p.x * x + p.y * y)
        let max = Math.max(...v)
        for (let j = 0; j < v.length; j++) {
          const a = v[(j + v.length - 1) % v.length],
            b = v[j],
            c = v[(j + 1) % v.length],
            d = v[(j + 2) % v.length]
          const A = (-a + 3 * b - 3 * c + d) / 2,
            B = (2 * a - 5 * b + 4 * c - d) / 2,
            C = (c - a) / 2
          const det = B * B - 3 * A * C
          if (det < 0) continue
          const roots =
            Math.abs(A) < 1e-10
              ? [-C / (2 * B)]
              : [
                  (-B + Math.sqrt(det)) / (3 * A),
                  (-B - Math.sqrt(det)) / (3 * A)
                ]
          for (const t of roots)
            if (t > 0 && t < 1)
              max = Math.max(max, ((A * t + B) * t + C) * t + b)
        }
        return max
      })
    ]
  })
)
export interface MovingHead {
  id: number
  frame: SpriteFrame
  at: Point
  paint: (shift: Point) => void
}
function reach(head: MovingHead, nx: number, ny: number) {
  const { id, frame: f, at } = head,
    m = f.bodyFrame
  const u = m.a * nx + m.b * ny,
    v = m.c * nx + m.d * ny,
    t = (Math.atan2(v, u) / tau + 1) * samples,
    i = Math.floor(t),
    s = t - i
  const table = tables[sprites[id].shape]
  let value =
    (m.x - at.x) * nx +
    (m.y - at.y) * ny +
    (Math.hypot(u, v) *
      ((1 - s) * table[i % samples] + s * table[(i + 1) % samples])) /
      Math.cos(Math.PI / samples)
  if (f.extras.length) {
    const a = f.layout,
      dx = a.a * nx + a.b * ny,
      dy = a.c * nx + a.d * ny
    const origin = (a.x - at.x) * nx + (a.y - at.y) * ny
    for (const loop of f.extras)
      for (const p of loop)
        value = Math.max(value, origin + p.x * dx + p.y * dy)
  }
  return value + (f.extras.length ? 0.15 : 0.015) * Math.hypot(m.a, m.b)
}
export function contacts(
  l: Layout,
  heads: MovingHead[],
  strength: number,
  pressed: boolean
) {
  const byId: MovingHead[] = []
  for (const h of heads) byId[h.id] = h
  const delta = heads.map(() => pt())
  const index: number[] = []
  heads.forEach((h, i) => (index[h.id] = i))
  const contacts: {
    i: number
    j: number
    x: number
    y: number
    depth: number
  }[] = []
  for (const c of l.plan.constraints) {
    const a = byId[c.a],
      b = byId[c.b]
    if (!a || (c.b >= 0 && !b)) continue
    const dx = a.at.x - (b?.at.x ?? 0),
      dy = a.at.y - (b?.at.y ?? 0)
    const room = dx * c.nx + dy * c.ny - c.fixed - c.gap
    if (
      room >
      (l.roster[c.a].d + (b ? l.roster[c.b].d : 0)) * 1.25 + 55 * l.scale
    )
      continue
    const rect = l.plan.boxes[-1 - c.b],
      piece = -1 - c.b
    function depth(nx: number, ny: number) {
      const fixed = b
        ? 0
        : !pressed && piece < 4
          ? wordBoundary(l.titles[0], piece, nx, ny)
          : (rect.x + rect.w / 2) * nx +
            (rect.y + rect.h / 2) * ny +
            (Math.abs(nx) * rect.w + Math.abs(ny) * rect.h) / 2
      return (
        reach(a, -nx, -ny) +
        (b ? reach(b, nx, ny) : 0) +
        c.gap -
        0.4 +
        fixed -
        dx * nx -
        dy * ny
      )
    }
    let nx = c.nx,
      ny = c.ny,
      d = depth(nx, ny)
    if (d > 0) {
      const angle = Math.atan2(ny, nx)
      for (const offset of [
        -0.32, -0.16, -0.08, -0.04, 0.04, 0.08, 0.16, 0.32
      ]) {
        const x = Math.cos(angle + offset),
          y = Math.sin(angle + offset),
          candidate = depth(x, y)
        if (candidate < d) {
          d = candidate
          nx = x
          ny = y
        }
      }
      for (const step of [0.02, 0.01, 0.005]) {
        const angle = Math.atan2(ny, nx)
        for (const a of [angle - step, angle + step]) {
          const x = Math.cos(a),
            y = Math.sin(a),
            candidate = depth(x, y)
          if (candidate < d) {
            d = candidate
            nx = x
            ny = y
          }
        }
      }
    }
    if (d > -50 * l.scale)
      contacts.push({
        i: index[c.a],
        j: b ? index[c.b] : -1,
        x: nx,
        y: ny,
        depth: d
      })
  }
  const edges = heads.map((h) => [
    reach(h, -1, 0) - h.at.x,
    l.w - h.at.x - reach(h, 1, 0),
    reach(h, 0, -1) - h.at.y,
    l.h - h.at.y - reach(h, 0, 1)
  ])
  for (let pass = 0; pass < 80; pass++) {
    let error = 0
    for (const c of contacts) {
      const a = delta[c.i],
        b = delta[c.j],
        d = c.depth - (a.x - (b?.x ?? 0)) * c.x - (a.y - (b?.y ?? 0)) * c.y
      if (d <= 0.005) continue
      const k = b ? d / 2 : d
      a.x += k * c.x
      a.y += k * c.y
      if (b) {
        b.x -= k * c.x
        b.y -= k * c.y
      }
      error = Math.max(error, d)
    }
    delta.forEach((d, i) => {
      const [left, right, top, bottom] = edges[i]
      const x = clamp(d.x, left, right),
        y = clamp(d.y, top, bottom)
      error = Math.max(error, Math.abs(x - d.x), Math.abs(y - d.y))
      d.x = x
      d.y = y
    })
    if (error < 0.01) break
  }
  heads.forEach((h, i) =>
    h.paint(pt(delta[i].x * strength, delta[i].y * strength))
  )
}
