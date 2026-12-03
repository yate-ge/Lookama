import { clamp } from '../engine/math'
import type { SymbolName } from '../engine/symbols'
import { GazeRandom } from './random'

type Trigger = 'tapBeside' | 'tapOnBody'
interface Response {
  variant: number
  intensity: number
  weight: number
  lively: number
  symbol?: SymbolName
}
const options: Record<Trigger, Response[]> = {
  tapOnBody: [
    { variant: 0, intensity: 0.7, weight: 5, lively: 1 },
    { variant: 1, intensity: 0.7, weight: 3, lively: -1, symbol: 'heart' },
    { variant: 2, intensity: 0.7, weight: 2, lively: 0, symbol: 'exclamation' }
  ],
  tapBeside: [
    { variant: 1, intensity: 0.4, weight: 6, lively: -1 },
    { variant: 2, intensity: 0.4, weight: 4, lively: 1, symbol: 'question' }
  ]
}

export class Responses {
  liveliness = 0.5
  private last = new Map<Trigger, { index: number; run: number }>()
  constructor(private random: GazeRandom) {}
  get delay() {
    return 0.15 + (0.05 - 0.15) * this.liveliness
  }
  draw(trigger: Trigger) {
    const choices = options[trigger],
      previous = this.last.get(trigger)
    const lean = 0.8 * (this.liveliness - 0.5) * 2
    const weights = choices.map((r, i) =>
      previous?.index === i && previous.run >= 2
        ? 0
        : r.weight * Math.max(0.05, 1 + (lean * r.lively) / 2)
    )
    let pick = this.random.unit() * weights.reduce((a, b) => a + b, 0),
      index = 0
    for (let i = 0; i < weights.length; i++) {
      if (!weights[i]) continue
      index = i
      if (pick < weights[i]) break
      pick -= weights[i]
    }
    this.last.set(trigger, {
      index,
      run: previous?.index === index ? previous.run + 1 : 1
    })
    const r = choices[index]
    return {
      ...r,
      intensity: Math.min(
        1,
        r.intensity *
          (0.75 + 0.5 * this.liveliness) *
          this.random.uniform(0.85, 1.15)
      )
    }
  }
  wakesDazed(spirit: number) {
    return this.random.unit() < (1 - 0.8 * (spirit - 0.5)) / 3
  }
}
export class Spirit {
  private value = 0.5
  private strong = -Infinity
  private weak = -Infinity
  constructor(private time = 0) {}
  level(now: number) {
    return (
      0.4 + (this.value - 0.4) * Math.exp(-Math.max(0, now - this.time) / 900)
    )
  }
  note(strong: boolean, now: number) {
    if (now - (strong ? this.strong : this.weak) < (strong ? 0.5 : 10)) return
    if (strong) this.strong = now
    else this.weak = now
    this.value = Math.min(1, this.level(now) + (strong ? 0.04 : 0.01))
    this.time = now
  }
  effective(now: number, drowsiness: number) {
    return this.level(now) * (1 - clamp(drowsiness))
  }
}
