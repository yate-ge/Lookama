import { apply, pt, tau, type Point } from './math'
import type { Eye } from './eyes'
import { surface } from './lighting'
let scratch: CanvasRenderingContext2D | undefined
export function fitEyeRoom(
  eyes: Eye[],
  wanted: number,
  outline?: Path2D,
  halfMoon = false
) {
  if (wanted <= 1.0005 || !eyes.length) return
  const ctx = (scratch ??= surface(1, 1).getContext(
    '2d'
  ) as CanvasRenderingContext2D)
  const rings = eyes.map(({ frame }) => {
    const start = halfMoon ? Math.asin(-0.24) : 0,
      end = halfMoon ? Math.PI - start : tau
    return Array.from({ length: 33 }, (_, i) => {
      const a = start + ((end - start) * i) / 32
      return apply(frame, Math.cos(a) / wanted, Math.sin(a) / wanted)
    })
  })
  const margin =
    0.05 *
    Math.max(
      ...rings.map(
        (r) => Math.max(...r.map((p) => p.x)) - Math.min(...r.map((p) => p.x))
      )
    )
  const grown = (s: number) =>
    rings.map((r, i) =>
      r.map((p) => {
        const c = eyes[i].frame,
          dx = (p.x - c.x) * s,
          dy = (p.y - c.y) * s,
          k = 1 + margin / Math.max(0.0001, Math.hypot(dx, dy))
        return pt(c.x + dx * k, c.y + dy * k)
      })
    )
  const polygon = (points: Point[]) => {
    const path = new Path2D()
    for (const p of points) path.lineTo(p.x, p.y)
    path.closePath()
    return path
  }
  function fits(scale: number) {
    const rings = grown(scale)
    if (
      outline &&
      rings.some((r) => r.some((p) => !ctx.isPointInPath(outline, p.x, p.y)))
    )
      return false
    if (rings.length < 2) return true
    const paths = rings.map(polygon)
    return !rings.some((r, i) =>
      r.some((p) => ctx.isPointInPath(paths[1 - i], p.x, p.y))
    )
  }
  let hi = Math.min(1.12, wanted),
    lo = 1
  if (fits(hi)) lo = hi
  else if (fits(1))
    for (let i = 0; i < 10; i++) {
      const mid = (lo + hi) / 2
      if (fits(mid)) lo = mid
      else hi = mid
    }
  for (const { frame } of eyes)
    for (const k of ['a', 'b', 'c', 'd'] as const) frame[k] *= lo / wanted
}
