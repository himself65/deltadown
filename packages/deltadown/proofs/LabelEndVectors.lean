import Lean
import Incremental.MarkerPrefix
import Incremental.LogMarker

open Lean Incremental.LabelEnd
open Incremental.CodeLabels (Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def units (xs : Text) : Json := toJson (xs.map UInt16.toNat)

-- Test the label and destination at the same marker. Separate existential
-- checks could pick two different occurrences in a single write.
private def candidates (src : Text) (lo hi : Nat) : List Nat :=
  (Incremental.MarkerOwnership.positions src).filter fun i =>
    lo ≤ i && i < hi && endsLabel (src.take i) &&
      !Incremental.LogMarker.boundedReject src i

private def delta (tail chunk : Text) : IO Unit := do
  let src := tail ++ chunk
  let hits := candidates src (tail.length - 1) src.length
  IO.println (Json.mkObj [
    ("kind", toJson "delta"), ("tail", units tail), ("chunk", units chunk),
    ("candidate", toJson (!hits.isEmpty)),
    ("detect", toJson (Incremental.MarkerPrefix.detect [] tail chunk))]).compress

-- No marker has appeared before the second write. Include a split
-- directly between the bracket and colon, and every cut through a label.
private def cuts (before : Text) : IO Unit := do
  let src := before ++ bmp "]: /dest"
  for i in [:before.length + 2] do
    delta (src.take i) (src.drop i)

-- A genuine initial definition starts recovery. Ignore inert markers in
-- the middle paragraph or at the live end only after inspecting each in
-- context. None of the middle paragraphs is itself a definition.
private def interval (middle last : String) : IO Unit := do
  let prior := "[base]: /ok\n\n"
  let text := prior ++ middle ++ "\n\n" ++ last
  let src := bmp text
  let cut := prior.length + middle.length + 2
  IO.println (Json.mkObj [
    ("kind", toJson "interval"), ("text", toJson text),
    ("middle", toJson (!(candidates src prior.length cut).isEmpty)),
    ("tail", toJson (!(candidates src cut src.length).isEmpty))]).compress

def main : IO Unit := do
  for start in ["", "   ", "\t", ">", "> ", ">> ", "- ", "* ", "+ ", "9. ", "3) ",
      "2) > - ", "文", "Note ", "# ", "x. ", "[", "]", "a\\", "~", "a\n> - ", "Text\n  "] do
    cuts (bmp (start ++ "[key"))
  for before in ["", "end", "[a\nb", "[a\n\nb", "[a\\]", "[b\\[", "[a\\]b", "[a\\[b",
      "x[a\\", "x[a\\b", "x[a]b", "x[a][b", "[a](/b)", "x[[a](/b)", "\\[a", "x\\[a",
      "[a\\\\]", "[a\\\\[", "[a\\]\\[", "[a] [b", "[a\n> b", "See [key]\n\n[key",
      "See [key]\n\n> [key", "See [key]\n\n- [key", "See [key]\n\n2) > - [key"] do
    cuts (bmp before)
  for u in [0xa0, 0x1680, 0x200b, 0x2028, 0x2029, 0x3000, 0xfeff] do
    cuts (u :: bmp "[k")
  cuts ([0xd83d, 0xdcd6] ++ bmp "[k")
  for left in ["Text [a]", "Text [a] end]", "[open]", "a\\[b]"] do
    for right in [": /x\n\n[next]: /n", ": /x then [next]: /n", ": /x\n\n- [next]: /n"] do
      delta (bmp left) (bmp right)
  for middle in ["Text [a]: /x", "Text [a] end]: /x", "\\[a]: /x",
      "[key]: /x \"unfinished", "Text [a]: /x and [b]: /y"] do
    for last in ["After", "Text [b]: /y", "[next]: /n", "end]: /n", "a\\[b]: /n"] do
      interval middle last
