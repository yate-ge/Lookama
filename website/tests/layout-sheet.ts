import { chromium } from 'playwright-core'
import { createCanvas, loadImage } from '@napi-rs/canvas'
import { mkdir, writeFile } from 'node:fs/promises'
import { existsSync } from 'node:fs'
import { createServer } from 'vite'
import { reviewSizes } from './viewports'
import { homePreview } from './home-preview'

const engine = process.argv.includes('--engine')
const server = engine
  ? undefined
  : await createServer({
      server: { host: '127.0.0.1', port: 0 },
      logLevel: 'error'
    })
await server?.listen()
try {
  const browser = engine
    ? undefined
    : await chromium.launch({
        executablePath:
          process.env.CHROME_PATH ??
          [
            '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
            '/usr/bin/chromium'
          ].find(existsSync)
      })
  try {
    const sheet = createCanvas(2280, 2080),
      ctx = sheet.getContext('2d')
    ctx.fillStyle = '#f4f3ef'
    ctx.fillRect(0, 0, sheet.width, sheet.height)
    ctx.fillStyle = '#191a18'
    ctx.font = 'bold 42px sans-serif'
    ctx.fillText('Lookama', 32, 62)
    ctx.font = '24px "PingFang SC",sans-serif'
    ctx.fillText('Responsive layouts', 260, 58)
    for (const [i, [w, h]] of reviewSizes.entries()) {
      const tab = await browser?.newPage({
        viewport: { width: w, height: h },
        deviceScaleFactor: 1
      })
      let image
      if (tab) {
        await tab.goto(server!.resolvedUrls!.local[0] + '?lang=zh#1')
        await tab.waitForSelector('nav [aria-current="page"]')
        await tab.evaluate(() => document.fonts.ready)
        await tab.waitForTimeout(400)
        image = await loadImage(await tab.screenshot())
        await tab.close()
      } else image = await homePreview(w, h)
      const x = 32 + (i % 3) * 752,
        y = 108 + Math.floor(i / 3) * 493,
        k = Math.min(719 / w, 437 / h)
      ctx.fillStyle = '#252720'
      ctx.font = 'bold 22px sans-serif'
      ctx.fillText(w + ' × ' + h, x, y + 20)
      ctx.drawImage(image, x, y + 36, w * k, h * k)
    }
    await mkdir('.shots', { recursive: true })
    await writeFile('.shots/layout-sheet.png', sheet.toBuffer('image/png'))
    console.log(
      'Wrote .shots/layout-sheet.png (' +
        (engine ? 'Canvas + Allo glyph outlines' : 'Chromium screenshots') +
        ')'
    )
  } finally {
    await browser?.close()
  }
} finally {
  await server?.close()
}
