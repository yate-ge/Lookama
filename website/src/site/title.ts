import outlines from './letter-contours.json'
import { clamp, mix, phase, pt, type Point } from '../engine/math'
import { blink, blinkClosed, GazeShift } from '../engine/motion'
import type { Layout } from './layout'
const letters = 'Lookama',
  starts = [0, 1119, 2314, 3490, 4518, 5634, 7414]
const widths = [1119, 1176, 1176, 1028, 1116, 1780, 1116]
interface Glyph {
  x: number
  y: number
  k: number
  ky: number
  alpha: number
}
export function titlePose(l: Layout, p: number, i: number): Glyph {
  function row(page: number) {
    const box = l.titles[page]
    const first = page === 4 ? 4 : 0,
      left = first ? 39.62 : 67.62
    const right = page === 3 ? 3490 + 1000.2 : 7414 + 1038.25
    const k = box.width / (right - starts[first] - left)
    const height =
      page === 3
        ? mix(
            91 * Math.min(l.w / 390, l.h / 844),
            161 * Math.min(l.w / 1440, l.h / 900),
            l.land
          )
        : mix(
            69 * Math.min(l.w / 390, l.h / 844),
            108 * Math.min(l.w / 1440, l.h / 900),
            l.land
          )
    const ky = page < 3 ? k : height / (page === 3 ? 1587.62 : 1082.12)
    return {
      x: box.x + (starts[i] - starts[first] - left) * k,
      y: box.y + (page === 4 ? 1061.5 : 1563.02) * ky,
      k,
      ky,
      alpha: 1
    }
  }
  const a = row(0),
    b = row(1),
    c = row(2),
    d = row(i < 4 ? 3 : 4)
  const blend = (a: Glyph, b: Glyph, t: number) => ({
    x: mix(a.x, b.x, t),
    y: mix(a.y, b.y, t),
    k: mix(a.k, b.k, t),
    ky: mix(a.ky, b.ky, t),
    alpha: mix(a.alpha, b.alpha, t)
  })
  if (p <= 1) return blend(a, b, phase(p, 0.02, 0.92))
  if (p <= 2) {
    const u = phase(p, 1.27, 1.73)
    return {
      ...blend(b, c, u),
      alpha: 1 - phase(p, 1.03, 1.31) + phase(p, 1.76, 2)
    }
  }
  const s = phase(p, 2.32, 2.66),
    u = phase(p, 2.46 + i * 0.022, 2.83 + i * 0.022)
  const result = blend(c, d, s)
  return {
    ...result,
    x: result.x + (1 - u) * s * l.w * 0.13,
    alpha: 1 - phase(p, 2.15, 2.32) + u
  }
}
export class Title {
  readonly el = document.createElement('h1')
  private spans: HTMLSpanElement[] = []
  private pupils: (HTMLElement | null)[] = []
  private gazes = [new GazeShift(), new GazeShift()]
  private ink = outlines.l.map((letter, i) => {
    const path = new Path2D(letter.d)
    if (i === 1 || i === 2) {
      const counter = new Path2D()
      counter.ellipse(588, 518, 225, 257, 0, 0, 2 * Math.PI)
      path.addPath(counter)
    }
    return path
  })
  private hitFrames: {
    x: number
    y: number
    sx: number
    sy: number
    alpha: number
  }[] = []
  hit(ctx: CanvasRenderingContext2D, at: Point) {
    if (this.el.hidden || this.el.getAttribute('aria-hidden') === 'true')
      return -1
    ctx.save()
    ctx.resetTransform()
    let index = -1
    for (let i = 0; i < this.hitFrames.length; i++) {
      const f = this.hitFrames[i]
      if (
        f.alpha > 0.35 &&
        ctx.isPointInPath(this.ink[i], (at.x - f.x) / f.sx, (at.y - f.y) / f.sy)
      ) {
        index = i
        break
      }
    }
    ctx.restore()
    return index
  }
  private pressed = -1
  private releases = Array(7).fill(-10) as number[]
  private blinks = [-10, -10]
  constructor(root: HTMLElement) {
    this.el.className = 'word'
    this.el.setAttribute('aria-label', letters)
    root.append(this.el)
    for (let i = 0; i < 7; i++) {
      const s = document.createElement('span')
      s.className = 'glyph'
      s.setAttribute('aria-hidden', 'true')
      s.append(document.createTextNode(letters[i]))
      this.el.append(s)
      this.spans.push(s)
      const pupil = letters[i] === 'o' ? document.createElement('i') : null
      if (pupil) s.append(pupil)
      this.pupils.push(pupil)
    }
  }
  happy = false
  letterCentre(i: number) {
    const f = this.hitFrames[i]
    return pt(
      f.x + (f.sx * widths[i]) / 2,
      f.y + f.sy * (i === 0 || i === 3 ? 780 : 520)
    )
  }
  moving(time: number) {
    return this.pressed >= 0 || this.releases.some((t) => time - t < 0.75)
  }
  press(i: number, time: number) {
    this.pressed = i
    if (i === 1 || i === 2) this.blinks[i - 1] = time
  }
  release(time: number) {
    if (this.pressed >= 0) this.releases[this.pressed] = time
    this.pressed = -1
  }
  draw(
    l: Layout,
    p: number,
    target: (index: number, centre: Point) => Point,
    time: number,
    dt: number,
    opacity: number,
    still: boolean
  ) {
    this.el.hidden = opacity <= 0.001
    this.el.style.color = p > 1.5 && p < 2.39 ? '#F04167' : ''
    if (this.el.hidden) return
    const compression = (j: number) => {
      if (j < 0 || j >= 7) return 0
      if (this.pressed === j) return 1
      const t = time - this.releases[j]
      return still || t > 0.75 ? 0 : Math.exp(-9 * t) * Math.cos(23 * t)
    }
    for (let i = 0; i < 7; i++) {
      const g = titlePose(l, p, i),
        s = this.spans[i],
        k = g.k,
        em = 2048 * k
      const q = compression(i),
        left = compression(i - 1),
        right = compression(i + 1)
      const alpha = g.alpha * opacity
      s.style.opacity = String(alpha)
      s.style.fontSize = em + 'px'
      s.style.width = widths[i] * k + 'px'
      const x = g.x + (left - right) * em * 0.035,
        y = g.y - em * (0.76 + (0.24 * g.ky) / k)
      const sx = 1 + 0.14 * q - 0.035 * (left + right),
        sy = ((1 - 0.24 * q + 0.035 * (left + right)) * g.ky) / k
      s.style.transform =
        'translate3d(' + x + 'px,' + y + 'px,0) scale(' + sx + ',' + sy + ')'
      this.hitFrames[i] = {
        x: x + (1 - sx) * widths[i] * k * 0.5,
        y: y + em * (0.76 + 0.24 * sy),
        sx: sx * k,
        sy: -sy * k,
        alpha
      }
      s.style.fontVariationSettings =
        '"wght" ' +
        Math.round(800 - 165 * q) +
        ', "ROND" ' +
        Math.round(clamp(100 - 58 * q, 0, 100))
      const pupil = this.pupils[i]
      if (pupil) {
        const centre = pt(g.x + 588 * k, g.y - 518 * k)
        const gaze = this.gazes[i - 1].step(target(i - 1, centre), dt)
        const closed = Math.max(
          this.happy ? 0.68 : 0,
          blink(time + 0.12 * i),
          blinkClosed(time - this.blinks[i - 1]),
          blinkClosed(this.gazes[i - 1].blinkAge)
        )
        pupil.style.transform =
          'translate(' +
          (588 + 100 * gaze.x - 108) * k +
          'px,' +
          (2048 - 518 + 120 * gaze.y - 108) * k +
          'px) scaleY(' +
          (1 - 0.94 * closed) +
          ')'
      }
    }
  }
}
