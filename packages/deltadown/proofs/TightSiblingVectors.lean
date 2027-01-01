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

private def encodeSnapshot (chunk : Text) (out : ItemTail.Snapshot (ItemTail.Child Span) Span) :
    IO Json := do
  let items ← (out.siblings ++ [(out.itemRaw, out.child)]).mapM (fun pair => row pair.1 pair.2)
  return Json.mkObj [
    ("chunk", str chunk), ("raw", str out.raw), ("spacer", str (out.spacer.getD [])),
    ("items", toJson items)]

private def encode (marker chunk : Text) (state : State Span) : IO Json :=
  encodeSnapshot chunk (snapshot marker state)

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

-- Each change replaces part of the last line, so a simple append cannot
-- take it. The preceding paragraph and every earlier item stay fixed.
private def edit (marker : Text) (earlier : List Text) (old next : String) : IO Unit := do
  let prior := ["Intro.", "\n\n"]
  let fixed := prior.flatMap bmp
  let initial := Input.mk earlier (bmp old)
  let previous := snapshot marker (full marker parse initial)
  let revised := Input.mk earlier (bmp next)
  let some changed := replaceLast fixed marker parse previous (fixed ++ revised.source marker)
    | throw (IO.userError "Independent last item was rejected")
  let first ← encodeSnapshot (initial.source marker) previous
  let last ← encodeSnapshot (marker ++ revised.active) changed
  IO.println (Json.mkObj [("prior", toJson prior), ("first", first), ("last", last)]).compress

private def finish (marker : String) (left : String) (paragraph : Option Text)
    (sibling : String) : IO Unit := do
  let initial : Input := ⟨[], bmp "**营收** rose"⟩
  let state := full (bmp marker) parse initial
  let earlier := bmp "First"
  let closed := if sibling.isEmpty then [] else
    [(bmp sibling ++ earlier ++ [10], ItemTail.Child.mk false earlier earlier (parse earlier))]
  let frame := ItemTail.Frame.mk closed (bmp marker) false
  let input := (step state left "").finish
  let some (out, rest) := finishLine frame suffix state.active input paragraph
    | throw (IO.userError "Clean list ending was rejected")
  let source := closed.flatMap Prod.fst ++ initial.source (bmp marker)
  let ending := match paragraph with
    | none => [10]
    | some text => [10, 10] ++ text
  let chunk := input.chunk ++ ending
  unless out.raw ++ rest = source ++ chunk do
    throw (IO.userError "A list ending lost part of its source")
  let result ← encodeSnapshot chunk out
  IO.println (Json.mkObj [("source", str source), ("ending", result),
    ("rest", str rest), ("ordered", toJson (decide (marker.length > 2)))]).compress

def main : IO Unit := do
  for (marker, earlier) in [("- ", "- "), ("3. ", "2. "), ("4) ", "3) ")] do
    for sibling in ["", earlier] do
      for delta in ["", " today"] do finish marker delta none sibling
      finish marker "" (some (bmp "下一段")) sibling
  for bullet in ["- ", "* ", "+ "] do
    let marker := bmp bullet
    for earlier in [[bmp "**First** one"], [bmp "**First** one", bmp "Second", bmp "**第三** row"]] do
      for (old, next) in [("**Se**", "**Second** two"), ("旧值", "2026 report"), ("42", "**变化** up")] do
        for padding in ["", " ", "  "] do
          edit marker earlier old (next ++ padding)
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
