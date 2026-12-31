import Lean
import Incremental.InlineReplay

open Lean Incremental.InlineReplay
open Incremental.TextHead (Text Span State)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def units (src : Text) := toJson (src.map UInt16.toNat)
private def text (src : Text) : Span := .text ⟨src, src, some false⟩

private def encode : Span → Json
  | .text t => Json.mkObj [("kind", "text"), ("raw", units t.raw),
      ("text", units t.text), ("escaped", toJson t.escaped)]
  | .atom k src => Json.mkObj [("kind", k), ("raw", units src)]

private def cuts (src : Text) : List (String × Json) :=
  [("src", units src), ("cuts", toJson ((List.range (src.length + 2)).map (lastWord src)))]

-- The caller supplies an already parsed suffix. The active source begins
-- just after a retained strong token. Use numeric units for split pairs.
private def emit (src : Text) (tail : Text → List Span) (tags := false) : IO Unit := do
  let atWord := lastWord src src.length
  let pending := src.drop atWord
  let head : Option State := if atWord == 0 then none
    else some ⟨src.take atWord, pending, some false⟩
  let suffix := tail pending
  let input := suffix.flatMap Span.raw
  unless pending.isPrefixOf input do
    throw (IO.userError "Unrelated suffix fixture")
  let old := [Span.atom "strong" (bmp "**Hold**"), text src]
  let output := replay old 1 head suffix
  let sameText : Option Bool := match head, suffix, output with
    | some _, .text first :: _, some _ => some (first.text == first.raw)
    | _, _, _ => none
  IO.println (Json.mkObj (cuts src ++ [
    ("chunk", units (input.drop pending.length)), ("tags", toJson tags),
    ("sameText", toJson sameText),
    ("output", toJson (output.map (·.map encode)))])).compress

private def mixed (pending : Text) : List Span :=
  [text (pending ++ bmp "_id "), .atom "strong" (bmp "**Bold**"),
    text (bmp " and "), .atom "em" (bmp "*em*")]

def main : IO Unit := do
  for sep in bmp "，。、：；！？（）《》“” \nX." do
    for follow in [bmp "A", bmp "中", bmp "w", bmp "W", [0xfe00], [0xfe0f],
        [0xfe10], [0xd83d, 0xde00], [0xd83d], [0xde00]] do
      emit (bmp " Access" ++ [sep] ++ follow ++ bmp "end") mixed
    -- Isolate the pair predicate from Markdown detection and indentation.
    for blocked in bmp " \t\\`[*_~<　" ++ [0x2028, 0x2029] do
      IO.println (Json.mkObj (cuts [65, 32, 66, sep, blocked, 67])).compress
  for short in [[], [32], [0xd800]] do
    IO.println (Json.mkObj (cuts short)).compress
  emit (bmp ":start") mixed
  emit (bmp " reader") fun pending => [.atom "link" (pending ++ bmp "@example.org")]
  for src in [" a b", " A & b"] do
    -- Before the semicolon the reference is literal even with an ampersand
    -- in the head. Completing it requires decoding or declining the replay.
    emit (bmp src) fun pending => [text (pending ++ bmp " &#65")]
    emit (bmp src) fun pending =>
      [.text ⟨pending ++ bmp " &#65;", pending ++ bmp " A", some false⟩]
  emit (bmp " Access <") (fun pending => [.atom "pending" (pending ++ bmp "refer")]) true
  emit (bmp " Access") (fun pending => [text (pending ++ bmp " then "),
    .atom "tag" (bmp "<stock>ABC</stock>"), text (bmp " and "), .atom "pending" (bmp "<ref")]) true
