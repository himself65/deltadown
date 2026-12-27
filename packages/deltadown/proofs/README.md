# Correctness under streaming updates · 增量正确性

For every sequence of chunks and every prefix length, a streaming algorithm should agree with a fresh parse of the concatenation. The following are machine-checked statements about **specified transitions**. Marked and the TypeScript runtime are outside the Lean kernel. The executable comparison below tests the connection.

## 已证明的性质

设输入为 UTF-16 单元序列，分成任意多块。第 n 次追加后的目标是与把前 n 块拼起来重新解析得到相同结果。允许空块，也允许把 CRLF 和代理对切开。

| 模型和定理 | 保证 | 前提 |
| --- | --- | --- |
| [Affected.changed_iff、skip_correct、forest_correct、table_correct](Incremental/Affected.lean) | 比较两份字典，包括新增、移除、目标与标题变化。与变化无关的行内输入保持原结果，表格按表头、行和单元格复用 | 切点稳定，实际读取的键都在保守估计内，行内结果只依赖其读取的键。锚点跨任务时回退，反斜杠或非 ASCII 内容携带方括号时重算 |
| [Continuation.scan_append、scan_clear、line_starts、write_correct、plain_stable、inline_correct、close_correct、close_inline_correct](Incremental/Continuation.lean) | 在字母开头的续行前保留末尾 LF，证明续写、精确空行和行内后缀拼接 | 假设初始段落与行内切点稳定，行首缩进只属于原文，由调用方先去掉。字母与空白谓词参数化，分隔线和 HTML 交回块解析器 |
| [HtmlGap.pending_correct、scan_append、scan_correct、trim_safe、window_correct、write_correct、every_prefix、first_line_fixed](Incremental/HtmlGap.lean) | 证明跨写入的空行扫描、末尾 LF 状态及首次空行之前每个前缀的 raw 与 text | 第 6 类标签未消耗 LF，或第 7 类标签已在首行闭合并遇到 LF。证明追加保持首行，标签分类由 Marked 判定 |
| [MarkerPrefix.absent_safe、closed_safe、normalized_offset、split_offset、detect_new](Incremental/MarkerPrefix.lean) | 在归一化 UTF-16 坐标上排除没有起点或已被前缀中右括号关闭的标签，证明拆开的标记仍可检测 | 稳定 token 的 raw 与活跃尾部拼成全文，之前未解决的定义标题仍需恢复，容器保留方括号与转义，真实定义需有可能成立的目标 |
| [Adopt.partition、no_pending、fresh_label、no_markers、inherited_exact、first_wins](Incremental/Adopt.lean) | 新定义与前一块在同一次写入到达时，保留前缀分区与已有字典。没有新标记的区域不能引入绑定，重复定义保留首次绑定 | 切点已由块解析器确认，新增定义及未决标题必须有标记。下次写入仍需重新绑定或全量回退 |
| [ProseBreak.raw_correct、replace_last、write_correct](Incremental/ProseBreak.lean) | 证明纯文字后缀复原、仅重算最后的文字 token 和末尾 LF 投影，已完成的硬换行可复用 | 续行以字母开头，只允许普通文字和 ASCII 空格，URL、转义和新标记仍用保留的后缀重新解析 |
| [DefinitionRun.partition、no_title、first_wins、suffix_links](Incremental/DefinitionRun.lean) | 下一行出现新标签时，保留连续定义的原文与第一条绑定，证明重新组合的字典与完整后缀一致 | 假设 Marked 给出的定义、归一化标签和目标有效，受保护的定义只能因新的标题改变，切分保持后缀解析不变 |
| [ReadBudget.write_bound、stream_bound](Incremental/ReadBudget.lean) | 每次写入的块解析输入最多为两个规范化前缀长度，整条流按各次前缀长度累加 | 分派最多一次试探和一次最终解析，子解析替代父调用，表头与活跃行不重叠。行内、规则探测及 CPU 成本不在模型内 |
| [QuoteLines.scan_append、projection、write_correct](Incremental/QuoteLines.lean) | 任意分块剥离显式引用标记与至多一个空格，暂存末尾换行。子流即使重判旧 token，组合结果仍与完整投影一致 | 只接纳逐行从首列开始的引用，不含制表符或 Unicode 行分隔符，内层引用由子流读取。假设子流追加等价，可能的链接定义已由外层处理 |
| [ItemBody.restore、visible_delta、strip_indent、short_line、project_append、write_correct、every_prefix、snapshot_fields、fence_correct、suffix_correct](Incremental/ItemBody.lean) | 证明续行缩进投影、尾空白复原、列表与末项快照、未闭合围栏增量以及松散列表末段拼接 | 列表前缀与内容列已确认，空行以外的续行有足够空格。假设子流读取去缩进后的正文时追加等价，并使用非顶层语法，松散列表再统一转换。排除制表符和跨项行内状态 |
| [Adjacent.opener_append、different、partition](Incremental/Adjacent.lean) | 证明后继列表的缩进、类别与首个正文字符不因追加改变，两种换行归属给出一致切点 | 前列表始于已确认切点，Marked 已识别两个独立顶层列表，有序与无序不同。引用与 HTML 状态需单独处理 |
| [Settles.includes_cjk、observe_stable、email_barrier、append_correct](Incremental/Cjk.lean) | 完整字符的见证在追加后保留，切点两侧不同时属于邮箱字符集 | 需要独立的行内片段、稳定的分隔符和可从此处重新解析的后缀。裸网址单独处理 |
| [Cjk.partition、ascii_barrier、append_correct、advance_correct](Incremental/Cjk.lean) | 证明已闭合行内片段与后续中日韩文字分区及推进，指定字符不能跨接 ASCII 模式 | 只在已确认可独立复用的强调、删除线、代码之后切分。网址路径本身能包含中文，仍由 Marked 判断旧片段稳定性 |
| [LogMarker.possible_ok、reject_append、no_definition、bounded_no_definition](Incremental/LogMarker.lean) | 在同一行向后最多查看 128 个 UTF-16 单元。普通目标、空格和字母组合可永久排除这一处定义 | 假设冒号后的本行内容不因容器处理而变化。其他标记、旧绑定撤销和多行标题仍交给恢复流程 |
| [Shortcut.parse_sound、direct_correct、raw_correct、rebind_correct、same_link、compose](Incremental/Shortcut.lean) | 证明简单引用开关、原文复原与连续重绑定。标题由缺失变为空字符串时，投影不变并保留对象 | 仅处理段首 ASCII 标签与无标记的文字后缀。标签归一化、单一行内任务和上下文独立性由输入条件与 Marked 确保 |
| [Interrupt.item_visible、table_lines、accept_iff、accept_append、resume_correct](Incremental/Interrupt.lean) | 确认中断前缀在追加后仍成立，复用原块并重读后缀。段落之后的标题要等整行结束，因为行分隔符会让它变回正文 | 原始顶层分界、表格和上下文由 Marked 识别，已完成的中断标记阻止前块继续增长 |
| [Tilde.scan_append、marker_guard、step_exact、write_correct](Incremental/Tilde.lean) | 追加后重现完整扫描结果，保留可能闭合的原始文字 | 受限 ASCII 串在 Marked 中为单个文字段落，遇到可能闭合的波浪线、URL 或其它语法时回退 |
| [TextHead.advance_source、advance_twice、pending_length、resume_text、replay_source、resume_correct](Incremental/TextHead.lean) | 切点推进不丢原文，合并相邻文字时保留第一个 token 的 escaped 字段 | 词首可以独立重读，前段不受迟到的实体、分隔符、链接或换行影响。具体准入规则在 TypeScript 中对照验证 |
| [InlineReplay.window、last_correct、append_correct、replay_correct、coalesce_correct](Incremental/InlineReplay.lean) | 直接检查相邻两个 UTF-16 单元与先切片后检查得到相同的最后一个词首。复制一次稳定前缀后逐个追加，保证顺序、合并文字的 escaped 字段和实体冲突时的回退 | 规则只读两个单元，调用方每次设置正则位置，后缀是连续的 token 数组。未完成的标签视为独立节点，切点稳定性和行内解析由其他路径负责 |
| [Tag.project_iff、partition、held_prefix、longest、push_exact、closed_stable、finish](Incremental/Tag.lean) | 属性投影与原文重组，暂存闭合符号的最长未完成后缀，仅重读该后缀和增量，完整闭合后首次匹配稳定 | 已知固定开标签、已解析属性和字面闭合符号。独立行、代码范围与跨块语法由调用方负责 |
| [Dialect.reject_iff、discard_cut、append_keeps、resume_all、resolve_correct](Incremental/Dialect.lean) | 中日韩语法下，已确认的正文含下划线，或切点分开变体选择符与它前面的标点时，不建立行内切点，完整重读当前块。其余切点不受后续写入影响 | 假设分块与游标分类正确，接纳的续写符合当前语法。已完成的标签和链接视为整体，内部的下划线不计入正文。未对第三方插件或正则作完整证明 |
| [TagPipes.source_exact、inside_pipe、outside_pipe、scan_mask、restore_exact、cells_correct](Incremental/TagPipes.lean) | 证明标签内的竖线保留，外部竖线保持 GFM 分列与转义行为，解码后还原单元格 | 已知标签区间、单字符占位及还原位置。JS 对标签范围的识别、表格成立条件与多字符占位由测试覆盖 |
| [TagMask.restore_exact、nested](Incremental/TagMask.lean) | 证明在嵌套行内树中恢复字面标签和所有外层的原文、正文与子节点 | 假定替换标记新鲜、互不跨界，并由 Marked 识别为原子。行内语法、链接目标及标题仍由 JS 处理 |
| [FlatTags.direct_raw、projection_exact](Incremental/FlatTags.lean) | 单行普通文字与声明标签直接组成的序列保留完整原文，和原来的占位、解析、还原过程一致，包括相邻标签与未完成的标签 | 输入已按标签分段，标记新鲜且不会跨边界产生冲突，Marked 将占位符识别为独立的 HTML 叶子。JS 负责空队列、HTML 状态、单行与纯文字判断 |
| [TagCursor.source_exact、push_exact、every_prefix、open_step、stable_prefix、begin_exact](Incremental/TagCursor.lean) | 证明单行中已确认的标签序列保持稳定，正文只需检查闭合前缀和新输入，下一标签接手时原文可重组 | 已识别稳定的标签与所在段落，未决行内语法不会越过切点。JS 验证 token 引用和词法调用次数 |
| [TagEdit.first_close、same_layout、replace_correct、raw_correct、every_prefix、render_correct](Incremental/TagEdit.lean) | 对段末已闭合标签连续替换正文。若正文不含 `<`，首次闭合位置就在正文之后，占位后的输入不变。从原始 UTF-16 输入截取的段落和标签与全量模型一致。仅缓存标签前的行内节点并重新渲染末尾标签，结果与完整渲染一致 | 调用方确认顶层单行段落、稳定的块与行内上下文、固定的开闭标签和属性、无冲突且独占末尾 HTML 节点的占位符。假设各节点独立渲染。JS 负责守卫判断、引用环境、缓存键、对象复用及历史快照检查 |
| [Anchor.traversal_correct、final_reset、unchanged、rebind_safe、neutral_prefix、resume_correct、preserves_cut](Incremental/Anchor.lean) | 计算可见行内任务的最终链接状态。链接和图片的标签退出时恢复外部状态。存在锚点和引用的块在字典改变时回退 | 任务顺序与标签状态可信。遇到可能隐藏旧任务的引用块保守处理。块输入稳定，不含 `[` 的行内投影不依赖引用字典 |
| [LabelEnd.ends_complete、range_safe、detect_new](Incremental/LabelEnd.lean) | 检查最近的方括号和起点所在行的前缀，可以排除不会形成定义的 `]:`，含两次写入之间切开的标记 | 原文按 UTF-16 归一化，切点有效，容器只剥离允许的前缀，保留标签的括号和转义 |
| [BlockCuts.no_extension、fixed_line、resume_correct](Incremental/BlockCuts.lean) | 空行后看最多 12 个单元，若已不可能接续列表，追加也不会使其成为可接续的起点。ATX 标题或分隔线行已结束且后面已有非空白字符时可以切开 | 按 Marked 的项目符号和缩进规则，顶层块原文和行分类稳定，锚点与引用不跨过该边界 |
| [MarkerOwnership.claimed_length、all_owned、after_opener、resume_safe、tail_safe、sibling_safe、sibling_links](Incremental/MarkerOwnership.lean) | 嵌套列表中的围栏正文可以覆盖所有 `]:`。若每处标记都有局部起点，则旧标签无法跨过切点。引用恢复时通过双重边界与空字典检查可保留先前条目 | 去缩进后的位置必须来自原文且不重复，围栏正文不产生定义，已排除跨界标题，引用来源符合模型中的 `origin` 假设 |
| [ItemTail.write_correct、every_prefix、snapshot_fields](Incremental/ItemTail.lean) | 单行富文本列表项在追加时保留已确认的行内前缀、已完成的兄弟项和松紧模式。暂存的行尾空格和可见原文都与整项重读相同 | 已确认列表项和行内切点，输入不含换行或新 HTML 标签，只允许 ASCII 空格，中性链接环境且没有任务框 |
| [ItemReopen.reopen_correct、every_prefix、handoff](Incremental/ItemReopen.lean) | 首个行内标记尚未稳定时，每次仅重读末项正文。暂存行尾空格，确认切点后可转交给常规增量路径 | 假定外层列表和同级项不变，行内解析满足 Rich.LocalLaw，交接后的切点满足 ItemTail.ValidSteps。JS 判断任务框、缩进、换行、继承引用及空格显示形态 |
| [TightSibling.partition、source_exact、splice、push_correct、every_prefix、prefixed_correct](Incremental/TightSibling.lean) | 单次写入可先补完旧项正文，再以一个 LF 引入同级项。证明旧项原文包含 LF，行内正文不含 LF，拼接后的列表及尾随空格在每个接纳的前缀上与逐项重算一致 | 调用方确认无缩进的顶层紧凑列表、相同无序标记、单行普通正文、独立的下一项及中性上下文。允许已确认前缀中有闭合链接，当前列表和增量不得含左方括号。补写需满足 ItemTail 的稳定切点条件。上一行仍有尾随空格时交回块解析器 |
| [Siblings.clear_context、rewind_correct、same_mode、retained_loose、promote_correct、resume_correct、bare_correct、pause_correct](Incremental/Siblings.lean) | 逆推兄弟项的起点，拼合时保留原始起始序号、原文和列表松紧状态。停在末项单个项目符号后时将其纳入重读，停在 LF 后时仅把换行计入前项一次。旧项之间已确认的空行可使新项的直接文本转为段落 | 兄弟项边界和原文分割稳定，空行的归属不变，已排除任务框与未闭合锚点的影响。中性引用环境，直接子项的转换满足 `PromotionLaw` |
| [Rewind.no_opener、shared、bracket、resume_correct、failed_edit](Incremental/Rewind.lean) | 检查空行后的新首字或保持原有行前缀。证明分界前原文不变，重建最早左方括号的位置，替换失败后从完整新输入恢复 | Marked 已确定旧分界，重新解析含相同证据的后缀能保留分界和引用上下文。实际词法规则由差分对照检验 |
| [ListEdit.shared、resume_correct、failed_edit](Incremental/ListEdit.lean) | 编辑首个列表项时，检查空行之前的完整前缀、列表标记、可选的双星号和首个字母或数字。证明两侧保留相同开头，重读后缀与失败重试均使用完整的新输入 | 调用方已确认旧列表起点，先前的正文不含 CR，且无继承定义或待恢复的引用。Unicode 分类和足以保留切点的语法条件由调用方提供 |
| [Retry.failed_write、retry_correct、repeated_update、replacement、every_prefix](Incremental/Retry.lean) | 接受原文后解析失败，下一次写入从完整原文恢复。空写入和重复输入也会重试，以丢弃缓存的完整重读为替换输入的参考语义 | 异常发生在接收输入后。完整解析是参考函数，普通成功更新以增量拼接正确为前提 |
| [CodeLabels.step_inv、no_crossing、local_markers、copy_units](Incremental/CodeLabels.lean) | 每个 `]:` 都有块内未转义的左括号时，较早开始的标签不能在这些位置闭合。补一个单元再删除它不改变 UTF-16 序列 | 已确认稳定代码块和未转义起点，调用方排除未闭合的定义标题。字符串复制和堆内存由运行时决定 |
| [Normalize.every_prefix](Incremental/Normalize.lean) | 逐块处理 CR、LF、CRLF 后的文本等于一次性归一化的结果 | 任意 UTF-16 输入 |
| [Table.every_prefix、completed_prefix](Incremental/Table.lean) | 全量和增量的原文、行内容相同，已完成行保持为新结果的前缀 | 仍在同一张表中，表头、对齐、链接环境固定，每行独立解析 |
| [TableExit.split_exact、close_correct、source_exact、rows_exact、prefixed_correct](Incremental/TableExit.lean) | 最后一行、空行和下一块同次到达时，保留已完成行，仅更新最后一行，两次 LF 都归空白 token。拼回原文与重读表格的结果一致 | 顶层独立表格，待定行以竖线开头，无跨行状态、继承定义、HTML 或特殊换行。允许已确认前缀中有闭合链接，当前表格和增量不得含左方括号。假设该行不会中断表格，两个 LF 后以非空白开始的后缀可以独立解析 |
| [Pipes.no_interruption、run_correct、counted_correct](Incremental/Pipes.lean) | 每条非空行通过行首和分隔符检查时，整段可继续。按反斜杠个数的奇偶性区分字面竖线和列分隔符，与逐对处理整个原始行一致 | 已归一化，表格正在延续。竖线开头且无 HTML 或特殊换行的单行不会中断表格，这条 Marked 语法规则是前提 |
| [Cells.partition、width_exact、cache_correct、reuse_correct、row_correct、every_prefix](Incremental/Cells.lean) | 只读取表头宽度内的字段，与先完整拆行再截断、补空列得到的值相同。可以重用同列临时单元格和跨行缓存 | 竖线转义已分类，去掉至多一个首列空字段。列对齐和文本共同决定结果，链接和行内状态固定，缓存有效 |
| [Stream.every_prefix](Incremental/Stream.lean) | 将上述两个步骤串起来，跨块换行处理后的表格缓存等于一次性处理的缓存 | 表头已规范化并以 LF 结尾，从表体开始追加 |
| [Fence.scan_append、scan_correct、scan_guard](Incremental/Fence.lean) | 逐块扫描与整段扫描结果相同。只保留末尾连续标记数，就能检出新块内部和横跨分块处的完整标记串 | 已知开头围栏的标记字符和长度，输入已归一化，旧计数小于围栏长度 |
| [Fence.prefix_correct、run_correct、run_resumed](Incremental/Fence.lean) | 出现新的完整标记串时停止按开放正文追加。其余前缀的原文、显示文本、末尾 LF 和标记计数与整块处理相同 | 已识别无缩进的开放围栏，显示时只去掉正文末尾一个 LF，它前面是空行时则全部保留。重新进入增量路径时允许旧正文中已有足长标记串 |
| [Fence.direct_open_correct、line_start_correct、exact_close_correct](Incremental/Fence.lean) | 直接构造开放代码块与逐步读入正文的结果一致。闭合时，缓存足以判断行首，代码文本与整段处理一致，代码原文、两个 LF 和后续内容恰好拼回输入 | 已识别顶层无缩进的开头行，旧正文保持开放。精确闭合标记独占一行，其后是空行和非空白单元。没有待恢复的引用 |
| [Closing.candidate_correct、pending_alignment、resume_correct、stable_splice、recovery](Incremental/Closing.lean) | 暂时显示精确闭合行，保留零至两个 LF 的归属。若下一块改变闭合含义，恢复完整待解析文本。若空行已确定，可接入独立后缀 | 已知开放围栏和本次第一个完整标记串，排除跨块延长标记。调用方须识别引用恢复和后缀可独立解析的条件 |
| [Fence.bracket_append、bracket_guard、continued_guard、no_label_start](Incremental/Fence.lean) | 逐块维护首个 `[` 的位置。它不存在或位于围栏起点及之后，等价于围栏之前没有 `[`，因此引用标签无法从更早的位置开始 | 位置以归一化后的 UTF-16 单元计。只有已确认仍在同一围栏内时，才可据此跳过 `]:` 引发的全局回退 |
| [Fence.closed_label_guard](Incremental/Fence.lean) | 即使先前出现过链接，只要某个 `]` 的前一单元存在且不是反斜杠，并且其后直到围栏起点没有 `[`，就没有引用标签能跨过该边界 | 每个反斜杠转义下一单元。还须由实现排除更早的未闭合定义标题，并确认围栏仍开放 |
| [Tasks.parse_correct、partition、reuse_prefix、delegated_suffix、every_prefix](Incremental/Tasks.lean) | 每个已确定的列表前缀都能还原复选框状态、各项原文及分隔符。从旧列表最后一项开始重新解析，前面的条目可以复用。列表、空行和剩余部分按顺序拼回输入 | 调用方已识别边界与结尾，行首项目符号相同，每个任务只有一行符合条件的纯文本。松散和嵌套情形的附加前提见下两行 |
| [Loose.partition、reuse_prefix、reclassify、every_update](Incremental/Loose.lean) | 列表第一次在兄弟项之间出现空行时，把前面的复选框和文本移入段落。模式未变时可以保留已完成的条目，原文和分隔符保持一致 | 单行纯文本任务使用同一种项目符号，分隔符是一个或两个 LF。调用方已区分末尾空行和项间空行 |
| [Nested.partition、reuse_prefix、guarded_splice、reverse_queue](Incremental/Nested.lean) | 保留父项前缀并拼接重新解析的后缀，与重新组合整段结果一致。按逆序分配复选框时，不会取走前缀中的任务 | 前后都是紧凑列表。每个父项只有一个相应的行内任务，子项没有复选框。后缀独立并且切点有效 |
| [Phrases.partition、guarded、body_owned、resolve_correct](Incremental/Phrases.lean) | 中文等文字紧邻简单行内格式时，识别成功的片段完整覆盖原文，正文和定界符可还原。满足局部条件时，识别或回退的结果与参考解析一致 | 模型使用有限的字符和标点集合。Marked 的分隔规则满足下文的 `LocalLaw` 仍是前提 |
| [ListTail.write_correct、every_prefix、heading_prefix](Incremental/List.lean) | 每次只重扫已保存的尾随空格和新块，所得状态与整段重扫一致。每个前缀都能恢复原文，输出的列表原文和可选空格 token 也一致 | 已进入列表末项或 ATX 标题的纯文本追加路径，允许的空白只有 U+0020 |
| [Label.partition、direct_correct、append_correct、stable、close_correct](Incremental/Label.lean) | 单行开头的加粗标签和以空格开始的后缀无遗漏地拼回原文。追加时只处理后缀，并可复用段落完成时的拼接证明 | 无继承的定义或行内状态，外层是普通段落。词的 Unicode 分类、空格边界使加粗标签稳定、后缀可独立解析均是前提 |
| [Paragraph.split_exact、close_correct、empty_delta、plain_correct](Incremental/Paragraph.lean) | 结束单行段落时，只重新解析待定的行内后缀和新增正文，保留已确定的片段。段落原文、行内结果、空行和后续块均与整段处理一致 | 输入已归一化，行内切点稳定，链接环境不变，空行之后可独立解析 |
| [Rebind.raw_order、rebind_correct、update_correct](Incremental/Rebind.lean) | 引用字典变化后，只重算含 `[` 的行内输入，结果与全部重算相同。原文、嵌套结构和顺序保持不变。拼接重新解析的尾部后仍得到全量结果 | 前缀的块结构和行内输入稳定，旧缓存与旧字典一致。每个节点的行内结果只依赖自身输入和字典，且没有 `[` 时与字典无关 |
| [Rich.exact_raw、Simple.partition、append](Incremental/Rich.lean) | 成功的扫描恰好把输入拆成非空片段。在稳定边界后追加时，后缀成功则拼接结果，失败则整次扫描失败 | 原文覆盖不依赖语法假设。拼接要求追加后前半段每一步的识别决定保持不变 |
| [Rich.resolve_correct、pending_correct](Incremental/Rich.lean) | 成功扫描或回退都得到参考解析结果。只对待定部分这么做时，仍可保留之前已确定的片段 | 每个已接受的片段满足下文的局部语法条件。复用旧片段还需要段落的稳定切点 |
| [Rich.Queue.run_correct、run_resolve_correct](Incremental/Rich.lean) | 对任意初始状态和行内任务队列，逐项加速后的各项输出与最终状态均与逐项交给 Marked 一致 | 满足下文的 `OneJob` 条件。委托的任务沿用参考解析器的输出和状态转换 |
| [LinkRun.nested、partition、splice、reuse_prefix、frame_correct](Incremental/LinkRun.lean) | 连续链接、图片及嵌套图片保留原文、标签和各自的目标。复用到最后一个完整链接，把分隔符与未完成尾部一起解析，结果与重新组装一致 | 已识别独立段落和完整链接，分隔符为单个空格、换行或两侧有空格的竖线。全量解析满足局部识别条件，无外部引用 |
| [Lines.partition、terminal、gap](Incremental/Lines.lean) | 单行块和分隔符的原文完整还原输入，块内容等于对各非空行分别解析。结尾单个 LF 只进入外层原文，两个 LF 形成独立的空白 token | 输入已归一化，块之间恰好由两个 LF 分隔。哪些行可接受、行内如何解析由参数指定 |
| [Literal.screen_parts、early_reject、markup_correct](Incremental/Literal.lean) | 在按空行拆分前检查 13 个 ASCII 字符，提前拒绝不改变原有纯文本识别结果 | 原识别器接受的原文能由合法片段用两个 LF 拼回，每个片段的字符符合模型上界 |
| [Checkpoint.no_anchor、neutral_jobs、indented_label](Incremental/Checkpoint.lean) | 原文没有大小写两种 `<a` 前缀时，行内任务从中性链接状态出发，最终仍是中性状态。定义后缩进的 `[` 不能因后续追加变成标题开头 | 打开锚点要求连续的 `<a ` 或 `<A `。每个任务开始时重置原始 HTML 状态。定义标题在缩进后只能以单引号、双引号或左括号起始 |
| [Boundary.no_separator、stop、optimized_correct](Incremental/Boundary.lean) | 仅考虑空行切点时，没有连续两个 LF 可以跳过空行扫描，或下一个 token 到达或越过原文末尾时停止扫描，所得切点与扫描所有候选位置一致 | 对同一位置，列表、HTML 等其他约束保持一致。无需假定 token 的原文恰好覆盖输入 |
| [Render.write_correct、every_prefix](Incremental/Render.lean) | 任意一系列表格快照中，每次复用或回退后，HTML 都与逐行重绘一致。只有存在数据行时才输出 `<tbody>` | 同一个表头、渲染环境固定，行标识相同的行产生相同且非空的 HTML |
| [Render.escape_suffix、code_append](Incremental/Render.lean) | 只转义代码文本新增的后缀，拼接缓存后再处理末尾换行，与整段代码先处理换行再转义的结果一致 | 沿用 Fence 模型，按 UTF-16 单元独立转义。每个单元的输出非空，LF 保持原样，其他单元的输出均不以 LF 结尾 |
| [Lookback.update、www、reference](Incremental/Lookback.lean) | 更新有限后缀等价于重新取后缀。回看三个单元足以发现新出现的 `www.`，一个单元足以发现新完成的 `]:` | URL 判断对 W 作 ASCII 大小写折叠，原文字段不含该模式。引用判断允许已有定义 |

