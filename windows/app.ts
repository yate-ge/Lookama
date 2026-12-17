import './style.css'
import './editor.css'
import './panels.css'
import { read, savePlacement, type Placement, type Preset } from './model'
import { paint, Actor, now, clockRegion, movePlacement, restGaze } from './render'
import { pt, clamp } from '../website/src/engine/math'
import {
  $,
  state,
  current,
  name,
  tr,
  cfg,
  bridge,
  send,
  el,
  label,
  icon,
  button,
  save,
  display,
  monitors,
  main,
  tray,
  loc,
  dialog,
  isLight,
  type Actions
} from './ui'
import { dismiss, inlineName, strip, library, newPreset } from './schemes'
import { editor } from './editor'
import { settings, canStart, confirmQuit, trayPanel } from './settings'
import { welcome } from './onboarding'

const stage = $<HTMLCanvasElement>('#stage'),
  frame = $('#frame'),
  rail = $('#rail'),
  sheet = $('#sheet'),
  guide = $('#guide'),
  panel = $('aside')
const saver = cfg.mode === 'saver',
  full = cfg.mode === 'full',
  mini = cfg.mode === 'mini'
let screen = '',
  page = 0,
  step = -1,
  live = false,
  dirty = true,
  actor: Actor | undefined,
  tourActor: Actor | undefined
let lastFace = now(),
  sleeping = false,
  previous = 0,
  stageBounds: ReturnType<typeof paint>
let resizing = false,
  drag: { x: number; y: number; l: Placement; moved: boolean; movable: boolean } | undefined
let adjustTimer = 0,
  wheelField: 'size' | 'zoom' | undefined
function finishAdjustment() {
  clearTimeout(adjustTimer)
  frame.classList.remove('adjusting')
  $('#status').textContent = ''
  wheelField = undefined
}
const api: Actions = {
  refresh,
  open,
  select,
  tour,
  placement: change,
  redraw: () => {
    dirty = true
    theme()
  },
  quit: () => send('quit')
}

