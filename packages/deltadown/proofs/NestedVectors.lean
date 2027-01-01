import Lean
import Incremental.Nested

open Lean Incremental.Nested
open Incremental.Tasks (Mark Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)

private def step (bullet : UInt16) (stable : List Parent) (last : Parent) : IO Json := do
  let items := render bullet (fun p => p.row.mark != .blank) stable last
  let jobs := (last :: stable.reverse).flatMap fun p =>
    p.children.map (fun text => Job.mk false text) ++ [Job.mk true p.row.text]
  let earlier : List (Job Text) := [⟨true, bmp "outside"⟩]
  let result := run items.length (jobs ++ earlier)
  unless result.map Job.eligible = jobs.map (fun _ => false) ++ [true] do
    throw (IO.userError "Invalid queue boundary")
  return Json.mkObj [
    ("input", units (items.flatMap Item.source)),
    ("rows", toJson (items.map fun i => units i.source)),
    ("checked", toJson (items.map Item.value))]

def main : IO Unit := do
  for bullet in [45, 42, 43] do
    for mark in [Mark.blank, Mark.upper, Mark.lower] do
      let a : Parent := ⟨⟨mark, bmp "Alpha"⟩, [bmp "Child"]⟩
      let b : Parent := ⟨⟨.upper, bmp "Beta"⟩, [bmp "Second"]⟩
      let c : Parent := ⟨⟨.blank, bmp "Gamma"⟩, [bmp "Third"]⟩
      let d := { c with children := c.children ++ [bmp "Next"] }
      let e : Parent := ⟨⟨.lower, bmp "Delta"⟩, [bmp "More"]⟩
      let steps := [← step bullet [a, b] c, ← step bullet [a, b] d,
        ← step bullet [a, b, d] e, ← step bullet [a, b, d] { e with children := [bmp "More words"] }]
      IO.println (toJson steps).compress
      let first : Parent := ⟨⟨mark, bmp "确认 **设备**"⟩, []⟩
      let second : Parent := ⟨⟨.upper, bmp "Read `code`"⟩, []⟩
      let third : Parent := ⟨⟨.blank, bmp "Check *price"⟩, []⟩
      let done : Parent := ⟨⟨.blank, bmp "Check *price*"⟩, []⟩
      let last : Parent := ⟨⟨.lower, bmp "Buy ~~more~~"⟩, []⟩
      let flat := [← step bullet [first] second, ← step bullet [first, second] third,
        ← step bullet [first, second] done, ← step bullet [first, second, done] last]
      IO.println (toJson flat).compress
      let label : Parent := ⟨⟨mark, bmp "**Week 1:** plan"⟩, []⟩
      let price : Parent := ⟨⟨.blank, bmp "9 units"⟩, [bmp "Child"]⟩
      let start : Parent := ⟨⟨.upper, bmp "**第 2 周"⟩, []⟩
      let endLabel : Parent := ⟨⟨.upper, bmp "**第 2 周**：检查"⟩, []⟩
      let mixed := [← step bullet [label] price, ← step bullet [label, price] start,
        ← step bullet [label, price] endLabel, ← step bullet [label, price, endLabel] last]
      IO.println (toJson mixed).compress
