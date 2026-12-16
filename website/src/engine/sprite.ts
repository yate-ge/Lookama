import { liveliness } from './liveliness'
import { fitEyeRoom } from './eye-room'
import { expressionCover } from './cover'
import { dizzyPupils, dizzyRise, dizzyTilt } from './expression'
import { contour, type Shape } from './geometry'
import {
  apply,
  basis,
  clamp,
  compose,
  matrix,
  mix,
  pt,
  rad,
  tau,
  transformed,
  type Matrix,
  type Point
} from './math'
import { eye, covered } from './eyes'
import { feeling, type Expression } from './motion'
export type Mouth = 'smile' | 'cat' | 'line' | 'round' | 'open'
export interface Sprite {
  eyeSize: number
  shape: Shape
  body: string
  eye: string
  mouth?: Mouth
  eyes?: 'dot' | 'single' | 'oval' | 'halfMoon' | 'square' | 'linked'
  pupil?: number
  pupils?: boolean
  style?: 'jelly' | 'softGlow' | 'line'
  accessory?: 'roundGlasses' | 'sunglasses' | 'bowTie' | 'glasses' | 'goldGlasses' | 'monocle'
  neck?: 'bowTie'
}
const offsets: Partial<Record<Shape, number[]>> = {
  capsule: [-0.044766, 0.077537],
  galet: [-0.011836, 0.020501],
  nuage: [-0.017075, 0.029574],
  triangle: [-0.003002, 0.0052],
  caca: [0, 0.17]
}
export function eyeOffset(shape: Shape, from: Shape = shape, age = Infinity) {
  const a = offsets[from] ?? [0, 0],
    b = offsets[shape] ?? [0, 0],
    u = 1 - (1 - clamp(age / 0.45)) ** 5
  return pt(mix(a[0], b[0], u), mix(a[1], b[1], u))
}
const r2 = (v: number) => Math.round(v * 100) / 100
export const spriteScale = (diameter: number) => diameter / (0.563 * 260)
let triangleSeatY: number | undefined
function tieSeatY() {
  if (triangleSeatY !== undefined) return triangleSeatY
  const rim = contour('triangle').points
  let support = Infinity
  for (let i = -4; i <= 4; i++) {
    const x = (i * 33) / 4
    let bottom = -Infinity
    for (let j = 0; j < rim.length; j++) {
      const a = rim[j],
        b = rim[(j + 1) % rim.length]
      if (a.x !== b.x && (a.x - x) * (b.x - x) <= 0)
        bottom = Math.max(bottom, a.y + ((b.y - a.y) * (x - a.x)) / (b.x - a.x))
    }
    support = Math.min(support, bottom)
  }
  triangleSeatY = support - 14 - 8
  return triangleSeatY
}

