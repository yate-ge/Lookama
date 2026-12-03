import { createCanvas, Path2D, Canvas, DOMMatrix } from '@napi-rs/canvas'
import { paintSprite } from '../src/engine/face'
import { sprite, spriteScale } from '../src/engine/sprite'
import { matrix, pt, toward } from '../src/engine/math'
import { pairLayout, twoEyes } from '../src/engine/two-eyes'
import { paintBust, bust, bustLayout } from '../src/engine/bust'
import { drawEye } from '../src/engine/eyes'
import { ExpressionTrack } from '../src/engine/expression'
import { type Mood } from '../src/engine/motion'
import { sprites, desktop } from '../src/site/roster'
import { bustSymbol, eyesSymbol } from '../src/site/effects'
import { drawSymbol } from '../src/engine/symbols'
Object.assign(globalThis, { Path2D, DOMMatrix, OffscreenCanvas: Canvas })
export const names = [
  's1',
  's2',
  's3',
  'm1',
  'm2',
  'm3',
  'r1',
  'r2',
  'r2d',
  'r3',
  't2b',
  't2c',
  't3a',
  't3b',
  't3c',
  ...sprites.map((_, i) => 'home_' + i)
]
export function frame(name: string) {
  const phone = name.startsWith('m'),
    home = name.startsWith('home_'),
    id = Number(name.slice(5))
  const roster = desktop
  const w = home ? roster[id][2] / 0.563 : phone ? 390 : 1440,
    h = home ? w : phone ? 844 : 900
  const dpr = phone ? 3 : /^[rt]/.test(name) ? 1.5 : 2
  const c = createCanvas(Math.floor(w * dpr), Math.floor(h * dpr)),
    ctx = c.getContext('2d') as unknown as CanvasRenderingContext2D
  ctx.translate(0, c.height - h * dpr)
  ctx.scale(dpr, dpr)
  const mood: Mood =
    name === 'r1'
      ? 'wide'
      : name === 'r2d'
        ? 'dizzy'
        : name.startsWith('t3')
          ? 'sleeping'
          : name.startsWith('r')
            ? 'squint'
            : 'relaxed'
  const time = name.startsWith('r') && name !== 'r1' ? 4.6 : 8.2
  const kind = ['s3', 'm3', 'r3', 't3c'].includes(name)
    ? 'doll'
    : ['s2', 'm2', 'r2', 'r2d', 't2c', 't3a', 't3b'].includes(name)
      ? 'eyes'
      : 'sprite'
  const track = new ExpressionTrack(kind)
  track.update('relaxed', 0)
  track.update(mood, 4)
  const e = track.sample(time, false)
  if (home) {
    const [x, y, d] = roster[id]
    const f = sprite(
      sprites[id],
      matrix(w / 2, h / 2, spriteScale(d)),
      toward(pt(1120, 330), pt(x, y)),
      time,
      e
    )
    paintSprite(ctx, sprites[id], f, e)
  } else if (['s1', 'm1', 't2b', 'r1'].includes(name)) {
    const layout = phone
      ? matrix(272, 660, spriteScale(560))
      : name === 't2b'
        ? matrix(720, 450, (900 / 260) * 2)
        : matrix(1070, 720, spriteScale(1080))
    const look = phone ? pt(-0.5, -0.6) : name === 't2b' ? pt() : pt(-0.6, -0.5)
    const f = sprite(sprites[0], layout, look, time, e)
    paintSprite(ctx, sprites[0], f, e, 0)
    if (name === 'r1')
      drawSymbol(
        ctx,
        'exclamation',
        sprites[0].body,
        pt(330, 500),
        4.2,
        0.6,
        true
      )
  } else if (['s3', 'm3', 'r3', 't3c'].includes(name)) {
    const layout = bustLayout(
      w,
      h,
      phone ? 1.6 : 1.25,
      phone ? -0.3 : -0.6,
      name === 't3c' ? 0.62 : 0.42
    )
    const f = bust(
      layout,
      phone
        ? pt(0.4, -0.6)
        : name === 't3c'
          ? pt()
          : name === 'r3'
            ? pt(0.3, 0)
            : pt(0.8, -0.1),
      time,
      e
    )
    paintBust(ctx, f)
    for (const eye of f.eyes) drawEye(ctx, eye, '#FFFFFF', '#1F4FD8')
    if (name === 'r3') bustSymbol(ctx, f, 'sparkle', e.age)
  } else {
    const layout = pairLayout(
      w,
      h,
      phone ? 1.9 : name === 't3b' ? 0.62 : name === 't2c' ? 1.2 : 1.5,
      phone ? -0.1 : name === 't3b' ? 0.3 : -0.14
    )
    const look = phone
      ? pt(0.1, 0.8)
      : name === 's2'
        ? pt(0.35, 0.55)
        : name === 't2c'
          ? pt(0, 0.2)
          : name === 't3a'
            ? pt(0, 0.6)
            : pt()
    const eyes = twoEyes(layout, look, time, e)
    for (const eye of eyes)
      drawEye(
        ctx,
        eye,
        name === 't2c' ? '#21113F' : name === 't3b' ? '#FFC933' : '#2FBFA0'
      )
    if (name === 'r2' || name === 'r2d')
      eyesSymbol(ctx, eyes, name === 'r2' ? 'heart' : 'stars', e.age, w, h)
  }
  return c
}
