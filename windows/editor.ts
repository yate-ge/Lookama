import { palettes, colors, type Preset, type Placement } from './model'
import {
  el,
  $,
  tr,
  name,
  typeName,
  display,
  loc,
  button,
  closeButton,
  check,
  icon,
  label,
  save,
  row,
  thumb,
  state,
  send,
  type Actions
} from './ui'
import { schemeMenu, typeCards, typeSamples } from './schemes'
import { sample, part } from './samples'
import { clamp } from '../website/src/engine/math'

type Key =
  | 'eyes'
  | 'brows'
  | 'mouth'
  | 'nose'
  | 'accessory'
  | 'neck'
  | 'shape'
  | 'style'
  | 'figure'
  | 'facing'
type Tone = 'body' | 'eye' | 'bg'
const names: Record<Key, string> = {
  eyes: 'appearance.eye_shape',
  brows: 'appearance.brows',
  mouth: 'appearance.mouth',
  nose: 'appearance.nose',
  accessory: 'appearance.accessory_slot.eyewear',
  neck: 'appearance.accessory_slot.neck',
  shape: 'editor.outline',
  style: 'appearance.style',
  figure: 'appearance.figure',
  facing: 'appearance.facing'
}
const toneNames = {
  body: 'editor.color.body',
  eye: 'editor.color.eyes',
  bg: 'editor.color.background'
}
const partName = (key: Key, value: string) => {
  const id = value || (key === 'eyes' ? 'round' : key === 'style' ? 'flat' : '')
  if (!id) return tr('appearance.none')
  const prefix =
    key === 'shape'
      ? 'avatar.shape'
      : key === 'neck' || key === 'accessory'
        ? 'avatar.accessory'
        : names[key]
  return tr(prefix + '.' + (id === 'halfMoon' ? 'half-moon' : id))
}
const folded = new Set<string>()
let target: Tone = 'body'
function switchType(p: Preset, s: Preset) {
  if (p.kind === s.kind) return
  const { savedTypes = {}, ...old } = p
  savedTypes[p.kind] = old
  const reset: Preset = {
    ...s,
    bg: p.bg,
    body: s.kind === 'bust' ? '#F6B92B' : p.body,
    eye: s.kind === 'twoEyes' ? '#3FB8AF' : s.kind === 'bust' ? '#6DB33F' : p.eye,
    style: s.kind === 'sprite' ? p.style : undefined,
    clock: p.clock,
    date: p.date,
    clockStyle: p.clockStyle,
    shape: p.shape,
    eyes: s.kind === 'sprite' ? p.eyes : undefined,
    mouth: s.kind === 'sprite' ? p.mouth : s.mouth,
    glow: p.glow,
    radius: p.radius,
    brightness: p.brightness,
    pupil: 0.42,
    pupils: true,
    layouts: [{ ratio: 16 / 9, x: 0, y: s.kind === 'bust' ? 0.45 : 0, size: 0.26, zoom: 1 }],
    placements: {}
  }
  const next = savedTypes[s.kind] ?? reset
  const identity = { id: p.id, name: p.name, original: p.original, camera: p.camera }
  for (const key of ['accessory', 'neck', 'nose', 'brows', 'mouth', 'eyes', 'style'] as const)
    delete p[key]
  Object.assign(p, next, identity, { savedTypes })
  delete savedTypes[s.kind]
}
export function editor(panel: HTMLElement, p: Preset, api: Actions) {
  const old = panel.querySelector('.scroll')?.scrollTop ?? 0
  const top = el('div', 'toolbar'),
    scroll = el('section', 'scroll')
  const more = button(
    tr('appearance.preset_actions'),
    () => schemeMenu(p, more, api),
    'more',
    'dots-three-bold',
    19
  )
  top.append(
    el('h2', '', name(p)),
    more,
    closeButton(() => api.open(''))
  )
  panel.replaceChildren(top, scroll)
  const l = loc(p)
  const pair = p.kind === 'twoEyes',
    bust = p.kind === 'bust',
    sprite = p.kind === 'sprite'
  const change = () => {
    save()
    api.refresh()
  }
  function group(id: string, summary: string) {
    const header = button(
      '',
      () => {
        if (folded.has(id)) folded.delete(id)
        else folded.add(id)
        editor(panel, p, api)
      },
      'sectionTitle'
    )
    const collapsed = folded.has(id)
    header.append(el('h2', '', tr(id)))
    if (collapsed) header.append(el('small', '', summary))
    header.append(icon(collapsed ? 'caret-right-bold' : 'caret-down-bold', 13))
    header.setAttribute('aria-expanded', String(!collapsed))
    const content = el('div', 'sectionBody')
    content.hidden = collapsed
    const section = el('div', 'editorSection')
    section.append(header, content)
    scroll.append(section)
    return content
  }
  function heading(parent: HTMLElement, key: string, caption = '', small = false) {
    const title = el(small ? 'h4' : 'h3', '', tr(key))
    if (caption) title.append(el('span', '', caption))
    parent.append(title)
  }
  function slider(
    parent: HTMLElement,
    key: string,
    value: number,
    min: number,
    max: number,
    update: (n: number) => number | void
  ) {
    const box = el(
      'label',
      'slider' + (key === 'time.size' || key === 'appearance.character_size' ? ' composition' : '')
    )
    const input = el('input')
    input.type = 'range'
    input.min = String(min)
    input.max = String(max)
    input.step = '0.001'
    input.setAttribute('aria-label', tr(key))
    const out = el('output')
    const show = (n: number) => {
      input.value = String(n)
      input.style.setProperty('--value', clamp((n - min) / (max - min)) * 100 + '%')
      out.textContent = Math.round(n * 100) + '%'
    }
    show(value)
    input.oninput = () => {
      const n = input.valueAsNumber,
        accepted = update(n)
      show(accepted ?? n)
      save()
      api.redraw()
    }
    input.onchange = () => {
      if (key === 'time.size' || key === 'appearance.character_size') editor(panel, p, api)
    }
    box.append(el('span', '', tr(key)), input, out)
    parent.append(box)
  }
  function toggle(parent: HTMLElement, key: string, val: boolean, fn: (value: boolean) => void) {
    parent.append(
      row(
        tr(key),
        check(tr(key), val, (v) => {
          fn(v)
          change()
        })
      )
    )
  }
  function choices(parent: HTMLElement, key: Key, values: string[], cls = 'parts') {
    const value = p[key] ?? ''
    heading(parent, names[key], partName(key, value), key !== 'style')
    const grid = el('div', 'choices ' + cls)
    grid.dataset.part = key
    for (const v of values) {
      const b = button(
        '',
        () => {
          if (key === 'figure' && v !== value) {
            const white = v === 'marshmallow'
            Object.assign(p, {
              eye: white ? '#2B2A33' : '#6DB33F',
              body: white ? '#F5F2EC' : '#F6B92B',
              facing: white ? 'front' : 'left',
              pupils: !white,
              eyes: white ? 'linked' : undefined,
              mouth: white ? undefined : 'line',
              pupil: 0.42
            })
          }
          if (key === 'eyes') p.pupils = v !== 'dot' && v !== 'linked'
          Object.assign(p, { [key]: v || undefined })
          change()
        },
        v === value ? 'selected' : ''
      )
      label(b, partName(key, v))
      b.setAttribute('aria-pressed', String(v === value))
      if (key === 'shape') b.append(part(p, key, v), el('span', '', partName(key, v)))
      else if (key === 'style')
        b.append(
          sample(
            p,
            { style: (v || undefined) as Preset['style'] },
            bust ? 1.38 : 1.19,
            bust ? 0.15 : 0
          )
        )
      else if (key === 'figure') {
        const white = v === 'marshmallow'
        b.append(
          sample(
            p,
            {
              figure: v,
              eyes: white ? 'linked' : undefined,
              body: white ? '#F5F2EC' : '#F6B92B',
              eye: white ? '#2B2A33' : '#6DB33F',
              bg: '#000000',
              facing: 'front',
              pupils: !white,
              mouth: white ? undefined : 'line'
            },
            1.4,
            0.38
          )
        )
      } else if (key === 'facing') b.append(sample(p, { facing: v }, 1.45, 0.13))
      else b.append(part(p, key, v))
      grid.append(b)
    }
    parent.append(grid)
  }
  const character = group('editor.tab.character', typeName(p))
  heading(character, 'editor.group.type', typeName(p))
  const types = typeSamples()
  typeCards(
    character,
    types,
    types.findIndex((s) => s.kind === p.kind),
    (i) => {
      switchType(p, types[i])
      change()
    }
  )
  heading(character, 'editor.group.form')
  if (sprite)
    choices(
      character,
      'shape',
      ['cercle', 'galet', 'squircle', 'capsule', 'triangle', 'nuage', 'caca', 'robot'],
      'shapes'
    )
  if (bust) {
    choices(character, 'figure', ['naiwa', 'marshmallow'], 'figures')
    choices(character, 'facing', ['left', 'front', 'right'], 'figures')
  }
  if (pair) {
    slider(character, 'appearance.eye_size', p.eyeSize, 0.5, 1.6, (n) => {
      p.eyeSize = n
    })
    if (p.eyes !== 'single')
      slider(character, 'appearance.eye_distance', p.spacing, 1.1 / 1.3, 1.6 / 1.3, (n) => {
        p.spacing = n
      })
  } else choices(character, 'style', ['', 'jelly', 'softGlow', 'line'], 'styles')
  heading(character, 'editor.group.face')
  choices(character, 'eyes', [
    '',
    'oval',
    'halfMoon',
    'square',
    'dot',
    'linked',
    ...(bust ? [] : ['single'])
  ])
  if (p.eyes !== 'dot' && p.eyes !== 'linked') {
    toggle(character, 'appearance.show_pupils', !!p.pupils, (v) => (p.pupils = v))
    if (pair && p.pupils)
      slider(character, 'appearance.pupil_size', p.pupil, 0.3, 0.6, (n) => {
        p.pupil = n
      })
  }
  choices(character, 'brows', ['', 'thick', 'arched', 'dot'])
  if (p.nose) choices(character, 'nose', ['', 'dot', 'triangle', 'oval', 'snout'])
  choices(character, 'mouth', ['', 'smile', 'line', 'round', 'cat', 'open'])
  heading(character, 'editor.group.accessories')
  choices(character, 'accessory', [
    '',
    'glasses',
    'roundGlasses',
    'goldGlasses',
    'sunglasses',
    'monocle'
  ])
  if (!pair) choices(character, 'neck', ['', 'bowTie'])
  const tones: Tone[] = pair
    ? ['eye', 'bg']
    : p.style === 'line'
      ? ['body', 'bg']
      : ['body', 'eye', 'bg']
  if (!tones.includes(target)) target = tones[0]
  const matches = palettes.find((i) =>
    tones.every((k) => p[k].toUpperCase() === i[pair && k === 'eye' ? 'body' : k])
  )
  const paletteName = tr('palette.' + (matches?.id ?? 'custom'))
  const scene = group(
    'editor.section.scene',
    tr(
      'editor.summary.pair',
      paletteName,
      tr(p.clock ? 'editor.summary.time_on' : 'editor.summary.time_off')
    )
  )
  heading(scene, 'editor.group.palette', paletteName)
  const grid = el('div', 'palettes')
  for (const palette of palettes) {
    const colors = { body: palette.body, bg: palette.bg, eye: pair ? palette.body : palette.eye }
    const b = button(
      '',
      () => {
        Object.assign(p, colors)
        change()
      },
      'palette' + (palette === matches ? ' selected' : '')
    )
    const line = el('span', 'caption', tr('palette.' + palette.id))
    if (palette === matches) line.append(icon('check-bold', 12))
    b.append(
      sample(
        p,
        { ...colors, mouth: sprite ? 'smile' : bust ? 'line' : undefined },
        bust ? 0.91 : pair ? 0.9 : 0.84,
        bust ? 0.36 : 0
      ),
      line
    )
    grid.append(b)
  }
  scene.append(grid)
  const custom = el('div', 'custom' + (!matches ? ' selected' : ''))
  const targets = el('div', 'tones')
  for (const k of tones) {
    const pick = button(
      '',
      () => {
        target = k
        editor(panel, p, api)
      },
      k === target ? 'chosen' : ''
    )
    const dot = el('div', 'swatch')
    dot.style.background = p[k]
    const text = el('div', '', tr(toneNames[k]))
    text.append(el('code', '', p[k].toUpperCase()))
    pick.append(dot, text)
    targets.append(pick)
  }
  const swatches = el('div', 'swatches')
  for (const c of colors) {
    const b = button(
      '',
      () => {
        p[target] = c.hex
        change()
      },
      'swatch' + (p[target].toUpperCase() === c.hex ? ' chosen' : '')
    )
    b.style.background = c.hex
    label(b, tr('editor.swatch_help', tr(c.name), tr(toneNames[target])))
    swatches.append(b)
  }
  const picker = el('input', 'rainbow')
  label(picker, tr('editor.custom_color'))
  picker.type = 'color'
  picker.value = p[target]
  picker.oninput = () => {
    p[target] = picker.value.toUpperCase()
    save()
    api.redraw()
  }
  picker.onchange = change
  swatches.append(picker)
  const caption = el('span', 'caption', tr('palette.custom'))
  if (!matches) caption.append(icon('check-bold', 12))
  custom.append(targets, swatches, caption)
  scene.append(custom)
  const glow = el('h3', '', tr('editor.glow'))
  glow.append(
    check(tr('editor.glow'), p.glow, (v) => {
      p.glow = v
      change()
    })
  )
  scene.append(glow)
  if (p.glow) {
    slider(scene, 'editor.glow_size', p.radius, 0.8, 2, (n) => {
      p.radius = n
    })
    slider(scene, 'editor.glow_brightness', p.brightness, 0.05, 1, (n) => {
      p.brightness = n
    })
  }
  heading(scene, 'editor.tab.time')
  toggle(scene, 'time.show', p.clock, (v) => {
    p.clock = v
    if (v) api.placement(p, l)
  })
  if (p.clock) {
    toggle(scene, 'time.show_date', p.date, (v) => (p.date = v))
    heading(scene, 'time.style', tr('time.style.' + p.clockStyle), true)
    const styles = el('div', 'choices clocks')
    for (const style of ['rounded', 'thin', 'condensed', 'flip', 'stacked']) {
      const b = button(
        '',
        () => {
          p.clockStyle = style
          change()
        },
        style + (style === p.clockStyle ? ' selected' : '')
      )
      label(b, tr('time.style.' + style))
      b.style.backgroundColor = p.bg
      b.style.color = pair ? p.eye : parseInt(p.bg.slice(1, 3), 16) > 160 ? '#0A0A0C' : 'white'
      if (style === 'stacked' || style === 'flip')
        b.append(el('span', '', '10'), el('span', '', '24'))
      else b.append(el('span', '', '10:24'))
      styles.append(b)
    }
    scene.append(styles, el('small', 'note', tr('time.auto_note')))
  }
  heading(scene, 'editor.tab.composition')
  const mon = el('div', 'monitorLabel'),
    d = display()
  mon.append(icon('monitor', 16), tr('editor.this_display'), el('span', '', d.w + ' × ' + d.h))
  scene.append(mon)
  const move = (delta: Partial<Placement>) => {
    if (api.placement(p, { ...l, ...delta })) Object.assign(l, loc(p))
  }
  slider(scene, 'appearance.character_size', l.zoom, 0.2, 2, (n) => {
    move({ zoom: n })
    return l.zoom
  })
  if (p.clock)
    slider(scene, 'time.size', l.size, 0.1, 0.5, (n) => {
      move({ size: n })
      return l.size
    })
  heading(scene, 'appearance.character_position', '', true)
  const spin = el('div', 'positions')
  for (const axis of ['x', 'y'] as const) {
    const box = el('label', 'position', axis.toUpperCase())
    const input = el('input')
    input.setAttribute(
      'aria-label',
      tr(axis === 'x' ? 'appearance.horizontal_position' : 'appearance.vertical_position')
    )
    const show = () =>
      (input.value =
        Math.round(l[axis] * 100) === 0
          ? tr('appearance.center')
          : (l[axis] > 0 ? '+' : '') + Math.round(l[axis] * 100) + '%')
    input.disabled = pair && axis === 'x'
    input.onfocus = () => {
      input.value = String(Math.round(l[axis] * 100))
      input.select()
    }
    input.onblur = () => {
      const n = parseFloat(input.value)
      if (Number.isFinite(n)) move({ [axis]: clamp(n / 100, -1.65, 1.65) })
      show()
    }
    const by = (step: number) => {
      move({ [axis]: clamp(l[axis] + step / 100, -1.65, 1.65) })
      show()
    }
    input.onkeydown = (e) => {
      if (e.key === 'Enter') input.blur()
      if (e.key === 'Escape') {
        e.stopPropagation()
        input.value = ''
        input.blur()
      }
      if (['ArrowUp', 'ArrowDown'].includes(e.key)) {
        e.preventDefault()
        by((e.key === 'ArrowUp' ? 1 : -1) * (e.shiftKey ? 10 : 1))
      }
    }
    const steps = el('div', 'steps')
    for (const sign of [1, -1]) {
      const b = button(
        input.getAttribute('aria-label')! + (sign > 0 ? ' +' : ' −'),
        () => by(sign),
        '',
        'caret-down-bold',
        9
      )
      b.disabled = input.disabled
      steps.append(b)
    }
    show()
    box.append(input, steps)
    spin.append(box)
  }
  scene.append(spin)
  heading(scene, 'editor.quick', '', true)
  const quick = el('div', 'quick')
  const poses: [string, number, number][] = pair
    ? [
        ['center', 0, 0],
        ['higher', 0, -0.6],
        ['lower', 0, 0.6]
      ]
    : [
        ['center', 0, 0],
        ['left', -0.6, 0],
        ['right', 0.6, 0],
        ['corner', 0.85, 0.8]
      ]
  for (const [key, x, y] of poses) {
    const b = button('', () => {
      move({ x, y })
      change()
    })
    b.append(
      thumb({ ...p, clock: false }, { ...l, x, y, zoom: bust ? 0.8 : 0.44 }),
      el('span', '', tr(key === 'center' ? 'appearance.center' : 'editor.quick.' + key))
    )
    quick.append(b)
  }
  scene.append(
    quick,
    el('small', 'note', tr(pair ? 'editor.drag_note.vertical' : 'editor.drag_note'))
  )
  const interaction = group(
    'appearance.interaction',
    tr(p.camera ? 'editor.summary.camera_on' : 'editor.summary.camera_off')
  )
  const card = el('div', 'group')
  card.append(
    row(
      tr('camera.interaction'),
      check(tr('camera.interaction'), p.camera, (v) => {
        p.camera = v
        change()
      }),
      tr('camera.interaction.detail')
    )
  )
  if (p.camera) {
    card.append(
      row(
        tr('camera.paused'),
        button(tr('camera.privacy_settings'), () => send('privacy'), 'action')
      )
    )
  }
  interaction.append(card)
  scroll.scrollTop = old
}
