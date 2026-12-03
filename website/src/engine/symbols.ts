import { outlineSamples } from './symbol-outline'
import art from './symbol-art.json'
import { clamp, pt, rad, smooth, tau, type Point } from './math'
export type SymbolName = keyof typeof art
const duration: Partial<Record<SymbolName, number>> = {
  exclamation: 1.2,
  surprisedQuestion: 1.2,
  question: 1.4,
  heart: 1.4,
  sparkle: 1.3
}
const bump = (t: number, d: number) =>
  t >= 0 && t < d ? Math.sin((t * Math.PI) / d) : 0
const fade = (t: number, start: number, d: number) =>
  1 - smooth((t - start) / d)
function pose(name: SymbolName, i: number, t: number, still: boolean) {
  let x = 0,
    y = 0,
    k = 1,
    angle = 0,
    alpha = 1
  if (name === 'stars' && i) {
    const clock = still ? 0.25 : t,
      a = (clock * tau) / 1.8 + ((i - 1) * tau) / 3,
      front = (Math.sin(a) + 1) / 2
    x = 32 * Math.cos(a)
    y = 2 + 10 * Math.sin(a)
    k = 0.62 + 0.38 * front
    angle = clock * 40 + (i - 1) * 30
    alpha = 0.6 + 0.4 * front
  }
  if (still && (name === 'puff' || name === 'z')) y = -10
  if (!still) {
    const rock = (start: number, end: number) =>
      t > start && t < end
        ? 8 * Math.sin(((t - start) / (end - start)) * tau)
        : 0
    if (name === 'surprisedQuestion') {
      k =
        t < 0.18
          ? 1.15 * smooth(t / 0.18)
          : 1.15 - 0.15 * smooth((t - 0.18) / 0.08)
      y = 12 * (1 - smooth(t / 0.26))
      alpha = smooth(t / 0.05) * fade(t, 1, 0.2)
      if (i) angle = rock(0.45, 0.95)
    }
    if (name === 'question') {
      const u = t - 0.3
      if (i) {
        y = -4 * smooth(u / 0.3)
        k = smooth(u / 0.15)
        alpha = smooth(u / 0.1) * fade(t, 1.1, 0.3)
      } else {
        k = smooth(t / 0.25)
        angle = rock(0.4, 1.1)
        alpha = fade(t, 1.1, 0.3)
      }
    }
    if (name === 'steam') {
      const u = t % 2,
        beat = bump(u, 0.24) + 0.7 * bump(u - 0.3, 0.24),
        a = (-45 + 90 * i + 12) * rad
      x = 4 * beat * Math.cos(a)
      y = 4 * beat * Math.sin(a)
      k = smooth(t / 0.15) * (1 + 0.12 * beat)
      alpha = smooth(t / 0.08)
    }
    if (name === 'dots') {
      const u = t % 3
      y = -7 * bump(u - 0.95 - 0.14 * i, 0.3)
      alpha = smooth((u - 0.3 * i) / 0.12) * fade(u, 1.7 + 0.3 * i, 0.12)
    }
    if (name === 'z' || name === 'puff') {
      const u = t % 5
      y = -25 * smooth(u / 3) * (1 + 0.15 * i)
      k = 0.4 + 0.6 * smooth(u / 1.3)
      angle = name === 'z' && !i ? 4 * Math.sin((u * tau) / 2.4) : 0
      alpha = i
        ? smooth((u - 0.3 * i) / 0.4) * fade(u, 2 - 0.3 * i, 0.6)
        : smooth(u / 0.4) * fade(u, 2.2, 0.8)
      if (u >= 3) alpha = 0
    }
    if (name === 'stars') alpha *= smooth(t / (i ? 0.2 : 0.3))
    if (name === 'heart') {
      if (i === 0) {
        const rise = Math.max(0, t - 0.7)
        x = 4 * Math.sin((rise * tau) / 0.8)
        y = -30 * rise
        k =
          (0.5 + 0.5 * smooth(t / 0.15)) *
          (1 + 0.16 * bump(t - 0.15, 0.22) + 0.1 * bump(t - 0.42, 0.22))
        alpha = smooth(t / 0.08) * fade(t, 1.05, 0.3)
      } else if (i === 1) {
        const u = t - 0.35
        x = 5 * Math.sin((u * tau) / 0.8)
        y = -26 * u
        k = 0.6 + 0.4 * smooth(u / 0.2)
        alpha = smooth(u / 0.1) * fade(u, 0.6, 0.3)
      } else {
        const u = t - 0.5
        y = -18 * u
        alpha = smooth(u / 0.1) * fade(u, 0.4, 0.3)
      }
    }
    if (name === 'sparkle') {
      if (i === 0) {
        k = smooth(t / 0.2) * (1 + 0.08 * Math.sin((t * tau) / 0.5))
        angle = -45 * (1 - smooth(t / 0.3))
        alpha = smooth(t / 0.08) * fade(t, 0.95, 0.3)
      } else if (i === 2) {
        const u = t - 0.25
        k = smooth(u / 0.15) * (1 + 0.25 * Math.sin((u * tau) / 0.45))
        angle = 45 * (1 - smooth(u / 0.25))
        alpha = smooth(u / 0.08) * fade(u, 0.6, 0.3)
      } else
        alpha =
          (0.5 + 0.5 * Math.sin((t * tau) / 0.4 + (i === 1 ? 0 : Math.PI))) *
          smooth((t - 0.15) / 0.1) *
          fade(t, 0.9, 0.25)
    }
    if (name === 'exclamation') {
      if (i === 0) {
        k =
          t < 0.18
            ? 1.15 * smooth(t / 0.18)
            : 1.15 - 0.15 * smooth((t - 0.18) / 0.08)
        y = 12 * (1 - smooth(t / 0.26))
        alpha = smooth(t / 0.05) * fade(t, 1, 0.2)
      } else {
        const u = t - 0.1,
          out = 9 * smooth(u / 0.3),
          angle = (i === 1 ? 38 : 62) * rad
        x = out * Math.sin(angle)
        y = -out * Math.cos(angle)
        k = 0.4 + 0.6 * smooth(u / 0.12)
        alpha = smooth(u / 0.06) * fade(u, 0.35, 0.3)
      }
    }
    if (name === 'snores') {
      const u = ((t + (1.6 * (2 - i)) / 3) % 1.6) / 1.6
      x = 3 * u + 5 * u * u
      y = -18 * u
      k = 0.7 + 0.5 * u
      angle = 12 * (u - 0.5)
      alpha = smooth(u / 0.15) * fade(u, 0.75, 0.25)
    }
  }
  return { x, y, k, angle, alpha }
}
function partsFor(name: SymbolName, intensity: number) {
  return intensity >= 0.5
    ? art[name]
    : name === 'heart'
      ? art[name].slice(0, 1)
      : name === 'sparkle'
        ? art[name].slice(0, 2)
        : art[name]
}
export function symbolBounds(name: SymbolName, intensity = 1) {
  const bounds = partsFor(name, intensity).map((p) => p.bounds)
  return [
    Math.min(...bounds.map((b) => b[0])),
    Math.min(...bounds.map((b) => b[1])),
    Math.max(...bounds.map((b) => b[2])),
    Math.max(...bounds.map((b) => b[3]))
  ]
}
function pieces(name: SymbolName, t: number, still: boolean, intensity = 1) {
  return partsFor(name, intensity)
    .map((part, i) => {
      const p = pose(name, i, t, still),
        b = part.bounds
      return { part, p, c: pt((b[0] + b[2]) / 2, (b[1] + b[3]) / 2) }
    })
    .filter(({ p, part }) => p.alpha * part.tone > 0.01 && p.k > 0.01)
}
function inkBounds(parts: ReturnType<typeof pieces>) {
  let x0 = Infinity,
    x1 = -Infinity,
    y0 = Infinity,
    y1 = -Infinity
  for (const { part, p, c } of parts) {
    const a = p.angle * rad,
      co = Math.cos(a),
      si = Math.sin(a),
      rim = outlineSamples(part.path)
    for (const { x: px, y: py } of rim) {
      const u = c.x + p.x + p.k * ((px - c.x) * co - (py - c.y) * si)
      const v = c.y + p.y + p.k * ((px - c.x) * si + (py - c.y) * co)
      x0 = Math.min(x0, u)
      x1 = Math.max(x1, u)
      y0 = Math.min(y0, v)
      y1 = Math.max(y1, v)
    }
  }
  return [x0, y0, x1, y1]
}
const reaches = new Map<string, number[]>()
export function symbolReach(name: SymbolName, still: boolean) {
  const key = name + '/' + still,
    known = reaches.get(key)
  if (known) return known
  const bounds = [Infinity, Infinity, -Infinity, -Infinity],
    length = Math.min(5, duration[name] ?? Infinity)
  for (let t = 0; t <= length; t += 0.05) {
    const box = inkBounds(pieces(name, t, still))
    for (const i of [0, 1]) {
      bounds[i] = Math.min(bounds[i], box[i])
      bounds[i + 2] = Math.max(bounds[i + 2], box[i + 2])
    }
    if (still) break
  }
  reaches.set(key, bounds)
  return bounds
}
const paths = new Map<string, Path2D>()
export function drawSymbol(
  ctx: CanvasRenderingContext2D,
  name: SymbolName,
  ink: string,
  at: Point,
  size: number,
  age: number,
  still = false,
  topLimit = -Infinity,
  view?: { w: number; h: number },
  intensity = 1
) {
  const t = age - 0.1

  if (t < 0 || t >= (duration[name] ?? Infinity)) return
  const parts = pieces(name, t, still, intensity)
  if (!parts.length) return
  let x = at.x,
    y = at.y
  if (view || Number.isFinite(topLimit)) {
    const [x0, y0, x1, y1] = inkBounds(parts)
    if (view) {
      x = Math.max(-x0 * size, Math.min(x, view.w - x1 * size))
      y = Math.min(y, view.h - y1 * size)
    }
    y = Math.max(y, topLimit - y0 * size)
  }
  ctx.save()
  ctx.translate(x, y)
  ctx.scale(size, size)
  ctx.fillStyle = ink
  for (const { part, p, c } of parts) {
    ctx.save()
    ctx.globalAlpha *= clamp(p.alpha * part.tone)
    ctx.translate(c.x + p.x, c.y + p.y)
    ctx.rotate(p.angle * rad)
    ctx.scale(p.k, p.k)
    ctx.translate(-c.x, -c.y)
    let path = paths.get(part.path)
    if (!path) {
      path = new Path2D(part.path)
      paths.set(part.path, path)
    }
    ctx.fill(path)
    ctx.restore()
  }
  ctx.restore()
}

export class SymbolTrack {
  private current?: SymbolName
  private since = -Infinity
  private ended = Infinity
  sample(
    name: SymbolName | undefined,
    start: number,
    now: number,
    suppress = false
  ) {
    if (suppress) {
      this.current = undefined
      this.ended = Infinity
      return
    }
    if (name) {
      if (name !== this.current || start !== this.since) {
        this.current = name
        this.since = start
      }
      this.ended = Infinity
    } else if (this.current && this.ended === Infinity) this.ended = now
    if (!this.current) return
    const lasting = ![
      'exclamation',
      'question',
      'surprisedQuestion',
      'heart',
      'sparkle'
    ].includes(this.current)
    if (now - this.since - 0.1 >= (duration[this.current] ?? Infinity)) return
    const alpha = lasting ? clamp(1 - (now - this.ended) / 0.25) : 1
    if (alpha <= 0) return
    return { name: this.current, age: now - this.since, alpha }
  }
}