以表格为例，已完成的行是 C，未写完的一行是 p，新块是 d。按最后一个换行拆分 p + d，得到新完成的行 D 和余下的 q。旧快照中 p 对应的临时行会被移除。新快照保留 C，再追加 D，最后仅在 q 非空时追加临时行。`scan_append` 证明这样拆行与扫描整个表体等价，`write_full` 把拆行结果提升到任意固定行解析函数，`stream_full` 再对追加次数归纳。

渲染器把每张表最后一行留到本次输出时渲染。假设上一帧有 A、B、C 三行，缓存中已有 A、B。若这一帧缩短为 A、B，只核对行标识会让 B 同时出现在缓存和末行。模型要求行数不减少，且上次缓存的整段前缀仍匹配，才允许复用。[Render.lean](Incremental/Render.lean) 在构建时直接计算行数减少、前缀改变、追加和清空四个例子。

围栏长度为 w 时，若旧正文末尾有 k 个连续标记，新增正文中出现连续 w 个标记，或开头有至少 w − k 个标记，都会停止按开放正文追加。若整个新块都是标记，末尾计数累加，否则取新块自己的连续后缀长度。行中出现足长的标记串也会回退。

无缩进的开头行必须有 LF，信息串不能包含反斜杠或反引号。若正文尚未出现完整标记串，可直接构造开放块。只要旧正文末尾没有标记，或新块首字符与标记不同，就不会跨块补成完整标记串。此时新块中的第一个完整标记串可以成为精确闭合行。若闭合行从新块开头开始，旧正文可能为空，此时行首来自开头行的 LF。若闭合前还有新增正文，先还原旧正文末尾暂时隐藏的 LF，最后只去掉新增正文末尾的一个 LF。其他闭合形式交给 Marked。开头行定位、语言标签处理、引用恢复与后续块的独立性仍由实现检查。

