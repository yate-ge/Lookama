import assert from 'node:assert/strict'
import type { Browser } from 'playwright-core'

export async function testLanguageSwitch(browser: Browser, origin: string) {
  for (const width of [1440, 320]) {
    const page = await browser.newPage({
      locale: 'en-US',
      viewport: { width, height: width === 320 ? 568 : 900 },
      reducedMotion: 'reduce',
      isMobile: width === 320,
      hasTouch: width === 320
    })
    try {
      await page.goto(origin + '?ref=site')
      await page.waitForURL(origin + 'en/?ref=site')
      const bar = page.locator('#site-links .language-link')
      const info = page.locator('#info')
      const footer = info.locator('.language-link')
      const mac = await page.locator('#mac').getAttribute('href')
      assert.equal(await bar.innerText(), '中文')
      assert.equal(await bar.getAttribute('lang'), 'zh-Hans')
      const bounds = await bar.boundingBox()
      assert.ok(bounds && bounds.height >= 44 && bounds.width >= 44)
      assert.ok(width === 320 ? bounds.x < 30 : bounds.x > width / 2)
      await page.locator('nav button').nth(2).click()
      await page.waitForSelector('nav button:nth-child(3)[aria-current]')
      await bar.focus()
      await bar.press('Enter')
      await page.waitForURL(origin + 'zh/?ref=site#3')
      await page.waitForSelector('nav button:nth-child(3)[aria-current]')
      assert.equal(await bar.innerText(), 'English')
      assert.equal(await page.locator('#mac').getAttribute('href'), mac)
      await page.goto(origin + 'privacy/')
      await page.waitForURL(origin + 'zh/privacy/')
      await page.goto(origin + 'zh/?ref=site#3')
      await page.locator('#info-entry').click()
      await info.locator('a[data-page=support]').click()
      await footer.click()
      await page.waitForURL(origin + 'en/support/?ref=site#3')
      await page.waitForSelector('#info:modal[data-page=support]')
      assert.equal(await footer.innerText(), '中文')
      await page.keyboard.press('Escape')
      await page.waitForURL(origin + 'en/?ref=site#3')
      await page.waitForSelector('nav button:nth-child(3)[aria-current]')
      await page.goto(origin + 'privacy/?lang=zh')
      await page.waitForURL(origin + 'zh/privacy/')
      await page.goto(origin)
      await page.waitForURL(origin + 'en/')
    } finally {
      await page.close()
    }
  }
}
