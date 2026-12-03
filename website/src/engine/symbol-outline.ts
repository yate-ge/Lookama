import { pt, type Point } from './math'
const cache = new Map<string, Point[]>()
export function outlineSamples(d: string) {
  const known = cache.get(d)
  if (known) return known
  const tokens = d.match(/[MCLZ]|[-+]?(?:\d*\.\d+|\d+)/g)!
  const points: Point[] = []
  let i = 0,
    start = pt(),
    last = pt()
  const next = () => pt(Number(tokens[i++]), Number(tokens[i++]))
  while (i < tokens.length) {
    const command = tokens[i++]
    if (command === 'Z') {
      last = start
      continue
    }
    if (command === 'C') {
      const b = next(),
        c = next(),
        end = next()
      for (let j = 1; j <= 16; j++) {
        const t = j / 16,
          u = 1 - t
        points.push(
          pt(
            last.x * u ** 3 +
              3 * b.x * u * u * t +
              3 * c.x * u * t * t +
              end.x * t ** 3,
            last.y * u ** 3 +
              3 * b.y * u * u * t +
              3 * c.y * u * t * t +
              end.y * t ** 3
          )
        )
      }
      last = end
    } else {
      last = next()
      points.push(last)
      if (command === 'M') start = last
    }
  }
  cache.set(d, points)
  return points
}
