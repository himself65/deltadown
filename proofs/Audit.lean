import Lean
import Incremental

open Lean

-- Check transitive dependencies, including those of imported helper lemmas.
run_cmd do
  let theorems := [
    ``Incremental.Normalize.every_prefix,
    ``Incremental.Normalize.unchanged,
    ``Incremental.Fence.prefix_correct,
    ``Incremental.Fence.run_correct,
    ``Incremental.ListTail.write_correct,
    ``Incremental.ListTail.every_prefix,
    ``Incremental.Table.every_prefix,
    ``Incremental.Table.completed_prefix,
    ``Incremental.Stream.every_prefix,
    ``Incremental.Render.write_correct,
    ``Incremental.Render.every_prefix,
    ``Incremental.Render.escape_suffix,
    ``Incremental.Render.code_append,
    ``Incremental.Lookback.update,
    ``Incremental.Lookback.www,
    ``Incremental.Lookback.reference]
  for decl in theorems do
    let axioms ← collectAxioms decl
    for ax in axioms do
      unless [``propext, ``Classical.choice, ``Quot.sound].contains ax do
        throwError "{decl} depends on {ax}"
    logInfo m!"checked {decl}"
