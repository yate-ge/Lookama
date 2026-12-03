import { apply, clamp, color, pt, transform, type Point } from './math'
import type { Sprite, SpriteFrame } from './sprite'

type Accessory = NonNullable<Sprite['accessory']>
type Tone = 'back' | 'front' | 'glass' | 'glint' | 'cloth' | 'fold' | 'band'
type Layer = { tone: Tone; loops: Point[][]; evenOdd?: boolean }
interface Geometry {
  layers: Layer[]
  outline: Point[][]
  alpha: number
}

const wing: Point[] = [pt(0, -4)]
for (const [cx, cy, x, y, count] of [
  [-27, -23, -31, -14, 8],
  [-36, 0, -31, 14, 4],
  [-27, 23, 0, 4, 8]
]) {
  const start = wing[wing.length - 1]
  for (let i = 1; i <= count; i++) {
    const t = i / count,
      u = 1 - t
    wing.push(
      pt(
        u * u * start.x + 2 * t * u * cx + t * t * x,
        u * u * start.y + 2 * t * u * cy + t * t * y
      )
    )
  }
}

function roundedBox(w: number, h: number, r: number, steps: number) {
  const points: Point[] = []
  const tangent = (4 * (Math.SQRT2 - 1)) / 3
  for (let q = 0; q < 4; q++) {
    const cx = (q === 0 || q === 3 ? 1 : -1) * (w / 2 - r),
      cy = (q < 2 ? 1 : -1) * (h / 2 - r)
    for (let j = 0; j <= steps; j++) {
      const t = j / steps,
        u = 1 - t
      const x = r * (u * u * u + 3 * u * u * t + 3 * u * t * t * tangent),
        y = r * (3 * u * u * t * tangent + 3 * u * t * t + t * t * t)
      const dx = [x, -y, -x, y][q],
        dy = [y, x, -y, -x][q]
      points.push(pt(cx + dx, cy + dy))
    }
  }
  return points
}
const knot = roundedBox(15, 18, 5.5, 4)

function bowTie(f: SpriteFrame): Geometry {
  const mount = f.tie!
  const layers: Layer[] = [],
    outline: Point[][] = []
  function layer(
    tone: Tone,
    points: Point[],
    height: number | ((x: number) => number),
    rim = true
  ) {
    const loop = points.map(({ x, y }) => {
      const p = apply(mount.frame, x * mount.scale, y * mount.scale)
      const z = typeof height === 'number' ? height : height(x)
      return pt(p.x + mount.normal[0] * z, p.y + mount.normal[1] * z)
    })
    layers.push({ tone, loops: [loop] })
    if (rim) outline.push(loop)
  }
  const rise = (x: number) => 2 + (5 * Math.abs(x)) / 31
  for (const side of [-1, 1]) {
    const half = wing.map((p) => pt(-side * p.x, p.y))
    if (side === -1) half.reverse()
    layer('fold', half, 0)
    layer('cloth', half, rise)
    for (const sign of [-1, 1])
      layer(
        'fold',
        [
          pt(side * 8, sign * 1.2),
          pt(side * 23, sign * 7.5),
          pt(side * 23, sign * 3.6)
        ],
        rise,
        false
      )
  }
  layer('fold', knot, 3)
  layer('band', knot, 8)
  return { layers, outline, alpha: 1 }
}

