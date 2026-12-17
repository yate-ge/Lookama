import {
  $,
  el,
  tr,
  state,
  current,
  name,
  cfg,
  send,
  save,
  button,
  check,
  closeButton,
  row,
  timeLabel,
  icon,
  modal,
  confirmButtons,
  fillPreview,
  type Actions
} from './ui'
import { fresh } from './model'
import { strip } from './schemes'
export function appIcon() {
  const logo = el('img', 'appIcon')
  logo.src = './lookama.png'
  logo.alt = 'Lookama'
  return logo
}
function group(...rows: HTMLElement[]) {
  const g = el('div', 'group')
  g.append(...rows)
  return g
}
function segmented(labels: string[], index: number, select: (n: number) => void) {
  const control = el('div', 'segment')
  labels.forEach((text, i) => {
    const b = button(text, () => select(i), index === i ? 'chosen' : '')
    b.setAttribute('aria-pressed', String(index === i))
    control.append(b)
  })
  return control
}
function small(key: string, fn: () => void) {
  return button(tr(key), fn, 'action')
}
function note(text: string, warning = false) {
  const line = el('div', 'note' + (warning ? ' warning' : ''))
  line.append(icon(warning ? 'warning' : 'info', 13), text)
  return line
}
export function login() {
  return check(tr('background.starts_at_login'), !!cfg.startup, (on) =>
    send(on ? 'startup:on' : 'startup:off')
  )
}
function general(api: Actions) {
  const lang = ['en', 'zh-Hans']
  const segment = segmented(['English', '简体中文'], lang.indexOf(state.language), (i) => {
    state.language = lang[i]
    save()
    api.refresh()
  })
  const behavior = segmented(
    [tr('background.close.hide'), tr('background.close.quit')],
    state.hide ? 0 : 1,
    (i) => {
      state.hide = i === 0
      save()
      api.refresh()
    }
  )
  const settings = group(
    row(tr('settings.language'), segment),
    row(tr('background.starts_at_login'), login()),
    row(
      tr('background.close.title'),
      behavior,
      state.hide ? tr('windows.tray.detail') : tr('background.quit.message')
    ),
    row(
      tr('settings.exit_on_mouse'),
      check(tr('settings.exit_on_mouse'), state.exitOnMouse, (v) => {
        state.exitOnMouse = v
        save()
      })
    )
  )
  const camera = group(
    row(
      tr('camera.interaction.new_presets'),
      check(tr('camera.interaction.new_presets'), state.cameraDefault, (v) => {
        state.cameraDefault = v
        save()
      })
    ),
    row(
      tr('camera.sleep.enabled'),
      check(tr('camera.sleep.enabled'), state.cameraSleep, (v) => {
        state.cameraSleep = v
        save()
        api.refresh()
      })
    )
  )
  if (state.cameraSleep) {
    const delay = el('select', 'delay')
    delay.setAttribute('aria-label', tr('camera.sleep.delay'))
    const options = [1, 5, 10, 15, 30, 60]
    for (const n of options) delay.add(new Option(timeLabel(n * 60), String(n)))
    delay.add(new Option(tr('camera.sleep.custom'), 'custom'))
    delay.value = options.includes(state.minutes) ? String(state.minutes) : 'custom'
    const value = el('input', 'customDelay')
    value.type = 'number'
    value.min = '1'
    value.max = '1440'
    value.value = String(state.minutes)
    value.setAttribute('aria-label', tr('camera.sleep.custom_minutes'))
    const custom = row(tr('camera.sleep.custom_minutes'), value)
    custom.hidden = delay.value !== 'custom'
    delay.onchange = () => {
      custom.hidden = delay.value !== 'custom'
      if (custom.hidden) {
        state.minutes = Number(delay.value)
        save()
      } else value.select()
    }
    value.onchange = () => {
      state.minutes = Math.min(1440, Math.max(1, Math.round(value.valueAsNumber) || 10))
      value.value = String(state.minutes)
      save()
    }
    camera.append(row(tr('camera.sleep.delay'), delay), custom)
  }
  const erase = small('settings.erase.action', () => confirmQuit(api, true))
  erase.classList.add('destructive')
  return [
    settings,
    camera,
    note(tr('camera.sleep.help')),
    group(
      row(
        tr('onboarding.settings.title'),
        small('onboarding.settings.show', () => api.tour(0))
      )
    ),
    group(row(tr('settings.erase.title'), erase, tr('settings.erase.detail')))
  ]
}
export function confirmQuit(api: Actions, erase = false) {
  const box = modal(
    'systemAlert',
    tr(erase ? 'settings.erase.confirm_title' : 'background.quit.title')
  )
  box.prepend(appIcon())
  const text = tr(erase ? 'windows.erase' : 'background.quit.message')
  box.append(
    el('p', '', text),
    confirmButtons(
      erase ? 'settings.erase.confirm' : 'background.quit.confirm',
      () => {
        box.close()
        if (!erase) {
          api.quit()
          return
        }
        if (cfg.startup) send('startup:off')
        if (state.shortcut) send('shortcut:')
        Object.assign(state, fresh())
        save()
        api.tour(0)
      },
      erase
    )
  )
  box.showModal()
}
export function badge() {
  return el(
    'span',
    'badge' + (cfg.chosen ? ' ready' : ''),
    tr(
      cfg.chosen
        ? 'saver.badge.chosen'
        : cfg.available
          ? 'saver.badge.not_chosen'
          : 'saver.badge.not_installed'
    )
  )
}
export function setupSteps() {
  const steps = group()
  function step(n: number, done: boolean, key: string, action: string, msg: string, detail = '') {
    const b = small(action, () => send(msg))
    if (n === 1) {
      b.hidden = done
      b.disabled = !cfg.available
    }
    const item = row(tr(key), b, detail ? tr(detail) : '')
    const sign = el('span', done ? 'done' : 'number')
    if (done) sign.append(icon('check-bold', 13))
    else sign.textContent = String(n)
    item.prepend(sign)
    steps.append(item)
  }
  step(1, cfg.chosen, 'saver.step.install', 'saver.step.install_action', 'install')
  step(
    2,
    cfg.chosen,
    'saver.step.choose',
    'saver.step.choose_action',
    'saver',
    'saver.step.choose_detail_legacy'
  )
  step(
    3,
    cfg.secure,
    'saver.step.password',
    'saver.step.choose_action',
    'saver',
    'windows.saver.password'
  )
  return steps
}
function shortcut() {
  const b = el('button', 'shortcut'),
    line = row(tr('saver.shortcut.title'), b, tr('saver.shortcut.detail'))
  const info = $('small', line)
  let recording = false
  function rest() {
    recording = false
    info.textContent = tr(cfg.shortcutError ? 'saver.shortcut.taken' : 'saver.shortcut.detail')
    b.classList.remove('recording')
    b.textContent = state.shortcut || tr('saver.shortcut.record')
    if (state.shortcut) b.append(icon('x', 13))
  }
  rest()
  b.setAttribute('aria-label', tr('saver.shortcut.title'))
  b.onclick = (e) => {
    if (state.shortcut && e.target !== b) {
      send('shortcut:')
      return
    }
    b.focus()
    b.classList.add('recording')
    recording = true
    b.textContent = tr('saver.shortcut.recording')
    info.textContent = tr('windows.shortcut.record')
  }
  b.onblur = rest
  b.onkeydown = (e) => {
    if (!recording) return
    e.stopPropagation()
    e.preventDefault()
    if (e.key === 'Escape') {
      rest()
      return
    }
    if (e.key === 'Backspace' || e.key === 'Delete') {
      send('shortcut:')
      rest()
      return
    }
    const key = e.code.replace(/^(Digit|Key)/, '')
    if (!/^([A-Z0-9]|F([1-9]|1\d|2[0-4]))$/.test(key)) return
    if (!e.ctrlKey && !e.shiftKey && !e.altKey && !/^F\d/.test(key)) return
    const combo = [e.ctrlKey ? 'Ctrl' : '', e.altKey ? 'Alt' : '', e.shiftKey ? 'Shift' : '', key]
      .filter(Boolean)
      .join('+')
    send('shortcut:' + combo)
    rest()
  }
  return line
}
export function canStart() {
  return !!cfg.chosen && !!current()
}
function saver() {
  const p = current(),
    info = row(tr('windows.saver'), badge(), p ? tr('saver.active_scheme', name(p)) : '')
  info.classList.add('saverInfo')
  const image = el('div', 'miniStage'),
    canvas = el('canvas')
  image.append(canvas)
  info.prepend(image)
  if (p)
    requestAnimationFrame(() => {
      if (canvas.isConnected) fillPreview(canvas, p)
    })
  const launch = small('saver.start_action', () => send('launch'))
  launch.disabled = !canStart()
  const timers = group()
  for (const [title, value, command] of [
    ['saver.idle.title', cfg.idle, 'saver'],
    ['display_off.title', cfg.off, 'power']
  ] as const) {
    const change = small('display_off.change', () => send(command))
    const r = row(tr(title), change, title === 'display_off.title' ? tr('display_off.detail') : '')
    change.before(el('span', 'duration', timeLabel(value)))
    timers.append(r)
  }
  if (cfg.off === 0 || (cfg.off > 0 && cfg.idle >= cfg.off))
    timers.append(note(tr(cfg.off ? 'display_off.warning' : 'display_off.never_warning'), true))
  return [
    group(info),
    setupSteps(),
    group(row(tr('screensaver.start'), launch), shortcut()),
    timers
  ]
}
function about() {
  const about = el('div', 'group brand')
  about.append(appIcon(), el('h2', '', 'Lookama'))
  const button = small('update.check', () => send('releases'))
  const version = row(tr('settings.version'), button)
  button.before(el('span', 'duration', cfg.version ?? '0.1.0-preview.2'))
  const auto = check(tr('update.automatic'), false, () => {})
  auto.disabled = true
  auto.title = tr('windows.manual_update')
  return [about, group(version, row(tr('update.automatic'), auto, tr('windows.manual_update')))]
}
export function settings(
  sheet: HTMLElement,
  index: number,
  setPage: (i: number) => void,
  api: Actions
) {
  const panel = el('section', 'panel settings')
  const nav = el('nav')
  nav.append(el('h2', '', tr('settings.heading')))
  const pages = ['settings.general', 'settings.page.screen_saver', 'settings.page.about']
  pages.forEach((key, i) => {
    const b = button(tr(key), () => setPage(i), i === index ? 'chosen' : '')
    b.prepend(icon(['gear', 'moon', 'info'][i], 16))
    b.setAttribute('aria-pressed', String(i === index))
    nav.append(b)
  })
  const content = el('div', 'settingsPage'),
    bar = el('div', 'toolbar')
  bar.append(
    el('h2', '', tr(pages[index])),
    closeButton(() => api.open(''))
  )
  const scroll = el('div', 'scroll')
  scroll.append(...(index === 0 ? general(api) : index === 1 ? saver() : about()))
  content.append(bar, scroll)
  panel.append(nav, content)
  sheet.append(panel)
}
export function trayPanel(api: Actions) {
  const panel = $('main'),
    p = current()
  panel.replaceChildren()
  if (p) {
    const area = el('div', 'trayStage'),
      canvas = el('canvas')
    area.append(canvas)
    panel.append(area, el('b', '', name(p)), strip(api, true), el('hr'))
    requestAnimationFrame(() => {
      if (canvas.isConnected) fillPreview(canvas, p)
    })
  }
  function item(id: string, key: string, msg: string) {
    const b = button(tr(key), () => send(msg), 'trayAction')
    b.prepend(icon(id, 17))
    panel.append(b)
    return b
  }
  if (!cfg.chosen) item('info', 'stage.saver.setup', 'setup')
  const play = item('saver', 'panel.start_saver', 'launch')
  play.disabled = !canStart()
  if (state.shortcut) play.append(el('small', '', state.shortcut))
  item('windows-logo', 'panel.open', 'restore')
  item('gear', 'menu.settings', 'settings')
  item('power', 'menu.quit', 'confirm')
  requestAnimationFrame(() => send('height:' + Math.ceil(panel.getBoundingClientRect().height)))
}
