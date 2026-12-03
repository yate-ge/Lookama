import { bindInfo } from './site/info'
import { portraitFooter } from './site/home-layout'
import { strings, downloadWidths } from './site/strings'
import './site/style.css'
import { prepareMaterials } from './engine/material'
import { bindNavigation, centre } from './site/navigation'
import { color, phase, pt, smooth, type Point } from './engine/math'
import { bindTouch } from './site/touch'
import { Cast } from './site/input'
import { backdrop, backgrounds, layout } from './site/layout'
import { Scene } from './site/scene'
import { Pages } from './site/scroll'
import { ResizeRoster } from './site/resize-roster'
import { downloadColors } from './site/download-colors'
import { Title } from './site/title'
const canvas = document.querySelector('canvas')!,
  ctx = canvas.getContext('2d', { alpha: false })!
const root = document.documentElement,
  media = matchMedia('(prefers-reduced-motion: reduce)')
if (typeof OffscreenCanvas !== 'undefined' && typeof Worker !== 'undefined')
  prepareMaterials(
    new Worker(new URL('./engine/material-worker.ts', import.meta.url), {
      type: 'module'
    })
  )
const cast = new Cast(),
  scene = new Scene(ctx, cast),
  pages = new Pages(root, () => media.matches)
const titles = [
  new Title(document.querySelector('#titles')!),
  new Title(document.querySelector('#titles')!)
]
if (media.matches || location.hash) cast.sleepAt = 60
let l = layout(innerWidth, innerHeight),
  ratio = 1,
  time = 0,
  last = 0,
  request = 0
const resizing = new ResizeRoster(l)
let githubPoint = pt(),
  dotPositions: Point[] = [],
  lastBg = '',
  mouse: Point | undefined
const english = root.lang === 'en',
  copy = strings[english ? 'en' : 'zh']
document.querySelector('#github')!.setAttribute('aria-label', copy.github)
document.querySelector('nav')!.setAttribute('aria-label', copy.nav)
document
  .querySelectorAll('main section')
  .forEach((s, i) => s.setAttribute('aria-label', copy.sections[i]))
