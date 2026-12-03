import { color, phase } from '../engine/math'

function luminance(hex: string) {
  const linear = (start: number) => {
    const channel = parseInt(hex.slice(start, start + 2), 16) / 255
    return channel <= 0.04045
      ? channel / 12.92
      : ((channel + 0.055) / 1.055) ** 2.4
  }
  return 0.2126 * linear(1) + 0.7152 * linear(3) + 0.0722 * linear(5)
}
export function contrast(first: string, second: string) {
  const a = luminance(first),
    b = luminance(second)
  return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
}
export function downloadColors(bg: string, p: number, reduced: boolean) {
  const green = reduced ? 0 : phase(p, 1.24, 1.35) * (1 - phase(p, 1.85, 1.97))
  const beige = phase(p, 1.85, 1.97) * (1 - phase(p, 2.22, 2.34))
  const white = '#FFFFFF',
    dark = '#21113F',
    brown = '#553021'
  const ink = color(color(white, dark, green), brown, beige),
    primary = color(color(bg, dark, green), brown, beige)
  const secondary =
    contrast(ink, bg) >= 3
      ? ink
      : contrast(white, bg) > contrast(dark, bg)
        ? white
        : dark
  return {
    ink,
    primary: contrast(primary, white) >= 3 ? primary : dark,
    secondary
  }
}
