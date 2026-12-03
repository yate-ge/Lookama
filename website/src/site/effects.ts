import { markSeat, pickSeat } from '../engine/symbol-seat'
import { drawSymbol, type SymbolName } from '../engine/symbols'
import { visibleEyeWidth, type Eye } from '../engine/eyes'
import type { bust } from '../engine/bust'
import { bounds } from '../engine/lighting'
import type { Sprite, SpriteFrame } from '../engine/sprite'
import { apply } from '../engine/math'
export function eyesSymbol(
  ctx: CanvasRenderingContext2D,
  eyes: Eye[],
  name: SymbolName,
  age: number,
  w: number,
  h: number,
  still = false,
  level = name === 'puff' ? 0.6 : 1,
  clearOf?: { x: number; y: number; w: number; h: number },
  ink = '#2FBFA0'
) {
  const xs = eyes.map((e) => Math.abs(e.frame.a) + Math.abs(e.frame.c)),
    ys = eyes.map((e) => Math.abs(e.frame.b) + Math.abs(e.frame.d))
  const top = Math.min(...eyes.map((e, i) => e.frame.y - ys[i]))
  const left = Math.min(...eyes.map((e, i) => e.frame.x - xs[i])),
    right = Math.max(...eyes.map((e, i) => e.frame.x + xs[i]))
  const bottom = Math.max(...eyes.map((e, i) => e.frame.y + ys[i]))
  const eyeWidth = Math.min(
    Math.max(...eyes.map(visibleEyeWidth)),
    (bottom - top) * 3
  )
  const box = { x: left, y: top, w: right - left, h: bottom - top },
    margin = Math.min(w, h) * 0.02
  const seats = [
    markSeat(name, 'above', box, level, false, eyeWidth),
    ...[false, true].map((side) =>
      markSeat(name, 'besideEyes', box, level, side, eyeWidth)
    )
  ]
  const { at, k } = pickSeat(name, seats, still, w, h, margin, clearOf)
  drawSymbol(ctx, name, ink, at, k, age, still, margin, { w, h }, level)
}
export function bustSymbol(
  ctx: CanvasRenderingContext2D,
  frame: ReturnType<typeof bust>,
  name: SymbolName,
  age: number,
  still = false,
  level = name === 'puff' ? 0.6 : 1
) {
  const box = frame.headBounds()
  headSymbol(
    ctx,
    box,
    name,
    '#FFC933',
    age,
    ctx.canvas.width / (ctx.getTransform().a || 1),
    ctx.canvas.height / (ctx.getTransform().d || 1),
    still,
    level
  )
}

export function headSymbol(
  ctx: CanvasRenderingContext2D,
  box: { x: number; y: number; w: number; h: number },
  name: SymbolName,
  ink: string,
  age: number,
  w: number,
  h: number,
  still = false,
  intensity = 1
) {
  const seats = [
    markSeat(name, 'beside', box, intensity),
    markSeat(name, 'beside', box, intensity, true),
    markSeat(name, 'overHead', box, intensity)
  ]
  const { at, k } = pickSeat(name, seats, still, w, h, 0)
  drawSymbol(ctx, name, ink, at, k, age, still, 0, { w, h }, intensity)
}

export function spriteHead(spec: Sprite, f: SpriteFrame) {
  const box = bounds(spec.shape, f.bodyFrame)
  if (!f.extras.length) return box
  const points = f.extras.flat().map((p) => apply(f.layout, p.x, p.y))
  const x = Math.min(box.x, ...points.map((p) => p.x)),
    y = Math.min(box.y, ...points.map((p) => p.y))
  return {
    x,
    y,
    w: Math.max(box.x + box.w, ...points.map((p) => p.x)) - x,
    h: Math.max(box.y + box.h, ...points.map((p) => p.y)) - y
  }
}
