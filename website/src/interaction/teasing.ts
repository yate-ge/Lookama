import { clamp, pt } from '../engine/math'
import { GazeRandom } from './random'

export type Phase =
  | 'calm'
  | 'eager'
  | 'wild'
  | 'behind'
  | 'dizzy'
  | 'bored'
  | 'angry'
  | 'ignoring'
  | 'peeking'
export class Teasing {
  phase: Phase = 'calm'
  aside = pt(0.28, 0.15)
  since: number
  private until = 0
  private jitter = 1
  private nextPeek = -Infinity
  private poked = 0
  private shaken = 0
  private tiredOfPoking = 0
  private tiredOfShaking = 0
  constructor(
    private random: GazeRandom,
    private time = 0
  ) {
    this.since = time
  }
  get annoyance() {
    return clamp((this.tiredOfPoking - 1) / 1.6)
  }
  excitement(now: number) {
    const stimulus =
      (this.poked + this.shaken) * Math.exp(-Math.max(0, now - this.time))
    if (this.phase === 'eager') return 0.3 + 0.2 * clamp((stimulus - 0.8) / 1.2)
    if (this.phase === 'wild') return 0.7 + 0.1 * clamp((stimulus - 2) / 1.8)
    return 0
  }
  add(way: 'poke' | 'shake', now: number) {
    this.advance(now)
    if (way === 'poke') this.poked += 1
    else this.shaken += 1.3
    this.settle()
  }
  advance(now: number) {
    while (now > this.time) {
      const quiet =
        this.phase === 'calm' &&
        this.poked + this.shaken < 0.8 * 0.88 &&
        this.tiredOfPoking < 1.5 * 0.88 &&
        this.tiredOfShaking < 2.4 * 0.88
      const dt = quiet ? now - this.time : Math.min(0.01, now - this.time)
      const decay = Math.exp(-dt),
        rest = Math.exp(-dt / 12)
      this.poked *= decay
      this.shaken *= decay
      const total = this.poked + this.shaken
      const growth = quiet ? 0 : Math.max(0, total - 0.8) * 0.2 * dt
      this.tiredOfPoking =
        this.tiredOfPoking * rest + (total ? (growth * this.poked) / total : 0)
      this.tiredOfShaking =
        this.tiredOfShaking * rest +
        (total ? (growth * this.shaken) / total : 0)
      this.time += dt
      if (!quiet) this.settle()
    }
  }
  private enter(next: Phase) {
    this.phase = next
    this.since = this.time
    this.jitter = this.random.uniform(0.88, 1.12)
  }
  private settle() {
    const phase = this.phase,
      k = this.jitter,
      stayed = this.time - this.since,
      stimulus = this.poked + this.shaken
    switch (phase) {
      case 'dizzy':
        if (this.time >= this.until) {
          this.tiredOfShaking = this.shaken = 0
          this.enter('calm')
        }
        return
      case 'angry':
        if (this.time >= this.until) this.enter('ignoring')
        return
      case 'ignoring':
        if (this.tiredOfPoking < k) this.enter('calm')
        else if (this.tiredOfPoking <= 1.3 * k && this.time >= this.nextPeek) {
          this.enter('peeking')
          this.until = this.time + this.random.uniform(0.25, 0.45)
        }
        return
      case 'peeking':
        if (this.time >= this.until) {
          this.nextPeek = this.time + this.random.uniform(2, 4)
          this.enter(this.tiredOfPoking < 1 ? 'calm' : 'ignoring')
        }
        return
      case 'bored':
        if (this.tiredOfPoking >= 2.6 * k) {
          this.enter('angry')
          this.until = this.time + this.random.uniform(0.9, 1.4)
          const side = this.random.unit() < 0.5 ? -1 : 1
          this.aside = pt(
            side * this.random.uniform(0.22, 0.36),
            this.random.uniform(0.12, 0.2)
          )
          this.nextPeek = -Infinity
        } else if (this.tiredOfPoking < k && stayed >= 0.8) this.enter('calm')
        return
    }
    if (
      (phase === 'eager' && stayed < 0.6) ||
      (phase === 'wild' && stayed < 1)
    ) {
      if (stayed >= 0.5 && phase === 'eager' && stimulus < 0.5 * k)
        this.enter('calm')
      if (stayed >= 0.5 && phase === 'wild' && stimulus < 1.6 * k)
        this.enter('eager')
      return
    }
    if (phase === 'wild' && stimulus >= 3.8 * k && this.shaken > this.poked) {
      this.enter('behind')
      return
    }
    if (phase === 'behind' && stayed < 0.6) {
      if (stimulus < 2.8 * k && stayed >= 0.5) this.enter('wild')
      return
    }
    if (this.tiredOfShaking >= 2.4 * k) {
      this.enter('dizzy')
      this.until = this.time + this.random.uniform(1.5, 2.1)
    } else if (this.tiredOfPoking >= 1.5 * k) this.enter('bored')
    else if (phase === 'calm' && stimulus >= 0.8 * k) this.enter('eager')
    else if (phase === 'eager') {
      if (stimulus >= 2 * k) this.enter('wild')
      else if (stimulus < 0.5 * k && stayed >= 0.5) this.enter('calm')
    } else if (phase === 'wild' && stimulus < 1.6 * k && stayed >= 0.5)
      this.enter('eager')
    else if (phase === 'behind' && stimulus < 2.8 * k && stayed >= 0.5)
      this.enter('wild')
  }
}