代码块的缓存保留转义后的文本，最后一步才补齐末尾 LF。空文本保持为空，已有一个或多个末尾 LF 时保留原样。构建时还检查了 `&` 转成 `&amp;` 后再追加的例子，后缀起点取转义前的长度。定理覆盖代码正文，语言标签和外层 HTML 由固定的渲染器处理。

列表模型按 UTF-16 单元区分空格和其他字符。末尾只有一个空格时，Marked 18.4.4 在列表的 `raw` 中保留该空格，末项的 `raw` 和 `text` 均不含该空格。两个及以上空格则单独输出为 `space`。缓存保留真实空格，下一次写入正文时把空格放回原处。构建时计算了这三种情况，含一次空写入。定理只覆盖这一段原文处理，不涉及列表识别、嵌套 token 的更新或重新解析兄弟项。

单个纯文本子节点的 ATX 标题复用同一份尾随空格状态。`heading_prefix` 证明每个前缀的外层原文保留标题标记和所有尾随空格，标题文字与子节点原文只去掉正文末尾的 U+0020。

段落模型从新块的第一个 LF 开始检查分隔符。必须有两个连续的 LF，且下一单元存在并且不是空白。段落中出现 `<` 时回退。若没有新增正文，`empty_delta` 允许直接沿用上次的整个段落。纯文本段落没有已确定的行内片段，`plain_correct` 把整段视为待定后缀。

