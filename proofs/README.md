# Correctness under streaming updates · 增量正确性

For every sequence of chunks and every prefix length, a streaming algorithm should agree with a fresh parse of the concatenation. The following are machine-checked statements about **specified transitions**. Marked and the TypeScript runtime are outside the Lean kernel. The executable comparison below tests the connection.

## 已证明的性质

设输入为 UTF-16 单元序列，分成任意多块。第 n 次追加后的目标是与把前 n 块拼起来重新解析得到相同结果。允许空块，也允许把 CRLF 和代理对切开。

| 模型和定理 | 保证 | 前提 |
| --- | --- | --- |
| [Normalize.every_prefix](Incremental/Normalize.lean) | 逐块处理 CR、LF、CRLF 后的文本等于一次性归一化的结果 | 任意 UTF-16 输入 |
| [Table.every_prefix、completed_prefix](Incremental/Table.lean) | 全量和增量的原文、行内容相同，已完成行保持为新结果的前缀 | 仍在同一张表中，表头、对齐、链接环境固定，每行独立解析 |
| [Stream.every_prefix](Incremental/Stream.lean) | 将上述两个步骤串起来，跨块换行处理后的表格缓存等于一次性处理的缓存 | 表头已规范化并以 LF 结尾，从表体开始追加 |
| [Fence.prefix_correct、run_correct](Incremental/Fence.lean) | 开放代码块的原文、显示文本和末尾 LF 状态与整块处理相同，遇到标记字符通知回退 | 已识别无缩进的开放围栏，输入已归一化，显示时只去掉最后一个 LF |
| [ListTail.write_correct、every_prefix](Incremental/List.lean) | 每次只重扫已保存的尾随空格和新块，所得状态与整段重扫一致。每个前缀都能恢复原文，输出的列表原文和可选空格 token 也一致 | 已进入列表末项的纯文本追加路径，允许的空白只有 U+0020 |
| [Paragraph.split_exact、close_correct、empty_delta、plain_correct](Incremental/Paragraph.lean) | 结束单行段落时，只重新解析待定的行内后缀和新增正文，保留已确定的片段。段落原文、行内结果、空行和后续块均与整段处理一致 | 输入已归一化，行内切点稳定，链接环境不变，空行之后可独立解析 |
| [Literal.screen_parts、early_reject、markup_correct](Incremental/Literal.lean) | 在按空行拆分前检查 13 个 ASCII 字符，提前拒绝不改变原有纯文本识别结果 | 原识别器接受的原文能由合法片段用两个 LF 拼回，每个片段的字符符合模型上界 |
| [Boundary.no_separator、stop、optimized_correct](Incremental/Boundary.lean) | 没有连续两个 LF 时跳过扫描，或下一个 token 到达或越过原文末尾时停止扫描，所得切点与扫描所有候选位置一致 | 对同一位置，列表、HTML 等其他约束保持一致。无需假定 token 的原文恰好覆盖输入 |
| [Render.write_correct、every_prefix](Incremental/Render.lean) | 任意一系列表格快照中，每次复用或回退后，HTML 都与逐行重绘一致。只有存在数据行时才输出 `<tbody>` | 同一个表头、渲染环境固定，行标识相同的行产生相同且非空的 HTML |
| [Render.escape_suffix、code_append](Incremental/Render.lean) | 只转义代码文本新增的后缀，拼接缓存后再处理末尾换行，与整段代码先处理换行再转义的结果一致 | 沿用 Fence 模型，按 UTF-16 单元独立转义。每个单元的输出非空，LF 保持原样，其他单元的输出均不以 LF 结尾 |
| [Lookback.update、www、reference](Incremental/Lookback.lean) | 更新有限后缀等价于重新取后缀。回看三个单元足以发现新出现的 `www.`，一个单元足以发现新完成的 `]:` | URL 判断对 W 作 ASCII 大小写折叠，原文字段不含该模式。引用判断允许已有定义 |

以表格为例，已完成的行是 C，未写完的一行是 p，新块是 d。按最后一个换行拆分 p + d，得到新完成的行 D 和余下的 q。旧快照中 p 对应的临时行会被移除。新快照保留 C，再追加 D，最后仅在 q 非空时追加临时行。`scan_append` 证明这样拆行与扫描整个表体等价，`write_full` 把拆行结果提升到任意固定行解析函数，`stream_full` 再对追加次数归纳。

