import Lean
import Incremental.Lists

/-! The laws in `Lists.Laws`, for texts of its own and for the items that the consumer reads with Marked. -/
open Lean Incremental

private abbrev Text := Whole.Text
private def units (s : String) : Text := s.toList.map fun c => c.val.toUInt16
private def string (t : Text) := String.ofList (t.map fun u => Char.ofNat u.toNat)

private def sequences (pieces : List String) : Nat → List (List String)
  | 0 => [[]]
  | n + 1 => [] :: pieces.flatMap fun p => (sequences pieces n).map (p :: ·)
private def texts (pieces : List String) (n : Nat) := (sequences pieces n).map String.join

private def unicode : Plain.Unicode where
  letter c := (65 ≤ c && c ≤ 90) || (97 ≤ c && c ≤ 122) || c == 233
  mark c := c == 769
  number c := 48 ≤ c && c ≤ 57

private def emit (law : String) (rows : Array Json) : IO Unit :=
  IO.println (Json.mkObj [("law", law), ("rows", Json.arr rows)]).compress

/-- What the law `grow` says about an item with this raw and text: how its text goes on, the source
of it, the spaces below, and the number of the list. -/
private def grow (raw text delta : Text) : Option Json := do
  let more := ItemBody.trim delta
  let out ← ItemBody.project (LastItem.width raw) 0 more.body
  if LastItem.grows raw && !delta.contains 9 && !LastItem.isRule (raw ++ delta) &&
      !LastItem.boxed (text ++ out) && LastItem.quiet raw (text ++ out) then
    some (Json.arr #[string out, string more.body, string more.spaces, string (Lists.tailRaw more.spaces),
      toJson (LastItem.number raw)])
  else none

partial def main : IO Unit := do
  let mut quotes := #[]
  for s in texts ["a", " ", "\n>", "\n> ", "- ", "    ", "`", "```", "# ", "> ", "|", "\n> |-|", "---", "\n",
      "<div>", "1. ", "\u00a0"] 4 do
    let raw := ">" ++ s
    if let some (_, text) := QuoteLines.scan .first (units raw) then
      quotes := quotes.push (toJson [raw, string text])
  emit "quote" quotes
  let lines := texts ["a", " ", "é", "*", "_", "`", "1", ".", "[k]", "[", "[x] ", "[\u00a0] ", "-", "~", "\\", "&", "|", "#"] 3
  let mut firsts := #[]
  let mut seconds := #[]
  for s in lines do
    let text := units s
    if Quick.prose unicode text && !text.any (fun u => u == 10 || u == 60) &&
        !text.head?.any BlockCuts.space && !text.getLast?.any BlockCuts.space && !LastItem.boxed text then
      firsts := firsts.push (toJson s)
    if Quick.word unicode text && text.all fun u => !(u == 10 || u == 60 || u == 91) then
      seconds := seconds.push (toJson s)
  emit "first" firsts
  emit "second" seconds
  let input ← IO.getStdin
  let mut grown := #[]
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? (α := List String) with
    | .ok [raw, text, delta] =>
      grown := grown.push ((grow (units raw) (units text) (units delta)).getD Json.null)
    | _ => throw (IO.userError line)
  emit "grow" grown
