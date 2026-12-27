import Lean
import Incremental.ItemTail

open Lean Incremental Incremental.ItemTail
open Incremental.ListTail (Text)
open Incremental.Rich.Simple (Span)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)

-- The initial formatted spans are fixture data. A pending suffix starts
-- with a space and is in the ASCII grammar of Rich.Simple. A nonempty
-- left context lets that scanner start with whitespace.
private def suffix (src : Text) : List Span :=
  (Rich.scan Span.raw Rich.Simple.next [32] src).getD []

private def encode (frame : Frame Unit) (state : State Span) (chunk : Text)
    (keep : Nat) : IO Json := do
  let out := snapshot frame state
  unless out.child.spans.flatMap Span.raw = out.itemText do
    throw (IO.userError "Unrecognized fixture suffix")
  return Json.mkObj [
    ("chunk", units chunk), ("keep", toJson keep), ("raw", units out.raw),
    ("loose", toJson out.loose), ("siblings", toJson (out.siblings.map fun r => units r.1)),
    ("itemRaw", units out.itemRaw), ("itemText", units out.itemText),
    ("paragraph", toJson out.child.paragraph), ("spacer", units (out.spacer.getD [])),
    ("spans", toJson (out.child.spans.map fun s =>
      Json.mkObj [("type", toJson s.kind), ("raw", units s.raw)]))]

private def stream (marker : String) (loose : Bool) (lead : List Span) : IO Unit := do
  let gap := if loose then "\n\n" else "\n"
  let frame : Frame Unit := ⟨[
    (bmp (marker ++ "First" ++ gap), ()), (bmp (marker ++ "Second\n"), ())], bmp marker, loose⟩
  let initial := lead.flatMap Span.raw ++ bmp " notes"
  let mut state := full (fun _ => lead ++ [⟨"text", bmp " notes"⟩]) initial
  let mut steps := #[← encode frame state (snapshot frame state).raw 0]
  for part in [" ", " ", "", "more", " *work*", " now", " `code` ", " next",
      " [log](/route)", " details", " **done**", "  ", "last"] do
    -- Retain through the last formatted token followed by text. An
    -- unterminated boundary at EOF is still in the pending suffix.
    let lastText := state.spans.getLast?.any (·.kind == "text")
    let keep := state.spans.length - (if lastText then 1 else 2)
    let pending := (state.spans.drop keep).flatMap Span.raw
    let chunk := bmp part
    state := write suffix state ⟨keep, pending, chunk⟩
    steps := steps.push (← encode frame state chunk keep)
  IO.println (Json.arr steps).compress

def main : IO Unit := do
  let cases : List (List Span) := [
    [⟨"strong", bmp "**Bold**"⟩],
    [⟨"link", bmp "[site](/u)"⟩],
    [⟨"image", bmp "![alt](/image)"⟩],
    [⟨"codespan", bmp "`tag`"⟩],
    [⟨"codespan", bmp "``tag``"⟩],
    [⟨"text", bmp "See "⟩, ⟨"em", bmp "*details*"⟩]]
  for marker in ["- ", "* ", "+ ", "7. ", "3) "] do
    for loose in [false, true] do
      for lead in cases do
        stream marker loose lead
