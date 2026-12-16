import { fitEyeRoom } from './eye-room'
import poses from './bust-poses.json'
import {
  apply,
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
import { expressionCover } from './cover'
import { lookValue, dizzyPupils, dizzyRise, dizzyTilt } from './expression'
import { covered, eye } from './eyes'
import { feeling, type Expression } from './motion'
export function bustLayout(
  w: number,
  h: number,
  zoom: number,
  x: number,
  y: number
) {
  const base = (Math.min(w, h) * 0.45) / 184,
    inset = base * Math.min(zoom, 1.1),
    k = base * zoom
  return matrix(
    w / 2 + x * Math.max(0, w / 2 - 92 * inset),
    h / 2 + y * Math.max(0, h / 2 - 84 * inset) - 84 * k,
    k
  )
}
export function bust(
  layout: Matrix,
  gaze: Point,
  time: number,
  e: Expression,
  headGaze = gaze,
  frontFacing = false
) {
  const f = feeling(e),
    rest = poses[frontFacing ? 0 : 1],
    steady = rest.yaw + headGaze.x * 18 * f.follow
  const yaw = clamp(
    steady +
      f.turn +
      4 * (e.tremor ?? 0) +
      6 *
        (f.dizzy *
          (e.swayBoost ?? 1) *
          Math.sin(e.age * tau * 2) *
          (e.still ? 0 : 1) +
          e.shake),
    0,
    60
  )
  const a = yaw < 35 ? poses[0] : poses[1],
    b = yaw < 35 ? poses[1] : poses[2],
    t = (yaw - a.yaw) / (b.yaw - a.yaw)
  const breath = e.still
    ? 0
    : (e.breath ?? Math.sin((time * tau) / 3.4)) * (1 + f.sleep)
  const shift =
    8 * f.sleep - 3 * f.wide + 4 * f.drowsy + 100 * f.lift - breath * 1.5
  const lean =
      ((e.still ? 0 : dizzyTilt(e.age, e.intensity ?? 1) * f.dizzy) + f.tilt) *
      rad,
    axis = frontFacing ? 0 : 23,
    neck = 188
  const tilt = (x: number, y: number, weight = 1) =>
    pt(
      axis +
        (x - axis) * Math.cos(lean * weight) -
        (y - neck) * Math.sin(lean * weight),
      neck +
        (x - axis) * Math.sin(lean * weight) +
        (y - neck) * Math.cos(lean * weight)
    )
  function side(key: 'front' | 'back') {
    const points = []
    for (let i = 0; i < a[key].length; i += 2) {
      const weight = i < 22 ? 1 : i < 28 ? 0.5 : 0
      const x = mix(rest[key][i], mix(a[key][i], b[key][i], t), weight)
      const y = mix(
        rest[key][i + 1],
        mix(a[key][i + 1], b[key][i + 1], t),
        weight
      )
      points.push(
        tilt(
          x + (x - axis) * (1 - weight) * breath * 0.012,
          y + shift * weight,
          weight
        )
      )
    }
    return points
  }
  const front = side('front'),
    back = side('back').reverse(),
    outline = new Path2D()
  function curves(points: Point[]) {
    for (let i = 1; i < points.length; i += 3)
      outline.bezierCurveTo(
        points[i].x,
        points[i].y,
        points[i + 1].x,
        points[i + 1].y,
        points[i + 2].x,
        points[i + 2].y
      )
  }
  outline.moveTo(front[0].x, front[0].y)
  curves(front)
  outline.lineTo(front[18].x, 1400)
  outline.lineTo(back[0].x, 1400)
  outline.lineTo(back[0].x, back[0].y)
  curves(back)
  outline.closePath()
  const body = transformed(outline, layout)
  const array = (
    key: 'nearEye' | 'farEye' | 'nearPupil' | 'farPupil' | 'mouthStart'
  ) => a[key].map((v, i) => mix(v, b[key][i], t))
  const feature = shift + gaze.y * 5 * f.follow,
    cover = expressionCover(e, 'round'),
    grow = cover.scale
  const eyes = ([-1, 1] as const).map((side) => {
    const ek = side < 0 ? 'nearEye' : 'farEye',
      pk = side < 0 ? 'nearPupil' : 'farPupil'
    const [x, y] = array(ek),
      lo = steady < 35 ? poses[0] : poses[1],
      hi = steady < 35 ? poses[1] : poses[2],
      u = (steady - lo.yaw) / (hi.yaw - lo.yaw)
    const rx = mix(lo[ek][2], hi[ek][2], u),
      ry = mix(lo[ek][3], hi[ek][3], u)
    const pw = mix(lo[pk][0], hi[pk][0], u) * cover.pupil,
      ph = mix(lo[pk][1], hi[pk][1], u) * cover.pupil
    const centre = tilt(x, y + feature)
    const frame = compose(
      layout,
      matrix(
        centre.x,
        centre.y +
          (e.still
            ? 0
            : dizzyRise(side, e.age, e.intensity ?? 1) * 2 * ry * f.dizzy),
        rx * grow,
        0,
        0,
        ry * grow
      )
    )
    const roll = dizzyPupils(e.still ? 0 : e.age, e.intensity ?? 1)
    const lookX = mix(
      clamp((gaze.x * 75 - (rest.yaw + headGaze.x * 18)) / 40, -1, 1),
      roll.x,
      f.dizzy
    )
    const lookY = mix(gaze.y, roll.y, f.dizzy)
    const show = f.sleep < 0.5 && cover.cheek < 0.36
    return covered(
      eye(
        frame,
        pt(lookX * (1 - pw / rx) * 0.9, lookY * (1 - ph / ry) * 0.7 - 0.08),
        show ? pw / rx : 0,
        show ? ph / ry : 0
      ),
      e,
      side,
      'round',
      cover,
      rx / ry
    )
  })
  fitEyeRoom(eyes, grow, body)
  const [mx, my] = array('mouthStart'),
    width = mix(a.mouthWidth, b.mouthWidth, t)
  const start = tilt(mx, my + feature)
  const sag =
    width *
    lookValue(e, (m, i) => {
      switch (m) {
        case 'squint':
          return mix(0.2, 0.22, i)
        case 'sleeping':
          return 0.12
        case 'annoyed':
          return mix(-0.1, -0.18, i)
        case 'dizzy':
        case 'bored':
          return 0
        default:
          return 1.2 / 46
      }
    })
  const weight = lookValue(e, (m, i) =>
    m === 'squint'
      ? mix(6, 13, i)
      : m === 'dizzy' || m === 'sleeping'
        ? 4.5
        : m === 'annoyed'
          ? 5.5
          : 5
  )
  const span =
    width *
    lookValue(e, (m, i) =>
      m === 'sleeping'
        ? 0.5
        : m === 'bored'
          ? mix(0.55, 0.5, i)
          : m === 'dizzy'
            ? 0.9
            : 1
    )
  const left =
    start.x +
    (width - span) / 2 +
    width * lookValue(e, (m, i) => (m === 'bored' ? 0.22 * i : 0))
  const right = left + span,
    mid = (left + right) / 2,
    y = start.y + 3 - sag / 2
  const wave = lookValue(e, (m, i) => (m === 'dizzy' ? mix(2, 3.5, i) : 0))
  const mouth = new Path2D()
  if (f.wide > 0.5) {
    const r =
      Math.min(8, width / 4) *
      lookValue(e, (m, i) => (m === 'wide' ? mix(0.75, 1, i) : 1))
    mouth.ellipse(start.x + width / 2, start.y + 3, r, r * 1.2, 0, 0, tau)
  } else if (wave > 0.05) {
    const line = Array.from({ length: 17 }, (_, i) =>
      pt(left + (span * i) / 16, start.y + 3 + Math.sin((i * tau) / 8) * wave)
    )
    const headings = line.map((_, i) => {
      const before = line[Math.max(0, i - 1)],
        after = line[Math.min(16, i + 1)]
      return Math.atan2(after.y - before.y, after.x - before.x)
    })
    const point = (i: number, angle: number) =>
      mouth.lineTo(
        line[i].x + (Math.cos(angle) * weight) / 2,
        line[i].y + (Math.sin(angle) * weight) / 2
      )
    const cap = (i: number, start: number) => {
      for (let j = 1; j < 8; j++) point(i, start - (Math.PI * j) / 8)
    }
    for (let i = 0; i < 17; i++) point(i, headings[i] + Math.PI / 2)
    cap(16, headings[16] + Math.PI / 2)
    for (let i = 16; i >= 0; i--) point(i, headings[i] - Math.PI / 2)
    cap(0, headings[0] - Math.PI / 2)
    mouth.closePath()
  } else {
    mouth.moveTo(left, y)
    mouth.quadraticCurveTo(mid, y + 2 * sag - weight, right, y)
    mouth.quadraticCurveTo(mid, y + 2 * sag + weight, left, y)
    mouth.closePath()
  }
  function headBounds() {
    const neck = eyes[0].frame.y + eyes[0].frame.d * 3
    let left = Infinity,
      right = -Infinity,
      top = Infinity
    for (const curve of [front, back]) {
      let last: Point | undefined
      for (let i = 0; i + 3 < curve.length; i += 3)
        for (let j = 0; j <= 24; j++) {
          const t = j / 24,
            u = 1 - t,
            coeff = [u ** 3, 3 * u * u * t, 3 * u * t * t, t ** 3]
          const p = apply(
            layout,
            coeff.reduce((x, k, n) => x + k * curve[i + n].x, 0),
            coeff.reduce((y, k, n) => y + k * curve[i + n].y, 0)
          )
          if (last && last.y <= neck !== p.y <= neck) {
            const x = mix(last.x, p.x, (neck - last.y) / (p.y - last.y))
            left = Math.min(left, x)
            right = Math.max(right, x)
          }
          if (p.y <= neck) {
            top = Math.min(top, p.y)
            left = Math.min(left, p.x)
            right = Math.max(right, p.x)
          }
          last = p
        }
    }
    return { x: left, y: top, w: right - left, h: neck - top }
  }
  const belly = new Path2D()
  const [bx, by] = rest.bellyCenter,
    [brx, bry] = rest.bellyRadii
  belly.ellipse(bx, by, brx, bry, 0, 0, tau)
  return {
    body,
    headBounds,
    eyes,
    top: apply(layout, front[0].x, front[0].y),
    mouth: transformed(mouth, layout),
    belly: transformed(belly, layout)
  }
}
export function paintBust(
  ctx: CanvasRenderingContext2D,
  f: ReturnType<typeof bust>
) {
  ctx.fillStyle = '#FFC933'
  ctx.fill(f.body)
  ctx.save()
  ctx.clip(f.body)
  ctx.fillStyle = '#FFE499'
  ctx.fill(f.belly)
  ctx.fillStyle = '#47380E'
  ctx.fill(f.mouth)
  ctx.restore()
}