const dots = Array.from({ length: 4 }, (_, i) => {
  const dot = document.createElement('button')
  dot.type = 'button'
  dot.setAttribute('aria-label', copy.page.replace('%n', String(i + 1)))
  dot.addEventListener('click', () => {
    activity()
    pages.go(i, time)
  })
  document.querySelector('nav')!.append(dot)
  return dot
})
function activity() {
  pages.cancel()
  cast.wake(time)
}
function resize() {
  pages.resize()
  const b = canvas.getBoundingClientRect()
  const css = getComputedStyle(root),
    inset = (edge: string) =>
      parseFloat(css.getPropertyValue('--safe-' + edge)) || 0
  const safe = {
    top: inset('top'),
    right: inset('right'),
    bottom: inset('bottom')
  }
  if (
    l.w !== b.width ||
    l.h !== pages.height ||
    l.insets.top !== safe.top ||
    l.insets.right !== safe.right ||
    l.insets.bottom !== safe.bottom
  ) {
    l = layout(b.width, pages.height, safe)
    resizing.resize(l, time)
  }
  ratio = Math.min(2, devicePixelRatio || 1)
  const width = Math.round(b.width * ratio),
    height = Math.round(b.height * ratio)
  if (canvas.width !== width) canvas.width = width
  if (canvas.height !== height) canvas.height = height
  const controls = Math.min(1.5, Math.max(1, l.scale))
  const widths = downloadWidths(b.width, english)
  for (const [name, value] of Object.entries(widths))
    root.style.setProperty('--' + name + '-width', value * controls + 'px')
  root.style.setProperty('--control-scale', String(controls))
  const footer = portraitFooter(l.h, controls, safe.bottom)
  root.style.setProperty('--dot-bottom', footer.bottom + 'px')
  root.style.setProperty('--dot-height', footer.dots + 'px')
  root.style.setProperty('--button-bottom', footer.buttons + 'px')
  dotPositions = dots.map(centre)
  githubPoint = centre(document.querySelector('#github')!)
}
new ResizeObserver(() => {
  resize()
  start()
}).observe(document.querySelector('#stage')!)
resize()
function titleGaze(index: number, centre: Point) {
  return cast.titleGaze(index, centre, l, time)
}
function render(now: number) {
  request = 0
  if (document.hidden) return
  const dt = last ? Math.max(0, (now - last) / 1000) : 0
  last = now
  time += dt
  l = resizing.sample(time)
  if (touch.holding) cast.sleepAt = time + 60
  cast.expireTouches(time)
  const p = pages.step(time, dt),
    page = Math.round(p)
  if (pages.ended) {
    cast.sleepAt = time
    pages.ended = false
  }
  const reduced = media.matches,
    base = Math.floor(p),
    fraction = smooth(p - base)
  const bg = reduced
    ? color(backgrounds[base], backgrounds[Math.min(3, base + 1)], fraction)
    : backdrop(p)
  const paletteKey = bg + ':' + p + ':' + reduced
  if (paletteKey !== lastBg) {
    root.style.setProperty('--bg', bg)
    const colors = downloadColors(bg, p, reduced)
    root.style.setProperty('--ink', colors.ink)
    root.style.setProperty('--primary-ink', colors.primary)
    root.style.setProperty('--secondary-ink', colors.secondary)
    lastBg = paletteKey
  }
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0)
  ctx.globalAlpha = 1
  ctx.fillStyle = bg
  ctx.fillRect(0, 0, canvas.width / ratio, canvas.height / ratio)
  for (const title of titles) title.happy = cast.buttonJoy(time)
  scene.titleMoving = titles[0].moving(time)
  cast.frame()
  if (reduced && fraction > 0 && fraction < 1) {
    ctx.globalAlpha = 1 - fraction
    scene.draw(l, base, time, dt, true)
    const lowerHits = cast.hits
    cast.hits = []
    ctx.globalAlpha = fraction
    scene.draw(l, base + 1, time, dt, true)
    if (fraction <= 0.5) cast.hits = lowerHits
    titles[0].draw(l, base, titleGaze, time, dt, 1 - fraction, true)
    titles[1].draw(l, base + 1, titleGaze, time, dt, fraction, true)
    titles[0].el.setAttribute('aria-hidden', String(fraction > 0.5))
    titles[1].el.setAttribute('aria-hidden', String(fraction <= 0.5))
  } else {
    const at = reduced ? page : p
    scene.draw(l, at, time, dt, reduced)
    titles[0].draw(l, at, titleGaze, time, dt, 1, reduced)
    titles[0].el.removeAttribute('aria-hidden')
    titles[1].el.hidden = true
  }
  cast.advanceBalls(dt, l, time, p, reduced)
  cast.marbles.draw(ctx, 1 - phase(p, 0.5, 1))
  ctx.globalAlpha = 1
  cast.ring(
    ctx,
    time,
    ['#9BE84A', '#9BE84A', '#F04167', '#FFC933'][page],
    l.scale,
    reduced
  )
  const gh = document.getElementById('github')!
  const ghHit = cast.hit(ctx, githubPoint)?.id
  gh.style.color =
    p > 1 && p < 1.74 && ghHit === 0
      ? '#21113F'
      : p > 2.5 && ghHit === 14
        ? '#101F5C'
        : 'var(--ink,white)'
  dots.forEach((dot, i) => {
    if (i === page) {
      if (!dot.hasAttribute('aria-current'))
        dot.setAttribute('aria-current', 'page')
    } else dot.removeAttribute('aria-current')
    const hit = dotPositions[i] && cast.hit(ctx, dotPositions[i])
    const tone =
      p < 1.8 && hit?.id === 0
        ? '#21113F'
        : p > 2.5 && hit?.id === 14
          ? '#101F5C'
          : 'var(--ink,white)'
    if (dot.dataset.tone !== tone) {
      dot.style.color = tone
      dot.dataset.tone = tone
    }
  })
  if (mouse)
    canvas.style.cursor =
      letter(mouse) >= 0 || cast.hit(ctx, mouse) ? 'pointer' : 'default'
  if (!info.open) request = requestAnimationFrame(render)
}
function start() {
  if (!document.hidden && !request) {
    last = 0
    request = requestAnimationFrame(render)
  }
}
document.addEventListener('visibilitychange', () => {
  if (document.hidden) {
    cancelAnimationFrame(request)
    request = 0
    last = 0
  } else start()
})
window.addEventListener('pageshow', start)
start()
function pointer(
  at: Point,
  touch: boolean,
  dragging = false,
  scope?: readonly number[]
) {
  pages.cancel()
  cast.wake(time, touch || dragging)
  cast.samplePointer(at, time, l, pages.p, dragging, touch, scope)
  mouse = touch ? undefined : at
}
bindNavigation(pages, cast, activity, () => time)
let mousePress: Point | undefined,
  mouseTravel = 0
