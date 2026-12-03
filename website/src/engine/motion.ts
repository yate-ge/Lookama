import {
  entering,
  held,
  preview,
  followShare,
  moodWeight,
  lookValue
} from './expression'
import { between, clamp, pt, smooth, tau, type Point } from './math'
export type Mood =
  | 'relaxed'
  | 'wide'
  | 'squint'
  | 'sleeping'
  | 'dizzy'
  | 'annoyed'
  | 'drowsy'
  | 'bored'
export interface Expression {
  mood: Mood
  visual?: Mood
  age: number
  strength: number
  blink: number
  previous?: Expression
  variant?: number
  wave?: number
  breath?: number
  tremor?: number
  swayBoost?: number
  intensity?: number
  drowsiness?: number
  shake: number
  still: boolean
}
export const relaxed = (): Expression => ({
  mood: 'relaxed',
  age: 0,
  strength: 0,
  blink: 0,
  shake: 0,
  still: false
})
export function feeling(e: Expression) {
  const weight = (m: Mood) => moodWeight(e, m),
    sleep = weight('sleeping'),
    happy = weight('squint'),
    wide = weight('wide'),
    dizzy = weight('dizzy')
  const i = e.intensity ?? preview[e.mood].intensity,
    movement = entering(e.mood, e.variant ?? 0, i, e.age)
  const follow = lookValue(e, followShare),
    heldLift = lookValue(e, (m, i) => held(m, i).lift),
    turn = lookValue(e, (m, i) => held(m, i).turn)
  return {
    sleep,
    happy,
    wide,
    dizzy,
    drowsy: weight('drowsy'),
    swing: e.still ? 0 : dizzy * Math.sin((e.age * tau) / 0.8),
    turn,
    heldLift,
    tilt: e.still ? 0 : movement.tilt,
    swell: e.still ? 0 : movement.swell,
    lift: e.still ? 0 : movement.lift,
    follow
  }
}
export function blinkClosed(t: number) {
  return t < 0 || t >= 0.29
    ? 0
    : t < 0.1
      ? smooth(t / 0.1)
      : 1 - smooth((t - 0.12) / 0.17)
}
function schedule(pair: boolean) {
  let small = 0x5eed,
    big = 0x6e17a5n
  function random() {
    if (pair) {
      big = BigInt.asUintN(
        64,
        big * 6364136223846793005n + 1442695040888963407n
      )
      return Number(big >> 11n) / 2 ** 53
    }
    small = (small + 0x6d2b79f5) >>> 0
    let t = Math.imul(small ^ (small >>> 15), 1 | small)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 2 ** 32
  }
  const times = []
  for (let t = pair ? 2.2 : 1.4; t < 900;) {
    times.push(t)
    if (pair) {
      if (random() < 0.2) times.push((t += 0.32))
      t += 3 + random() * 3
    } else {
      t += 1.9 + random() * 2.7
      if (random() < 0.18) {
        times.push(t)
        t += 0.24
      }
    }
  }
  return times
}
const schedules = [schedule(false), schedule(true)]
export function blink(time: number, pair = false, stretch = 1) {
  const t = time % 900,
    times = schedules[+pair]
  let lo = 0,
    hi = times.length
  while (lo < hi) {
    const m = (lo + hi) >> 1
    if (times[m] <= t) lo = m + 1
    else hi = m
  }
  return Math.max(
    blinkClosed((t - (times[lo - 1] ?? -10)) / stretch),
    blinkClosed((t - (times[lo - 2] ?? -10)) / stretch)
  )
}
export class GazeShiftBlink {
  private last?: { point: Point; time: number }
  private origin?: { point: Point; time: number }
  private slowSince?: number
  private lastBlink = -10
  blinks(point: Point, now: number) {
    const last = this.last
    if (last && now === last.time) return false
    this.last = { point, time: now }
    if (!last || now < last.time) {
      this.origin = this.slowSince = undefined
      this.lastBlink = -10
      return false
    }
    const dt = now - last.time
    const speed =
      dt < 0.2
        ? Math.hypot(point.x - last.point.x, point.y - last.point.y) / dt
        : 0
    if (speed <= 1.5) {
      this.slowSince ??= now
      if (now - this.slowSince >= 0.08) this.origin = undefined
      return false
    }
    this.slowSince = undefined
    const start = (this.origin ??= last)
    const roll = Math.sin(start.time * 12.9898) * 43758.5453
    if (
      Math.hypot(point.x - start.point.x, point.y - start.point.y) <
        0.35 + 0.6 * (roll - Math.floor(roll)) ||
      now - this.lastBlink <= 1.2
    )
      return false
    this.lastBlink = now
    return true
  }
}
export class GazeShift {
  point: Point
  private velocity = pt()
  private last?: Point
  private from = pt()
  private speed = 0
  private flight = 0
  private duration = 0
  private shiftBlink = new GazeShiftBlink()
  private clock = 0
  blinkAge = 10
  constructor(initial = pt()) {
    this.point = initial
  }
  step(target: Point, elapsed: number) {
    if (
      elapsed <= 0 ||
      !Number.isFinite(target.x) ||
      !Number.isFinite(target.y)
    )
      return this.point
    const dt = clamp(elapsed, 0, 1 / 15),
      last = this.last ?? target
    const dist = Math.hypot(target.x - last.x, target.y - last.y)
    const speed = dist / clamp(elapsed, 1 / 240, 0.25),
      leap = dist > 0.12 && speed > 5
    this.speed = leap ? 0 : this.speed + (speed - this.speed) * 0.3
    this.last = target
    const error = Math.hypot(target.x - this.point.x, target.y - this.point.y)
    if (
      (leap && error > 0.06) ||
      (!this.duration && error > 0.3 && this.speed < 1)
    ) {
      this.from = this.point
      this.flight = 0
      this.duration = Math.min(0.28, 0.1 + 0.1 * error)
    }
    if (this.duration) {
      this.flight += dt
      this.point = between(
        this.from,
        target,
        smooth(Math.pow(clamp(this.flight / this.duration), 0.75))
      )
      if (this.flight + 1e-9 >= this.duration) {
        this.duration = 0
        this.velocity = leap
          ? pt()
          : pt((target.x - last.x) / dt, (target.y - last.y) / dt)
      }
    } else {
      this.point = { ...this.point }
      const steps = Math.max(1, Math.ceil(dt * 120 - 1e-8)),
        h = dt / steps
      for (let i = 0; i < steps; i++)
        for (const axis of ['x', 'y'] as const) {
          this.velocity[axis] +=
            ((target[axis] - this.point[axis]) * 140 -
              this.velocity[axis] * 20) *
            h
          this.point[axis] += this.velocity[axis] * h
        }
    }
    this.blinkAge += elapsed
    this.clock += elapsed
    if (this.shiftBlink.blinks(this.point, this.clock)) this.blinkAge = 0
    return this.point
  }
}
