export function selectLanguage(query: string, languages: readonly string[]) {
  const override = new URLSearchParams(query).get('lang')
  if (override === 'zh' || override === 'en') return override
  for (const language of languages) {
    const code = language.toLowerCase()
    if (code.startsWith('zh')) return 'zh'
    if (code.startsWith('en')) return 'en'
  }
  return 'en'
}
export const strings = {
  en: {
    lang: 'en',
    mac: 'Download for Mac',
    github: 'GitHub project',
    nav: 'Pages',
    sections: ['Home', 'Sprite', 'Eyes', 'Figure'],
    page: 'Page %n',
    soon: 'Coming soon'
  },
  zh: {
    lang: 'zh-Hans',
    mac: '下载 Mac 版',
    github: 'GitHub 项目主页',
    nav: '页码',
    sections: ['首页', '精灵', '眼睛', '玩偶'],
    page: '第 %n 页',
    soon: '敬请期待'
  }
}
export function downloadWidths(w: number, en: boolean) {
  const gap = w <= 390 ? 9 : 12
  const available = Math.min(en ? 352 : 296, w - 20 - gap)
  const store = Math.min(156, available * (en ? 0.445 : 0.527))
  return { mac: available - store, store, gap }
}