渲染器把每张表最后一行留到本次输出时渲染。假设上一帧有 A、B、C 三行，缓存中已有 A、B。若这一帧缩短为 A、B，只核对行标识会让 B 同时出现在缓存和末行。模型要求行数不减少，且上次缓存的整段前缀仍匹配，才允许复用。[Render.lean](Incremental/Render.lean) 在构建时直接计算行数减少、前缀改变、追加和清空四个例子。

代码块的缓存保留转义后的文本，最后一步才补齐末尾 LF。空文本保持为空，已有一个或多个末尾 LF 时保留原样。构建时还检查了 `&` 转成 `&amp;` 后再追加的例子，后缀起点取转义前的长度。定理覆盖代码正文，语言标签和外层 HTML 由固定的渲染器处理。

列表模型按 UTF-16 单元区分空格和其他字符。末尾只有一个空格时，Marked 会在列表的 `raw` 中补一个 LF。两个及以上空格则单独输出为 `space`。缓存保留真实空格，下一次写入正文时把空格放回原处。构建时计算了这三种情况，含一次空写入。定理只覆盖这一段原文处理，不涉及列表识别、嵌套 token 的更新或重新解析兄弟项。

段落模型从新块的第一个 LF 开始检查分隔符。必须有两个连续的 LF，且下一单元存在并且不是空白。段落中出现 `<` 时回退。若没有新增正文，`empty_delta` 允许直接沿用上次的整个段落。纯文本段落没有已确定的行内片段，`plain_correct` 把整段视为待定后缀。

`Stable` 要求在所有允许的后缀追加下，切点两侧分别解析再拼接与一起解析等价。`close_correct` 从上次完整解析的 token 列表截取已确定部分，丢弃旧的临时后缀，再与新后缀的解析结果拼接。如何在 [inline.ts](../src/inline.ts) 中找到稳定切点、何时可以用单个文本 token 代替行内解析，仍由实际语法和差分测试检验。

纯文本预筛选模型允许所有非 ASCII 单元，只对 ASCII 字符集做排除检查。通过预筛选的输入仍须运行原有的逐段判断，例如排除 `www.`。边界扫描模型则把列表与 HTML 等约束保留为参数。若某个候选位置已不剩原文，后面的原文偏移量只会保持不变或增大，因此不会再出现有效切点。

这些结论不证明 Marked 的正则能正确判断表格中断、任意行内嵌套、跨块引用回退、JS 对象身份或运行速度，也不等于对整个 TypeScript 实现完成形式化验证。

## Reproduce

Install [elan](https://github.com/leanprover/elan), then run from the repository root.

```sh
npm ci
npm run prove
npm run test:proofs
```

The [Lake build](lakefile.toml) treats warnings as errors. [Audit.lean](Audit.lean) checks transitive axiom dependencies of the listed theorems, permitting only `propext`, `Classical.choice` and `Quot.sound`. There are no external proof dependencies.

[Vectors.lean](Vectors.lean) executes the normalization, table and fence transitions over all 256 chunkings of three small bodies with additional empty writes. [The consumer check](../test/models.ts) inspects 2,432 prefixes in both a literal one-column table and an open fence. It checks model values, full token equality against Marked and fast-path counters at each step. Another 128 chunkings of a tight list exercise 1,280 prefixes with one or more U+0020 spaces. The consumer checks the visible list raw, the optional spacer and the entire token graph while requiring just one block lex.

The paragraph comparison covers 224 prefixes of 64 streams. A small fixture lexer recognizes four fixed sequences of formatted spans followed by literal text. The final write closes the paragraph with LF LF or CRLF CRLF and starts a paragraph or a heading. The consumer checks spans and full token graphs, then verifies the previous snapshot, shared span references, separator, remaining source and upper bounds on lexer input. Literal and boundary examples run inside the Lean build. This finite check cannot rule out a mismatch outside these inputs. CI runs it alongside the [broader differential tests](../test/).

[渲染测试](../test/render.test.ts) 单独比较实际扩展与 Marked 的 HTML 输出。[Vectors.lean](Vectors.lean) 只检验词法分析阶段。
