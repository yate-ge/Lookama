import type { Point } from './math'

export function rounded(
  upper: Point[],
  lower: Point[],
  radius: number,
  aspect: number
) {
  const original = () => {
    const path = new Path2D()
    upper.forEach((p) => path.lineTo(p.x, p.y))
    for (let j = lower.length - 1; j >= 0; j--)
      path.lineTo(lower[j].x, lower[j].y)
    path.closePath()
    return path
  }
  if (upper.length < 2) return original()
  const x0 = upper[0].x,
    span = upper.at(-1)!.x - x0
  if (span * aspect <= 2 * radius) return original()
  const steps = 160,
    dx = span / steps,
    physical = dx * aspect
  const pen = Math.floor(radius / physical),
    reach = Math.ceil(radius / physical)
  if (pen === 0) return original()
  const disk = Array.from({ length: pen + 1 }, (_, i) =>
    Math.sqrt(Math.max(0, radius ** 2 - (i * physical) ** 2))
  )
  const top = new Float64Array(steps + 1),
    bottom = new Float64Array(steps + 1)
  for (let i = 0, j = 0; i <= steps; i++) {
    const x = x0 + i * dx
    while (j < upper.length - 2 && upper[j + 1].x < x) j++
    const u = (x - upper[j].x) / (upper[j + 1].x - upper[j].x)
    top[i] = upper[j].y + u * (upper[j + 1].y - upper[j].y)
    bottom[i] = lower[j].y + u * (lower[j + 1].y - lower[j].y)
  }
  const hi = new Float64Array(steps + 1).fill(Infinity),
    lo = new Float64Array(steps + 1).fill(-Infinity)
  let any = false
  for (let i = reach; i <= steps - reach; i++) {
    let up = -Infinity,
      down = Infinity
    for (let k = -pen; k <= pen; k++) {
      const r = disk[Math.abs(k)]
      up = Math.max(up, top[i + k] + r)
      down = Math.min(down, bottom[i + k] - r)
    }
    if (up > down) continue
    any = true
    for (let k = -pen; k <= pen; k++) {
      const r = disk[Math.abs(k)],
        j = i + k
      hi[j] = Math.min(hi[j], up - r)
      lo[j] = Math.max(lo[j], down + r)
    }
  }
  if (!any) return original()
  const path = new Path2D()
  for (let i = 0; i <= steps; i++)
    if (Number.isFinite(hi[i])) path.lineTo(x0 + i * dx, hi[i])
  for (let i = steps; i >= 0; i--)
    if (Number.isFinite(lo[i])) path.lineTo(x0 + i * dx, lo[i])
  path.closePath()
  return path
}
