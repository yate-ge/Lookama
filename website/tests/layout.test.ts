import { test } from 'node:test'
import assert from 'node:assert/strict'
import { Canvas, Path2D, PathOp, createCanvas } from '@napi-rs/canvas'
import { backdrop, layout, travel } from '../src/site/layout'
import { titlePose } from '../src/site/title'
import { Scene } from '../src/site/scene'
import { Cast } from '../src/site/input'
import { sprites } from '../src/site/roster'
import { sprite } from '../src/engine/sprite'
import { relaxed } from '../src/engine/motion'
import { apply, pt, tau } from '../src/engine/math'
import glyphs from '../src/site/letter-contours.json'

Object.assign(globalThis, { Path2D, OffscreenCanvas: Canvas })

test('桌面和手机眼睛页画出甜甜圈的米色背景和莓红眼圈', () => {
  for (const [w, h] of [[1440, 900], [390, 844]]) {
    const ctx = createCanvas(w, h).getContext('2d')
    ctx.fillStyle = backdrop(2)
    ctx.fillRect(0, 0, w, h)
    const cast = new Cast()
    cast.frame()
    const eyes = new Scene(ctx as unknown as CanvasRenderingContext2D, cast)
      .draw(layout(w, h), 2, 8.2, 0, true)
    const pixel = (x: number, y: number) =>
      Array.from(ctx.getImageData(Math.floor(x), Math.floor(y), 1, 1).data)
    assert.deepEqual(pixel(0, 0), [237, 226, 208, 255])
    assert.equal(eyes.length, 2)
    for (const eye of eyes) {
      const rim = apply(eye.frame, 0.7, 0)
      const pupil = apply(eye.frame, eye.pupil.x, eye.pupil.y)
      assert.deepEqual(pixel(rim.x, rim.y), [240, 65, 103, 255])
      assert.notDeepEqual(pixel(pupil.x, pupil.y), pixel(rim.x, rim.y))
    }
  }
})

test('十种窗口尺寸下，静止页的眼睛与标题字形保持分离', () => {
  const ctx = createCanvas(1, 1).getContext(
    '2d'
  ) as unknown as CanvasRenderingContext2D
  const letters = glyphs.l.map((g) => new Path2D(g.d))
  for (const [w, h] of [
    [1440, 900],
    [390, 844],
    [360, 640],
    [844, 390],
    [620, 540],
    [840, 780],
    [1100, 950],
    [900, 900],
    [2560, 1440],
    [640, 1100]
  ]) {
    const frame = layout(w, h),
      cast = new Cast(),
      scene = new Scene(ctx, cast)
    for (const page of [0, 1, 2, 3]) {
      cast.frame()
      const eyes = page
        ? scene.draw(frame, page, 8.2, 0, true)
        : sprites.flatMap((s, i) =>
            frame.roster[i].d > 0
              ? sprite(s, travel(frame, i, 0).frame, pt(), 8.2, relaxed()).eyes
              : []
          )
      for (const { frame: e } of eyes) {
        for (let i = 0; i < letters.length; i++) {
          const g = titlePose(frame, page, i)
          for (let j = -1; j < 16; j++) {
            const x = j < 0 ? 0 : 0.95 * Math.cos((tau * j) / 16),
              y = j < 0 ? 0 : 0.95 * Math.sin((tau * j) / 16)
            const gx = (e.x + x * e.a + y * e.c - g.x) / g.k,
              gy = (g.y - e.y - x * e.b - y * e.d) / g.ky
            assert.equal(
              ctx.isPointInPath(letters[i], gx, gy),
              false,
              `${w}×${h}，第 ${page + 1} 页的第 ${i + 1} 个字母遮住眼睛`
            )
          }
        }
      }
    }
  }
})

