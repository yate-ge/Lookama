import { pairLayout } from '../engine/two-eyes'
import type { Layout } from './layout'
export const DONUT = '#F04167',
  PUPIL = 0.3
const stops = [
  [0, 1],
  [0.42, 0.72],
  [0.66, 0.34],
  [0.86, 0.09],
  [1, 0]
]
export function pairGlow(
  ctx: CanvasRenderingContext2D,
  l: Layout,
  shown: number
) {
  if (shown <= 0.001) return
  const { x, y, a } = l.pair
  const zoom = a / pairLayout(l.w, l.h, 1, 0).a
  const glow = ctx.createRadialGradient(
    x,
    y,
    0,
    x,
    y,
    Math.min(l.w, l.h) * 0.3 * zoom * 1.3 * 1.4
  )
  for (const [at, alpha] of stops)
    glow.addColorStop(at, `rgba(240,65,103,${alpha * 0.35 * 0.45 * shown})`)
  ctx.save()
  ctx.fillStyle = glow
  ctx.fillRect(0, 0, l.w, l.h)
  ctx.restore()
}
