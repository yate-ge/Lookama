import { pt } from './math'
import { symbolBounds, symbolReach, type SymbolName } from './symbols'
type Box = { x: number; y: number; w: number; h: number }
type Seat = 'beside' | 'overHead' | 'above' | 'besideEyes'
export function markSeat(
  name: SymbolName,
  kind: Seat,
  box: Box,
  intensity: number,
  left = false,
  eye = 0
) {
  const b = symbolBounds(name, intensity),
    grow = 0.9 + 0.2 * intensity
  const head = kind === 'beside' || kind === 'overHead'
  let k = ((head ? box.w * 0.17 : eye * 0.56) / 71) * grow
  const mid = box.x + box.w / 2
  if (kind === 'above') k = Math.min(k, box.w / (b[2] - b[0]))
  if (kind === 'above' || kind === 'overHead')
    return {
      k,
      at: pt(
        mid - ((b[0] + b[2]) * k) / 2,
        box.y - (head ? box.w * 0.017 : eye * 0.06) - b[3] * k
      )
    }
  const inset = head ? 0 : eye * 0.06
  const x = left ? box.x + inset - b[2] * k : box.x + box.w - inset - b[0] * k
  return { k, at: pt(x, box.y + (head ? 71 * k : eye * 0.1) - b[3] * k) }
}
export function pickSeat(
  name: SymbolName,
  seats: ReturnType<typeof markSeat>[],
  still: boolean,
  w: number,
  h: number,
  top: number,
  clearOf?: Box
) {
  const reach = symbolReach(name, still)
  const fits = ({ at, k }: (typeof seats)[0]) =>
    at.x + reach[0] * k >= 0 &&
    at.x + reach[2] * k <= w &&
    at.y + reach[1] * k >= top &&
    at.y + reach[3] * k <= h
  const clear = ({ at, k }: (typeof seats)[0]) =>
    !clearOf ||
    at.x + reach[0] * k >= clearOf.x + clearOf.w ||
    at.x + reach[2] * k <= clearOf.x ||
    at.y + reach[1] * k >= clearOf.y + clearOf.h ||
    at.y + reach[3] * k <= clearOf.y
  return (
    seats.find((s) => fits(s) && clear(s)) ??
    seats.find(clear) ??
    seats.find(fits) ??
    seats[0]
  )
}
