import { pt, type Point } from '../engine/math'
import { siteLinks } from '../links'
import { strings } from './strings'
import type { Pages } from './scroll'
import type { Cast } from './input'

export function centre(el: Element) {
  const b = el.getBoundingClientRect()
  return pt(b.x + b.width / 2, b.y + b.height / 2)
}

export function bindNavigation(
  pages: Pages,
  cast: Cast,
  activity: () => void,
  now: () => number
) {
  const portrait = matchMedia('(max-aspect-ratio: 1/1)')
  function orderDownloads() {
    document
      .querySelector('.downloads')!
      .prepend(document.getElementById(portrait.matches ? 'store' : 'mac')!)
  }
  portrait.addEventListener('change', orderDownloads)
  orderDownloads()

  window.addEventListener('keydown', (e) => {
    const current = pages.destination
    activity()
    if (e.altKey || e.ctrlKey || e.metaKey) return
    const target = e.target instanceof HTMLElement ? e.target : null
    if (e.key === ' ' && target?.closest('a,button')) return
    const destinations: Record<string, number> = {
      ArrowDown: current + 1,
      PageDown: current + 1,
      ArrowUp: current - 1,
      PageUp: current - 1,
      ' ': current + (e.shiftKey ? -1 : 1),
      Home: 0,
      End: 3
    }
    if (!Object.hasOwn(destinations, e.key)) return
    e.preventDefault()
    pages.go(destinations[e.key], now())
  })
  const downloads = document.querySelector<HTMLElement>('.downloads')!,
    notice = document.createElement('div')
  notice.className = 'notice'
  notice.setAttribute('role', 'status')
  downloads.append(notice)
  let noticeTimer = 0
  function showNotice(a: HTMLAnchorElement) {
    clearTimeout(noticeTimer)
    notice.textContent =
      strings[document.documentElement.lang === 'en' ? 'en' : 'zh'].soon
    notice.style.left = a.offsetLeft + a.offsetWidth / 2 + 'px'
    notice.classList.add('shown')
    noticeTimer = window.setTimeout(() => {
      notice.classList.remove('shown')
      noticeTimer = window.setTimeout(() => (notice.textContent = ''), 400)
    }, 2500)
  }
  let hovered: HTMLAnchorElement | null = null,
    focused: HTMLAnchorElement | null = null
  let hoveredAt: Point | undefined
  function sync() {
    const target = hovered ?? focused
    cast.setJoy(hoveredAt ?? (target ? centre(target) : undefined), now())
    if (target) activity()
  }
  for (const [id, url] of Object.entries(
    siteLinks(import.meta.env.VITE_MAC_DMG_AVAILABLE === 'true')
  )) {
    const a = document.querySelector<HTMLAnchorElement>('#' + id)!
    if (url) {
      a.href = url
      a.target = '_blank'
      a.rel = 'noopener'
    } else {
      a.setAttribute('role', 'button')
      a.tabIndex = 0
    }
    a.addEventListener('pointerenter', (e) => {
      if (e.pointerType !== 'touch') {
        hovered = a
        hoveredAt = pt(e.clientX, e.clientY)
        sync()
      }
    })
    a.addEventListener('pointermove', (e) => {
      if (hovered === a && e.pointerType !== 'touch') {
        hoveredAt = pt(e.clientX, e.clientY)
        cast.setJoy(hoveredAt, now())
      }
    })
    a.addEventListener('pointerleave', (e) => {
      if (e.pointerType !== 'touch') {
        hoveredAt = undefined
        hovered = null
        sync()
      }
    })
    a.addEventListener('focus', () => {
      if (a.matches(':focus-visible')) {
        focused = a
        sync()
      }
    })
    a.addEventListener('blur', () => {
      if (focused === a) {
        focused = null
        sync()
      }
    })
    a.addEventListener('pointerdown', (e) => {
      if (e.pointerType === 'touch')
        cast.setJoy(pt(e.clientX, e.clientY), now())
      activity()
      cast.cheer(now())
    })
    for (const event of ['pointerup', 'pointercancel'] as const)
      a.addEventListener(event, (e) => {
        if (e.pointerType === 'touch') cast.setJoy(undefined, now(), 0.8)
      })
    a.addEventListener('click', (e) => {
      if (!url) {
        e.preventDefault()
        if (id === 'store') showNotice(a)
      }
      if (e.detail === 0) cast.cheer(now())
    })
    a.addEventListener('keydown', (e) => {
      if (e.key === ' ' || (!url && e.key === 'Enter')) {
        e.preventDefault()
        a.click()
      }
    })
  }
}
