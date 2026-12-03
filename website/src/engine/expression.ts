import { ExpressionResponse } from './response'
import { clamp, mix, smooth, tau } from './math'
import {
  blink,
  blinkClosed,
  relaxed,
  type Expression,
  type Mood
} from './motion'
import type { SymbolName } from './symbols'

export const preview: Record<
  Mood,
  { symbol?: SymbolName; holds: number; intensity: number; drowsiness: number }
> = {
  relaxed: { holds: 0.6, intensity: 1, drowsiness: 0 },
  wide: { symbol: 'exclamation', holds: 1.2, intensity: 1, drowsiness: 0 },
  squint: { symbol: 'heart', holds: 1.5, intensity: 1, drowsiness: 0 },
  drowsy: { symbol: 'puff', holds: 3, intensity: 0.6, drowsiness: 0.6 },
  sleeping: { symbol: 'snores', holds: 3, intensity: 1, drowsiness: 0.85 },
  bored: { symbol: 'dots', holds: 3, intensity: 1, drowsiness: 0 },
  annoyed: { symbol: 'steam', holds: 3, intensity: 1, drowsiness: 0 },
  dizzy: { symbol: 'stars', holds: 1.4, intensity: 1, drowsiness: 0 }
}
export const bump = (t: number, d: number) =>
  t >= 0 && t < d ? Math.sin((t / d) * Math.PI) : 0
export const envelope = (t: number, up: number, hold: number, down: number) =>
  t < up ? smooth(t / up) : 1 - smooth((t - up - hold) / down)
export const flashesWide = (m: Mood, v: number, t: number) =>
  m === 'squint' && v === 2 && t >= 0 && t < 0.15
export function entering(m: Mood, v: number, i: number, t: number) {
  let lift = 0,
    tilt = 0,
    swell = 0
  if (m === 'wide') {
    if (v === 2) tilt = -10 * envelope(t, 0.15, 0.35, 0.3)
    else if (v !== 1) lift = -(0.03 + 0.03 * i) * bump(t, 0.3)
  } else if (m === 'squint') {
    if (v === 1)
      tilt = t < 0.6 ? 6 * Math.sin((t / 0.6) * tau) * (1 - t / 0.6) : 0
    else {
      const age = t - (v === 2 ? 0.15 : 0)
      lift =
        -(0.04 + 0.04 * i) * bump(age, 0.35) -
        (i > 0.75 ? 0.03 * bump(age - 0.38, 0.3) : 0)
    }
  } else if (m === 'annoyed') swell = 0.04 * bump(t, 0.3)
  return { lift, tilt, swell }
}
export const held = (m: Mood, i: number) => ({
  lift:
    m === 'sleeping' ? 0.02 + 0.02 * i : m === 'drowsy' ? 0.01 + 0.015 * i : 0,
  turn: m === 'bored' ? 6 + 6 * i : 0
})
export const dizzyRise = (side: number, t: number, i: number) =>
  (0.03 + 0.03 * i) * 2 * side * Math.sin((t * tau) / 0.8)
export const dizzyPupils = (t: number, i: number) => ({
  x: (0.35 + 0.25 * i) * Math.sin((t * tau) / 0.8),
  y: 0.25
})
export const dizzyTilt = (t: number, i: number) =>
  (3 + 4 * i) * Math.sin((t * tau) / 0.8)
export function shakingOff(t: number) {
  return t >= 0 && t < 0.4
    ? {
        turn: Math.sin((t / 0.4) * Math.PI * 3) * (1 - t / 0.4),
        closed: Math.min(1, t / 0.08, (0.4 - t) / 0.12)
      }
    : { turn: 0, closed: 0 }
}
export const lidsClosed = (m: Mood, v: number, t: number) =>
  m === 'relaxed' && v === 2
    ? Math.max(blinkClosed(t - 0.1), blinkClosed(t - 0.5))
    : m === 'drowsy' && v === 1
      ? 1 - smooth(t / 1.2)
      : 0
export function brow(m: Mood, i: number, side: number) {
  switch (m) {
    case 'wide':
      return { lift: mix(0.1, 0.18, i), tilt: 0 }
    case 'squint':
      return { lift: mix(0.06, 0.1, i), tilt: 0 }
    case 'drowsy':
      return { lift: mix(-0.1, -0.2, i), tilt: mix(-5, -9, i) }
    case 'sleeping':
      return { lift: -0.28, tilt: -8 }
    case 'bored':
      return { lift: mix(-0.1, -0.18, i), tilt: 0 }
    case 'annoyed':
      return { lift: mix(-0.04, -0.06, i), tilt: mix(12, 20, i) }
    case 'dizzy':
      return { lift: 0.06 + 0.06 * side, tilt: 0 }
    default:
      return { lift: 0, tilt: 0 }
  }
}
export function link(m: Mood, intensity: number) {
  const i = clamp(intensity)
  return {
    sag:
      m === 'wide'
        ? -0.09
        : m === 'squint'
          ? mix(0.08, 0.16, i)
          : m === 'bored'
            ? mix(-0.06, -0.09, i)
            : m === 'annoyed'
              ? mix(0.03, 0.07, i)
              : 0,
    vee: +(m === 'annoyed'),
    lift: m === 'wide' ? mix(0.03, 0.08, i) : 0,
    tilt: m === 'bored' ? mix(0.03, 0.06, i) : 0
  }
}
export const followShare = (m: Mood, i: number) =>
  m === 'sleeping' || m === 'dizzy' ? 0 : m === 'drowsy' ? 0.6 - 0.3 * i : 1
