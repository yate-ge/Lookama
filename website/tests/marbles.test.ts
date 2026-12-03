import { test } from 'node:test'
import assert from 'node:assert/strict'
import { pt, tau } from '../src/engine/math'
import { Marbles, marbleContact, type Collider } from '../src/site/marbles'
import { Confetti } from '../src/site/confetti'

const quiet = { hit() {}, near() {} }
const tick = 1 / 240
test('重力产生抛物线，底边的反弹逐次衰减，滚动停稳后延迟淡出', () => {
  const marbles = new Marbles(() => 0.75)
  marbles.launch(pt(720, 450), 1)
  const b = marbles.balls[0],
    energy = () =>
      0.5 * (b.velocity.x ** 2 + b.velocity.y ** 2) + 1800 * (883 - b.at.y)
  assert.equal(b.velocity.y, -1000)
  b.velocity.x = 180
  let previous = energy(),
    wasRising = true,
    turned = false,
    rolled = false,
    stopped = -1,
    previousBounce = Infinity,
    bounces = 0
  for (let i = 0; i < 240 * 9 && marbles.balls.length; i++) {
    marbles.step(tick, 1440, 900, 1, [], quiet)
    assert.ok(energy() <= previous + 0.00001)
    previous = energy()
    if (wasRising && b.velocity.y > 0) turned = true
    if (!wasRising && b.velocity.y < 0) {
      assert.ok(-b.velocity.y < previousBounce)
      previousBounce = -b.velocity.y
      bounces++
    }
    wasRising = b.velocity.y < 0
    if (b.grounded && b.velocity.x) rolled = true
    if (b.grounded && !b.velocity.x && stopped < 0) stopped = b.age
  }
  assert.ok(turned && rolled && bounces > 6 && stopped >= 0)
  assert.ok(Math.abs(b.age - stopped - 0.4) <= tick + 0.000001)
  assert.equal(b.fadeTime, 0.6)
  marbles.step(0.4, 1440, 900, 1, [], quiet)
  assert.equal(marbles.fading.length, 1)
  marbles.step(0.2, 1440, 900, 1, [], quiet)
  assert.equal(marbles.fading.length, 0)
})
test('达到八秒与挤出都触发 0.35 秒淡出，淡出后不再参与碰撞和视线', () => {
  const m = new Marbles(() => 0.25)
  m.launch(pt(200, 200), 1)
  m.step(8, 1440, 200000, 1, [], quiet)
  assert.equal(m.balls.length, 0)
  assert.equal(m.fading[0].fadeTime, 0.35)
  assert.equal(m.nearest(pt()), undefined)
  m.step(0.35, 1440, 200000, 1, [], quiet)
  assert.equal(m.fading.length, 0)
  for (let i = 0; i < 9; i++) m.launch(pt(200 + i, 200), 1)
  assert.equal(m.balls.length, 8)
  assert.equal(m.fading[0].source.x, 200)
})
test('两只精灵之间的球受挤侧向变窄，靠重力滑出狭缝', () => {
  const circle = (id: number, x: number): Collider => ({
    id,
    center: pt(x, 200),
    radius: 45,
    loops: [
      Array.from({ length: 96 }, (_, i) =>
        pt(
          x + 45 * Math.cos((i * tau) / 96),
          200 + 45 * Math.sin((i * tau) / 96)
        )
      )
    ]
  })
  const sprites = [circle(0, 230), circle(1, 330)]
  const m = new Marbles(() => 0.25)
  m.launch(pt(280, 165), 1)
  const b = m.balls[0]
  b.velocity = pt()
  let escaped = false
  for (let i = 0; i < 5 / tick; i++) {
    m.step(tick, 680, 500, 1, sprites, quiet)
    for (const c of sprites)
      assert.ok(marbleContact(b, c).distance >= b.r - 0.12)
    if (b.at.y > 265) {
      escaped = true
      break
    }
  }
  assert.ok(escaped)
})
test('彩带数量、配色、发射扇形、寿命、退场和 60/120Hz 位置', () => {
  const rng = () => {
    let seed = 2091
    return () =>
      (seed = (Math.imul(1664525, seed) + 1013904223) >>> 0) / 2 ** 32
  }
  for (const mobile of [true, false]) {
    const c = new Confetti(rng())
    c.burst(pt(17, 29), 0.8, 1, mobile)
    assert.ok(
      c.pieces.length >= (mobile ? 10 : 16) &&
        c.pieces.length <= (mobile ? 12 : 20)
    )
    assert.equal(c.pieces.filter((p) => p.kind === 'ribbon').length, 2)
    for (const p of c.pieces) {
      assert.ok(
        Math.abs(p.angle - 0.8) <= (55 * Math.PI) / 180 &&
          p.speed >= 350 &&
          p.speed <= 800
      )
      assert.ok(p.life >= 1.1 && p.life <= 1.7)
      assert.deepEqual(c.position(p), pt(17, 29))
    }
    c.step(1.71)
    assert.equal(c.pieces.length, 0)
  }
  const run = (hz: number) => {
    const m = new Marbles(rng())
    m.launch(pt(), 1)
    for (let i = 0; i < hz; i++) m.step(1 / hz, 1440, 900, 1, [], quiet)
    return m.confetti.pieces.map((p) => m.confetti.position(p))
  }
  assert.deepEqual(run(60), run(120))
  const c = new Confetti(rng())
  for (let i = 0; i < 30; i++) c.burst(pt(i, 0), 0, 1, false)
  assert.equal(c.pieces.length, 200)
  c.step(0.09)
  assert.equal(c.pieces.length, 200)
  c.leave()
  c.step(0.36)
  assert.equal(c.pieces.length, 0)
})

