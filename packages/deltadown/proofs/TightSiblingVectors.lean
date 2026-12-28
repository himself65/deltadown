import Lean
import Incremental.TightSibling

open Lean Incremental Incremental.TightSibling
open Incremental.ListTail (Text)
open Incremental.Rich.Simple (Span)

-- BMP fixtures. The only rich label is a leading strong span. Its
-- unsettled text and extensions use the ASCII scanner from Rich.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) : String := String.ofList (xs.map fun u => Char.ofNat u.toNat)
private def suffix (src : Text) : List Span :=
  (Rich.scan Span.raw Rich.Simple.next [32] src).getD []

private def parse (src : Text) : List Span :=
  let length := 4 + ((src.drop 2).takeWhile (· != 42)).length
  if [42, 42].isPrefixOf src && length ≤ src.length then
    ⟨"strong", src.take length⟩ :: suffix (src.drop length)
  else [⟨"text", src⟩]

private def row (raw : Text) (child : ItemTail.Child Span) : IO Json := do
  unless child.spans.flatMap Span.raw = child.text do
    throw (IO.userError "Unexpected inline fixture")
  return Json.mkObj [
    ("raw", str raw), ("text", str child.text),
    ("spans", toJson (child.spans.map fun s =>
      Json.mkObj [("type", s.kind), ("raw", str s.raw)]))]

private def encode (marker chunk : Text) (state : State Span) : IO Json := do
  let out := snapshot marker state
  let items ← (out.siblings ++ [(out.itemRaw, out.child)]).mapM (fun pair => row pair.1 pair.2)
  return Json.mkObj [
    ("chunk", str chunk), ("raw", str out.raw), ("spacer", str (out.spacer.getD [])),
    ("items", toJson items)]

private def step (state : State Span) (left next : String) : Step :=
  let pending := (state.active.spans.drop 1).flatMap Span.raw
  ⟨⟨1, pending, bmp left⟩, bmp next⟩

-- These list bodies and writes are bracket-free. Only a label in the
-- earlier block raws could reach the new sibling.
private def emit (prior : List String) (steps : Array Json) : IO Unit := do
  let independent := prior.isEmpty || MarkerPrefix.closed (prior.map bmp)
  IO.println (Json.mkObj [("prior", toJson prior), ("independent", toJson independent),
    ("steps", Json.arr steps)]).compress

private def stream (marker : Text) (earlier : List Text) (left padding last : String)
    (prior : List String := []) : IO Unit := do
  let initial : Input := ⟨earlier, bmp "**营收** rose"⟩
  let mut state := full marker parse initial
  let mut steps := #[← encode marker (initial.source marker) state]
  for (delta, next) in [(left, "**Cost** fell" ++ padding),
      (if padding.isEmpty then "" else "again", "**增长** up"), (" more", last)] do
    let input := step state delta next
    let some updated := push marker suffix parse state input
      | throw (IO.userError "Admitted fixture was rejected")
    steps := steps.push (← encode marker (input.chunk marker) updated)
    state := updated
  emit prior steps

-- Unabsorbed trailing spaces on the previous item require the original
-- grammar. Emit only the input and the decision for these cases.
private def reject (marker : Text) (stored delta : String) : IO Unit := do
  let initial : Input := ⟨[], bmp ("**营收** rose" ++ stored)⟩
  let state := full marker parse initial
  let input := step state delta "**Cost** fell"
  if (push marker suffix parse state input).isSome then
    throw (IO.userError "Untrimmed item should have been rejected")
  emit [] #[← encode marker (initial.source marker) state,
    Json.mkObj [("chunk", str (input.chunk marker))]]

def main : IO Unit := do
  for bullet in ["- ", "* ", "+ "] do
    let marker := bmp bullet
    for earlier in [[], [bmp "First", bmp "Second"]] do
      for left in ["", " today"] do
        for padding in ["", " ", "  "] do
          for last in ["2026 report", "**Q"] do
            stream marker earlier left padding last
    for (stored, delta) in [("", " "), (" ", ""), ("  ", " ")] do
      reject marker stored delta
    let link := ["See [link](/saved)", "\n\n"]
    for prior in [link, link ++ ["Context", "\n\n"], ["See [open", "\n\n"],
        ["See [escaped\\]", "\n\n"], link ++ ["Another [", "\n\n"]] do
      stream marker [] "" "" "2026 report" prior