function glasses(f: SpriteFrame): Geometry {
  const [left, right] = f.centres,
    { frame: m, normal } = f.face
  const gap =
    Math.hypot(right.x - left.x, right.y - left.y) /
    Math.max(0.2, Math.hypot(m.a, m.b))
  const w = Math.max(8, Math.min(18.6 + 18 * 0.9, gap - 4)),
    h = 41.2 + 14 * 0.9
  const r = Math.min(0.36 * w, 0.3 * h),
    rim = Math.min(5.5, 0.14 * h)
  const outer = roundedBox(w, h, r, 4),
    inner = roundedBox(w - 2 * rim, h - 2 * rim, Math.max(1, r - rim), 4)
  const glint = roundedBox(w / 4, 3.2, 1.6, 2).map(({ x, y }) =>
    pt(
      x * Math.cos(-0.42) - y * Math.sin(-0.42) - w * 0.15,
      x * Math.sin(-0.42) + y * Math.cos(-0.42) - h * 0.24
    )
  )
  const layers: Layer[] = [],
    outline: Point[][] = []
  for (const lift of [2, 6]) {
    const place = (lens: number, p: Point) =>
      pt(
        f.centres[lens].x + p.x * m.a + p.y * m.c + normal[0] * lift,
        f.centres[lens].y + p.x * m.b + p.y * m.d + normal[1] * lift
      )
    const loops: Point[][] = []
    for (let lens = 0; lens < 2; lens++) {
      const edge = outer.map((p) => place(lens, p)),
        hole = inner.map((p) => place(lens, p))
      loops.push(edge, hole)
      outline.push(edge)
      if (lift === 6)
        layers.push(
          { tone: 'glass', loops: [hole] },
          { tone: 'glint', loops: [glint.map((p) => place(lens, p))] }
        )
    }
    const from = place(0, pt(w / 2 - 1.5, -3)),
      to = place(1, pt(-w / 2 + 1.5, -3))
    const top: Point[] = [],
      bottom: Point[] = []
    for (let i = 0; i <= 10; i++) {
      const t = i / 10,
        arch = 20 * t * (1 - t)
      const x = from.x + (to.x - from.x) * t - m.c * arch,
        y = from.y + (to.y - from.y) * t - m.d * arch
      top.push(pt(x - (m.c * rim) / 2, y - (m.d * rim) / 2))
      bottom.push(pt(x + (m.c * rim) / 2, y + (m.d * rim) / 2))
    }
    const bridge = top.concat(bottom.reverse())
    loops.push(bridge)
    outline.push(bridge)
    layers.push({ tone: lift === 2 ? 'back' : 'front', loops, evenOdd: true })
  }
  return { layers, outline, alpha: clamp(normal[2] / 0.12) }
}

const cache = new WeakMap<SpriteFrame, Geometry>()
function geometry(kind: Accessory, f: SpriteFrame) {
  let value = cache.get(f)
  if (!value) {
    value = kind === 'bowTie' ? bowTie(f) : glasses(f)
    cache.set(f, value)
  }
  return value
}
export function accessoryContours(kind: Sprite['accessory'], f: SpriteFrame) {
  return kind ? geometry(kind, f).outline : []
}

function luminance(hex: string) {
  return [0.2126, 0.7152, 0.0722].reduce(
    (sum, k, i) =>
      sum + (k * parseInt(hex.slice(1 + 2 * i, 3 + 2 * i), 16)) / 255,
    0
  )
}
function palette(s: Sprite): Record<Tone, string> {
  let frame =
    luminance(s.body) > 0.28
      ? color(s.body, '#000000', 0.58)
      : color(s.body, '#ffffff', 0.5)
  if (Math.abs(luminance(frame) - luminance(s.eye)) < 0.18)
    frame =
      luminance(frame) < 0.5
        ? color(s.body, '#ffffff', 0.72)
        : color(s.body, '#000000', 0.7)
  return {
    back: color(frame, '#000000', 0.3),
    front: frame,
    glass: s.eye + '29',
    glint: '#ffffff80',
    cloth: s.eye,
    fold: color(s.eye, s.body, 0.5),
    band: color(s.eye, s.body, 0.26)
  }
}
export function paintAccessory(
  ctx: CanvasRenderingContext2D,
  s: Sprite,
  f: SpriteFrame
) {
  if (!s.accessory) return
  const { layers, alpha } = geometry(s.accessory, f)
  const colors = palette(s)
  ctx.save()
  transform(ctx, f.layout)
  ctx.globalAlpha *= alpha
  for (const layer of layers) {
    ctx.fillStyle = colors[layer.tone]
    ctx.beginPath()
    for (const loop of layer.loops) {
      ctx.moveTo(loop[0].x, loop[0].y)
      for (let i = 1; i < loop.length; i++) ctx.lineTo(loop[i].x, loop[i].y)
      ctx.closePath()
    }
    ctx.fill(layer.evenOdd ? 'evenodd' : 'nonzero')
  }
  ctx.restore()
}
