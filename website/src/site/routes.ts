export const languagePreference = 'lookama.website.language'
export const pages = ['about', 'support', 'privacy'] as const
export type Page = (typeof pages)[number]
export type SitePage = Page | 'home'
export const languages = ['en', 'zh'] as const
export type Language = (typeof languages)[number]
export const htmlLang = { en: 'en', zh: 'zh-Hans' } as const
export const siteOrigin = 'https://lookama.yate.fun'
export function routePath(lang: Language | '', page: SitePage) {
  return (lang ? lang + '/' : '') + (page === 'home' ? '' : page + '/')
}
export function siteURL(lang: Language | '', page: SitePage) {
  return siteOrigin + '/' + routePath(lang, page)
}
