import radii from './radii.json'
import { mix, pt, tau } from './math'
export type Shape = keyof typeof radii
export function profile(shape: Shape) {
  const samples = radii[shape],
    n = samples.length
  const points = samples.map((r, i) =>
    pt(100 * r * Math.cos((i * tau) / n), 100 * r * Math.sin((i * tau) / n))
  )
  const path = new Path2D()
  path.moveTo(points[0].x, points[0].y)
  for (let i = 0; i < n; i++) {
    const p = points[(i + n - 1) % n],
      a = points[i],
      b = points[(i + 1) % n],
      c = points[(i + 2) % n]
    path.bezierCurveTo(
      a.x + (b.x - p.x) / 6,
      a.y + (b.y - p.y) / 6,
      b.x - (c.x - a.x) / 6,
      b.y - (c.y - a.y) / 6,
      b.x,
      b.y
    )
  }
  path.closePath()
  function radius(x: number, y: number) {
    const index = ((Math.atan2(y, x) / tau + 1) % 1) * n,
      i = Math.floor(index)
    return mix(samples[i], samples[(i + 1) % n], index - i) * 100
  }
  return {
    path,
    radius,
    points,
    halfW: Math.max(...points.map((p) => Math.abs(p.x))),
    halfH: Math.max(...points.map((p) => Math.abs(p.y)))
  }
}
const cache = new Map<Shape, ReturnType<typeof profile>>()
export function contour(shape: Shape) {
  let data = cache.get(shape)
  if (!data) {
    data = profile(shape)
    cache.set(shape, data)
  }
  return data
}
