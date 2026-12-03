import { defineConfig, loadEnv } from 'vite'
import { infoPages } from './scripts/info-pages'

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), ['LOOKAMA_', 'VITE_'])
  return {
    base: './',
    build: { target: 'es2022' },
    plugins: [
      infoPages(
        process.env.LOOKAMA_SUPPORT_EMAIL ?? env.LOOKAMA_SUPPORT_EMAIL ?? '',
        (process.env.VITE_MAC_DMG_AVAILABLE ?? env.VITE_MAC_DMG_AVAILABLE) ===
          'true'
      )
    ]
  }
})
