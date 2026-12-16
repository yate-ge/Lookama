import { Attention } from './attention'
import { sprite } from '../website/src/engine/sprite'
import { paintSprite } from '../website/src/engine/face'
import { bust, bustLayout } from '../website/src/engine/bust'
import { twoEyes, pairLayout } from '../website/src/engine/two-eyes'
import { drawEye, covered, eye, type Eye } from '../website/src/engine/eyes'
import { pt, clamp, matrix, between, toward, type Point } from '../website/src/engine/math'
import { GazeShift, blinkClosed, relaxed, type Expression } from '../website/src/engine/motion'
import { ExpressionTrack } from '../website/src/engine/expression'
import { SymbolTrack } from '../website/src/engine/symbols'
import { MouseInteraction } from '../website/src/interaction/mouse'
import { eyesSymbol, headSymbol, spriteHead } from '../website/src/site/effects'
import { prepareMaterials } from '../website/src/engine/material'
import type { Preset, Placement } from './model'

prepareMaterials(
  new Worker(new URL('../website/src/engine/material-worker.ts', import.meta.url), {
    type: 'module'
  })
)
type Context = CanvasRenderingContext2D
export const now = () => performance.now() / 1000
export class Actor {
  mouse = new MouseInteraction(BigInt(Math.floor(Math.random() * 2 ** 52)), now())
  shift = new GazeShift()
  track: ExpressionTrack
  marks = new SymbolTrack()
  center = pt()
  head = pt()
  hit = new Path2D()
  attention = new Attention()
  activity = now()
  last = now()
  constructor(public kind: Preset['kind']) {
    this.track = new ExpressionTrack(
      kind === 'sprite' ? 'sprite' : kind === 'bust' ? 'doll' : 'eyes'
    )
  }
  frame(t: number, scale: number) {
    const dt = clamp(t - this.last, 0, 0.1),
      pose = this.mouse.pose(t)
    const face = this.attention.gaze(t, this.activity)
    const idle = face ? 0 : t - Math.max(this.activity, this.attention.lastMovement)
    const mood =
      idle > 60 ? 'sleeping' : idle > 57 ? 'drowsy' : idle > 44 && idle < 47 ? 'bored' : pose.mood
    const target = face ?? (pose.absolute ? toward(pose.point, this.center, scale) : pose.point)
    const gaze = this.shift.step(target, dt)
    this.head = between(
      this.head,
      gaze,
      -Math.expm1(-dt / (this.kind === 'bust' ? 0.14 : this.kind === 'sprite' ? 0.05 : 0.08))
    )
    this.track.update(mood, t, pose.variant, pose.intensity)
    this.last = t
    const mark = this.marks.sample(
      mood === 'sleeping'
        ? 'snores'
        : mood === 'drowsy'
          ? 'puff'
          : mood === 'bored'
            ? 'dots'
            : pose.symbol,
      idle > 44 ? this.activity + (idle > 60 ? 60 : idle > 57 ? 57 : 44) : pose.start,
      t
    )
    return {
      gaze,
      head: this.head,
      e: this.track.sample(t, false, blinkClosed(this.shift.blinkAge)),
      mark
    }
  }
}
function offset(n: number, side: number, r: number, z: number) {
  const inner = Math.max(0, side / 2 - r * Math.min(z, 1.1))
  return (
    side / 2 +
    Math.sign(n) *
      (Math.min(Math.abs(n), 1) * inner +
        Math.max(0, Math.abs(n) - 1) * (side / 2 + 0.2 * r * z - inner))
  )
}
function halo(c: Context, p: Preset, x: number, y: number, r: number) {
  if (!p.glow) return
  const radius = r * (1 + p.radius),
    g = c.createRadialGradient(x, y, 0, x, y, radius)
  g.addColorStop(0, p.kind === 'twoEyes' ? p.eye : p.body)
  g.addColorStop(1, (p.kind === 'twoEyes' ? p.eye : p.body) + '00')
  c.save()
  c.globalAlpha =
    p.kind === 'twoEyes' ? p.brightness * (p.eyes === 'dot' ? 0.58 : 0.32) : p.brightness
  c.fillStyle = g
  c.fillRect(x - radius, y - radius, 2 * radius, 2 * radius)
  c.restore()
}
function features(c: Context, p: Preset, eyes: Eye[], e: Expression) {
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
    c.lineWidth = size * 0.16
    c.beginPath()
    c.moveTo(first.x, first.y)
    c.quadraticCurveTo(x, y + size * 0.15, last.x, last.y)
    c.stroke()
  }
  if (p.brows)
    for (const { frame: a } of eyes) {
      c.save()
      c.translate(a.x, a.y - Math.abs(a.d) * 1.55)
      c.scale(size, size)
      c.rotate((a.x < x ? 1 : -1) * (e.mood === 'annoyed' ? 0.42 : e.mood === 'wide' ? -0.3 : 0))
      c.lineWidth = 0.12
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
function mochi(c: Context, p: Preset, x: number, y: number, k: number, gaze: Point, e: Expression) {
  c.save()
  c.translate(x, y)
  c.scale(k, k)
  const yaw = (p.facing === 'front' ? 0 : p.facing === 'left' ? -0.61 : 0.61) + gaze.x * 0.31
  const dx = Math.sin(yaw) * 9,
    dy = Math.sin(e.wave ?? 0) * 1.5
  const body = new Path2D()
  for (const s of [1, -1]) {
    const side = new Path2D()
    side.moveTo(dx, dy)
    side.bezierCurveTo(dx + s * 46.4, dy, dx + s * 84, 27.8 + dy, dx + s * 84, 62 + dy)
    side.bezierCurveTo(dx + s * 84, 82 + dy, dx + s * 70.8, 100.9 + dy, dx + s * 48.7, 112.5 + dy)
    side.bezierCurveTo(s * 76.9, 120.5, s * 96.7, 140.2, s * 110.2, 166.1)
    side.bezierCurveTo(s * 131.3, 207.4, s * 137.9, 254.9, s * 143.2, 300.1)
    side.bezierCurveTo(s * 149.1, 350.7, s * 151.5, 399.3, s * 150.3, 450)
    side.bezierCurveTo(s * 148.9, 507.2, s * 146.8, 562.5, s * 141.6, 620.1)
    side.lineTo(0, 900)
    side.lineTo(dx, dy)
    body.addPath(side)
  }
  c.fillStyle = p.body
  c.fill(body)
  const xs = [-1, 1].map((s) => dx + 76 * Math.sin(yaw + s * Math.asin(0.395 * p.spacing)))
  const cy = 64 + dy + gaze.y * 4
  c.strokeStyle = p.eye
  c.lineWidth = 2.4
  c.beginPath()
  c.moveTo(xs[0], cy)
  c.lineTo(xs[1], cy)
  c.stroke()
  xs.forEach((v, i) =>
    drawEye(c, covered(eye(matrix(v, cy, 7.5 * p.eyeSize)), e, i ? 1 : -1, 'linked'), p.eye)
  )
  c.restore()
  const hit = new Path2D()
  hit.addPath(body, new DOMMatrix([k, 0, 0, k, x, y]))
  return hit
}
export function clockRegion(p: Preset, l: Placement, w: number, h: number) {
  const s = Math.min(w, h),
    m = s * 0.05,
    gap = s * 0.0133
  const dim: Record<string, number[]> = {
    rounded: [2.8, 1.2],
    thin: [2.7, 1.2],
    condensed: [1.9, 1.2],
    flip: [2.9, 1.45],
    stacked: [1.4, 2]
  }
  const [bw, bh] = dim[p.clockStyle]
  const z = l.zoom
  let cx = offset(l.x, w, (s * 118) / 260, z),
    cy = offset(l.y, h, (s * 118) / 260, z)
  let rx = (s * z * 100) / 260,
    ry = rx
  if (p.kind === 'bust') {
    const b = bustLayout(w, h, z, l.x, l.y)
    cx = b.x
    cy = b.y + 84 * b.a
    rx = 92 * b.a
    ry = 84 * b.a
  } else if (p.kind === 'twoEyes') {
    const b = pairLayout(w, h, z, l.y)
    cx = b.x
    cy = b.y
    rx = 120 * b.a
    ry = 48 * b.a * p.eyeSize * (p.eyes === 'dot' ? 0.46 : 1)
  }
  const top = [m, m, w - m, cy - ry - gap],
    bottom = [m, cy + ry + gap, w - m, h - m]
  const left = [m, m, cx - rx - gap, h - m],
    right = [cx + rx + gap, m, w - m, h - m]
  const choices = (
    h > w || p.kind === 'twoEyes'
      ? [top]
      : [right, left, top, ...(p.kind === 'bust' ? [] : [bottom])]
  ).map(([a, b, r, d]) => {
    const font = Math.min(s * l.size, (r - a) / bw, (d - b) / (bh + (p.date ? 0.5 : 0)))
    return { x: (a + r) / 2, y: (b + d) / 2, font, area: r - a, height: d - b }
  })
  const best = Math.max(...choices.map((v) => v.font))
  return choices.find((v) => v.font > 0 && v.font * 1.15 >= best)
}
function clock(c: Context, p: Preset, l: Placement, w: number, h: number, lang: string) {
  const region = clockRegion(p, l, w, h)
  if (!region) return
  const { x, y, font, area } = region
  const date = new Date(),
    hm = String(date.getHours()).padStart(2, '0') + ':' + String(date.getMinutes()).padStart(2, '0')
  c.save()
  c.translate(x, y)
  c.fillStyle =
    p.kind === 'twoEyes' ? p.eye : parseInt(p.bg.slice(1, 3), 16) > 160 ? '#151515' : 'white'
  c.textAlign = 'center'
  c.textBaseline = 'middle'
  if (p.date) {
    c.font = '600 ' + font * 0.24 + 'px "Segoe UI",sans-serif'
    c.fillText(
      date.toLocaleDateString(lang, { month: 'short', day: 'numeric', weekday: 'short' }),
      0,
      -font * 0.49,
      area
    )
  }
  c.font = (p.clockStyle === 'thin' ? 200 : 700) + ' ' + font + 'px "Segoe UI",sans-serif'
  if (p.clockStyle === 'condensed') c.scale(0.8, 1)
  if (p.clockStyle === 'stacked') {
    c.scale(0.55, 0.55)
    hm.split(':').forEach((s, i) => c.fillText(s, 0, font * (i - 0.17)))
  } else if (p.clockStyle === 'flip') {
    hm.split(':').forEach((s, i) => {
      const left = (i - 1) * font * 1.28
      c.save()
      c.beginPath()
      c.roundRect(left, -font * 0.32, font * 1.23, font * 0.99, font * 0.1)
      c.fill()
      c.fillStyle = p.bg
      c.fillText(s, left + font * 0.615, font * 0.13)
      c.fillRect(left, font * 0.15, font * 1.23, font * 0.02)
      c.restore()
    })
  } else c.fillText(hm, 0, font * (p.date ? 0.16 : 0), area)
  c.restore()
}
type Beat = [number, number, number, Expression['mood']?]
const beats: Record<Preset['kind'], Beat[]> = {
  sprite: [
    [0, 0.35, -0.3],
    [1, -0.75, 0.15],
    [2.7, 0.7, -0.25],
    [4.3, 0, 0],
    [4.7, 0, 0, 'squint'],
    [6.4, 0, 0],
    [7.2, 0.35, -0.3]
  ],
  twoEyes: [
    [0, 0, 0],
    [0.8, -0.9, 0.2, 'wide'],
    [1.9, -0.9, 0.2],
    [2.4, 0.9, 0.25],
    [4, 0.3, -0.7],
    [5.4, 0, 0],
    [5.8, 0, 0, 'squint'],
    [7.2, 0, 0]
  ],
  bust: [
    [0, -0.35, -0.3],
    [0.9, 0.05, 0.35, 'drowsy'],
    [3.4, -0.35, -0.3, 'wide'],
    [4.5, -0.8, 0],
    [5.9, 0.8, 0],
    [7.2, -0.35, -0.3]
  ]
}
export class Sample extends Actor {
  born = now()
  picked = -100
  frame(t: number) {
    const age = t - this.picked
    const phase = (t - this.born - 0.5 + { sprite: 0, twoEyes: 2.6, bust: 5.3 }[this.kind]) % 8
    const [, x, y, mood] =
      beats[this.kind].filter((b) => b[0] <= phase).pop() ?? beats[this.kind][0]
    const look = this.shift.step(age < 1.2 ? pt() : pt(x, y), Math.min(0.1, t - this.last))
    this.track.update(age < 1.2 ? 'wide' : (mood ?? 'relaxed'), t)
    this.last = t
    return {
      gaze: look,
      head: look,
      e: this.track.sample(t, false),
      mark: this.marks.sample(
        age > 0.1 && age < 1.2 ? 'exclamation' : undefined,
        this.picked + 0.1,
        t
      )
    }
  }
}
export function paint(
  canvas: HTMLCanvasElement,
  p: Preset,
  l: Placement,
  lang: string,
  actor?: Actor,
  t = now()
) {
  const w = canvas.clientWidth,
    h = canvas.clientHeight,
    d = window.devicePixelRatio
  if (!w || !h) return
  if (canvas.width !== Math.round(w * d) || canvas.height !== Math.round(h * d)) {
    canvas.width = Math.round(w * d)
    canvas.height = Math.round(h * d)
  }
  const c = canvas.getContext('2d')!,
    s = Math.min(w, h),
    z = l.zoom
  c.setTransform(d, 0, 0, d, 0, 0)
  c.fillStyle = p.bg
  c.fillRect(0, 0, w, h)
  const rest = p.kind === 'twoEyes' ? pt() : pt(l.x > 0.02 ? -0.35 : 0.35, -0.3)
  if (!actor) t = 0.6
  const { gaze, head, e, mark } = actor?.frame(t, s / 900) ?? {
    gaze: rest,
    head: rest,
    e: { ...relaxed(), still: true },
    mark: undefined
  }
  const center = pt(offset(l.x, w, (s * 118) / 260, z), offset(l.y, h, (s * 118) / 260, z))
  let hit = new Path2D(),
    box: ReturnType<typeof spriteHead> | undefined,
    eyes: Eye[] = []
  if (p.kind === 'sprite') {
    const f = sprite(p, matrix(center.x, center.y, (s * z) / 260), gaze, t, e, head)
    box = spriteHead(p, f)
    hit = f.body
    halo(c, p, center.x, center.y, box.w * 0.45)
    paintSprite(c, p, f, e)
    c.save()
    c.clip(hit)
    features(c, p, f.eyes, e)
    c.restore()
  } else if (p.kind === 'twoEyes') {
    const m = pairLayout(w, h, z, l.y)
    center.x = m.x
    center.y = m.y
    eyes = twoEyes(m, gaze, t, e, head, p.pupils ? p.pupil : 0)
    for (const a of eyes) {
      const scale = p.eyeSize * (p.eyes === 'dot' || p.eyes === 'linked' ? 0.46 : 1)
      a.frame.x = m.x + (a.frame.x - m.x) * p.spacing
      a.frame.a *= scale
      a.frame.d *= scale * (p.eyes === 'oval' ? 0.68 : 1)
      if (p.eyes === 'halfMoon' || p.eyes === 'square')
        covered(a, e, a.frame.x < m.x ? -1 : 1, p.eyes)
      halo(c, p, a.frame.x, a.frame.y, a.frame.a * 1.8)
      hit.addPath(drawEye(c, a, p.eye))
    }
    features(c, p, eyes, e)
    if (p.mouth) {
      const x = (eyes[0].frame.x + eyes[1].frame.x) / 2,
        y = m.y + 62 * m.a
      c.save()
      c.translate(x, y)
      c.scale(m.a, m.a)
      c.fillStyle = p.eye
      c.strokeStyle = p.eye
      c.lineWidth = 4
      const mouth =
        e.mood === 'squint'
          ? 'open'
          : e.mood === 'wide'
            ? 'round'
            : e.mood === 'sleeping' || e.mood === 'drowsy'
              ? 'line'
              : p.mouth
      c.beginPath()
      if (mouth === 'round') {
        c.ellipse(0, 0, 8, 10, 0, 0, Math.PI * 2)
        c.fill()
      } else if (mouth === 'open') {
        c.moveTo(-20, 0)
        c.bezierCurveTo(-20, 22, 20, 22, 20, 0)
        c.closePath()
        c.fill()
      } else {
        c.moveTo(-20, 0)
        if (mouth === 'cat') {
          c.quadraticCurveTo(-10, 15, 0, 0)
          c.quadraticCurveTo(10, 15, 20, 0)
        } else c.quadraticCurveTo(0, mouth === 'smile' ? 19 : 0, 20, 0)
        c.stroke()
      }
      c.restore()
    }
  } else {
    const m = bustLayout(w, h, z, l.x, l.y)
    center.x = m.x
    center.y = m.y + 84 * m.a
    halo(c, p, m.x, center.y, 115 * m.a)
    if (p.figure === 'marshmallow') {
      const k = (m.a * 184) / 168
      hit = mochi(c, p, m.x, center.y - 62 * k, k, gaze, e)
      box = { x: m.x - 84 * k, y: center.y - 62 * k, w: 168 * k, h: 124 * k }
    } else {
      const sign = p.facing === 'left' || (p.facing === 'front' && head.x < 0) ? -1 : 1
      m.a *= sign
      const f = bust(
        m,
        pt(sign * gaze.x, gaze.y),
        t,
        e,
        pt(sign * head.x, head.y),
        p.facing === 'front'
      )
      hit = f.body
      box = f.headBounds()
      c.fillStyle = p.body
      c.fill(hit)
      c.save()
      c.clip(hit)
      c.fillStyle = '#ffffff55'
      c.fill(f.belly)
      c.fillStyle = '#17110cc0'
      c.fill(f.mouth)
      c.restore()
      for (const a of f.eyes) {
        a.frame.a *= p.eyeSize
        a.frame.d *= p.eyeSize
        if (!p.pupils) a.pupilX = a.pupilY = 0
        drawEye(c, a, p.eye, '#141414')
      }
    }
  }
  if (actor) {
    actor.hit = hit
    actor.center = center
  }
  if (mark) {
    c.save()
    c.globalAlpha = mark.alpha
    if (box) headSymbol(c, box, mark.name, p.body, mark.age, w, h, false)
    else eyesSymbol(c, eyes, mark.name, mark.age, w, h, false, 1, undefined, p.eye)
    c.restore()
  }
  if (p.clock) clock(c, p, l, w, h, lang)
  if (box) return box
  const left = Math.min(...eyes.map((a) => a.frame.x - Math.abs(a.frame.a))),
    right = Math.max(...eyes.map((a) => a.frame.x + Math.abs(a.frame.a)))
  const top = Math.min(...eyes.map((a) => a.frame.y - Math.abs(a.frame.d))),
    bottom = Math.max(...eyes.map((a) => a.frame.y + Math.abs(a.frame.d)))
  return { x: left, y: top, w: right - left, h: bottom - top }
}
