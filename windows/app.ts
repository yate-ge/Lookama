import './style.css'
import {
  read,
  fresh,
  strings,
  defaults,
  placement,
  savePlacement,
  type Preset,
  type Placement
} from './model'
import { paint, Actor, Sample, now, clockRegion } from './render'
import { pt, clamp } from '../website/src/engine/math'
import radii from '../website/src/engine/radii.json'

const bridge = (window as any).chrome?.webview
const send = (msg: string) => bridge?.postMessage(msg)
type Monitor = { id: string; w: number; h: number }
const cfg = JSON.parse(new URLSearchParams(location.search).get('config') || 'null') ?? {
  mode: 'main',
  screens: [{ id: '1', w: 1920, h: 1080 }],
  display: '1'
}
const monitors: Monitor[] = cfg.screens
let display = monitors.find((m) => m.id === cfg.display) ?? monitors[0]
const main = cfg.mode === 'main',
  saver = cfg.mode === 'saver'
const $ = <T extends HTMLElement = HTMLElement>(s: string) => document.querySelector<T>(s)!
const stage = $<HTMLCanvasElement>('#stage'),
  frame = $('#frame'),
  rail = $('#rail'),
  panel = $('aside'),
  menu = $('#menu'),
  dialog = $<HTMLDialogElement>('dialog')
let state = read(),
  panelId = '',
  tab = 0,
  live = !main,
  actor: Actor | undefined,
  dirty = true
const current = () => state.list.find((p) => p.id === state.selected)
const name = (p: Preset) => p.name || tr('avatar.built_in.' + p.original)
const tr = (k: string) => strings[state.language][k] ?? strings.en[k] ?? k
const esc = (s: string) =>
  s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('"', '&quot;')
const icons: Record<string, string> = {
  expand: 'M3 9V3H9M15 3H21V9M21 15V21H15M9 21H3V15',
  play: 'M8 5L19 12L8 19Z',
  gear: 'M9 3L10 1H14L15 4L18 5L21 5L23 9L20 12L21 15L22 17L19 20L16 19L14 23H10L8 19L5 20L2 17L3 14L4 11L1 9L3 5L6 5Z M16 12A4 4 0 1 1 8 12A4 4 0 1 1 16 12',
  edit: 'M12 2C6 2 2 6 2 12S6 22 11 22C17 22 9 15 16 15H18C24 15 23 2 12 2Z M7 10h.2 M11 6.5h.2 M16 7h.2 M18 11h.2 M7 15h.2',
  add: 'M5 12H19M12 5V19',
  library: 'M3 3H10V10H3ZM14 3H21V10H14ZM3 14H10V21H3ZM14 14H21V21H14Z',
  close: 'M6 6L18 18M6 18L18 6',
  stop: 'M6 6H18V18H6Z'
}
const icon = (id: string) =>
  '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="' + icons[id] + '"/></svg>'
function button(node: HTMLElement, key: string, id: string, fn: () => void) {
  node.title = tr(key)
  node.setAttribute('aria-label', node.title)
  node.innerHTML = icon(id)
  node.onclick = fn
}
function save() {
  localStorage.setItem('lookama.v1', JSON.stringify(state))
  dirty = true
}
const loc = (p: Preset) => placement(p, display.id, display.w / display.h)
function change(p: Preset, l: Placement) {
  const region = clockRegion(p, l, display.w, display.h)
  if (p.clock && (!region || region.font < 0.095 * Math.min(display.w, display.h))) return
  savePlacement(p, display.id, { ...l })
  save()
}
function layout() {
  if (!main) {
    dirty = true
    return
  }
  const el = $('main'),
    w = el.clientWidth - 48,
    h = el.clientHeight - (panelId ? 96 : 188),
    r = display.w / display.h
  const width = Math.max(1, Math.min(w, h * r))
  frame.style.width = width + 'px'
  frame.style.height = width / r + 'px'
  frame.style.top = 72 + (h - width / r) / 2 + 'px'
  dirty = true
}
let lastFace = now(),
  sleeping = false
