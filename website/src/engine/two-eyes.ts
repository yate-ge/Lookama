import {
  basis,
  compose,
  matrix,
  pt,
  rad,
  tau,
  type Matrix,
  type Point
} from './math'
import { fitEyeRoom } from './eye-room'
import { pairPose } from './pair-pose'
import { dizzyPupils, dizzyRise, dizzyTilt, preview } from './expression'
import { covered, eye } from './eyes'
import { feeling, type Expression } from './motion'
export function pairLayout(w: number, h: number, zoom: number, y: number) {
  const base = Math.min(w / 460, h / 260),
    scale = base * zoom
  return matrix(
    w / 2,
    h / 2 + y * Math.max(0, h / 2 - 48 * base * Math.min(1.1, zoom)),
    scale
  )
}
export function twoEyes(
  layout: Matrix,
  gaze: Point,
  time: number,
  e: Expression,
  headGaze = gaze,
  pupilSize = 0.42
) {
  const f = feeling(e),
    pose = pairPose(e),
    yaw = headGaze.x * 6.4 * pose.head
  const head = basis(yaw, -headGaze.y * 5.2 * pose.head, yaw * 0.28)
  const split = 16 * rad,
    radius = 0.65 / Math.sin(split),
    spin = e.mood === 'dizzy' && !e.still ? Math.sin((e.age * tau) / 0.8) : 0,
    lean =
      ((spin ? dizzyTilt(e.age, e.intensity ?? 1) : 0) + f.tilt * 0.5) * rad
  const wave =
    e.wave ??
    Math.sin(
      (4 / 3.4 + (time - 4) / (3.4 + 2 * preview[e.mood].drowsiness)) * tau
    )
  const dy =
    pose.dy +
    f.lift +
    (e.still
      ? 0
      : (0.04 * pose.z + 0.012 * preview[e.mood].drowsiness * (1 - pose.z)) *
        wave)
  const grow = pose.cover.scale * (1 + f.swell)
  const scale = Math.min(1.12, grow)
  const look =
    e.mood === 'dizzy'
      ? dizzyPupils(e.still ? 0.2 : e.age, e.intensity ?? 1)
      : gaze
  const follow =
    e.mood === 'dizzy' ? (e.still ? 1 : Math.min(1, e.age / 0.15)) : pose.follow
  const eyes = [-1, 1].map((side) => {
    const c = Math.cos(split),
      s = Math.sin(split) * side
    const at = head.turn(s, 0, c),
      right = head.turn(c, 0, -s)
    const x = at[0] * radius,
      y = at[1] * radius + (spin ? dizzyRise(side, e.age, e.intensity ?? 1) : 0)
    const frame = compose(
      layout,
      matrix(
        96 *
          (x * Math.cos(lean) -
            y * Math.sin(lean) +
            pose.dx +
            0.06 * (e.tremor ?? 0) +
            0.08 * spin * (e.swayBoost ?? 1) +
            0.1 * e.shake),
        96 * (x * Math.sin(lean) + y * Math.cos(lean) + dy),
        (48 * scale * right[0]) / c,
        (48 * scale * right[1]) / c,
        48 * scale * head.d[0],
        48 * scale * head.d[1]
      )
    )
    return covered(
      eye(
        frame,
        pt(0.48 * look.x * follow, 0.4 * look.y * follow + 2 * pose.py),
        pupilSize * pose.ps * pose.cover.pupil * pose.pv
      ),
      { ...e, blink: Math.max(e.blink * pose.blink, e.shake ? e.blink : 0) },
      side,
      'round',
      pose.cover
    )
  })
  fitEyeRoom(eyes, scale)
  return eyes
}
