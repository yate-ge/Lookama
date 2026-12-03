import { mix, phase } from '../engine/math'
import type { Layout } from './layout'

export class ResizeRoster {
  private from?: Layout
  private at = 0
  private end = 0
  private contactFrom = 1
  constructor(private target: Layout) {}
  resize(next: Layout, time: number) {
    const old = this.sample(time)
    const switching = this.target.plan.phone !== next.plan.phone
    if (!this.from || switching) this.end = time + (switching ? 0.3 : 0.16)
    this.from = old
    this.target = next
    this.contactFrom = switching ? 0 : old.contactStrength
    this.at = time
  }
  sample(time: number): Layout {
    const a = this.from,
      b = this.target
    if (!a || time >= this.end) {
      this.from = undefined
      return b
    }
    const u = phase(time, this.at, this.end)
    return {
      ...b,
      roster: b.roster.map((s, i) => ({
        x: mix((a.roster[i].x * b.w) / a.w, s.x, u),
        y: mix((a.roster[i].y * b.h) / a.h, s.y, u),
        d: mix(a.roster[i].d * Math.min(b.w / a.w, b.h / a.h), s.d, u)
      })),
      opacity: b.roster.map((s, i) =>
        mix(a.opacity?.[i] ?? +!!a.roster[i].d, +!!s.d, u)
      ),
      contactStrength: mix(this.contactFrom, 1, u)
    }
  }
}
