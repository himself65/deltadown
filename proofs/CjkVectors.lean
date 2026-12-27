import Lean
import Incremental.Cjk

open Lean Incremental.Cjk

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def units (xs : Text) := toJson (xs.map UInt16.toNat)

private def emit (kind : Kind) (contained : Bool) (token raw : String) (right : Text)
    (left := "前") (original := true) : IO Unit := do
  let fixed := bmp (left ++ raw)
  let start := fixed ++ right
  let ok := accept kind contained start fixed.length
  let settled := Incremental.Settles.accept contained fixed right
  let pending := if settled then right else start
  IO.println (Json.mkObj [
    ("token", toJson token), ("raw", toJson raw), ("start", units start),
    ("original", toJson original), ("settled", toJson settled),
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
  -- The original letter fixtures above still exercise their stricter rule.
  unless (Incremental.Settles.observe [10, 0xd83d]).isNone &&
      Incremental.Settles.observe [10, 0xd83d, 0xdca1] == some [10, 0xd83d, 0xdca1] do
    throw (IO.userError "invalid surrogate boundary after LF")
  for right in [[], [0xd800], [0xdfff], [0xd800, 97], [0xd800, 0xdc00],
      [0xdbff, 0xdfff], [9], [0x2000], [0x3000], [0xfeff], [32], [33],
      [42], [60], [91], [92], [95], [96], [126]] do
    emit .strong true "strong" "**重**" right "前" false
  -- The underscore can belong to a longer local part of an email.
  for (kind, name, raw) in [(Kind.em, "em", "_a_"), (.strong, "strong", "__a__"),
      (.em, "em", "___a___")] do
    for right in [bmp ".", bmp "+", bmp "-", bmp "@", bmp "!", bmp "。",
        [0xd83d, 0xdca1]] do
      emit kind true name raw right "." false
