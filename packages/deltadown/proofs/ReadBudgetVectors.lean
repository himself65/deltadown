import Lean
import Incremental.ReadBudget

open Lean Incremental.ReadBudget

private def bmp (s : String) := s.toList.map (fun c => c.val.toUInt16)

private def emit (writes : List (String × Trace)) : IO Unit := do
  let chunks := writes.map Prod.fst
  let charges := rows Incremental.Normalize.initial (writes.map fun (s, t) => (bmp s, t))
  IO.println (Json.mkObj [("chunks", toJson chunks), ("charges", toJson charges)]).compress

-- A projected child spends the same allowance, even under repeated delegation.
#guard reads 20 (.child 4 (.child 2 (.probe 3 5 (some 0)))) == [9, 14]

def main : IO Unit := do
  let anchor := "See <a>[q]</a>\n\n"
  let first := "- a\n"
  let more := String.ofList (List.replicate 30 'z') ++ "\n\n[q]: /u"
  -- A sibling probe finds a definition. A redundant local tail pass
  -- would also fail because the stable prefix contains an anchor.
  emit [(anchor ++ first ++ "- b", .single 0),
    (more, recovery anchor.length (some (anchor ++ first).length) true)]
  emit [(anchor ++ "[q]:", .single 0), (" /u", recovery anchor.length none true)]
  let prior := "See [x]\n\n"
  let localPass := recovery prior.length none false
  emit [(prior ++ "[x]:", .single 0), (" /v", localPass), (" \"title\"", localPass),
    ("x", localPass)]
  emit [(first ++ "- b", .single 0), ("!\n- c", .single first.length)]
  let header := "H|L\n-|-\n"
  let row := "A|B\n"
  emit [(header ++ row ++ "C|D", .single 0), ("\n\n# next", .probe header.length row.length none)]
  emit [("A\r", .fast), ("\n", .fast), ("", .fast), ("\nB", .fast)]
  -- Dedent three lines by two spaces. No speculative sibling pass remains.
  emit [("- - [x] A\n  - [ ] B", .single 0), ("\n\n  C", childReplay 6)]
