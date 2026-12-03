import { clamp, color, pt, tau, type Point } from '../engine/math'
import { sprites } from './roster'

const palette = sprites.map((s) => [s.body, color(s.body, '#000000', 0.18)])
type Kind = 'ribbon' | 'strip' | 'square'
interface Piece {
  source: Point
  angle: number
  mobile: boolean
  speed: number
  size: number
  age: number
  life: number
  spin: number
  phase: number
  paint: string[]
  kind: Kind
  fadeAt: number
  fadeTime: number
  next?: Piece
}
export class Confetti {
  pieces: Piece[] = []
  constructor(private random = Math.random) {}
  burst(source: Point, angle: number, size: number, mobile: boolean) {
    const count =
      (mobile ? 10 : 16) + Math.floor(this.random() * (mobile ? 3 : 5))
    for (let i = 0; i < count; i++) {
      const piece: Piece = {
        source: { ...source },
        angle: angle + ((this.random() * 2 - 1) * 55 * Math.PI) / 180,
        mobile,
        speed: (350 + 450 * this.random()) * size,
        size,
        age: 0,
        life: 1.1 + 0.6 * this.random(),
        spin: 5 + 6 * this.random(),
        phase: this.random() * tau,
        paint: palette[Math.floor(this.random() * palette.length)],
        kind: i < 2 ? 'ribbon' : i % 6 === 2 ? 'square' : 'strip',
        fadeAt: Infinity,
        fadeTime: 0.4
      }
      if (this.pieces.length < 200) this.pieces.push(piece)
      else {
        const oldest = this.pieces.shift()!
        oldest.next = piece
        if (!Number.isFinite(oldest.fadeAt)) {
          oldest.fadeAt = oldest.age
          oldest.fadeTime = 0.08
        }
        this.pieces.push(oldest)
      }
    }
  }
  leave() {
    for (const p of this.pieces) {
      p.next = undefined
      if (!Number.isFinite(p.fadeAt)) {
        p.fadeAt = p.age
        p.fadeTime = 0.35
      }
    }
  }
  step(dt: number) {
    for (let i = this.pieces.length - 1; i >= 0; i--) {
      const p = this.pieces[i]
      p.age += dt
      if (p.next) p.next.age += dt
      if (p.age + 1e-10 >= Math.min(p.life, p.fadeAt + p.fadeTime)) {
        if (p.next) this.pieces[i] = p.next
        else this.pieces.splice(i, 1)
      }
    }
  }
  position(p: Piece) {
    const flight = -Math.expm1(-2.5 * p.age) / 2.5,
      fall = ((p.age - flight) * 700 * p.size) / 2.5
    return pt(
      p.source.x +
        Math.cos(p.angle) * p.speed * flight +
        9 *
          p.size *
          (1 - Math.exp(-4 * p.age)) *
          (Math.sin(p.phase + 6 * p.age) - Math.sin(p.phase)),
      p.source.y + Math.sin(p.angle) * p.speed * flight + fall
    )
  }
  draw(ctx: CanvasRenderingContext2D, alpha: number) {
    for (const p of this.pieces) {
      const at = this.position(p),
        flip = Math.cos(p.phase + p.spin * p.age)
      ctx.save()
      ctx.translate(at.x, at.y)
      ctx.rotate(p.angle + Math.sin(p.phase + p.age * 3) * 0.9 + p.age)
      const size = p.mobile ? Math.max(5 / 7, p.size) : p.size
      ctx.scale(size * Math.max(0.08, Math.abs(flip)), size)
      ctx.globalAlpha *=
        alpha *
        clamp((p.life - p.age) / 0.4) *
        (1 - clamp((p.age - p.fadeAt) / p.fadeTime))
      ctx.fillStyle = ctx.strokeStyle = p.paint[flip < 0 ? 1 : 0]
      ctx.beginPath()
      if (p.kind === 'ribbon') {
        ctx.moveTo(0, -17)
        ctx.bezierCurveTo(13, -14, -13, 0, 0, 3)
        ctx.bezierCurveTo(12, 7, -10, 11, 1, 18)
        ctx.lineWidth = 3.5
        ctx.lineCap = 'round'
        ctx.stroke()
      } else {
        const [w, h] = p.kind === 'square' ? [9, 9] : [7, 22]
        ctx.roundRect(-w / 2, -h / 2, w, h, 2)
        ctx.fill()
      }
      ctx.restore()
    }
  }
}
