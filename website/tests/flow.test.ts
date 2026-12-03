import { test } from 'node:test'
import assert from 'node:assert/strict'
import { Canvas, Path2D, createCanvas } from '@napi-rs/canvas'
import { layout, travel, backdrop, visible } from '../src/site/layout'
import { Scene, cloudHandoff, landing } from '../src/site/scene'
import { titlePose } from '../src/site/title'
import { Tap } from '../src/site/touch'
import { Cast } from '../src/site/input'
import { filterProgress, Pages } from '../src/site/scroll'
import { pt, toward } from '../src/engine/math'
import { sprite } from '../src/engine/sprite'
import { sprites } from '../src/site/roster'
import { GazeShift, relaxed } from '../src/engine/motion'
import type { Eye } from '../src/engine/eyes'
Object.assign(globalThis, { Path2D, OffscreenCanvas: Canvas })
const xy = (a: { x: number; y: number }, b: { x: number; y: number }) =>
  Math.hypot(a.x - b.x, a.y - b.y)
function eyeGap(a: Eye, b: Eye) {
  const ra = a.frame,
    rb = b.frame
  return Math.max(
    xy(ra, rb),
    Math.abs(ra.a - rb.a),
    Math.abs(ra.b - rb.b),
    Math.abs(ra.c - rb.c),
    Math.abs(ra.d - rb.d)
  )
}
for (const [w, h] of [
  [1440, 900],
  [390, 844],
  [844, 390],
  [360, 640],
  [900, 900],
  [2560, 1440]
])
  test('连续、可倒放的构图 ' + w + '×' + h, () => {
    const ctx = createCanvas(1, 1).getContext(
      '2d'
    ) as unknown as CanvasRenderingContext2D
    const cast = new Cast(),
      scene = new Scene(ctx, cast),
      l = layout(w, h),
      time = 8.2
    const sample = (p: number) => {
      cast.frame()
      const eyes = scene.draw(l, p, time, 0, false)
      const title = Array.from({ length: 7 }, (_, i) => titlePose(l, p, i))
      const home = new Map<number, Eye[]>()
      if (p < 1)
        for (let id = 1; id < sprites.length; id++) {
          const pose = travel(l, id, p)
          if (visible(l, pose, pose.d))
            home.set(
              id,
              sprite(
                sprites[id],
                pose.frame,
                toward(pt(w * 0.78, h * 0.37), pose, l.scale),
                time,
                relaxed()
              ).eyes
            )
        }
      return { eyes, title, home, bg: backdrop(p) }
    }
    const forwards = Array.from({ length: 601 }, (_, i) => sample(i / 200))
    for (let i = 1; i < forwards.length; i++) {
      const a = forwards[i - 1],
        b = forwards[i]
      for (const k of [1, 3, 5])
        assert.ok(
          Math.abs(
            parseInt(a.bg.slice(k, k + 2), 16) -
              parseInt(b.bg.slice(k, k + 2), 16)
          ) <= 10
        )
      for (let j = 0; j < 2; j++)
        assert.ok(
          eyeGap(a.eyes[j], b.eyes[j]) < Math.max(w, h) * 0.036,
          '主形象眼位 ' + i
        )
      for (const [id, eyes] of a.home) {
        const next = b.home.get(id)
        if (next)
          eyes.forEach((e, j) =>
            assert.ok(eyeGap(e, next[j]) < Math.hypot(w, h) * 0.011)
          )
      }
      a.title.forEach((g, j) => {
        if (g.alpha * b.title[j].alpha > 0.001)
          assert.ok(xy(g, b.title[j]) < Math.max(w, h) * 0.035)
      })
    }
    for (let i = 600; i >= 0; i--)
      assert.deepEqual(sample(i / 200), forwards[i])
    const epsilon = 0.000001
    for (const cut of [1.5, 2.78]) {
      const left = sample(cut - epsilon),
        right = sample(cut + epsilon)
      left.eyes.forEach((e, i) => {
        assert.ok(eyeGap(e, right.eyes[i]) <= 2)
        assert.ok(Math.abs(e.lid - right.eyes[i].lid) < 0.0001)
      })
    }
    sample(1.5).eyes.forEach((eye, i) =>
      assert.ok(eyeGap(eye, cloudHandoff(l)[i]) <= 2)
    )
    sample(2.78).eyes.forEach((eye, i) =>
      assert.ok(
        eyeGap(eye, landing(l, 2.78, pt(), time, relaxed()).eyes[i]) <= 2
      )
    )
  })
