import { pt, between, type Point } from '../website/src/engine/math'
export type Face = { x: number; y: number; size: number }
export class Attention {
  private since = 0
  private seen = -Infinity
  private movement = -Infinity
  private next = 0
  private lookUntil = 0
  private watching = true
  private target?: Face
  private anchor = pt()
  private aside = pt()
  private point = pt()
  constructor(private random = Math.random) {}
  private range(a: number, b: number) {
    return a + this.random() * (b - a)
  }
  observe(faces: Face[], t: number) {
    if (!faces.length) return
    const largest = faces.reduce((a, b) => (a.size >= b.size ? a : b))
    const old = this.target
    let f = largest
    if (old && t - this.seen < 1.15) {
      const d = (a: Face) => Math.hypot(a.x - old.x, a.y - old.y)
      const closest = faces.reduce((a, b) => (d(a) < d(b) ? a : b))
      if (d(closest) < 0.22 && closest.size * 1.3 >= largest.size) f = closest
    }
    const next = pt(f.x * 2 - 1, f.y * 2 - 1)
    const fresh = !old || t - this.seen > 1.15 || Math.hypot(old.x - f.x, old.y - f.y) > 0.3
    if (fresh) {
      this.since = t
      this.watching = true
      this.next = t + this.range(2, 5)
      this.point = next
      this.anchor = next
      this.movement = t
      this.lookUntil = 0
    } else {
      this.point = between(this.point, next, 0.4)
      if (Math.hypot(this.anchor.x - next.x, this.anchor.y - next.y) > Math.max(0.06, f.size)) {
        this.movement = t
        this.anchor = next
        if (!this.watching) {
          this.watching = true
          this.next = t + this.range(2, 5)
        }
      }
    }
    this.target = f
    this.seen = t
  }
  get lastMovement() {
    return this.movement
  }
  gaze(t: number, lastPointer: number) {
    if (!this.target || t - this.seen > 1.15 || t - this.since < 0.3 || t - lastPointer < 1) return
    if (t - Math.max(this.movement, lastPointer) > 10) {
      if (!this.lookUntil) {
        this.next = t + this.range(20, 60)
        this.lookUntil = t
      }
      if (t >= this.next) {
        this.lookUntil = t + this.range(1, 2)
        this.next = t + this.range(20, 60)
      }
      return t < this.lookUntil ? this.point : undefined
    }
    if (this.lookUntil) {
      this.watching = true
      this.next = t + this.range(2, 5)
      this.lookUntil = 0
    }
    if (t >= this.next) {
      this.watching = !this.watching
      if (!this.watching) {
        const angle = this.random() * Math.PI * 2,
          r = this.range(0.3, 0.45)
        this.aside = pt(Math.cos(angle) * r, Math.sin(angle) * r)
      }
      this.next = t + (this.watching ? this.range(2, 5) : this.range(0.7, 1.8))
    }
    return this.watching ? this.point : this.aside
  }
}
