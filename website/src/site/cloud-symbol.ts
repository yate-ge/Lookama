import { clamp, pt, type Point } from '../engine/math'
import { markSeat } from '../engine/symbol-seat'
import { symbolReach, type SymbolName } from '../engine/symbols'
import type { Box } from './home-layout'

export function cloudSymbolSeat(
  name: SymbolName,
  box: Box,
  rim: Point[],
  intensity: number,
  still: boolean,
  w: number,
  h: number,
  title: Box,
  scale: number
) {
  const { k } = markSeat(name, 'beside', box, intensity)
  const [x0, y0, x1, y1] = symbolReach(name, still)
  const sw = (x1 - x0) * k,
    sh = (y1 - y0) * k
  const shoulder = rim.reduce((best, p) =>
    p.x * 0.65 + p.y < best.x * 0.65 + best.y ? p : best
  )
  const gap = 24 * scale,
    margin = Math.min(6 * scale, 4),
    ideal = shoulder.x - sw / 2
  const regions = [
    [margin, w - margin - sw, title.y + title.h + gap, h - margin - sh],
    [title.x + title.w + gap, w - margin - sw, margin, h - margin - sh],
    [margin, title.x - gap - sw, margin, h - margin - sh],
    [margin, w - margin - sw, margin, title.y - gap - sh]
  ]
  let best = Infinity,
    at = pt(clamp(ideal, 0, w - sw) - x0 * k, -y0 * k)
  for (const [left, right, top, bottom] of regions) {
    if (right < left || bottom < top) continue
    const x = clamp(ideal, left, right)
    let crown = Infinity
    for (let i = 0; i < rim.length; i++) {
      const a = rim[i],
        b = rim[(i + 1) % rim.length]
      if (a.x >= x && a.x <= x + sw) crown = Math.min(crown, a.y)
      for (const edge of [x, x + sw]) {
        if (edge <= Math.min(a.x, b.x) || edge >= Math.max(a.x, b.x)) continue
        crown = Math.min(
          crown,
          a.y + ((edge - a.x) * (b.y - a.y)) / (b.x - a.x)
        )
      }
    }
    if (!Number.isFinite(crown)) continue
    const target = crown - 8 * scale - sh,
      y = clamp(target, top, bottom)
    const score = Math.abs(x - ideal) + 3 * Math.abs(y - target)
    if (score < best) {
      best = score
      at = pt(x - x0 * k, y - y0 * k)
    }
  }
  return { at, k }
}
