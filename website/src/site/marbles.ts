import { clamp, pt, smooth, tau, type Point } from '../engine/math'
import { Confetti } from './confetti'
export interface Collider {
  id: number
  center: Point
  radius: number
  loops: Point[][]
}
export interface Marble {
  at: Point
  source: Point
  velocity: Point
  r: number
  age: number
  rebounds: number
  squash: number
  normalAngle: number
  near: Set<number>
  contacts: Set<number>
  rest: number
  grounded: boolean
  trapped: number
  squeeze: number
  slipping: boolean
  fade: number
  fadeTime: number
}
export function boundary(at: Point, loops: Point[][], sx = 1, sy = 1) {
  let distance = Infinity,
    normal = pt(),
    inside = false
  for (const loop of loops) {
    let within = false
    for (let j = 0, i = loop.length - 1; j < loop.length; i = j++) {
      const a = loop[i],
        b = loop[j],
        dx = (b.x - a.x) / sx,
        dy = (b.y - a.y) / sy,
        px = (at.x - a.x) / sx,
        py = (at.y - a.y) / sy
      if (a.y > at.y !== b.y > at.y && px < (py * dx) / dy) within = !within
      const t = clamp((px * dx + py * dy) / (dx * dx + dy * dy || 1))
      const x = px - t * dx,
        y = py - t * dy,
        d = x * x + y * y
      if (d < distance) {
        distance = d
        normal = pt(x, y)
      }
    }
    inside ||= within
  }
  const d = Math.sqrt(distance),
    k = (inside ? -1 : 1) / (d || 1)
  return { distance: inside ? -d : d, normal: pt(normal.x * k, normal.y * k) }
}
export function marbleContact(b: Marble, c: Collider) {
  if (b.squeeze === 1) return { ...boundary(b.at, c.loops), unit: 1 }
  const sy = 1 + 0.16 * (1 - b.squeeze)
  const { distance, normal } = boundary(b.at, c.loops, b.squeeze, sy)
  const nx = normal.x / b.squeeze,
    ny = normal.y / sy,
    unit = 1 / (Math.hypot(nx, ny) || 1)
  return { distance, normal: pt(nx * unit, ny * unit), unit }
}
export interface Events {
  near: (id: number, ball: Marble, first: boolean) => void
  giveWay?: (id: number, direction: number) => void
  hit: (
    id: number,
    mood: 'annoyed' | 'dizzy',
    ball: Marble,
    direction: Point
  ) => void
}
const tick = 1 / 240,
  drag = 0.065,
  decay = Math.exp(-drag * tick),
  flight = -Math.expm1(-drag * tick) / drag
