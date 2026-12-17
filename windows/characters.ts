import { sprite, type Sprite } from '../website/src/engine/sprite'
import { accessoryContours, paintAccessory } from '../website/src/engine/accessories'
import { bust } from '../website/src/engine/bust'
import { eye, covered, drawEye, type Eye } from '../website/src/engine/eyes'
import { matrix, pt, color, between, type Matrix, type Point } from '../website/src/engine/math'
import { relaxed, type Expression } from '../website/src/engine/motion'
import type { Preset } from './model'
type Context = CanvasRenderingContext2D

export function accessory(
  ctx: Context,
  p: Sprite,
  cx: number,
  cy: number,
  maxW: number,
  maxH: number
) {
  if (!p.accessory) return
  const f = sprite({ ...p, shape: 'cercle', eyes: undefined, eyeSize: 1 }, matrix(), pt(), 0.6, {
    ...relaxed(),
    still: true
  })
  const path = accessoryContours(p.accessory, f).flat()
  if (!path.length) return
  const xs = path.map((q) => q.x),
    ys = path.map((q) => q.y)
  const x = Math.min(...xs),
    y = Math.min(...ys),
    w = Math.max(...xs) - x,
    h = Math.max(...ys) - y + (p.accessory === 'monocle' ? 62 : 0)
  const scale = Math.min(maxW / w, maxH / h)
  ctx.save()
  ctx.translate(cx, cy)
  ctx.scale(scale, scale)
  ctx.translate(-x - w / 2, -y - h / 2)
  paintAccessory(ctx, p, f)
  ctx.restore()
}
export function features(c: Context, p: Preset, eyes: Eye[], e: Expression) {
  const first = eyes[0].frame,
    last = eyes[eyes.length - 1].frame
  const size = Math.abs(first.d) + Math.abs(last.d)
  const x = (first.x + last.x) / 2,
    y = (first.y + last.y) / 2
  c.save()
  c.lineCap = 'round'
  c.lineJoin = 'round'
  c.strokeStyle = c.fillStyle = p.eye
  if (p.eyes === 'linked') {
    c.lineWidth = size * 0.165
    c.beginPath()
    c.moveTo(first.x, first.y)
    c.quadraticCurveTo(x, y + size * (p.kind === 'bust' ? 0.35 : 0.17), last.x, last.y)
    c.stroke()
  }
  if (p.brows)
    for (const { frame: a } of eyes) {
      c.save()
      c.translate(a.x, a.y - Math.abs(a.d) * 1.55)
      c.scale(size, size)
      c.rotate((a.x < x ? 1 : -1) * (e.mood === 'annoyed' ? 0.42 : e.mood === 'wide' ? -0.3 : 0))
      c.lineWidth = p.brows === 'thick' ? 0.21 : 0.12
      c.beginPath()
      if (p.brows === 'dot') {
        c.arc(0, 0, 0.105, 0, Math.PI * 2)
        c.fill()
      } else {
        c.moveTo(-0.28, 0)
        c.quadraticCurveTo(0, p.brows === 'arched' ? -0.24 : 0, 0.28, 0)
        c.stroke()
      }
      c.restore()
    }
  if (p.nose) {
    c.translate(x, y + size * (eyes.length === 1 ? 0.75 : 0.39))
    c.scale(size, size)
    const ellipse = (dx: number, rx: number, ry: number) => {
      c.beginPath()
      c.ellipse(dx, 0, rx, ry, 0, 0, Math.PI * 2)
      c.fill()
    }
    if (p.nose === 'snout') {
      ellipse(0, 0.4, 0.27)
      c.fillStyle = p.kind === 'sprite' ? p.body : p.bg
      ellipse(-0.15, 0.065, 0.11)
      ellipse(0.15, 0.065, 0.11)
    } else if (p.nose === 'dot') ellipse(0, 0.15, 0.15)
    else if (p.nose === 'oval') ellipse(0, 0.28, 0.17)
    else {
      c.lineWidth = 0.1
      c.beginPath()
      c.moveTo(-0.17, -0.09)
      c.quadraticCurveTo(0, -0.125, 0.17, -0.09)
      c.lineTo(0, 0.14)
      c.closePath()
      c.stroke()
      c.fill()
    }
  }
  c.restore()
}