function resumeCamera() {
  if (!current()?.camera || !live || cfg.mode === 'mini') return
  if (sleeping) {
    send('camera:on')
    $('#status').textContent = ''
    sleeping = false
  }
  lastFace = now()
}
function start(on: boolean) {
  lastFace = now()
  sleeping = false
  const p = current()
  live = on && !!p
  actor = live ? new Actor(p!.kind) : undefined
  frame.classList.toggle('live', live)
  $('#status').textContent = ''
  send('camera:' + (live && p?.camera && cfg.mode !== 'mini' ? 'on' : 'off'))
  dirty = true
}
function select(p: Preset) {
  if (step >= 0) tour(-1)
  state.selected = p.id
  save()
  start(live)
  refresh()
}
function cards(el: HTMLElement, items: Preset[], small = false) {
  el.replaceChildren()
  for (const p of items) {
    const b = document.createElement('button')
    b.className = 'card' + (p.id === state.selected ? ' active' : '')
    b.title = name(p)
    b.setAttribute('aria-label', b.title)
    b.draggable = true
    const canvas = document.createElement('canvas')
    b.append(canvas)
    if (!small) {
      const label = document.createElement('span')
      label.textContent = name(p)
      b.append(label)
    }
    b.onclick = () => {
      if (!small) panelId = ''
      select(p)
    }
    b.oncontextmenu = (e) => {
      e.preventDefault()
      actions(p, e.clientX, e.clientY)
    }
    b.ondragstart = (e) => e.dataTransfer!.setData('text/plain', p.id)
    b.ondragover = (e) => e.preventDefault()
    b.ondrop = (e) => {
      e.preventDefault()
      const a = state.list.findIndex((v) => v.id === e.dataTransfer!.getData('text/plain')),
        i = state.list.indexOf(p)
      if (a >= 0 && a !== i) {
        state.list.splice(i, 0, ...state.list.splice(a, 1))
        save()
        refresh()
      }
    }
    el.append(b)
    requestAnimationFrame(() => {
      if (canvas.isConnected) paint(canvas, p, loc(p), state.language, undefined, 0)
    })
  }
}
function ask(title: string, action: string, fn: (s: string) => void, value?: string) {
  dialog.innerHTML =
    '<form method="dialog"><strong>' +
    esc(title) +
    '</strong>' +
    (value != null
      ? '<input maxlength="80" required>'
      : '<p>' + tr('dialog.delete.detail') + '</p>') +
    '<div><button type="button">' +
    tr('common.cancel') +
    '</button><button class="primary">' +
    tr(action) +
    '</button></div></form>'
  const input = dialog.querySelector('input')
  if (input) input.value = value!
  dialog.querySelector('button')!.onclick = () => dialog.close()
  dialog.querySelector('form')!.onsubmit = (e) => {
    e.preventDefault()
    if (input && !input.value.trim()) return
    dialog.close()
    fn(input?.value.trim() ?? '')
  }
  dialog.showModal()
  input?.select()
}
function rename(p: Preset) {
  ask(
    tr('appearance.rename_scheme'),
    'common.save',
    (s) => {
      p.name = s
      save()
      refresh()
    },
    name(p)
  )
}
function actions(p: Preset, x: number, y: number) {
  menu.hidden = false
  menu.replaceChildren()
  menu.style.left = Math.max(4, Math.min(x, innerWidth - 170)) + 'px'
  menu.style.top = Math.max(4, Math.min(y, innerHeight - 130)) + 'px'
  function item(label: string, fn: () => void) {
    const b = document.createElement('button')
    b.textContent = tr(label)
    b.onclick = () => {
      menu.hidden = true
      fn()
    }
    menu.append(b)
  }
  item('appearance.duplicate', () => {
    const copy = {
      ...structuredClone(p),
      id: crypto.randomUUID(),
      name: tr('avatar.copy_name').replace('%@', name(p))
    }
    state.list.splice(state.list.indexOf(p) + 1, 0, copy)
    select(copy)
  })
  item('appearance.rename', () => rename(p))
  item('appearance.delete', () =>
    ask(
      tr('appearance.delete_confirmation').replace('%@', name(p)),
      'appearance.delete_scheme',
      () => {
        const i = state.list.indexOf(p)
        state.list.splice(i, 1)
        if (current() == null) state.selected = (state.list[i] ?? state.list[i - 1])?.id ?? ''
        if (!current()) panelId = ''
        save()
        start(false)
        refresh()
      }
    )
  )
}
function open(id: string) {
  if (step >= 0) tour(-1)
  panelId = id
  tab = 0
  start(false)
  refresh()
}
function newPreset(content: HTMLElement) {
  const input = document.createElement('input'),
    create = document.createElement('button')
  input.maxLength = 80
  input.placeholder = tr('appearance.scheme_name')
  create.className = 'primary'
  create.textContent = tr('common.create')
  const samples = defaults().filter((p) => ['pudding', 'donut', 'mango'].includes(p.id))
  let selected = 0,
    auto = '',
    custom = false
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches
  input.oninput = () => (custom = !!input.value.trim() && input.value !== auto)
  samples.forEach((sample, i) => {
    const actor = new Sample(sample.kind)
    const b = document.createElement('button')
    b.className = 'card'
    const c = document.createElement('canvas'),
      label = tr('avatar.type.' + (sample.kind === 'twoEyes' ? 'two-eyes' : sample.kind))
    b.append(c, label)
    content.append(b)
    function pick() {
      selected = i
      content.querySelector('.active')?.classList.remove('active')
      b.classList.add('active')
      let n = 1
      do auto = tr('avatar.default_name').replace('%1$@', label).replace('%2$@', String(n++))
      while (state.list.some((p) => name(p) === auto))
      if (!custom) {
        input.value = auto
        input.select()
      }
    }
    b.onclick = () => {
      pick()
      actor.picked = now()
    }
    if (!i) pick()
    const [zoom, x, y] = [
      [0.86, 0, -0.12],
      [1.38, 0, -0.06],
      [1.13, 0.14, 0.03]
    ][i]
    const pose = { ...loc(sample), zoom, x, y }
    sample.clock = false
    if (i === 2) Object.assign(sample, { body: '#FFC933', eye: '#FFFFFF', bg: '#000000' })
    function draw() {
      if (!c.isConnected) return
      paint(
        c,
        sample,
        pose,
        state.language,
        reduced || now() - actor.born < 0.5 ? undefined : actor
      )
      if (!reduced) requestAnimationFrame(draw)
    }
    requestAnimationFrame(draw)
  })
  create.onclick = () => {
    const sample = samples[selected],
      p = current()
    const next: Preset =
      p?.kind === sample.kind
        ? structuredClone(p)
        : {
            ...sample,
            shape: 'cercle',
            style: undefined,
            glow: true,
            radius: 1.3,
            brightness: 0.35,
            body: selected === 2 ? '#FFC933' : '#677498',
            eye: ['#F2EDFF', '#3FB8AF', '#FFFFFF'][selected],
            bg: '#000000',
            pupil: 0.42,
            pupils: selected !== 0,
            layouts: [{ ratio: 16 / 9, x: 0, y: selected === 2 ? 0.45 : 0, zoom: 1, size: 0.26 }]
          }
    next.camera = state.cameraDefault
    next.id = crypto.randomUUID()
    next.name = input.value.trim() || auto
    state.list.push(next)
    state.selected = next.id
    save()
    open('edit')
  }
  input.onkeydown = (e) => {
    if (e.key === 'Enter') create.click()
  }
  content.append(input, create)
  input.select()
}
function controls() {
  const p = current()
  panel.hidden = !panelId
  document.body.classList.toggle('panel', !!panelId)
  if (!panelId) return
  const title = panelId === 'edit' && p ? name(p) : tr(panelId)
  panel.innerHTML =
    '<div class="top"><strong>' +
    esc(title) +
    '</strong><button id="close"></button></div><section></section>'
  button($('#close'), 'common.close', 'close', () => open(''))
  const content = $('section')
  if (panelId === 'library.title' || panelId === 'appearance.create_scheme') {
    const add = panelId === 'appearance.create_scheme'
    content.className = add ? 'grid new' : 'grid'
    if (!add) cards(content, state.list)
    else newPreset(content)
    if (!add) {
      const b = document.createElement('button')
      b.textContent = '＋ ' + tr('appearance.create_scheme')
      b.onclick = () => open('appearance.create_scheme')
      content.prepend(b)
    }
    return
  }
  function row(label: string, node: HTMLElement) {
    const line = document.createElement('label')
    line.append(tr(label), node)
    content.append(line)
  }
  function option(
    label: string,
    key: string,
    obj: any,
    values: string[],
    prefix = '',
    labels: Record<string, string> = {}
  ) {
    const node = document.createElement('select')
    for (const v of values)
      node.add(new Option(labels[v] ?? tr(v ? prefix + v : 'appearance.none'), v))
    node.value = obj[key] ?? ''
    node.onchange = () => {
      if (p && key === 'kind') {
        const target = node.value as Preset['kind']
        if (target === 'bust') {
          p.facing = 'left'
          p.figure = 'naiwa'
          p.body = '#FFC933'
          p.eye = '#FFFFFF'
        }
        if (target === 'twoEyes') {
          p.eye = '#3FB8AF'
          p.pupils = true
          p.eyes = undefined
          p.mouth = undefined
        }
        if (target === 'sprite') {
          p.eye = '#F2EDFF'
          p.body = '#677498'
          p.eyes = undefined
        }
        p.placements = {}
        p.layouts = [{ ratio: 16 / 9, x: 0, y: target === 'bust' ? 0.45 : 0, size: 0.26, zoom: 1 }]
        p.clock = false
        start(false)
      }
      if (p && key === 'figure') {
        const white = node.value === 'marshmallow'
        p.eye = white ? '#2B2A33' : '#FFFFFF'
        p.body = white ? '#F5F2EC' : '#FFC933'
        p.facing = white ? 'front' : 'left'
        p.pupils = !white
      }
      obj[key] = node.value || undefined
      save()
      refresh()
    }
    node.setAttribute('aria-label', tr(label))
    row(label, node)
  }
  function field(label: string, key: string, obj: any, min?: number, max?: number) {
    const node = document.createElement('input'),
      v = obj[key]
    node.type = typeof v === 'boolean' ? 'checkbox' : typeof v === 'number' ? 'range' : 'color'
    if (node.type === 'range') {
      node.min = String(min)
      node.max = String(max)
      node.step = '.01'
    }
    node.checked = !!v
    node.value = String(v)
    node.oninput = () => {
      obj[key] =
        node.type === 'checkbox'
          ? node.checked
          : node.type === 'range'
            ? node.valueAsNumber
            : node.value
      if (p && 'ratio' in obj) change(p, obj)
      else save()
    }
    node.onchange = () => {
      const top = content.scrollTop
      refresh()
      $('section').scrollTop = top
    }
    node.setAttribute('aria-label', tr(label))
    row(label, node)
  }
  function command(label: string, fn: () => void) {
    const b = document.createElement('button')
    b.textContent = tr(label)
    b.onclick = fn
    content.append(b)
  }
  if (panelId === 'settings.title') {
    option('settings.language', 'language', state, ['zh-Hans', 'en'], '', {
      'zh-Hans': '简体中文',
      en: 'English'
    })
    if (bridge) {
      const startup = document.createElement('input')
      startup.type = 'checkbox'
      startup.checked = cfg.startup
      startup.onchange = () => send('startup:' + (startup.checked ? 'on' : 'off'))
      row('background.starts_at_login', startup)
    }
    field('background.close.hide', 'hide', state)
    field('settings.exit_on_mouse', 'exitOnMouse', state)
    field('camera.interaction.new_presets', 'cameraDefault', state)
    field('camera.sleep.enabled', 'cameraSleep', state)
    if (state.cameraSleep) {
      const minutes = document.createElement('input')
      minutes.type = 'number'
      minutes.min = '1'
      minutes.max = '1440'
      minutes.value = String(state.minutes)
      minutes.onchange = () => {
        state.minutes = clamp(Math.round(minutes.valueAsNumber) || 10, 1, 1440)
        save()
        controls()
      }
      row('camera.sleep.custom_minutes', minutes)
    }
    command('onboarding.settings.title', () => {
      open('')
      tour(0)
    })
    command('saver.step.install', () => send('install'))
    command('saver.step.choose_action', () => send('saver'))
    command('settings.erase.title', () =>
      ask(tr('settings.erase.confirm_title'), 'settings.erase.confirm', () => {
        if (cfg.startup) send('startup:off')
        state = fresh()
        save()
        open('')
        tour(0)
      })
    )
    command('menu.quit', () => send('quit'))
    if (cfg.version) {
      const version = document.createElement('p')
      version.textContent = 'Lookama  ·  ' + cfg.version
      content.append(version)
    }
    return
  }
  if (!p) return
  const tabs = document.createElement('nav')
  content.append(tabs)
  ;[
    'editor.tab.character',
    'editor.tab.composition',
    'editor.tab.time',
    'appearance.interaction'
  ].forEach((key, i) => {
    const b = document.createElement('button')
    b.textContent = tr(key)
    b.classList.toggle('selected', tab === i)
    b.onclick = () => {
      tab = i
      controls()
    }
    tabs.append(b)
  })
  const l = { ...loc(p) }
  if (tab === 0) {
    option('editor.tab.character', 'kind', p, ['sprite', 'twoEyes', 'bust'], 'avatar.type.', {
      twoEyes: tr('avatar.type.two-eyes')
    })
    if (p.kind === 'sprite') {
      option('appearance.shape', 'shape', p, Object.keys(radii), 'avatar.shape.')
      option(
        'appearance.style',
        'style',
        p,
        ['', 'jelly', 'softGlow', 'line'],
        'appearance.style.',
        { '': tr('appearance.style.flat') }
      )
      option(
        'appearance.accessory_slot.eyewear',
        'accessory',
        p,
        ['', 'glasses', 'roundGlasses', 'goldGlasses', 'sunglasses', 'monocle'],
        'avatar.accessory.'
      )
      option('appearance.accessory_slot.neck', 'neck', p, ['', 'bowTie'], 'avatar.accessory.')
    }
    if (p.kind !== 'bust') {
      option(
        'appearance.eye_shape',
        'eyes',
        p,
        [
          '',
          ...(p.kind === 'sprite' ? ['single'] : []),
          'dot',
          'oval',
          'halfMoon',
          'square',
          'linked'
        ],
        'appearance.eye_shape.',
        { '': tr('appearance.eye_shape.round'), halfMoon: tr('appearance.eye_shape.half-moon') }
      )
      option('appearance.brows', 'brows', p, ['', 'thick', 'arched', 'dot'], 'appearance.brows.')
      option(
        'appearance.nose',
        'nose',
        p,
        ['', 'dot', 'triangle', 'oval', 'snout'],
        'appearance.nose.'
      )
      option(
        'appearance.mouth',
        'mouth',
        p,
        ['', 'smile', 'line', 'round', 'cat', 'open'],
        'appearance.mouth.'
      )
    }
    if (p.kind === 'bust') {
      option('appearance.figure', 'figure', p, ['naiwa', 'marshmallow'], 'appearance.figure.')
      option('appearance.facing', 'facing', p, ['left', 'front', 'right'], 'appearance.facing.')
    }
    if (p.kind !== 'twoEyes') field('editor.color.body', 'body', p)
    field('editor.color.eyes', 'eye', p)
    field('editor.color.background', 'bg', p)
    field('appearance.eye_size', 'eyeSize', p, 0.5, 1.6)
    if (p.kind === 'twoEyes') field('appearance.eye_distance', 'spacing', p, 0.6, 1.4)
    if (p.kind !== 'bust' || p.figure !== 'marshmallow')
      field('appearance.show_pupils', 'pupils', p)
    if (p.kind !== 'bust' && p.pupils) field('appearance.pupil_size', 'pupil', p, 0.1, 0.8)
    field('editor.glow', 'glow', p)
    if (p.glow) {
      field('editor.glow_size', 'radius', p, 0.8, 2)
      field('editor.glow_brightness', 'brightness', p, 0.05, 1)
    }
  } else if (tab === 1) {
    field('appearance.character_size', 'zoom', l, 0.2, 2)
    if (p.kind !== 'twoEyes') field('appearance.horizontal_position', 'x', l, -1.6, 1.6)
    field('appearance.vertical_position', 'y', l, -1.65, 1.65)
    command('appearance.center', () => {
      change(p, { ...l, x: 0, y: 0 })
      refresh()
    })
  } else if (tab === 2) {
    field('time.show', 'clock', p)
    if (p.clock) {
      field('time.show_date', 'date', p)
      field('time.size', 'size', l, 0.1, 0.5)
      option(
        'time.style',
        'clockStyle',
        p,
        ['rounded', 'thin', 'condensed', 'flip', 'stacked'],
        'time.style.'
      )
    }
  } else {
    field('camera.interaction', 'camera', p)
    const desc = document.createElement('p')
    desc.textContent = tr('camera.interaction.detail')
    content.append(desc)
  }
}
let step = -1
function tour(i: number) {
  step = i
  const guide = $('#guide')
  guide.hidden = i < 0
  if (i < 0) {
    if (state.tour) for (const p of state.list) if (p !== current()) p.camera = state.cameraDefault
    state.tour = false
    save()
    start(false)
    refresh()
    return
  }
  const key = ['welcome', 'interaction', 'saver'][i]
  guide.innerHTML =
    '<strong>' +
    tr('onboarding.' + key + '.title') +
    '</strong><p>' +
    tr(i === 2 ? 'saver.step.choose' : 'onboarding.' + key + '.detail') +
    '</p>'
  if (i === 1) {
    for (const [key, initial, fn] of [
      [
        'onboarding.camera.current',
        current()?.camera ?? false,
        (v: boolean) => {
          if (current()) current()!.camera = v
        }
      ],
      [
        'camera.interaction.new_presets',
        state.cameraDefault,
        (v: boolean) => (state.cameraDefault = v)
      ]
    ] as const) {
      const input = document.createElement('input')
      input.type = 'checkbox'
      input.checked = initial
      input.onchange = () => {
        fn(input.checked)
        save()
        start(true)
      }
      const row = document.createElement('label')
      row.append(tr(key), input)
      guide.append(row)
    }
  }
  const bottom = document.createElement('div')
  guide.append(bottom)
  function action(k: string, fn: () => void) {
    const b = document.createElement('button')
    b.textContent = tr(k)
    b.onclick = fn
    bottom.append(b)
  }
  action(i ? 'onboarding.back' : 'onboarding.skip', () => tour(i - 1))
  if (i === 2) action('saver.step.install_action', () => send('install'))
  action(i === 2 ? 'onboarding.start' : 'onboarding.continue', () => tour(i === 2 ? -1 : i + 1))
  start(i !== 2)
}
function refresh() {
  const p = current()
  dirty = true
  if (!main) {
    document.body.className = cfg.mode
    start(true)
    if (!p && (saver || cfg.mode === 'full')) send('exit')
    return
  }
  document.documentElement.lang = state.language
  send('language:' + state.language)
  send('hide:' + state.hide)
  document.body.classList.toggle('light', !!p && parseInt(p.bg.slice(1, 3), 16) > 155)
  document.body.style.setProperty('--bg', p?.bg ?? '#101010')
  controls()
  const title = $('#name')
  title.textContent = p ? name(p) : 'Lookama'
  title.onclick = () => p && rename(p)
  button($('#gear'), 'settings.title', 'gear', () => open('settings.title'))
  button($('#play'), 'screensaver.start', 'play', () => send('preview:' + display.id))
  button($('#expand'), 'stage.full_screen', 'expand', () => send('preview:' + display.id))
  const stop = $('#stop')
  stop.title = tr('preview.stop_live')
  stop.textContent = '■  ' + stop.title
  stop.onclick = () => start(false)
  button($('#edit'), 'stage.adjust', 'edit', () => open('edit'))
  $('#edit').hidden = !p
  frame.hidden = !p
  const list = $<HTMLSelectElement>('#displays')
  list.replaceChildren()
  for (const [i, m] of monitors.entries())
    list.add(
      new Option('▱  ' + (monitors.length > 1 ? i + 1 + '   ·   ' : '') + m.w + ' × ' + m.h, m.id)
    )
  list.value = display.id
  list.disabled = monitors.length === 1
  list.onchange = () => {
    display = monitors[list.selectedIndex]
    refresh()
  }
  const strip = document.createElement('div')
  strip.className = 'strip'
  const add = document.createElement('button'),
    library = document.createElement('button')
  button(add, 'appearance.create_scheme', 'add', () => open('appearance.create_scheme'))
  button(library, 'library.title', 'library', () => open('library.title'))
  rail.replaceChildren(strip, add, library)
  cards(strip, state.list, true)
  strip.onwheel = (e) => {
    strip.scrollLeft += e.deltaY
  }
  strip.querySelector('.active')?.scrollIntoView({ block: 'nearest', inline: 'nearest' })
  frame.dataset.hint = '▶  ' + tr('preview.live_hint')
  layout()
}
document.addEventListener('pointerdown', (e) => {
  if (!menu.contains(e.target as Node)) menu.hidden = true
  if (saver) send('exit')
})
window.onkeydown = (e) => {
  if (saver) {
    send('exit')
    return
  }
  resumeCamera()
  if (dialog.open) return
  if (e.key === 'Escape') {
    if (!main) send('exit')
    else if (step >= 0) tour(-1)
    else if (!menu.hidden) menu.hidden = true
    else if (live) start(false)
    else open('')
  }
  if (main && e.ctrlKey && e.key === ',') open('settings.title')
  if (main && e.key === 'F11') send('preview:' + display.id)
}
function handles(p: Preset, l: Placement) {
  const parent = $('#handles')
  const w = stage.clientWidth,
    h = stage.clientHeight
  const corners = (x: number, y: number, rx: number, ry: number, field: 'size' | 'zoom') => {
    for (const a of [-1, 1])
      for (const b of [-1, 1]) {
        const dot = document.createElement('b')
        dot.style.left = clamp(x + rx * a, 7, w - 7) + 'px'
        dot.style.top = clamp(y + ry * b, 7, h - 7) + 'px'
        dot.style.cursor = a === b ? 'nwse-resize' : 'nesw-resize'
        dot.onpointerdown = (e) => {
          const startX = e.clientX,
            startY = e.clientY
          dot.setPointerCapture(e.pointerId)
          resizing = true
          dot.onpointermove = (ev) => {
            const factor = 1 + ((ev.clientX - startX) * a + (ev.clientY - startY) * b) / (rx + ry)
            const value = l[field] * factor
            change(p, {
              ...l,
              [field]: field === 'size' ? clamp(value, 0.1, 0.5) : clamp(value, 0.2, 2)
            })
          }
          dot.onlostpointercapture = () => {
            resizing = false
            dot.onpointermove = null
            refresh()
          }
        }
        parent.append(dot)
      }
  }
  parent.replaceChildren()
  const bounds = stageBounds
  if (bounds)
    corners(bounds.x + bounds.w / 2, bounds.y + bounds.h / 2, bounds.w / 2, bounds.h / 2, 'zoom')
  const region = p.clock && clockRegion(p, l, w, h)
  if (region)
    corners(region.x, region.y, region.font * 1.35, region.font * (p.date ? 0.78 : 0.6), 'size')
}
let stageBounds: { x: number; y: number; w: number; h: number } | undefined,
  resizing = false
