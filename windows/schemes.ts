import { defaults, type Preset } from './model'
import { Sample, now, paint } from './render'
import {
  $,
  el,
  state,
  name,
  tr,
  typeName,
  save,
  dialog,
  modal,
  button,
  closeButton,
  confirmButtons,
  current,
  thumb,
  loc,
  icon,
  label,
  display,
  fillPreview,
  type Actions
} from './ui'

const menu = $('#menu')
export function dismiss() {
  menu.hidden = true
  document.querySelectorAll('.target').forEach((el) => el.classList.remove('target'))
}
document.addEventListener('pointerdown', (e) => {
  if (!menu.contains(e.target as Node)) dismiss()
})
window.addEventListener('blur', dismiss)

function inputFor(value: string, submit: () => void) {
  const input = el('input', 'nameInput')
  input.maxLength = 80
  input.value = value
  input.setAttribute('aria-label', tr('appearance.scheme_name'))
  input.onkeydown = (e) => {
    if (e.isComposing) return
    if (e.key === 'Enter') {
      e.preventDefault()
      submit()
    }
    if (e.key === 'Escape') {
      e.preventDefault()
      e.stopPropagation()
      dialog.close()
    }
  }
  return input
}
export function inlineName(title: HTMLElement, p: Preset, api: Actions) {
  if (title.hidden) return
  title.hidden = true
  const input = inputFor(name(p), () => input.blur())
  input.id = 'rename'
  title.after(input)
  input.onkeydown = (e) => {
    if (e.isComposing) return
    if (e.key === 'Escape') {
      e.stopPropagation()
      input.value = ''
      input.blur()
    }
    if (e.key === 'Enter') {
      e.preventDefault()
      input.blur()
    }
  }
  input.onblur = () => {
    const next = input.value.trim()
    title.hidden = false
    input.remove()
    if (next && next !== name(p)) {
      p.name = next
      save()
      api.refresh()
    }
  }
  input.select()
}
export function schemeMenu(p: Preset, anchor: HTMLElement, api: Actions, x?: number, y?: number) {
  dismiss()
  anchor.classList.add('target')
  menu.hidden = false
  menu.replaceChildren()
  function item(key: string, fn: () => void) {
    const b = button(tr(key), () => {
      dismiss()
      fn()
    })
    b.setAttribute('role', 'menuitem')
    menu.append(b)
  }
  item('appearance.duplicate', () => {
    const copy = {
      ...structuredClone(p),
      id: crypto.randomUUID(),
      name: tr('avatar.copy_name', name(p))
    }
    state.list.push(copy)
    api.select(copy)
  })
  item('appearance.rename', () => {
    const box = modal('rename', tr('appearance.rename_scheme'))
    function submit() {
      if (!input.value.trim()) return
      if (input.value.trim() !== name(p)) p.name = input.value.trim()
      dialog.close()
      save()
      api.refresh()
    }
    const input = inputFor(name(p), submit)
    const btns = confirmButtons('common.save', submit)
    input.oninput = () => {
      $<HTMLButtonElement>('.primary', btns).disabled = !input.value.trim()
    }
    box.append(input, btns)
    box.showModal()
    input.select()
  })
  menu.append(el('hr'))
  item('appearance.delete', () => {
    const box = modal('delete', tr('appearance.delete_confirmation', name(p)))
    const data = el('div')
    data.append($('h2', box), el('p', '', tr('dialog.delete.detail')))
    const row = el('div', 'deleteRow')
    row.append(thumb(p), data)
    box.append(
      row,
      confirmButtons(
        'appearance.delete_scheme',
        () => {
          const idx = state.list.indexOf(p)
          if (idx >= 0) state.list.splice(idx, 1)
          if (!current()) state.selected = (state.list[idx] ?? state.list[idx - 1])?.id ?? ''
          save()
          box.close()
          if (!current() && !$('#sheet').hidden) api.refresh()
          else if (!current()) api.open('')
          else api.refresh()
        },
        true
      )
    )
    box.showModal()
  })
  const rect = anchor.getBoundingClientRect()
  menu.style.left =
    Math.max(4, Math.min(x ?? rect.right - 16, innerWidth - menu.offsetWidth - 6)) + 'px'
  menu.style.top =
    Math.max(4, Math.min(y ?? rect.bottom + 2, innerHeight - menu.offsetHeight - 6)) + 'px'
  menu.onkeydown = (e) => {
    const items = Array.from(menu.querySelectorAll('button'))
    const i = items.indexOf(document.activeElement as HTMLButtonElement)
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault()
      items[(i + (e.key === 'ArrowDown' ? 1 : items.length - 1)) % items.length].focus()
    }
  }
  $('button', menu).focus({ preventScroll: true })
}
export function strip(api: Actions, mini = false) {
  const holder = el('div', 'stripHolder'),
    list = el('div', 'strip')
  const ratio = display().w / display().h
  const h = mini ? 24 : 40
  const width = Math.max(16, Math.min(mini ? 55 : 96, Math.round(h * ratio)))
  const height = Math.min(h, Math.max(16, Math.round(width / ratio)))
  const interval = width + (mini ? 10 : 12)
  let n = mini ? 5 : innerWidth >= 1040 ? 5 : innerWidth >= 900 ? 4 : 3
  while (n > 1 && interval * (n + 0.5) > innerWidth - 310) n--
  const length = state.list.length
  const shown = Math.min(length, n + (length > n ? 0.5 : 0))
  holder.style.width = (mini ? 272 : shown * interval - (length > n ? 3 : 6)) + 'px'
  list.style.setProperty('--w', width + 'px')
  list.style.setProperty('--h', height + 'px')
  const arrow = (sign: number) => {
    const dir = sign < 0 ? 'left' : 'right'
    return button(
      tr('appearance.scroll_' + dir),
      () =>
        list.scrollBy({
          left: sign * (list.clientWidth - 48),
          behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth'
        }),
      'arrow ' + dir,
      'caret-' + dir + '-bold',
      12
    )
  }
  const left = arrow(-1),
    right = arrow(1)
  const update = () => {
    const a = list.scrollLeft > 1,
      b = list.scrollLeft + list.clientWidth < list.scrollWidth - 1
    left.hidden = !a
    right.hidden = !b
    list.style.setProperty('--fadeLeft', a ? 'transparent' : 'black')
    list.style.setProperty('--fadeRight', b ? 'transparent' : 'black')
  }
  holder.append(list, left, right)
  list.onscroll = update
  list.onwheel = (e) => {
    if (Math.abs(e.deltaY) > Math.abs(e.deltaX)) {
      e.preventDefault()
      list.scrollLeft += e.deltaY
    }
  }
  let moved = false
  list.onpointerdown = (e) => {
    if (e.button !== 0) return
    const x = e.clientX,
      start = list.scrollLeft
    moved = false
    list.onpointermove = (ev) => {
      if (ev.pointerId !== e.pointerId || !ev.buttons) return
      if (Math.abs(ev.clientX - x) > 4) moved = true
      if (moved) {
        list.setPointerCapture(e.pointerId)
        list.scrollLeft = start + x - ev.clientX
      }
    }
    list.onpointerup = list.onpointercancel = () => {
      list.onpointermove = null
    }
  }
  for (const p of state.list) {
    const b = button(
      '',
      () => {
        if (!moved) api.select(p)
      },
      'card' + (p === current() ? ' active' : '')
    )
    label(b, name(p))
    b.setAttribute('aria-pressed', String(p === current()))
    b.append(thumb(p))
    if (!mini)
      b.oncontextmenu = (e) => {
        e.preventDefault()
        schemeMenu(p, b, api, e.clientX, e.clientY)
      }
    list.append(b)
  }
  requestAnimationFrame(() => {
    const b = list.querySelector<HTMLElement>('.active')
    if (b) list.scrollLeft = b.offsetLeft + (b.offsetWidth - list.clientWidth) / 2
    update()
  })
  return holder
}
export function library(sheet: HTMLElement, api: Actions) {
  const modal = el('section', 'panel library'),
    top = el('div', 'toolbar')
  const grid = el('div', 'libraryGrid')
  top.append(
    el('h2', '', tr('library.title')),
    closeButton(() => api.open(''))
  )
  modal.append(top, grid)
  sheet.append(modal)
  const plus = button('', () => newPreset(api), 'libraryItem')
  const add = el('div', 'previewBox add')
  add.append(icon('plus-bold', 19))
  plus.append(add, el('b', '', tr('appearance.create_scheme')))
  grid.append(plus)
  const ratio = display().w / display().h
  grid.style.setProperty('--aspect', String(Math.min(2.4, Math.max(1.25, ratio))))
  let moving: Preset | undefined
  function target(node: HTMLElement, p?: Preset) {
    node.ondragover = (e) => {
      if (!moving) return
      e.preventDefault()
      grid.querySelector('.drop')?.classList.remove('drop')
      node.classList.add('drop')
    }
    node.ondrop = (e) => {
      e.preventDefault()
      if (!moving) return
      const source = state.list.indexOf(moving),
        dest = p ? state.list.indexOf(p) : 0
      if (source >= 0 && dest >= 0) state.list.splice(dest, 0, ...state.list.splice(source, 1))
      moving = undefined
      save()
      api.refresh()
    }
  }
  target(plus)
  for (const p of state.list) {
    const item = el('div', 'libraryItem' + (p === current() ? ' active' : ''))
    const card = button('', () => api.select(p), 'previewBox')
    label(card, name(p))
    const canvas = el('canvas')
    card.append(canvas)
    if (p === current()) card.append(icon('check-circle-fill', 17))
    const more = button(
      tr('appearance.preset_actions'),
      () => schemeMenu(p, item, api),
      'more',
      'dots-three-bold',
      16
    )
    item.append(card, el('b', '', name(p)), el('small', '', typeName(p)), more)
    item.oncontextmenu = (e) => {
      e.preventDefault()
      schemeMenu(p, item, api, e.clientX, e.clientY)
    }
    card.draggable = true
    card.ondragstart = (e) => {
      moving = p
      e.dataTransfer!.setData('text/plain', p.id)
      e.dataTransfer!.effectAllowed = 'move'
      requestAnimationFrame(() => item.classList.add('moving'))
    }
    card.ondragend = () => {
      moving = undefined
      item.classList.remove('moving')
      grid.querySelector('.drop')?.classList.remove('drop')
    }
    target(item, p)
    grid.append(item)
    requestAnimationFrame(() => {
      if (canvas.isConnected) fillPreview(canvas, p)
    })
  }
}

