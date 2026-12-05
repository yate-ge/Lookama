import assert from 'node:assert/strict'
import { existsSync } from 'node:fs'
import { mkdir, readFile } from 'node:fs/promises'
import { chromium } from 'playwright-core'
import { preview } from 'vite'
import { testLanguageSwitch } from './language-browser'
import {
  htmlLang,
  languages,
  pages,
  routePath,
  siteURL
} from '../src/site/routes'
import { siteLinks } from '../src/links'

for (const id of pages) {
  const html = await readFile('dist/' + id + '/index.html', 'utf8')
  assert.ok(html.includes('id="info" open data-page="' + id + '"'))
}
const server = await preview({
  base: process.env.PANEL_TEST_BASE || '/',
  preview: { host: '127.0.0.1', port: 0 },
  logLevel: 'error'
})
try {
  const origin = server.resolvedUrls!.local[0]
  const browser = await chromium.launch({
    executablePath:
      process.env.CHROME_PATH ??
      [
        '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
        '/usr/bin/chromium',
        '/usr/bin/google-chrome'
      ].find(existsSync)
  })
  try {
    await testLanguageSwitch(browser, origin)
    const sitemap = await readFile('dist/sitemap.xml', 'utf8')
    const robots = await readFile('dist/robots.txt', 'utf8')
    assert.match(robots, /Sitemap: https:\/\/lookama\.yate\.fun\/sitemap.xml/)
    const expectedURLs = languages.flatMap((lang) =>
      (['home', ...pages] as const).map((id) => siteURL(lang, id))
    )
    assert.deepEqual(
      Array.from(sitemap.matchAll(/<loc>([^<]+)<\/loc>/g), (m) => m[1]).sort(),
      expectedURLs.sort()
    )
    for (const lang of languages) {
      const page = await browser.newPage({
        javaScriptEnabled: false,
        locale: lang === 'en' ? 'zh-CN' : 'en-US'
      })
      const titles = new Set(),
        descriptions = new Set()
      for (const id of ['home', ...pages] as const) {
        const response = await page.goto(origin + routePath(lang, id))
        assert.equal(response?.status(), 200)
        assert.equal(
          await page.locator('html').getAttribute('lang'),
          htmlLang[lang]
        )
        assert.equal(
          await page.locator('link[rel=canonical]').getAttribute('href'),
          siteURL(lang, id)
        )
        for (const l of languages)
          assert.equal(
            await page
              .locator('link[hreflang="' + htmlLang[l] + '"]')
              .getAttribute('href'),
            siteURL(l, id)
          )
        assert.equal(
          await page.locator('link[hreflang="x-default"]').getAttribute('href'),
          siteURL('', id)
        )
        const title = await page.title()
        const description = await page
          .locator('meta[name=description]')
          .getAttribute('content')
        assert.ok(title.includes('Lookama') && description)
        titles.add(title)
        descriptions.add(description)
        assert.equal(await page.locator('article').count(), 1)
        if (id !== 'home')
          assert.ok(
            await page.locator('[data-content="' + id + '"]').isVisible()
          )
        const mac = await page.locator('#mac').getAttribute('href')
        assert.ok(mac === siteLinks(true).mac || mac === siteLinks(false).mac)
        assert.equal(
          await page.locator('#github').getAttribute('href'),
          siteLinks(false).github
        )
        assert.equal(
          await page.getByRole('link', { name: 'App Store' }).getAttribute('href'),
          'https://apps.apple.com/app/lookama/id6837360603'
        )
      }
      assert.equal(titles.size, 4)
      assert.equal(descriptions.size, 4)
      await page.close()
      const legacy = await browser.newPage({
        locale: lang === 'zh' ? 'zh-TW' : 'en-US'
      })
      await legacy.goto(origin + 'support/?ref=help#3')
      await legacy.waitForURL(origin + lang + '/support/?ref=help#3')
      await legacy.goto(
        origin + lang + '/?lang=' + (lang === 'zh' ? 'en' : 'zh') + '&ref=old#2'
      )
      await legacy.waitForURL(
        origin + (lang === 'zh' ? 'en' : 'zh') + '/?ref=old#2'
      )
      await legacy.close()
    }
    await mkdir('.shots/info', { recursive: true })
    for (const [width, height, phone] of [
      [1440, 900, false],
      [1280, 360, false],
      [390, 844, true],
      [320, 568, true],
      [844, 390, true]
    ] as const) {
      for (const lang of ['en', 'zh']) {
        const page = await browser.newPage({
          viewport: { width, height },
          isMobile: phone,
          hasTouch: phone,
          locale: lang === 'zh' ? 'zh-CN' : 'en-US',
          reducedMotion: 'reduce'
        })
        const errors: string[] = []
        page.on('pageerror', (err) => errors.push(err.message))
        page.on('response', (res) => {
          if (res.status() >= 400) errors.push(res.status() + ' ' + res.url())
        })
        const dialog = page.locator('#info')
        const query = '?lang=' + lang
        const localeHome = origin + lang + '/'
        const home = localeHome + '#3'
        await page.addInitScript(() => {
          const orig = window.requestAnimationFrame.bind(window)
          window.requestAnimationFrame = (cb) =>
            orig((t) => {
              document.documentElement.dataset.testRaf = String(
                Number(document.documentElement.dataset.testRaf || 0) + 1
              )
              cb(t)
            })
        })
        await page.goto(origin + query + '#3')
        await page.waitForURL(home)
        await page.waitForSelector('nav button:nth-child(3)[aria-current]')
        const entry = page.locator('#info-entry')
        assert.equal(await entry.innerText(), lang === 'zh' ? '关于' : 'About')
        const initialY = await page.evaluate(() => scrollY)
        await (phone ? entry.tap() : entry.click())
        await page.waitForSelector('#info:modal[data-page=about]')
        const geometry = async () =>
          Promise.all(
            [
              dialog,
              dialog.locator('header'),
              dialog.locator('#info-close')
            ].map((element) => element.boundingBox())
          )
        const initial = await geometry()
        assert.equal(
          initial[0]?.height,
          phone ? Math.min(632, height - 12) : Math.min(532, height - 40)
        )
        for (const id of ['about', 'support', 'privacy']) {
          await dialog.locator('a[data-page=' + id + ']').click()
          assert.equal(
            new URL(page.url()).pathname,
            new URL(id + '/', localeHome).pathname
          )
          assert.equal(await dialog.locator('article:visible').count(), 1)
          assert.equal(
            await page.locator('link[rel=canonical]').getAttribute('href'),
            siteURL(lang as 'en' | 'zh', id as (typeof pages)[number])
          )
          assert.equal(
            await page.title(),
            await dialog.locator('a[aria-current]').getAttribute('data-title')
          )
          if (id === 'about')
            assert.ok(
              await dialog
                .locator('img')
                .evaluate((img) => img.complete && img.naturalWidth > 0)
            )
          assert.equal(
            await dialog.locator('a[aria-current]').getAttribute('data-page'),
            id
          )
          assert.deepEqual(await geometry(), initial)
          const box = initial[0]!
          assert.ok(box.x >= -1 && box.width <= width + 1 && box.y >= -1)
          if (phone) assert.ok(Math.abs(box.y + box.height - height) < 2)
          else assert.ok(Math.abs(box.x + box.width / 2 - width / 2) < 2)
          assert.ok(
            await dialog
              .locator('.info-body')
              .evaluate((e) => e.scrollWidth <= e.clientWidth + 1)
          )
          if (id === 'support') {
            const mail = dialog.locator('.info-mail')
            assert.equal(
              await mail.getAttribute('href'),
              'mailto:' + (await mail.innerText())
            )
          }
          if (id === 'privacy' && height <= 480) {
            const scroll = await dialog
              .locator('.info-body')
              .evaluate((body) => {
                const range = body.scrollHeight - body.clientHeight
                body.scrollTop = body.scrollHeight
                const article = body.querySelector('[data-content="privacy"]')!
                return {
                  range,
                  position: body.scrollTop,
                  endVisible:
                    article.getBoundingClientRect().bottom <=
                    body.getBoundingClientRect().bottom + 1
                }
              })
            if (width === 1280 && lang === 'en') assert.ok(scroll.range > 0)
            assert.ok(Math.abs(scroll.position - scroll.range) <= 1)
            assert.ok(scroll.endVisible)
            assert.deepEqual(await geometry(), initial)
            assert.equal(await page.evaluate(() => scrollY), initialY)
          }
          if (width === 1440 || width === 390)
            await page.screenshot({
              path: '.shots/info/' + width + '-' + lang + '-' + id + '.png'
            })
        }
        await page.waitForTimeout(120)
        const pausedFrame = await page
          .locator('html')
          .getAttribute('data-test-raf')
        await page.waitForTimeout(120)
        assert.equal(
          await page.locator('html').getAttribute('data-test-raf'),
          pausedFrame
        )
        await page.keyboard.press('PageDown')
        assert.equal(await page.evaluate(() => scrollY), initialY)
        await page.goBack()
        await page.waitForSelector('#info:not([open])', { state: 'attached' })
        assert.equal(page.url(), home)
        assert.equal(
          await page.evaluate(() => document.activeElement?.id),
          'info-entry'
        )
        await page.goForward()
        await page.waitForSelector('#info:modal[data-page=privacy]')
        await page.keyboard.press('Escape')
        await page.waitForURL(home)
        assert.equal(await page.evaluate(() => scrollY), initialY)
        for (const id of ['support', 'privacy']) {
          const resp = await page.goto(origin + id + '/' + query)
          assert.equal(resp?.status(), 200)
          await page.waitForSelector('#info:modal[data-page=' + id + ']')
          await page.reload()
          await page.waitForSelector('#info:modal[data-page=' + id + ']')
          await dialog.locator('#info-close').click()
          assert.equal(page.url(), localeHome)
          await page.waitForSelector('#info:not([open])', { state: 'attached' })
        }
        assert.deepEqual(errors, [])
        await page.close()
        console.log(width + '×' + height + ' ' + lang + ' passed')
      }
    }
  } finally {
    await browser.close()
  }
} finally {
  await server.close()
}
