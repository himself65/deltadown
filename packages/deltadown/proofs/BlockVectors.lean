import Lean
import Incremental.Blocks

/-! Simple blocks and lists of tasks, for the laws in `Blocks.Laws`. -/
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

private def fields (f : Loose.Fields) : Json := Json.arr #[string f.raw, string f.text,
  string f.childRaw, string f.childText, string f.checkbox, toJson f.checked, string f.literal]

def main : IO Unit := do
  let mut titles := #[]
  let mut quotes := #[]
  for s in texts ["a", " ", "#", "*", "_", "`", "[k]", "\\", "é", "-", "1.", "\t", "\u00a0", "\n", "\u2028", "|", "&amp;", ">"] 4 do
    for marks in ["#", "## ", "###### ", "####### "] do
      let line := units (marks ++ s)
      if Blocks.title line then
        titles := titles.push (toJson [marks ++ s, string (Blocks.titleText line)])
    let line := units ("> " ++ s)
    if Blocks.quoted unicode line then quotes := quotes.push (toJson s)
  emit "title" titles
  emit "quote" quotes
  let mut pipes := #[]
  for s in texts ["a", " ", "|", "-", ":", "/", "#", ">", "1.", "]", "&", "é", "www", ".", "mailto:", "http", "\t", "\u00a0", "=", "*"] 4 do
    if Blocks.pipeLine (units ("|" ++ s)) then pipes := pipes.push (toJson ("|" ++ s))
  emit "pipe" pipes
  let mut rows : List Tasks.Row := []
  for mark in [Tasks.Mark.blank, .lower, .upper] do
    for s in ["a", "b c", "é, 1", "x-(y)", "a ", "1", "www.x"] do
      if Blocks.literal unicode (units s) then rows := ⟨mark, units s⟩ :: rows
  let mut tasks := #[]
  for bullet in ["-", "*", "+"] do
    let b := (units bullet).headD 0
    for last in rows do
      for before in ([[]] : List (List Loose.Followed)) ++ (rows.flatMap fun r =>
          [[⟨r, false⟩], [⟨r, true⟩], [⟨r, false⟩, ⟨last, true⟩], [⟨last, true⟩, ⟨r, false⟩]]) do
        let mode := Loose.mode before
        tasks := tasks.push (Json.arr #[string (Loose.source b before last), toJson mode,
          Json.arr ((Loose.render b mode before last).map fields).toArray])
  emit "tasks" tasks
  -- Rows of tasks with nested bullets. The consumer puts them together.
  let mut parents := #[]
  let mut ends := #[]
  for s in texts ["- [ ] a", "- [x] b *c*", "* [X] d", "\n", "\n  - e", "\n  * f `g`", "- [", "] ", "-", "- h", "  ",
      " ", "\n  - [ ] i", "x"] 5 do
    if Blocks.parent unicode (units s) then parents := parents.push (toJson s)
    else if Blocks.incomplete (units s) then ends := ends.push (toJson s)
  -- A marker in the first column of the body comes after the checkbox.
  for body in ["**Week 1:** plan", "**第 1 周**：检查", "`code`", "*open", "~~text~~", "9", "1. a",
      "* list", "---", "~~~", "> quote", "# title", "  "] do
    for bullet in ["-", "*", "+"] do
      for mark in [" ", "x", "X"] do
        for ending in ["", "\n", "\n\n", "\n  - child", "\n  - child\n"] do
          let s := bullet ++ " [" ++ mark ++ "] " ++ body ++ ending
          unless Blocks.parent unicode (units s) do throw (IO.userError s)
          parents := parents.push (toJson s)
  for body in ["", "[a](/b)", "<b>", "**a**\n  - *b*", "**a**\n  - [ ] b"] do
    if Blocks.parent unicode (units ("- [ ] " ++ body)) then throw (IO.userError body)
  emit "parent" parents
  emit "incomplete" ends