test('60 Hz 和 120 Hz 的弹簧、小范围追随、大幅跳视及进度滤波', () => {
  function run(rate: number, distance: number) {
    const gaze = new GazeShift()
    let p = 0
    for (let i = 0; i < rate / 2; i++) {
      gaze.step(pt(distance, -0.05), 1 / rate)
      p = filterProgress(p, 1.79, 1 / rate)
    }
    return { point: gaze.point, p }
  }
  for (const distance of [0.1, 0.8]) {
    const a = run(60, distance),
      b = run(120, distance)
    assert.ok(xy(a.point, b.point) < 1e-10)
    assert.ok(Math.abs(a.p - b.p) < 1e-10)
  }
})
test('触屏轻点的总路程须小于 10px，总时间小于半秒', () => {
  const t = new Tap()
  t.start(pt(10, 20), 0)
  assert.equal(t.end(pt(19, 20), 0.499), true)
  t.start(pt(), 0)
  t.move(pt(12, 0))
  assert.equal(t.end(pt(), 0.2), false)
  t.start(pt(), 0)
  assert.equal(t.end(pt(10, 0), 0.2), false)
  t.start(pt(), 0)
  assert.equal(t.end(pt(), 0.5), false)
  t.start(pt(), 0)
  t.cancel()
  assert.equal(t.end(pt(), 0.1), false)
  t.start(pt(), 0)
  t.move(pt(6, 0))
  assert.equal(t.end(pt(), 0.2), false)
})
test('原生轮廓命中、惊醒、按住按钮、错开入睡', () => {
  const cast = new Cast(),
    ctx = createCanvas(100, 100).getContext(
      '2d'
    ) as unknown as CanvasRenderingContext2D
  const shape = new Path2D()
  shape.arc(40, 40, 20, 0, Math.PI * 2)
  cast.hits = [{ id: 8, path: shape, center: pt(40, 40) }]
  assert.equal(cast.hit(ctx, pt(60, 60)), undefined)
  assert.equal(cast.hit(ctx, pt(49, 48))?.id, 8)
  cast.sleepAt = 4
  assert.equal(cast.expression(0, 5, false).mood, 'sleeping')
  assert.notEqual(cast.expression(2, 5, false).mood, 'sleeping')
  cast.wake(8)
  assert.ok(['wide', 'relaxed'].includes(cast.expression(0, 8.1, false).mood))
  cast.cheer(10)
  assert.equal(cast.expression(0, 10.02, false).mood, 'squint')
  assert.equal(cast.expression(1, 10.02, false).mood, 'relaxed')
  for (const t of [12, 12.2, 12.5, 13]) cast.activate(13, pt(), t)
  assert.equal(cast.expression(13, 13.2, false).mood, 'squint')
})
test('每页停留七秒，播放一轮后回首页，输入会取消，减少动态效果关闭自动播放', () => {
  const classes = new Set<string>()
  Object.assign(globalThis, {
    scrollY: 0,
    innerHeight: 900,
    location: { hash: '' },
    document: {
      querySelector: () => ({ getBoundingClientRect: () => ({ height: 900 }) })
    },
    window: {
      scrollTo: ({ top }: { top: number }) => {
        Object.assign(globalThis, { scrollY: top })
      }
    }
  })
  const root = {
    classList: {
      add: (s: string) => classes.add(s),
      remove: (s: string) => classes.delete(s)
    }
  } as unknown as HTMLElement
  const run = (cancel: boolean, reduced: boolean) => {
    Object.assign(globalThis, { scrollY: 0 })
    const pages = new Pages(root, () => reduced)
    for (let i = 0; i < 65 * 60; i++) {
      pages.step(i / 60, 1 / 60)
      if (i === 6 * 60) assert.equal(pages.raw, 0)
      if (i === 15 * 60 && !reduced && !cancel)
        assert.equal(pages.destination, 1)
      if (i === 8 * 60 && cancel) pages.cancel()
    }
    assert.ok(!classes.has('driving'))
    return pages
  }
  const all = run(false, false)
  assert.equal(all.ended, true)
  assert.equal(all.raw, 0)
  const stopped = run(true, false)
  assert.equal(stopped.ended, false)
  assert.ok(stopped.raw > 0 && stopped.raw < 1)
  assert.equal(run(false, true).raw, 0)
})
