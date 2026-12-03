import { noise, pt, tau } from './math'
export function liveliness(
  time: number,
  wander: number,
  breath = Math.sin((time * tau) / 3.4)
) {
  return {
    yaw: (noise(time, 11.3, 0.4) * 5.5 + noise(time, 3.7, 2.1) * 1.6) * wander,
    pitch: (noise(time, 9.1, 1.3) * 4.2 + noise(time, 4.3, 0.7) * 1.3) * wander,
    roll: noise(time, 13.7, 3.2) * 2.2 * wander,
    x: noise(time, 7.9, 1.9) * 0.6,
    y: noise(time, 5.3, 0.3) * 0.7,
    breath: 1 + breath * 0.005
  }
}

export function gazeDrift(time: number) {
  return pt(
    noise(time, 11.3, 0.4) * 0.22 + noise(time, 3.7, 2.1) * 0.06,
    noise(time, 9.1, 1.3) * 0.13 + noise(time, 4.3, 0.7) * 0.04
  )
}