`Stable` 要求在所有允许的后缀追加下，切点两侧分别解析再拼接与一起解析等价。`close_correct` 从上次完整解析的 token 列表截取已确定部分，丢弃旧的临时后缀，再与新后缀的解析结果拼接。如何在 [inline.ts](../src/inline.ts) 中找到稳定切点、何时可以用单个文本 token 代替行内解析，仍由实际语法和差分测试检验。

引用模型将块组织为有序树。字典相同就沿用旧结果。字典改变时，即便父节点本身没有行内文字，也要检查子节点。例如引用块中的段落可能包含 `[A]`。模型比较解析后的值，稳定切点、全局词法状态和 JS 对象身份由实现测试检验。[实现](../src/references.ts) 可跳过原文中不含 `[` 的整棵子树。这还要求后代的行内输入不会凭空引入 `[`。如何提取新字典、判断定义能否跨过旧切点、识别需要全量回退的节点，都在本模型之外。

行内扫描模型每次核对候选片段的原文，只有非空而且匹配剩余输入的开头才允许前进。例如扫描 `Read **one**` 后追加 ` and *two*`，前半段的识别决定仍有效。若后缀变成 ` and *two`，小语法拒绝整次扫描，调用方可把完整的待定部分交给参考解析器。普通文本末尾再追加文字可能合并成一个 token，这种切点不满足 `Rich.Stable`。

