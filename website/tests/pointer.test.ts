import { test } from 'node:test'
import assert from 'node:assert/strict'
import { pairPose } from '../src/engine/pair-pose'
import { MouseInteraction, PointerPath } from '../src/interaction/mouse'
import { GazeRandom } from '../src/interaction/random'
import { Responses } from '../src/interaction/responses'
import { color, pt, smooth } from '../src/engine/math'
import { GazeShiftBlink, feeling } from '../src/engine/motion'
import { backdrop, backgrounds, layout } from '../src/site/layout'
import { contrast, downloadColors } from '../src/site/download-colors'
import { Cast } from '../src/site/input'

const symbols = [
  '',
  'exclamation',
  'question',
  'surprisedQuestion',
  'heart',
  'sparkle',
  'puff',
  'z',
  'snores',
  'dots',
  'steam',
  'stars'
]
const oracle = {
  poke: {
    hash: 3020677465,
    phases:
      '0 eager, 36 wild, 214 bored, 399 angry, 473 ignoring, 1525 peeking, 1549 ignoring, 1614 calm'
  },
  shake: {
    hash: 548766253,
    phases:
      '0 calm, 16 eager, 52 wild, 112 behind, 167 dizzy, 280 eager, 317 wild, 377 behind, 418 dizzy, 534 calm'
  }
}
for (const mode of ['poke', 'shake'] as const)
  test('Swift seeded pointer replay: ' + mode, () => {
    const m = new MouseInteraction(73n),
      transitions: string[] = []
    let hash = 2166136261,
      phase = ''
    for (let tick = 0; tick <= 2160; tick++) {
      const now = tick / 60
      if (mode === 'poke' && tick <= 600 && tick % 15 === 0)
        m.click(pt(12, 9), now, true)
      if (mode === 'shake' && tick <= 450 && tick % 8 === 0)
        m.sample(pt(tick % 16 === 0 ? 90 : 10, 60), now, false, true)
      const pose = m.pose(now)
      if (phase !== m.teasing.phase) {
        phase = m.teasing.phase
        transitions.push(tick + ' ' + phase)
      }
      if (tick < 10) continue
      const q = (v: number) => Math.sign(v) * Math.round(Math.abs(v) * 1e5)
      const bytes =
        [
          pose.mood,
          pose.variant,
          symbols.indexOf(pose.symbol ?? ''),
          q(pose.intensity),
          +pose.absolute,
          q(pose.point.x),
          q(pose.point.y)
        ].join(',') + ';'
      for (const c of bytes)
        hash = Math.imul(hash ^ c.charCodeAt(0), 16777619) >>> 0
    }
    assert.equal(transitions.join(', '), oracle[mode].phases)
    assert.equal(hash, oracle[mode].hash)
  })
