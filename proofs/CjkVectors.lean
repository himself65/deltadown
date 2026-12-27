import Lean
import Incremental.Cjk

open Lean Incremental.Cjk

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def units (xs : Text) := toJson (xs.map UInt16.toNat)

private def emit (kind : Kind) (contained : Bool) (token raw : String) (right : Text) : IO Unit := do
  let fixed := bmp ("前" ++ raw)
  let start := fixed ++ right
  let ok := accept kind contained start fixed.length
  let pending := if ok then right else start
  IO.println (Json.mkObj [
    ("token", toJson token), ("raw", toJson raw), ("start", units start),
    ("accepted", toJson ok), ("pending", units pending)]).compress

def main : IO Unit := do
  let letters : List UInt16 := [0x3041, 0x3096, 0x30a1, 0x30fa, 0x3400,
    0x4dbf, 0x4e00, 0x9fff, 0xac00, 0xd7a3]
  -- Include a split surrogate pair, full emoji, punctuation, Latin,
  -- a combining mark, Yijing symbols, and an absent right neighbour.
  let excluded : List Text := [[], [0xd83d], [0xd83d, 0xdca1], [0x3002],
    [0xff0c], [0x61], [0xe9], [0x3099], [0x4dc0], [0x4dff]]
  for (kind, name, raw) in [
      (Kind.strong, "strong", "**重**"), (.em, "em", "*重*"), (.em, "em", "***重***"),
      (.del, "del", "~~重~~"), (.codespan, "codespan", "`重`"),
      (.codespan, "codespan", "``x`中``"), (.strong, "strong", "**甲 www.x.io 乙**")] do
    for right in letters.map (fun u => [u]) ++ excluded do
      emit kind true name raw right
  emit .strong false "strong" "**甲 _乙_ 丙**" (bmp "中")
  for (name, raw) in [("escape", "\\*"), ("link", "[重](/log)"), ("html", "<b>")] do
    emit .other true name raw (bmp "中")