function chrome() {
  const traffic = $('#traffic')
  const close = button(tr('menu.close'), () => send('window:close'), 'red', 'x', 11)
  const min = button(tr('menu.minimize'), () => send('window:minimize'), 'yellow', 'minus-bold', 10)
  const zoom = button(tr('menu.zoom'), () => send('window:zoom'), 'green', 'arrows-out-simple', 11)
  traffic.replaceChildren(close, min, zoom)
  const edges = $('#resize')
  if (edges.childElementCount) return
  for (const edge of ['n', 's', 'e', 'w', 'nw', 'ne', 'se', 'sw']) {
    const target = el('div', edge)
    target.onpointerdown = (e) => {
      if (e.button === 0) {
        e.preventDefault()
        send('resize:' + edge)
      }
    }
    edges.append(target)
  }
}
function theme() {
  const bg = current()?.bg ?? '#000000'
  document.body.style.setProperty('--bg', bg)
  document.body.classList.toggle('light', isLight(bg))
}
function change(p: Preset, l: Placement, commit = true) {
  const { id, w, h } = display()
  const v = { ...l, x: p.kind === 'twoEyes' ? 0 : l.x }
  if (p.clock) {
    const region = clockRegion(p, v, w, h)
    if (!region || region.font < 0.09999 * Math.min(w, h)) {
      const old = loc(p)
      if (old.x !== v.x || old.y !== v.y || old.zoom !== v.zoom || old.size !== v.size) {
        $('#status').textContent = tr(
          old.zoom !== v.zoom
            ? 'time.limit.size'
            : old.size !== v.size
              ? 'time.limit.screen'
              : 'time.limit.position'
        )
        return false
      }
      v.x = p.kind === 'twoEyes' || h > w ? 0 : -0.75
      v.y = p.kind === 'twoEyes' || h > w ? 0.45 : 0.35
      v.zoom = Math.min(v.zoom, 0.94)
    }
  }
  $('#status').textContent = ''
  savePlacement(p, id, v)
  if (commit) save()
  dirty = true
  return true
}
function layout() {
  dirty = true
  if (!main) return
  const edit = screen === 'edit',
    width = innerWidth - (edit ? 392 : 48),
    height = innerHeight - (edit ? 132 : 188)
  $('footer').style.setProperty('--halfRail', rail.getBoundingClientRect().width / 2 + 'px')
  const d = display(),
    r = d.w / d.h
  const fit = Math.max(1, Math.min(width, height * r))
  const w = Math.round(fit),
    rawHeight = fit / r,
    h = rawHeight % 2 === 0.5 ? Math.floor(rawHeight) : Math.round(rawHeight)
  const x = Math.round(24 + (width - w) / 2),
    y = Math.round(72 + (height - h) / 2)
  Object.assign(frame.style, { width: w + 'px', height: h + 'px', left: x + 'px', top: y + 'px' })
  const center = x + w / 2
  const title = $('header')
  const setup = $('#setup')
  const right = Math.min(x + w, innerWidth - (edit ? 368 : 20))
  setup.style.right = innerWidth - right + 'px'
  if (right - center < setup.offsetWidth + 60) setup.style.right = (edit ? 384 : 24) + 'px'
  const end =
    innerWidth - parseFloat(setup.style.right) - (setup.hidden ? 0 : setup.offsetWidth + 12)
  const middle = Math.max(136, Math.min(center, end - 40))
  title.style.setProperty('--center', middle + 'px')
  const limit = Math.max(
    80,
    Math.min(edit ? 160 : 240, 2 * (middle - 96), setup.hidden ? 240 : 2 * (end - middle))
  )
  title.style.setProperty('--limit', limit + 'px')
  $('#monitor').style.maxWidth = Math.max(130, w - 76) + 'px'
  $('#screen').classList.toggle('narrow', w < 230)
}
function monitor() {
  const d = display(),
    list = $<HTMLSelectElement>('#displays')
  const wrap = $('#monitor')
  const format = (m: typeof d) => {
    const standard = [
      [16, 9],
      [16, 10],
      [4, 3],
      [3, 2],
      [1, 1],
      [9, 16]
    ].find(([w, h]) => m.w * h === m.h * w)
    const ratio = standard?.join(':') ?? (m.w / m.h).toFixed(2) + ':1'
    return [m.name, m.w + ' × ' + m.h, ratio].filter(Boolean).join('   ')
  }
  list.replaceChildren(...monitors.map((m) => new Option(format(m), m.id)))
  list.value = d.id
  list.disabled = monitors.length === 1
  list.setAttribute('aria-label', tr('editor.this_display'))
  wrap.replaceChildren(icon('monitor', 14), el('span', '', format(d)), list)
  if (!list.disabled) wrap.append(icon('caret-down-bold', 11))
  wrap.title = format(d)
  list.onchange = () => {
    state.display = list.value
    save()
    start(false)
    refresh()
  }
}
function start(on: boolean) {
  const p = current()
  finishAdjustment()
  live = on && !!p
  actor = live ? new Actor(p!.kind, restGaze(p!, loc(p!))) : undefined
  frame.classList.toggle('live', live)
  $('#status').textContent = ''
  lastFace = now()
  sleeping = false
  send(live && p?.camera && !mini ? 'camera:on' : 'camera:off')
  dirty = true
}
function resumeCamera() {
  if (!current()?.camera || !live || mini) return
  if (sleeping) {
    send('camera:on')
    $('#status').textContent = ''
    sleeping = false
  }
  lastFace = now()
}
function select(p: Preset) {
  state.selected = p.id
  save()
  if (tray) {
    refresh()
    return
  }
  if (live) {
    start(true)
    refresh()
    return
  }
  open('')
}
function open(id: string, index = 0) {
  dismiss()
  if (step >= 0) return
  screen = id
  page = index
  start(false)
  refresh()
}
function tour(i: number) {
  dismiss()
  start(false)
  screen = ''
  page = 0
  step = i
  if (step < 0) {
    if (state.tour)
      for (const p of state.list)
        if (p !== current() && p.id === p.original) p.camera = state.cameraDefault
    state.tour = false
    save()
  }
  refresh()
}
function put(id: string, key: string, glyph: string, size: number, fn: () => void) {
  const b = $<HTMLButtonElement>(id)
  label(b, tr(key))
  b.replaceChildren(icon(glyph, size))
  b.onclick = fn
  return b
}
function refresh() {
  const p = current()
  dirty = true
  document.documentElement.lang = state.language
  if (!main) {
    document.body.className = cfg.mode
    if (tray) {
      theme()
      trayPanel(api)
      return
    }
    if (!p && (saver || full)) send('exit')
    start(true)
    return
  }
  send('language:' + state.language)
  send('hide:' + state.hide)
  theme()
  chrome()
  const modal = screen === 'settings' || screen === 'library'
  const edit = screen === 'edit' && !!p
  document.body.classList.toggle('editing', edit)
  document.body.classList.toggle('empty', !p)
  $('main').inert = modal || step >= 0
  const title = $('#name')
  title.hidden = !p
  title.textContent = p ? name(p) : ''
  title.onclick = () => p && inlineName(title, p, api)
  label(title, tr('stage.title_help'))
  monitor()
  const setup = $('#setup')
  setup.hidden = !!cfg.chosen || cfg.chosen === undefined
  setup.textContent = tr('stage.saver.setup')
  setup.onclick = () => open('settings', 1)
  const play = put('#play', 'screensaver.start', 'saver', 15, () => send('launch'))
  play.disabled = !canStart()
  if (play.disabled) play.title = tr('stage.saver.setup_help')
  put('#expand', 'stage.full_screen', 'arrows-out-simple', 18, () =>
    send('preview:' + display().id)
  )
  const stop = put('#stop', 'preview.stop_live', 'stop-fill', 11, () => start(false))
  stop.append(el('span', '', tr('preview.stop_live')))
  $('#hint').replaceChildren(icon('play-fill', 11), tr('preview.live_hint'))
  put('#gear', 'settings.title', 'gear', 20, () => open('settings'))
  put('#edit', 'stage.adjust', 'palette-fill', 21, () => open('edit')).hidden = !p
  $('#empty')?.remove()
  if (!p) {
    const empty = button(tr('appearance.create_scheme'), () => newPreset(api), 'primary')
    empty.id = 'empty'
    frame.append(empty)
  }
  const add = button(tr('appearance.create_scheme'), () => newPreset(api), 'add', 'plus-bold', 18)
  const libraryButton = button(
    tr('library.title'),
    () => open('library'),
    'catalog',
    'grid-four',
    19
  )
  rail.replaceChildren()
  if (state.list.length) rail.append(strip(api))
  rail.append(add, el('div', 'divider'), libraryButton)
  panel.hidden = !edit
  if (edit && p) editor(panel, p, api)
  else panel.replaceChildren()
  const top = sheet.querySelector('.scroll,.libraryGrid')?.scrollTop ?? 0
  sheet.hidden = !modal
  sheet.replaceChildren()
  if (screen === 'library') library(sheet, api)
  if (screen === 'settings')
    settings(
      sheet,
      page,
      (i) => {
        sheet.replaceChildren()
        page = i
        refresh()
      },
      api
    )
  if (modal) {
    const scroller = $('.scroll,.libraryGrid', sheet)
    if (scroller) scroller.scrollTop = top
  }
  guide.hidden = step < 0
  guide.replaceChildren()
  tourActor = undefined
  if (step >= 0) tourActor = welcome(guide, step, api)
  layout()
}