[Lookback.unclosed](Incremental/Lookback.lean) 证明，若起始标记之后的正文还没有结束标记，且新块不含结束标记的最后一个字符，拼接处也不会补齐这个标记。这个结论仅涉及原文字串，无法单独判断 Markdown 的分隔规则。

`LocalLaw` 要求参考解析器对空输入不产生 token。对于每个能完成扫描的候选片段，参考解析器须在相同上下文中产生这个片段，然后从片段之后的状态继续。模型据此对片段数归纳。Lean 中的 `Simple` 只识别 ASCII 字母起始的单行文本、带空格边界的简单强调、加粗、删除线、行内代码和相对路径链接。其原文覆盖性质已证明。Marked 的具体语法是否满足局部条件、[spans.ts](../src/spans.ts) 中额外允许的标点和未闭合标记如何处理，仍须通过差分测试验证。

行内队列模型只处理显式传入目标数组的任务。`OneJob` 要求目标为空、原文非空且通过筛选时，参考解析器写入的整个 token 数组与局部解析一致，解析状态保持不变。对于简单格式，`run_resolve_correct` 还使用 `LocalLaw` 将行内扫描证明接到队列证明。每个任务都将实际结束状态交给下一项的准备函数。Marked 会在每项前清除 `inRawBlock`，但保留 `inLink`，因此表格中的 `<a href="/">` 会影响下一格的自动链接识别。`BlockLexer` 在链接或原始 HTML 状态中、遇到换行、方括号开头的引用或无法识别的语法时均委托给 Marked。普通冒号可以作为文字，网址中的 `://` 与邮箱中的 `@` 仍触发检查。已有复选框的数组以及未传目标数组的递归调用也由 Marked 处理。筛选规则和数组身份由实现测试检查。

单行块模型独立地按 LF 切分输入。以 `> A` 后接单个 LF 为例，外层引用的原文带 LF，内部段落仍为 `A`。追加第二个 LF 后，两个 LF 都归独立的空白 token。标题、段落、引用的识别和内部内容转换由行解析函数负责。

纯文本预筛选模型允许所有非 ASCII 单元，只对 ASCII 字符集做排除检查。通过预筛选的输入仍须运行原有的逐段判断，例如排除 `www.`。边界扫描模型则把列表与 HTML 等约束保留为参数。若某个候选位置已不剩原文，后面的原文偏移量只会保持不变或增大，因此不会再出现有效切点。

这些结论不证明 Marked 的正则能正确判断表格中断、任意行内嵌套、跨块引用回退、JS 对象身份或运行速度，也不等于对整个 TypeScript 实现完成形式化验证。

## Reproduce

