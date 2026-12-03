import './frames'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFile, writeFile, mkdir } from 'node:fs/promises'
import { join } from 'node:path'
import { createCanvas, loadImage, type Canvas } from '@napi-rs/canvas'
import { paintAccessory } from '../src/engine/accessories'
import { ExpressionTrack } from '../src/engine/expression'
import { sprite } from '../src/engine/sprite'
import { sprites } from '../src/site/roster'
import { pt, matrix } from '../src/engine/math'
import { compare } from './compare'

const glassTones = (dark: boolean) => ({
  frame: [18, 18, 20, 255],
  back: [51, 51, 56, 255],
  tint: dark ? [12, 29, 47, 199] : [236, 255, 243, 41],
  reflection: dark ? [148, 156, 164, 227] : [253, 255, 253, 148],
  tintOverBack: dark ? [20, 34, 49, 255] : [81, 84, 86, 255]
})
async function glassInterior(
  actual: Canvas,
  file: string,
  box: number[],
  dark: boolean
) {
  const { width: w, height: h } = actual
  const expected = createCanvas(w, h),
    ctx = expected.getContext('2d')
  ctx.drawImage(await loadImage(file), 0, 0)
  const a = actual.getContext('2d').getImageData(0, 0, w, h).data,
    b = ctx.getImageData(0, 0, w, h).data
  const pixels = new Uint32Array(b.buffer, b.byteOffset, b.byteLength / 4)
  const counts = Object.entries(glassTones(dark)).map(([tone, rgba]) => ({
    tone,
    rgba: new Uint32Array(Uint8Array.from(rgba).buffer)[0],
    samples: 0,
    errors: 0
  }))
  const lookup = new Map(counts.map((c) => [c.rgba, c]))
  for (let y = box[1]; y < box[3]; y++)
    for (let x = box[0]; x < box[2]; x++) {
      const p = y * w + x,
        value = pixels[p],
        c = lookup.get(value)
      if (
        !c ||
        pixels[p - 1] !== value ||
        pixels[p + 1] !== value ||
        pixels[p - w] !== value ||
        pixels[p + w] !== value
      )
        continue
      c.samples++
      const i = 4 * p,
        aa = a[i + 3],
        ba = b[i + 3]
      if (
        Math.abs(aa - ba) > 3 ||
        [0, 1, 2].some((j) => Math.abs(a[i + j] * aa - b[i + j] * ba) > 3 * 255)
      )
        c.errors++
    }
  return counts.map(({ tone, samples, errors }) => ({ tone, samples, errors }))
}

test('蝴蝶结和眼镜的独立图层在九个视线方向与 Swift 一致', async () => {
  const fixtures = 'tests/fixtures/accessories',
    report = '.shots/accessories'
  const boxes: Record<string, number[]> = JSON.parse(
    await readFile(join(fixtures, 'boxes.json'), 'utf8')
  )
  const gazes = [
    pt(),
    pt(-0.9, 0),
    pt(0.9, 0),
    pt(0, -0.9),
    pt(0, 0.9),
    pt(-0.7, -0.7),
    pt(-0.7, 0.7),
    pt(0.7, -0.7),
    pt(0.7, 0.7)
  ]
  const exportDir = process.env.WEB_ACCESSORY_OUT
  await mkdir(report, { recursive: true })
  if (exportDir) await mkdir(exportDir, { recursive: true })
  const results = []
  const layers = []
  for (const id of [1, 4, 11]) {
    for (const [i, gaze] of gazes.entries()) {
      for (const mood of ['relaxed', 'dizzy', 'sleeping'] as const) {
        const name = 'home_' + id + '_' + mood + '_' + i,
          area = boxes[name]
        assert.ok(area)
        const track = new ExpressionTrack()
        track.update('relaxed', 0)
        track.sample(3.9, false)
        track.update(mood, 4)
        const f = sprite(
          sprites[id],
          matrix(110, 110, (220 / 260) * 0.8),
          gaze,
          4.6,
          track.sample(4.6, false)
        )
        const canvas = createCanvas(660, 660),
          ctx = canvas.getContext('2d') as unknown as CanvasRenderingContext2D
        ctx.scale(3, 3)
        paintAccessory(ctx, sprites[id], f)
        if (exportDir)
          await writeFile(
            join(exportDir, name + '.png'),
            canvas.toBuffer('image/png')
          )
        const file = join(fixtures, name + '.png')
        results.push({
          name,
          ...(await compare(canvas, file, undefined, [area]))
        })
        if (id !== 11)
          layers.push({
            id,
            name,
            checks: await glassInterior(canvas, file, area, id === 1)
          })
      }
    }
  }
  results.sort((a, b) => b.fraction - a.fraction)
  await writeFile(
    join(report, 'results.json'),
    JSON.stringify(results, null, 2) + '\n'
  )
  await writeFile(
    join(report, 'glasses-layers.json'),
    JSON.stringify(layers, null, 2) + '\n'
  )
  for (const id of [1, 4])
    for (const tone of Object.keys(glassTones(id === 1))) {
      const checks = layers
        .filter((row) => row.id === id)
        .flatMap((row) => row.checks.filter((c) => c.tone === tone))
      const samples = checks.reduce((n, c) => n + c.samples, 0)
      assert.ok(samples > 0, tone)
      for (const row of layers) {
        const c = row.checks.find((c) => c.tone === tone)!
        if (c.samples)
          assert.ok(
            c.errors / c.samples < 0.03,
            row.name + ' ' + JSON.stringify(c)
          )
      }
    }
  assert.equal(
    results.filter((r) => r.fraction >= 0.03).length,
    0,
    JSON.stringify(results.slice(0, 3))
  )
})
