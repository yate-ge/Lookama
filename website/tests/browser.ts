import { chromium, firefox, webkit } from 'playwright-core'
import { createServer } from 'vite'
import { mkdir } from 'node:fs/promises'
import { existsSync } from 'node:fs'
import assert from 'node:assert/strict'
const server = await createServer({
  server: { host: '127.0.0.1', port: 0 },
  logLevel: 'error'
})
await server.listen()
const url = server.resolvedUrls!.local[0]
const chrome =
  process.env.CHROME_PATH ??
  [
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/usr/bin/chromium',
    '/usr/bin/google-chrome'
  ].find(existsSync)
try {
  const browser =
    process.env.SHOT_BROWSER === 'webkit'
      ? await webkit.launch()
      : process.env.SHOT_BROWSER === 'firefox'
        ? await firefox.launch()
        : await chromium.launch({
            executablePath: chrome,
            headless: true,
            args: [
              '--disable-crash-reporter',
              '--disable-breakpad',
              '--disable-dev-shm-usage'
            ]
          })
  try {
    await mkdir('.shots/browser', { recursive: true })
    for (const lang of ['en', 'zh'])
      for (const width of [320, 360, 390, 1440]) {
        const tab = await browser.newPage({
          viewport: {
            width,
            height: width === 320 ? 568 : width < 400 ? 640 : 900
          }
        })
        await tab.goto(url + '?lang=' + lang)
        await tab.waitForSelector('nav [aria-current="page"]')
        const buttons = await tab.locator('.downloads a').evaluateAll((links) =>
          links.map((a) => {
            const box = a.getBoundingClientRect(),
              text = document.createRange()
            text.selectNodeContents(a)
            return {
              left: box.left,
              right: box.right,
              top: box.top,
              ink: text.getBoundingClientRect().width,
              w: box.width
            }
          })
        )
        assert.equal(
          await tab.locator('html').getAttribute('lang'),
          lang === 'zh' ? 'zh-Hans' : 'en'
        )
        for (const b of buttons) {
          assert.ok(b.left >= 0 && b.right <= width && b.ink <= b.w)
        }
        assert.equal(buttons[0].top, buttons[1].top)
        if (width <= 360) {
          const gap = await tab.evaluate(() => {
            const dot = document.querySelector('nav [aria-current="page"]')!
            const box = dot.getBoundingClientRect()
            const ink = parseFloat(getComputedStyle(dot, '::after').height)
            return (
              box.top +
              (box.height - ink) / 2 -
              document.querySelector('#store')!.getBoundingClientRect().bottom
            )
          })
          assert.ok(gap >= 10, width + 'px page-dot clearance ' + gap)
          if (lang === 'zh')
            assert.equal(await tab.locator('#mac').innerText(), '下载 Mac 版')
        }
        await tab.close()
      }
    for (const [w, h] of [
      [1440, 900],
      [390, 844],
      [360, 640],
      [844, 390],
      [2560, 1440]
    ]) {
      const page = await browser.newPage({
        viewport: { width: w, height: h },
        deviceScaleFactor: 1
      })
      const errors: string[] = []
      page.on('pageerror', (e) => errors.push(e.message))
      await page.goto(url + '?lang=zh')
      await page.evaluate(() => document.fonts.ready)
      await page.mouse.move(
        w * (w > h ? 0.78 : 0.51),
        h * (w > h ? 0.367 : 0.557)
      )
      const progress =
        w === 1440 || w === 390
          ? Array.from({ length: 13 }, (_, i) => i / 4)
          : [0, 1, 2, 3]
      for (const p of progress) {
        await page.evaluate((p) => {
          document.documentElement.classList.add('driving')
          scrollTo(0, document.querySelector('section')!.clientHeight * p)
        }, p)
        await page.waitForTimeout(900)
        assert.equal(
          await page.locator('nav [aria-current]').getAttribute('aria-label'),
          '第 ' + (Math.round(p) + 1) + ' 页'
        )
        await page.screenshot({
          path: '.shots/browser/' + w + 'x' + h + '-' + p + '.png'
        })
      }
      assert.deepEqual(errors, [])
      await page.close()
    }
    const page = await browser.newPage({
      viewport: { width: 390, height: 844 },
      hasTouch: true,
      reducedMotion: 'reduce'
    })
    await page.goto(url + '?lang=zh')
    await page.getByRole('button', { name: '第 3 页' }).tap()
    await page.waitForTimeout(800)
    assert.equal(
      await page.locator('nav [aria-current]').getAttribute('aria-label'),
      '第 3 页'
    )
    const position = await page.evaluate(() => scrollY)
    await page.touchscreen.tap(12, 180)
    assert.equal(await page.evaluate(() => scrollY), position)
    if (browser.browserType().name() === 'chromium') {
      const cdp = await page.context().newCDPSession(page)
      await cdp.send('Input.dispatchTouchEvent', {
        type: 'touchStart',
        touchPoints: [{ x: 100, y: 600 }]
      })
      for (let y = 570; y >= 120; y -= 30) {
        await cdp.send('Input.dispatchTouchEvent', {
          type: 'touchMove',
          touchPoints: [{ x: 100, y }]
        })
        await page.waitForTimeout(16)
      }
      await cdp.send('Input.dispatchTouchEvent', {
        type: 'touchEnd',
        touchPoints: []
      })
      await page.waitForFunction((before) => scrollY > before + 100, position)
      await page.getByRole('button', { name: '第 3 页' }).tap()
      await page.waitForFunction(
        () =>
          Math.abs(
            scrollY - 2 * document.querySelector('section')!.clientHeight
          ) < 1
      )
      await cdp.detach()
    }
    await page.setViewportSize({ width: 844, height: 390 })
    await page.waitForTimeout(500)
    assert.equal(
      await page.evaluate(() =>
        Math.round(scrollY / document.querySelector('section')!.clientHeight)
      ),
      2
    )
    await page.keyboard.press('End')
    await page.waitForTimeout(700)
    await page.keyboard.press('Home')
    await page.waitForTimeout(700)
    assert.equal(await page.evaluate(() => scrollY), 0)
    const storeURL = 'https://apps.apple.com/app/lookama/id6837360603'
    await page.context().route(storeURL, (route) => route.fulfill({ body: 'App Store' }))
    const [store] = await Promise.all([
      page.waitForEvent('popup'),
      page.getByRole('link', { name: 'App Store' }).click()
    ])
    await store.waitForURL(storeURL)
    assert.equal(await page.getByRole('status').textContent(), '')
    await store.close()
    await page.close()
  } finally {
    await browser.close()
  }
} finally {
  await server.close()
}
