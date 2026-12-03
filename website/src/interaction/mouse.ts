import { gazeDrift } from '../engine/liveliness'
import { pt, type Point } from '../engine/math'
import type { Mood } from '../engine/motion'
import type { SymbolName } from '../engine/symbols'
import { GazeRandom } from './random'
import { Responses, Spirit } from './responses'
import { Teasing, type Phase } from './teasing'

export class PointerPath {
  private origin?: Point
  private peak = pt()
  private peakTime = 0
  reset() {
    this.origin = undefined
  }
  move(point: Point, now: number) {
    const origin = this.origin,
      peak = this.peak
    if (!origin || now - this.peakTime > 0.55) this.origin = point
    else {
      const dx = peak.x - origin.x,
        dy = peak.y - origin.y,
        length = Math.hypot(dx, dy)
      if (length >= 22) {
        const x = point.x - origin.x,
          y = point.y - origin.y
        const forward = (x * dx + y * dy) / length
        if (Math.abs(x * dy - y * dx) / length > Math.max(22, length * 0.5))
          this.origin = peak
        else if (forward <= length) {
          if (length - forward < 22) return false
          this.origin = peak
          this.peak = point
          this.peakTime = now
          return true
        }
      }
    }
    this.peak = point
    this.peakTime = now
    return false
  }
}
export interface MousePose {
  mood: Mood
  point: Point
  absolute: boolean
  start: number
  intensity: number
  variant: number
  symbol?: SymbolName
  kind: 'follow' | 'idle' | 'reaction' | 'behind' | 'ignoring'
}
type TapResponse = {
  point: Point
  body: boolean
  start: number
  strength: number
  symbol?: SymbolName
  variant: number
  fromCalm: boolean
}

