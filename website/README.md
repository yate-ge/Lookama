# Lookama 官网

需要 Node.js 22。运行前，在本目录的 `.env.local` 或环境变量中设置 `LOOKAMA_SUPPORT_EMAIL` 为站点要显示的支持邮箱。GitHub Pages 使用同名仓库 Actions 变量。

```sh
npm ci
npm run dev
npm run build
npm test
npm run test:panels
```

面板浏览器测试需要本机 Chromium 或 Chrome，可用 `CHROME_PATH` 指定。构建为 `/en/` 和 `/zh/` 各生成首页、关于、支持、隐私政策四个静态页面，并输出站点地图和 robots.txt。

推送到 `main` 后，GitHub Pages 自动发布 `dist/`。原网址按浏览器语言打开，兼容 `?lang=zh` 和 `?lang=en`，保留其他参数和演示页位置。下载和 GitHub 地址在 `src/links.ts`。

`npm run test:reference` 需要 `tests/fixtures/` 里的参考图，仓库里不包含。

字体 Allo 使用 [OFL 许可](public/licenses/Allo-OFL.txt)，Bloub 使用 [MIT 许可](public/licenses/Bloub-MIT.txt)。
