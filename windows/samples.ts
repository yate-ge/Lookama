import { sprite, type Sprite } from '../website/src/engine/sprite'
import { accessory } from './characters'
import { matrix, pt } from '../website/src/engine/math'
import { relaxed } from '../website/src/engine/motion'
import { covered, drawEye, eye } from '../website/src/engine/eyes'
import { el, icon, isLight, thumb, loc } from './ui'
import { defaults, type Preset } from './model'

export function sample(p: Preset, patch: Partial<Preset>, zoom: number, y = 0, x = 0) {
  const original = defaults().find((item) => item.kind === p.kind)!
  const base: Preset = {
    ...original,
    body: '#7187C9',
    eye: '#F0F2FF',
    bg: '#080C15',
    mouth: 'smile',
    clock: false,
    shape: 'nuage',
    style: undefined,
    glow: false,
    pupils: p.kind !== 'sprite',
    pupil: 0.42,
    facing: 'front',
    ...patch
  }
  return thumb(base, { ...loc(base), x, y, zoom })
}
export function part(p: Preset, key: string, id: string) {
  if (!id && key !== 'eyes') return icon('prohibit', 19)
  const canvas = el('canvas', 'part')
  canvas.width = canvas.height = 132
  const c = canvas.getContext('2d', { willReadFrequently: true })!
  c.scale(3, 3)
  const ink = isLight(p.bg) ? '#35302B' : '#CCCCCE'
  c.strokeStyle = c.fillStyle = ink
  c.lineCap = 'round'
  c.lineWidth = 2.3
  const pose = { ...relaxed(), still: true }
  if (key === 'shape') {
    const f = sprite(
      {
        ...p,
        shape: id as Sprite['shape'],
        eyes: undefined,
        accessory: undefined,
        neck: undefined
      },
      matrix(22, 22, 0.158),
      pt(),
      0.6,
      pose
    )
    c.fill(f.body)
  } else if (key === 'accessory' || key === 'neck') {
    accessory(
      c,
      {
        ...p,
        body: isLight(p.bg) ? '#CCCCCE' : '#0A0A0C',
        eye: '#F0F2FF',
        accessory: id as Sprite['accessory']
      },
      22,
      22,
      32,
      33
    )
  } else if (key === 'eyes') {
    const single = id === 'single',
      dots = id === 'dot' || id === 'linked'
    const r = single ? 8.5 : dots ? 2.9 : 6.9
    if (id === 'linked') {
      c.lineWidth = 1.35
      c.beginPath()
      c.moveTo(13, 22)
      c.lineTo(31, 22)
      c.stroke()
    }
    for (const sign of single ? [0] : [-1, 1]) {
      const shape = (id || undefined) as Sprite['eyes']
      const a = eye(matrix(22 + sign * 8.8, 22, r, 0, 0, id === 'oval' ? r * 0.68 : r))
      drawEye(c, covered(a, pose, sign as 1 | -1, shape), ink)
    }
  } else if (key === 'brows') {
    for (const sign of [-1, 1]) {
      const x = 22 + sign * 8
      c.globalAlpha = 0.2
      c.beginPath()
      c.arc(x, 27, 5.5, 0, Math.PI * 2)
      c.fill()
      c.globalAlpha = 1
      c.beginPath()
      c.lineWidth = id === 'thick' ? 3.4 : 2
      if (id === 'dot') {
        c.ellipse(x, 17, 3, 2, 0, 0, Math.PI * 2)
        c.fill()
      } else {
        c.moveTo(x - 4.5, 18)
        c.quadraticCurveTo(x, 18 - (id === 'arched' ? 4 : 1.8), x + 4.5, 18)
        c.stroke()
      }
    }
  } else if (key === 'mouth') {
    c.beginPath()
    if (id === 'open') {
      c.moveTo(14, 19)
      c.bezierCurveTo(14, 29, 30, 29, 30, 19)
      c.closePath()
      c.fill()
    } else if (id === 'round') {
      c.ellipse(22, 22, 2.9, 3.8, 0, 0, Math.PI * 2)
      c.fill()
    } else {
      if (id === 'line') {
        c.moveTo(17, 22)
        c.lineTo(27, 22)
      } else if (id === 'cat') {
        c.moveTo(14, 21)
        c.bezierCurveTo(15, 27, 21, 27, 22, 21)
        c.bezierCurveTo(23, 27, 29, 27, 30, 21)
      } else {
        c.moveTo(14, 20)
        c.bezierCurveTo(18, 27, 26, 27, 30, 20)
      }
      c.stroke()
    }
  } else if (key === 'nose') {
    c.beginPath()
    if (id === 'triangle') {
      c.moveTo(15, 19)
      c.lineTo(29, 19)
      c.lineTo(22, 26)
      c.closePath()
    } else c.ellipse(22, 22, id === 'dot' ? 3 : 7, id === 'snout' ? 5 : 3.5, 0, 0, Math.PI * 2)
    c.fill()
    if (id === 'snout') {
      c.globalCompositeOperation = 'destination-out'
      for (const x of [19.5, 24.5]) {
        c.beginPath()
        c.ellipse(x, 22, 1.2, 1.9, 0, 0, Math.PI * 2)
        c.fill()
      }
    }
  }
  return canvas
}
