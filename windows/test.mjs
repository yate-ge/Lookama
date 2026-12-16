import { chromium } from '../website/node_modules/playwright-core/index.mjs'
import { preview } from '../website/node_modules/vite/dist/node/index.js'
import assert from 'node:assert/strict'
import { mkdir } from 'node:fs/promises'
import { Attention } from './attention.ts'
const targets = new Attention(() => 0.5)
const left = { x: 0.2, y: 0.6, size: 0.4 },
  right = { x: 0.8, y: 0.3, size: 0.41 }
targets.observe([left], 0)
assert.equal(targets.gaze(0.1, -5), undefined)
assert.ok(targets.gaze(0.35, -5).x < 0)
targets.observe([left, right], 0.4)
assert.ok(targets.gaze(0.5, -5).x < 0)
assert.equal(targets.gaze(0.55, 0.45), undefined)
assert.ok(targets.gaze(1.46, 0.45).x < 0)
assert.equal(targets.gaze(1.6, 0.45), undefined)
targets.observe([right], 2)
assert.ok(targets.gaze(2.4, 0.45).x > 0)
const server = await preview({ configFile: false, preview: { host: '127.0.0.1', port: 0 } })
const browser = await chromium.launch({ channel: 'msedge', headless: true })
try {
  const page = await browser.newPage({ viewport: { width: 1040, height: 700 }, locale: 'zh-CN' })
  const errors = []
  page.on('pageerror', (e) => {
    errors.push(e.message)
    console.error(e)
  })
  page.setDefaultTimeout(4000)
  const folder = process.env.LOOKAMA_SHOTS
  async function shot(name) {
    if (!folder) return
    await mkdir(folder, { recursive: true })
    await page.waitForTimeout(150)
    await page.screenshot({ path: folder + '/' + name + '.png' })
  }
  const url = server.resolvedUrls.local[0]
  await page.goto(url)
  await shot('tour')
  await page.click('#guide button:first-child')
  const cards = page.locator('.strip button')
  assert.equal(await cards.count(), 6)
  for (let i = 0; i < 6; i++) {
    await cards.nth(i).click()
    await shot('preset' + i)
    await page.click('#stage')
    await page.mouse.move(270, 240, { steps: 8 })
    await page.mouse.click(390, 360)
    await page.waitForTimeout(250)
    await page.keyboard.press('Escape')
  }
  await cards.first().click()
  await page.click('#edit')
  await shot('editor')
  for (const style of ['glasses', 'goldGlasses', 'sunglasses', 'monocle', 'roundGlasses']) {
    await page.getByLabel('眼镜', { exact: true }).selectOption(style)
    await page.getByLabel('颈部', { exact: true }).selectOption('bowTie')
    await page.waitForTimeout(80)
    await shot(style)
  }
  await page.getByLabel('颈部', { exact: true }).selectOption('')
  await page.getByLabel('眼镜', { exact: true }).selectOption('')
  for (let i = 0; i < 4; i++) await page.locator('nav button').nth(i).click()
  await page.click('#close')
  await cards.first().click({ button: 'right' })
  await page.locator('#menu button').first().click()
  assert.equal(await cards.count(), 7)
  await page.click('#name')
  await page.fill('dialog input', 'Test <b>')
  await page.click('dialog .primary')
  await page.reload()
  assert.equal(await page.textContent('#name'), 'Test <b>')
  await page.click('#stage')
  assert.ok(await page.isVisible('#stop'))
  await page.click('#stop')
  assert.equal(await page.isVisible('#stop'), false)
  await page.click('#gear')
  await page.selectOption('section select', 'en')
  await page.click('#close')
  await page.click('#rail > button:last-child')
  await shot('library')
  await page.click('#close')
  await page.setViewportSize({ width: 820, height: 560 })
  await page.click('#edit')
  await shot('small')
  await page.click('#close')
  for (let i = 0; i < 7; i++) {
    await cards.first().click({ button: 'right' })
    await page.locator('#menu button').last().click()
    await page.click('dialog .primary')
  }
  await page.reload()
  assert.equal(await cards.count(), 0)
  await page.click('#rail > button:first-of-type')
  await page.locator('section button').first().click()
  await shot('new')
  await page.click('section .primary')
  assert.equal(await page.textContent('#name'), 'Sprite 1')
  assert.equal(await cards.count(), 1)
  for (const dimensions of [
    [900, 1440],
    [1440, 900],
    [1920, 1080]
  ]) {
    const [w, h] = dimensions
    const config = { mode: 'main', screens: [{ id: 'panel', w, h }], display: 'panel' }
    await page.goto(url + '?config=' + encodeURIComponent(JSON.stringify(config)))
    await page.evaluate(() => localStorage.clear())
    await page.reload()
    await page.click('#guide button:first-child')
    for (let i = 0; i < 6; i++) {
      await cards.nth(i).click()
      await page.waitForTimeout(80)
      const info = await page.locator('#stage').evaluate((c) => {
        const ctx = c.getContext('2d'),
          pixels = ctx.getImageData(0, 0, c.width, c.height).data
        let colors = new Set()
        for (let j = 0; j < pixels.length; j += 160) colors.add(pixels.slice(j, j + 3).join(','))
        return [c.width / c.height, colors.size]
      })
      assert.ok(Math.abs(info[0] - w / h) < 0.01 && info[1] > 4, JSON.stringify(info))
      if (w < h) await shot('vertical' + i)
    }
  }
  const modes = ['mini', 'saver', 'full']
  for (const mode of modes) {
    const config = { mode, screens: [{ id: '1', w: 1040, h: 700 }], display: '1' }
    await page.goto(url + '?config=' + encodeURIComponent(JSON.stringify(config)))
    const rect = await page.locator('#stage').boundingBox()
    assert.equal(rect.width, 820)
    assert.equal(rect.height, 560)
    assert.equal(await page.locator('header').isVisible(), false)
  }
  assert.deepEqual(errors, [])
  console.log('Presets, interaction, editing, language, persistence and empty state passed')
} finally {
  await browser.close()
  await server.httpServer.close()
}