function glasses(c: Context, p: Preset, eyes: Eye[]) {
  if (!p.accessory || p.accessory === 'bowTie') return
  const [a, b] = eyes.map((i) => i.frame).sort((u, v) => u.x - v.x)
  const size =
    (Math.abs(a.d) + Math.abs(b?.d ?? a.d)) /
    (p.eyes === 'dot' || p.eyes === 'linked' ? 0.46 : p.eyes === 'oval' ? 0.68 : 1)
  const scale = size / 39
  const spec: Sprite = { ...p, shape: 'cercle', eyes: undefined, eyeSize: 1 }
  const f = sprite(spec, matrix(a.x, a.y, scale), pt(), 0.6, { ...relaxed(), still: true })
  const dx = b ? (b.x - a.x) / scale : 0,
    dy = b ? (b.y - a.y) / scale : 0
  const angle = Math.atan2(dy, dx),
    co = Math.cos(angle),
    si = Math.sin(angle)
  f.face.frame = matrix(0, 0, co, si, -si, co)
  f.lensSize = { width: 52, height: 55 }
  const centre = (x: number, y = 0) => ({ x, y, scale: 1 })
  if (b) f.centres = [centre(0), centre(dx, dy)]
  else if (p.accessory === 'monocle') f.centres = [centre(-65), centre(0)]
  else f.centres = [centre(-25), centre(25)]
  paintAccessory(c, spec, f)
}

function mouth(c: Context, p: Preset, x: number, y: number, k: number, e: Expression) {
  if (!p.mouth) return
  const type =
    e.mood === 'squint'
      ? 'open'
      : e.mood === 'wide'
        ? 'round'
        : e.mood === 'sleeping' || e.mood === 'drowsy'
          ? 'line'
          : p.mouth
  c.save()
  c.translate(x, y)
  c.scale(k, k)
  c.fillStyle = c.strokeStyle =
    p.kind === 'twoEyes' || p.style === 'line'
      ? p.eye
      : color(p.body, parseInt(p.body.slice(1, 3), 16) > 120 ? '#000000' : '#FFFFFF', 0.72)
  c.lineWidth = 4.5
  c.lineCap = 'round'
  c.beginPath()
  if (type === 'round') c.ellipse(0, 0, 5.94, 7.59, 0, 0, Math.PI * 2)
  if (type === 'open') {
    c.moveTo(-13.2, -4.95)
    c.lineTo(13.2, -4.95)
    c.quadraticCurveTo(16.5, -4.95, 16.5, -1.65)
    c.bezierCurveTo(16.5, 5.28, 9.57, 11.22, 0, 11.22)
    c.bezierCurveTo(-9.57, 11.22, -16.5, 5.28, -16.5, -1.65)
    c.quadraticCurveTo(-16.5, -4.95, -13.2, -4.95)
  }
  if (type === 'cat') {
    c.moveTo(-16.5, -2)
    c.bezierCurveTo(-14.85, 9.24, -1.65, 9.24, 0, -1.65)
    c.bezierCurveTo(1.65, 9.24, 14.85, 9.24, 16.5, -2)
  }
  if (type === 'smile') {
    c.moveTo(-16.5, -3.3)
    c.bezierCurveTo(-9.9, 10.23, 9.9, 10.23, 16.5, -3.3)
  }
  if (type === 'line') {
    c.moveTo(-9.3, 0)
    c.lineTo(9.3, 0)
  }
  if ((type === 'round' || type === 'open') && p.style !== 'line') c.fill()
  else c.stroke()
  c.restore()
}
function shapeEyes(p: Preset, eyes: Eye[], e: Expression) {
  const small = p.eyes === 'dot' || p.eyes === 'linked'
  const factor = p.eyeSize * (small ? 0.46 : p.eyes === 'single' ? 1.25 : 1)
  for (let i = 0; i < eyes.length; i++) {
    const a = eyes[i],
      f = a.frame
    f.a *= factor
    f.b *= factor
    f.c *= factor * (p.eyes === 'oval' ? 0.68 : 1)
    f.d *= factor * (p.eyes === 'oval' ? 0.68 : 1)
    if (!p.pupils || small) a.pupilX = a.pupilY = 0
    if (p.eyes === 'square' || p.eyes === 'halfMoon') covered(a, e, i ? 1 : -1, p.eyes)
  }
}
export function paintPair(c: Context, p: Preset, m: Matrix, eyes: Eye[], e: Expression) {
  if (p.eyes === 'single') {
    const [a, b] = eyes
    for (const k of ['x', 'y', 'a', 'b', 'c', 'd'] as const)
      a.frame[k] = (a.frame[k] + b.frame[k]) / 2
    a.pupil = between(a.pupil, b.pupil, 0.5)
    eyes.pop()
  }
  for (const a of eyes) a.frame.x = m.x + (a.frame.x - m.x) * p.spacing
  shapeEyes(p, eyes, e)
  const hit = new Path2D()
  for (const a of eyes) hit.addPath(drawEye(c, a, p.eye))
  features(c, p, eyes, e)
  const left = eyes[0].frame,
    right = eyes[eyes.length - 1].frame
  const lower = Math.max(...eyes.map((a) => a.frame.y + Math.abs(a.frame.d)))
  mouth(c, p, (left.x + right.x) / 2, Math.max(m.y + 63 * m.a, lower + 14 * m.a), 1.6 * m.a, e)
  glasses(c, p, eyes)
  return hit
}

