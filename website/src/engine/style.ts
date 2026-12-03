import type { Sprite, SpriteFrame } from './sprite'
import { paintMaterial } from './material'
import { bounds } from './lighting'
export function paintBody(
  ctx: CanvasRenderingContext2D,
  s: Sprite,
  f: SpriteFrame
) {
  ctx.fillStyle = s.body
  if (!s.style) {
    ctx.fill(f.body)
    return
  }
  ctx.save()
  ctx.clip(f.body)
  const box = bounds(s.shape, f.bodyFrame)
  if (s.style === 'line') {
    ctx.strokeStyle = s.body
    ctx.lineWidth = 2 * Math.max(2, box.w / 30)
    ctx.stroke(f.body)
  } else
    paintMaterial(
      ctx,
      s.shape,
      s.style,
      s.body,
      f.bodyFrame,
      box,
      f.turn.x,
      f.turn.y
    )
  ctx.restore()
}
