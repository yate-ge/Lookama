import { clamp, mix, type Matrix } from './math'
import { contour, type Shape } from './geometry'
export type Surface = OffscreenCanvas | HTMLCanvasElement
export function surface(w: number, h: number): Surface {
  if (typeof OffscreenCanvas !== 'undefined') return new OffscreenCanvas(w, h)
  const c = document.createElement('canvas')
  c.width = w
  c.height = h
  return c
}
export function bounds(shape: Shape, m: Matrix) {
  let left = Infinity,
    right = -Infinity,
    top = Infinity,
    bottom = -Infinity
  for (const p of contour(shape).points) {
    const x = m.x + m.a * p.x + m.c * p.y,
      y = m.y + m.b * p.x + m.d * p.y
    left = Math.min(left, x)
    right = Math.max(right, x)
    top = Math.min(top, y)
    bottom = Math.max(bottom, y)
  }
  return { x: left, y: top, w: right - left, h: bottom - top }
}
type Box = ReturnType<typeof bounds>
function blur(input: Float32Array, w: number, h: number, sigma: number) {
  let a = input.slice(),
    b = new Float32Array(a.length)
  const ideal = Math.sqrt(4 * sigma * sigma + 1),
    small = Math.max(1, Math.floor((ideal - 1) / 2) * 2 + 1)
  const n = Math.round(
    (12 * sigma * sigma - 3 * small * small - 12 * small - 9) / (-4 * small - 4)
  )
  for (let pass = 0; pass < 3; pass++) {
    const span = pass < n ? small : small + 2,
      r = (span - 1) / 2
    for (const horizontal of [true, false]) {
      const length = horizontal ? w : h,
        lines = horizontal ? h : w,
        stride = horizontal ? 1 : w
      for (let line = 0; line < lines; line++) {
        const start = horizontal ? line * w : line
        let sum = r
        for (let i = 0; i <= r; i++) sum += a[start + i * stride]
        for (let i = 0; i < length; i++) {
          b[start + i * stride] = sum / span
          sum +=
            (i + r + 1 < length ? a[start + (i + r + 1) * stride] : 1) -
            (i >= r ? a[start + (i - r) * stride] : 1)
        }
      }
      ;[a, b] = [b, a]
    }
  }
  return a
}
export type Finish = 'jelly' | 'softGlow'
export interface MaterialRequest {
  key: string
  shape: Shape
  kind: Finish
  ink: string
  m: Matrix
  box: Box
  turnX: number
  turnY: number
  side: number
}
const rgb = (s: string) => [1, 3, 5].map((i) => parseInt(s.slice(i, i + 2), 16))
export function bake({
  shape,
  kind,
  ink,
  m,
  box,
  turnX,
  turnY,
  side
}: MaterialRequest) {
  const scale = side / Math.max(box.w, box.h),
    w = Math.ceil(box.w * scale),
    h = Math.ceil(box.h * scale)
  const c = surface(w, h),
    cc = c.getContext('2d') as CanvasRenderingContext2D
  cc.setTransform(
    m.a * scale,
    m.b * scale,
    m.c * scale,
    m.d * scale,
    (m.x - box.x) * scale,
    (m.y - box.y) * scale
  )
  cc.fill(contour(shape).path)
  const image = cc.getImageData(0, 0, w, h),
    pixels = image.data
  const pad = Math.ceil(0.27 * Math.min(w, h)),
    mw = w + 2 * pad,
    mh = h + 2 * pad
  const mask = new Float32Array(mw * mh).fill(1)
  for (let j = 0; j < h; j++)
    for (let i = 0; i < w; i++)
      mask[(j + pad) * mw + i + pad] = 1 - pixels[(j * w + i) * 4 + 3] / 255
  const layers =
    kind === 'jelly'
      ? [
          [0, -0.05, 0.1, 0.6, -0.38],
          [0, 0.03, 0.06, 0.5, 1]
        ]
      : [
          [0, 0, 0.2, 0.75, 0.45],
          [0, 0, 0.045, 0.6, 0.7],
          [-0.035, -0.045, 0.12, 0.55, 0.5]
        ]
  const unit = Math.min(box.w, box.h) * scale,
    base = rgb(ink)
  const lights = layers.map(([x, y, r, alpha, tone]) => ({
    x: Math.round(x * unit - 4 * box.w * scale) + 4 * box.w * scale,
    y: -Math.round(-y * unit),
    alpha,
    mask: blur(mask, mw, mh, r * unit * 0.47),
    rgb: base.map((v) => (tone < 0 ? v * (1 + tone) : mix(v, 255, tone)))
  }))
  for (let j = 0; j < h; j++)
    for (let i = 0; i < w; i++) {
      const u = (i + 0.5) / (box.w * scale),
        v = (j + 0.5) / (box.h * scale)
      const dist =
        kind === 'jelly'
          ? Math.hypot(u - 0.5, v - 0.98) / 0.55
          : Math.hypot(
              (u - 0.44 + turnX * 0.08) * w,
              (v - 0.42 + turnY * 0.06) * h
            ) /
            (0.72 * unit)
      const value = base.map((c) => {
        if (kind === 'softGlow')
          return dist < 0.5
            ? mix(c * 0.88, c, 2 * dist)
            : mix(c, mix(c, 255, 0.18), clamp(2 * dist - 1))
        const ground =
          v < 0.5
            ? mix(mix(c, 255, 0.4), c, 2 * v)
            : mix(c, c * 0.62, 2 * v - 1)
        if (dist >= 1) return ground
        const light =
          dist < 0.5
            ? mix(mix(c, 255, 0.8), mix(c, 255, 0.4), 2 * dist)
            : mix(c, 255, 0.4)
        return mix(
          ground,
          light,
          dist < 0.5 ? mix(0.7, 0.3, 2 * dist) : 0.6 * (1 - dist)
        )
      })
      for (const light of lights) {
        const x = i + pad - light.x,
          y = j + pad - light.y,
          x0 = Math.floor(x),
          y0 = Math.floor(y)
        const sample = (i: number, j: number) => light.mask[j * mw + i]
        const a =
          mix(
            mix(sample(x0, y0), sample(x0 + 1, y0), x - x0),
            mix(sample(x0, y0 + 1), sample(x0 + 1, y0 + 1), x - x0),
            y - y0
          ) * light.alpha
        for (let n = 0; n < 3; n++) value[n] = mix(value[n], light.rgb[n], a)
      }
      const idx = (j * w + i) * 4
      for (let n = 0; n < 3; n++) pixels[idx + n] = value[n]
      pixels[idx + 3] = 255
    }
  cc.resetTransform()
  cc.putImageData(image, 0, 0)
  return c
}
