import {
  between,
  clamp,
  color,
  matrix,
  mix,
  phase,
  pt,
  type Point
} from '../engine/math'
import { homePlan, noInsets, tabletWeight } from './home-layout'
import { pairLayout } from '../engine/two-eyes'
import { bustLayout } from '../engine/bust'
import { spriteScale } from '../engine/sprite'
export const backgrounds = ['#0A0A0C', '#6A3FB5', '#EDE2D0', '#1F4FD8']
export function backdrop(p: number) {
  if (p <= 1) return color(backgrounds[0], backgrounds[1], phase(p, 0, 0.94))
  if (p < 2)
    return color(
      color(backgrounds[1], '#9BE84A', phase(p, 1.22, 1.48)),
      backgrounds[2],
      phase(p, 1.74, 2)
    )
  return color(backgrounds[2], backgrounds[3], phase(p, 2.16, 2.52))
}
export function layout(w: number, h: number, insets = noInsets) {
  const aspect = w / h,
    land = phase(aspect, 0.96, 1.3)
  const mobileScale = Math.min(w / 390, h / 844),
    desktopScale = Math.min(w / 1440, h / 900)
  const scale = mix(mobileScale, desktopScale, land)
  function place(dx: number, dy: number, mx: number, my: number) {
    return pt(
      w * mix(mx / 390, dx / 1440, land),
      h * mix(my / 844, dy / 900, land)
    )
  }
  function size(d: number, m: number) {
    return mix(m * mobileScale, d * desktopScale, land)
  }
  const cloud = { ...place(1070, 720, 272, 660), d: size(1080, 560) }
  const clearance = clamp((560 - h) / 170) * land
  const word = (
    dx: number,
    dy: number,
    dw: number,
    mx: number,
    my: number,
    mw: number
  ) => ({ ...place(dx, dy, mx, my), width: size(dw, mw) })
  const home = word(226, 352, 1000, 24, 386, 312)
  home.width = Math.max(
    home.width,
    0.54 * w * phase(aspect, 0.6, 0.88) * (1 - phase(aspect, 1.35, 1.6))
  )
  const wordRoom = 0.0099 * Math.min(w, h) * (1 - land)
  home.width -= wordRoom
  home.width = mix(
    home.width,
    Math.max(home.width, w * 0.615),
    tabletWeight(w, h)
  )
  home.y -= wordRoom * 0.995 + (w <= h ? tabletWeight(w, h) * h * 0.073 : 0)
  home.x = mix(
    (w - home.width) / 2 - 15 * mobileScale - 0.64 * wordRoom,
    (w - home.width) / 2 + 6 * desktopScale,
    land
  )
  const plan = homePlan(w, h, scale, home, insets)
  const roster = plan.roster
  const above = word(0, 136, 320, 0, 226, 250)
  above.x = (w - above.width) / 2
  const titles = [
    home,
    word(96, 150, 470, 40, 150, 310),
    above,
    word(905, 265, 450, 40, 149, 260),
    word(905, 489, 394, 40, 275, 228)
  ]
  const pd = pairLayout(1440, 900, 1.1396, 0.419),
    pm = pairLayout(390, 844, 1.75, 0.32)
  const pair = matrix(
    w / 2,
    place(0, pd.y, 0, pm.y).y - 18 * clearance,
    size(pd.a, pm.a)
  )
  pair.y = Math.min(pair.y, plan.boxes[5].y - 14 * scale - 62.44 * pair.a)
  const dd = bustLayout(1440, 900, 1.25, -0.6, 0.42),
    dm = bustLayout(390, 844, 1.6, -0.3, 0.42)
  const origin = place(dd.x, dd.y, dm.x, dm.y),
    doll = matrix(origin.x, origin.y, size(dd.a, dm.a))
  const overlap =
    1 - phase(titles[3].x, doll.x + 100 * doll.a, doll.x + 125 * doll.a)
  doll.y +=
    overlap *
    Math.max(0, titles[4].y + titles[4].width * 0.32 + 18 * scale - doll.y)
  return {
    w,
    h,
    scale,
    marbleScale: mix(mobileScale * 0.64, desktopScale, land),
    land,
    contactStrength: 1,
    opacity: undefined as number[] | undefined,
    insets,
    plan,
    roster,
    cloud,
    pair,
    doll,
    titles
  }
}
export type Layout = ReturnType<typeof layout>
export function travel(l: Layout, id: number, p: number) {
  const item = l.roster[id],
    hero = l.roster[0],
    v = phase(p, 0, 1)
  if (id === 0) {
    const zoom = phase(p, 1, 1.49),
      centre = between(
        between(item, l.cloud, v),
        pt(l.w * 0.5, l.h * 0.58),
        zoom
      )
    const d = mix(mix(item.d, l.cloud.d, v), Math.max(l.w, l.h) * 1.65, zoom)
    return { ...centre, d, frame: matrix(centre.x, centre.y, spriteScale(d)) }
  }
  const dx = item.x - hero.x,
    dy = item.y - hero.y,
    n = Math.hypot(dx, dy) || 1
  const push = Math.hypot(l.w, l.h) * 1.2 * v
  const x = item.x + (dx / n) * push,
    y = item.y + (dy / n) * push
  return { x, y, d: item.d, frame: matrix(x, y, spriteScale(item.d)) }
}
export function visible(l: Layout, c: Point, d: number) {
  const r = d * 0.95
  return d > 0.1 && c.x + r > 0 && c.y + r > 0 && c.x - r < l.w && c.y - r < l.h
}
