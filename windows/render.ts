import { Attention } from './attention'
import { sprite } from '../website/src/engine/sprite'
import { paintSprite } from '../website/src/engine/face'
import { twoEyes } from '../website/src/engine/two-eyes'
import { features, paintPair, paintFigure } from './characters'
import { type Eye } from '../website/src/engine/eyes'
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
  shift: GazeShift
  track: ExpressionTrack
  marks = new SymbolTrack()
  center = pt()
  head = pt()
  hit = new Path2D()
  attention = new Attention()
  activity = now()
  last = now()
  constructor(
    public kind: Preset['kind'],
    initial = pt()
  ) {
    this.shift = new GazeShift(initial)
    this.head = initial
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
export function restGaze(p: Preset, l: Placement) {
  return p.kind === 'twoEyes' ? pt() : pt(l.x > 0.02 ? -0.35 : 0.35, -0.3)
}
function dimensions(p: Preset, w: number, h: number) {
  const s = Math.min(w, h)
  if (p.kind === 'bust') {
    const base = (s * 0.45) / 184
    return { rx: 92 * base, ry: 84 * base, base }
  }
  if (p.kind === 'twoEyes') {
    const base = Math.min(w / 460, h / 260)
    return { rx: 110.4 * base, ry: 48 * base, base }
  }
  return { rx: (s * 118) / 260, ry: (s * 118) / 260, base: s / 260 }
}
function position(p: Preset, l: Placement, w: number, h: number) {
  const { base, rx, ry } = dimensions(p, w, h)
  return matrix(
    p.kind === 'twoEyes' ? w / 2 : offset(l.x, w, rx, l.zoom),
    offset(l.y, h, ry, l.zoom),
    base * l.zoom
  )
}
export function movePlacement(
  p: Preset,
  l: Placement,
  w: number,
  h: number,
  dx: number,
  dy: number,
  zoom = l.zoom
) {
  const centre = position(p, l, w, h)
  const { rx, ry } = dimensions(p, w, h)
  function axis(value: number, side: number, r: number, room: number) {
    const k = Math.min(zoom, 1.1)
    const inner = Math.max(0, side / 2 - r * k)
    const limit = side / 2 + r * zoom * 0.2
    const distance = Math.min(Math.abs(value - side / 2), Math.max(0, side / 2 - room))
    if (distance < 0.001) return 0
    return (
      Math.sign(value - side / 2) *
      (distance <= inner ? distance / inner : 1 + (distance - inner) / (limit - inner))
    )
  }
  const eyeMargin =
    p.kind === 'sprite'
      ? 0.42
      : p.kind === 'twoEyes'
        ? p.eyeSize *
          (p.eyes === 'single' ? 1.25 : p.eyes === 'dot' || p.eyes === 'linked' ? 0.46 : 1)
        : 0.54
  const x =
    p.kind === 'twoEyes'
      ? 0
      : axis(centre.x + dx, w, rx, Math.min(centre.x, w - centre.x, rx * zoom * eyeMargin))
  const y = axis(centre.y + dy, h, ry, Math.min(centre.y, h - centre.y, ry * zoom * eyeMargin))
  return { ...l, x, y, zoom }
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
  if (!p.glow || r <= 0) return
  const radius = r * p.radius * 1.4
  const g = c.createRadialGradient(x, y, 0, x, y, radius)
  const color = p.kind === 'twoEyes' ? p.eye : p.body
  for (const [pos, strength] of [
    [0, 1],
    [0.42, 0.72],
    [0.66, 0.34],
    [0.86, 0.09],
    [1, 0]
  ]) {
    g.addColorStop(
      pos,
      color +
        Math.round(strength * 255)
          .toString(16)
          .padStart(2, '0')
    )
  }
  c.save()
  c.globalAlpha = p.brightness * (p.kind === 'twoEyes' ? 0.45 : 1)
  c.fillStyle = g
  c.fillRect(x - radius, y - radius, radius * 2, radius * 2)
  c.restore()
}
export function clockRegion(p: Preset, l: Placement, w: number, h: number) {
  const s = Math.min(w, h),
    m = 0.05 * s,
    gap = s / 90
  const dim: Record<string, number[]> = {
    rounded: [2.8, 1.2, 0.5],
    thin: [2.7, 1.2, 0.5],
    condensed: [1.9, 1.2, 0.5],
    flip: [2.9, 1.45, 0.5],
    stacked: [1.4, 2, 0.45]
  }
  const [bw, bh, dh] = dim[p.clockStyle] ?? dim.rounded
  const z = l.zoom
  const b = position(p, l, w, h),
    cx = b.x,
    cy = b.y
  let rx = (s * z * 96) / 260,
    ry = rx
  if (p.kind === 'bust') {
    rx = (p.figure === 'marshmallow' ? 173 : 219) * b.a
    ry = 84 * b.a
  } else if (p.kind === 'twoEyes') {
    rx = 120 * b.a
    const dot = p.eyes === 'dot' || p.eyes === 'linked'
    ry = (dot ? 47 + 18 * p.eyeSize : 21 + 48 * p.eyeSize * (p.eyes === 'single' ? 1.25 : 1)) * b.a
  }
  const top = [m, m, w - m, cy - ry - gap],
    bottom = [m, cy + ry + gap, w - m, h - m]
  const left = [m, m, cx - rx - gap, h - m],
    right = [cx + rx + gap, m, w - m, h - m]
  const options =
    p.kind === 'twoEyes'
      ? [top, bottom]
      : h > w
        ? [top, ...(p.kind === 'bust' ? [] : [bottom]), right, left]
        : [right, left, ...(p.kind === 'bust' ? [] : [bottom]), top]
  const candidates = options
    .map(([a, b, r, d]) => {
      let font = Math.min(s * l.size, (r - a) / bw, (d - b) / (bh + (p.date ? dh : 0)))
      if (p.date && font < s * 0.14) font = Math.min(font, (d - b - s * 0.14 * dh) / bh)
      const basis = p.date ? Math.max(font, s * 0.14) : 0
      return {
        x: (a + r) / 2,
        y: (b + d) / 2,
        font,
        basis,
        area: r - a,
        height: d - b,
        width: font * bw,
        blockHeight: font * bh + basis * dh
      }
    })
    .filter((v) => v.font > 0)
  const best = Math.max(...candidates.map((v) => v.font))
  return (
    candidates.find((v) => v.font >= s * l.size * 0.985) ??
    candidates.find((v) => v.font * 1.15 >= best)
  )
}
const reduceMotion = matchMedia('(prefers-reduced-motion: reduce)')
let cachedTime: { minute: number; lang: string; digits: string[]; label: string } | undefined
function timeText(lang: string) {
  const minute = Math.floor(Date.now() / 60000)
  if (cachedTime?.minute === minute && cachedTime.lang === lang) return cachedTime
  const date = new Date(minute * 60000),
    hours = date.getHours()
  const hour12 = new Intl.DateTimeFormat(undefined, { hour: 'numeric' }).resolvedOptions().hour12
  const digits = [
    String(hour12 ? hours % 12 || 12 : hours),
    String(date.getMinutes()).padStart(2, '0')
  ]
  const label =
    lang === 'zh-Hans'
      ? date.getMonth() +
        1 +
        '月' +
        date.getDate() +
        '日 ' +
        date.toLocaleDateString(lang, { weekday: 'short' })
      : date.toLocaleDateString(lang, { month: 'short', day: 'numeric', weekday: 'short' })
  return (cachedTime = { minute, lang, digits, label })
}
function clock(
  c: Context,
  p: Preset,
  l: Placement,
  w: number,
  h: number,
  lang: string,
  drift: boolean
) {
  const region = clockRegion(p, l, w, h)
  if (!region) return
  const { x, y, font, basis, area } = region
  const { digits, label, minute } = timeText(lang)
  const color =
    p.kind === 'twoEyes' ? p.eye : parseInt(p.bg.slice(1, 3), 16) > 160 ? '#0A0A0C' : '#FFFFFF'
  c.save()
  c.translate(x, y)
  if (drift && !reduceMotion.matches) {
    const turn = minute * 2 * Math.PI,
      reach = 0.35 * font
    const dx = p.kind === 'twoEyes' ? 0 : Math.min(reach, Math.max(0, (area - region.width) / 2))
    const dy = Math.min(reach, Math.max(0, (region.height - region.blockHeight) / 2))
    c.translate(Math.sin(turn / 37) * dx, Math.sin(turn / 29 + 1) * dy)
  }
  c.fillStyle = color
  c.textAlign = 'center'
  c.textBaseline = 'alphabetic'
  const drawDate = (baseline: number) => {
    if (!basis) return
    c.font = '500 ' + basis * 0.205 + 'px Nunito, "Microsoft YaHei UI",sans-serif'
    c.globalAlpha = 0.6
    c.fillText(label, 0, baseline, area)
    c.globalAlpha = 1
  }
  const line = (text: string, size: number, dx: number, baseline: number, style: string) => {
    const thin = style === 'thin',
      height = size * 0.735
    const advances = [0.78, 0.48, 0.71, 0.72, 0.76, 0.72, 0.77, 0.7, 0.78, 0.77]
    const widths = Array.from(text, (n) => (n === ':' ? 0.215 : advances[Number(n)]))
    const gap = thin ? 0.15 : text.startsWith('1') ? 0.14 : 0.125
    const total = widths.reduce((sum, v) => sum + v + gap, -gap)
    c.save()
    c.translate(dx, baseline)
    c.scale(Math.min(area / total, height * (style === 'condensed' ? 0.68 : 1)), height)
    c.font = (thin ? '250 ' : '780 ') + size + 'px Nunito,sans-serif'
    c.textAlign = 'left'
    c.translate(-total / 2, 0)
    for (let i = 0; i < text.length; i++) {
      const char = text[i],
        width = widths[i]
      c.beginPath()
      if (char === ':') {
        for (const y of [-0.73, -0.26]) {
          c.beginPath()
          c.arc(width / 2, y, thin ? 0.063 : 0.107, 0, Math.PI * 2)
          c.fill()
        }
      } else if (char === '1') {
        c.lineCap = 'round'
        c.lineJoin = 'round'
        c.lineWidth = thin ? 0.059 : 0.183
        c.strokeStyle = color
        c.moveTo(0.08, -0.75)
        c.lineTo(0.33, -0.9)
        c.lineTo(0.39, -0.9)
        c.lineTo(0.39, -0.1)
        c.stroke()
      } else {
        const bounds = c.measureText(char)
        const w = bounds.actualBoundingBoxRight + bounds.actualBoundingBoxLeft
        const h = bounds.actualBoundingBoxAscent + bounds.actualBoundingBoxDescent
        c.save()
        c.scale(width / (w || size * 0.55), 1 / (h || size * 0.72))
        c.fillText(char, bounds.actualBoundingBoxLeft, -bounds.actualBoundingBoxDescent)
        c.restore()
      }
      c.translate(width + gap, 0)
    }
    c.restore()
  }
  if (p.clockStyle === 'stacked') {
    const first = (-0.9 * font + 0.371 * basis + 0.7 * font) / 2
    drawDate(first - 0.7 * font - 0.16 * basis)
    digits.forEach((v, i) => {
      c.globalAlpha = i ? 0.72 : 1
      line(v, font, 0, first + 0.9 * font * i, 'rounded')
    })
  } else if (p.clockStyle === 'flip') {
    const top = -(font * 1.3 + basis * 0.37) / 2
    digits.forEach((v, i) => {
      const mid = (i - 0.5) * font * 1.46
      c.save()
      c.globalAlpha = 0.12
      c.beginPath()
      c.roundRect(mid - font * 0.66, top, font * 1.32, font * 1.3, font * 0.2)
      c.fill()
      c.globalAlpha = 1
      line(v, font * 0.92, mid, top + font * 0.972, 'rounded')
      c.fillStyle = p.bg
      c.globalAlpha = 0.72
      c.fillRect(mid - font * 0.66, top + font * 0.63, font * 1.32, Math.max(1, font * 0.036))
      c.restore()
    })
    drawDate(top + 1.3 * font + basis * 0.37)
  } else {
    const baseline = (font * 0.735 + basis * 0.307) / 2
    drawDate(baseline - font * 0.735 - basis * 0.16)
    line(digits.join(':'), font, 0, baseline, p.clockStyle)
  }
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
  t = now(),
  drift = false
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
  if (p.style === 'line' && p.kind !== 'twoEyes') p = { ...p, eye: p.body }
  if (p.eyes === 'dot' || p.eyes === 'linked') p = { ...p, pupils: false }
  const rest = restGaze(p, l)
  if (!actor) t = 0.6
  const { gaze, head, e, mark } = actor?.frame(t, s / 900) ?? {
    gaze: rest,
    head: rest,
    e: { ...relaxed(), still: true },
    mark: undefined
  }
  const m = position(p, l, w, h)
  const center = pt(m.x, m.y)
  let hit = new Path2D(),
    box: ReturnType<typeof spriteHead> | undefined,
    eyes: Eye[] = []
  if (p.kind === 'sprite') {
    const f = sprite(p, matrix(center.x, center.y, (s * z) / 260), gaze, t, e, head)
    box = spriteHead(p, f)
    hit = f.body
    halo(c, p, box.x + box.w / 2, box.y + box.h / 2, Math.max(box.w, box.h) / 2)
    paintSprite(c, p, f, e)
    c.save()
    c.clip(hit)
    features(c, p, f.eyes, e)
    c.restore()
  } else if (p.kind === 'twoEyes') {
    eyes = twoEyes(m, gaze, t, e, head, p.pupils ? p.pupil : 0)
    halo(c, p, m.x, m.y, Math.min(w, h) * 0.3 * z)
    hit = paintPair(c, p, m, eyes, e)
  } else {
    m.y -= 84 * m.a
    if (p.figure !== 'marshmallow') m.y -= 1.45 * m.a
    const figure = paintFigure(c, p, m, gaze, head, t, e)
    hit = figure.hit
    box = figure.box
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
  if (p.clock) clock(c, p, l, w, h, lang, drift)
  if (box) return box
  const left = Math.min(...eyes.map((a) => a.frame.x - Math.abs(a.frame.a))),
    right = Math.max(...eyes.map((a) => a.frame.x + Math.abs(a.frame.a)))
  const top = Math.min(...eyes.map((a) => a.frame.y - Math.abs(a.frame.d))),
    bottom = Math.max(...eyes.map((a) => a.frame.y + Math.abs(a.frame.d)))
  return { x: left, y: top, w: right - left, h: bottom - top }
}