test('首次跟随、重新进入、停留和触屏注视使用独立的时钟', () => {
  const m = new MouseInteraction(1n),
    point = pt(10, 42)
  m.sample(point, 1, false, true)
  assert.deepEqual(m.pose(1).point, point)
  assert.equal(m.pose(2.799).kind, 'follow')
  assert.equal(m.pose(2.8).kind, 'idle')
  m.sample(pt(11, 42), 3, false, true)
  assert.equal(m.pose(3).kind, 'follow')
  m.leave()
  assert.equal(m.pose(3).kind, 'idle')
  m.sample(point, 4, false, true)
  assert.equal(m.pose(4.159).kind, 'idle')
  assert.equal(m.pose(4.16).kind, 'follow')
  m.sample(point, 5, true, false, true)
  m.holdTouch(7)
  assert.deepEqual(m.pose(6.999).point, point)
  assert.equal(m.pose(7).kind, 'idle')
})
test('两张抽签表按权重选择，分别记连续次数，精神影响延迟和强度', () => {
  const counts = [0, 0, 0],
    beside = [0, 0, 0]
  for (let seed = 0; seed < 10000; seed++) {
    const r = new Responses(new GazeRandom(BigInt(seed)))
    counts[r.draw('tapOnBody').variant]++
    beside[r.draw('tapBeside').variant]++
  }
  for (const [count, weight] of [
    [counts[0], 0.5],
    [counts[1], 0.3],
    [counts[2], 0.2],
    [beside[2], 0.4]
  ])
    assert.ok(Math.abs(count / 10000 - weight) < 0.015)
  const r = new Responses(new GazeRandom(221n))
  for (const trigger of ['tapBeside', 'tapOnBody'] as const) {
    const history: number[] = []
    for (let i = 0; i < 4000; i++) {
      const v = r.draw(trigger).variant
      assert.ok(v !== history.at(-1) || v !== history.at(-2))
      history.push(v)
    }
  }
  for (const liveliness of [0, 0.5, 1]) {
    r.liveliness = liveliness
    assert.ok(Math.abs(r.delay - (0.15 - 0.1 * liveliness)) < 1e-12)
  }
})
test('空白点按在延迟后倾头或好奇看，持续 0.65 秒，标记可独立播完', () => {
  let questions = 0
  for (let seed = 0; seed < 4096; seed++) {
    const m = new MouseInteraction(BigInt(seed))
    m.click(pt(2, 3), 1, false)
    const start = 1 + m.responses.delay
    assert.ok(start >= 1.05 && start <= 1.15)
    assert.equal(m.pose(start - 0.00001).mood, 'relaxed')
    const p = m.pose(start)
    assert.equal(p.mood, 'wide')
    assert.deepEqual(p.point, pt(2, 3))
    assert.ok([1, 2].includes(p.variant))
    assert.equal(p.symbol, p.variant === 2 ? 'question' : undefined)
    if (p.symbol) questions++
    assert.equal(m.pose(start + 0.64999).mood, 'wide')
    assert.notEqual(m.pose(start + 0.65001).mood, 'wide')
  }
  assert.ok(Math.abs(questions / 4096 - 0.4) < 0.035)
})
test('单次晃动至少折返 22 点，直线、隔太久、手拖或范围外的移动不算', () => {
  const path = new PointerPath()
  assert.equal(path.move(pt(), 0), false)
  assert.equal(path.move(pt(50, 0), 0.1), false)
  assert.equal(path.move(pt(29, 0), 0.2), false)
  assert.equal(path.move(pt(28, 0), 0.3), true)
  assert.equal(path.move(pt(70, 0), 1), false)
  for (const dragging of [true, false]) {
    const m = new MouseInteraction(8n)
    for (let i = 0; i < 90; i++)
      m.sample(pt(80 * (i % 2), 10), i / 8, dragging, dragging)
    assert.equal(m.teasing.phase, 'calm')
  }
})
test('精灵、双眼和奶娃收到各自的点按变体，旁观者 420 点以外只看', () => {
  for (const id of [0, 13, 14]) {
    const activeVariants = new Set<number>()
    for (let i = 0; i < 48; i++) {
      const c = new Cast(BigInt(i))
      const hit = (id: number, x: number) => ({
        id,
        center: pt(x, 20),
        path: {} as Path2D
      })
      c.hits = [hit(id, 100), hit(1, 520), hit(2, 521)]
      c.activate(id, pt(110, 26), 2)
      const f = c.expression(id, 2.19, false)
      assert.equal(f.mood, 'squint')
      activeVariants.add(f.variant!)
      assert.ok(f.intensity! > 0 && f.intensity! < 1)
      assert.equal(c.expression(1, 2.19, false).mood, 'wide')
      assert.equal(c.expression(2, 2.19, false).mood, 'relaxed')
      if (id === 13 && f.variant === 2) assert.ok(pairPose(f).pv > 0.9)
      else if (id !== 13) assert.equal(f.variant === 2, f.visual === 'wide')
      const movement = feeling(f)
      if (f.variant === 1) assert.notEqual(movement.tilt, 0)
      if (f.variant === 0) assert.ok(movement.lift < 0)
      const reduced = feeling(c.expression(id, 2.19, true))
      assert.equal(reduced.lift, 0)
      assert.equal(reduced.tilt, 0)
    }
    assert.deepEqual(activeVariants, new Set([0, 1, 2]))
  }
})
test('点醒在 0.15 秒后接回应，按钮悬停优先于点按', () => {
  const c = new Cast(7n)
  c.sleepAt = 0
  c.hits = [{ id: 0, center: pt(), path: {} as Path2D }]
  c.background(pt(), 5, layout(1440, 900), 1)
  assert.equal(c.expression(0, 5.14, false).variant, 0)
  assert.equal(c.reaction(0, 5.14)?.symbol, 'exclamation')
  assert.equal(c.expression(0, 5.151, false).mood, 'wide')
  assert.ok([1, 2].includes(c.expression(0, 5.151, false).variant!))
  c.setJoy(pt(), 5.25)
  assert.equal(c.expression(0, 5.32, false).mood, 'squint')
})
test('跳视眨眼有冷却，倒放后从头测量', () => {
  const blink = new GazeShiftBlink()
  assert.equal(blink.blinks(pt(), 0), false)
  assert.equal(blink.blinks(pt(0.4, 0), 0.1), true)
  assert.equal(blink.blinks(pt(1, 0), 0.2), false)
  assert.equal(blink.blinks(pt(), 0), false)
  assert.equal(blink.blinks(pt(0.4, 0), 0.1), true)
})
test('所有进度下两种按钮次序、正常和减少动态模式的文字对比至少 3:1', () => {
  for (let i = 0; i <= 6000; i++) {
    const p = i / 2000,
      base = Math.floor(p)
    for (const reduced of [true, false]) {
      const bg = reduced
        ? color(
            backgrounds[base],
            backgrounds[Math.min(3, base + 1)],
            smooth(p - base)
          )
        : backdrop(p)
      const { primary, secondary } = downloadColors(bg, p, reduced)
      assert.ok(
        contrast(primary, '#ffffff') >= 3 && contrast(secondary, bg) >= 3,
        'p=' + p
      )
    }
  }
})
test('首页晃动只刺激 260 点以内的角色，大形象可在整个场景被逗弄', () => {
  const l = layout(1440, 900)
  for (const [p, id] of [
    [0, 0],
    [1, 0],
    [2, 13],
    [3, 14]
  ]) {
    const c = new Cast(73n)
    c.hits = [
      { id, center: pt(p ? 1000 : 100, 200), path: {} as Path2D },
      { id: 1, center: pt(700, 200), path: {} as Path2D }
    ]
    let dizzy = false
    for (let i = 0; i < 300; i++) {
      const t = i / 60
      c.samplePointer(pt(i % 16 < 8 ? 60 : 140, 200), t, l, p, false)
      if (c.expression(id, t, false).mood === 'dizzy') dizzy = true
      assert.equal(c.expression(1, t, false).mood, 'relaxed')
    }
    assert.ok(dizzy)
  }
})