test('退场保留可见球，以渐快曲线淡到透明并缩向七成', async () => {
  const { createCanvas } = await import('@napi-rs/canvas')
  const c = createCanvas(160, 160),
    ctx = c.getContext('2d')
  const m = new Marbles(() => 0)
  m.launch(pt(80, 80), 1)
  const b = m.balls[0]
  b.age = 1
  m.confetti.pieces = []
  m.leave()
  function sample() {
    ctx.clearRect(0, 0, 160, 160)
    m.draw(ctx as unknown as CanvasRenderingContext2D, 1)
    const row = ctx.getImageData(0, 80, 160, 1).data
    let width = 0
    for (let x = 0; x < 160; x++) if (row[x * 4 + 3] > 1) width++
    return { alpha: row[80 * 4 + 3], width }
  }
  const start = sample()
  assert.equal(start.alpha, 255)
  m.step(0.175, 160, 160, 1, [], quiet)
  const middle = sample()
  assert.ok(Math.abs(middle.alpha - 191) <= 1 && middle.width < start.width)
  m.step(0.15, 160, 160, 1, [], quiet)
  const end = sample()
  assert.ok(
    end.alpha > 0 &&
      end.alpha < 45 &&
      Math.abs(end.width / start.width - 0.7) < 0.1
  )
  m.step(0.025, 160, 160, 1, [], quiet)
  assert.equal(sample().alpha, 0)
})
test('彩带展开时桌面纸条 7×22、方片 9×9，窄屏纸条至少 5×15', async () => {
  const { createCanvas } = await import('@napi-rs/canvas')
  for (const mobile of [false, true]) {
    const scale = mobile ? 0.38 : 1,
      c = new Confetti(() => 0)
    c.burst(pt(30, 30), (55 * Math.PI) / 180, scale, mobile)
    for (const [kind, width, height] of [
      ['strip', 7, 22],
      ['square', 9, 9]
    ] as const) {
      const canvas = createCanvas(240, 240),
        ctx = canvas.getContext('2d')
      ctx.scale(4, 4)
      const piece = c.pieces.find((p) => p.kind === kind)!
      const old = c.pieces
      c.pieces = [piece]
      c.draw(ctx as unknown as CanvasRenderingContext2D, 1)
      c.pieces = old
      const data = ctx.getImageData(0, 0, 240, 240).data
      let x0 = 240,
        y0 = 240,
        x1 = 0,
        y1 = 0
      for (let y = 0; y < 240; y++)
        for (let x = 0; x < 240; x++)
          if (data[4 * (y * 240 + x) + 3] > 60) {
            x0 = Math.min(x0, x)
            y0 = Math.min(y0, y)
            x1 = Math.max(x1, x)
            y1 = Math.max(y1, y)
          }
      const k = mobile ? 5 / 7 : 1
      assert.ok(
        Math.abs((x1 - x0 + 1) / 4 - k * width) <= 1 &&
          Math.abs((y1 - y0 + 1) / 4 - k * height) <= 1,
        JSON.stringify({ kind, mobile, x0, x1, y0, y1 })
      )
    }
  }
})