function marshmallow(p: Preset, m: Matrix, gaze: Point, e: Expression) {
  const k = (m.a * 184) / 168,
    x = m.x,
    y = m.y + 84 * m.a - 63.5 * k
  const yaw = (p.facing === 'front' ? 0 : p.facing === 'left' ? -0.61 : 0.61) + gaze.x * 0.35
  const dx = Math.sin(yaw) * 9,
    dy = Math.sin(e.wave ?? 0) * 1.5
  const right = [
    [dx, dy],
    [dx + 46.4, dy],
    [dx + 84, 27.8 + dy],
    [dx + 84, 62 + dy],
    [dx + 84, 82 + dy],
    [dx + 70.8, 100.9 + dy],
    [dx + 48.7, 112.5 + dy],
    [76.9, 120.5],
    [96.7, 140.2],
    [110.2, 166.1],
    [131.3, 207.4],
    [137.9, 254.9],
    [143.2, 300.1],
    [149.1, 350.7],
    [151.5, 399.3],
    [150.3, 450],
    [148.9, 507.2],
    [146.8, 562.5],
    [141.6, 620.1]
  ]
  const left = right.map(([xx, yy], i) => [(i < 7 ? 2 * dx : 0) - xx, yy]).reverse()
  const body = new Path2D()
  function side(points: number[][]) {
    body.lineTo(x + k * points[0][0], y + k * points[0][1])
    for (let i = 1; i < points.length; i += 3) {
      const [a, b, d] = points.slice(i, i + 3)
      body.bezierCurveTo(
        x + k * a[0],
        y + k * a[1],
        x + k * b[0],
        y + k * b[1],
        x + k * d[0],
        y + k * d[1]
      )
    }
  }
  side(right)
  side(left)
  body.closePath()
  const eyes = [-1, 1].map((s) => {
    const angle = yaw + s * Math.asin(30 / 76)
    const ry = 18 * k,
      rx = ry * Math.cos(angle)
    const frame = matrix(
      x + k * (dx + 76 * Math.sin(angle)),
      y + k * (63 + dy + gaze.y * 5),
      rx,
      0,
      0,
      ry
    )
    return covered(eye(frame, pt(gaze.x * 0.35, gaze.y * 0.28), 8 / 18), e, s)
  })
  const box = { x: x + (dx - 84) * k, y: y + dy * k, w: 168 * k, h: 124 * k }
  return { body, eyes, box, collar: pt(x + dx * k, y + 124 * k) }
}
const glows = new WeakMap<HTMLCanvasElement, { id: string; canvas: HTMLCanvasElement }>()
function bustGlow(c: Context, p: Preset, m: Matrix, body: Path2D) {
  if (!p.glow || !p.radius || !p.brightness) return
  const id = [p.body, p.radius, p.figure, p.facing].join()
  let glow = glows.get(c.canvas)
  const width = 184 * m.a,
    reach = 0.7 * p.radius,
    pad = 1 + reach * 1.75,
    side = width * 2 * pad
  const x = m.x - side / 2,
    y = m.y - width * (pad - 0.6)
  if (!glow || glow.id !== id) {
    const canvas = document.createElement('canvas'),
      source = document.createElement('canvas')
    const pixels = 352,
      scale = pixels / side
    canvas.width = source.width = pixels
    canvas.height = source.height = pixels * 1.5
    const a = source.getContext('2d')!
    a.scale(scale, scale)
    a.translate(-x, -y)
    a.fillStyle = a.strokeStyle = p.body
    a.lineJoin = 'round'
    a.lineWidth = width * reach * 0.8
    a.fill(body)
    a.stroke(body)
    const b = canvas.getContext('2d')!
    b.filter = 'blur(' + width * reach * 0.55 * scale + 'px)'
    b.drawImage(source, 0, 0)
    glow = { id, canvas }
    glows.set(c.canvas, glow)
  }
  c.save()
  c.globalAlpha = p.brightness
  c.drawImage(glow.canvas, x, y, side, side * 1.5)
  c.restore()
}

