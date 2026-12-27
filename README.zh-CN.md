# marked-incremental

给 LLM 对话、实时预览等逐段追加 Markdown 的界面用。每次只传新文字，取回当前**完整**的 Marked token 列表。已完成的块、表格行、列表项和部分行内格式可以复用，语法还可能变化的部分交回 Marked 解析。

## 复制给你的编程助手

```text
请按 https://github.com/himself65/marked-incremental 的 README 安装并接入 marked-incremental，加速项目里的 Marked 流式解析，逐块验证输出一致并报告优化前后耗时。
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
import { createIncrementalLexer } from 'marked-incremental';

const stream = createIncrementalLexer();
stream.write('今天的**观');
const tokens = stream.write('察**记录');
```

一条消息对应一个实例。只拿到完整字符串时用 `stream.update(source)`，替换或截短会重置缓存。`end()` 读取最新快照，`reset()` 清空状态。把快照当作只读对象，旧快照会共享部分行和子节点。同一行里，文本和对齐方式都相同的格式化单元格可能共享同一个对象。界面里请用行、列位置区分单元格。

如果解析抛出异常，当前块已计入原文。直接发送下一块、调用 `write('')` 或用 `update` 再传一次完整原文即可重试。用 `write` 重发失败的块会造成重复。追加失败后，`end()` 仍可读取上次成功的快照。替换原文会先重置，替换失败后快照为空。过深的嵌套可能持续报错，直到后续输入改变语法。

已经在用 `Marked.parse` 的项目可以[直接接入 hook](README.md#pick-one-integration)。它接收完整前缀，`lexer()` 不触发该 hook。默认渲染器会复用稳定的块、表格行、列表项、行内片段和已转义的代码，每次返回完整 HTML。渲染用户输入前仍须清理 HTML。

## 实测效果

[Node 对照实验](results/README.md)使用合成输入。每次追加都生成完整 HTML 并计算 UTF-8 字节数，取 12 轮配对加速比的中位数。倍数越高越快，低于 1 表示变慢。

| 完整 HTML 输出 | 相对[P1](https://github.com/himself65/marked-incremental/tree/bc84fdff0a9c0bed57b880753447e4c622f13448) | 相对原版 Marked |
| --- | ---: | ---: |
| 500 行表格 | 1.03× | 22.59× |
| 多语言密集富文本 | 1.03× | 12.26× |
| 长嵌套列表 | 0.83× | 9.84× |
| 长代码块 | 1.08× | 4.33× |
| 混合 GFM | 1.44× | 13.43× |
| 长纯文本 | 1.00× | 16.08× |
| 含嵌套列表的短回复 | 1.28× | 3.22× |

混合 GFM 每次输出完整 token，相对 P1 为 1.85×，相对固定版本的 VectoJS main 为 2.11×。六个进程复测时，相对 VectoJS 的配对中位数范围为 1.96–2.27×。相对 P5 的两组隔离测试分别为 1.14× 和 1.02×。[逐项比较与回退](results/phase.md)列出了未领先的场景。详见[分块、代码围栏和隔离实验](BENCHMARK.md#mixed-markdown)及[同等输出对照](results/cross-project.md)。 [额外的 19 份 README](results/unseen.md) 按三种分块回放，整条流用时在 48/57 组可比测试中领先 VectoJS。`yaml` 和 `csstype` 三种分块均落后。[保留内存和引用恢复](results/retained.md)单独测量。

## 正确性和边界

`stats.full` 记录对规范化全文调用块级解析器的次数。`stats.rebindings` 记录复用稳定前缀并重新检查早期引用的恢复次数。`stats.plainJobs` 和 `stats.spanJobs` 分别记录直接生成纯文字和简单格式 token 的行内任务数。即使 `full` 为零，仍要计入局部扫描、尾部解析和行内解析的成本。

对每个前缀，目标都是与全量 `marked.lexer` 深度相等，包含 `links`。晚到的引用定义可能重写旧段落，复杂的 HTML 与分隔符组合也会限制复用。长表格通常受益较大，个别复杂段落可能更慢。浏览器的计时不包含布局和绘制。

[Lean 证明范围与假设](proofs/README.md) · [可复现的对比实验](BENCHMARK.md) · [维护说明](AGENTS.md) · [发版流程](RELEASING.md) · [MIT 许可](LICENSE)
