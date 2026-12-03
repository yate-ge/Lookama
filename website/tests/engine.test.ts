import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  brow,
  link,
  drowseBlend,
  entering,
  ExpressionTrack,
  lidsClosed,
  preview,
  shakingOff
} from '../src/engine/expression'
import {
  blinking,
  browSeat,
  coverOf,
  expressionCover,
  fitPupil,
  linkHold,
  mixed,
  turn,
  turning,
  unturned
} from '../src/engine/cover'
import { ExpressionResponse } from '../src/engine/response'
import { pt } from '../src/engine/math'
import { eyeOffset } from '../src/engine/sprite'
test('半月眼翻面时先闭合；晕眩会带动眼型与眉位', () => {
  const rest = coverOf('relaxed', 'halfMoon'),
    happy = coverOf('squint', 'halfMoon'),
    band = mixed(rest, happy, 0.5)
  assert.equal(band.spin, 180)
  assert.equal(band.lidInner, 0.45)
  assert.equal(band.cheek, 0.45)
  assert.ok(blinking(happy, 1).cheek > 0.85)
  const dizzy = turning(coverOf('dizzy', 'halfMoon'), 0.2, 1)
  assert.equal(dizzy.spin, 22)
  assert.ok(browSeat(0, 100, dizzy) < -18)
  assert.ok(turn(coverOf('annoyed', 'halfMoon'), -1) > 0)
  assert.deepEqual(unturned(pt(1, 2), 2, 0), pt(1, 2))
  assert.equal(fitPupil(coverOf('sleeping'), rest, 0.7, 0, -1, 2).d, 0)
})
test('八种表情的保持、变体、连眉和离开头晕后的恢复', () => {
  assert.equal(Object.keys(preview).length, 8)
  assert.ok(entering('wide', 2, 1, 0.25).tilt < -9)
  assert.equal(entering('wide', 1, 1, 0.15).lift, 0)
  assert.ok(lidsClosed('relaxed', 2, 0.21) > 0.95)
  assert.equal(shakingOff(0.5).closed, 0)
  assert.ok(shakingOff(0.12).closed > 0.99)
  assert.equal(link('annoyed', 1).vee, 1)
  assert.equal(brow('sleeping', 1, 1).lift, -0.28)
  assert.ok(linkHold(coverOf('sleeping'), 0.62).drop > 0)
  assert.equal(drowseBlend('relaxed', 1, 0.25), 1)
  const track = new ExpressionTrack()
  track.update('squint', 4, 2)
  assert.ok(expressionCover(track.sample(4.1, false), 'round').scale > 1)
  assert.ok(expressionCover(track.sample(4.6, false), 'round').cheek > 0.4)
  track.update('dizzy', 6)
  track.update('relaxed', 7)
  assert.ok(track.sample(7.15, false).blink > 0.9)
  assert.deepEqual(eyeOffset('nuage', 'triangle', 0), eyeOffset('triangle'))
})
test('同种表情强度上升会触发慢眨、晃头或加强眩晕', () => {
  for (const m of ['bored', 'annoyed', 'dizzy'] as const) {
    const response = new ExpressionResponse()
    response.note(m, 0.3, 0)
    response.note(m, 0.8, 1)
    const at = response.sample(1.14)
    assert.ok(
      m === 'bored'
        ? at.blink > 0
        : m === 'annoyed'
          ? Math.abs(at.tremor) > 0.1
          : at.swayBoost > 1
    )
    assert.deepEqual(response.sample(5), { blink: 0, tremor: 0, swayBoost: 1 })
  }
})