Install [elan](https://github.com/leanprover/elan), then run from the repository root.

```sh
npm ci                    # in the root of the repository
cd packages/deltadown
npm run prove
npm run test:proofs
```

The [Lake build](lakefile.toml) treats warnings as errors. [Audit.lean](Audit.lean) checks transitive axiom dependencies of the listed theorems, permitting only `propext`, `Classical.choice` and `Quot.sound`. There are no external proof dependencies.

[Affected vectors](AffectedVectors.lean) and the [consumer](../test/affected-model.ts) track dictionary changes at the actual inline input after block and table transformations. The model assumes a conservative read set and dictionary locality. Runtime tests cover case folding, whitespace, escaping, saved snapshots and affected table cells.

[Continuation vectors](ContinuationVectors.lean) and the [consumer](../test/continuation-model.ts) replay 1,482 prefixes with LF and CRLF. The consumer checks exact tokens and HTML, the pending suffix, retained spans and delegation for possible block changes. The text of a paragraph drops the indentation of its lines, so the vectors remove it before a confirmed word and keep it in the raw. The wider TypeScript line-start grammar, including incomplete markers, is checked by differential tests. Extra cases exercise non-BMP letters and split surrogates.

[HtmlGap vectors](HtmlGapVectors.lean) and the [consumer](../test/html-gap-model.ts) cover all 63 type-6 names, complete type-7 tags, end tags, split whitespace, CRLF and 126 blank-line delegations across 654 prefixes. The tests also check ambiguous names, provisional tags, multiline closing tags and an earlier label that can absorb a block.

[MarkerPrefix vectors](MarkerPrefixVectors.lean) and the [consumer](../test/marker-prefix-model.ts) check 880 writes with 210 split markers, 10 split CRLFs and 10 split surrogate pairs. Compared with the local label guard, 40 markers lacked a preceding opener, 60 followed an already closed label and 30 had an impossible destination suffix.

[Adopt vectors](AdoptVectors.lean) and the [consumer](../test/adopt-model.ts) check 186 prefixes, including 8 cuts with inherited definitions. A table or paragraph can be retained when a new definition starts in the same write. An inherited binding survives a later duplicate. A pending title or an open label prevents this optimization. Neither can cross a blank line in Marked, so that check is conservative.

[ProseBreak vectors](ProseBreakVectors.lean) and the [consumer](../test/prose-break-model.ts) exercise 816 prefixes of 72 streams. The 960 retained hard-break checks use reference equality. Another 29 prefixes check invalidation and late syntax. The model assumes the runtime literal alphabet and the continuation guard.

[DefinitionRun vectors](DefinitionRunVectors.lean) and the [consumer](../test/definition-run-model.ts) exercise 466 prefixes with LF and CRLF. The tests compare saved definitions, normalized input sizes, duplicate and inherited keys, disappearing titles, fallback for ambiguous destinations and earlier snapshot identities.

[ReadBudget vectors](ReadBudgetVectors.lean) and the [consumer](../test/read-budget-model.ts) compare per-write block calls against normalized prefix lengths, including a rejected list probe that formerly led to a third call. The [separate input checks](../test/write-bound.ts) instrument the installed Marked entry points and give counterexamples to broader inline and runtime claims.

[QuoteLines vectors](QuoteLinesVectors.lean) and the [consumer](../test/quote-lines-model.ts) compare explicit quote projection, terminal newlines, old snapshots, reused paragraphs and list items, HTML and fallback after lazy continuations or ambiguous markers. Nested quotes, brackets and inline HTML stay in the child. The first nonempty child delta initializes a separate stream.

[ItemBody vectors](ItemBodyVectors.lean) and the [consumer](../test/item-body-model.ts) check projected indentation, pending spaces, unchanged earlier items, open fences, non-top-level paragraphs and rejection of short continuations. The child stream starts from the blocks that the outer pass has already read. That adoption, the change between text and paragraph, the mode after a nested list and the stock Marked grammar remain implementation obligations, which the [container tests](../test/containers.test.ts) compare with Marked for every prefix.

[Adjacent vectors](AdjacentVectors.lean) and the [consumer](../test/adjacent-model.ts) compare 552 prefixes, including a change of list type, bare markers, tabs, thematic breaks and a bare marker that turns back into text of the list above it.

[Cjk vectors](CjkVectors.lean) and the [consumer](../test/cjk-model.ts) check unspaced letters after self-contained emphasis, deletions and code, including two successive cuts, scalar boundaries split across writes, possible underscore spans swallowed by email addresses, URL paths, email addresses, HTML and snapshot retention.

[LogMarker vectors](LogMarkerVectors.lean) and the [consumer](../test/log-marker-model.ts) cover 542 prefixes including the exact lookahead boundary, surrogate pairs, title openers, retractions of earlier bindings and a separate quote regression where crossing the physical line would lose a link.

[Shortcut vectors](ShortcutVectors.lean) and the [consumer](../test/shortcut-model.ts) check 328 prefixes with 128 rebindings, missing or empty titles, stable references, literal suffixes and delegation for unsupported jobs.

[Tail edit vectors](RewindVectors.lean) exercise the [compiled update and HTML paths](../test/rewind-model.ts) with stock and declarative grammars. The model treats a successful guarded rewind as a refinement of Retry's fresh replacement. The caller checks the prior cursor, absence of saved links and recovery flags, and supplies an actual cut. The new first unit after a blank line may differ. A greater-than sign can finish an HTML closing tag across a blank line, so this shortcut excludes it when the old source contains a less-than sign. Outside the list case below, other cuts require the first complete line and, if present, the next complete line. The Lean statements prove reconstruction, the bracket position, exclusion of list openers and recovery after failure. The grammar premise that these witnesses suffice for a particular Marked cut remains a differential test obligation.

[List edit vectors](ListEditVectors.lean) and the [consumer](../test/list-edit-model.ts) exercise 768 prefixes across 192 streams. An existing list after a blank gap can keep its cut when the marker, one space, optional double asterisk and first letter or number stay identical. The 96 successful edits retain every preceding token and send only the edited list to the block lexer. Changing `1. **交付**` to `1. **交付量效应**` sends 12 UTF-16 units. The 96 rejected edits include markers of different widths, a changed low surrogate, a missing gap, CRLF in the old source and inherited links. The model uses a parameter for Unicode classification. Both grammars check complete tokens, HTML, immutable history and a later definition.

[Interrupt vectors](InterruptVectors.lean) and the [consumer](../test/interrupt-model.ts) check top-level interrupts and ambiguous negative controls with LF and CRLF.

[Tilde vectors](TildeVectors.lean) and the [consumer](../test/tilde-model.ts) check uncertain tildes, intraword underscores, split URL prefixes and rejection with the full raw source available.

[TextHead vectors](TextHeadVectors.lean) and the [consumer](../test/text-head-model.ts) check partial text replay, merged adjacent text and the presence or absence of the escaped field.

[Inline replay vectors](InlineReplayVectors.lean) and the [consumer](../test/inline-replay-model.ts) compare 4,088 cut positions across 383 inputs against the sliced JavaScript expression. They cover full-width punctuation, variation selectors, whitespace, markup, isolated surrogates and pairs. The bundled lexer runs 350 two-write streams with stock and configured grammars. The checks compare complete snapshots, prefix identity, inline job lengths when applicable, pending tags and two entity conflicts.

The [proof](Incremental/InlineReplay.lean) assumes a rule inspecting exactly two UTF-16 units and no surrounding context. JavaScript must set the sticky expression’s `lastIndex` before each candidate. The array law assumes dense token arrays and treats a pending tag as an atom. It proves the value and order of the emitted tokens. Allocation, reference identity, regex state and execution time remain outside the model.

[Tag vectors](TagVectors.lean) and the [consumer](../test/tag-model.ts) check literal bodies, attribute filtering, closing delimiters split at each position, false alarms restored to visible text and adjacent tags inside an inline job. Outside this model the consumer replays each vector inside inline HTML code as well. Markdown code spans and fenced examples retain their original syntax.

[Dialect vectors](DialectVectors.lean) and the [consumer](../test/dialect-model.ts) check which cuts the CJK rules reject, complete replay input, cuts kept when a later write brings an underscore or a selector, and unaffected fence appends under both option settings.

[TagPipes vectors](TagPipesVectors.lean) and the [consumer](../test/tag-pipes-model.ts) cover literal row separators, attributes, padding, escape parity and truncation in 27 rows. The caller identifies ranges and selects a fresh marker.

[TagMask vectors](TagMaskVectors.lean) and the [consumer](../test/tag-mask-model.ts) check masked Marked trees and restored results across 1,564 prefixes. Ordinary link labels, fixed destinations, emphasis, deletion, unfinished tags and nested delimiters are covered. Marker selection and interpretation inside link destinations remain outside this model.

[Flat tag vectors](FlatTagsVectors.lean) and their [consumer](../test/flat-tags-model.ts) verify 63 direct jobs and 2,604 UTF-16 prefixes against the separate one-shot extension. They also check the underlying masked parse with stock Marked. The proof starts with known slots and gaps. Recognizing those slots, excluding markup in the gaps, and testing inherited lexer state remain runtime obligations.

[TagCursor vectors](TagCursorVectors.lean) and the [consumer](../test/tag-cursor-model.ts) cover 524 prefixes, 424 writes with no block or inline call, and 668 identity checks. The Table model applies to tagged rows when the header and outer link state are unchanged. The row parser receives the physical line ending, and the last row is always tentative until that ending arrives. Marked can inspect the preceding masked character for emphasis. Reconstructing this punctuation at a tag boundary and distinguishing a retained gap are TypeScript obligations checked by regression tests.

[TagEdit vectors](TagEditVectors.lean) and the [consumer](../test/tag-edit-model.ts) cover 126 replacements in 18 streams, including an empty body and CRLF in earlier blocks. For fixed outer context and a final closed tag, Lean proves that bodies without `<` leave the masked paragraph unchanged. It proves that slicing the paragraph and tag at raw UTF-16 offsets agrees with a fresh scan after every edit. The model takes the recognized opening, projected attributes, exact closer and fresh atomic marker as inputs. TypeScript must establish a settled top-level single-line paragraph, rule out competing syntax and changes to block or reference context, and keep the marker isolated. The consumer checks stock Marked’s masked job, configured tokens and HTML, retained blocks and inline siblings (including code spans), lexer counters and immutable history.

[The paragraph renderer](../src/render.ts) can reuse a cached prefix of independently rendered siblings and redraw the final tag. The `render_correct` theorem proves that concatenation for any prefix length. The first sibling can survive an edit, so its identity alone cannot validate cached HTML for the tag. Cache lookup and updates across skipped renders are checked by [runtime tests](../test/tag-edit.test.ts).

[Anchor vectors](AnchorVectors.lean) and the [consumer](../test/anchor-model.ts) check 478 prefixes of 108 streams, with link and image label scope, tables, lists, quotes and late definitions. A lazy quote can retain inline jobs absent from the token tree. A possible anchor in a block containing a quote keeps that block live. A changed dictionary forces full recovery when a retained block has both an anchor candidate and a bracket.

[Block cut vectors](BlockCutVectors.lean) and the [consumer](../test/block-cut-model.ts) check 660 prefixes of 330 streams. This includes 116 cuts after lists, 80 after single lines and 134 rejected cuts. The earlier Boundary model concerns blank gaps. A separate decision admits an ATX heading or rule ending in LF only after non-whitespace lookahead.

[Label end vectors](LabelEndVectors.lean) and the [consumer](../test/label-end-model.ts) check 1,960 prefixes of 980 streams across split markers, escaped brackets and container prefixes. Of 930 updates, 242 fail the label or destination test and another 14 lack an earlier opener. An absent local bracket alone is ambiguous because a label can cross a gap.

[Marker vectors](MarkerVectors.lean) and the [consumer](../test/marker-model.ts) check 660 prefixes of 220 streams with nested fences, repeated bodies, opener-line markers, escaped brackets, multiline labels, late definitions and earlier titles. The new prefix guard contributes to a total of 28 list skips and 26 suffix skips. The proof assumes a faithful mapping of child markers to distinct raw positions. The runtime checks counts and uses only list paths to fenced code.

[Final item vectors](ItemTailVectors.lean) and the [consumer](../test/item-tail-model.ts) check 1,680 prefixes of 120 streams on tight and loose items, plus eight fallback cases. The model composes a stable inline partition with the independent trailing space projection. One trailing space stays at the end of the visible list raw, while the next update keeps it apart from the item.

[Provisional item vectors](ItemReopenVectors.lean) and their [consumer](../test/item-reopen-model.ts) exercise 60 streams with two grammars, 1,520 prefixes and 720 retained strong spans, including first writes that end in one or two spaces. Before the first stable cut, no span is assumed final. The transition uses the real pending spaces. Recovering those spaces from Marked’s displayed list, rejecting a real line break, and choosing eligible bold labels are checked in [TypeScript](../test/stream-cost.test.ts).

[Tight sibling vectors](TightSiblingVectors.lean) and their [consumer](../test/tight-sibling-model.ts) check 1,464 prefixes of 384 streams with three bullet styles, LF and CRLF, stock Marked and the configured CJK and tag grammar. On 936 successful joins, including 72 after a settled link, the block lexer reads only the new line. The previous item gains an LF in its raw while retaining its strong span. All its children stay shared on the 288 admitted writes starting with a normalized LF. The guard rejects 108 writes with uncertain labels and 36 with trailing spaces on the old line. The consumer checks tokens, links, HTML, counters and immutable history.

The [model](Incremental/TightSibling.lean) starts after identifying a tight list of ordinary one-line items. For a nonempty continuation it applies the ItemTail theorem at a stable span boundary. An empty continuation needs no inline cut. The caller supplies the fresh item's independent parse and verifies the marker, the single line break, absence of crossing context and the actual inline cut. Word-level cuts inside a text token are covered separately by [TextHead](Incremental/TextHead.lean). The proof does not establish JavaScript object identity or Marked's grammar tests.

[Sibling vectors](SiblingVectors.lean) and the [consumer](../test/sibling-model.ts) replay 1,528 prefixes of 764 streams, including 454 ordinary joins and 152 promotions. A promotion changes text children directly inside fresh items. The nested list in a promoted item can still be tight. The caller establishes an immutable cut and an independent inline context. [Randomized list tests](../test/list-edges.ts) also combine those decisions with recovery, CRLF and late definitions.

When a write pauses on the last bare bullet, 36 resumes include that unit in the re-read suffix. The caller checks the preceding LF, positive offset and unchanged marker. Outside recovery the fresh line must now pass the ordinary sibling test. Another 36 resumes start just after the LF. The list already owns that LF and the old final item gains it once while retaining its children. This case requires a tight top-level list of the same unordered style, a word-led final item and successor, and no bracket or markup context. The 72 rejections cover possible rules, missing spaces, tabs, tasks and reference markers. The model assumes the caller has recognized the boundary, and the consumer checks the delegated length and earlier snapshots against Marked.

[Retry vectors](RetryVectors.lean) and the [consumer](../test/retry-model.ts) exercise recovery after an injected failure. Each API replays 84 streams with 120 injected failures, 96 full retries and 312 successful operations. The stream accepts the input before lexing. A retry rebuilds normalization and ignores stale lexer state even if the normalized delta is empty. The proof assumes correct ordinary incremental transitions. It does not assert that a runtime with a bounded stack can parse arbitrarily nested input.

[Code label vectors](CodeLabelVectors.lean) and the [consumer](../test/code-label-model.ts) test 84 code bodies under LF and CRLF. The detector skips recovery for 39 bodies. Another 14 resume using local witnesses. The remaining 31 stay in recovery. The reference tracks whether a label from before the code is still active and whether the preceding backslash quotes this unit. Open titles and identification of a stable code block remain outside this model. `copy_units` proves value preservation only. The [heap benchmark](../bench/retained.md) separately checks which substrings remain live in V8.

[Pipe vectors](PipeVectors.lean) check 228 updates of 50 streams after the header, including 208 skipped probes and eight interruptions with Unicode line separators. [Cell vectors](CellVectors.lean) cover 387 prefixes of 39 streams. The [pipe](../test/pipe-model.ts) and [cell](../test/cell-model.ts) tests compare the projected cells, full tokens and links. The TypeScript checks also exercise object identity, eviction and late definitions. The proofs do not derive the interruption rule from Marked or model JavaScript object allocation.

[Table exit vectors](TableExitVectors.lean) and the [consumer](../test/table-exit-model.ts) check 1,344 prefixes including later reference definitions. At 208 exact exits, including 16 after a settled link, the block lexer reads only the suffix after the gap. Across those writes, 208 completed rows retain their identities. The other 128 exits require a wider pass. Examples include escaped pipes, formatted cells, truncated columns, CRLF, whitespace after the gap, markup and an extra physical row. The proof composes the first-LF split with Table.write_full. It assumes pipe-led rows are independent and the two LFs delimit a separate block. The runtime checks the actual header, context, cell semantics and interruption decisions against Marked.

The two `prefixed_correct` theorems reuse [MarkerPrefix.closed_safe](Incremental/MarkerPrefix.lean). When a settled token contains an unescaped closing bracket and no later opening bracket occurs in the prefix, active tail or chunk, no open label can reach any offset of this update. In the same stable block context, keeping the earlier tokens gives the same output as prefixing the fresh local result. The caller still checks a nonempty top-level cut, neutral inline state, no inherited definitions and no pending recovery. Both consumers check that preceding tokens keep their identities, even with an intervening paragraph. An escaped closer, missing closer or newer opener disables this shortcut.

[Closing vectors](ClosingVectors.lean) and the [consumer](../test/closing-model.ts) exercise 168 schedules on their own and after a stable paragraph. The 992 prefixes include 236 delegations, of which 60 concern references. A terminal LF can temporarily be part of the code token. An exact second LF moves both into the gap, and an invalidation must retain every unit for re-lexing. Recognition of an independent suffix remains a caller obligation.

[Label vectors](LabelVectors.lean) and the [consumer](../test/label-model.ts) compare the initial strong token, the space left in the suffix and the transition to a completed paragraph. The 288 modeled prefixes check 216 instances of label identity reuse. Seven additional streams exercise 38 prefixes outside the model. Unicode word membership is a parameter. The proof relies on a local rule for delimiter flanking and on the caller ruling out other block structures. The JavaScript tests also change the block type and introduce late definitions.

[TaskVectors.lean](TaskVectors.lean) and [the consumer test](../test/task-model.ts) check 1,215 prefixes of 324 streams. Three bullets, all 27 combinations of checkbox marks and four endings cover item separators, terminal LF, a blank gap and a following paragraph. They check the complete token graph, previous snapshots and zero block lexer calls. They also assert reference identity of earlier items on 810 occasions. The model assumes that the caller has identified the list, its ending and eligible single-line literal bodies. Seven additional streams check a partial sibling and its completion. For these, the runtime delegates the preceding item and unfinished line together. The theorem assumes the returned suffix matches the reference and owns its raw input. Marked keeps a single trailing space in the raw of the list, but not in the raw of the item. The runtime rechecks from the final provisional item when it can verify the saved list prefix and returns to Marked when a new item adds indentation, loose spacing or other syntax.

[Vectors.lean](Vectors.lean) executes the normalization, table and fence transitions over all 256 chunkings of three small bodies with additional empty writes. [The consumer check](../test/models.ts) inspects 2,432 prefixes in both a literal one-column table and an open fence. It checks model values, full token equality against Marked and fast-path counters at each step. Another 128 chunkings of a tight list exercise 1,280 prefixes with one or more U+0020 spaces. The consumer checks the visible list raw, the optional spacer and the entire token graph while requiring just one block lex. The same trailing-space state yields the exact raw of a literal ATX heading at every prefix, with trailing spaces excluded from its text and the sole child’s raw.

The [link run vectors](LinkRunVectors.lean) cover 828 prefixes of 27 streams, including 711 delegated tails. They check complete links, images and links around images. An incomplete last label can merge into the preceding whitespace token. The cursor stops before that whitespace. Lean proves prefix reuse and raw reconstruction assuming the complete entries and separators are valid. The TypeScript recognizer, block isolation and Marked’s treatment of the delegated suffix remain subject to differential testing.

The [checkpoint vectors](CheckpointVectors.lean) cover 114 prefixes of 38 streams. They include uppercase anchors, inline images, an ambiguous tag prefix, indented definitions and unfinished titles. The caller must ensure that anchor openers in the inline queue have a matching source substring. The raw HTML state is reset before every inline job, including jobs replayed after a reference changes.

The [loose list vectors](LooseVectors.lean) exercise 1,008 prefixes of 144 streams. A final blank line alone does not force a loose list. When the next sibling confirms an internal gap, earlier tight items need new paragraph wrappers. The consumer checks both the old snapshot and reference reuse when the mode stays unchanged. Determining whether a partial checkbox is still a sibling remains a runtime check.

The [nested vectors](NestedVectors.lean) cover 72 prefixes of 18 streams. The implementation replays from the last confirmed parent only after checking both shapes. An indented dash can start a Setext heading in a child. Marked removes a checkbox only from the text of its own item, so the first parent stays as it is. The consumer checks that case against a full parse. Lean proves the conditional splice and reverse job accounting. It does not prove that the JavaScript recognizer establishes the job count, that children always parse independently, or that the implementation preserves object identity.

The [phrase vectors](PhraseVectors.lean) contain 132 cases, 120 accepted by the model. They drive 3,300 prefixes of 1,716 streams. The Lean grammar covers a subset of BMP text, emphasis, deletion, inline code and root-relative links with an optional simple query. TypeScript also accepts broader Unicode letter and number classes. Matching Marked on those classes, surrogate splits and the context around delimiters relies on executable comparisons.

The fence guard adds 1,984 prefixes across all 448 chunkings of four bodies. A three- or four-tilde opening line precedes each body. The fixtures include shorter runs, consecutive LFs, an indented closer and a split surrogate pair. Every stream ends at its first complete run, a real closer in these examples. Each accepted step emits the trailing count and visible code. The last step leaves the open-body scanner. A complete exact closer arriving in one write can stay provisional. A split closing run delegates to Marked. The vectors ask `Closing.candidate` to check the final run separately, including when the write continues an earlier short run before the closing line. The guard also delegates on a full run in the middle of a line. The proofs cover the run checks and the saved count on resumption. Marked’s closing-line grammar and TypeScript’s classification of an open token remain outside the model.

The consumer replays the same guard vectors after a CRLF-separated heading or a closed link, with a TypeScript index signature inside the fence. Lean tracks the first `[` at a zero-based UTF-16 offset, using `none` for infinity. The offset check rules out a label starting before the opening line. Skipping recovery for `]:` additionally relies on Marked treating the continuing fence as opaque code.

For a direct open, the model takes the maximal leading marker run, info and body as inputs. It checks a run of at least three backticks or tildes, a single info line free of backticks and backslashes, and a body with no run of the opening width. For an exact close, it checks a candidate offset against the normalized chunk, including the line start and the gap. A short saved run cannot extend across a chunk starting with a different unit. The proof verifies that the open-body scanner accepts all units before the closer, including across this boundary. At offset zero the previous code text is already final. Otherwise the model restores a pending LF before appending the new body without its last LF. The caller must establish the open block context, rule out recovery and ensure the suffix can be parsed independently. Locating the opener, trimming the language tag and recognizing other closing forms remain outside the proof.

The 72 opening and closing vectors cover both markers at widths three and four, empty and padded info, empty bodies, extra LFs, short runs followed by a non-marker in the next chunk and a split surrogate pair. Replaying each alone and after a CRLF-separated heading yields 288 prefixes across 144 streams. Both writes must use zero block lexer calls. The consumer compares code raw, text, gap, suffix and full Marked output, then checks the earlier snapshot and any shared heading.

After an earlier link, `closed_label_guard` gives a second sufficient condition. A `]` preceded by a unit other than backslash ends any possible label. Without a later `[` before the fence, none can remain open. The model allows a label to start at any `[` and to end the prefix with a pending escape. The runtime must verify the condition against the actual prefix and rule out unfinished definition titles.

The paragraph comparison covers 224 prefixes of 64 streams. A small fixture lexer recognizes four fixed sequences of formatted spans followed by literal text. The final write closes the paragraph with LF LF or CRLF CRLF and starts a paragraph or a heading. The consumer checks spans and full token graphs, then verifies the previous snapshot, shared span references, separator, remaining source and upper bounds on lexer input. Literal and boundary examples run inside the Lean build. This finite check cannot rule out a mismatch outside these inputs. CI runs it alongside the [broader differential tests](../test/).

The rich inline comparison adds 1,308 prefixes of 168 streams. It covers every split of five short spans plus mixed, incomplete and unsupported inputs. The ASCII model returns token kinds and raw text for 728 prefixes. A null result for the other 580 indicates that the model declined. The implementation may handle more cases, including unfinished markers. Compare all prefixes against a fresh Marked parse.

The consumer also embeds each rich prefix between a strong span and a literal in a three-column table. It compares the entire token graph with Marked and checks that at least four queue jobs took the literal path and at least one took the formatted path. For accepted examples with formatting and no brackets, the variable cell must contribute a second formatted job. This exercises the implementation guard. `Queue.run_correct` assumes that guard satisfies `OneJob` and proves agreement for the entire queue, including state changes during delegated jobs.

The scanner proves complete raw coverage independently of token semantics. Equality with a reference lexer requires a local rule for each accepted span in its left context. Reusing previous spans also requires a stable cut. The separate line model proves source reconstruction and payload preservation across blank lines and a terminal LF. It leaves heading, paragraph and quote recognition to the caller.

The reference model checks an ordered forest, including descendants of containers with no inline text. Rebinding preserves every raw slice and its position. Agreement with full resolution requires a stable prefix, a valid previous snapshot, and node-local inline parsing whose output is independent of the dictionary when the input has no opening bracket. The proof takes the new dictionary and re-lexed tail as inputs. The implementation may skip a subtree whose raw text has no opening bracket. This requires that the descendants' inline inputs introduce no such bracket. The model leaves this check, definition recognition and recovery decisions to the implementation.

The late-reference comparison covers 24 prefixes of four streams. A paragraph containing `[x]` appears alone or inside a quote. Its destination grows from `/` to `/one` or `/two` before a duplicate definition leaves the first destination in force. The vectors supply each dictionary explicitly and compute the projected destination and unchanged sibling in Lean.

[渲染测试](../test/render.test.ts) 单独比较实际扩展与 Marked 的 HTML 输出。[Vectors.lean](Vectors.lean) 只检验词法分析阶段。
