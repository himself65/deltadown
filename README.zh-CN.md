# deltadown

给 LLM 对话、实时预览等逐段追加 Markdown 的界面用。每次只传新文字，取回当前**完整**的 Marked token 列表。已完成的块、表格行、列表项和部分行内格式可以复用，语法还可能变化的部分交回 Marked 解析。

**默认一致性约定**是每次成功追加后，token 和 `links` 与 Marked 18.1.2 对完整前缀的 `marked.lexer` 输出深度一致。默认 HTML 路径与 `marked.parse` 逐字符一致。

## 复制给你的编程助手

```text
请按 https://github.com/himself65/deltadown 的 README 安装并接入 deltadown，加速项目里的 Marked 流式解析，逐块验证输出一致并报告优化前后耗时。
```

## 先看效果

当前是私有预览版，未在 npm 发布。使用 Node 22.18 或更新版本，在有权限的仓库副本中运行 `npm ci` 和 `npm run dev`。

1. 在网页上选择一个样本，或点编辑按钮粘贴自己的 Markdown。内容只在浏览器里处理。
2. 选择分块大小。`Tokens` 测词法分析，`HTML` 还包括每次重新生成完整的 HTML 字符串。
3. 看累计耗时曲线。倍数等于原版耗时除以增量版耗时，低于 1 表示变慢。任一前缀不一致时，页面隐藏倍数并标出首次不一致的位置。
4. 拖动回放滑块。高亮部分是这一块新到的文字，右侧横条是本次传给 Marked 的 UTF-16 单元数，包含重送的表头。少扫描多少字和实际快多少是两个指标。

## 接入项目

