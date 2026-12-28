<div align="center">

<img src=".github/logo.svg" alt="deltadown logo" width="112" height="112">

# deltadown

**为 AI 对话而生的流式 Markdown，快。**

模型一边写，页面一边解析、显示。<br>
每次更新只处理新到的内容，不用从头再读一遍。

[![npm](https://img.shields.io/npm/v/deltadown)](https://www.npmjs.com/package/deltadown)
[![MIT 许可证](https://img.shields.io/npm/l/deltadown)](LICENSE)

[快速上手](https://deltadown.dev/zh/docs/quick-start/) · [文档](#文档) · [性能](#性能) · [English](README.md)

</div>

## 为什么用 deltadown

- **从头快到尾。** 在[我们的测试](#性能)里比 Streamdown 快 8 到 150 倍，长表格和长列表提升最大。
- **结果和 Marked 一样。** 每次写入后，拿到的 token 都和 [Marked](https://marked.js.org) 解析目前全文的结果相同。
- **React 直接能用。** 可以只要普通元素、自己写样式，也可以用现成的外观，自带复制按钮、行号和链接确认。
- **不用 React 也行。** React Native、Vanilla JavaScript、Vue、Svelte、Solid、Angular 都有包，也可以只拿 token 或 HTML 字符串。
- **适合模型的输出。** 没写完的 `**加粗` 会直接显示成加粗。提示词里约定的标签，比如 `<stock>`，可以换成你的组件。

## 安装

用 React：

```sh
npm install marked@18 deltadown @deltadown/react
```

用别的框架，就把 `@deltadown/react` 换掉：

| 框架 | 包 |
| --- | --- |
| React Native | `@deltadown/react-native` |
| Vanilla JavaScript | `@deltadown/dom` |
| Vue 3.5（Beta） | `@deltadown/vue` |
| Svelte 5（Beta） | `@deltadown/svelte` |
| Solid 2（Beta） | `@deltadown/solid` |
| Angular 22（Beta） | `@deltadown/angular` |
| Preact | `@deltadown/react`，配合 `preact/compat` |

只要 token 或 HTML，装 `deltadown` 就够了。

Marked 18.4.3 和 18.4.4 支持增量解析。其余 Marked 18 版本会重新解析全文以保持兼容。可以在打包产物中检查 `createIncrementalLexer().incremental`。

## 使用

### React

每次更新都传入到目前为止的全文。

```tsx
import { StyledMarkdown } from '@deltadown/react/ui';
import '@deltadown/react/styles.css';

export function Answer({ text, streaming }: { text: string; streaming: boolean }) {
  return <StyledMarkdown streaming={streaming}>{text}</StyledMarkdown>;
}
```

想自己写样式，就用 `@deltadown/react` 里的 `Markdown`，它只输出普通元素。[代码高亮、图表和公式](https://deltadown.dev/zh/docs/extras/)按需引入，不用就不会加载。

### Vanilla JavaScript

```js
import { createMarkdown } from '@deltadown/dom';

const answer = createMarkdown(document.querySelector('#answer'));

for await (const chunk of stream) answer.write(chunk);
answer.end();
```

[Vue、Svelte、Solid、Angular 和 Preact](https://deltadown.dev/zh/docs/frameworks/) 也一样短。

### Token

每条消息建一个 stream，只写入新到的文字。

```ts
import { createIncrementalLexer } from 'deltadown';

const stream = createIncrementalLexer();

stream.write('今天的**观');
const tokens = stream.write('察**记录');
// 和 marked.lexer('今天的**观察**记录') 的结果相同
```

### HTML

已经在用 Marked？加上 stream 的扩展，照旧传入到目前为止的全文。

```ts
import { createIncrementalLexer } from 'deltadown';
import { Marked } from 'marked';

const stream = createIncrementalLexer();
const parser = new Marked(stream.extension);

parser.parse('今天的**观');
const html = parser.parse('今天的**观察**记录');
```

和直接用 Marked 一样，显示之前要先[清理 HTML](https://deltadown.dev/zh/docs/html/)。

## 性能

### 流式解析

在六组模拟 AI 回答中，优化后的解析耗时合计比基线下降了 **19.4%–32.6%**。测试覆盖 JavaScriptCore、Hermes、V8、WebKit 和 Firefox，统一使用 Marked 18.4.4，计时到生成 token 为止。[分引擎报告（英文）](packages/deltadown/results/streaming-engines.md)列出了单次写入变慢的场景、分配量和复现方法。

### React 和 DOM 更新

一个回答从头到尾，所有更新的时间加起来，从拿到文字算到写进 DOM。越小越好。

| 文字 | deltadown | Streamdown | |
| --- | ---: | ---: | ---: |
| 一段普通回答 | **7.3 ms** | 63.5 ms | 快 8 倍 |
| 100 项的列表 | **9.1 ms** | 1,016.9 ms | 快 100 倍 |
| 100 行的表格 | **11.7 ms** | 2,385.4 ms | 快 150 倍 |
| 200 行的代码块 | **14.0 ms** | 248.6 ms | 快 15 倍 |
| 一个长段落 | **1.6 ms** | 42.4 ms | 快 25 倍 |

对比的是 `StyledMarkdown` 和 Streamdown 2.8.4，两边都带按钮和行号。每次 24 个字符，React 19.3.1，Chromium，Apple M5 Max。倍数留 5% 余量后向下取整，不含布局和绘制。

[性能页](https://deltadown.dev/zh/docs/benchmarks/)写了测量方法，也列出了别的库更快的情况。[脚本和结果](bench/website)都在仓库里。

## 文档

| 你想做的事 | 看哪页 |
| --- | --- |
| 显示第一个回答 | [快速上手](https://deltadown.dev/zh/docs/quick-start/) |
| 弄懂所有包共用的规则 | [核心概念](https://deltadown.dev/zh/docs/concepts/) |
| 把模型 SDK 接到页面 | [接收流式输出](https://deltadown.dev/zh/docs/streaming/) |
| 用自己的 React 组件 | [React](https://deltadown.dev/zh/docs/react/) |
| 在 React Native 里显示回答 | [React Native](https://deltadown.dev/zh/docs/react-native/) |
| 用 Vanilla JavaScript、Vue、Svelte、Solid、Angular 或 Preact | [其他框架](https://deltadown.dev/zh/docs/frameworks/) |
| 调整现成的外观 | [样式和按钮](https://deltadown.dev/zh/docs/ui/) |
| 把提示词里的标签换成组件 | [自定义标签](https://deltadown.dev/zh/docs/tags/) |
| 修好中日韩文字里的加粗和网址 | [中日韩文字](https://deltadown.dev/zh/docs/cjk/) |
| 替换 Streamdown | [从 Streamdown 迁移](https://deltadown.dev/zh/docs/streamdown/) |
| 让编程 agent 来接入 | [给 agent 用](https://deltadown.dev/zh/docs/agents/) |
| 查函数和选项 | [Lexer](https://deltadown.dev/zh/docs/reference/lexer/) · [选项](https://deltadown.dev/zh/docs/reference/options/) · [Token](https://deltadown.dev/zh/docs/reference/tokens/) · [React](https://deltadown.dev/zh/docs/reference/react/) |
| 处理模型写出的链接、图片、HTML 和超长文字 | [安全](https://deltadown.dev/zh/docs/security/) |
| 了解语法、浏览器和版本的限制 | [限制](https://deltadown.dev/zh/docs/limits/) |

## 许可证

[MIT](LICENSE) © 2026 Alex Yang
