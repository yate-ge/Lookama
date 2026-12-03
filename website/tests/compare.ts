import assert from 'node:assert/strict'
import { writeFile } from 'node:fs/promises'
import { createCanvas, loadImage, type Canvas } from '@napi-rs/canvas'
export async function compare(
  actual: Canvas,
  file: string,
  output?: string,
  boxes?: number[][],
  uncoveredEyes?: string
) {
  const { width: w, height: h } = actual,
    reference = await loadImage(file)
  assert.equal(reference.width, w)
  assert.equal(reference.height, h)
  const expected = createCanvas(w, h),
    ctx = expected.getContext('2d')
  ctx.drawImage(reference, 0, 0)
  const a = actual.getContext('2d').getImageData(0, 0, w, h).data,
    b = ctx.getImageData(0, 0, w, h).data
  let uncovered: Uint8ClampedArray | undefined
  if (uncoveredEyes) {
    const source = createCanvas(w, h).getContext('2d')
    source.drawImage(await loadImage(uncoveredEyes), 0, 0)
    uncovered = source.getImageData(0, 0, w, h).data
  }
  const diff = createCanvas(w, h),
    dc = diff.getContext('2d'),
    pixels = dc.createImageData(w, h)
  const mask = boxes ? new Uint8Array(w * h) : undefined
  if (mask && boxes)
    for (const [left, top, right, bottom] of boxes)
      for (let y = top; y < bottom; y++)
        mask.fill(1, y * w + left, y * w + right)
  const area = mask ? mask.reduce((sum, on) => sum + on, 0) : w * h
  assert.ok(area > 0, 'empty reference face region: ' + file)
  let bad = 0
  for (let p = 0; p < w * h; p++) {
    if (mask && !mask[p]) continue
    const i = p * 4,
      aa = a[i + 3] / 255,
      ba = b[i + 3] / 255
    let delta = Math.abs(a[i + 3] - b[i + 3])
    for (let c = 0; c < 3; c++)
      delta = Math.max(delta, Math.abs(a[i + c] * aa - b[i + c] * ba))
    if (delta <= 3) continue
    let edge = false
    for (const step of [-4, 4, -4 * w, 4 * w]) {
      if ((step === -4 && p % w === 0) || (step === 4 && p % w === w - 1))
        continue
      const j = i + step
      if (j < 0 || j >= b.length) continue
      if (
        (uncovered &&
          delta <= 16 &&
          [0, 1, 2].some(
            (c) => Math.abs(uncovered[j + c] - uncovered[i + c]) > 48
          )) ||
        Math.abs(b[j + 3] - b[i + 3]) > 48 ||
        [0, 1, 2].some(
          (c) => Math.abs((b[j + c] * b[j + 3]) / 255 - b[i + c] * ba) > 48
        )
      ) {
        edge = true
        break
      }
    }
    if (!edge) {
      bad++
      pixels.data[i] = 255
      pixels.data[i + 2] = 100
      pixels.data[i + 3] = 255
    }
  }
  dc.putImageData(pixels, 0, 0)
  const ratio = bad / area

  if (output) {
    const panel = Math.min(w, 960)
    const show = createCanvas(panel * 3, Math.ceil((h / w) * panel)),
      s = show.getContext('2d')
    s.fillStyle = '#27272b'
    s.fillRect(0, 0, show.width, show.height)
    ;[expected, actual, diff].forEach((c, i) =>
      s.drawImage(c, panel * i, 0, panel, show.height)
    )
    await writeFile(output, show.toBuffer('image/png'))
  }
  return { pixels: bad, area, fraction: ratio }
}