在本仓库运行 `npm run test:package -- ./artifacts`。在使用方项目中检查兼容性，然后安装 `marked@18.1.2` 和刚生成的 `.tgz` 文件。详见[安装步骤](README.md#try-it)。

```ts
import { createIncrementalLexer } from 'deltadown';

const stream = createIncrementalLexer();
stream.write('今天的**观');
const tokens = stream.write('察**记录');
```

一条消息对应一个实例。只拿到完整字符串时用 `stream.update(source)`，末尾替换或截短时可以保留已确定的块。`end()` 读取最新快照，`reset()` 清空状态。把快照当作只读对象，旧快照会共享部分行和子节点。同一行里，文本和对齐方式都相同的格式化单元格可能共享同一个对象。界面里请用行、列位置区分单元格。

如果解析抛出异常，当前块已计入原文。直接发送下一块、调用 `write('')` 或用 `update` 再传一次完整原文即可重试。用 `write` 重发失败的块会造成重复。追加失败后，`end()` 仍可读取上次成功的快照。替换原文失败后快照为空，下次写入从完整的新原文重试。过深的嵌套可能持续报错，直到后续输入改变语法。

用 React 渲染的话，可以直接用 [`@deltadown/react`](packages/react/README.md)：每次把到目前为止的完整文字传给 `<Markdown>`，它只重画变了的部分。

已经在用 `Marked.parse` 的项目可以[直接接入 hook](README.md#pick-one-integration)。它接收完整前缀，`lexer()` 不触发该 hook。默认渲染器会复用稳定的块、表格行、列表项、行内片段和已转义的代码，每次返回完整 HTML。渲染用户输入前仍须清理 HTML。

## 声明式行内标签（预览）

在 `tags` 中声明行内标签，用 `attributes` 列出需要保留的属性名。标签名符合 `[A-Za-z][A-Za-z0-9_-]*`，匹配时忽略大小写，输出保留配置里的写法。不能使用 `section`、`script` 等块级 HTML 标签名。GFM 表格中，完整标签内部的竖线保留在同一个单元格里。增量解析与全量对照使用同一份配置。

```ts
import { Marked } from 'marked';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';

const options = { tags: { stock: {}, reference: { attributes: ['url', 'href'] } } };
const stream = createIncrementalLexer(options);
const full = new Marked(createMarkdownExtension(options));

stream.write('See <stock>EX');
const tokens = stream.write('M</stock>.');
const expected = full.lexer('See <stock>EXM</stock>.');
```

用 `isTag(token)` 判断标签，再读取 `name`、`attributes`、`text`、`raw` 和 `done`。正文中的行内标签还没闭合时，`done` 为 `false`。标签内容保留字面文字，代码示例里的标签仍是代码。默认 HTML 输出只转义并显示文字。应用使用链接前需要自行校验地址。

强调、删除线和链接文字中的完整标签视为一个整体。用 `isPendingTag(token)` 判断单独的半开标签文字，流式界面可以暂时隐藏它。尚未写完的闭标签只保留在 `raw` 中。如果所在块结束时标签仍未闭合，恢复普通行内语法。段落和列表项末尾允许一次换行，标题和表格行遇到换行即结束。Markdown 代码和注释保持原样，行内 HTML 的 `<code>` 允许识别标签。

在普通单行段落里，已闭合的标签可以复用原对象。继续写入标签正文时，可以直接追加文字。遇到新的块、含义未定的开标签或跨越切点的 Markdown 标记时，解析器会重新核对相关内容。引用和列表项会保留内部已完成的块，不限内容。多行段落也会保留已完成的部分，只处理末尾新到的标签或链接。以下情况仍会重读整个容器：引用行有缩进、含制表符或缺少 `>`，列表项的行含制表符或缩进不足，任务项有多行，前面的列表项含有任务或 `<a` 标签，多行段落里出现原始 HTML。表格当前行里的标签发生变化时，可以复用已经完成的行。

每个前缀的 token 和 `links` 都应与同配置的 `full.lexer(source)` 一致。HTML 用独立流的 `new Marked(stream.extension).parse(source)` 对照 `full.parse(source)`。宿主另装第三方扩展时仍走宿主解析器。

## 可选的行内规则

`createIncrementalLexer` 与 `createMarkdownExtension` 接收相同配置。三个选项可分别使用，也可以与 `tags` 组合。

```ts
const options = {
  cjkEmphasis: true,
  singleTilde: false,
  cjkUrlBoundary: true,
};
```

- `cjkEmphasis` 使用 `marked-cjk-friendly` 0.1.3 解析紧贴中日韩文字的强调和删除线。
- `singleTilde: false` 保留 `5~6，7~8` 的字面文字，双波浪线仍表示删除线。
- `cjkUrlBoundary` 让裸网址在全角标点前结束。显式链接和尖括号网址保留原始目标。

预处理可能改写已收到的内容时，每次调用 `stream.update(formattedSource)`。例如，空行后的占位符被代码块替换时，只要新内容仍能确定分界，就可以保留前面的块。分界不明确、正在恢复引用、已保留引用字典或旧原文含 CR 时会重读全文并重置计数。计时前先对照同配置的完整结果。

## 最坏情况与流式界面

每次写入后，令 N 等于当前完整原文把 CRLF 和 CR 归一化为 LF 后的 UTF-16 单元数。一次写入送入 Marked **块级入口** `Lexer.lex` 的总长度（`stats.lexUnits` 的增量）最多为 2N。一个候选后缀失败后，只保留一次最终回退。可运行 `npm run test:bound` 检查。

这条界限只计块级输入。表格规则探测、制表符展开、嵌套行内解析、生成完整 HTML、快照复制和渲染另有开销。即使块级输入只有 N，嵌套强调也能多次处理相同内容。连续追加可能反复读长段落，累计开销仍可能呈平方增长。一次外部复核中，反复拼接 `**a *b ` 形成的约 28 KB 输入让原版 Marked 单次解析耗时约 4.1 秒，这一数值取决于机器和输入。数千层嵌套引用也可能耗尽调用栈。

流式 UI 可以按帧合并新到的文本。对长消息或不可控输入，把解析放在 Worker 中，按需限制输入大小和嵌套深度。只展示最新结果，同时保留原始文本以便出错时回退。

## 实测效果

以下数字来自 [P7](https://github.com/himself65/deltadown/tree/d854db2ec79c30f193406b3b11f487429763cd85)。后续优化仍在复核，尚未重新计时。

[Node 对照实验](results/README.md)使用合成输入。每次追加都生成完整 HTML 并计算 UTF-8 字节数，取 12 轮配对加速比的中位数。倍数越高越快，低于 1 表示变慢。

| 完整 HTML 输出 | 相对[P1](https://github.com/himself65/deltadown/tree/bc84fdff0a9c0bed57b880753447e4c622f13448) | 相对原版 Marked |
| --- | ---: | ---: |
| 500 行表格 | 1.05× | 23.22× |
| 多语言密集富文本 | 1.00× | 12.85× |
| 长嵌套列表 | 0.82× | 10.36× |
| 长代码块 | 1.09× | 4.37× |
| 混合 GFM | 1.26× | 12.67× |
| 长纯文本 | 0.99× | 16.23× |
| 含嵌套列表的短回复 | 1.78× | 4.49× |

相同分块下，混合 GFM 生成完整 token 的速度是 VectoJS main 的 **1.99×**。六个独立进程的配对中位数为 1.75–2.15×。两者单次写入 p95 分别为 24.08 和 22.83 微秒。

按三种大小分块，在[19 份 README 回归样本](results/unseen.md)中，本版整条流的用时在 56/57 组可比测试中领先。在实现冻结后首次测试的 [14 份其他文档](results/other-docs.md)中为 39/42。可查看[相对上一版的退步](results/phase.md)、[复现方法](BENCHMARK.md#mixed-markdown)和[其他输出类型](results/grammars.md)。

## 正确性和边界

`stats.full` 记录对规范化全文调用块级解析器的次数。`stats.rebindings` 记录复用稳定前缀并重新检查早期引用的恢复次数。`stats.plainJobs` 和 `stats.spanJobs` 分别记录直接生成纯文字和简单格式 token 的行内任务数。即使 `full` 为零，仍要计入局部扫描、尾部解析和行内解析的成本。

不传配置时，每个前缀的目标都是与全量 `marked.lexer` 深度相等，包含 `links`。晚到的引用定义可能重写旧段落，复杂的 HTML 与分隔符组合也会限制复用。长表格通常受益较大，个别复杂段落可能更慢。浏览器的计时不包含布局和绘制。

[Lean 证明范围与假设](proofs/README.md) · [可复现的对比实验](BENCHMARK.md) · [维护说明](AGENTS.md) · [发版流程](RELEASING.md) · [MIT 许可](LICENSE)
