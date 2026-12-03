import { MouseInteraction, LookingAbout } from '../interaction/mouse'
import { GazeRandom } from '../interaction/random'
import { ExpressionTrack } from '../engine/expression'
import { boundary, Marbles, type Collider } from './marbles'
import {
  between,
  clamp,
  mix,
  pt,
  smooth,
  toward,
  type Point
} from '../engine/math'
import {
  blinkClosed,
  GazeShift,
  type Expression,
  type Mood
} from '../engine/motion'
import { SymbolTrack, type SymbolName } from '../engine/symbols'
import type { Layout } from './layout'
export interface Hit {
  id: number
  path: Path2D
  center: Point
  outline?: () => Point[][]
}
interface Reaction {
  mood: Mood
  symbol?: SymbolName
  start: number
  duration: number
  intensity?: number
  variant?: number
  drowsiness?: number
  symbolAt?: number
}
export class Cast {
  marbles = new Marbles()
  colliders: Collider[] = []
  private struck = new Map<
    number,
    {
      mood: 'annoyed' | 'dizzy'
      start: number
      source: Point
      direction: Point
    }
  >()
  private displaced = new Map<number, { offset: number; time: number }>()
  private warned = new Map<
    number,
    { start: number; until: number; symbolStart: number }
  >()
  private leftHome = false
  advanceBalls(dt: number, l: Layout, time: number, p: number, still: boolean) {
    if (still) {
      this.marbles.clear()
      this.warned.clear()
      this.struck.clear()
      return
    }
    if (p >= 0.5 && !this.leftHome) {
      this.marbles.leave()
      this.warned.clear()
      this.struck.clear()
    }
    if (p < 0.5 && this.leftHome) this.marbles.clear()
    this.leftHome = p >= 0.5
    this.marbles.step(dt, l.w, l.h, l.marbleScale, this.colliders, {
      near: (id, _ball, first) => {
        const old = this.warned.get(id)
        this.warned.set(id, {
          start: old && old.until > time ? old.start : time,
          until: time + 0.6,
          symbolStart: first ? time : (old?.symbolStart ?? -Infinity)
        })
        if (this.sleepAt <= time) this.wake(time)
      },
      giveWay: (id, side) => {
        const prev = this.displaced.get(id)
        this.displaced.set(id, {
          offset: Math.max(-24, Math.min(24, (prev?.offset ?? 0) + side * 0.6)),
          time
        })
      },
      hit: (id, mood, b, direction) =>
        this.struck.set(id, { mood, start: time, source: b.source, direction })
    })
  }
  kick(id: number, time: number) {
    const r = this.struck.get(id)
    const age = r ? time - r.start : Infinity
    const k = r && age < 1.2 ? 42 * Math.sin(age * 18) * Math.exp(-age * 7) : 0
    const yielded = this.displaced.get(id)
    const offset = yielded
      ? yielded.offset * Math.exp(-8 * (time - yielded.time))
      : 0
    if (yielded && Math.abs(offset) < 0.05) this.displaced.delete(id)
    return {
      x: offset + k * (r?.direction.x ?? 0),
      y: k * (r?.direction.y ?? 0),
      turn: k * 0.004
    }
  }
  private marks = Array.from({ length: 15 }, () => new SymbolTrack())
  symbol(id: number, time: number) {
    const r = this.reaction(id, time)
    return this.marks[id].sample(
      r?.symbol,
      r?.symbolAt ?? r?.start ?? 0,
      time,
      !r?.symbol && this.joy(id, time)
    )
  }
  private entries = Array<number | undefined>(15)
  private lastPoseAt = Array(15).fill(0) as number[]
  private tracks = Array.from(
    { length: 15 },
    (_, id) =>
      new ExpressionTrack(id === 14 ? 'doll' : id === 13 ? 'eyes' : 'sprite')
  )
  private shifts = Array.from({ length: 15 }, () => new GazeShift())
  private heads = Array.from({ length: 15 }, () => pt())
  seedHome(l: Layout) {
    const pointer = l.plan.phone
      ? pt(l.w * 0.51, l.h * 0.557)
      : pt(l.w * 0.78, l.h * 0.367)
    l.roster.forEach((seat, id) => {
      const gaze = toward(pointer, seat, l.scale)
      this.shifts[id] = new GazeShift(gaze)
      this.heads[id] = gaze
    })
  }
  private mice: MouseInteraction[]
  private titleWander: LookingAbout[]
  private waking = new Map<
    number,
    { start: number; end: number; style: 'startled' | 'slow' | 'dazed' }
  >()
  constructor(seed = BigInt(Math.floor(Math.random() * 2 ** 52))) {
    const streams = new GazeRandom(seed)
    this.mice = Array.from(
      { length: 17 },
      () => new MouseInteraction(streams.next())
    )
    this.titleWander = [0, 1].map(
      () => new LookingAbout(new GazeRandom(streams.next()))
    )
  }
  private touchDeadlines = new Map<number, number>()
  private touchScope?: readonly number[]
  pointerFor(id: number) {
    return !this.touchScope || this.touchScope.includes(id)
      ? this.pointer
      : undefined
  }
  samplePointer(
    at: Point,
    time: number,
    l: Layout,
    p: number,
    dragging: boolean,
    touch = false,
    touchScope?: readonly number[]
  ) {
    if (!touch) this.touchDeadlines.clear()
    this.touchScope = touchScope
    this.pointer = at
    const eligible = new Set(
      this.hits
        .filter((h) =>
          p < 0.5
            ? Math.hypot(at.x - h.center.x, at.y - h.center.y) <= 260 * l.scale
            : h.id === (p < 1.5 ? 0 : p < 2.65 ? 13 : 14)
        )
        .map((h) => h.id)
    )
    this.mice.forEach((m, id) => {
      if (touchScope && id < 15 && !touchScope.includes(id)) return
      m.sample(at, time, dragging || touch, eligible.has(id), touch)
      if (touch) {
        m.holdTouch(Infinity)
        this.touchDeadlines.set(id, Infinity)
      }
    })
  }
  holdTouch(until: number) {
    for (const [id, deadline] of this.touchDeadlines) {
      if (deadline !== Infinity) continue
      this.mice[id].holdTouch(until)
      this.touchDeadlines.set(id, until)
    }
  }
  expireTouches(time: number) {
    for (const [id, deadline] of this.touchDeadlines) {
      if (time < deadline) continue
      this.mice[id].leave(true)
      this.touchDeadlines.delete(id)
      if (!this.touchDeadlines.size) this.pointer = undefined
    }
  }
  leavePointer() {
    this.touchScope = undefined
    this.touchDeadlines.clear()
    this.pointer = undefined
    this.mice.forEach((m) => m.leave())
  }
  titleGaze(index: number, center: Point, l: Layout, time: number) {
    if (this.hover && this.joy(0, time))
      return toward(this.hover, center, l.scale)
    const m = this.mice[15 + index]
    if (!m.hasInput) return this.titleWander[index].at(time)
    const pose = m.pose(time)
    return pose.absolute ? toward(pose.point, center, l.scale) : pose.point
  }
  private reactions = new Map<number, Reaction>()
  private memo = new Map<number, Point>()
  private wokeAt = -Infinity
  private joyStart = Infinity
  private joyEnd = -Infinity
  private heartsAt = -Infinity
  setJoy(at: Point | undefined, time: number, hold = 0) {
    if (at) {
      if (time > this.joyEnd + 0.12)
        this.joyStart = Math.max(
          time + (time >= this.sleepAt ? 0.18 : 0),
          this.wokeAt + 0.18
        )
      if (this.joyEnd !== Infinity && this.joyStart >= time)
        this.heartsAt = this.joyStart
      this.joyEnd = Infinity
      this.hover = at
    } else if (this.joyEnd === Infinity) this.joyEnd = time + hold
  }
  private joy(id: number, time: number) {
    const offset = ((id * 11) % 15) * 0.008
    return time >= this.joyStart + offset && time < this.joyEnd + offset
  }
  isAttending(id: number, time: number) {
    return (
      this.joy(id, time) ||
      this.mice[id].pose(time).kind !== 'idle' ||
      this.marbles.balls.length > 0
    )
  }
  buttonJoy(time: number) {
    return this.joy(0, time)
  }
  pointer?: Point
  hover?: Point
  ripple?: { at: Point; start: number }
  sleepAt = Infinity
  hits: Hit[] = []
  frame() {
    this.colliders = []
    this.memo.clear()
    this.hits = []
  }
  wake(time: number, isTap = false) {
    if (time >= this.sleepAt) {
      this.wokeAt = time
      this.mice.slice(0, 15).forEach((m, id) => {
        const slept = time - this.sleepAt - this.delay(id)
        if (slept < 0) return
        const depth = clamp(slept / 600)
        const style =
          depth === 1
            ? 'slow'
            : !isTap && m.responses.wakesDazed(m.spirit.level(time))
              ? 'dazed'
              : 'startled'
        const duration = isTap
          ? 0.15
          : Math.max(0.5 + 0.7 * depth, style === 'dazed' ? 0.8 : 0)
        this.waking.set(id, { start: time, end: time + duration, style })
      })
    }
    this.sleepAt = time + 60
  }
  private delay(id: number) {
    return ((id * 7) % 15) * 0.26
  }
  aim(
    id: number,
    center: Point,
    l: Layout,
    time: number,
    dt: number,
    fallback: Point
  ) {
    if (time >= this.joyEnd + 0.12) this.hover = undefined
    const cached = this.memo.get(id)
    if (cached) return cached
    const hit = this.struck.get(id)
    const target =
      (hit?.mood === 'annoyed' && time - hit.start < 2.2
        ? hit.source
        : undefined) ??
      this.hover ??
      this.marbles.nearest(center)
    const wake = this.wakingPose(id, time)
    const m = this.mice[id],
      pose = m.pose(time)
    const idle = m.hasInput
      ? pose.point
      : pt(fallback.x + pose.point.x, fallback.y + pose.point.y)
    const to = target
      ? toward(target, center, l.scale)
      : wake
        ? wake.point
        : pose.absolute
          ? toward(pose.point, center, l.scale)
          : idle
    const result = this.shifts[id].step(to, dt)
    this.memo.set(id, result)
    return result
  }
  head(id: number, look: Point, dt: number) {
    const settle = id === 14 ? 0.14 : id === 13 ? 0.08 : 0.05
    this.heads[id] = between(this.heads[id], look, -Math.expm1(-dt / settle))
    return this.heads[id]
  }
  private wakingPose(id: number, time: number) {
    const wake = this.waking.get(id)
    if (!wake || time >= wake.end) return
    const base = { start: wake.start, duration: wake.end - wake.start }
    const progress = (time - wake.start) / base.duration
    const rising = pt(0, 0.16 - 0.1 * clamp(progress / 0.5))
    if (wake.style === 'startled')
      return {
        ...base,
        mood: 'wide' as const,
        symbol: 'exclamation' as const,
        point: pt(0, -0.05)
      }
    if (wake.style === 'dazed')
      return {
        ...base,
        mood: 'relaxed' as const,
        symbol: 'question' as const,
        variant: 2,
        point: rising
      }
    if (progress < 0.5)
      return {
        ...base,
        mood: 'drowsy' as const,
        intensity: 0.8,
        drowsiness: 0.5,
        variant: 1,
        point: rising
      }
    return {
      ...base,
      mood: 'relaxed' as const,
      symbol: 'puff' as const,
      point: pt()
    }
  }
  reaction(id: number, time: number): Reaction | undefined {
    const r = this.reactions.get(id)
    const hit = this.struck.get(id)
    if (hit && time - hit.start < 2.2)
      return {
        mood: hit.mood,
        symbol: hit.mood === 'dizzy' ? 'stars' : 'steam',
        start: hit.start,
        duration: 2.2
      }
    if (this.joy(id, time)) {
      const press = this.heartsAt + ((id * 11) % 15) * 0.008
      const heart = time >= press && time < press + 1.4
      return {
        mood: 'squint',
        symbol: heart ? 'heart' : undefined,
        start: heart ? press : this.joyStart + ((id * 11) % 15) * 0.008,
        duration: Infinity
      }
    }
    const warning = this.warned.get(id)
    if (warning && time < warning.until)
      return {
        mood: 'wide',
        symbol: time - warning.symbolStart < 1.2 ? 'exclamation' : undefined,
        start: warning.start,
        symbolAt: warning.symbolStart,
        duration: warning.until - warning.start
      }
    if (r && time >= r.start && time < r.start + r.duration) return r
    const waking = this.wakingPose(id, time)
    if (waking) return waking
    const input = this.mice[id].pose(time)
    if (
      input.mood !== 'relaxed' ||
      input.symbol ||
      input.kind === 'reaction' ||
      input.kind === 'ignoring'
    )
      return { ...input, duration: Infinity }
    const start = this.sleepAt + this.delay(id)
    if (time >= start)
      return { mood: 'sleeping', symbol: 'snores', start, duration: Infinity }
    if (this.sleepAt >= 60 && Number.isFinite(start)) {
      if (time >= start - 3)
        return { mood: 'drowsy', symbol: 'puff', start: start - 3, duration: 3 }
      if (time >= start - 16 && time < start - 13)
        return { mood: 'bored', symbol: 'dots', start: start - 16, duration: 3 }
    }
  }
  expression(id: number, time: number, still: boolean): Expression {
    const r = this.reaction(id, time)
    const track = this.tracks[id]
    const entryChanged = this.entries[id] !== r?.start
    track.update(
      r?.mood ?? 'relaxed',
      entryChanged ? Math.max(this.lastPoseAt[id], r?.start ?? time) : time,
      r?.variant,
      r?.intensity,
      r?.drowsiness
    )
    this.entries[id] = r?.start
    this.lastPoseAt[id] = time
    return track.sample(
      time,
      still,
      blinkClosed(this.shifts[id].blinkAge),
      id < 13 ? id * 0.37 : 0
    )
  }
  private react(
    id: number,
    start: number,
    mood: Mood,
    duration: number,
    symbol?: SymbolName
  ) {
    this.reactions.set(id, { mood, start, duration, symbol })
  }
  backgroundNeighbors(at: Point, l: Layout) {
    const phone = l.plan.phone
    const radius = 260 * (phone ? l.marbleScale : l.scale)
    const ranked = this.hits
      .flatMap(({ id, outline }) =>
        outline ? [{ id, d: boundary(at, outline()).distance }] : []
      )
      .sort((a, b) => a.d - b.d || a.id - b.id)
    return ranked
      .slice(0, phone ? 4 : 5)
      .filter(({ d }, rank) => rank < 2 || d <= radius)
      .map(({ id }) => id)
  }
  private respond(id: number, at: Point, time: number, body: boolean) {
    const wake = this.waking.get(id)
    if (wake && time < wake.end) wake.end = Math.min(wake.end, time + 0.15)
    return this.mice[id].click(at, time, body)
  }
  background(at: Point, time: number, l: Layout, p: number, touch = false) {
    if (time >= this.sleepAt) this.wake(time, true)
    this.ripple = { at, start: time }
    const home = p < 0.5
    const ids = home
      ? this.backgroundNeighbors(at, l)
      : [...new Set(this.hits.map((h) => h.id))]
    if (touch && home) this.samplePointer(at, time, l, p, false, true, ids)
    const taps = ids.flatMap((id) => this.respond(id, at, time, false) ?? [])
    if (home && taps.length > 1) {
      const starts = taps.map((tap) => tap.start)
      const latest = Math.max(...starts),
        earliest = Math.min(...starts)
      for (let i = 1; i < taps.length - 1; i++)
        taps[i].start = mix(latest, earliest + 0.12, i / (taps.length - 1))
      taps[taps.length - 1].start += 0.12
    }
    this.lookTitleAt(at, time)
  }
  activate(id: number, at: Point, time: number, scale = 1) {
    if (time >= this.sleepAt) this.wake(time, true)
    const actors = new Map(this.hits.map((h) => [h.id, h.center]))
    if (!actors.has(id)) actors.set(id, at)
    const origin = actors.get(id)!
    for (const [actor, center] of actors) {
      if (
        actor !== id &&
        Math.hypot(center.x - origin.x, center.y - origin.y) > 420 * scale
      )
        this.mice[actor].glance(at, time)
      else this.respond(actor, at, time, actor === id)
    }
    this.lookTitleAt(at, time)
  }
  private lookTitleAt(at: Point, time: number) {
    for (const m of this.mice.slice(15)) m.sample(at, time, true, false)
  }
  letter(at: Point, time: number, p: number) {
    if (p > 0.5) return
    const nearest = this.hits
      .map((h) => ({
        id: h.id,
        d: Math.hypot(h.center.x - at.x, h.center.y - at.y)
      }))
      .sort((a, b) => a.d - b.d)
    for (const h of nearest.slice(0, 2))
      this.react(h.id, time, 'wide', 0.9, 'exclamation')
  }
  cheer(time: number) {
    time = Math.max(time, this.wokeAt + 0.18)
    this.heartsAt = time
    for (let i = 0; i < 15; i++)
      this.react(i, time + ((i * 11) % 15) * 0.008, 'squint', 0.9, 'heart')
  }
  hit(ctx: CanvasRenderingContext2D, at: Point) {
    ctx.save()
    ctx.setTransform(1, 0, 0, 1, 0, 0)
    let found: Hit | undefined
    for (let i = this.hits.length - 1; i >= 0; i--)
      if (ctx.isPointInPath(this.hits[i].path, at.x, at.y)) {
        found = this.hits[i]
        break
      }
    ctx.restore()
    return found
  }
  ring(
    ctx: CanvasRenderingContext2D,
    time: number,
    ink: string,
    scale: number,
    still: boolean
  ) {
    if (!this.ripple) return
    const u = clamp((time - this.ripple.start) / 0.7)
    if (u >= 1) {
      this.ripple = undefined
      return
    }
    ctx.save()
    ctx.globalAlpha *= 0.24 * (1 - u)
    ctx.strokeStyle = ink
    ctx.lineWidth = 1.6
    ctx.beginPath()
    ctx.arc(
      this.ripple.at.x,
      this.ripple.at.y,
      (still ? 20 : 8 + 48 * smooth(u)) * Math.max(0.65, scale),
      0,
      2 * Math.PI
    )
    ctx.stroke()
    ctx.restore()
  }
}