test('云朵眼眶单调长大，飞行落点不碰下载按钮，闭眼时瞳孔已收回', () => {
  const ctx = createCanvas(1, 1).getContext(
    '2d'
  ) as unknown as CanvasRenderingContext2D
  for (const [w, h] of [
    [1440, 900],
    [390, 844],
    [360, 640],
    [320, 640],
    [844, 390],
    [900, 900],
    [2560, 1440]
  ]) {
    const l = layout(w, h),
      cast = new Cast(),
      scene = new Scene(ctx, cast)
    let previous: number[] = []
    for (let i = 200; i <= 600; i++) {
      const p = i / 200
      cast.frame()
      const eyes = scene.draw(l, p, 8.2, 0, false)
      if (p <= 2) {
        const radii = eyes.map((e) => Math.hypot(e.frame.a, e.frame.c))
        if (previous.length)
          radii.forEach((r, j) => assert.ok(r >= previous[j] - 0.001))
        previous = radii
      }
      if (p >= 2.2 && p <= 2.78) {
        const footer =
          h * (w > h ? 0.952 : 0.938) - 45 * Math.max(1, Math.min(1.5, l.scale))
        for (const eye of eyes) {
          const f = eye.frame
          assert.ok(f.y + Math.hypot(f.b, f.d) < footer)
          assert.ok(
            f.x - Math.hypot(f.a, f.c) >= 0 && f.x + Math.hypot(f.a, f.c) <= w
          )
          assert.equal(eye.pupilX, 0)
        }
      }
    }
  }
})
test('玩偶页两行标题的实际字形高度和行距', () => {
  for (const [w, h, lookTop, lookBottom, amaTop, amaBottom] of [
    [1440, 900, 265, 426, 489, 597],
    [390, 844, 149, 240, 275, 344]
  ]) {
    const l = layout(w, h)
    const ink = (first: number, last: number) => {
      const boxes = glyphs.l.slice(first, last).map((g, j) => {
        const pose = titlePose(l, 3, first + j)
        const [, y0, , y1] = new Path2D(g.d).computeTightBounds()
        return [pose.y - y1 * pose.ky, pose.y - y0 * pose.ky]
      })
      return [
        Math.min(...boxes.map((b) => b[0])),
        Math.max(...boxes.map((b) => b[1]))
      ]
    }
    const actual = [...ink(0, 4), ...ink(4, 7)],
      wanted = [lookTop, lookBottom, amaTop, amaBottom]
    actual.forEach((y, i) => assert.ok(Math.abs(y - wanted[i]) < 0.02))
  }
})

test('窄屏悬浮期间，十二个角色、标题和底部页码的真实轮廓分离', () => {
  const ctx = createCanvas(1, 1).getContext(
    '2d'
  ) as unknown as CanvasRenderingContext2D
  for (const [w, h] of [
    [320, 640],
    [360, 640],
    [390, 844]
  ]) {
    const l = layout(w, h),
      cast = new Cast(),
      scene = new Scene(ctx, cast),
      title = new Path2D(),
      dots = new Path2D()
    glyphs.l.forEach((g, i) => {
      const p = titlePose(l, 0, i)
      title.addPath(new Path2D(g.d), {
        a: p.k,
        b: 0,
        c: 0,
        d: -p.ky,
        e: p.x,
        f: p.y
      })
    })
    for (let i = 0; i < 4; i++) {
      const x = w / 2 + (i - 1.5) * 21,
        y = h * 0.974 - 18
      dots.moveTo(x + 6, y)
      dots.arc(x, y, 6, 0, tau)
    }
    for (let t = 0; t <= 30; t += 0.5) {
      cast.frame()
      scene.draw(l, 0, t, 0.5, false)
      const shapes = [
        ...cast.hits.map((h) => h.path as unknown as Path2D),
        title,
        dots
      ]
      for (let i = 0; i < shapes.length; i++)
        for (let j = i + 1; j < shapes.length; j++) {
          const [x0, y0, x1, y1] = new Path2D(shapes[i])
            .op(shapes[j], PathOp.Intersect)
            .computeTightBounds()
          assert.ok(
            x1 - x0 < 0.01 || y1 - y0 < 0.01,
            w + ' px, outlines ' + i + '/' + j + ' at ' + t + ' s'
          )
        }
    }
  }
})
