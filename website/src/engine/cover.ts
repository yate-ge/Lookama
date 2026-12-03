import { clamp, mix, pt, rad, tau, type Point } from './math'
import { preview, drowseBlend } from './expression'
import type { Expression, Mood } from './motion'
export type Shape =
  'round' | 'oval' | 'single' | 'halfMoon' | 'square' | 'dot' | 'linked'
const open = {
  scale: 1,
  lidInner: 0,
  lidOuter: 0,
  lidRound: 0,
  cheek: 0,
  cheekRound: 1,
  pupil: 1,
  shut: 0,
  raise: 0,
  tilt: 0,
  spin: 0,
  dizzyTurn: 0,
  soft: 0
}
export type Cover = typeof open
type Ends = [Partial<Cover>, Partial<Cover>]
const fallback: Record<Mood, Ends> = {
  relaxed: [{}, {}],
  wide: [
    { scale: 1.04, pupil: 0.85 },
    { scale: 1.1, pupil: 0.5 }
  ],
  squint: [
    { cheek: 0.25, cheekRound: 0.4, soft: 1 },
    { cheek: 0.45, cheekRound: 0.4, soft: 1 }
  ],
  drowsy: [
    { lidInner: 0.28, lidOuter: 0.34 },
    { lidInner: 0.54, lidOuter: 0.62 }
  ],
  sleeping: [
    { lidInner: 0.62, lidOuter: 0.62, lidRound: 0.2, shut: 1, soft: 1 },
    { lidInner: 0.7, lidOuter: 0.7, lidRound: 0.2, shut: 1, soft: 1 }
  ],
  bored: [
    { lidInner: 0.4, lidOuter: 0.4 },
    { lidInner: 0.54, lidOuter: 0.54 }
  ],
  annoyed: [
    { lidInner: 0.4, lidOuter: 0.12 },
    { lidInner: 0.6, lidOuter: 0.08 }
  ],
  dizzy: [{}, {}]
}
function sleeping(lo: number, hi: number, round: number): Ends {
  const c = (n: number) => ({
    lidInner: n,
    lidOuter: n,
    lidRound: round,
    shut: 1,
    soft: 1
  })
  return [c(lo), c(hi)]
}
const designed: Partial<Record<Shape, Partial<Record<Mood, Ends>>>> = {
  square: { sleeping: sleeping(0.62, 0.7, 0) },
  dot: { sleeping: sleeping(0.5, 0.58, 0.2) },
  linked: { sleeping: sleeping(0.5, 0.58, 0.2) },
  halfMoon: {
    wide: [
      { pupil: 0.85, raise: 0.1 },
      { pupil: 0.55, raise: 0.2 }
    ],
    squint: [{ spin: 180 }, { spin: 180 }],
    drowsy: [
      { lidInner: 0.3, lidOuter: 0.3, tilt: -8.8 },
      { lidInner: 0.52, lidOuter: 0.52, tilt: -13.2 }
    ],
    sleeping: sleeping(0.66, 0.72, 0.2),
    bored: [
      { lidInner: 0.16, lidOuter: 0.16 },
      { lidInner: 0.28, lidOuter: 0.28 }
    ],
    annoyed: [
      { lidInner: 0.06, lidOuter: 0.06, tilt: 14.3 },
      { lidInner: 0.1, lidOuter: 0.1, tilt: 22 }
    ],
    dizzy: [{ dizzyTurn: 14.3 }, { dizzyTurn: 22 }]
  }
}
export function mixed(a: Cover, b: Cover, t: number): Cover {
  if (t >= 1) return { ...b }
  if (t <= 0) return { ...a }
  const c = { ...a }
  for (const k of Object.keys(a) as (keyof Cover)[]) c[k] = mix(a[k], b[k], t)
  if (Math.abs(a.spin - b.spin) > 90) {
    const band = 1 - Math.abs(2 * t - 1)
    c.spin = t < 0.5 ? a.spin : b.spin
    for (const k of ['lidInner', 'lidOuter', 'cheek'] as const)
      c[k] = Math.max(c[k], mix(c[k], 0.45, band))
    c.lidRound *= 1 - band
    c.cheekRound = mix(c.cheekRound, 0.05, band)
  }
  return c
}
export function coverOf(
  m: Mood,
  shape: Shape = 'round',
  intensity = preview[m].intensity
) {
  const [a, b] = designed[shape]?.[m] ?? fallback[m]
  return mixed({ ...open, ...a }, { ...open, ...b }, clamp(intensity))
}
export function expressionCover(e: Expression, shape: Shape): Cover {
  const m = e.visual ?? e.mood,
    i = e.intensity ?? preview[m].intensity,
    part = drowseBlend(m, i, e.drowsiness ?? preview[m].drowsiness)
  const dest =
    part === undefined
      ? coverOf(m, shape, i)
      : mixed(open, coverOf('drowsy', shape, 0.25), part)
  return e.strength >= 1
    ? dest
    : mixed(
        e.previous ? expressionCover(e.previous, shape) : open,
        dest,
        e.strength
      )
}
export function blinking(c: Cover, closed: number) {
  const n = clamp(closed)
  if (!n) return c
  const down = (a: number) => Math.max(a, mix(a, 0.86, n), 0.86 * n)
  return Math.abs(c.spin) > 90
    ? { ...c, cheek: down(c.cheek), cheekRound: mix(c.cheekRound, 0.05, n) }
    : {
        ...c,
        lidInner: down(c.lidInner),
        lidOuter: down(c.lidOuter),
        cheek: c.cheek * (1 - n),
        soft: c.soft * (1 - n)
      }
}
export const narrows = (c: Cover) =>
  Math.max(c.lidInner, c.lidOuter, c.cheek) > 0.05 ||
  c.shut > 0.5 ||
  Math.abs(c.tilt) > 0.5 ||
  Math.abs(c.spin) > 0.5
export function fitPupil(
  c: Cover,
  rest: Cover,
  d: number,
  y: number,
  top: number,
  height: number
) {
  const room = (v: Cover) => [
    top + Math.max(v.lidInner, v.lidOuter) * height,
    top + height - v.cheek * height
  ]
  const [a, b] = room(c)
  if (c.shut >= 0.5 || Math.min(d, 0.7 * (b - a)) <= height * 0.15)
    return { d: 0, y }
  if (c !== rest && !narrows(rest)) return { d, y }
  const [lo, hi] = room(rest),
    size = Math.min(d, 0.7 * (hi - lo))
  return { d: size, y: clamp(y, lo + size / 2, hi - size / 2) }
}
export function turnedPupil(p: Point, middle: number, angle: number) {
  const dy = p.y - middle
  return pt(p.x - dy * Math.sin(angle), middle + dy * Math.cos(angle))
}
export const turn = (c: Cover, side: number) => (c.spin - side * c.tilt) * rad
export const turning = (c: Cover, t: number, amount: number) => ({
  ...c,
  spin: c.spin + c.dizzyTurn * amount * Math.sin((t * tau) / 0.8)
})

export function unturned(p: Point, middle: number, angle: number) {
  const dy = p.y - middle,
    co = Math.cos(angle),
    si = Math.sin(angle)
  return pt(p.x * co + dy * si, middle - p.x * si + dy * co)
}
export const browSeat = (top: number, width: number, c: Cover) =>
  top - (width / 2) * Math.sin(Math.abs(c.dizzyTurn) * rad)
export function linkHold(c: Cover, heightShare: number) {
  const lid = clamp((c.lidInner + c.lidOuter) / 2)
  return {
    drop: ((lid - clamp(c.cheek)) / 2) * heightShare,
    sag: 0.6 * lid * heightShare
  }
}
