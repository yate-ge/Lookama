import { bake, type MaterialRequest } from './lighting'
self.onmessage = ({ data }: { data: MaterialRequest }) => {
  const image = (bake(data) as OffscreenCanvas).transferToImageBitmap()
  self.postMessage(
    { key: data.key, kind: data.kind, image },
    { transfer: [image] }
  )
}