document.addEventListener('pointerdown', (e) => {
  if (
    main &&
    live &&
    step < 0 &&
    e.target instanceof Element &&
    e.target.matches('main,header,footer,body')
  )
    start(false)
})
document.addEventListener('visibilitychange', () => {
  if (main && document.hidden && step < 0) start(false)
})
let drag: { x: number; y: number; l: Placement; moved: boolean } | undefined
stage.onpointerdown = (e) => {
  if (!current() || e.button !== 0) return
  resumeCamera()
  stage.setPointerCapture(e.pointerId)
  if (!live) drag = { x: e.clientX, y: e.clientY, l: loc(current()!), moved: false }
}
stage.onpointermove = (e) => {
  resumeCamera()
  if (cfg.mode === 'full' && state.exitOnMouse && (e.movementX || e.movementY)) {
    send('exit')
    return
  }
  if (actor) {
    const a = pt(e.offsetX, e.offsetY)
    actor.activity = now()
    actor.mouse.sample(a, now(), !!e.buttons, true)
  } else if (drag) {
    const dx = e.clientX - drag.x,
      dy = e.clientY - drag.y
    if (Math.hypot(dx, dy) > 5) drag.moved = true
    if (drag.moved)
      change(current()!, {
        ...drag.l,
        x: clamp(drag.l.x + (dx * 3) / stage.clientWidth, -1.5, 1.5),
        y: clamp(drag.l.y + (dy * 3) / stage.clientHeight, -1.65, 1.65)
      })
  }
}
stage.onpointerleave = () => actor?.mouse.leave()
stage.onpointercancel = () => (drag = undefined)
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
  } else if (drag?.moved) refresh()
  else {
    if (panelId) open('')
    start(true)
  }
  drag = undefined
}
stage.onwheel = (e) => {
  const p = current()
  if (live || !p) return
  const l = loc(p),
    region = p.clock && clockRegion(p, l, stage.clientWidth, stage.clientHeight)
  if (
    region &&
    Math.abs(e.offsetX - region.x) < region.font * 1.45 &&
    Math.abs(e.offsetY - region.y) < region.font
  )
    change(p, { ...l, size: clamp(l.size - e.deltaY * 0.0002, 0.1, 0.5) })
  else change(p, { ...l, zoom: clamp(l.zoom - e.deltaY * 0.001, 0.2, 2) })
  if (panelId === 'edit') controls()
}
bridge?.addEventListener('message', ({ data }: MessageEvent) => {
  if (data.inactive && step < 0 && main) start(false)
  if (data.startup != null) {
    cfg.startup = data.startup
    if (panelId === 'settings.title') controls()
  }
  if (data.faces?.length) lastFace = now()
  if (data.settings) open('settings.title')
  if (actor && current()?.camera) {
    if (data.faces) actor.attention.observe(data.faces, now())
    $('#status').textContent = data.cameraError && main ? tr(data.cameraError) : ''
  }
})
window.onstorage = () => {
  state = read()
  refresh()
}
window.onresize = () => {
  if (main) refresh()
  else dirty = true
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
}, 1000)
setInterval(() => (dirty = true), 10000)
let previous = 0
function loop(ms: number) {
  requestAnimationFrame(loop)
  const p = current()
  if (
    document.hidden ||
    !p ||
    (!dirty && (!live || ms - previous < 1000 / (cfg.mode === 'mini' ? 12 : 60) - 1))
  )
    return
  previous = ms
  dirty = false
  stageBounds = paint(stage, p, loc(p), state.language, actor, live ? now() : 0)
  if (main && !live && !resizing && !drag) handles(p, loc(p))
}
refresh()
requestAnimationFrame(loop)
if (main && state.tour) tour(0)
