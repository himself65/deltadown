import Lean
import Incremental.LogMarker

open Lean Incremental.LogMarker
open Incremental.CodeLabels (Text)
open Incremental.MarkerOwnership (positions)

-- Offsets include both halves of a surrogate pair.
private def units (s : String) : Text := s.toList.flatMap fun c =>
  let u := c.val.toNat
  if u < 0x10000 then [u.toUInt16]
  else
    let n := u - 0x10000
    [(0xd800 + n / 1024).toUInt16, (0xdc00 + n % 1024).toUInt16]

private def emit (kind : String) (chunks : List String) : IO Unit := do
  let mut src := []
  let mut steps := #[]
  for chunk in chunks do
    src := src ++ units chunk
    let markers := (positions src).map fun i => Json.mkObj [
      ("at", toJson i), ("reject", toJson (boundedReject src i))]
    steps := steps.push (Json.mkObj [("chunk", toJson chunk), ("markers", toJson markers)])
  IO.println (Json.mkObj [("kind", toJson kind), ("steps", toJson steps)]).compress

def main : IO Unit := do
  -- Only one marker. Its first appearance enables a direct comparison
  -- of the Lean decision with the entry into recovery in JavaScript.
  for suffix in [" This sentence", "    /a    Word", "a z", " /a\\ word", " /x<y Z",
      " /d(oc) next", " 字段 word", " /u A", " /u Z", " /u a", " /u z",
      " /u 1", " /u 文", " /u _", " /u @", " /u {", " /u `", " /u", " /u ",
      "", " /u \"title", " /u 'title", " /u (title", " <foo> word", "\n   url word",
      " /u\n word", " /u\\\nword", " /u \n  word", " /u\tword", "\t/u word",
      " /u\u00a0word", " /u\u2003word", " /u\u2028word", " /u\u3000word",
      " /u\ufeffword", " /u\u200bword x"] do
    emit "probe" ["[INFO]:" ++ suffix, " more"]
    emit "probe" ["See [INFO]\n\n[INFO]", ":" ++ suffix, " more"]
  -- The ordinary letter is respectively unit 128 and unit 129 after
  -- the colon. Exercise both a fresh marker and a late withdrawal.
  for width in [128, 129] do
    let bare := " " ++ String.ofList (List.replicate (width - 5) 'a') ++ "😀"
    let suffix := bare ++ " X"
    unless (units suffix).length == width do throw (IO.userError "Wrong guard boundary")
    emit "probe" ["[INFO]:" ++ suffix, " more"]
    emit "probe" ["See [INFO]\n\n[INFO]", ":" ++ suffix, " more"]
    emit "edge" ["See [INFO]\n\n[INFO]:" ++ bare, " ", "X", "\n\nEnd", " more"]
  -- A previous binding was real. The first proof of rejection comes
  -- after the colon and must still invalidate earlier reference jobs.
  for start in ["", "See [INFO]\n\n"] do
    emit "withdraw" [start ++ "[INFO]: This", " sentence\n\nEnd", " more"]
    emit "withdraw" [start ++ "[INFO]", ": Th", "is", " ", "s", "entence\n\nEnd", " more"]
  -- Other markers are independent. An escaped ] can be part of a label
  -- and an older title can swallow apparent definitions across blank lines.
  for chunks in [
      ["[open]", ": /x then [next]: /n", "\n\n[next]: /late"],
      ["a\\[b]", ": /x then [next]: /n", "\n\n[next]: /late"],
      ["See [id]\n\n[INFO]: This sentence\n\n[id]: /dest", "\n\nNext"],
      ["[INFO]: This sentence", "\n\n[id]", ": /late", "\n\n[id]"],
      ["[x]: /dest\n\n[INFO]: This sentence\n\nAfter", " more"],
      ["[INFO]: This sentence\n\n[DEBUG]: More words", "\n\nNext", " word"],
      ["[LOG\\]: This sentence", "]: /url", "\n\nEnd"],
      ["[LO\\\nG]", ": /url", " next"],
      ["[x]: /a \"title", "\n\n[INFO]: This sentence", "\nend\"", "\n\n[x]"],
      ["[x]: /a (title", "\n\n[INFO]: This sentence", "\nend)", "\n\n[x]"],
      ["[x]: /a \"open\\\"", " more\"", "\n\n[x]"],
      ["[x]: /url 'title", "\nend'", "\n\n[x]"],
      ["[INFO]: <foo> word", ">", " \"title\"", "\n\n[INFO]"],
      ["[INFO]: /url\n ", "\"begun", "\nend\"", "\n\n[INFO]"],
      ["- [INFO]: This sentence", "\n- [id]: /url", "\n\n[id]"],
      ["> [INFO]: This sentence", "\n> [id]: /url", "\n\n[id]"]] do
    emit "context" chunks
