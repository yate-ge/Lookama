import './frames'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { layout, travel } from '../src/site/layout'
import { sprites } from '../src/site/roster'
import { cloudSymbolSeat } from '../src/site/cloud-symbol'
import { spriteHead } from '../src/site/effects'
import { sprite } from '../src/engine/sprite'
import { apply, pt } from '../src/engine/math'
import { contour } from '../src/engine/geometry'
import { relaxed } from '../src/engine/motion'
import art from '../src/engine/symbol-art.json'
import { symbolReach, type SymbolName } from '../src/engine/symbols'
import { reviewSizes } from './viewports'

test('平板构图放大角色与标题，并保留整组精灵', () => {
  for (const [w, h, previous] of [
    [1000, 1000, 132.69],
    [820, 1180, 156.58],
    [744, 1133, 150.1],
    [600, 900, 119.31]
  ]) {
    const l = layout(w, h)
    assert.ok(l.titles[0].width >= 0.6 * w)
    assert.ok(
      l.roster[0].d >= 1.2 * previous && l.roster[0].d <= 1.3 * previous
    )
    assert.equal(l.roster.filter((s) => s.d > 0).length, 12)
  }
  assert.ok(layout(929, 806).roster[0].d >= 126.44 * 1.1)
})

test('矮手机的下载按钮和活动页点可见边缘相隔至少 10px', () => {
  for (const [w, h] of [
    [320, 568],
    [360, 640]
  ])
    for (const safe of [0, 21, 34]) {
      const l = layout(w, h, { top: 0, right: 0, bottom: safe })
      const [buttons, dots] = l.plan.boxes.slice(-2)
      const buttonBottom = buttons.y + 4 + 45
      const dotTop = dots.y + dots.h / 2 - 6
      assert.ok(dotTop - buttonBottom >= 10)
      assert.ok(h - buttonBottom - safe <= 32)
      assert.ok(dots.y + dots.h <= h - safe)
    }
})

test('云朵的所有符号沿可见头顶放置，预留标题与完整动画的空间', () => {
  for (const [w, h] of [...reviewSizes, [1440, 900], [390, 844], [360, 640]]) {
    const l = layout(w, h),
      title = l.titles[1]
    for (const gaze of [pt(-0.9, 0), pt(0.7, -0.7), pt(0, 0.9)]) {
      const frame = sprite(
        sprites[0],
        travel(l, 0, 1).frame,
        gaze,
        4.6,
        relaxed()
      )
      const box = spriteHead(sprites[0], frame)
      const rim = contour('nuage').points.map((p) =>
        apply(frame.bodyFrame, p.x, p.y)
      )
      for (const name of Object.keys(art) as SymbolName[]) {
        const { at, k } = cloudSymbolSeat(
          name,
          box,
          rim,
          1,
          false,
          w,
          h,
          { ...title, w: title.width, h: title.width * 0.21 },
          l.scale
        )
        const [x, y, X, Y] = symbolReach(name, false).map(
          (v, i) => v * k + (i % 2 ? at.y : at.x)
        )
        const tag = w + '×' + h + ' ' + name
        assert.ok(
          x >= -1e-6 && y >= -1e-6 && X <= w + 0.001 && Y <= h + 0.001,
          tag + ' screen'
        )
        const separation = Math.hypot(
          Math.max(0, title.x - X, x - title.x - title.width),
          Math.max(0, title.y - Y, y - title.y - title.width * 0.21)
        )
        assert.ok(separation >= 24 * l.scale - 0.001, tag + ' title')
        const distance = Math.min(
          ...rim.map((p) =>
            Math.hypot(
              Math.max(0, x - p.x, p.x - X),
              Math.max(0, y - p.y, p.y - Y)
            )
          )
        )
        assert.ok(distance <= 20 * l.scale, tag + ' crown gap ' + distance)
      }
    }
  }
})
