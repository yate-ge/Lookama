import './frames'
import { createCanvas } from '@napi-rs/canvas'
import { SymbolTrack } from '../src/engine/symbols'
import { ExpressionTrack, preview } from '../src/engine/expression'
import type { Mood } from '../src/engine/motion'
import { bust, bustLayout, paintBust } from '../src/engine/bust'
import { twoEyes, pairLayout } from '../src/engine/two-eyes'
import { sprite } from '../src/engine/sprite'
import { paintSprite } from '../src/engine/face'
import { drawEye } from '../src/engine/eyes'
import { matrix, pt } from '../src/engine/math'
import { sprites } from '../src/site/roster'
import {
  headSymbol,
  spriteHead,
  bustSymbol,
  eyesSymbol
} from '../src/site/effects'
export function expressionFrame(
  id: string,
  m: Mood,
  t: number,
  g = pt(0.3, -0.2),
  recovering = false
) {
  const canvas = createCanvas(330, 330),
    ctx = canvas.getContext('2d') as unknown as CanvasRenderingContext2D
  ctx.scale(1.5, 1.5)
  const s = preview[m].symbol!,
    track = new ExpressionTrack(
      id === 'doll' ? 'doll' : id === 'eyes' ? 'eyes' : 'sprite'
    )
  const symbol = new SymbolTrack()
  track.update('relaxed', 0)
  track.sample(3.9, false)
  track.update(m, 4)
  symbol.sample(s, 4, 4)
  if (recovering) {
    track.sample(5.9, false)
    track.update('relaxed', 6)
    symbol.sample(undefined, 0, 6)
  }
  const e = track.sample(t + 4, false)
  const mark = symbol.sample(recovering ? undefined : s, 4, t + 4)
  const fading = mark?.alpha ?? 0
  if (id === 'doll') {
    const l = bustLayout(220, 220, 0.8, 0, 0),
      f = bust(l, g, t + 4, e)
    paintBust(ctx, f)
    f.eyes.forEach((eye) => drawEye(ctx, eye, '#FFFFFF', '#1F4FD8'))
    ctx.globalAlpha = fading
    bustSymbol(ctx, f, s, t)
  } else if (id === 'eyes') {
    const eyes = twoEyes(pairLayout(220, 220, 0.8, 0), g, t + 4, e)
    eyes.forEach((eye) => drawEye(ctx, eye, '#2FBFA0'))
    ctx.globalAlpha = fading
    eyesSymbol(ctx, eyes, s, t, 220, 220)
  } else {
    const spec = sprites[id === 'cloud' ? 0 : Number(id.slice(5))],
      f = sprite(spec, matrix(110, 110, (220 / 260) * 0.8), g, t + 4, e)
    paintSprite(ctx, spec, f, e, id === 'cloud' ? 0 : 1)
    ctx.globalAlpha = fading
    headSymbol(
      ctx,
      spriteHead(spec, f),
      s,
      spec.body,
      t,
      220,
      220,
      false,
      preview[m].intensity
    )
  }
  return canvas
}
