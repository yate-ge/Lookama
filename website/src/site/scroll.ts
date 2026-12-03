import { clamp, mix, smooth } from '../engine/math'
export const filterProgress = (p: number, target: number, dt: number) =>
  mix(p, target, -Math.expm1(-dt / 0.085))
interface Trip {
  from: number
  to: number
  start: number
  duration: number
  auto: boolean
}
export class Pages {
  height = 1
  p = 0
  private trip?: Trip
  private tour = true
  private next = 7
  ended = false
  constructor(
    private root: HTMLElement,
    private reduced: () => boolean
  ) {
    this.measure()
    const hash = Number(location.hash.slice(1))
    if (hash >= 1 && hash <= 4) {
      this.p = hash - 1
      this.jump(this.p)
      this.tour = false
    } else this.p = this.raw
    if (reduced() || this.p > 0.01) this.tour = false
  }
  get raw() {
    return clamp(scrollY / this.height, 0, 3)
  }
  measure() {
    this.height =
      document.querySelector('section')!.getBoundingClientRect().height ||
      innerHeight
  }
  resize() {
    const old = this.height
    this.measure()
    if (Math.abs(old - this.height) > 0.1) {
      this.jump(this.trip ? this.p : Math.round(this.p))
      this.p = this.raw
    }
  }
  private jump(to: number) {
    window.scrollTo({ top: to * this.height, behavior: 'instant' })
  }
  cancel() {
    this.tour = false
    if (this.trip) {
      this.trip = undefined
      this.root.classList.remove('driving')
    }
  }
  go(to: number, time: number, duration = 0.55, auto = false) {
    if (!auto) this.cancel()
    this.root.classList.add('driving')
    this.trip = {
      from: this.raw,
      to: clamp(to, 0, 3),
      start: time,
      duration: this.reduced() ? 0.32 : duration,
      auto
    }
  }
  get destination() {
    return this.trip?.to ?? Math.round(this.raw)
  }
  step(time: number, dt: number) {
    if (this.reduced() && this.tour) this.cancel()
    if (this.tour && !this.trip && time >= this.next) {
      const page = Math.round(this.raw)
      this.go(page === 3 ? 0 : page + 1, time, page === 3 ? 2.4 : 1.6, true)
    }
    const trip = this.trip
    if (trip) {
      const u = clamp((time - trip.start) / trip.duration)
      this.jump(mix(trip.from, trip.to, smooth(u)))
      if (u === 1) {
        this.trip = undefined
        this.root.classList.remove('driving')
        this.next = time + 7
        if (trip.auto && trip.to === 0) {
          this.tour = false
          this.ended = true
        }
      }
    }
    const target = this.raw
    this.p = filterProgress(this.p, target, dt)
    if (Math.abs(this.p - target) < 0.00005) this.p = target
    return this.p
  }
}
