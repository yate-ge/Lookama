# Lookama 官网

需要 Node.js 22。运行前，在本目录的 `.env.local` 或环境变量中设置 `LOOKAMA_SUPPORT_EMAIL` 为站点要显示的支持邮箱。GitHub Pages 使用同名仓库 Actions 变量。

```sh
npm ci
npm run dev
npm run build
npm test
npm run test:panels
```

面板浏览器测试需要本机 Chromium 或 Chrome，可用 `CHROME_PATH` 指定。构建会为 `about/`、`support/`、`privacy/` 分别生成静态页面。

推送到 `main` 后，GitHub Pages 自动发布 `dist/`。地址后加 `?lang=zh` 或 `?lang=en` 可以指定语言。下载和 GitHub 地址在 `src/links.ts`。

`npm run test:reference` 需要 `tests/fixtures/` 里的参考图，仓库里不包含。

字体 Allo 使用 [OFL 许可](public/licenses/Allo-OFL.txt)，Bloub 使用 [MIT 许可](public/licenses/Bloub-MIT.txt)。
