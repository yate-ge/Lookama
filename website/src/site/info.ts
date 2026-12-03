import './info.css'

const pages = ['about', 'support', 'privacy'] as const
type Page = (typeof pages)[number]

export function bindInfo(onChange: (open: boolean) => void) {
  const dialog = document.querySelector<HTMLDialogElement>('#info')!
  const entry = document.querySelector<HTMLAnchorElement>('#info-entry')!
  const close = document.querySelector<HTMLAnchorElement>('#info-close')!
  const body = dialog.querySelector<HTMLElement>('.info-body')!
  const tabs = Array.from(
    dialog.querySelectorAll<HTMLAnchorElement>('.info-tabs a')
  )
  const base = new URL('./', document.baseURI)
  const tag =
    document.querySelector('base') ??
    document.head.appendChild(document.createElement('base'))
  tag.href = base.href
  const homeURL = new URL(base)
  homeURL.search = location.search
  const address = (id: Page) => {
    const url = new URL(id + '/', base)
    url.search = location.search
    return url
  }
  entry.href = address('about').href
  close.href = homeURL.href
  tabs.forEach((a, i) => {
    a.href = address(pages[i]).href
  })
  function route() {
    return pages.find(
      (p) =>
        address(p).pathname.replace(/\/$/, '') ===
        location.pathname.replace(/\/$/, '').replace(/\/index\.html$/, '')
    )
  }
  function sync() {
    const current = route()
    if (!current) {
      if (dialog.open) {
        dialog.close()
        document.documentElement.classList.remove('info-open')
        document.title = 'Lookama'
        entry.focus({ preventScroll: true })
        onChange(false)
      }
      return
    }
    dialog.dataset.page = current
    dialog.setAttribute('aria-labelledby', 'info-heading-' + current)
    const selected = tabs[pages.indexOf(current)]
    for (const a of tabs) {
      if (a === selected) a.setAttribute('aria-current', 'page')
      else a.removeAttribute('aria-current')
    }
    const opening = !dialog.matches(':modal')
    if (opening) {
      if (dialog.open) dialog.close()
      document.documentElement.classList.add('info-open')
      dialog.showModal()
      onChange(true)
    }
    document.title = selected.innerText + ' · Lookama'
    selected.focus({ preventScroll: true })
    body.scrollTop = 0
  }
  function dismiss() {
    if (history.state?.lookamaFromStage) history.back()
    else {
      history.replaceState(null, '', homeURL)
      sync()
    }
  }
  function normal(e: MouseEvent) {
    return (
      e.button === 0 && !e.metaKey && !e.altKey && !e.ctrlKey && !e.shiftKey
    )
  }
  entry.addEventListener('click', (e) => {
    if (!normal(e)) return
    e.preventDefault()
    history.pushState({ lookamaFromStage: true }, '', entry.href)
    sync()
  })
  for (const a of tabs)
    a.addEventListener('click', (e) => {
      if (!normal(e)) return
      e.preventDefault()
      history.replaceState(history.state, '', a.href)
      sync()
    })
  close.addEventListener('click', (e) => {
    if (!normal(e)) return
    e.preventDefault()
    dismiss()
  })
  dialog.addEventListener('cancel', (e) => {
    e.preventDefault()
    dismiss()
  })
  dialog.addEventListener('click', (e) => {
    if (e.target !== dialog) return
    const box = dialog.getBoundingClientRect()
    if (
      e.clientX < box.left ||
      e.clientX >= box.right ||
      e.clientY < box.top ||
      e.clientY >= box.bottom
    )
      dismiss()
  })
  for (const type of [
    'keydown',
    'pointerdown',
    'pointermove',
    'pointerout',
    'pointerup',
    'touchstart',
    'touchmove',
    'touchend',
    'touchcancel',
    'wheel',
    'click'
  ]) {
    dialog.addEventListener(type, (e) => e.stopPropagation())
  }
  window.addEventListener('popstate', sync)
  sync()
  return dialog
}
