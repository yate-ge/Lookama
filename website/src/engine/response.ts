import type { Mood } from './motion'
import { smooth } from './math'
type Timing = readonly [attack: number, hold: number, release: number]
function envelope(t: number, from: number, [attack, hold, release]: Timing) {
  if (!Number.isFinite(t) || t < 0) return 0
  const up = (1 - from) * attack
  return t < up
    ? from + (1 - from) * smooth(t / Math.max(up, 0.000001))
    : 1 - smooth((t - up - hold) / release)
}
export class ExpressionResponse {
  private rises: number[] = []
  private mood: Mood = 'relaxed'
  private intensity = 1
  note(next: Mood, intensity: number, t: number) {
    if (next !== this.mood) this.rises = []
    else if (
      intensity - this.intensity >= 0.15 &&
      t > (this.rises.at(-1) ?? -Infinity)
    ) {
      this.rises.push(t)
      if (this.rises.length > 12) this.rises.shift()
    }
    this.mood = next
    this.intensity = intensity
  }
  private answer(now: number, timing: Timing) {
    let from = 0,
      at = -Infinity,
      began = -Infinity
    for (const rise of this.rises) {
      if (rise > now) break
      from = envelope(rise - at, from, timing)
      if (from <= 0) began = rise
      at = rise
    }
    return { level: envelope(now - at, from, timing), began }
  }
  sample(now: number) {
    const shake = this.answer(now, [0.05, 0.1, 0.2])
    return {
      blink:
        this.mood === 'bored' ? this.answer(now, [0.45, 0.1, 0.45]).level : 0,
      tremor:
        this.mood === 'annoyed' && shake.level > 0
          ? Math.sin(((now - shake.began) / 0.35) * Math.PI * 4) * shake.level
          : 0,
      swayBoost:
        this.mood === 'dizzy'
          ? 1 + 0.6 * this.answer(now, [0.15, 0.15, 0.3]).level
          : 1
    }
  }
}
