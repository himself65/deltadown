import Lean
import Incremental.Lists

/-! The insides of quotes and items, for the laws in `Lists.Laws`. -/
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

private def emit (law : String) (mark : String) (rows : Array Json) : IO Unit :=
  IO.println (Json.mkObj [("law", law), ("mark", mark), ("rows", Json.arr rows)]).compress

def main : IO Unit := do
  let mut quotes := #[]
  for s in texts ["a", " ", "\n>", "\n> ", "- ", "    ", "`", "```", "# ", "> ", "|", "\n> |-|", "---", "\n",
      "<div>", "1. ", "\u00a0"] 4 do
    let raw := ">" ++ s
    if let some (_, text) := QuoteLines.scan .first (units raw) then
      quotes := quotes.push (toJson [raw, string text])
  emit "quote" "" quotes
  for mark in ["- ", "1. ", " *  ", "+    ", "-     ", "123) "] do
    if Lists.marker (units mark) then
      let indent := String.ofList (List.replicate mark.length ' ')
      let mut bodies := #[]
      for s in texts ["a", " ", "\n" ++ indent, "\n", "- b", "1. ", "```", "# h", "> q", "*", "_", "-", "[x]",
          "[\u00a0]", "[k]", "|", "|-|", "    ", "<div>"] 4 do
        let src := units s
        if let some state := ItemBody.full mark.length src then
          if src.head?.any (fun u => !BlockCuts.space u) && !Lists.undecided state.text then
            bodies := bodies.push (toJson [s, string state.outer.body, string state.text,
              string state.outer.spaces, string (Lists.tailRaw state.outer.spaces)])
      emit "body" mark bodies
  let lines := texts ["a", " ", "é", "*", "_", "`", "1", ".", "[k]", "[", "[x] ", "[\u00a0] ", "-", "~", "\\", "&", "|", "#"] 3
  let mut firsts := #[]
  let mut seconds := #[]
  for s in lines do
    let text := units s
    if Quick.prose unicode text && !text.any (fun u => u == 10 || u == 60) &&
        !text.head?.any BlockCuts.space && !text.getLast?.any BlockCuts.space && !Lists.undecided text then
      firsts := firsts.push (toJson s)
    if Quick.word unicode text && text.all fun u => !(u == 10 || u == 60 || u == 91) then
      seconds := seconds.push (toJson s)
  emit "first" "" firsts
  emit "second" "" seconds