function pose(
  spec: Sprite,
  layout: Matrix,
  gaze: Point,
  time: number,
  e: Expression,
  headGaze = gaze,
  liftCap = -Infinity
) {
  const g = contour(spec.shape),
    f = feeling(e)
  const gx = headGaze.x * f.follow,
    gy = headGaze.y * f.follow
  const sway =
    8 * (f.swing * (e.swayBoost ?? 1) + e.shake) + 5 * (e.tremor ?? 0)
  const yaw = gx * 32 + f.turn + sway,
    pitch = -gy * 26
  const roll =
    gx * 32 * 0.28 +
    f.tilt +
    0.4 * sway +
    (e.mood === 'dizzy' && !e.still
      ? dizzyTilt(e.age, e.intensity ?? 1) * Math.min(1, f.dizzy * 2)
      : 0)
  const head = basis(yaw, pitch, roll)
  const thick =
    spec.shape === 'cercle' ? 100 : 0.62 * Math.min(g.halfW, g.halfH)
  const pivot = 0.3 * g.halfH,
    mid = head.turn(0, -pivot, 0)
  const { x: dx, y: dy, breath } = liveliness(time, 0, e.breath)
  const rise = Math.max(50 * (f.lift + f.heldLift), Math.min(0, liftCap))
  function bulge(x: number, y: number) {
    const t = Math.hypot(x, y) / g.radius(x, y)
    return thick * Math.sqrt(Math.max(0, 1 - t * t))
  }
  function see(x: number, y: number, z: number) {
    const v = head.turn(x, y, z),
      s = (1 - z / 550) / (1 - v[2] / 550)
    return {
      x: mid[0] + v[0] * s + dx,
      y: mid[1] + pivot + v[1] * s + dy + rise,
      scale: s
    }
  }
  function mount(x: number, y: number, upright = false) {
    const sx = clamp((bulge(x + 1, y) - bulge(x - 1, y)) * 0.5, -2, 2),
      sy = clamp((bulge(x, y + 1) - bulge(x, y - 1)) * 0.5, -2, 2)
    const u = Math.hypot(1, sx),
      v = Math.hypot(1, sy),
      n = Math.hypot(sx, sy, 1)
    const right = head.turn(1 / u, 0, sx / u),
      normal = head.turn(-sx / n, -sy / n, 1 / n)
    const down = upright
      ? head.turn(0, 1 / v, sy / v)
      : head.turn((-sx * sy) / (n * u), u / n, sy / (n * u))
    const p = see(x, y, bulge(x, y))
    return {
      frame: matrix(p.x, p.y, right[0], right[1], down[0], down[1]),
      normal,
      scale: p.scale
    }
  }
  const wide = Math.hypot(
    Math.cos(yaw * rad),
    (thick / g.halfW) * Math.sin(yaw * rad)
  )
  const tall = Math.hypot(
    Math.cos(pitch * rad),
    (thick / g.halfH) * Math.sin(pitch * rad)
  )
  const co = Math.cos(roll * rad),
    si = Math.sin(roll * rad)
  const bodyFrame = compose(
    layout,
    matrix(
      mid[0] + dx,
      (mid[1] + pivot + rise) * breath + dy,
      wide * co * (1 + f.swell),
      wide * si * breath * (1 + f.swell),
      -tall * si * (1 + f.swell),
      tall * co * breath * (1 + f.swell)
    )
  )
  function collar() {
    const tie = mount(0, tieSeatY())
    const centre = see(0, 0, 0)
    const within = (x: number, y: number) => {
      const p = apply(tie.frame, x * tie.scale, y * tie.scale)
      const u = p.x - centre.x,
        v = p.y - centre.y
      const localX = (co * u + si * v) / (wide * (1 + f.swell)),
        localY = (-si * u + co * v) / (tall * (1 + f.swell))
      return Math.hypot(localX, localY) <= g.radius(localX, localY)
    }
    for (let step = 0; step < 12; step++) {
      if (
        within(-33, -14) &&
        within(33, -14) &&
        within(-33, 14) &&
        within(33, 14)
      )
        break
      tie.frame.x += (centre.x - tie.frame.x) * 0.06
      tie.frame.y += (centre.y - tie.frame.y) * 0.06
    }
    return tie
  }
  const body = transformed(g.path, bodyFrame)
  const extras: Point[][] = []
  if (spec.shape === 'robot') {
    const peak = see(0, -60.5, 8),
      standing = basis(yaw, pitch + 8, roll)
    const normal = standing.turn(0, -Math.sin(70 * rad), Math.cos(70 * rad))
    const spine = Array.from({ length: 17 }, (_, i) => {
      const t = i / 16,
        lean = 14 * t * t,
        lift = -10 + 48 * t
      return pt(
        peak.x + (standing.r[0] * lean + normal[0] * lift) * peak.scale,
        peak.y + (standing.r[1] * lean + normal[1] * lift) * peak.scale
      )
    })
    const stalk = new Path2D(),
      left: Point[] = [],
      right: Point[] = []
    for (let i = 0; i < 17; i++) {
      const a = spine[Math.max(0, i - 1)],
        b = spine[Math.min(16, i + 1)],
        n = Math.hypot(b.x - a.x, b.y - a.y)
      const k = (3 * (1 - (0.2 * i) / 16) * peak.scale) / (n || 1)
      left.push(pt(spine[i].x - (b.y - a.y) * k, spine[i].y + (b.x - a.x) * k))
      right.push(pt(spine[i].x + (b.y - a.y) * k, spine[i].y - (b.x - a.x) * k))
    }
    for (const p of left.concat(right.reverse()).reverse())
      stalk.lineTo(p.x, p.y)
    stalk.closePath()
    const tail = spine[16],
      a = spine[15],
      n = Math.hypot(tail.x - a.x, tail.y - a.y)
    const ball = pt(
      tail.x + ((tail.x - a.x) / n) * 8.8 * peak.scale,
      tail.y + ((tail.y - a.y) / n) * 8.8 * peak.scale
    )
    stalk.moveTo(ball.x + 11 * peak.scale, ball.y)
    stalk.arc(ball.x, ball.y, 11 * peak.scale, 0, tau)
    extras.push(
      left.concat(right),
      Array.from({ length: 24 }, (_, i) =>
        pt(
          ball.x + 11 * peak.scale * Math.cos((i * tau) / 24),
          ball.y + 11 * peak.scale * Math.sin((i * tau) / 24)
        )
      )
    )
    body.addPath(transformed(stalk, layout))
  }
  const offset = eyeOffset(spec.shape)
  function resting(side: number) {
    const angle = side * 15.46 * rad,
      x = Math.sin(angle) * 100,
      y = -Math.sin(8 * rad) * Math.cos(angle) * 100
    const fit = (g.radius(x, y) / 100) * (spec.shape === 'caca' ? 0.82 : 1)
    return pt(
      x *
        fit *
        (spec.shape === 'caca' ? 1.59 : 1) *
        (1 + 0.75 * (spec.eyeSize - 1)) +
        offset.x * 100,
      y * fit + offset.y * 100
    )
  }
  const seats = [resting(-1), resting(1)]
  const face = mount(
    (seats[0].x + seats[1].x) / 2,
    (seats[0].y + seats[1].y) / 2
  )
  const centres = seats.map((p) => see(p.x, p.y, bulge(p.x, p.y)))
  const eyes = (spec.eyes === 'single' ? [0] : [-1, 1]).map((side) => {
    const p = resting(side),
      m = mount(
        p.x,
        p.y +
          32.96 *
            spec.eyeSize *
            (e.mood === 'dizzy' && !e.still
              ? Math.min(1, f.dizzy * 2) *
                dizzyRise(side, e.age, e.intensity ?? 1)
              : 0),
        true
      )
    const posed = m.frame
    if (side !== 0)
      centres[side < 0 ? 0 : 1] = {
        ...centres[side < 0 ? 0 : 1],
        x: posed.x,
        y: posed.y
      }
    const frame = compose(
      layout,
      matrix(
        r2(posed.x),
        r2(posed.y),
        r2(posed.a * m.scale),
        r2(posed.b * m.scale),
        r2(posed.c * m.scale),
        r2(posed.d * m.scale)
      )
    )
    const shape = spec.eyes ?? 'round',
      cover = expressionCover(e, shape)
    const size =
      16.48 *
      spec.eyeSize *
      (side === 0 ? 1.25 : 1) *
      cover.scale *
      (shape === 'dot' || shape === 'linked' ? 0.46 : 1)
    const dot = spec.pupils ? (spec.pupil ?? 0.4) * cover.pupil : 0
    const aspect = shape === 'oval' ? 0.68 : 1
    const eyeFrame = compose(frame, matrix(0, 0, size, 0, 0, size * aspect))
    const look =
      e.mood === 'dizzy'
        ? dizzyPupils(e.still ? 0.2 : e.age, e.intensity ?? 1)
        : gaze
    const result = covered(
      eye(
        eyeFrame,
        pt(look.x * (1 - dot) * 0.7, look.y * (1 - dot / aspect) * 0.5),
        dot,
        dot / aspect
      ),
      e,
      side,
      shape,
      cover,
      1 / aspect
    )
    return result
  })
  face.frame.x = (centres[0].x + centres[1].x) / 2
  face.frame.y = (centres[0].y + centres[1].y) / 2
  fitEyeRoom(
    eyes,
    expressionCover(e, spec.eyes ?? 'round').scale,
    body,
    spec.eyes === 'halfMoon'
  )
  return {
    rise,
    body,
    eyes,
    face,
    centres,
    lensSize: {
      width: (18.6 + 18 * (spec.shape === 'capsule' ? 0.9 : 1)) * spec.eyeSize,
      height: (41.2 + 14 * (spec.shape === 'capsule' ? 0.9 : 1)) * spec.eyeSize
    },
    layout,
    bodyFrame,
    extras,
    tie: spec.accessory === 'bowTie' || spec.neck === 'bowTie' ? collar() : undefined,
    turn: pt(Math.sin(yaw * rad), -Math.sin(pitch * rad)),
    faceFrame: compose(layout, compose(face.frame, matrix(0, 0, face.scale)))
  }
}
export function sprite(
  spec: Sprite,
  layout: Matrix,
  gaze: Point,
  time: number,
  e: Expression,
  headGaze = gaze
) {
  const frame = pose(spec, layout, gaze, time, e, headGaze)
  if (spec.shape === 'robot' && frame.rise < 0) {
    const top = Math.min(...frame.extras.flat().map((p) => p.y))
    if (top < -118)
      return pose(spec, layout, gaze, time, e, headGaze, frame.rise - 118 - top)
  }
  return frame
}
export type SpriteFrame = ReturnType<typeof sprite>
