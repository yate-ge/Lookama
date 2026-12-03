import { blinking, coverOf, mixed, type Cover } from './cover'
import {
  drowseBlend,
  drowseChange,
  followShare,
  held,
  preview
} from './expression'
import { clamp, mix } from './math'
import type { Expression, Mood } from './motion'

function goal(m: Mood, i = preview[m].intensity) {
  const body = held(m, i)
  return {
    cover: coverOf(m, 'round', i),
    py: m === 'drowsy' ? 0.2 : 0,
    ps: 1,
    pv: m === 'squint' || m === 'sleeping' ? 0 : 1,
    dx: body.turn * 0.004,
    dy: body.lift,
    z: +(m === 'sleeping'),
    follow: followShare(m, i),
    head: m === 'drowsy' ? 0.3 : m === 'dizzy' || m === 'sleeping' ? 0 : 1,
    blink: +!['squint', 'dizzy', 'sleeping'].includes(m)
  }
}
type Pose = ReturnType<typeof goal>
type Segment = [number, Pose, 'out' | 'in' | 'both']
function blend(a: Pose, b: Pose, t: number): Pose {
  const c = { ...b, cover: mixed(a.cover, b.cover, t) }
  for (const k of [
    'py',
    'ps',
    'pv',
    'dx',
    'dy',
    'z',
    'follow',
    'head',
    'blink'
  ] as const)
    c[k] = mix(a[k], b[k], t)
  return c
}
function segments(
  from: Mood,
  to: Mood,
  a: Pose,
  b: Pose,
  still: boolean
): Segment[] {
  const change = drowseChange(from, to)
  if (change) return [[change, b, change === 0.18 ? 'out' : 'both']]
  const covered = (edits: Partial<Cover>) => ({
    ...b,
    cover: { ...b.cover, ...edits }
  })
  switch (to) {
    case 'wide':
      return [
        [
          0.09,
          {
            ...covered({ scale: b.cover.scale * (still ? 1 : 1.02) }),
            ps: 0.7
          },
          'out'
        ],
        [0.11, b, 'both']
      ]
    case 'squint':
      return [
        [0.08, covered({ cheek: b.cover.cheek * 0.4 }), 'out'],
        [0.08, covered({ cheek: Math.min(0.7, b.cover.cheek * 1.1) }), 'out'],
        [0.08, b, 'both']
      ]
    case 'drowsy': {
      if (Math.max(a.cover.lidInner, a.cover.lidOuter) > 0.2)
        return [[0.4, b, 'both']]
      const partial = {
        ...b,
        py: 0.08,
        cover: mixed(coverOf('relaxed'), b.cover, 0.6)
      }
      return [
        [0.6, partial, 'both'],
        [
          0.4,
          {
            ...partial,
            dy: still ? 0 : -0.1,
            cover: mixed(coverOf('relaxed'), b.cover, 0.55)
          },
          'both'
        ],
        [0.5, { ...b, dy: still ? 0 : 0.05 }, 'out'],
        [0.9, b, 'out'],
        [0.3, b, 'both']
      ]
    }
    case 'sleeping':
      return [
        [0.4, { ...a, cover: blinking(a.cover, 0.85), blink: 0 }, 'in'],
        [0.2, { ...b, z: 0 }, 'both'],
        [0.6, b, 'both']
      ]
    case 'dizzy':
      return [[0.1, b, 'out']]
    default:
      return [
        [from === 'sleeping' ? 0.3 : from === 'squint' ? 0.2 : 0.24, b, 'both']
      ]
  }
}
export function pairPose(e: Expression): Pose {
  let age = e.age
  const level = e.intensity ?? preview[e.mood].intensity,
    d = drowseBlend(e.mood, level, e.drowsiness ?? preview[e.mood].drowsiness)
  const b =
    d === undefined
      ? goal(e.mood, level)
      : blend(goal('relaxed'), goal('drowsy', 0.25), d)
  if (age >= 2.7 || (!e.previous && e.mood === 'relaxed')) return b
  let a = e.previous ? pairPose(e.previous) : goal('relaxed')
  const timeline = segments(
    e.previous?.mood ?? 'relaxed',
    e.mood,
    a,
    b,
    e.still
  )
  if (e.mood === 'squint' && e.variant === 2)
    timeline.unshift([0.07, goal('wide'), 'out'], [0.08, goal('wide'), 'both'])
  for (const [duration, target, ease] of timeline) {
    if (age < duration) {
      const u = clamp(age / duration)
      return blend(
        a,
        target,
        ease === 'out'
          ? 1 - (1 - u) ** 3
          : ease === 'in'
            ? u ** 3
            : u < 0.5
              ? 4 * u ** 3
              : 1 - (-2 * u + 2) ** 3 / 2
      )
    }
    a = target
    age -= duration
  }
  return b
}
