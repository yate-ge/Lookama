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
const browser = await chromium.launch({
  channel: 'msedge',
  headless: true,
  ignoreDefaultArgs: ['--hide-scrollbars']
})
const folder = process.env.LOOKAMA_SHOTS
const url = server.resolvedUrls.local[0]
const errors = []
const config = {
  mode: 'main',
  display: 'panel',
  screens: [{ id: 'panel', name: 'DELL S2725QC', w: 3840, h: 2160 }],
  available: true,
  chosen: true,
  secure: true,
  off: 0,
  idle: 0,
  version: '0.1.0-preview.2'
}
const address = (params = {}) =>
  url + '?config=' + encodeURIComponent(JSON.stringify({ ...config, ...params }))
async function test(lang) {
  const ctx = await browser.newContext({
    viewport: { width: 1040, height: 700 },
    locale: lang === 'zh' ? 'zh-CN' : 'en-GB',
    deviceScaleFactor: folder ? 2 : 1
  })
  const page = await ctx.newPage()
  page.setDefaultTimeout(4500)
  page.on('pageerror', (e) => {
    errors.push(e.message)
    console.error(e)
  })
  page.on('console', (m) => {
    if (m.type() === 'error') console.error(m.text())
  })
  await page.addInitScript(() => {
    window.messages = []
    window.chrome.webview = {
      postMessage: (m) => window.messages.push(m),
      addEventListener: (event, fn) => (window.receive = fn)
    }
  })
  const setTime = async (h, m) => page.clock.setFixedTime(new Date(2026, 11, 17, h, m, 0))
  await setTime(20, lang === 'zh' ? 8 : 14)
  const file = folder ? folder + '/' + lang : ''
  if (file) await mkdir(file, { recursive: true })
  async function shot(id, element) {
    const content = await page.evaluate(() =>
      [
        document.body.innerText,
        ...[...document.querySelectorAll('[title],[aria-label]')].map(
          (e) => e.title + ' ' + e.getAttribute('aria-label')
        )
      ].join('\n')
    )
    assert.doesNotMatch(
      content,
      /\bMac\b|macOS|⌘|\b(?:settings|camera|common|stage|windows|onboarding|appearance|menu|avatar|time|preview|editor|palette|background|panel|saver|dialog|library)\.[a-zA-Z_]/
    )
    if (!file) return
    await page.waitForTimeout(155)
    const target = element ? page.locator(element) : page
    await target.screenshot({ path: file + '/' + id + '.png', animations: 'disabled' })
  }
  const click = (s) => page.locator(s).first().click()
  const press = (k) => page.keyboard.press(k)
  const cards = page.locator('.strip button')
  const esc = () => press('Escape')
  const clean = () => page.mouse.move(420, 10)
  const panelScroll = async (s, fraction) => {
    await page
      .locator(s)
      .evaluate(
        (el, ratio) => (el.scrollTop = (el.scrollHeight - el.clientHeight) * ratio),
        fraction
      )
    await page.waitForTimeout(40)
  }
  const state = async () => page.evaluate(() => JSON.parse(localStorage.getItem('lookama.v1')))
  await page.goto(address())
  await page.waitForSelector('#guide .primary')
  await page.evaluate(() => document.fonts.ready)
  assert.equal(await cards.count(), 6)
  for (let i = 1; i <= 4; i++) {
    assert.doesNotMatch(await page.locator('#guide').innerText(), /\bMac\b|macOS|⌘/)
    await shot('60-onboarding-' + i)
    await click('#guide .primary')
  }
  await clean()
  assert.ok(!(await state()).tour)
  assert.ok(await page.isHidden('#guide'))
  assert.equal(await page.locator('#traffic button').count(), 3)
  for (const id of ['minimize', 'zoom', 'close']) {
    await page.locator('#traffic button').nth(['close', 'minimize', 'zoom'].indexOf(id)).click()
    assert.ok(await page.evaluate((id) => window.messages.includes('window:' + id), id))
  }
  assert.deepEqual(
    await page.evaluate(() =>
      ['header', '#name', '#traffic', '.nw'].map(
        (s) => getComputedStyle(document.querySelector(s)).webkitAppRegion
      )
    ),
    ['drag', 'no-drag', 'no-drag', 'no-drag']
  )
  if (lang === 'zh') await setTime(19, 58)
  else await setTime(20, 9)
  await cards.nth(1).click()
  await clean()
  await shot('01-main-static')
  const rect = await page.locator('#stage').boundingBox()
  assert.deepEqual(rect, { x: 65, y: 72, width: 910, height: 512 })
  await page.mouse.move(350, 330)
  await page.waitForSelector('#frame.overAvatar')
  await shot('02-main-hover')
  await page.mouse.move(790, 355)
  await page.waitForSelector('#frame.overTime')
  await page.mouse.move(104, 108)
  assert.ok(!(await page.locator('#frame.overAvatar,#frame.overTime').count()))
  await click('#stage')
  await page.mouse.move(800, 200, { steps: 6 })
  await page.waitForTimeout(250)
  assert.ok(await page.isVisible('#stop'))
  await shot('03-main-live')
  await click('#expand')
  assert.ok(await page.evaluate(() => window.messages.includes('preview:panel')))
  await click('#stop')
  assert.ok(await page.isHidden('#stop'))
  const presets = ['pudding', 'blueberry', 'donut', 'soda', 'mango', 'mochi']
  for (let i = 0; i < 6; i++) {
    if (i === 1) continue
    if (lang === 'zh') await setTime(20, i >= 4 ? 7 : 6)
    await cards.nth(i).click()
    await clean()
    const preset = presets[i]
    assert.equal((await state()).selected, preset)
    if (lang === 'zh') {
      await shot('05-scheme-' + preset)
      if ([3, 4].includes(i)) {
        await click('#edit')
        const type = i === 3 ? 'eyes' : 'figure'
        for (let n = 0; n < (i === 3 ? 4 : 5); n++) {
          if (file)
            await page.locator('aside .scroll').evaluate((el, n) => (el.scrollTop = n * 500), n)
          await shot('12-editor-' + type + '-type-' + (n + 1))
        }
        await esc()
      }
    }
    await click('#stage')
    await page.mouse.move(270, 240, { steps: 6 })
    await page.mouse.click(390, 360)
    await esc()
  }
  if (lang === 'zh') await setTime(19, 59)
  else await setTime(20, 10)
  await cards.nth(1).click()
  await click('#edit')
  assert.equal(await page.locator('aside .type').count(), 3)
  assert.equal(await page.locator('aside .palette').count(), 6)
  assert.deepEqual(await page.locator('#stage').boundingBox(), {
    x: 24,
    y: 174,
    width: 648,
    height: 364
  })
  for (let i = 0; i < 5; i++) {
    if (file) await page.locator('aside .scroll').evaluate((el, n) => (el.scrollTop = n * 500), i)
    await shot('10-editor-0' + (i + 1))
  }
  await click('aside .more')
  await shot('11-editor-more-menu')
  await esc()
  await esc()
  await setTime(20, lang === 'zh' ? 2 : 11)
  await click('#rail .catalog')
  assert.equal(await page.locator('.libraryItem').count(), 7)
  await shot('20-scheme-library')
  await page.locator('.libraryItem .more').nth(2).click()
  await shot('21-scheme-library-card-menu')
  await setTime(20, lang === 'zh' ? 4 : 11)
  await page.locator('#menu button').last().click()
  await shot('22-delete-scheme-confirm')
  await esc()
  await page.locator('.libraryItem .more').nth(2).click()
  await page.locator('#menu button').nth(1).click()
  await shot('23-rename-scheme')
  await esc()
  await click('.libraryItem .add')
  await shot('24-new-scheme')
  await esc()
  await esc()
  await click('#gear')
  await setTime(20, lang === 'zh' ? 5 : 12)
  await shot('30-settings-01')
  await panelScroll('.settings .scroll', 1)
  await shot('30-settings-02')
  await click('.settings .destructive')
  await shot('32-erase-data-confirm', 'dialog')
  await esc()
  await page.locator('nav button').nth(1).click()
  await shot('33-settings-screensaver')
  await panelScroll('.settings .scroll', 1)
  await shot('34-settings-screensaver-2')
  await page.locator('nav button').last().click()
  await shot('35-settings-about')
  await esc()
  await setTime(20, lang === 'zh' ? 6 : 13)
  await cards.nth(1).click()
  await cards.nth(2).click({ button: 'right' })
  await shot('40-scheme-bar-context-menu')
  await esc()
  await click('#name')
  await shot('41-inline-rename')
  await esc()
  await page.evaluate(() => window.receive({ data: { confirm: true } }))
  await shot('51-quit-confirm', 'dialog')
  await esc()
  if (file) {
    const tray = await ctx.newPage()
    await tray.clock.setFixedTime(new Date(2026, 11, 17, 20, lang === 'zh' ? 6 : 13))
    await tray.setViewportSize({ width: 292, height: 400 })
    await tray.goto(address({ mode: 'tray' }))
    await tray.waitForSelector('.trayStage')
    await tray.waitForTimeout(250)
    await tray.screenshot({ path: file + '/50-menubar-panel.png' })
    await tray.close()
    if (lang === 'zh') {
      const full = await ctx.newPage()
      await full.clock.setFixedTime(new Date(2026, 11, 17, 19, 58))
      await full.setViewportSize({ width: 1920, height: 1080 })
      await full.goto(address({ mode: 'full' }))
      await full.waitForTimeout(400)
      await full.screenshot({ path: file + '/04-fullscreen-preview.png' })
      await full.close()
    }
  }
  await click('#edit')
  await click('#stage')
  assert.ok((await page.isHidden('aside')) && (await page.isVisible('#stop')))
  await cards.nth(3).click()
  assert.ok(await page.isVisible('#stop'))
  await esc()
  await cards.nth(1).click()
  if (lang === 'zh') {
    for (const index of [2, 4, 5, 1]) {
      await cards.nth(index).click()
      await click('#edit')
      const { failures, count } = await page.evaluate(async () => {
        const query = (s) => document.querySelector('aside ' + s)
        const frame = () =>
          new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)))
        const canvas = document.getElementById('stage'),
          context = canvas.getContext('2d')
        const digest = () => {
          const data = context.getImageData(0, 0, canvas.width, canvas.height).data
          let hash = 0
          for (let j = 0; j < data.length; j += 12)
            hash = Math.imul(hash ^ ((data[j] << 16) | (data[j + 1] << 8) | data[j + 2]), 16777619)
          return hash
        }
        let count = 0
        const failures = []
        for (const grid of document.querySelectorAll('aside [data-part],aside .clocks')) {
          const part = grid.dataset.part
          const selector = part ? '[data-part="' + part + '"]' : '.clocks'
          const original = [...query(selector).children].findIndex((b) =>
            b.classList.contains('selected')
          )
          const images = new Set()
          for (let i = 0; i < grid.childElementCount; i++) {
            query(selector).children[i].click()
            await frame()
            const hash = digest()
            if (images.has(hash)) failures.push([selector, i])
            count++
            images.add(hash)
          }
          if (original >= 0) query(selector).children[original].click()
        }
        return { failures, count }
      })
      assert.deepEqual(
        failures,
        [],
        'preview options for ' + presets[index] + ' ' + JSON.stringify(failures)
      )
      assert.ok(count >= 25)
      await esc()
    }
    await cards.nth(1).click()
  }
  await click('#edit')
  await page.locator('aside .parts').nth(3).locator('button').nth(2).click()
  assert.equal((await state()).list[1].accessory, 'roundGlasses')
  await page.locator('aside .parts').nth(4).locator('button').nth(1).click()
  assert.equal((await state()).list[1].neck, 'bowTie')
  await esc()
  await page.reload()
  await click('#edit')
  assert.equal((await state()).list[1].accessory, 'roundGlasses')
  assert.equal((await state()).list[1].neck, 'bowTie')
  await click('aside .palette')
  assert.equal((await state()).list[1].body, '#2FBFA0')
  await click('aside .sectionTitle')
  assert.ok(await page.isHidden('aside .types'))
  await click('aside .sectionTitle')
  await esc()
  {
    await page.mouse.move(313, 294)
    await page.mouse.down()
    await page.mouse.move(338, 280, { steps: 8 })
    await page.mouse.up()
    const l = async () => (await state()).list[1].placements['panel:h']
    assert.ok((await l()).x > -0.8996 && (await page.isHidden('#stop')))
    const before = await l()
    const corner = page.locator('#handles .bounds.zoom b').last()
    await page.evaluate(() => new Promise(requestAnimationFrame))
    await corner.waitFor({ state: 'visible' })
    const rect = await corner.boundingBox()
    await page.mouse.move(rect.x + 4, rect.y + 4, { steps: 8 })
    await page.mouse.down()
    await page.mouse.move(rect.x - 21, rect.y - 21, { steps: 6 })
    await page.mouse.up()
    assert.ok((await l()).zoom < before.zoom)
    await page.mouse.move(800, 335)
    await page.waitForSelector('#frame.overTime')
    await page.mouse.wheel(0, -90)
    await page.waitForTimeout(420)
    assert.ok((await l()).size > before.size)
  }
  await click('#rail .catalog')
  const previews = page.locator('.libraryItem button.previewBox')
  await previews.nth(2).dragTo(previews.first())
  assert.equal((await state()).list[0].id, 'donut')
  await previews.first().dragTo(previews.nth(2))
  assert.equal((await state()).list[0].id, 'pudding')
  await esc()
  await cards.first().click({ button: 'right' })
  await click('#menu button')
  assert.equal(await cards.count(), 7)
  await click('#name')
  await page.fill('#rename', 'Test <b>')
  await press('Enter')
  await page.reload()
  assert.equal(await page.textContent('#name'), 'Test <b>')
  await page.evaluate(() => {
    const key = 'lookama.v1',
      s = JSON.parse(localStorage.getItem(key))
    for (const k of ['version', 'shortcut', 'display']) delete s[k]
    delete s.list[4].mouth
    delete s.list[5].eyes
    localStorage.setItem(key, JSON.stringify(s))
  })
  await page.reload()
  await click('#name')
  await press('Escape')
  assert.equal(await page.textContent('#name'), 'Test <b>')
  await page.evaluate(() =>
    window.receive({
      data: {
        screens: [
          { id: 'new', w: 2560, h: 1600 },
          { id: 'panel', w: 3840, h: 2160 }
        ]
      }
    })
  )
  await page.selectOption('#displays', 'new')
  assert.equal((await state()).display, 'new')
  assert.match(await page.locator('#monitor span').innerText(), /16:10/)
  await page.evaluate(() =>
    window.receive({
      data: { screens: [{ id: 'panel', w: 3840, h: 2160 }], system: { chosen: false } }
    })
  )
  assert.ok(await page.isDisabled('#play'))
  await click('#setup')
  await click('.settings .number + .rowTitle + button')
  assert.ok(await page.evaluate(() => window.messages.includes('install')))
  await click('.shortcut')
  await press('Control+Alt+L')
  assert.ok(await page.evaluate(() => window.messages.includes('shortcut:Ctrl+Alt+L')))
  await page.evaluate(() => window.receive({ data: { shortcut: 'Ctrl+Alt+L', error: false } }))
  assert.equal((await state()).shortcut, 'Ctrl+Alt+L')
  await click('.shortcut')
  await press('Backspace')
  assert.ok(await page.evaluate(() => window.messages.includes('shortcut:')))
  await page.evaluate(() => window.receive({ data: { shortcut: '', error: false } }))
  await esc()
  await click('#gear')
  await page
    .locator('.segment')
    .first()
    .locator('button')
    .nth(lang === 'zh' ? 0 : 1)
    .click()
  assert.equal((await state()).language, lang === 'zh' ? 'en' : 'zh-Hans')
  await esc()
  await page.setViewportSize({ width: 820, height: 560 })
  await click('#edit')
  await shot('small-editor')
  await esc()
  await page.setViewportSize({ width: 720, height: 460 })
  await click('#gear')
  const box = await page.locator('.settings').boundingBox()
  assert.ok(box.x >= 0 && box.y >= 0 && box.x + box.width <= 720 && box.y + box.height <= 460)
  assert.ok(
    await page.locator('.settings .scroll').evaluate((n) => n.clientWidth === n.scrollWidth)
  )
  await esc()
  await page.setViewportSize({ width: 820, height: 560 })
  for (let i = 0; i < 7; i++) {
    await cards.first().click({ button: 'right' })
    await page.locator('#menu button').last().click()
    await click('dialog .primary')
  }
  await page.reload()
  await page.waitForSelector('#empty')
  assert.equal(await cards.count(), 0)
  await click('#empty')
  await click('dialog .primary')
  assert.equal(await cards.count(), 1)
  await esc()
  await click('#gear')
  await click('.destructive')
  await click('dialog .primary')
  await click('.skip')
  assert.equal(await cards.count(), 6)
  if (lang === 'zh') {
    for (const [w, h] of [
      [900, 1440],
      [1440, 900],
      [1920, 1080]
    ]) {
      await page.goto(address({ screens: [{ id: 'panel', w, h }] }))
      for (let i = 0; i < 6; i++) {
        await cards.nth(i).click()
        await page.waitForTimeout(85)
        const info = await page.locator('#stage').evaluate((c) => {
          const ctx = c.getContext('2d'),
            pixels = ctx.getImageData(0, 0, c.width, c.height).data
          const colors = new Set()
          for (let j = 0; j < pixels.length; j += 160) colors.add(pixels.slice(j, j + 3).join(','))
          return [c.width / c.height, colors.size]
        })
        assert.ok(Math.abs(info[0] - w / h) < 0.012 && info[1] > 4, JSON.stringify(info))
      }
    }
    for (const mode of ['mini', 'saver', 'full']) {
      await page.goto(address({ mode }))
      const r = await page.locator('#stage').boundingBox()
      assert.equal(r.width, 820)
      assert.equal(r.height, 560)
      assert.equal(await page.isVisible('#traffic'), false)
    }
  }
  assert.deepEqual(errors, [])
  await ctx.close()
  console.log(lang, 'passed')
}
try {
  await test('zh')
  await test('en')
} finally {
  await browser.close()
  await server.httpServer.close()
}
