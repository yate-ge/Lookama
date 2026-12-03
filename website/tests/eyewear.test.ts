import './frames'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { accessoryContours } from '../src/engine/accessories'
import { ExpressionTrack } from '../src/engine/expression'
import { matrix, pt } from '../src/engine/math'
import { sprite } from '../src/engine/sprite'
import { sprites } from '../src/site/roster'

test('首页两款眼镜随头转动，眨眼不改变镜框', () => {
  const idle = new ExpressionTrack().sample(4, false)
  for (const [shape, kind] of [
    ['capsule', 'roundGlasses'],
    ['cercle', 'sunglasses']
  ] as const) {
    const spec = sprites.find((s) => s.shape === shape && s.accessory === kind)
    assert.ok(spec)
    const contours = (blink: number, yaw: number) =>
      accessoryContours(
        kind,
        sprite(spec, matrix(), pt(yaw, 0), 4, { ...idle, blink })
      )
    const resting = contours(0, 0)
    assert.equal(resting.length, 6)
    assert.deepEqual(contours(1, 0), resting)
    assert.notDeepEqual(contours(0, 0.8), resting)
    const left = resting[0]
    const width =
      Math.max(...left.map((p) => p.x)) - Math.min(...left.map((p) => p.x))
    const height =
      Math.max(...left.map((p) => p.y)) - Math.min(...left.map((p) => p.y))
    if (kind === 'roundGlasses') assert.ok(Math.abs(width / height - 1) < 0.03)
    else
      assert.ok(
        Math.abs(left[0].y - left.at(-1)!.y) < 0.1 &&
          Math.abs(left[0].x - left.at(-1)!.x) > width / 2
      )
  }
})
