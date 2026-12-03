import { test } from 'node:test'
import assert from 'node:assert/strict'
import { layout } from '../src/site/layout'

test('全范围尺寸的单次构图 CPU 预算为 4ms', (t) => {
  const cpu: number[] = [],
    wall: number[] = []
  for (let i = 0; i < 200; i++) layout(600 + i, 720)
  for (let w = 320; w <= 2560; w += 40)
    for (let h = 360; h <= 1440; h += 40) {
      const start = performance.now(),
        thread = process.threadCpuUsage()
      layout(w, h)
      const { user, system } = process.threadCpuUsage(thread)
      cpu.push((user + system) / 1000)
      wall.push(performance.now() - start)
    }
  for (const [name, s] of [
    ['CPU', cpu],
    ['wall', wall]
  ] as const) {
    s.sort((a, b) => a - b)
    t.diagnostic(
      name +
        ' · 1596 sizes · p95 ' +
        s[Math.floor(0.95 * s.length)].toFixed(3) +
        ' ms · max ' +
        s.at(-1)!.toFixed(3) +
        ' ms'
    )
  }
  assert.ok(cpu.at(-1)! <= 4, 'main-thread compute time ' + cpu.at(-1) + ' ms')
})
