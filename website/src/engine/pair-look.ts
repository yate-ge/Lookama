import { between, clamp, pt, tau, type Point } from './math'
import { blinkClosed, type Mood } from './motion'
const distance = (a: Point, b: Point) => Math.hypot(a.x - b.x, a.y - b.y)
const chance = (t: number) => {
  const v = Math.sin(t * 12.9898) * 43758.5453
  return v - Math.floor(v)
}
const out = (u: number) => 1 - (1 - clamp(u)) ** 3
const inOut = (u: number) => (u < 0.5 ? 4 * u ** 3 : 1 - (-2 * u + 2) ** 3 / 2)
export class PairLook {
  private headFrom = pt()
  private headTo = pt()
  private headAt = -10
  private eyeFrom = pt()
  private eyeTo = pt()
  private eyeAt = -10
  private movedFrom = pt()
  private movedAt = -10
  private followedAt = -10
  private changedAt = -10
  private mood: Mood = 'relaxed'
  private fast = false
  private forced: number[] = []
  private head(t: number, still: boolean) {
    return between(
      this.headFrom,
      this.headTo,
      still ? 1 : 1 - (1 - clamp((t - this.headAt) / 0.24)) ** 5
    )
  }
  private eyes(t: number, still: boolean) {
    const age = t - this.eyeAt
    const u = this.fast
      ? still
        ? 1
        : age < 0.07
          ? 1.08 * out(age / 0.07)
          : age < 0.12
            ? 1.08 - 0.08 * inOut((age - 0.07) / 0.05)
            : 1
      : out(age / 0.12)
    return between(this.eyeFrom, this.eyeTo, u)
  }
  update(requested: Point, m: Mood, t: number, still: boolean, stretch = 1) {
    if (m !== this.mood) {
      this.mood = m
      this.changedAt = t
    }
    const head = pt(clamp(requested.x, -1, 1), clamp(requested.y, -1, 1))
    if (distance(head, this.headTo) > 0) {
      this.headFrom = this.head(t, still)
      this.headTo = head
      this.headAt = t
    }
    const length = Math.max(1, Math.hypot(head.x, head.y)),
      to = pt(head.x / length, head.y / length)
    if (distance(to, this.eyeTo) > 0) {
      this.eyeFrom = this.eyes(t, still)
      const jump = distance(to, this.eyeFrom)
      if (distance(to, this.movedFrom) > 0.05) {
        if (t - this.movedAt < 0.5) this.followedAt = t
        this.movedAt = t
        this.movedFrom = to
      }
      this.fast = jump > 1 / 3
      if (jump > 1 && chance(t) < 0.3) this.forced.push(t + 0.12)
      this.eyeTo = to
      this.eyeAt = t
    }
    let look = this.eyes(t, still)
    const quiet = Math.max(this.movedAt, this.changedAt),
      phase = t - quiet - 6
    if (
      !still &&
      m === 'relaxed' &&
      phase >= 0 &&
      phase < 1.2 &&
      (this.changedAt >= this.movedAt || this.followedAt === this.movedAt)
    ) {
      const first =
        Math.hypot(this.movedFrom.x, this.movedFrom.y) > 0.05
          ? Math.atan2(this.movedFrom.y, this.movedFrom.x)
          : tau * chance(quiet)
      const a =
        first + (chance(quiet + 1) < 0.5 ? 1 : -1) * tau * Math.min(1, phase)
      look = between(
        look,
        pt(Math.cos(a), Math.sin(a)),
        phase < 1 ? Math.min(1, phase / 0.15) : 1 - out((phase - 1) / 0.2)
      )
    }
    this.forced = this.forced.filter((at) => t - at <= 2)
    return {
      look,
      head: this.head(t, still),
      blink: this.forced.reduce(
        (n, at) => Math.max(n, blinkClosed((t - at) / stretch)),
        0
      )
    }
  }
}