function impulse(b: Marble, n: Point, restitution: number) {
  const v = b.velocity.x * n.x + b.velocity.y * n.y
  if (v >= 0) return
  b.velocity.x -= (1 + restitution) * v * n.x
  b.velocity.y -= (1 + restitution) * v * n.y
  if (restitution > 0) {
    b.rebounds++
    b.squash = clamp(-v / (b.r * 20))
    b.normalAngle = Math.atan2(n.y, n.x)
  }
}
export class Marbles {
  balls: Marble[] = []
  fading: Marble[] = []
  confetti: Confetti
  private remainder = 0
  constructor(private random = Math.random) {
    this.confetti = new Confetti(random)
  }
  launch(source: Point, scale: number, mobile = false) {
    const angle = this.random() * tau,
      speed = 1000 * scale
    if (this.balls.length >= 8) this.retire(this.balls[0], 0.35)
    this.balls.push({
      at: { ...source },
      source: { ...source },
      velocity: pt(speed * Math.cos(angle), speed * Math.sin(angle)),
      r: Math.max(10, 17 * scale),
      age: 0,
      rebounds: 0,
      squash: 0,
      normalAngle: angle,
      near: new Set(),
      contacts: new Set(),
      grounded: false,
      rest: 0,
      trapped: 0,
      squeeze: 1,
      slipping: false,
      fade: 0,
      fadeTime: 0
    })
    this.confetti.burst(source, angle, scale, mobile)
  }
  private retire(b: Marble, duration: number) {
    this.balls.splice(this.balls.indexOf(b), 1)
    b.fadeTime = duration
    this.fading.push(b)
  }
  leave() {
    for (const b of this.balls.slice()) this.retire(b, 0.35)
    this.confetti.leave()
  }
  clear() {
    this.balls = []
    this.fading = []
    this.confetti.pieces = []
    this.remainder = 0
  }
  private move(b: Marble, w: number, h: number, scale: number) {
    const g = 1800 * scale
    b.squash = Math.max(0, b.squash - 6 * tick)
    if (b.grounded && Math.abs(b.at.y - (h - b.r)) < 0.01) {
      const v = b.velocity.x
      b.velocity.x =
        Math.sign(v) * Math.max(0, Math.abs(v) - 620 * scale * tick)
      b.at.x += ((v + b.velocity.x) * tick) / 2
    } else {
      b.grounded = false
      b.at.x += b.velocity.x * flight
      b.at.y += b.velocity.y * flight + (g * (tick - flight)) / drag
      b.velocity.x *= decay
      b.velocity.y = b.velocity.y * decay + g * flight
    }
    if (b.at.x < b.r) {
      b.at.x = b.r
      impulse(b, pt(1, 0), 0.8)
    }
    if (b.at.x > w - b.r) {
      b.at.x = w - b.r
      impulse(b, pt(-1, 0), 0.8)
    }
    if (b.at.y < b.r) {
      b.at.y = b.r
      impulse(b, pt(0, 1), 0.8)
    }
    if (b.at.y >= h - b.r) {
      b.at.y = h - b.r
      b.grounded = b.velocity.y >= 0 && b.velocity.y < 58 * scale
      impulse(b, pt(0, -1), b.grounded ? 0 : 0.72)
    }
  }
  private collide(
    b: Marble,
    scale: number,
    colliders: Collider[],
    events: Events
  ) {
    let supports = 0,
      clear = true
    for (const c of colliders) {
      if (
        Math.hypot(b.at.x - c.center.x, b.at.y - c.center.y) >
        c.radius + 140 * scale + b.r
      ) {
        b.contacts.delete(c.id)
        continue
      }
      const { distance, normal, unit } = marbleContact(b, c)
      if (distance - b.r <= 140 * scale) {
        events.near(c.id, b, !b.near.has(c.id))
        b.near.add(c.id)
      }
      if (distance > b.r + 0.8 * scale) b.contacts.delete(c.id)
      if (distance < b.r + 1.5 * scale && normal.y < -0.05) supports++
      if (
        b.slipping &&
        Math.hypot(b.at.x - c.center.x, b.at.y - c.center.y) <
          c.radius + b.r * 1.4
      ) {
        clear = false
        events.giveWay?.(c.id, Math.sign(c.center.x - b.at.x))
      }
      if (distance >= b.r) continue
      const approach = -(b.velocity.x * normal.x + b.velocity.y * normal.y)
      const speed = Math.hypot(b.velocity.x, b.velocity.y) || 1
      const incoming = pt(b.velocity.x / speed, b.velocity.y / speed)
      b.at.x += normal.x * ((b.r - distance) * unit + 0.001)
      b.at.y += normal.y * ((b.r - distance) * unit + 0.001)
      impulse(b, normal, approach > 45 * scale ? 0.8 : 0)
      if (approach > 0 && !b.contacts.has(c.id)) {
        events.hit(c.id, this.random() < 0.5 ? 'annoyed' : 'dizzy', b, incoming)
        b.contacts.add(c.id)
      }
    }
    if (supports >= 2)
      for (let pass = 0; pass < 5; pass++) {
        let adjusted = false
        for (const c of colliders) {
          if (
            Math.hypot(b.at.x - c.center.x, b.at.y - c.center.y) >
            c.radius + b.r + 1
          )
            continue
          const { distance, normal, unit } = marbleContact(b, c)
          if (distance >= b.r) continue
          b.at.x += normal.x * ((b.r - distance) * unit + 0.001)
          b.at.y += normal.y * ((b.r - distance) * unit + 0.001)
          adjusted = true
        }
        if (!adjusted) break
      }
    b.trapped =
      supports >= 2 && Math.hypot(b.velocity.x, b.velocity.y) < 110 * scale
        ? b.trapped + tick
        : 0
    if (b.slipping && clear) b.slipping = false
    if (b.trapped >= 0.1) b.slipping = true
    b.squeeze = clamp(b.squeeze + (b.slipping ? -3.8 : 4.5) * tick, 0.14, 1)
  }
  step(
    dt: number,
    w: number,
    h: number,
    scale: number,
    colliders: Collider[],
    events: Events
  ) {
    this.remainder += Math.max(0, dt)
    while (this.remainder + 1e-10 >= tick) {
      this.remainder -= tick
      this.confetti.step(tick)
      for (let i = this.fading.length - 1; i >= 0; i--) {
        const b = this.fading[i]
        b.fade += tick
        b.age += tick
        if (b.fade + 1e-9 >= b.fadeTime) this.fading.splice(i, 1)
      }
      for (let i = this.balls.length - 1; i >= 0; i--) {
        const b = this.balls[i]
        b.age += tick
        this.move(b, w, h, scale)
        this.collide(b, scale, colliders, events)
        b.rest =
          b.grounded && !b.velocity.x && !b.velocity.y ? b.rest + tick : 0
        if (b.rest + 1e-10 >= 0.4) this.retire(b, 0.6)
        else if (b.age + 1e-10 >= 8) this.retire(b, 0.35)
      }
    }
  }
  nearest(at: Point) {
    let d = Infinity,
      nearest: Point | undefined
    for (const b of this.balls) {
      const n = Math.hypot(b.at.x - at.x, b.at.y - at.y)
      if (n < d) {
        d = n
        nearest = b.at
      }
    }
    return nearest
  }
  draw(ctx: CanvasRenderingContext2D, alpha: number) {
    if (alpha <= 0) return
    this.confetti.draw(ctx, alpha)
    for (const group of [this.fading, this.balls])
      for (const b of group) {
        const u = b.fadeTime ? clamp(b.fade / b.fadeTime) : 0
        const k = b.r * smooth(b.age / 0.09) * (1 - 0.3 * u * u)
        const stretch = 1 + 0.26 * (1 - smooth(b.age / 0.16)) - 0.28 * b.squash
        ctx.save()
        ctx.globalAlpha *= alpha * (1 - u * u)
        ctx.translate(b.at.x, b.at.y)
        ctx.scale(b.squeeze, 1 + 0.16 * (1 - b.squeeze))
        ctx.rotate(
          b.squash ? b.normalAngle : Math.atan2(b.velocity.y, b.velocity.x)
        )
        ctx.fillStyle = '#fff'
        ctx.beginPath()
        ctx.ellipse(0, 0, k * stretch, k / stretch, 0, 0, tau)
        ctx.fill()
        ctx.restore()
      }
  }
}
