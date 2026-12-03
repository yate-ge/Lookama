# Lookama 官网

需要 Node.js 22。

```sh
npm ci
npm run dev
npm run build
npm test
```

推送到 `main` 后，GitHub Pages 自动发布 `dist/`。地址后加 `?lang=zh` 或 `?lang=en` 可以指定语言。下载和 GitHub 地址在 `src/links.ts`。

`npm run test:reference` 需要 `tests/fixtures/` 里的参考图，仓库里不包含。

字体 Allo 使用 [OFL 许可](public/licenses/Allo-OFL.txt)，Bloub 使用 [MIT 许可](public/licenses/Bloub-MIT.txt)。
