import { defineConfig, loadEnv } from 'vite'
import { infoPages } from './scripts/info-pages'
import { selectLanguage, strings } from './src/site/strings'

export default defineConfig(({ mode }) => ({
  base: './',
  build: { target: 'es2022' },
  plugins: [
    {
      name: 'lookama-initial-language',
      transformIndexHtml(html) {
        const choose = `document.documentElement.lang=({zh:'zh-Hans',en:'en'})[(${selectLanguage.toString()})(location.search,navigator.languages)]`
        return html
          .replace(
            '</title>',
            `</title><script>${choose}</script><style>html[lang=en] .zh,html[lang=zh-Hans] .en{display:none}</style>`
          )
          .replace(
            '>Download for Mac</a>',
            `><span class="en">${strings.en.mac}</span><span class="zh">${strings.zh.mac}</span></a>`
          )
      }
    },
    infoPages(
      process.env.LOOKAMA_SUPPORT_EMAIL ??
        loadEnv(mode, process.cwd(), 'LOOKAMA_').LOOKAMA_SUPPORT_EMAIL ??
        ''
    )
  ]
}))
