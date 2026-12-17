import { read, strings, icons, placement, type Preset, type Placement } from './model'
import { paint } from './render'
export const bridge = (window as any).chrome?.webview
export const send = (msg: string) => bridge?.postMessage(msg)
export type Monitor = { id: string; name?: string; w: number; h: number }
export const cfg = JSON.parse(new URLSearchParams(location.search).get('config') || 'null') ?? {
  mode: 'main',
  screens: [{ id: '1', w: 1920, h: 1080 }],
  display: '1'
}
if (cfg.system) Object.assign(cfg, cfg.system)
export const main = cfg.mode === 'main',
  tray = cfg.mode === 'tray'
export const state = read()
export const current = () => state.list.find((p) => p.id === state.selected)
export const monitors: Monitor[] = cfg.screens
export function display() {
  return (
    monitors.find((m) => m.id === (main || tray ? state.display : cfg.display)) ??
    monitors.find((m) => m.id === cfg.display) ??
    monitors[0]
  )
}
export function loc(p: Preset) {
  const d = display()
  return placement(p, d.id, d.w / d.h)
}
export const tr = (key: string, ...args: string[]) => {
  const str = strings[state.language]?.[key] ?? strings.en[key] ?? key
  return str.replace(/%(?:(\d+)\$)?@/g, (_, i) => args[+(i || 1) - 1] ?? '')
}
export const name = (p: Preset) => p.name || tr('avatar.built_in.' + p.original)
export const typeName = (p: Preset) =>
  tr('avatar.type.' + (p.kind === 'twoEyes' ? 'two-eyes' : p.kind))
export const $ = <T extends HTMLElement = HTMLElement>(
  selector: string,
  root: ParentNode = document
) => root.querySelector<T>(selector)!
export function el<K extends keyof HTMLElementTagNameMap>(kind: K, cls = '', text = '') {
  const node = document.createElement(kind)
  if (cls) node.className = cls
  if (text) node.textContent = text
  return node
}
export function icon(id: string, size = 16) {
  if (id === 'saver') {
    const canvas = el('canvas', 'glyph')
    canvas.width = canvas.height = 72
    canvas.style.width = canvas.style.height = size + 'px'
    canvas.setAttribute('aria-hidden', 'true')
    const c = canvas.getContext('2d')!
    c.scale(4, 4)
    c.fillStyle = c.strokeStyle = 'white'
    c.beginPath()
    c.roundRect(1, 2, 16, 14, 3.6)
    c.clip()
    c.beginPath()
    c.arc(11.2, 11.6, 6.2, 0, Math.PI * 2)
    c.fill()
    c.globalCompositeOperation = 'destination-out'
    for (const x of [6.95, 10.15]) {
      c.beginPath()
      c.roundRect(x, 7.7, 1.5, 3.2, 0.75)
      c.fill()
    }
    c.globalCompositeOperation = 'source-over'
    c.lineWidth = 1.3
    c.beginPath()
    c.roundRect(1.65, 2.65, 14.7, 12.7, 2.95)
    c.stroke()
    return canvas
  }
  const item = el('i', 'icon')
  item.setAttribute('aria-hidden', 'true')
  item.style.width = item.style.height = size + 'px'
  item.style.maskImage = 'url(' + icons[id] + ')'
  return item
}
export function label(node: HTMLElement, text: string) {
  node.title = text
  node.setAttribute('aria-label', text)
}
export function button(text: string, fn: () => void, cls = '', glyph?: string, size = 16) {
  const b = el('button', cls)
  b.type = 'button'
  if (glyph) {
    label(b, text)
    b.append(icon(glyph, size))
  } else b.textContent = text
  b.onclick = fn
  return b
}
export function check(text: string, value: boolean, update: (on: boolean) => void) {
  const input = el('input', 'toggle')
  input.type = 'checkbox'
  input.setAttribute('role', 'switch')
  input.setAttribute('aria-label', text)
  input.checked = value
  input.onchange = () => update(input.checked)
  return input
}
export function row(text: string, control: HTMLElement, detail = '') {
  const r = el('div', 'row')
  const title = el('div', 'rowTitle', text)
  if (detail) title.append(el('small', '', detail))
  r.append(title, control)
  return r
}
export function thumb(p: Preset, l = loc(p), cls = '') {
  const canvas = el('canvas', cls)
  const draw = () => {
    if (canvas.isConnected) paint(canvas, p, l, state.language, undefined, 0)
  }
  requestAnimationFrame(draw)
  return canvas
}
export function closeButton(fn: () => void) {
  return button(tr('common.close'), fn, 'close', 'x', 16)
}
export function save() {
  localStorage.setItem('lookama.v1', JSON.stringify(state))
}
export type Actions = {
  refresh: () => void
  select: (p: Preset) => void
  open: (id: string) => void
  tour: (i: number) => void
  placement: (p: Preset, l: Placement) => boolean
  redraw: () => void
  quit: () => void
}
export function isLight(bg: string) {
  return (
    [1, 3, 5]
      .map((i) => parseInt(bg.slice(i, i + 2), 16) / 255)
      .reduce(
        (sum, s, i) =>
          sum +
          [0.2126, 0.7152, 0.0722][i] * (s <= 0.04045 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4),
        0
      ) > 0.179
  )
}
export const dialog = $<HTMLDialogElement>('dialog')
export function modal(cls: string, heading: string) {
  if (dialog.open) dialog.close()
  dialog.className = 'panel ' + cls
  dialog.replaceChildren()
  const title = el('h2', '', heading)
  title.id = 'dialogTitle'
  dialog.setAttribute('aria-labelledby', title.id)
  dialog.append(title)
  return dialog
}
export function confirmButtons(key: string, fn: () => void, danger = false) {
  const buttons = el('div', 'actions')
  buttons.append(
    button(tr('common.cancel'), () => dialog.close()),
    button(tr(key), fn, 'primary' + (danger ? ' danger' : ''))
  )
  return buttons
}
export function timeLabel(value: number) {
  if (value == null || value < 0) return tr('lock_screen.unknown')
  if (!value) return tr('lock_screen.never')
  if (value < 60) return tr('lock_screen.seconds', String(value))
  if (value === 60) return tr('lock_screen.one_minute')
  if (value === 3600) return tr('lock_screen.one_hour')
  return value % 3600 === 0
    ? tr('lock_screen.hours', String(value / 3600))
    : tr('lock_screen.minutes', String(Math.round(value / 60)))
}
export function fillPreview(canvas: HTMLCanvasElement, p: Preset, l = loc(p)) {
  const ratio = l.ratio
  const parent = canvas.parentElement!
  const w = Math.min(parent.clientWidth, parent.clientHeight * ratio)
  canvas.style.width = w + 'px'
  canvas.style.height = w / ratio + 'px'
  paint(canvas, p, l, state.language, undefined, 0)
}
