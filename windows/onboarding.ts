import { defaults } from './model'
import {
  $,
  el,
  tr,
  state,
  current,
  button,
  check,
  row,
  icon,
  send,
  save,
  loc,
  thumb,
  type Actions
} from './ui'
import { badge, login, setupSteps } from './settings'
import { Actor, now, paint } from './render'
import { pt, clamp } from '../website/src/engine/math'

export function welcome(overlay: HTMLElement, index: number, api: Actions) {
  const card = el('section', 'panel tour page' + index),
    content = el('div', 'tourContent')
  const p = current() ?? defaults()[0]
  const step = ['welcome', 'interaction', 'saver', 'menu'][index]
  const area = el('div', 'tourStage')
  const title = tr(index === 3 ? 'windows.tray' : 'onboarding.' + step + '.title')
  const detail = tr(
    index === 3
      ? 'windows.tray.detail'
      : index === 2
        ? 'windows.saver.detail'
        : 'onboarding.' + step + '.detail'
  )
  content.append(area, el('h2', '', title), el('p', '', detail))
  const actor = new Actor(p.kind)
  if (index !== 2) {
    const canvas = el('canvas')
    area.append(canvas)
    const preview = { ...p, clock: false }
    const l = {
      ...loc(p),
      x: index === 3 ? -0.65 : 0,
      y: p.kind === 'bust' ? 0.25 : 0,
      zoom: clamp(loc(p).zoom * (index === 3 ? 0.36 : 0.6), 0.36, 0.95)
    }
    canvas.onpointermove = (e) => {
      actor.activity = now()
      actor.mouse.sample(pt(e.offsetX, e.offsetY), now(), !!e.buttons, true)
    }
    canvas.onpointerleave = () => actor.mouse.leave()
    canvas.onclick = (e) => {
      actor.activity = now()
      actor.mouse.click(
        pt(e.offsetX, e.offsetY),
        now(),
        canvas
          .getContext('2d')!
          .isPointInPath(actor.hit, e.offsetX * devicePixelRatio, e.offsetY * devicePixelRatio)
      )
    }
    function tick() {
      if (!canvas.isConnected) return
      if (!document.hidden) paint(canvas, preview, l, state.language, actor, now())
      requestAnimationFrame(tick)
    }
    requestAnimationFrame(tick)
  }
  if (index === 1) {
    const group = el('div', 'group')
    const toggle = check(tr('onboarding.camera.current'), p.camera, (on) => {
      p.camera = on
      save()
      send(on ? 'camera:on' : 'camera:off')
    })
    toggle.disabled = !current()
    group.append(
      row(tr('onboarding.camera.current'), toggle, tr('onboarding.camera.current.detail')),
      row(
        tr('camera.interaction.new_presets'),
        check(tr('camera.interaction.new_presets'), state.cameraDefault, (v) => {
          state.cameraDefault = v
          save()
        }),
        state.tour ? tr('onboarding.camera.new_presets.detail') : ''
      )
    )
    const privacy = el('small', 'note')
    privacy.append(icon('lock-simple', 12), tr('windows.camera.privacy_note'))
    const warning = el('div', 'cameraWarning')
    warning.hidden = true
    const retry = button(
      tr('camera.retry'),
      () => {
        send('camera:off')
        send('camera:on')
      },
      'action'
    )
    const settings = button(tr('camera.privacy_settings'), () => send('privacy'), 'action')
    warning.append(el('span'), retry, settings)
    content.append(group, privacy, warning)
    if (p.camera && current()) send('camera:on')
  }
  if (index === 2) {
    const display = el('div', 'monitorMock')
    display.append(thumb(p))
    area.append(display, badge())
    content.append(setupSteps())
  }
  if (index === 3) {
    const bar = el('div', 'trayMock')
    const barTime = new Date().toLocaleTimeString(state.language, {
      hour: '2-digit',
      minute: '2-digit'
    })
    bar.append(icon('saver', 16), barTime)
    const panel = el('div', 'trayMockPanel')
    panel.append(thumb({ ...p, clock: false }, { ...loc(p), x: -0.6, y: 0, zoom: 0.82 }))
    for (const k of ['panel.start_saver', 'panel.open', 'menu.settings', 'menu.quit'])
      panel.append(el('div', '', tr(k)))
    area.append(bar, panel)
    const group = el('div', 'group')
    group.append(row(tr('background.starts_at_login'), login(), tr('onboarding.login_detail')))
    content.append(group)
  }
  const actions = el('div', 'actions'),
    dots = el('div', 'dots')
  for (let i = 0; i < 4; i++) dots.append(el('i', i === index ? 'active' : ''))
  dots.setAttribute('aria-label', tr('onboarding.page', String(index + 1), '4'))
  actions.append(dots)
  if (index < 3) actions.append(button(tr('onboarding.skip'), () => api.tour(-1), 'skip'))
  if (index > 0) actions.append(button(tr('onboarding.back'), () => api.tour(index - 1)))
  actions.append(
    button(
      tr(index === 3 ? 'onboarding.start' : 'onboarding.continue'),
      () => api.tour(index === 3 ? -1 : index + 1),
      'primary'
    )
  )
  card.append(content, actions)
  overlay.replaceChildren(card)
  return actor
}
