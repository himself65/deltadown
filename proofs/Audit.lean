import Lean
import Incremental

open Lean

-- Check transitive dependencies, including those of imported helper lemmas.
run_cmd do
  let theorems := [
    ``Incremental.Normalize.every_prefix,
    ``Incremental.Normalize.unchanged,
    ``Incremental.Fence.scan_append,
    ``Incremental.Fence.scan_correct,
    ``Incremental.Fence.scan_guard,
    ``Incremental.Fence.write_correct,
    ``Incremental.Fence.prefix_correct,
    ``Incremental.Fence.run_resumed,
    ``Incremental.Fence.run_correct,
    ``Incremental.Fence.direct_open_correct,
    ``Incremental.Fence.line_start_correct,
    ``Incremental.Fence.exact_close_correct,
    ``Incremental.Fence.bracket_append,
    ``Incremental.Fence.bracket_guard,
    ``Incremental.Fence.no_label_start,
    ``Incremental.Fence.continued_guard,
    ``Incremental.Fence.closed_label_guard,
    ``Incremental.Tasks.parse_correct,
    ``Incremental.Tasks.partition,
    ``Incremental.Tasks.reuse_prefix,
    ``Incremental.Tasks.delegated_suffix,
    ``Incremental.Tasks.every_prefix,
    ``Incremental.ListTail.write_correct,
    ``Incremental.ListTail.every_prefix,
    ``Incremental.ListTail.heading_prefix,
    ``Incremental.Boundary.no_separator,
    ``Incremental.Boundary.stop,
    ``Incremental.Boundary.optimized_correct,
    ``Incremental.Literal.screen_parts,
    ``Incremental.Literal.early_reject,
    ``Incremental.Literal.markup_correct,
    ``Incremental.Paragraph.split_exact,
    ``Incremental.Paragraph.empty_delta,
    ``Incremental.Paragraph.close_correct,
    ``Incremental.Paragraph.plain_correct,
    ``Incremental.Rebind.raw_order,
    ``Incremental.Rebind.rebind_correct,
    ``Incremental.Rebind.update_correct,
    ``Incremental.Rich.exact_raw,
    ``Incremental.Rich.append,
    ``Incremental.Rich.resolve_correct,
    ``Incremental.Rich.pending_correct,
    ``Incremental.Rich.Simple.partition,
    ``Incremental.Rich.Queue.run_correct,
    ``Incremental.Rich.Queue.run_resolve_correct,
    ``Incremental.Lines.partition,
    ``Incremental.Lines.terminal,
    ``Incremental.Lines.gap,
    ``Incremental.Table.every_prefix,
    ``Incremental.Table.completed_prefix,
    ``Incremental.Stream.every_prefix,
    ``Incremental.Render.write_correct,
    ``Incremental.Render.every_prefix,
    ``Incremental.Render.escape_suffix,
    ``Incremental.Render.code_append,
    ``Incremental.Lookback.update,
    ``Incremental.Lookback.www,
    ``Incremental.Lookback.unclosed,
    ``Incremental.Lookback.reference]
  for decl in theorems do
    let axioms ← collectAxioms decl
    for ax in axioms do
      unless [``propext, ``Classical.choice, ``Quot.sound].contains ax do
        throwError "{decl} depends on {ax}"
    logInfo m!"checked {decl}"