export function drowseBlend(m: Mood, intensity: number, drowsiness: number) {
  if (m === 'relaxed' && drowsiness > 0) return smooth(drowsiness / 0.25)
  if (m === 'drowsy' && intensity < 0.25) return smooth(intensity / 0.25)
}
export function lookValue(
  e: Expression,
  goal: (m: Mood, i: number) => number
): number {
  const m = e.visual ?? e.mood,
    i = e.intensity ?? preview[m].intensity,
    s = drowseBlend(m, i, e.drowsiness ?? preview[m].drowsiness)
  const target =
    s === undefined
      ? goal(m, i)
      : mix(goal('relaxed', 1), goal('drowsy', 0.25), s)
  return e.strength >= 1
    ? target
    : mix(
        e.previous ? lookValue(e.previous, goal) : goal('relaxed', 1),
        target,
        e.strength
      )
}
export const moodWeight = (e: Expression, m: Mood) =>
  lookValue(e, (v) => +(v === m))
export const drowseChange = (from: Mood, to: Mood) =>
  to === 'sleeping' && (from === 'drowsy' || from === 'relaxed')
    ? 0.5
    : from === 'sleeping' && to === 'drowsy'
      ? 0.18
      : 0
export class ExpressionTrack {
  private mood: Mood = 'relaxed'
  private at = 0
  private poseAt = 0
  private from?: Expression
  private leftDizzy = -Infinity
  private count = 0
  private breathedAt = 0
  private variant = 0
  private intensity = 1
  private drowsiness = 0
  private response = new ExpressionResponse()
  constructor(private kind: 'sprite' | 'eyes' | 'doll' = 'sprite') {}
  private breaths(t: number) {
    return this.count + (t - this.breathedAt) / (3.4 + 2 * this.drowsiness)
  }
  update(
    m: Mood,
    t: number,
    variant = 0,
    intensity = preview[m].intensity,
    drowsiness = preview[m].drowsiness
  ) {
    this.response.note(m, intensity, t)
    if (
      m === this.mood &&
      variant === this.variant &&
      drowsiness === this.drowsiness &&
      Math.abs(intensity - this.intensity) < 0.01
    ) {
      this.intensity = intensity
      return
    }
    this.from = this.sample(t, false)
    if (this.from.strength >= 1) this.from.previous = undefined
    this.count = this.breaths(t)
    this.breathedAt = t
    if (this.mood === 'dizzy' && m !== 'dizzy') this.leftDizzy = t
    if (m !== this.mood) this.at = t
    this.mood = m
    this.poseAt = t
    this.variant = variant
    this.intensity = intensity
    this.drowsiness = drowsiness
  }
  sample(t: number, still: boolean, shiftBlink = 0, phase = 0): Expression {
    const m = this.mood,
      age = Math.max(0, t - this.at),
      from = this.from?.mood ?? 'relaxed',
      d = this.drowsiness
    const change = drowseChange(from, m),
      pair = this.kind === 'eyes'
    const duration = change || (this.kind === 'doll' ? 0.25 : 0.3)
    const u = clamp((t - this.poseAt) / duration),
      strength = still
        ? 1
        : change === 0.5
          ? smooth(u)
          : 1 - (1 - u) ** (change || this.kind === 'doll' ? 3 : 5)
    const shake = shakingOff(t - this.leftDizzy)
    const stretch = 1 + 3.5 * Math.max(d, m === 'drowsy' ? 0.5 : 0)
    const wave = Math.sin(this.breaths(t) * tau)
    const flash = !pair && m === 'squint' && this.variant === 2
    const previous =
      flash && age >= 0.15
        ? {
            ...relaxed(),
            mood: 'wide' as Mood,
            intensity: this.intensity,
            age: 0.15,
            previous: this.from,
            strength: still
              ? 1
              : 1 -
                (1 - clamp(0.15 / duration)) ** (this.kind === 'doll' ? 3 : 5)
          }
        : this.from
    const amount =
      flash && age >= 0.15
        ? still
          ? 1
          : 1 -
            (1 - clamp((age - 0.15) / duration)) **
              (this.kind === 'doll' ? 3 : 5)
        : strength
    const response = this.response.sample(t)
    return {
      ...relaxed(),
      intensity: this.intensity,
      drowsiness: d,
      swayBoost: response.swayBoost,
      tremor: still ? 0 : response.tremor,
      mood: m,
      age,
      visual: flash && flashesWide(m, this.variant, age) ? 'wide' : m,
      previous,
      strength: amount,
      variant: this.variant,
      still,
      blink: Math.max(
        response.blink,
        blink(t + phase, pair, stretch),
        shiftBlink,
        shake.closed,
        still ? 0 : lidsClosed(m, this.variant, age)
      ),
      shake: still ? 0 : shake.turn,
      wave,
      breath: wave * (1 + 1.5 * d)
    }
  }
}