export class MouseInteraction {
  readonly responses: Responses
  readonly spirit: Spirit
  readonly teasing: Teasing
  private random: GazeRandom
  private path = new PointerPath()
  private pointer?: Point
  private lastPoint?: Point
  private caughtUp?: Point
  private dizzyGaze?: Point
  private nextCatchUp = 0
  private lastPhase: Phase = 'calm'
  private activity: number
  private followUntil = 0
  private reentryUntil = 0
  private entered = false
  private answerStart = 0
  private answerUntil = 0
  private wildSymbol?: SymbolName
  private tap?: TapResponse
  private cached?: { now: number; pose: MousePose }
  constructor(seed: bigint, now = 0) {
    this.random = new GazeRandom(seed + 1n)
    this.teasing = new Teasing(new GazeRandom(this.random.next()), now)
    this.responses = new Responses(new GazeRandom(seed + 5n))
    this.spirit = new Spirit(now)
    this.activity = now
  }
  get hasInput() {
    return this.entered
  }
  leave(keepTap = false) {
    if (this.pointer && !keepTap) this.tap = undefined
    this.cached = undefined
    this.pointer = undefined
    this.followUntil = this.reentryUntil = 0
    this.path.reset()
  }
  holdTouch(until: number) {
    this.followUntil = until
    this.reentryUntil = 0
    this.path.reset()
    this.cached = undefined
  }
  sample(
    point: Point,
    now: number,
    dragging: boolean,
    allowShake: boolean,
    finger = false
  ) {
    this.cached = undefined
    if (!this.pointer) {
      this.reentryUntil = this.entered ? now + 0.16 : now
      this.path.reset()
    }
    this.pointer = this.lastPoint = point
    this.entered = true
    this.activity = now
    this.followUntil = now + 1.8
    if (dragging || !allowShake) this.path.reset()
    const shook = !dragging && allowShake && this.path.move(point, now)
    if (shook) this.teasing.add('shake', now)
    this.spirit.note(shook || finger, now)
  }
  glance(point: Point, now: number) {
    this.sample(point, now, true, false)
    this.reentryUntil = 0
    this.tap = undefined
  }
  private brief(symbol: SymbolName, strength: number) {
    return strength >= 0.9 || this.random.unit() < 1 / 3 ? symbol : undefined
  }
  click(point: Point, now: number, body: boolean, drowsiness = 0) {
    this.cached = undefined
    this.entered = true
    this.pointer = this.lastPoint = point
    this.activity = now
    this.followUntil = now + 1.8
    this.reentryUntil = 0
    this.spirit.note(true, now)
    this.responses.liveliness = this.spirit.effective(now, drowsiness)
    this.teasing.advance(now)
    const fromCalm = this.teasing.phase === 'calm'
    this.teasing.add('poke', now)
    const phase = this.teasing.phase
    if (phase === 'calm' || phase === 'eager' || phase === 'wild') {
      const answer = body
        ? fromCalm
          ? this.responses.draw('tapOnBody')
          : undefined
        : this.responses.draw('tapBeside')
      const strength =
        answer?.intensity ?? Math.min(1, this.teasing.excitement(now) + 0.3)
      let symbol = this.brief(body ? 'heart' : 'question', strength)
      if (answer && (answer.variant !== 0 || !body)) symbol = answer.symbol
      this.tap = {
        point,
        body,
        start: now + this.responses.delay,
        strength,
        symbol,
        variant: answer?.variant ?? 0,
        fromCalm
      }
    } else {
      this.tap = undefined
      if (phase === 'behind') {
        this.caughtUp = point
        this.nextCatchUp = now + this.random.uniform(0.35, 0.6)
      }
      if (now >= this.answerUntil) {
        this.answerStart = Math.max(now, this.answerUntil + 0.1)
        this.answerUntil = this.answerStart + 0.15
      }
    }
    return this.tap
  }
  pose(now: number): MousePose {
    if (this.cached?.now === now) return this.cached.pose
    this.teasing.advance(now)
    const phase = this.teasing.phase
    if (phase !== this.lastPhase) {
      this.lastPhase = phase
      if (['dizzy', 'angry', 'behind', 'bored'].includes(phase))
        this.tap = undefined
      if (phase === 'dizzy')
        this.dizzyGaze = this.caughtUp ?? this.pointer ?? this.lastPoint
      if (phase === 'wild') this.wildSymbol = this.brief('sparkle', 0.8)
    }
    const pose = this.basePose(now)
    if (now >= this.answerStart && now < this.answerUntil) {
      if (pose.mood === 'relaxed') {
        pose.mood = 'wide'
        pose.intensity = 0.5
      } else pose.intensity = Math.min(1, pose.intensity + 0.3)
    }
    this.cached = { now, pose }
    return pose
  }
  private basePose(now: number): MousePose {
    const state = this.teasing,
      phase = state.phase,
      tap = this.tap,
      pointer = this.pointer
    const base: MousePose = {
      kind: 'reaction',
      absolute: false,
      point: pt(),
      start: state.since,
      mood: 'relaxed',
      intensity: 1,
      variant: 0
    }
    if (phase === 'dizzy')
      return {
        ...base,
        mood: 'dizzy',
        symbol: 'stars',
        absolute: !!this.dizzyGaze,
        point: this.dizzyGaze ?? pt(),
        intensity: 0.7
      }
    if (phase === 'angry' || phase === 'ignoring')
      return {
        ...base,
        kind: phase === 'angry' ? 'reaction' : 'ignoring',
        mood: 'annoyed',
        point: state.aside,
        symbol: 'steam',
        intensity: 0.7 * (phase === 'angry' ? 1 : state.annoyance)
      }
    if (phase === 'peeking')
      return {
        ...base,
        kind: 'ignoring',
        absolute: !!this.lastPoint,
        point: pointer ?? this.lastPoint ?? pt()
      }
    if (tap) {
      const age = now - tap.start
      if (age < 0 && tap.fromCalm)
        return { ...base, absolute: true, point: tap.point }
      if (age >= 0 && age < 0.65)
        return {
          ...base,
          mood: tap.body ? 'squint' : 'wide',
          point: tap.point,
          absolute: true,
          start: tap.start,
          variant: tap.variant,
          symbol: tap.symbol,
          intensity:
            age < 0.15 ? tap.strength : Math.max(0.1, tap.strength - 0.3)
        }
    }
    if (phase === 'behind' && pointer) {
      if (!this.caughtUp || now >= this.nextCatchUp) {
        this.caughtUp = pointer
        this.nextCatchUp = now + this.random.uniform(0.35, 0.6)
      }
      return {
        ...base,
        kind: 'behind',
        absolute: true,
        point: this.caughtUp,
        symbol: 'question'
      }
    }
    this.caughtUp = undefined
    const follows =
      !!pointer && now < this.followUntil && now >= this.reentryUntil
    const out: MousePose = {
      ...base,
      kind: follows ? 'follow' : 'idle',
      absolute: follows,
      point: follows ? pointer : gazeDrift(now - this.activity)
    }
    if (phase === 'bored')
      return { ...out, mood: 'bored', symbol: 'dots', intensity: 0.7 }
    if (follows && (phase === 'wild' || phase === 'eager'))
      return {
        ...out,
        mood: 'squint',
        symbol: phase === 'wild' ? this.wildSymbol : undefined,
        intensity: state.excitement(now)
      }
    return out
  }
}

export class LookingAbout {
  private point = pt()
  private next = 0
  private side: number
  constructor(private random: GazeRandom) {
    this.side = random.unit() < 0.5 ? -1 : 1
  }
  at(time: number) {
    while (this.next <= time) {
      this.point = pt(
        this.side * this.random.uniform(0.28, 0.48),
        this.random.uniform(-0.12, 0.04)
      )
      this.next += this.random.uniform(0.45, 0.95)
      if (this.random.unit() < 0.75) this.side = -this.side
    }
    return this.point
  }
}