function handles(p: Preset, l: Placement) {
  const parent = $('#handles')
  const w = stage.clientWidth,
    h = stage.clientHeight
  function corners(x: number, y: number, rx: number, ry: number, field: 'size' | 'zoom') {
    const rect =
      parent.querySelector<HTMLElement>('.bounds.' + field) ?? el('div', 'bounds ' + field)
    const x1 = clamp(x - rx, 6, w - 6),
      x2 = clamp(x + rx, 6, w - 6),
      y1 = clamp(y - ry, 6, h - 6),
      y2 = clamp(y + ry, 6, h - 6)
    Object.assign(rect.style, {
      left: x1 + 'px',
      top: y1 + 'px',
      width: x2 - x1 + 'px',
      height: y2 - y1 + 'px'
    })
    if (resizing) return
    let index = 0
    for (const a of [-1, 1])
      for (const b of [-1, 1]) {
        const dot = (rect.children[index++] as HTMLElement | undefined) ?? el('b')
        dot.style.left = a === 1 ? '100%' : '0'
        dot.style.top = b === 1 ? '100%' : '0'
        dot.style.cursor = a === b ? 'nwse-resize' : 'nesw-resize'
        dot.onpointerdown = (e) => {
          if (e.button !== 0) return
          const fromX = e.clientX,
            fromY = e.clientY
          dot.setPointerCapture(e.pointerId)
          resizing = true
          frame.classList.add('adjusting')
          dot.onpointermove = (ev) => {
            const factor = 1 + ((ev.clientX - fromX) * a + (ev.clientY - fromY) * b) / (rx + ry)
            change(
              p,
              field === 'size'
                ? { ...l, size: clamp(l.size * factor, 0.1, 0.5) }
                : movePlacement(p, l, w, h, 0, 0, clamp(l.zoom * factor, 0.2, 2)),
              false
            )
          }
          dot.onlostpointercapture = () => {
            resizing = false
            dot.onpointermove = null
            finishAdjustment()
            save()
            refresh()
          }
        }
        if (!dot.parentElement) rect.append(dot)
      }
    if (!rect.parentElement) parent.append(rect)
  }
  const box = stageBounds
  if (box) corners(box.x + box.w / 2, box.y + box.h / 2, box.w / 2 + 4, box.h / 2 + 4, 'zoom')
  const r = p.clock && clockRegion(p, l, w, h)
  if (r) corners(r.x, r.y, r.font * 1.38, r.font * (p.date ? 0.62 : 0.48), 'size')
  else parent.querySelector('.size')?.remove()
}
function pointed(e: MouseEvent) {
  const distance = (field: string) => {
    const rect = frame.querySelector('.bounds.' + field)?.getBoundingClientRect()
    return rect
      ? Math.hypot(
          Math.max(rect.left - e.clientX, e.clientX - rect.right, 0),
          Math.max(rect.top - e.clientY, e.clientY - rect.bottom, 0)
        )
      : Infinity
  }
  const time = distance('size'),
    avatar = distance('zoom')
  const overTime = time < avatar && time <= 16,
    overAvatar = !overTime && avatar <= 16
  frame.classList.toggle('overTime', overTime)
  frame.classList.toggle('overAvatar', overAvatar)
  return { overTime, overAvatar }
}
stage.onpointerdown = (e) => {
  const p = current()
  if (!p || e.button !== 0) return
  resumeCamera()
  stage.setPointerCapture(e.pointerId)
  if (!live)
    drag = { x: e.clientX, y: e.clientY, l: loc(p), moved: false, movable: pointed(e).overAvatar }
}
stage.onpointermove = (e) => {
  resumeCamera()
  if (full && state.exitOnMouse && (e.movementX || e.movementY)) {
    send('exit')
    return
  }
  if (actor) {
    actor.activity = now()
    actor.mouse.sample(pt(e.offsetX, e.offsetY), now(), !!e.buttons, true)
  } else if (drag && current()) {
    const dx = e.clientX - drag.x,
      dy = e.clientY - drag.y
    if (Math.hypot(dx, dy) > 5) drag.moved = true
    if (drag.moved && drag.movable) {
      frame.classList.add('adjusting')
      change(
        current()!,
        movePlacement(current()!, drag.l, stage.clientWidth, stage.clientHeight, dx, dy),
        false
      )
    }
  } else if (current()) {
    pointed(e)
  }
}
stage.onpointerleave = () => actor?.mouse.leave()
stage.onpointercancel = () => {
  if (drag?.moved) save()
  drag = undefined
  finishAdjustment()
  dirty = true
}
stage.onpointerup = (e) => {
  if (e.button !== 0) return
  if (actor) {
    actor.activity = now()
    actor.mouse.click(
      pt(e.offsetX, e.offsetY),
      now(),
      stage
        .getContext('2d')!
        .isPointInPath(actor.hit, e.offsetX * devicePixelRatio, e.offsetY * devicePixelRatio)
    )
  } else if (drag?.moved) {
    if (drag.movable) save()
    finishAdjustment()
    refresh()
  } else {
    if (screen === 'edit') open('')
    start(true)
  }
  drag = undefined
}
stage.onwheel = (e) => {
  const p = current()
  if (live || !p) return
  const l = loc(p)
  wheelField ??= pointed(e).overTime ? 'size' : 'zoom'
  frame.classList.add('adjusting')
  const z = clamp(l.zoom - e.deltaY * 0.001, 0.2, 2)
  change(
    p,
    wheelField === 'size'
      ? { ...l, size: clamp(l.size - e.deltaY * 0.0002, 0.1, 0.5) }
      : movePlacement(p, l, stage.clientWidth, stage.clientHeight, 0, 0, z)
  )
  clearTimeout(adjustTimer)
  adjustTimer = window.setTimeout(() => {
    finishAdjustment()
    refresh()
  }, 350)
}
sheet.onpointerdown = (e) => {
  if (e.target === sheet) open('')
}
document.addEventListener('pointerdown', (e) => {
  if (saver) send('exit')
  if (main && live && e.target instanceof Element && e.target.matches('main,header,footer,body'))
    start(false)
})
window.onkeydown = (e) => {
  if (saver) {
    send('exit')
    return
  }
  if (dialog.open || e.isComposing) return
  resumeCamera()
  if (e.key === 'Escape') {
    if (!main) send('exit')
    else if (!$('#menu').hidden) dismiss()
    else if (step >= 0) tour(-1)
    else if (live) start(false)
    else open('')
    return
  }
  if (!main || step >= 0 || e.target instanceof HTMLInputElement) return
  if (e.ctrlKey && e.key === ',') open('settings')
  if (e.ctrlKey && e.key.toLowerCase() === 'n') newPreset(api)
  if (e.key === 'F11' && current() && !screen) send('preview:' + display().id)
}
document.addEventListener('visibilitychange', () => {
  if (main && document.hidden && step < 0) start(false)
  dirty = true
})
bridge?.addEventListener('message', ({ data }: MessageEvent) => {
  if (data.inactive && step < 0 && main) start(false)
  if (data.maximized != null) document.body.classList.toggle('maximized', data.maximized)
  if (data.screens?.length) {
    monitors.splice(0, monitors.length, ...data.screens)
    refresh()
  }
  if (data.faces?.length) lastFace = now()
  if (data.faces || data.cameraError) {
    if (current()?.camera) {
      const target = step === 1 ? tourActor : actor
      if (data.faces) target?.attention.observe(data.faces, now())
      const text = data.cameraError ? tr(data.cameraError) : ''
      $('#status').textContent = main ? text : ''
      const warning = guide.querySelector<HTMLElement>('.cameraWarning')
      if (warning) {
        warning.hidden = !text
        $('span', warning).textContent = text
      }
    }
    return
  }
  if (data.system) {
    const changed = Object.keys(data.system).some((k) => cfg[k] !== data.system[k])
    Object.assign(cfg, data.system)
    if (changed && (main || tray) && !dialog.open) refresh()
  }
  if (data.shortcut != null) {
    cfg.shortcutError = data.error
    if (!data.error) {
      state.shortcut = data.shortcut
      save()
    }
    if (screen === 'settings') refresh()
  }
  if (data.settings) open('settings', data.setup ? 1 : 0)
  if (data.confirm && !dialog.open) confirmQuit(api)
})
window.onstorage = (e) => {
  if (e.key !== 'lookama.v1') return
  Object.assign(state, read())
  if (!tray) start(false)
  refresh()
}
let resizePending = 0
window.onresize = () => {
  dirty = true
  if (tray) {
    cancelAnimationFrame(resizePending)
    resizePending = requestAnimationFrame(() => trayPanel(api))
    return
  }
  if (!main) return
  layout()
  cancelAnimationFrame(resizePending)
  resizePending = requestAnimationFrame(() => {
    const list = rail.querySelector('.stripHolder')
    if (list) list.replaceWith(strip(api))
    layout()
    if (screen === 'library') refresh()
  })
}
setInterval(() => {
  if (
    live &&
    state.cameraSleep &&
    current()?.camera &&
    !sleeping &&
    now() - lastFace > state.minutes * 60
  ) {
    sleeping = true
    send('camera:off')
    if (main) $('#status').textContent = tr('camera.sleep.asleep')
  }
  if (new Date().getMinutes() !== minute) {
    minute = new Date().getMinutes()
    dirty = true
    if (
      (tray || (main && !screen && !live && step < 0)) &&
      !dialog.open &&
      !$('#rename') &&
      $('#menu').hidden
    )
      refresh()
  }
}, 1000)
let minute = new Date().getMinutes()
function loop(ms: number) {
  requestAnimationFrame(loop)
  const p = current()
  if (document.hidden || !p || (!dirty && (!live || ms - previous < 1000 / (mini ? 12 : 60) - 1)))
    return
  previous = ms
  dirty = false
  stageBounds = paint(stage, p, loc(p), state.language, actor, live ? now() : 0, full || saver)
  if (main && !live) handles(p, loc(p))
}
if (main && state.tour) tour(0)
else refresh()
if (main && state.shortcut) send('shortcut:' + state.shortcut)
if (!tray) requestAnimationFrame(loop)
document.fonts.load('900 100px Nunito').then(() => {
  dirty = true
  if (main || tray) refresh()
})
