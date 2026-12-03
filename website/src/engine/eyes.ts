import {
  apply,
  clamp,
  compose,
  matrix,
  mix,
  pt,
  transformed,
  type Matrix,
  type Point
} from './math'
import { rounded } from './rounded'
import type { Expression } from './motion'
import {
  blinking,
  expressionCover,
  turning,
  fitPupil,
  narrows,
  turn,
  turnedPupil,
  type Cover,
  type Shape
} from './cover'
export interface Eye {
  clipped?: Path2D
  frame: Matrix
  lid: number
  curve: number
  soft: number
  pupil: Point
  pupilX: number
  pupilY: number
}
export function eye(
  frame: Matrix,
  pupil = pt(),
  pupilX = 0,
  pupilY = pupilX
): Eye {
  return { frame, pupil, pupilX, pupilY, lid: 0, curve: 0, soft: 0 }
}
export function covered(
  eye: Eye,
  e: Expression,
  side = 1,
  shape: Shape = 'round',
  rest = expressionCover(e, shape),
  aspect = 1
) {
  const c = turning(
    blinking(rest, e.blink),
    e.age,
    e.mood === 'dizzy' && !e.still ? 1 : 0
  )
  const base = shape === 'halfMoon' ? Math.max(0, 0.38 - c.raise) : 0
  const lid = base + ((1 - base) * (c.lidInner + c.lidOuter)) / 2,
    cheek = (1 - base) * c.cheek
  eye.lid = lid || -cheek
  eye.curve = lid ? c.lidRound : c.cheekRound
  eye.soft = 0.2 * c.soft * (1 - base)
  const angle = turn(c, side),
    middle = base
  if (
    shape === 'square' ||
    (Math.abs(aspect - 1) > 0.001 && (lid > 0.001 || cheek > 0.001)) ||
    Math.abs(c.lidInner - c.lidOuter) > 0.0001 ||
    (lid > 0.0001 && cheek > 0.0001) ||
    Math.abs(angle) > 0.0001
  ) {
    const local = cut(c, base, side, aspect, shape)
    const co = Math.cos(angle),
      si = Math.sin(angle)
    eye.clipped = transformed(
      local,
      matrix(
        (middle * si) / aspect,
        middle * (1 - co),
        co,
        si * aspect,
        -si / aspect,
        co
      )
    )
  }
  if (eye.pupilY > 0 && narrows(c)) {
    const old = eye.pupilY
    const fit = fitPupil(
      c,
      e.blink > 0 ? rest : c,
      old * 2,
      eye.pupil.y,
      base * 2 - 1,
      2 * (1 - base)
    )
    eye.pupilY = fit.d / 2
    eye.pupilX *= eye.pupilY / old
    eye.pupil = turnedPupil({ ...eye.pupil, y: fit.y }, middle, angle)
  }
  return eye
}
function cut(
  c: Cover,
  base: number,
  side: number,
  aspect: number,
  shape: Shape
) {
  const hi: Point[] = [],
    lo: Point[] = [],
    top = base * 2 - 1,
    h = 2 * (1 - base)
  const curve = (x: number, r: number) =>
    r - Math.sqrt(Math.max(0, r * r - (x * aspect) ** 2))
  for (let i = 0; i <= 160; i++) {
    const x = -Math.cos((i * Math.PI) / 160)
    const corner = 0.56 * Math.min(aspect, 1)
    const rim =
      shape === 'square'
        ? 1 -
          corner +
          Math.sqrt(
            Math.max(
              0,
              corner ** 2 -
                Math.max(0, Math.abs(x * aspect) - aspect + corner) ** 2
            )
          )
        : Math.sqrt(Math.max(0, 1 - x * x))
    const lid =
      c.lidRound > 0.05
        ? (c.lidInner + c.lidOuter) / 2
        : (c.lidOuter +
            c.lidInner +
            (c.lidOuter - c.lidInner) * (side ? side * x : Math.abs(x))) /
          2
    const r = 1.15 * Math.max(aspect, h / 2)
    const a = Math.max(
      -rim,
      top,
      top + h * lid - (c.lidRound > 0.05 ? curve(x, r / c.lidRound) : 0)
    )
    const b = Math.min(
      rim,
      1 -
        h * c.cheek +
        (c.cheek > 0.001 ? curve(x, r / Math.max(0.05, c.cheekRound)) : 2)
    )
    if (b >= a) {
      hi.push(pt(x, a))
      lo.push(pt(x, b))
    }
  }
  const radius = Math.min(
    0.1 * h * c.soft,
    0.4 * (1 - Math.max(c.lidInner, c.lidOuter) - c.cheek) * h
  )
  if (radius > 0.0001) return rounded(hi, lo, radius, aspect)
  const points = hi.concat(lo.reverse())
  const path = new Path2D()
  for (const p of points) path.lineTo(p.x, p.y)
  path.closePath()
  return path
}
export function blendEye(a: Eye, b: Eye, t: number): Eye {
  if (t <= 0) return { ...a, frame: { ...a.frame } }
  if (t >= 1) return { ...b, frame: { ...b.frame } }
  const frame = { ...a.frame }
  for (const key of ['a', 'b', 'c', 'd', 'x', 'y'] as const)
    frame[key] = mix(a.frame[key], b.frame[key], t)
  return {
    frame,
    lid: mix(a.lid, b.lid, t),
    curve: mix(a.curve, b.curve, t),
    soft: mix(a.soft, b.soft, t),
    pupil: pt(mix(a.pupil.x, b.pupil.x, t), mix(a.pupil.y, b.pupil.y, t)),
    pupilX: mix(a.pupilX, b.pupilX, t),
    pupilY: mix(a.pupilY, b.pupilY, t)
  }
}
function exposed(
  amount: number,
  curve: number,
  soft: number,
  points?: Point[]
) {
  const path = new Path2D()
  function arc(
    x: number,
    y: number,
    r: number,
    a: number,
    b: number,
    reverse = false
  ) {
    path.arc(x, y, r, a, b, reverse)
    if (points) {
      let span = b - a
      if (reverse && span > 0) span -= 2 * Math.PI
      if (!reverse && span < 0) span += 2 * Math.PI
      for (let i = 0; i <= 32; i++) {
        const angle = a + (span * i) / 32
        points.push(pt(x + Math.cos(angle) * r, y + Math.sin(angle) * r))
      }
    }
  }
  if (amount < 0.0001) {
    arc(0, 0, 1, 0, Math.PI * 2)
    return path
  }
  const cut = 2 * amount - 1,
    fillet = Math.min(soft, 0.8 * (1 - amount))
  const R = curve > 0.001 ? 1.15 / curve : 1e5,
    cy = cut - R
  const r = 1 - fillet,
    cover = R + fillet
  const y = clamp(((cy - cover) * (cy + cover) + r * r) / (2 * cy), -r, r)
  const x = Math.sqrt(Math.max(0, r * r - y * y))
  const angle = Math.atan2(y, x),
    lidAngle = Math.atan2(y - cy, x)
  arc(0, 0, 1, angle, Math.PI - angle)
  if (fillet > 0.00001) arc(-x, y, fillet, Math.PI - angle, -lidAngle)
  if (curve > 0.001) arc(0, cy, R, Math.PI - lidAngle, lidAngle, true)
  else path.lineTo(x, cut)
  if (fillet > 0.00001) arc(x, y, fillet, lidAngle + Math.PI, angle)
  path.closePath()
  return path
}
export function visibleEyeWidth(e: Eye) {
  const rim: Point[] = []
  exposed(Math.abs(e.lid), e.curve, e.soft, rim)
  const xs = rim.map((p) => apply(e.frame, p.x, e.lid < 0 ? -p.y : p.y).x)
  return Math.max(...xs) - Math.min(...xs)
}
export function eyePath(e: Eye) {
  if (e.clipped) return transformed(e.clipped, e.frame)
  const local = exposed(Math.abs(e.lid), e.curve, e.soft)
  return transformed(
    local,
    e.lid < 0 ? compose(e.frame, matrix(0, 0, 1, 0, 0, -1)) : e.frame
  )
}
export function drawEye(
  ctx: CanvasRenderingContext2D,
  e: Eye,
  ink: string,
  pupilInk?: string
) {
  const path = eyePath(e)
  const hasPupil = e.pupilX > 0.001 && e.pupilY > 0.001 && e.lid < 0.79
  ctx.fillStyle = ink
  if (!hasPupil) {
    ctx.fill(path)
    return path
  }
  const dot = new Path2D()
  dot.ellipse(e.pupil.x, e.pupil.y, e.pupilX, e.pupilY, 0, 0, 2 * Math.PI)
  const pupil = transformed(dot, e.frame)
  ctx.save()
  ctx.clip(path)
  if (pupilInk) {
    ctx.fill(path)
    ctx.fillStyle = pupilInk
    ctx.fill(pupil)
  } else {
    const ring = new Path2D(path)
    ring.addPath(pupil)
    ctx.fill(ring, 'evenodd')
  }
  ctx.restore()
  return path
}