function paintBody(
  c: Context,
  p: Preset,
  body: Path2D,
  box: { x: number; y: number; w: number; h: number }
) {
  c.save()
  c.clip(body)
  if (p.style === 'line') {
    c.strokeStyle = p.body
    c.lineWidth = 2 * Math.max(2, box.w / 30)
    c.stroke(body)
  } else {
    c.fillStyle = p.body
    c.fill(body)
    if (p.style) {
      const jelly = p.style === 'jelly'
      const x = box.x + box.w * 0.5,
        y = box.y + box.h * 0.69
      const grad = c.createRadialGradient(x, y, 0, x, y, box.w * 0.64)
      grad.addColorStop(0, color(p.body, '#FFFFFF', jelly ? 0.06 : 0.42))
      grad.addColorStop(0.6, p.body)
      grad.addColorStop(1, jelly ? color(p.body, '#FFFFFF', 0.68) : p.body)
      c.fillStyle = grad
      c.fill(body)
    }
  }
  c.restore()
}
export function paintFigure(
  c: Context,
  p: Preset,
  m: Matrix,
  gaze: Point,
  head: Point,
  t: number,
  e: Expression
) {
  const sign = p.facing === 'left' || (p.facing === 'front' && head.x < 0) ? -1 : 1
  const white = p.figure === 'marshmallow'
  const doll = white
    ? undefined
    : bust(
        { ...m, a: m.a * sign },
        pt(sign * gaze.x, gaze.y),
        t,
        e,
        pt(sign * head.x, head.y),
        p.facing === 'front'
      )
  const { body, eyes, box, collar } = doll
    ? {
        body: doll.body,
        eyes: doll.eyes,
        box: doll.headBounds(),
        collar: pt(m.x + (p.facing === 'front' ? 0 : sign * 44 * m.a), m.y + 190 * m.a)
      }
    : marshmallow(p, m, head, e)
  bustGlow(c, p, m, body)
  paintBody(c, p, body, box)
  c.save()
  c.clip(body)
  if (doll && p.style !== 'line') {
    c.fillStyle = '#ffffff55'
    c.fill(doll.belly)
  }
  const left = eyes[0].frame,
    right = eyes[1].frame
  const x = (left.x + right.x) / 2,
    y = (left.y + right.y) / 2
  if (p.mouth === 'line' && doll) {
    c.fillStyle = p.style === 'line' ? p.body : color(p.body, '#000000', 0.72)
    c.fill(doll.mouth)
  } else mouth(c, p, x, y + (white ? 36 : 44) * m.a, m.a * 1.1, e)
  shapeEyes(p, eyes, e)
  for (const a of eyes) drawEye(c, a, p.eye, '#141414')
  features(c, p, eyes, e)
  c.restore()
  if (p.neck || p.accessory === 'bowTie')
    accessory(c, { ...p, accessory: 'bowTie' }, collar.x, collar.y, 90 * m.a, 45 * m.a)
  glasses(c, p, eyes)
  return { hit: body, box }
}