test('三个绘制引擎确实把进入变体画到脸上，减少动态时不做进入位移', async () => {
  await import('./frames')
  const { sprite } = await import('../src/engine/sprite'),
    { matrix } = await import('../src/engine/math')
  const { bust, bustLayout } = await import('../src/engine/bust'),
    { twoEyes, pairLayout } = await import('../src/engine/two-eyes')
  const { sprites } = await import('../src/site/roster'),
    { ExpressionTrack } = await import('../src/engine/expression')
  for (const kind of ['sprite', 'eyes', 'doll'] as const) {
    function face(m: 'wide' | 'squint', variant: number, still: boolean) {
      const t = 4.08,
        g = pt(),
        track = new ExpressionTrack(kind)
      track.update(m, 4, variant, m === 'wide' ? 0.4 : 0.7)
      const e = track.sample(t, still)
      const eyes =
        kind === 'eyes'
          ? twoEyes(pairLayout(220, 220, 0.8, 0), g, t, e)
          : kind === 'doll'
            ? bust(bustLayout(220, 220, 0.8, 0, 0), g, t, e).eyes
            : sprite(sprites[0], matrix(110, 110, 0.8), g, t, e).eyes
      return eyes.map((eye) => eye.frame)
    }
    assert.notDeepEqual(face('wide', 1, false), face('wide', 2, false), kind)
    assert.notDeepEqual(
      face('squint', 0, false),
      face('squint', 1, false),
      kind
    )
    assert.notDeepEqual(
      face('squint', 1, false),
      face('squint', 2, false),
      kind
    )
    assert.deepEqual(face('wide', 1, true), face('wide', 2, true), kind)
    assert.deepEqual(face('squint', 0, true), face('squint', 1, true), kind)
  }
})
test('标题的两个 o 也有首次跟随、重入和停留时限', () => {
  const c = new Cast(2n),
    l = layout(1440, 900),
    a = pt(1110, 200)
  c.samplePointer(a, 0, l, 0, false)
  for (const id of [0, 1]) {
    const center = pt(600 + 80 * id, 470)
    const follow = c.titleGaze(id, center, l, 0)
    assert.ok(follow.x > 0.7 && follow.y < -0.35)
    assert.notDeepEqual(c.titleGaze(id, center, l, 1.81), follow)
  }
  c.leavePointer()
  c.samplePointer(a, 2, l, 0, false)
  assert.ok(Math.abs(c.titleGaze(0, pt(400, 100), l, 2.1).x) < 0.3)
  assert.ok(c.titleGaze(0, pt(400, 100), l, 2.17).x > 0.8)
})
test('问号独立播放到符号寿命结束', () => {
  for (let seed = 0; seed < 32; seed++) {
    const c = new Cast(BigInt(seed))
    c.hits = [{ id: 0, center: pt(), path: {} as Path2D }]
    c.background(pt(3, 4), 1, layout(1440, 900), 1)
    const r = c.symbol(0, 1.3)
    if (r?.name !== 'question') continue
    assert.notEqual(c.reaction(0, 1.8)?.mood, 'wide')
    assert.equal(c.symbol(0, 2.3)?.name, 'question')
    assert.equal(c.symbol(0, 2.7), undefined)
    return
  }
  assert.fail('没有抽到带问号的变体')
})

