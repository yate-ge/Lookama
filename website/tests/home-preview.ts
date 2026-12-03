import './frames'
import { createCanvas, loadImage, Path2D } from '@napi-rs/canvas'
import { readFile } from 'node:fs/promises'
import { Scene } from '../src/site/scene'
import { layout, backgrounds } from '../src/site/layout'
import { titlePose } from '../src/site/title'
import { Cast } from '../src/site/input'
import { downloadWidths, strings } from '../src/site/strings'
import glyphs from '../src/site/letter-contours.json'

async function icon(name: string, ink: string) {
  const svg = await readFile('public/' + name + '.svg', 'utf8')
  return loadImage(
    Buffer.from(svg.replace(/fill="[^"]*"/g, 'fill="' + ink + '"'))
  )
}
const assets = Promise.all([
  icon('gh', '#ffffff'),
  icon('appstore', '#ffffff'),
  icon('appstore', backgrounds[0])
])
export async function homePreview(w: number, h: number) {
  const [github, storeLight, storeDark] = await assets
  const l = layout(w, h),
    cast = new Cast(),
    surface = createCanvas(w, h),
    ctx = surface.getContext('2d')
  ctx.fillStyle = backgrounds[0]
  ctx.fillRect(0, 0, w, h)
  cast.frame()
  new Scene(ctx as unknown as CanvasRenderingContext2D, cast).draw(
    l,
    0,
    8.2,
    1 / 60,
    false
  )
  ctx.fillStyle = '#fff'
  glyphs.l.forEach(({ d }, i) => {
    const f = titlePose(l, 0, i)
    ctx.save()
    ctx.transform(f.k, 0, 0, -f.ky, f.x, f.y)
    ctx.fill(new Path2D(d))
    if (i === 1 || i === 2) {
      ctx.beginPath()
      ctx.arc(647, 557, 108, 0, Math.PI * 2)
      ctx.fill()
    }
    ctx.restore()
  })
  const phone = l.plan.phone,
    unit = Math.min(1.5, Math.max(1, l.scale)),
    [gh, footer, dots] = l.plan.boxes.slice(4)
  const size = phone ? 28 : Math.max(24, Math.min(32, 0.0225 * w)) * unit
  ctx.drawImage(
    github,
    gh.x + 2 + (44 * unit - size) / 2,
    gh.y + 3 + (44 * unit - size) / 2,
    size,
    size
  )
  const { mac, store, gap } = downloadWidths(w, false),
    btnH = 45 * unit,
    y = footer.y + 4
  let x = (w - (mac + store + gap) * unit) / 2
  for (const id of phone ? ['store', 'mac'] : ['mac', 'store']) {
    const bw = (id === 'mac' ? mac : store) * unit,
      primary = phone === (id === 'store')
    ctx.fillStyle = primary ? '#fff' : backgrounds[0]
    ctx.strokeStyle = '#fff'
    ctx.lineWidth = 2
    ctx.beginPath()
    ctx.roundRect(x + 1, y + 1, bw - 2, btnH - 2, btnH / 2)
    ctx.fill()
    ctx.stroke()
    ctx.fillStyle = primary ? backgrounds[0] : '#fff'
    ctx.font =
      '600 ' +
      Math.max(13, Math.min(15, w * 0.039)) * unit +
      'px "Hiragino Sans GB",sans-serif'
    const label = id === 'mac' ? strings.zh.mac : 'App Store',
      iconW = id === 'mac' ? 0 : 20 * unit + 7
    const left = x + (bw - ctx.measureText(label).width - iconW) / 2
    if (id === 'store')
      ctx.drawImage(
        primary ? storeDark : storeLight,
        left,
        y + (btnH - 20 * unit) / 2,
        20 * unit,
        20 * unit
      )
    ctx.textBaseline = 'middle'
    ctx.fillText(label, left + iconW, y + btnH / 2)
    x += bw + gap * unit
  }
  ctx.fillStyle = '#fff'
  for (let i = 0; i < 4; i++) {
    ctx.globalAlpha = i ? 0.36 : 1
    ctx.beginPath()
    ctx.arc(
      dots.x + dots.w / 2 + (phone ? (i - 1.5) * 21 * unit : 0),
      dots.y + dots.h / 2 + (phone ? 0 : (i - 1.5) * 21 * unit),
      (i ? 4 : 6) * unit,
      0,
      Math.PI * 2
    )
    ctx.fill()
  }
  return surface
}
