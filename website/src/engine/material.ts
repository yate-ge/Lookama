import type { Matrix } from './math'
import type { Shape } from './geometry'
import {
  bake,
  bounds,
  surface,
  type Finish,
  type MaterialRequest,
  type Surface
} from './lighting'
type Box = ReturnType<typeof bounds>
type Texture = Surface | ImageBitmap
const cache = new Map<string, Texture>(),
  recent = new Map<Finish, string>(),
  pending = new Set<Finish>()
let worker: Worker | undefined
function remember(key: string, kind: Finish, image: Texture) {
  cache.set(key, image)
  recent.set(kind, key)
  if (cache.size > 32) {
    const oldest = cache.keys().next().value!,
      old = cache.get(oldest)!
    cache.delete(oldest)
    if ('close' in old) old.close()
  }
}
export function prepareMaterials(background: Worker) {
  worker = background
  worker.onmessage = ({
    data
  }: {
    data: { key: string; kind: Finish; image: ImageBitmap }
  }) => {
    pending.delete(data.kind)
    remember(data.key, data.kind, data.image)
  }
  worker.onerror = () => {
    worker?.terminate()
    worker = undefined
    pending.clear()
  }
}
export function paintMaterial(
  ctx: CanvasRenderingContext2D,
  shape: Shape,
  kind: Finish,
  ink: string,
  m: Matrix,
  box: Box,
  turnX: number,
  turnY: number
) {
  const device=ctx.getTransform(), side=Math.max(8,Math.min(256,Math.max(box.w*Math.hypot(device.a,device.b),box.h*Math.hypot(device.c,device.d))))
  const scale = side / Math.max(box.w, box.h),
    w = Math.ceil(box.w * scale),
    h = Math.ceil(box.h * scale)
  const key = [
    kind,shape,ink,Math.round(side),Math.round(box.w/box.h*128),
    Math.round(turnX * 40),
    Math.round(turnY * 40),
    Math.round(Math.atan2(m.b, m.a) * 16)
  ].join('/')
  let texture = cache.get(key)
  if (!texture) {
    const job: MaterialRequest = { key, shape, kind, ink, m, box, turnX, turnY,side }
    const last = recent.get(kind)
    if (last?.startsWith([kind, shape, ink, ''].join('/'))) texture = cache.get(last)
    if (worker && texture) {
      if (!pending.has(kind)) {
        pending.add(kind)
        worker.postMessage(job)
      }
    } else {
      texture = bake(job)
      remember(key, kind, texture)
    }
  }
  ctx.drawImage(texture, box.x, box.y, w / scale, h / scale)
  if (kind === 'softGlow') grain(ctx, box)
}
let grainTile: Surface | undefined
function grain(ctx: CanvasRenderingContext2D, box: Box) {
  if (!grainTile) {
    grainTile = surface(256, 256)
    const cc = grainTile.getContext('2d') as CanvasRenderingContext2D,
      im = cc.createImageData(256, 256)
    let seed = 0x9e3779b97f4a7c15n
    const next = () => {
      seed = BigInt.asUintN(64, seed ^ (seed << 13n))
      seed ^= seed >> 7n
      seed = BigInt.asUintN(64, seed ^ (seed << 17n))
      return Number(seed % 4096n)
    }
    for (let j = 0; j < 256; j++)
      for (let i = 0; i < 256; i++) {
        const t = (next() + next()) / 4095 - 1,
          k = ((255 - j) * 256 + i) * 4
        im.data[k] = im.data[k + 1] = im.data[k + 2] = t > 0 ? 255 : 0
        im.data[k + 3] = Math.round(Math.abs(t) * 0.06 * 255)
      }
    cc.putImageData(im, 0, 0)
  }
  const m = ctx.getTransform(),
    x = Math.round(box.x * m.a + m.e),
    y = Math.round(box.y * m.d + m.f)
  ctx.save()
  ctx.setTransform(1, 0, 0, 1, x, y)
  ctx.imageSmoothingEnabled = false
  for (let j = -256; j < box.h * m.d + 1; j += 256)
    for (let i = -256; i < box.w * m.a + 1; i += 256)
      ctx.drawImage(grainTile, i, j)
  ctx.restore()
}
