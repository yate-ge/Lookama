import glyphs from './letter-contours.json'
import { pt, type Point } from '../engine/math'

function hull(points: Point[]) {
  const ordered = points.sort((a, b) => a.x - b.x || a.y - b.y)
  function chain(list: Point[]) {
    const edge: Point[] = []
    for (const p of list) {
      while (edge.length >= 2) {
        const a = edge[edge.length - 2],
          b = edge[edge.length - 1]
        if ((b.x - a.x) * (p.y - a.y) > (b.y - a.y) * (p.x - a.x)) break
        edge.pop()
      }
      edge.push(p)
    }
    edge.pop()
    return edge
  }
  return chain(ordered).concat(chain(ordered.reverse()))
}
const groups: Point[][] = [[], [], [], []]
glyphs.l.forEach((g, i) => {
  let x = 0,
    y = 0
  for (const m of g.d.matchAll(/([MLQVH])([^MLQVHZ]*)/g)) {
    const startX = x,
      startY = y
    const v = m[2].trim().split(/\s+/).map(Number)
    if (m[1] === 'V') y = v[0]
    else if (m[1] === 'H') x = v[0]
    else {
      x = v[v.length - 2]
      y = v[v.length - 1]
    }
    const add = (a: number, b: number) =>
      groups[i === 0 ? 0 : i < 3 ? 1 : i === 3 ? 2 : 3].push(
        pt((g.x + a - 67.62) / 8384.63, (1563.02 - b) / 8384.63)
      )
    if (m[1] === 'Q') {
      add((startX + v[0]) / 2, (startY + v[1]) / 2)
      add((x + v[0]) / 2, (y + v[1]) / 2)
    }
    add(x, y)
  }
})
const hulls = groups.map(hull)
export function wordBoundary(
  word: Point & { width: number },
  piece: number,
  nx: number,
  ny: number
) {
  let furthest = -Infinity
  for (const p of hulls[piece])
    furthest = Math.max(furthest, p.x * nx + p.y * ny)
  return word.x * nx + word.y * ny + word.width * furthest
}