export function typeSamples() {
  const all = defaults()
  return [all[0], all[2], all[4]]
}
export function typeCards(
  parent: HTMLElement,
  samples: Preset[],
  selected: number,
  choose: (index: number) => void,
  animate = false
) {
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches
  const cards = el('div', 'types')
  parent.append(cards)
  samples.forEach((s, i) => {
    const sample = { ...s, clock: false }
    if (!animate) {
      Object.assign(sample, {
        bg: '#000000',
        body: i === 2 ? '#F6B92B' : '#677498',
        style: undefined,
        eye: ['#F2EDFF', '#3FB8AF', '#6DB33F'][i],
        pupil: 0.42,
        radius: 1.3,
        brightness: 0.35
      })
    }
    const actor = new Sample(sample.kind)
    const b = button(
      '',
      () => {
        actor.picked = now()
        cards.querySelector('.selected')?.classList.remove('selected')
        b.classList.add('selected')
        choose(i)
      },
      'type' + (selected === i ? ' selected' : '')
    )
    label(b, typeName(sample))
    const canvas = el('canvas')
    const caption = el('span', '', typeName(sample))
    caption.append(icon('check-circle-fill', 14))
    b.append(canvas, caption)
    cards.append(b)
    const [zoom, x, y] = animate
      ? [
          [0.86, 0, -0.12],
          [1.38, 0, -0.06],
          [1.13, 0.14, 0.03]
        ][i]
      : [
          [0.63, 0, -0.06],
          [0.58, 0, -0.04],
          [0.7, 0.07, 0.4]
        ][i]
    const pose = { ...loc(sample), zoom, x, y }
    function draw() {
      if (!canvas.isConnected) return
      paint(
        canvas,
        sample,
        pose,
        state.language,
        animate && !reduced && now() - actor.born > 0.5 ? actor : undefined
      )
      if (animate && !reduced) requestAnimationFrame(draw)
    }
    requestAnimationFrame(draw)
  })
}
export function newPreset(api: Actions) {
  const box = modal('new', tr('appearance.create_scheme'))
  const samples = typeSamples()
  let index = 0,
    auto = '',
    custom = false
  const field = inputFor('', submit)
  function pick(i: number) {
    index = i
    let n = 1
    do auto = tr('avatar.default_name', typeName(samples[i]), String(n++))
    while (state.list.some((p) => name(p) === auto))
    if (!custom) {
      field.value = auto
      field.select()
    }
  }
  typeCards(box, samples, 0, pick, true)
  const row = el('label', 'inputLabel', tr('dialog.name'))
  row.append(field)
  field.oninput = () => {
    custom = !!field.value.trim() && field.value !== auto
  }
  function submit() {
    const sample = samples[index],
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
            body: index === 2 ? '#F6B92B' : '#677498',
            eye: ['#F2EDFF', '#3FB8AF', '#6DB33F'][index],
            bg: '#000000',
            pupil: 0.42,
            pupils: index !== 0,
            clock: false,
            layouts: [{ ratio: 16 / 9, x: 0, y: index === 2 ? 0.45 : 0, zoom: 1, size: 0.26 }]
          }
    next.camera = state.cameraDefault
    next.id = crypto.randomUUID()
    next.name = field.value.trim() || auto
    state.list.push(next)
    state.selected = next.id
    save()
    box.close()
    api.open('edit')
  }
  box.append(row, confirmButtons('common.create', submit))
  box.showModal()
  pick(0)
}
