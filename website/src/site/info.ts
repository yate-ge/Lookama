import './info.css'

import { pages, siteURL, routePath, languagePreference, type Page } from './routes'

export function bindInfo(onChange: (open: boolean) => void, stageNumber: () => number) {
  const dialog = document.querySelector<HTMLDialogElement>('#info')!
  const entry = document.querySelector<HTMLAnchorElement>('#info-entry')!
  const close = document.querySelector<HTMLAnchorElement>('#info-close')!
  const body = dialog.querySelector<HTMLElement>('.info-body')!
  const tabs = Array.from(
    dialog.querySelectorAll<HTMLAnchorElement>('.info-tabs a')
  )
  const root = document.querySelector<HTMLBaseElement>('base')!
  root.href = root.href
  const homeURL = new URL(close.href)
  homeURL.hash = location.hash
  homeURL.search = location.search
  const address = (id: Page) => {
    const url = new URL(id + '/', homeURL)
    url.search = location.search
    return url
  }
  entry.href = address('about').href
  close.href = homeURL.href
  tabs.forEach((a, i) => {
    a.href = address(pages[i]).href
  })
  const articles = new Map<string, HTMLElement>()
  for (const node of body.children) {
    const article =
      node instanceof HTMLTemplateElement
        ? node.content.firstElementChild
        : node
    if (article instanceof HTMLElement)
      articles.set(article.dataset.content!, article)
  }
  const lang = document.documentElement.lang === 'en' ? 'en' : 'zh'
  function route() {
    return pages.find(
      (p) =>
        address(p).pathname.replace(/\/$/, '') ===
        location.pathname.replace(/\/$/, '').replace(/\/index\.html$/, '')
    )
  }
  const alternate = lang === 'en' ? 'zh' : 'en'
  const languageLinks = document.querySelectorAll<HTMLAnchorElement>('.language-link')
  function syncLanguageLinks() {
    const number = stageNumber()
    const url = new URL(routePath(alternate, route() ?? 'home'), root.href)
    url.search = location.search
    url.searchParams.delete('lang')
    if (number > 1 || /^#[1-4]$/.test(location.hash)) url.hash = String(number)
    for (const link of languageLinks) link.href = url.href
  }
  for (const link of languageLinks) {
    for (const event of ['focus', 'pointerdown', 'contextmenu'])
      link.addEventListener(event, syncLanguageLinks)
    link.addEventListener('click', (event) => {
      syncLanguageLinks()
      if (!normal(event)) return
      try {
        localStorage.setItem(languagePreference, alternate)
      } catch {}
    })
  }
  function sync() {
    syncLanguageLinks()
    const current = route()
    const item = current ? tabs[pages.indexOf(current)] : close
    const id = current ?? 'home'
    document.title = item.dataset.title!
    document.querySelector<HTMLMetaElement>(
      'meta[name="description"]'
    )!.content = item.dataset.description!
    document.querySelector<HTMLLinkElement>('link[rel="canonical"]')!.href =
      siteURL(lang, id)
    for (const link of document.querySelectorAll<HTMLLinkElement>(
      'link[hreflang]'
    ))
      link.href = siteURL(
        link.hreflang === 'en' ? 'en' : link.hreflang === 'zh-Hans' ? 'zh' : '',
        id
      )
    const article = articles.get(current ?? 'about')!
    if (body.children.length !== 1 || body.firstElementChild !== article)
      body.replaceChildren(article)
    if (!current) {
      if (dialog.open) {
        dialog.close()
        document.documentElement.classList.remove('info-open')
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
