import './frames'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { createCanvas } from '@napi-rs/canvas'
import { pt } from '../src/engine/math'
import { Cast } from '../src/site/input'
import { layout } from '../src/site/layout'
import { Scene } from '../src/site/scene'
import { boundary } from '../src/site/marbles'

function stage(w: number, h: number) {
  const l = layout(w, h)
  const cast = new Cast(17n)
  const ctx = createCanvas(1, 1).getContext(
    '2d'
  ) as unknown as CanvasRenderingContext2D
  const scene = new Scene(ctx, cast)
  return { l, cast, ctx, scene }
}

for (const [w, h] of [
  [1440, 900],
  [929, 806],
  [390, 844],
  [844, 390]
]) {
  test(`${w}×${h} 按当帧轮廓选择背景点按的邻居，包含屏边、四角和翻页途中`, () => {
    const { l, cast, ctx, scene } = stage(w, h)
    const portrait = w < h
    const limit = portrait ? 4 : 5
    const threshold = 260 * (portrait ? l.marbleScale : l.scale)
    const counts = new Set<number>()
    let differsFromCenters = false
    for (const p of [0, 0.2, 0.4, 0.499]) {
      cast.frame()
      scene.draw(l, p, 4, 1 / 60, false)
      for (let row = 0; row <= 12; row++)
        for (let col = 0; col <= 20; col++) {
          const at = pt((w * col) / 20, (h * row) / 12)
          if (cast.hit(ctx, at)) continue
          const ids = cast.backgroundNeighbors(at, l)
          const ranked = cast.hits
            .map((hit) => ({
              id: hit.id,
              distance: boundary(at, hit.outline!()).distance
            }))
            .sort((a, b) => a.distance - b.distance || a.id - b.id)
          const count = Math.min(
            limit,
            Math.max(2, ranked.filter((x) => x.distance <= threshold).length)
          )
          assert.equal(ids.length, count)
          assert.deepEqual(
            ids,
            ranked.slice(0, count).map((x) => x.id)
          )
          if (p === 0) counts.add(count)
          const byCenter = [...cast.hits].sort(
            (a, b) =>
              Math.hypot(at.x - a.center.x, at.y - a.center.y) -
              Math.hypot(at.x - b.center.x, at.y - b.center.y)
          )
          if (byCenter[0].id !== ids[0]) differsFromCenters = true
        }
    }
    assert.ok(counts.has(2))
    assert.ok([...counts].some((n) => n > 2))
    assert.ok(differsFromCenters)
  })

  test(`${w}×${h} 点按由近到远，连续触摸只累积附近精灵的逗弄`, () => {
    const { l, cast, scene } = stage(w, h)
    scene.draw(l, 0, 0, 0, true)
    const at = pt(w * 0.015, h * 0.02)
    const near = cast.backgroundNeighbors(at, l)
    const far = cast.hits.map((h) => h.id).filter((id) => !near.includes(id))
    const mice = cast['mice']
    const noises = mice.map(() => 0)
    const previousPoint = pt(w, h)
    mice[far[0]].click(previousPoint, 0.85, true)
    mice.forEach((m, id) => {
      const add = m.teasing.add.bind(m.teasing)
      m.teasing.add = (kind, time) => {
        if (kind === 'poke') noises[id]++
        add(kind, time)
      }
    })
    const before = mice[far[0]].pose(1)
    assert.equal(before.mood, 'squint')
    cast.samplePointer(at, 1, l, 0, false, true, [])
    cast.background(at, 1, l, 0, true)
    cast.holdTouch(3)
    assert.deepEqual(cast.ripple, { at, start: 1 })
    assert.deepEqual(mice[far[0]].pose(1.01).point, previousPoint)
    assert.deepEqual(cast.reaction(far[0], 1.01)?.symbol, before.symbol)
    assert.equal(cast.reaction(far[0], 1.01)?.start, before.start)
    const starts = near.map((id) => {
      const r = cast.reaction(id, 1.28)!
      assert.equal(r.mood, 'wide')
      assert.ok(r.start >= 1.05 && r.start <= 1.27)
      return r.start
    })
    starts.slice(1).forEach((t, i) => assert.ok(t > starts[i]))
    near.forEach((id, i) => {
      assert.equal(cast.reaction(id, starts[i] + 0.649)?.mood, 'wide')
      assert.notEqual(cast.reaction(id, starts[i] + 0.651)?.mood, 'wide')
    })
    const moods = near.map(() => new Set<string>())
    for (let i = 0; i < 70; i++) {
      const time = 2 + i * 0.13
      cast.background(at, time, l, 0, true)
      cast.holdTouch(time + 2)
      near.forEach((id, j) =>
        moods[j].add(cast.reaction(id, time + 0.12)?.mood ?? 'relaxed')
      )
      for (const id of far) {
        assert.equal(noises[id], 0)
        assert.equal(cast.reaction(id, time + 0.12)?.symbol, undefined)
        assert.equal(
          cast.reaction(id, time + 0.12)?.mood ?? 'relaxed',
          'relaxed'
        )
        if (id !== far[0]) assert.equal(mice[id].hasInput, false)
      }
    }
    for (const seen of moods)
      assert.ok(seen.has('bored') && seen.has('annoyed'))
    near.forEach((id) => assert.equal(noises[id], 71))
    cast.expireTouches(15)
    assert.equal(cast.pointer, undefined)
  })
}

test('远处精灵仍会全体惊醒，鼠标照常跟随，后续触摸不会延长早先的注视', () => {
  const { l, cast, scene } = stage(1440, 900)
  scene.draw(l, 0, 0, 0, true)
  const from = pt(1, 1),
    to = pt(1439, 899)
  const first = cast.backgroundNeighbors(from, l),
    second = cast.backgroundNeighbors(to, l)
  assert.ok(!first.some((id) => second.includes(id)))
  cast.sleepAt = 1
  cast.wake(10, true)
  cast.background(from, 10, l, 0, true)
  cast.holdTouch(12)
  for (const { id } of cast.hits)
    assert.equal(cast.reaction(id, 10.01)?.symbol, 'exclamation')
  cast.background(to, 11.5, l, 0, true)
  cast.holdTouch(13.5)
  const mice = cast['mice']
  assert.deepEqual(mice[first[0]].pose(11.9).point, from)
  cast.expireTouches(12.01)
  assert.ok(!mice[first[0]].pose(12.01).absolute)
  assert.deepEqual(mice[second[0]].pose(12.01).point, to)
  cast.samplePointer(from, 15, l, 0, false)
  cast.background(from, 15, l, 0)
  for (const { id } of cast.hits)
    assert.deepEqual(mice[id].pose(15.3).point, from)
})

test('不同精神值的精灵保留原生延迟，扩散最多额外等待 120 ms', () => {
  const { l, cast, scene } = stage(1440, 900)
  scene.draw(l, 0, 0, 0, true)
  const at = pt(720, 667)
  const neighbors = cast.backgroundNeighbors(at, l)
  assert.ok(neighbors.length > 2)
  const mice = cast['mice']
  neighbors.forEach((id, rank) => {
    if (rank % 2) {
      for (let i = 0; i < 20; i++) mice[id].spirit.note(true, i / 2)
    }
  })
  cast.background(at, 10, l, 0)
  let previous = 10
  for (const id of neighbors) {
    const start = cast.reaction(id, 10.3)!.start
    const native = 10 + mice[id].responses.delay
    assert.ok(start >= native && start <= native + 0.12)
    assert.ok(start > previous)
    previous = start
  }
})
