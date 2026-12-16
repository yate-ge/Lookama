import type { Sprite } from '../website/src/engine/sprite'
export type Placement = { ratio: number; zoom: number; x: number; y: number; size: number }
type Base = {
  id: string
  kind: 'sprite' | 'twoEyes' | 'bust'
  body: string
  eye: string
  bg: string
  layouts: Placement[]
  clock: boolean
  radius: number
  brightness: number
}
declare const MAC: { strings: Record<string, Record<string, string>>; presets: Base[] }
export const strings = MAC.strings
export type Preset = Base &
  Sprite & {
    original: string
    name?: string
    nose?: string
    brows?: string
    glow: boolean
    camera: boolean
    date: boolean
    clockStyle: string
    placements: Record<string, Placement>
    pupil: number
    figure: string
    facing: string
    spacing: number
  }
export function defaults(): Preset[] {
  return MAC.presets.map((p) => ({
    ...p,
    original: p.id,
    shape: p.id === 'blueberry' ? 'nuage' : 'cercle',
    style: p.id === 'pudding' ? 'jelly' : undefined,
    pupils: p.id !== 'pudding' && p.id !== 'soda' && p.id !== 'mochi',
    eyeSize: 1,
    spacing: 1,
    eyes: p.id === 'blueberry' ? 'single' : p.id === 'soda' ? 'dot' : undefined,
    mouth: p.id === 'soda' ? 'open' : undefined,
    glow: true,
    camera: false,
    date: true,
    clockStyle: 'rounded',
    placements: {},
    pupil: p.id === 'donut' ? 0.3 : p.kind === 'sprite' ? 0.4 : 0.42,
    figure: p.id === 'mochi' ? 'marshmallow' : 'naiwa',
    facing: p.id === 'mango' ? 'left' : 'front'
  }))
}
export function placement(p: Preset, id: string, ratio: number) {
  const key = id + (ratio > 1 ? ':h' : ':v')
  const same = Object.values(p.placements).filter((l) => l.ratio > 1 === ratio > 1)
  const best = (same.length ? same : p.layouts).reduce((a, b) =>
    Math.abs(a.ratio - ratio) < Math.abs(b.ratio - ratio) ? a : b
  )
  return p.placements[key] ?? { ...best, ratio }
}
export function savePlacement(p: Preset, id: string, l: Placement) {
  p.placements[id + (l.ratio > 1 ? ':h' : ':v')] = l
}
export function fresh() {
  return {
    list: defaults(),
    selected: 'pudding',
    language: navigator.language.startsWith('zh') ? 'zh-Hans' : 'en',
    hide: true,
    exitOnMouse: false,
    cameraDefault: false,
    cameraSleep: true,
    minutes: 10,
    tour: true
  }
}
export function read() {
  const json = localStorage.getItem('lookama.v1')
  return json ? (JSON.parse(json) as ReturnType<typeof fresh>) : fresh()
}
