import Lean
import Incremental.ItemReopen

open Lean Incremental Incremental.ItemTail
open Incremental.ListTail (Text)
open Incremental.Rich.Simple (Span)

-- Only BMP labels and an ASCII continuation occur in these fixtures.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def str (xs : Text) : String := String.ofList (xs.map fun u => Char.ofNat u.toNat)

private def suffix (src : Text) : List Span :=
  (Rich.scan Span.raw Rich.Simple.next [32] src).getD []

-- For these labels a single closing star produces a literal star and
-- emphasis. The second one replaces both provisional tokens with strong.
private def label (src : Text) : List Span :=
  let body := (src.drop 2).takeWhile (· != 42)
  match src.drop (2 + body.length) with
  | [42] => [⟨"text", [42]⟩, ⟨"em", [42] ++ body ++ [42]⟩]
  | 42 :: 42 :: rest => ⟨"strong", [42, 42] ++ body ++ [42, 42]⟩ :: suffix rest
  | _ => [⟨"text", src⟩]

private def encode (frame : Frame Unit) (state : State Span) (chunk : String)
    (retained : Bool) : IO Json := do
  let out := snapshot frame state
  unless out.child.spans.flatMap Span.raw = out.itemText do
    throw (IO.userError "Unrecognized fixture text")
  return Json.mkObj [
    ("chunk", chunk), ("raw", str out.raw), ("loose", toJson out.loose),
    ("spacer", str (out.spacer.getD [])), ("itemRaw", str out.itemRaw), ("body", str out.child.text),
    ("retained", toJson retained), ("spans", toJson (out.child.spans.map fun s =>
      Json.mkObj [("type", s.kind), ("raw", str s.raw)]))]

private def emit (marker : String) (loose : Bool) (initial : String)
    (openChunks : List String) : IO Unit := do
  let gap := if loose then "\n\n" else "\n"
  let sibling := marker ++ "First" ++ gap
  let frame : Frame Unit := ⟨[(bmp sibling, ())], bmp marker, loose⟩
  let mut state := full label (bmp initial)
  -- A snapshot can show one trailing space or a separate spacer. Feed
  -- the literal spaces to the lexer even on its very first write.
  let mut steps := #[← encode frame state (sibling ++ marker ++ initial) false]
  for chunk in openChunks ++ [" ", "", " ", "notes"] do
    state := ItemReopen.reopen label state (bmp chunk)
    steps := steps.push (← encode frame state chunk false)
  for chunk in [" now", " *work*", " ", " again", " `code`", " more"] do
    let pending := (state.spans.drop 1).flatMap Span.raw
    state := write suffix state ⟨1, pending, bmp chunk⟩
    steps := steps.push (← encode frame state chunk true)
  IO.println (Json.arr steps).compress

def main : IO Unit := do
  for marker in ["- ", "* ", "+ ", "7. ", "3) "] do
    for loose in [false, true] do
      emit marker loose "**La" ["bel", "*", "*"]
      emit marker loose "**Item 2*" ["*"]
      emit marker loose "**Item " ["2*", "*"]
      emit marker loose "**Item  " ["2*", "*"]
      emit marker loose "**合" ["计*", "*"]
      emit marker loose "**合计**" []
