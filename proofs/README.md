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
| [Lookback.update、www、reference](Incremental/Lookback.lean) | 更新有限后缀等价于重新取后缀。回看三个单元足以发现新出现的 `www.`，一个单元足以发现新完成的 `]:` | URL 判断对 W 作 ASCII 大小写折叠，原文字段不含该模式。引用判断允许已有定义 |

以表格为例，已完成的行是 C，未写完的一行是 p，新块是 d。按最后一个换行拆分 p + d，得到新完成的行 D 和余下的 q。旧快照中 p 对应的临时行会被移除。新快照保留 C，再追加 D，最后仅在 q 非空时追加临时行。`scan_append` 证明这样拆行与扫描整个表体等价，`write_full` 把拆行结果提升到任意固定行解析函数，`stream_full` 再对追加次数归纳。

这些结论不证明 Marked 的正则能正确判断表格中断、任意行内嵌套、跨块引用回退、JS 对象身份或运行速度，也不等于对整个 TypeScript 实现完成形式化验证。

## Reproduce

Install [elan](https://github.com/leanprover/elan), then run from the repository root.

```sh
npm ci
npm run prove
npm run test:proofs
```

The [Lake build](lakefile.toml) treats warnings as errors. [Audit.lean](Audit.lean) checks transitive axiom dependencies of the listed theorems, permitting only `propext`, `Classical.choice` and `Quot.sound`. There are no external proof dependencies.

[Vectors.lean](Vectors.lean) executes the proved transitions over all 256 chunkings of three small bodies with additional empty writes. [The consumer check](../test/models.ts) inspects 2,432 prefixes in both a literal one-column table and an open fence. It checks model values, full token equality against Marked and fast-path counters at each step. This finite check cannot rule out a mismatch outside these inputs. CI runs it alongside the [broader differential tests](../test/).
