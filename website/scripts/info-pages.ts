import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import type { Plugin } from 'vite'

import {
  pages,
  languages,
  htmlLang,
  siteURL,
  routePath,
  languagePreference,
  type SitePage,
  type Language
} from '../src/site/routes'
import { selectLanguage, strings } from '../src/site/strings'
import { siteLinks } from '../src/links'

const routes: SitePage[] = ['home', ...pages]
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
        /^"(website\.(?:info|seo)\.\w+|common\.close)"\s*=\s*("(?:[^"\\]|\\.)*");/gm
      ),
      ([, key, value]) => [key, JSON.parse(value) as string]
    )
  )
}

function render(
  html: string,
  prefix: Language | '',
  page: SitePage,
  email: string,
  dmg: boolean
) {
  const lang = prefix || 'en'
  const copy = readCopy(htmlLang[lang])
  const value = (key: string) => {
    const text = copy.get(key)
    if (!text) throw new Error('Missing localized string: ' + key)
    return escape(text)
  }
  const msg = (key: string) =>
    value(key === 'close' ? 'common.close' : 'website.info.' + key)
  const title = (id: SitePage) => value('website.seo.' + id + '_title')
  const description = (id: SitePage) =>
    value('website.seo.' + id + '_description')
  const metadata = (id: SitePage) =>
    `data-title="${title(id)}" data-description="${description(id)}"`
  const href = (id: SitePage) => './' + routePath(lang, id)
  const tabs = pages
    .map(
      (id) =>
        `<a data-page="${id}" href="${href(id)}" ${metadata(id)}>${msg('tab_' + id)}</a>`
    )
    .join('')
  const block = (title: string, body: string) =>
    `<h3>${msg(title)}</h3><p>${msg(body)}</p>`
  const alternate = lang === 'en' ? 'zh' : 'en'
  const languageLink = (id: SitePage) =>
    `<a class="language-link" href="./${routePath(alternate, id)}" hreflang="${htmlLang[alternate]}" lang="${htmlLang[alternate]}"><span aria-hidden="true"></span>${msg('switch_language')}</a>`
  const markup = {
    entry: `${languageLink('home')}<a id="info-entry" href="${href('about')}" aria-haspopup="dialog">${msg('tab_about')}</a>`,
    dialog: `<dialog id="info" aria-labelledby="info-heading-about">
      <header><div class="info-tabs">${tabs}</div><a id="info-close" href="${href('home')}" ${metadata('home')}><span aria-hidden="true">×</span><span class="visually-hidden">${msg('close')}</span></a></header>
      <div class="info-body">
        <article data-content="about"><img class="info-icon" src="./apple-touch-icon.png" alt="" width="52" height="52"><h1 id="info-heading-about">Lookama</h1><p class="info-tagline">${msg('tagline')}</p><p>${msg('description')}</p></article>
        <article data-content="support"><h1 id="info-heading-support">${msg('contact')}</h1><p>${msg('email_intro')}</p><a class="info-mail" href="mailto:${escape(email)}">${escape(email)}</a><h2>${msg('faq')}</h2>${block('q_saver', 'a_saver')}${block('q_camera', 'a_camera')}</article>
        <article data-content="privacy"><h1 id="info-heading-privacy">${msg('privacy_title')}</h1>${block('camera_title', 'camera_body')}${block('presets_title', 'presets_body')}${block('email_title', 'email_body')}</article>
      </div>
      <footer>${languageLink(page)}</footer>
    </dialog>`
  }
  const depth = Number(!!prefix) + Number(page !== 'home')
  const base = depth ? '../'.repeat(depth) : './'
  const other = languages
    .map(
      (l) =>
        `<link rel="alternate" hreflang="${htmlLang[l]}" href="${siteURL(l, page)}">`
    )
    .join('')
  const canonical = siteURL(lang, page)
  const links = siteLinks(dmg)
  const route = `<script>(()=>{const u=new URL(location.href),q=u.searchParams.get('lang'),fixed=${JSON.stringify(prefix)};if(fixed&&q!=='en'&&q!=='zh')return;let saved;try{saved=localStorage.getItem(${JSON.stringify(languagePreference)})}catch{}const lang=q==='en'||q==='zh'?q:saved==='en'||saved==='zh'?saved:(${selectLanguage.toString()})('',navigator.languages);u.pathname=new URL(lang+'/' + ${JSON.stringify(routePath('', page))}, document.baseURI).pathname;u.searchParams.delete('lang');location.replace(u.href)})()</script>`
  const active = page === 'home' ? 'about' : page
  const dialog = markup.dialog
    .replace(
      /<article data-content="(\w+)"[\s\S]*?<\/article>/g,
      (article, id) =>
        id === active ? article : `<template>${article}</template>`
    )
    .replace(
      '<dialog id="info"',
      page === 'home'
        ? '<dialog id="info"'
        : `<dialog id="info" open data-page="${page}"`
    )
    .replace(
      'aria-labelledby="info-heading-about"',
      `aria-labelledby="info-heading-${active}"`
    )
  return html
    .replace('<html lang="en">', `<html lang="${htmlLang[lang]}">`)
    .replace('<head>', `<head><base href="${base}">`)
    .replace(
      '<title>Lookama</title>',
      `<title>${title(page)}</title><meta name="description" content="${description(page)}"><link rel="canonical" href="${canonical}">${other}<link rel="alternate" hreflang="x-default" href="${siteURL('', page)}">${route}`
    )
    .replace('<div id="info-entry-slot"></div>', markup.entry)
    .replace('<div id="info-slot"></div>', dialog)
    .replace(
      'id="mac">Download for Mac',
      `id="mac" href="${links.mac}" target="_blank" rel="noopener">${strings[lang].mac}`
    )
    .replace(
      'id="github" aria-label="GitHub project"',
      `id="github" href="${links.github}" target="_blank" rel="noopener" aria-label="${strings[lang].github}"`
    )
    .replace(
      'id="store">',
      links.store ? `id="store" href="${links.store}" target="_blank" rel="noopener">` : 'id="store">'
    )
    .replace('aria-label="Pages"', `aria-label="${strings[lang].nav}"`)
    .replace(/<section aria-label="([^"]+)">/g, (tag, name) => {
      const i = strings.en.sections.indexOf(name)
      return i < 0 ? tag : `<section aria-label="${strings[lang].sections[i]}">`
    })
}

