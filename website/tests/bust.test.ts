import './frames'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { Path2D, PathOp, StrokeJoin } from '@napi-rs/canvas'
import { bust } from '../src/engine/bust'
import { matrix, pt } from '../src/engine/math'
import { ExpressionTrack, preview } from '../src/engine/expression'
import type { Mood } from '../src/engine/motion'

test('奶娃侧脸向左和向右时，八种嘴型在整个表情过程中与脸边保有间距', () => {
  for (const facing of [-1, 1])
    for (const yaw of [0, 17, 35, 53, 60]) {
      const layout = matrix(150, 50, facing, 0, 0, 1)
      for (const mood of Object.keys(preview) as Mood[]) {
        const track = new ExpressionTrack('doll')
        track.update('relaxed', 0)
        track.update(mood, 4)
        for (const age of [0.05, 0.15, 0.3, 0.6, 1.2, 2, 2.2, 2.5]) {
          if (age === 2.2) track.update('relaxed', 6)
          for (const y of [-0.95, 0.95]) {
            const f = bust(
              layout,
              pt(facing * 0.95, y),
              4 + age,
              track.sample(4 + age, false),
              pt((yaw - 35) / 18, 0)
            )
            const mouth = f.mouth as unknown as Path2D,
              body = f.body as unknown as Path2D
            assert.ok(mouth.toSVGString().length > 0)
            const margin = new Path2D(mouth)
              .stroke({ width: 6, join: StrokeJoin.Round })
              .op(body, PathOp.Difference)
            assert.equal(
              margin.toSVGString(),
              '',
              mood + ' / ' + yaw + '° / ' + age + 's'
            )
          }
        }
      }
    }
})
