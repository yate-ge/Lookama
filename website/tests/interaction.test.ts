import { test } from 'node:test'
import assert from 'node:assert/strict'
import { pt } from '../src/engine/math'
import { Marbles, boundary, type Collider } from '../src/site/marbles'
import { selectLanguage, downloadWidths } from '../src/site/strings'
import { Cast } from '../src/site/input'
import { layout } from '../src/site/layout'
const obstacle: Collider = {
  id: 8,
  center: pt(300, 150),
  radius: 80,
  loops: [[pt(250, 220), pt(275, 70), pt(350, 130), pt(340, 220)]]
}
test('语言选择尊重有效的 URL，其次是系统顺序，最后用英文', () => {
  for (const [query, langs, result] of [
    ['?lang=zh', ['en-US'], 'zh'],
    ['?lang=en', ['zh-Hant'], 'en'],
    ['?lang=ko', ['fr', 'zh-TW', 'en-US'], 'zh'],
    ['', ['ja', 'en-GB', 'zh-Hans'], 'en'],
    ['', ['ZH-CN'], 'zh'],
    ['', [], 'en'],
    ['?lang=', ['de'], 'en']
  ] as const)
    assert.equal(selectLanguage(query, langs), result)
})
test('两种语言在 320、360、390、1440 宽的按钮同排，英文手机总宽 361', () => {
  for (const w of [320, 360, 390, 1440])
    for (const english of [true, false]) {
      const { mac, store, gap } = downloadWidths(w, english)
      assert.ok(mac + store + gap <= w - 20)
      assert.ok(mac > (english ? 145 : 110) && store >= 110)
      if (w === 390 && english) assert.equal(mac + store + gap, 361)
    }
})
test('弹珠按同一物理步进，沿斜边反弹，接近只触发一次，墙和角色均不会穿过', () => {
  function run(rate: number) {
    const balls = new Marbles(() => 0),
      impacts: string[] = [],
      near: number[] = []
    balls.launch(pt(64, 140), 1)
    for (let i = 0; i < rate * 2; i++) {
      balls.step(
        1 / rate,
        600,
        340,
        1,
        [
          obstacle,
          {
            ...obstacle,
            id: 9,
            center: pt(3000, 2000),
            loops: obstacle.loops.map((loop) =>
              loop.map((p) => pt(p.x + 2700, p.y + 1850))
            )
          }
        ],
        {
          hit: (id, m) => impacts.push(id + ' ' + m),
          near: (id, _, first) => {
            if (first) near.push(id)
          }
        }
      )
      for (const b of balls.balls) {
        assert.ok(
          b.at.x >= b.r &&
            b.at.x <= 600 - b.r &&
            b.at.y >= b.r &&
            b.at.y <= 340 - b.r
        )
        assert.ok(boundary(b.at, obstacle.loops).distance >= b.r - 0.0001)
      }
    }
    assert.deepEqual(near, [8])
    assert.ok(impacts.length >= 1)
    return balls.balls.map(({ at, velocity, rebounds }) => ({
      at,
      velocity,
      rebounds
    }))
  }
  assert.deepEqual(run(60), run(120))
})
test('冲击重选表情，统计约各一半', () => {
  let seed = 7403,
    angry = 0,
    dizzy = 0
  const rng = () => {
    seed = (Math.imul(1664525, seed) + 1013904223) >>> 0
    return seed / 2 ** 32
  }
  for (let i = 0; i < 2500; i++) {
    let calls = 0
    const balls = new Marbles(() => (calls++ ? rng() : 0))
    balls.launch(pt(215, 140), 1)
    balls.step(0.1, 600, 340, 1, [obstacle], {
      near() {},
      hit: (_, m) => {
        if (m === 'annoyed') angry++
        else if (m === 'dizzy') dizzy++
      }
    })
  }
  assert.equal(angry + dizzy, 2500)
  assert.ok(Math.abs(angry / 2500 - 0.5) < 0.035)
})
test('第九个球替换最早的，离开首页或减少动态效果会清空', () => {
  const cast = new Cast(),
    l = layout(390, 844)
  for (let i = 0; i < 9; i++)
    cast.marbles.launch(pt(100 + i, 100), l.marbleScale)
  assert.equal(cast.marbles.balls.length, 8)
  assert.equal(cast.marbles.balls[0].source.x, 101)
  assert.ok(
    cast.marbles.balls[0].r * 2 >= 20 && cast.marbles.balls[0].r * 2 <= 24
  )
  cast.advanceBalls(1 / 60, l, 1, 0.5, false)
  assert.equal(cast.marbles.balls.length, 0)
  cast.marbles.launch(pt(), 1)
  cast.advanceBalls(0, l, 2, 0, true)
  assert.equal(cast.marbles.balls.length, 0)
})
test('悬停和键盘焦点保持开心并冒一次心，换按钮不重来，按下再冒，触屏延迟恢复', () => {
  const cast = new Cast()
  cast.setJoy(pt(20, 20), 2)
  for (let id = 0; id < 15; id++) {
    assert.equal(cast.reaction(id, 2.13)?.mood, 'squint')
    assert.equal(cast.reaction(id, 2.13)?.symbol, 'heart')
    assert.equal(cast.reaction(id, 15)?.symbol, undefined)
  }
  cast.setJoy(undefined, 15)
  cast.setJoy(pt(60, 60), 15.01)
  assert.equal(cast.reaction(0, 15.011)?.mood, 'squint')
  assert.equal(cast.reaction(0, 15.14)?.symbol, undefined)
  cast.cheer(16)
  for (let id = 0; id < 15; id++)
    assert.equal(cast.reaction(id, 16.13)?.symbol, 'heart')
  cast.setJoy(undefined, 18, 0.8)
  assert.equal(cast.reaction(0, 18.7)?.mood, 'squint')
  assert.equal(cast.reaction(0, 18.81), undefined)
})
