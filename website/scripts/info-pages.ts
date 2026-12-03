import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import type { Plugin } from 'vite'

const pages = ['about', 'support', 'privacy'] as const
type Page = (typeof pages)[number]
const escape = (s: string) =>
  s.replace(
    /[&<>"']/g,
    (c) =>
      ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[
        c
      ]!
  )

function readCopy(lang: string) {
  const file = fileURLToPath(
    new URL(
      `../../Sources/WatchU/Resources/${lang}.lproj/Localizable.strings`,
      import.meta.url
    )
  )
  const text = readFileSync(file, 'utf8')
  return new Map(
    Array.from(
      text.matchAll(
        /^"(website\.info\.\w+|common\.close)"\s*=\s*("(?:[^"\\]|\\.)*");/gm
      ),
      ([, key, value]) => [key, JSON.parse(value) as string]
    )
  )
}

function panelMarkup(email: string) {
  const languages = [readCopy('en'), readCopy('zh-Hans')]
  const msg = (key: string) =>
    languages
      .map((copy, i) => {
        const s = copy.get(
          key === 'close' ? 'common.close' : 'website.info.' + key
        )
        if (!s) throw new Error('Missing UI string: ' + key)
        return `<span class="${i ? 'zh' : 'en'}">${escape(s)}</span>`
      })
      .join('')
  const tabs = pages
    .map((id) => `<a data-page="${id}" href="./${id}/">${msg('tab_' + id)}</a>`)
    .join('')
  const block = (title: string, body: string) =>
    `<h3>${msg(title)}</h3><p>${msg(body)}</p>`
  return {
    entry: `<a id="info-entry" href="./about/" aria-haspopup="dialog">${msg('tab_about')}</a>`,
    dialog: `<dialog id="info" aria-labelledby="info-heading-about">
      <header><div class="info-tabs">${tabs}</div><a id="info-close" href="./"><span aria-hidden="true">×</span><span class="visually-hidden">${msg('close')}</span></a></header>
      <div class="info-body">
        <article data-content="about"><img class="info-icon" src="./apple-touch-icon.png" alt="" width="52" height="52"><h1 id="info-heading-about">Lookama</h1><p class="info-tagline">${msg('tagline')}</p><p>${msg('description')}</p></article>
        <article data-content="support"><h1 id="info-heading-support">${msg('contact')}</h1><p>${msg('email_intro')}</p><a class="info-mail" href="mailto:${escape(email)}">${escape(email)}</a><h2>${msg('faq')}</h2>${block('q_saver', 'a_saver')}${block('q_camera', 'a_camera')}</article>
        <article data-content="privacy"><h1 id="info-heading-privacy">${msg('privacy_title')}</h1>${block('camera_title', 'camera_body')}${block('presets_title', 'presets_body')}${block('email_title', 'email_body')}</article>
      </div>
    </dialog>`
  }
}

function direct(html: string, page: Page) {
  return html
    .replace('<head>', '<head><base href="../">')
    .replace('<dialog id="info"', `<dialog id="info" open data-page="${page}"`)
    .replace(
      'aria-labelledby="info-heading-about"',
      `aria-labelledby="info-heading-${page}"`
    )
}

export function infoPages(email: string): Plugin {
  if (!/^[^\s@<>"']+@[^\s@<>"']+\.[^\s@<>"']+$/.test(email))
    throw new Error(
      'Set LOOKAMA_SUPPORT_EMAIL to the published support address.'
    )
  const markup = panelMarkup(email)
  return {
    name: 'lookama-information-pages',
    enforce: 'post',
    transformIndexHtml(html, ctx) {
      const result = html
        .replace('<div id="info-entry-slot"></div>', markup.entry)
        .replace('<div id="info-slot"></div>', markup.dialog)
      const path = (ctx.originalUrl ?? ctx.path).split('?')[0]
      const page = pages.find((p) => path === '/' + p + '/' || path === '/' + p)
      return page ? direct(result, page) : result
    },
    generateBundle: {
      order: 'post',
      handler(_, bundle) {
        const index = bundle['index.html']
        if (index?.type !== 'asset') throw new Error('Missing website entry')
        for (const page of pages)
          this.emitFile({
            type: 'asset',
            fileName: page + '/index.html',
            source: direct(String(index.source), page)
          })
      }
    }
  }
}
