import Lean
import Incremental.Siblings

open Lean Incremental.Siblings
open Incremental.TightSibling (Input Step)
open Incremental.Checkpoint (Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)
private def gap (blank : Bool) : String := if blank then "\n\n" else "\n"

-- The previous final item gains text and a separator. Its new sibling
-- can independently force the suffix to be loose. A solitary final
-- space belongs only to the outer block.
private def emitCase (left right first head more : String) (oldBlank newBlank : Bool)
    (padding : String) (spacer extra : Bool := false) : IO Unit := do
  let start := if left == right then none else some 7
  let next := if left == right then none else some 9
  let kept : List Row := [⟨bmp (left ++ " " ++ first ++ gap oldBlank), spacer⟩]
  let kept := if extra then kept ++ [⟨bmp (left ++ " Middle\n"), false⟩] else kept
  let line := right ++ " " ++ head
  let old : List Row := [⟨bmp line, false⟩]
  let fresh : List Row := [
    ⟨bmp (line ++ more ++ gap newBlank), false⟩,
    ⟨bmp (right ++ " Last"), false⟩]
  let ending := bmp padding
  let src := raw (kept ++ fresh) ++ bmp padding
  let emit := fun (mode : Bool) (row : Row) => (row.raw, mode)
  let prior := render emit start (kept ++ old) []
  let tail := render emit next fresh ending
  let offset := rewind old prior.raw.length
  let promote := fun (item : Text × Bool) => (item.1, true)
  let result := resume promote src offset kept prior tail
  let block := result.getD (render emit start (kept ++ fresh) ending)
  IO.println (Json.mkObj [
    ("before", units prior.raw), ("source", units src), ("offset", toJson offset),
    ("clear", toJson (clear src)), ("reuse", toJson result.isSome),
    ("keep", toJson kept.length), ("promote", toJson (result.isSome && prior.loose && !tail.loose)),
    ("start", toJson block.start), ("raw", units block.raw), ("loose", toJson block.loose),
    ("rows", toJson (block.items.map fun item => units item.1)),
    ("modes", toJson (block.items.map Prod.snd))]).compress

-- Same normalized source with a pause either immediately after the LF
-- or after the next bare bullet. The lexer must receive the marker once.
private def boundary (bullet : String) (held : Bool) (more : String)
    (accepted : Bool) (earlier : List Text := []) : IO Unit := do
  let marker := bmp (bullet ++ " ")
  let src : Input := ⟨earlier, bmp "**Price** now"⟩
  let before := src.source marker ++ [10] ++ (if held then [] else bmp bullet)
  let old : List Row := if held then [] else [⟨bmp bullet, false⟩]
  let offset := rewind old before.length
  let input := before ++ bmp ((if held then bullet else "") ++ more)
  if accepted then
    let step : Step := ⟨⟨0, [], []⟩, (bmp more).drop 1⟩
    unless input == (Incremental.TightSibling.advance src step).source marker &&
        input.drop offset == marker ++ step.next do
      throw (IO.userError "Invalid split marker")
  IO.println (Json.mkObj [
    ("before", units before), ("source", units input), ("offset", toJson offset),
    ("held", toJson held), ("accepted", toJson accepted)]).compress

def main : IO Unit := do
  for (left, right) in [("-", "-"), ("+", "+"), ("*", "*"), ("7.", "9."), ("7)", "9)")] do
    for (head, more) in [("[", "Beta](/b)"), ("`b", "eta`"), ("**B", "eta**"),
        ("**`", "name`**"), ("文", "字")] do
      for oldBlank in [false, true] do
        for newBlank in [false, true] do
          for padding in ["", "\n", " "] do
            emitCase left right "[Alpha](/a)" head more oldBlank newBlank padding
  for first in ["See <a href='/x'>", "See <A href='/x'>", "See <pre>", "See [ ] here"] do
    emitCase "-" "-" first "www." "example.org" false false ""
  for mark in [" ", "X", "x"] do
    emitCase "-" "-" "Alpha" "[" (mark ++ "] Done") false false ""
  -- A loose item without a literal final pair is insufficient for reuse.
  emitCase "-" "-" "Alpha\n\n  More" "Beta" " words" false false "" true
  emitCase "-" "-" "Alpha\n " "Beta" " words" false false "" true
  -- A nonadjacent retained witness still counts. Promote only direct
  -- children, never the tight nested list.
  emitCase "-" "-" "Alpha" "Beta" " words\n  - Child" true false "" false true
  for bullet in ["-", "+", "*"] do
    for held in [false, true] do
      for more in [" **成本**", " Revenue", " **Q", " 7", " 原因 "] do
        boundary bullet held more true
      boundary bullet held " **Next** words" true [bmp "First"]
      for more in ["joined", " **", " __", "\tword", " [x] task", " [ref]: /x"] do
        boundary bullet held more false