export function infoPages(email: string, dmg: boolean): Plugin {
  if (!/^[^\s@<>"]+@[^\s@<>"]+\.[^\s@<>"]+$/.test(email))
    throw new Error(
      'Set LOOKAMA_SUPPORT_EMAIL to the published support address.'
    )
  const variants = (['', ...languages] as const).flatMap((lang) =>
    routes.map((page) => ({ lang, page, path: routePath(lang, page) }))
  )
  return {
    name: 'lookama-information-pages',
    enforce: 'post',
    transformIndexHtml(html, ctx) {
      if (!ctx.server) return
      const path = (ctx.originalUrl ?? ctx.path)
        .split('?')[0]
        .replace(/index\.html$/, '')
        .replace(/^\/+|\/+$/g, '')
      const variant = variants.find((v) => v.path.replace(/\/$/, '') === path)
      if (variant) return render(html, variant.lang, variant.page, email, dmg)
    },
    generateBundle: {
      order: 'post',
      handler(_, bundle) {
        const index = bundle['index.html']
        if (index?.type !== 'asset') throw new Error('Missing website entry')
        const template = String(index.source)
        for (const { lang, page, path } of variants) {
          const source = render(template, lang, page, email, dmg)
          if (!path) index.source = source
          else
            this.emitFile({
              type: 'asset',
              fileName: path + 'index.html',
              source
            })
        }
        const urls = variants
          .filter((v) => v.lang)
          .map((v) => `<url><loc>${siteURL(v.lang, v.page)}</loc></url>`)
        this.emitFile({
          type: 'asset',
          fileName: 'sitemap.xml',
          source: `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.join('\n')}\n</urlset>\n`
        })
        this.emitFile({
          type: 'asset',
          fileName: 'robots.txt',
          source: `User-agent: *\nAllow: /\nSitemap: ${siteURL('', 'home')}sitemap.xml\n`
        })
      }
    }
  }
}
