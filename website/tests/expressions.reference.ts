import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdir, readFile, writeFile, unlink, readdir } from 'node:fs/promises'
import { join } from 'node:path'
import { expressionFrame } from './expression-frames'
import { compare } from './compare'
import type { Mood } from '../src/engine/motion'

interface Row {
  id: string
  mood: Mood
  age: number
  gaze: [number, number]
  recovering: boolean
  boxes: number[][]
  accessoryBox?: number[]
}
test('Swift face regions across directions, expression entry, blinks and recovery', async () => {
  const dir = '.shots/expressions',
    emit = process.env.WEB_EXPR_OUT
  await mkdir(dir, { recursive: true })
  if (emit) await mkdir(emit, { recursive: true })
  const fixtures = 'tests/fixtures',
    matrix = join(fixtures, 'face-directions')
  const rows: Record<string, Row> = JSON.parse(
    await readFile(join(matrix, 'regions.json'), 'utf8')
  )
  function frame(row: Row) {
    return expressionFrame(
      row.id,
      row.mood,
      row.age,
      { x: row.gaze[0], y: row.gaze[1] },
      row.recovering
    )
  }
  const file = (name: string) =>
    join(name.startsWith('x_') ? join(fixtures, 'expr') : matrix, name + '.png')
  const uncovered = (name: string) =>
    rows[name].id === 'home_1'
      ? join(fixtures, 'uncovered', name + '.png')
      : undefined
  const results = []
  for (const [name, row] of Object.entries(rows)) {
    if (['home_1', 'home_4', 'home_11'].includes(row.id)) {
      assert.ok(row.accessoryBox, name + ' missing native accessory bounds')
      assert.ok(
        row.boxes.some((box) => box.every((v, i) => v === row.accessoryBox![i]))
      )
    }
    const actual = frame(row)
    if (emit)
      await writeFile(join(emit, name + '.png'), actual.toBuffer('image/png'))
    results.push({
      name,
      ...(await compare(
        actual,
        file(name),
        undefined,
        row.boxes,
        uncovered(name)
      ))
    })
  }
  assert.equal(results.filter((r) => r.name.startsWith('x_')).length, 896)
  assert.equal(results.length, 896 + 7 * 9 * (7 * 3 + 4))
  results.sort((a, b) => b.fraction - a.fraction)
  await writeFile(
    join(dir, 'results.json'),
    JSON.stringify(results, null, 2) + '\n'
  )
  const worst = results.slice(0, 10)
  for (const name of await readdir(dir))
    if (name.endsWith('.png') && !worst.some((r) => r.name + '.png' === name))
      await unlink(join(dir, name))
  for (const { name } of worst)
    await compare(
      frame(rows[name]),
      file(name),
      join(dir, name + '.png'),
      rows[name].boxes,
      uncovered(name)
    )
  const bad = results.filter((r) => r.fraction >= 0.03)
  assert.equal(
    bad.length,
    0,
    bad.length + ' failures, worst ' + JSON.stringify(worst[0])
  )
})
