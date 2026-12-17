import { build } from '../website/node_modules/vite/dist/node/index.js'
import { readFileSync, writeFileSync, copyFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { createCanvas, loadImage } from '../website/node_modules/@napi-rs/canvas/index.js'
const icon = await loadImage(
  fileURLToPath(new URL('../website/public/apple-touch-icon.png', import.meta.url))
)
const sizes = [16, 24, 32, 48, 64, 96, 128, 180]
const header = Buffer.alloc(6 + sizes.length * 16)
header.writeUInt16LE(1, 2)
header.writeUInt16LE(sizes.length, 4)
let offset = header.length
const images = sizes.map((size, index) => {
  const canvas = createCanvas(size, size),
    ctx = canvas.getContext('2d')
  ctx.drawImage(icon, 0, 0, size, size)
  const png = canvas.toBuffer('image/png'),
    i = 6 + index * 16
  header[i] = header[i + 1] = size
  header.writeUInt16LE(1, i + 4)
  header.writeUInt16LE(32, i + 6)
  header.writeUInt32LE(png.length, i + 8)
  header.writeUInt32LE(offset, i + 12)
  offset += png.length
  return png
})
writeFileSync(new URL('Lookama.ico', import.meta.url), Buffer.concat([header, ...images]))
const root = fileURLToPath(new URL('.', import.meta.url))
const icons = {}
for (const id of [
  'arrows-out-simple',
  'gear',
  'grid-four',
  'plus-bold',
  'palette-fill',
  'x',
  'minus-bold',
  'play-fill',
  'stop-fill',
  'monitor',
  'caret-left-bold',
  'caret-right-bold',
  'caret-down-bold',
  'caret-up-down',
  'check-bold',
  'check-circle-fill',
  'dots-three-bold',
  'info',
  'moon',
  'power',
  'windows-logo',
  'warning',
  'copy',
  'pencil-simple',
  'trash',
  'eye',
  'prohibit',
  'frame-corners',
  'screencast',
  'eyes-fill',
  'lock-simple',
  'arrow-counter-clockwise'
]) {
  const style = id.match(/-(fill|bold)$/)?.[1] ?? 'regular'
  const file = new URL(
    './node_modules/@phosphor-icons/core/assets/' + style + '/' + id + '.svg',
    import.meta.url
  )
  icons[id] = 'data:image/svg+xml;base64,' + readFileSync(file).toString('base64')
}
const source = (file) => readFileSync(new URL('../Sources/WatchU/' + file, import.meta.url), 'utf8')
const strings = Object.fromEntries(
  ['en', 'zh-Hans'].map((lang) => {
    const lines = source('Resources/' + lang + '.lproj/Localizable.strings')
    return [
      lang,
      Object.fromEntries(
        [...lines.matchAll(/^"([^"]+)"\s*=\s*("(?:[^"\\]|\\.)*");/gm)]
          .filter((m) => !m[1].startsWith('website.'))
          .map((m) => [m[1], JSON.parse(m[2])])
      )
    ]
  })
)
const ratios = {
  wide: 16 / 9,
  tablet: 1.45,
  phone: 2.17,
  tabletUp: 0.7,
  wideUp: 9 / 16,
  phoneUp: 0.46
}
const presets = [
  ...source('Avatar.swift').matchAll(
    /scheme\("(\w+)", "\w+", \.(\w+), body: "(#\w+)", eyes: "(#\w+)", background: "(#\w+)",([\s\S]*?)\]\)/g
  )
].map(([, id, kind, body, eye, bg, rest]) => {
  const layouts = [...rest.matchAll(/at\((\w+), ([^)]+)\)/g)].map(([, ratio, args]) => {
    const [zoom, x, y, size] = args.replace('time: ', '').split(',').map(Number)
    return { ratio: ratios[ratio], zoom, x, y, size: size ?? 0.26 }
  })
  const glow = rest.match(/size: ([.\d]+), brightness: ([.\d]+)/)
  if (!layouts.length || layouts.some((l) => !l.ratio)) throw Error(id)
  return {
    id,
    kind,
    body,
    eye,
    bg,
    layouts,
    clock: rest.includes('time: true'),
    radius: Number(glow?.[1] ?? 1.3),
    brightness: Number(glow?.[2] ?? 0.35)
  }
})
const avatar = source('Avatar.swift')
const palettes = [
  ...avatar.matchAll(/\.init\(id: "(\w+)", background: "(#\w+)", body: "(#\w+)", eyes: "(#\w+)"\)/g)
].map(([, id, bg, body, eye]) => ({ id, bg, body, eye }))
const colors = [...avatar.matchAll(/\.init\(id: "(#\w+)", nameKey: "(avatar\.color\.\w+)"\)/g)].map(
  ([, hex, name]) => ({ hex, name })
)
if (presets.length !== 6 || palettes.length !== 6 || colors.length !== 12)
  throw Error('Check Mac preset definitions')
await build({
  root,
  configFile: false,
  base: './',
  define: { MAC: JSON.stringify({ strings, presets, palettes, colors, icons }) },
  build: { target: 'es2022' }
})
writeFileSync(
  new URL('./dist/storage.html', import.meta.url),
  '<!doctype html><title>Lookama</title>'
)
for (const [name, file] of [
  ['@phosphor-icons/core', 'Phosphor'],
  ['@fontsource-variable/nunito', 'Nunito']
]) {
  copyFileSync(
    new URL('./node_modules/' + name + '/LICENSE', import.meta.url),
    new URL('./dist/' + file + '-LICENSE.txt', import.meta.url)
  )
}
copyFileSync(
  new URL('../website/public/apple-touch-icon.png', import.meta.url),
  new URL('./dist/lookama.png', import.meta.url)
)
