import { test, after } from 'node:test'
import assert from 'node:assert/strict'
import { mkdir, writeFile } from 'node:fs/promises'
import { compare } from './compare'
import { frame, names } from './frames'
await mkdir('.shots/compare', { recursive: true })
const results: Record<string, { pixels: number; fraction: number }> = {}
after(async () => {
  await writeFile(
    '.shots/compare/results.json',
    JSON.stringify(results, null, 2) + '\n'
  )
})
for (const name of names)
  test('Swift → Canvas ' + name, async () => {
    const result = await compare(
      frame(name),
      'tests/fixtures/' + name + '.png',
      '.shots/compare/' + name + '.png'
    )
    results[name] = result
    const ratio = result.fraction
    console.log(name, (ratio * 100).toFixed(3) + '%')
    assert.ok(ratio <= 0.01, name + ' 差异 ' + (ratio * 100).toFixed(3) + '%')
  })
