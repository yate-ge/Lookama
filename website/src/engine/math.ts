export interface Point {
  x: number
  y: number
}
export interface Matrix extends Point {
  a: number
  b: number
  c: number
  d: number
}
export type Vec = [number, number, number]
export const pt = (x = 0, y = 0): Point => ({ x, y })
export const tau = 2 * Math.PI
export const rad = Math.PI / 180
export const clamp = (x: number, lo = 0, hi = 1) =>
  Math.max(lo, Math.min(hi, x))
export const mix = (a: number, b: number, t: number) => a + (b - a) * t
export const between = (a: Point, b: Point, t: number) =>
  pt(mix(a.x, b.x, t), mix(a.y, b.y, t))
export function smooth(x: number) {
  const u = clamp(x)
  return u * u * (3 - 2 * u)
}
export const phase = (p: number, start: number, end: number) =>
  smooth((p - start) / (end - start))
export function color(a: string, b: string, t: number) {
  if (t <= 0) return a
  if (t >= 1) return b
  const channel = (i: number) =>
    Math.round(
      mix(parseInt(a.slice(i, i + 2), 16), parseInt(b.slice(i, i + 2), 16), t)
    )
      .toString(16)
      .padStart(2, '0')
  return '#' + channel(1) + channel(3) + channel(5)
}
export function matrix(x = 0, y = 0, a = 1, b = 0, c = 0, d = a): Matrix {
  return { x, y, a, b, c, d }
}
export function apply(m: Matrix, x: number, y: number) {
  return pt(m.x + m.a * x + m.c * y, m.y + m.b * x + m.d * y)
}
export function compose(m: Matrix, n: Matrix): Matrix {
  const o = apply(m, n.x, n.y)
  return matrix(
    o.x,
    o.y,
    m.a * n.a + m.c * n.b,
    m.b * n.a + m.d * n.b,
    m.a * n.c + m.c * n.d,
    m.b * n.c + m.d * n.d
  )
}
export function transform(ctx: CanvasRenderingContext2D, m: Matrix) {
  ctx.transform(m.a, m.b, m.c, m.d, m.x, m.y)
}
export function transformed(path: Path2D, m: Matrix) {
  const result = new Path2D()
  result.addPath(path, { a: m.a, b: m.b, c: m.c, d: m.d, e: m.x, f: m.y })
  return result
}
export function basis(yaw: number, pitch: number, roll: number) {
  function spin(u: Vec, v: Vec, angle: number): [Vec, Vec] {
    const c = Math.cos(angle * rad),
      s = Math.sin(angle * rad)
    return [
      u.map((n, i) => n * c + v[i] * s) as Vec,
      v.map((n, i) => n * c - u[i] * s) as Vec
    ]
  }
  let [f, r] = spin([0, 0, 1], [1, 0, 0], yaw)
  let d: Vec = [0, 1, 0]
  ;[d, f] = spin(d, f, pitch)
  ;[r, d] = spin(r, d, roll)
  function turn(x: number, y: number, z: number): Vec {
    return [0, 1, 2].map((i) => r[i] * x + d[i] * y + f[i] * z) as Vec
  }
  return { f, r, d, turn }
}
export function noise(time: number, period: number, seed: number) {
  const a = (time / period) * tau
  return (
    0.55 * Math.sin(a + seed) +
    0.3 * Math.sin(2 * a + seed * 1.7 + 1.1) +
    0.15 * Math.sin(3 * a + seed * 2.3 + 2.4)
  )
}
export function toward(target: Point, from: Point, scale = 1) {
  const dx = target.x - from.x,
    dy = target.y - from.y,
    n = Math.hypot(dx, dy)
  const k = 0.95 / Math.max(n, 260 * scale)
  return n < scale ? pt() : pt(dx * k, dy * k)
}