test('实际触摸监听器让滚动手势通过，只有有效轻点触发一次回应', async () => {
  const { bindTouch } = await import('../src/site/touch')
  const host = new EventTarget()
  const gestures: string[] = []
  const possibleTaps: boolean[] = []
  const state = bindTouch(host as unknown as Window, {
    look(_at, _target, possibleTap) {
      possibleTaps.push(possibleTap)
    },
    press() {
      gestures.push('press')
    },
    tap() {
      gestures.push('tap')
    },
    release() {
      gestures.push('release')
    }
  })
  function send(type: string, x: number, y: number, ms: number) {
    const event = new Event(type, { cancelable: true })
    const points = [{ identifier: 1, clientX: x, clientY: y }]
    Object.defineProperties(event, {
      touches: { value: type === 'touchend' ? [] : points },
      changedTouches: { value: points },
      timeStamp: { value: ms }
    })
    assert.equal(host.dispatchEvent(event), true)
    assert.equal(event.defaultPrevented, false)
  }
  send('touchstart', 40, 420, 0)
  assert.equal(state.holding, true)
  send('touchmove', 40, 350, 100)
  send('touchend', 40, 200, 180)
  assert.deepEqual(gestures, ['press', 'release'])
  send('touchstart', 20, 20, 200)
  send('touchend', 20, 21, 240)
  assert.deepEqual(gestures, ['press', 'release', 'press', 'tap', 'release'])
  assert.equal(state.holding, false)
  assert.equal(state.justEnded, true)
  assert.deepEqual(possibleTaps, [true, false, false, true, true])
})