let mouseGlyph = -1
let mouseLetterAt: Point | undefined
let touchLetter = -1
function clearPress() {
  titles.forEach((t) => t.release(time))
}
function activate(at: Point, finger = false) {
  const hit = cast.hit(ctx, at)
  if (hit) cast.activate(hit.id, at, time, l.scale)
  else cast.background(at, time, l, pages.p, finger)
}
function letter(at: Point) {
  return Math.max(...titles.map((title) => title.hit(ctx, at)))
}
function launch(i: number, at: Point) {
  if (pages.p >= 0.5) return
  if (media.matches) cast.letter(at, time, pages.p)
  else
    cast.marbles.launch(titles[0].letterCentre(i), l.marbleScale, l.land < 0.5)
}
function pressLetter(i: number) {
  if (i >= 0) titles.forEach((t) => t.press(i, time))
}
window.addEventListener(
  'pointermove',
  (e) => {
    if (e.pointerType !== 'touch') {
      const at = pt(e.clientX, e.clientY)
      if (mousePress) {
        mouseTravel += Math.hypot(at.x - mousePress.x, at.y - mousePress.y)
        mousePress = at
      }
      if (!mouse || Math.hypot(at.x - mouse.x, at.y - mouse.y) > 1.5)
        pointer(at, false, e.buttons !== 0)
    }
  },
  { passive: true }
)
window.addEventListener('pointerout', (e) => {
  if (!e.relatedTarget && e.pointerType !== 'touch') {
    cast.leavePointer()
    mouse = undefined
    cast.setJoy(undefined, time)
    clearPress()
  }
})
window.addEventListener(
  'pointerdown',
  (e) => {
    if (e.pointerType === 'touch') return
    const at = pt(e.clientX, e.clientY)
    mousePress = at
    mouseTravel = 0
    pointer(at, false, true)
    const glyph = e.target === canvas ? letter(at) : -1
    mouseGlyph = glyph
    mouseLetterAt = glyph >= 0 ? at : undefined
    pressLetter(glyph)
  },
  { passive: true }
)
window.addEventListener('pointerup', (e) => {
  if (mousePress)
    mouseTravel += Math.hypot(
      e.clientX - mousePress.x,
      e.clientY - mousePress.y
    )
  mousePress = undefined
  clearPress()
})
window.addEventListener('blur', () => {
  clearPress()
  cast.leavePointer()
  mouse = undefined
  cast.setJoy(undefined, time)
})
const touch = bindTouch(window, {
  look(at, target, possibleTap) {
    const pendingBackground =
      possibleTap &&
      pages.p < 0.5 &&
      target === canvas &&
      letter(at) < 0 &&
      !cast.hit(ctx, at)
    pointer(at, true, false, pendingBackground ? [] : undefined)
  },
  press(at, target) {
    touchLetter = target === canvas ? letter(at) : -1
    pressLetter(touchLetter)
  },
  tap(at, target) {
    if (target !== canvas) return
    if (touchLetter >= 0) launch(touchLetter, at)
    else activate(at, true)
  },
  release() {
    clearPress()
    touchLetter = -1
    cast.holdTouch(time + 2)
  }
})
window.addEventListener('click', (e) => {
  if (touch.justEnded) return
  if (e.target !== canvas || mouseTravel >= 10) return
  const at = pt(e.clientX, e.clientY)
  const pressedLetter =
    mouseLetterAt &&
    Math.hypot(at.x - mouseLetterAt.x, at.y - mouseLetterAt.y) < 10
  mouseLetterAt = undefined
  const glyph = pressedLetter ? mouseGlyph : letter(at)
  if (glyph >= 0) launch(glyph, at)
  else activate(at)
})
window.addEventListener('wheel', activity, { passive: true })
media.addEventListener('change', () => {
  if (media.matches) pages.cancel()
})

const info = bindInfo((open) => {
  if (open) {
    pages.cancel()
    clearPress()
    cast.leavePointer()
    cast.setJoy(undefined, time)
    mouse = mousePress = undefined
  } else start()
}, () => Math.round(pages.p) + 1)
