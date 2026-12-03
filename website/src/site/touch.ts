import { pt, type Point } from '../engine/math'
export class Tap {
  private down?: { last: Point; time: number; distance: number }
  start(at: Point, time: number) {
    this.down = { last: at, time, distance: 0 }
  }
  move(at: Point) {
    const d = this.down
    if (d) {
      d.distance += Math.hypot(at.x - d.last.x, at.y - d.last.y)
      d.last = at
    }
  }
  possible(time: number) {
    return !!this.down && time - this.down.time < 0.5 && this.down.distance < 10
  }
  end(at: Point, time: number) {
    this.move(at)
    const matches = this.possible(time)
    this.cancel()
    return matches
  }
  cancel() {
    this.down = undefined
  }
}

interface Surface {
  look(at: Point, target: EventTarget | null, possibleTap: boolean): void
  press(at: Point, target: EventTarget | null): void
  tap(at: Point, target: EventTarget | null): void
  release(): void
}
export function bindTouch(host: Window, surface: Surface) {
  const tap = new Tap(),
    passive = { passive: true }
  let finger: number | undefined,
    lastEnd = -Infinity
  function end() {
    finger = undefined
    tap.cancel()
    surface.release()
  }
  host.addEventListener(
    'touchstart',
    (e) => {
      if (e.touches.length !== 1) {
        if (finger !== undefined) end()
        return
      }
      const touch = e.touches[0],
        at = pt(touch.clientX, touch.clientY)
      finger = touch.identifier
      tap.start(at, e.timeStamp / 1000)
      surface.look(at, e.target, true)
      surface.press(at, e.target)
    },
    passive
  )
  host.addEventListener(
    'touchmove',
    (e) => {
      const touch = Array.from(e.touches).find((t) => t.identifier === finger)
      if (!touch) return
      const at = pt(touch.clientX, touch.clientY)
      tap.move(at)
      surface.look(at, e.target, tap.possible(e.timeStamp / 1000))
    },
    passive
  )
  host.addEventListener(
    'touchend',
    (e) => {
      lastEnd = performance.now()
      const touch = Array.from(e.changedTouches).find(
        (t) => t.identifier === finger
      )
      if (!touch) return
      const at = pt(touch.clientX, touch.clientY)
      const qualifies = tap.end(at, e.timeStamp / 1000)
      surface.look(at, e.target, qualifies)
      if (qualifies) surface.tap(at, e.target)
      end()
    },
    passive
  )
  host.addEventListener(
    'touchcancel',
    () => {
      if (finger !== undefined) end()
    },
    passive
  )
  return {
    get holding() {
      return finger !== undefined
    },
    get justEnded() {
      return performance.now() - lastEnd < 650
    }
  }
}
