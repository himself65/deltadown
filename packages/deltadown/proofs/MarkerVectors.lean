import Lean
import Incremental.MarkerPrefix

open Lean Incremental.MarkerOwnership
open Incremental.CodeLabels (Text)

-- Fixtures only contain BMP characters. Restore the known list indent
-- after every LF to map a child's offsets back to the list source.
private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)

private def code (s : String) (start indent : Nat) (indented := false) : Tree :=
  let raw := bmp s
  .code ⟨raw, indented, fun i => start + i + indent * ((raw.take i).count 10)⟩

private def emit (raw : String) (children : List Tree)
    (before := "") (pendingTitle := false) : IO Unit := do
  let tree := Tree.list children
  let blocks := (visited tree).map fun c => Json.mkObj [
    ("raw", toJson (c.raw.map UInt16.toNat)), ("indented", toJson c.indented)]
  IO.println (Json.mkObj [
    ("kind", toJson "list"), ("before", toJson before), ("raw", toJson raw),
    ("detect", toJson (Incremental.MarkerPrefix.detect [] [] (bmp (before ++ raw)))),
    ("pendingTitle", toJson pendingTitle), ("blocks", toJson blocks),
    ("claimed", toJson (claimed tree)), ("markers", toJson (positions (bmp raw))),
    ("accept", toJson (accept (bmp raw) tree))]).compress

private def fence (s : String) (before := "") (pendingTitle := false) : IO Unit :=
  emit ("- " ++ s.replace "\n" "\n  ") [code s 2 2] before pendingTitle

private def tail (left right : String) : IO Unit := do
  let raw := bmp (left ++ right)
  let contexts := ["[x", "Before [x]"].map fun prior =>
    let blocks := [bmp prior, bmp "\n\n"]
    Json.mkObj [("prior", toJson (prior ++ "\n\n")),
      ("detect", toJson (Incremental.MarkerPrefix.detect blocks (bmp left) (bmp right)))]
  IO.println (Json.mkObj [
    ("kind", toJson "tail"), ("left", toJson left), ("right", toJson right),
    ("contexts", toJson contexts),
    ("first", toJson (firstOpener true raw)), ("accept", toJson (keepPrefix raw))]).compress

-- Dictionary keys are supplied from the expected block structure. The
-- consumer checks them separately against the old stream and fresh suffix.
private def sibling (kept left right : String) (old fresh : List String := [])
    (inherited := false) : IO Unit := do
  let raw := bmp kept
  let suffix := bmp (left ++ right)
  IO.println (Json.mkObj [
    ("kind", toJson "sibling"), ("kept", toJson kept),
    ("left", toJson left), ("right", toJson right), ("inherited", toJson inherited),
    ("old", toJson old), ("fresh", toJson fresh),
    ("outer", toJson (keepPrefix (raw ++ suffix))),
    ("probe", toJson (siblingProbe raw suffix inherited old)),
    ("accept", toJson (siblingJoin raw suffix inherited old fresh))]).compress

def main : IO Unit := do
  for mark in ["~~~", "```"] do
    for body in ["[key: string]: number", "xs[1:]:", "[a]: [b]:", "[a]:\n[a]:",
        "[字\n段]:", "no opener]:", "\\[a]:", "[a\\b]:", "[a] b]:", "[a]: b]:"] do
      let s := mark ++ "ts\n" ++ body ++ "\n" ++ mark
      fence s
      let start := "- outer\n  - "
      emit (start ++ s.replace "\n" "\n    ") [.other, .list [code s start.length 4]]
    fence (mark ++ "[info]:")
    fence (mark ++ "[info]:\n[a]: x\n" ++ mark)
  let s := "~~~ts\n[a]: k\n~~~"
  let item := "- " ++ s.replace "\n" "\n  "
  emit (item ++ "\n" ++ item) [code s 2 2, code s (item.length + 3) 2]
  emit (item ++ "\n- text [b]: /v") [code s 2 2, .other]
  let prior := "- [b]: /v\n"
  emit (prior ++ item) [.other, code s (prior.length + 2) 2]
  emit "- > ~~~ts\n  > [a]: k\n  > ~~~" [.other]
  let start := "- outer\n\n  "
  let indented := "    first\n    [a]: k"
  emit (start ++ indented.replace "\n" "\n  ") [.other, code indented start.length 2 true]
  -- Marked no longer lets a label or a title cross a blank line. The guard
  -- still treats both as open, which only costs a second pass.
  fence s "[x\n\n"
  fence "~~~ts\nend]: /u \"title\n~~~" "[x\n\n"
  fence "~~~ts\n\\[end]: /u \"title\n~~~" "[x\n\n"
  fence s "[x]: /u \"title\n\n" true
  fence s "[x]: /u\n  \"title\n\n" true
  for left in ["First [a]", "[a] b]", "First\n[a] b]", "First]", "Text \\[a]",
      "Text [a\\b]", "Text [a] b]", "Text \\[a] [b]"] do
    tail left ": /u"
    tail left ": /u\n\n[x]: /dest"
  tail "- ~~~\n  [x]" ": key\n  ~~~\n\nAfter"
  tail "* [x]" ": /dest"
  -- Tight and loose cuts, including a heading after the new list body.
  for (start, next, indent) in [("-", "-", "  "), ("7.", "9.", "   ")] do
    for gap in ["\n", "\n\n"] do
      let kept := start ++ " Read [ref]" ++ gap
      sibling kept (next ++ " Text\n" ++ indent ++ "[key]") ": val"
      sibling kept (next ++ " ```ts\n" ++ indent ++ "[key]") (": n\n" ++ indent ++ "```\n\n# Next")
      sibling kept (next ++ " [ref]") ": /dest" [] ["ref"]
  let kept := "- Read [ref]\n"
  sibling (kept ++ "- Middle\n") "- Text\n  [key]" ": val"
  sibling kept "- Text [key]" ": val\n\n[ref]: /dest" [] ["ref"]
  sibling "- [ref\n" "- Text]" ": /dest"
  sibling kept "- Text\n[foo] end\\]" ": n"
  sibling kept "- Text \\[key]" ": val"
  sibling "- Text [key]: ignored\n" "- Test\n  [new]" ": val"
  sibling kept "- [old]: /value" "\n- Text [key]: val" ["old"] ["old"]
  sibling kept "- Text\n  [key]" ": val" ["old"] [] true
