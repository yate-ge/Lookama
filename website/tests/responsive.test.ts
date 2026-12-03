import './frames'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { createCanvas, Path2D, PathOp, StrokeJoin } from '@napi-rs/canvas'
import { layout } from '../src/site/layout'
import { Scene, landing } from '../src/site/scene'
import { relaxed } from '../src/engine/motion'
import { Cast } from '../src/site/input'
import { mobile, desktop } from '../src/site/roster'
import { ResizeRoster } from '../src/site/resize-roster'
import { noInsets } from '../src/site/home-layout'
import { Marbles } from '../src/site/marbles'
import { pt } from '../src/engine/math'
import { titlePose } from '../src/site/title'
import glyphs from '../src/site/letter-contours.json'
import { reviewSizes as named } from './viewports'
const ctx = createCanvas(1, 1).getContext(
  '2d'
) as unknown as CanvasRenderingContext2D
ctx.scale(0.001, 0.001)
const letters = glyphs.l.map((g) => new Path2D(g.d))
type Ink = { shape: Path2D; bounds: number[]; name: string }
function ink(shape: Path2D, name: string): Ink {
  shape = new Path2D(shape).simplify()
  return { shape, name, bounds: shape.computeTightBounds() }
}
function word(l: ReturnType<typeof layout>, page: number) {
  const path = new Path2D()
  letters.forEach((g, i) => {
    const p = titlePose(l, page, i)
    path.addPath(g, { a: p.k, b: 0, c: 0, d: -p.ky, e: p.x, f: p.y })
  })
  return ink(path, 'title')
}
function checkGap(a: Ink, b: Ink, gap: number, where: string) {
  const [x, y, X, Y] = a.bounds,
    [x2, y2, X2, Y2] = b.bounds
  if (
    Math.hypot(Math.max(0, x - X2, x2 - X), Math.max(0, y - Y2, y2 - Y)) > gap
  )
    return
  const thick = new Path2D(a.shape).stroke({
    width: gap * 2,
    join: StrokeJoin.Round
  })
  const overlap = thick.op(b.shape, PathOp.Intersect)
  assert.equal(
    overlap.toSVGString().length,
    0,
    where +
      ' / ' +
      a.name +
      ' ' +
      b.name +
      ' gap ' +
      gap +
      ' bounds ' +
      JSON.stringify([a.bounds, b.bounds, overlap.computeTightBounds()])
  )
  assert.equal(
    new Path2D(a.shape).op(b.shape, PathOp.Intersect).toSVGString().length,
    0,
    where + ' overlap'
  )
}
function stage(w: number, h: number, safe = noInsets) {
  const l = layout(w, h, safe),
    cast = new Cast(),
    scene = new Scene(ctx, cast)
  const controls = l.plan.boxes.slice(4).map((b, i) => {
    const p = new Path2D()
    p.rect(b.x, b.y, b.w, b.h)
    return ink(p, 'control' + i)
  })
  return { l, cast, scene, controls, statics: [word(l, 0), ...controls] }
}
function check(s: ReturnType<typeof stage>, t: number) {
  const { l, cast, scene, statics } = s
  const where = l.w + '×' + l.h + ' at ' + t
  cast.frame()
  scene.draw(l, 0, t, 1 / 60, false)
  const shapes = cast.hits.map((h) =>
    ink(h.path as unknown as Path2D, 'sprite' + h.id)
  )
  assert.ok(shapes.length >= 10, where + ' sprites')
  shapes.forEach((a, i) => {
    assert.ok(
      a.bounds[0] >= 0 &&
        a.bounds[1] >= 0 &&
        a.bounds[2] <= l.w &&
        a.bounds[3] <= l.h,
      where + ' outside ' + a.name
    )
    for (const b of shapes.slice(i + 1)) checkGap(a, b, 16 * l.scale, where)
    for (const b of statics) checkGap(a, b, 12 * l.scale, where)
  })
}
test('首页的真实轮廓、控件、屏边和 1px 尺寸连续性，全范围步长 40', () => {
  for (let w = 320; w <= 2560; w += 40)
    for (let h = 360; h <= 1440; h += 40) {
      const s = stage(w, h)
      check(s, 4.2)
      if (w / h >= 0.9 && w / h <= 1.3)
        assert.ok(s.l.titles[0].width >= 0.52 * w)
      assert.ok(s.l.roster.every((r) => r.d <= s.l.roster[0].d))
      for (const [ww, hh] of [
        [w + 1, h],
        [w, h + 1]
      ]) {
        const l = layout(ww, hh)
        if (s.l.plan.phone !== l.plan.phone) continue
        s.l.roster.forEach((p, i) => {
          const q = l.roster[i]
          if (p.d && q.d)
            assert.ok(
              Math.hypot(p.x - q.x, p.y - q.y) <= 4 && Math.abs(p.d - q.d) <= 4,
              w + '×' + h + ' id ' + i
            )
        })
      }
    }
})
test('指定视口漂浮、追踪和点击的 30 秒内保有轮廓间距', () => {
  let sawImpact = false
  for (const [w, h] of [...named, [390, 844], [1440, 900]]) {
    const s = stage(w, h)
    let seed = 37
    s.cast.marbles = new Marbles(
      () => (seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 2 ** 32
    )
    for (let tick = 0; tick <= 120; tick++) {
      const t = tick / 4,
        id = tick % 13
      s.cast.pointer = pt(
        (w * (1 + Math.sin(t * 0.8))) / 2,
        (h * (1 + Math.cos(t * 0.9))) / 2
      )
      if (tick % 4 === 0) s.cast.activate(id, s.l.roster[id], t, s.l.scale)
      const word = s.l.titles[0]
      if (tick % 8 === 0)
        s.cast.marbles.launch(
          pt(word.x + 0.3 * word.width, word.y + 0.1 * word.width),
          s.l.marbleScale
        )
      s.scene.titleMoving = tick % 8 < 3
      check(s, t)
      s.cast.advanceBalls(0.25, s.l, t, 0, false)
      sawImpact ||= s.l.roster.some(
        (_, i) => s.cast.kick(i, t + 0.06).turn !== 0
      )
    }
  }
  assert.ok(sawImpact)
})
test('确认稿的锚点与直径，以及跨构图时多出的角色渐隐', () => {
  for (const [w, h, ref] of [
    [390, 844, mobile],
    [1440, 900, desktop]
  ] as const) {
    const s = stage(w, h),
      l = s.l
    s.cast.frame()
    s.scene.draw(l, 0, 8.2, 0, true)
    for (const hit of s.cast.hits) {
      const [x, y] = ref[hit.id]
      assert.ok(
        Math.hypot(hit.center.x - x, hit.center.y - y) <= Math.min(w, h) * 0.01
      )
    }
    const title = l.titles[0],
      [tx, ty, tw] = w === 390 ? [24, 386, 312] : [226, 352, 1000]
    assert.ok(
      Math.hypot(title.x - tx, title.y - ty) <= Math.min(w, h) * 0.01 &&
        Math.abs(title.width - tw) <= Math.min(w, h) * 0.01
    )
    l.roster.forEach((s, i) => {
      const [x, y, d] = ref[i]
      assert.ok(
        Math.hypot(s.x - x, s.y - y) <= Math.min(w, h) * 0.01 + 0.001 &&
          Math.abs(s.d - d) <= Math.min(w, h) * 0.01
      )
    })
  }
  const a = layout(1001, 1000),
    b = layout(1000, 1000),
    motion = new ResizeRoster(a)
  motion.resize(b, 2)
  assert.equal(motion.sample(2).opacity?.[9], 1)
  assert.ok(Math.abs(motion.sample(2.15).opacity![9] - 0.5) < 0.001)
  assert.equal(motion.sample(2.31), b)
})
test('全范围大形象的脸与字、字与按钮留白，双眼和奶娃的眼眶完整在屏内', () => {
  for (let w = 320; w <= 2560; w += 40)
    for (let h = 360; h <= 1440; h += 40) {
      const { l, cast, scene, controls } = stage(w, h)
      for (const gaze of [
        pt(),
        pt(-0.67, 0.67),
        pt(0.67, -0.67),
        pt(-0.67, -0.67),
        pt(0.67, 0.67)
      ]) {
        cast.aim = () => gaze
        cast.head = () => gaze
        for (const page of [1, 2, 3]) {
          cast.frame()
          const eyes = scene.draw(l, page, 8.2, 1, true)
          const title = word(l, page),
            label = w + '×' + h + ' page ' + (page + 1)
          checkGap(title, controls[1], 12 * l.scale, label)
          if (page === 3) {
            const face = landing(l, 3, gaze, 8.2, relaxed()).f
            const mouth = ink(face.mouth as unknown as Path2D, 'mouth')
            checkGap(title, mouth, 12 * l.scale, label)
            checkGap(mouth, controls[1], 12 * l.scale, label)
          }
          for (const { frame: f } of eyes) {
            const circle = new Path2D()
            circle.arc(0, 0, 1, 0, Math.PI * 2)
            const path = new Path2D()
            path.addPath(circle, {
              a: f.a,
              b: f.b,
              c: f.c,
              d: f.d,
              e: f.x,
              f: f.y
            })
            const eye = ink(path, 'eye')
            checkGap(title, eye, 12 * l.scale, label)
            if (page >= 2) {
              const [x, y, X, Y] = eye.bounds
              assert.ok(
                x >= 0 && y >= 0 && X <= w && Y <= h,
                label + ' ' + eye.bounds
              )
              checkGap(eye, controls[1], 12 * l.scale, label)
            }
          }
        }
      }
    }
})
test('连续拖动不会重新开始淡出，跨越方形后 0.3 秒恢复完整的间距约束', () => {
  const resize = new ResizeRoster(layout(1001, 1000))
  resize.resize(layout(1000, 1000), 0)
  for (let i = 1; i < 19; i++) resize.resize(layout(1000 - i, 1000), i / 60)
  assert.equal(resize.sample(0.31).contactStrength, 1)
  assert.equal(resize.sample(0.31).opacity?.[9] ?? 0, 0)
})

test('刘海和底部安全区改变后，角色仍与真实控件位置分离', () => {
  const safe = { top: 59, right: 0, bottom: 34 }
  for (const [w, h] of [
    [390, 844],
    [320, 568],
    [844, 390]
  ]) {
    const s = stage(w, h, w > h ? { ...safe, right: 59, top: 0 } : safe)
    check(s, 8.2)
    assert.ok(s.l.plan.boxes[5].y + s.l.plan.boxes[5].h <= h - safe.bottom + 1)
  }
})

test('点名宽高沿两轴逐像素拖动，同一构图内单步不超过 4px', (t) => {
  let largest = 0,
    location = '',
    fail = 0,
    switches = 0
  function check(a: ReturnType<typeof layout>, b: ReturnType<typeof layout>) {
    if (
      a.plan.phone !== b.plan.phone ||
      a.roster.some((r, i) => !!r.d !== !!b.roster[i].d)
    ) {
      switches++
      return
    }
    a.roster.forEach((s, i) => {
      const t = b.roster[i]
      if (!s.d) return
      const dist = Math.max(
        Math.hypot(t.x - s.x, t.y - s.y),
        Math.abs(t.d - s.d)
      )
      if (dist > 4) fail++
      if (dist > largest) {
        largest = dist
        location = a.w + '×' + a.h + ' → ' + b.w + '×' + b.h + ' /' + i
      }
    })
  }
  for (const h of new Set(named.map((r) => r[1]))) {
    let a = layout(320, h)
    for (let w = 321; w <= 2560; w++) {
      const b = layout(w, h)
      check(a, b)
      a = b
    }
  }
  for (const w of new Set(named.map((r) => r[0]))) {
    let a = layout(w, 360)
    for (let h = 361; h <= 1440; h++) {
      const b = layout(w, h)
      check(a, b)
      a = b
    }
  }
  assert.equal(fail, 0, location + ' · ' + largest + 'px')
  t.diagnostic(
    'maximum ' +
      largest.toFixed(3) +
      'px outside ' +
      switches +
      ' topology or roster changes'
  )
})
