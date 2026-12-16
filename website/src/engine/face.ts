import { paintAccessory } from './accessories'
import { color, transform } from './math'
import { drawEye } from './eyes'
import type { Sprite, SpriteFrame, Mouth } from './sprite'
import type { Expression } from './motion'
import { paintBody } from './style'
const mouths: Record<Mouth, string> = {
  smile: 'M-16.5 -3.3 C-9.9 10.23 9.9 10.23 16.5 -3.3',
  cat: 'M-16.5 -1.98 C-14.85 9.24 -1.65 9.24 0 -1.65 C1.65 9.24 14.85 9.24 16.5 -1.98',
  open: 'M-13.2 -4.95 H13.2 Q16.5 -4.95 16.5 -1.65 C16.5 5.28 9.57 11.22 0 11.22 C-9.57 11.22 -16.5 5.28 -16.5 -1.65 Q-16.5 -4.95 -13.2 -4.95Z',
  round: 'M5.94 1.65 A5.94 7.59 0 1 1 -5.94 1.65 A5.94 7.59 0 1 1 5.94 1.65Z',
  line: 'M-9.3 0H9.3'
}
export function paintSprite(
  ctx: CanvasRenderingContext2D,
  s: Sprite,
  f: SpriteFrame,
  e: Expression,
  mouthAlpha = 1,
  withEyes = true
) {
  paintBody(ctx, s, f)
  if (s.neck) paintAccessory(ctx, {...s, accessory:s.neck}, {...f})
  else if (s.accessory === 'bowTie') paintAccessory(ctx, s, f)
  ctx.save()
  ctx.clip(f.body)
  if (withEyes) for (const eye of f.eyes) drawEye(ctx, eye, s.eye, '#0A0A0C')
  if (s.mouth && mouthAlpha > 0) {
    let mouth = s.mouth
    if (e.mood !== 'relaxed') {
      if (e.mood === 'wide') mouth = 'round'
      if (e.mood === 'squint') mouth = 'open'
      if (e.mood === 'sleeping' || e.mood === 'drowsy') mouth = 'line'
    }
    const rgb = [1, 3, 5].map((i) => parseInt(s.body.slice(i, i + 2), 16))
    const ground =
      rgb[0] * 0.2126 + rgb[1] * 0.7152 + rgb[2] * 0.0722 > 102
        ? '#000000'
        : '#ffffff'
    ctx.fillStyle = ctx.strokeStyle =
      s.style === 'line' ? s.body : color(s.body, ground, 0.72)
    ctx.globalAlpha *= mouthAlpha
    transform(ctx, f.faceFrame)
    ctx.translate(0, 38)
    const p = new Path2D(mouths[mouth])
    ctx.lineWidth = s.style === 'line' ? 4 : 4.5
    ctx.lineCap = 'round'
    ctx.lineJoin = 'round'
    if ((mouth === 'round' || mouth === 'open') && s.style === 'line') {
      ctx.lineWidth *= 0.8
      ctx.stroke(p)
    } else if (mouth === 'round' || mouth === 'open') ctx.fill(p)
    else ctx.stroke(p)
  }
  ctx.restore()
  if (s.accessory && s.accessory !== 'bowTie') paintAccessory(ctx, s, f)
}
