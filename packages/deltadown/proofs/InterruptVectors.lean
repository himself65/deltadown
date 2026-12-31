import Lean
import Incremental.Interrupt

open Lean Incremental.Interrupt
open Incremental.BlockCuts (Text)

private def bmp (s : String) : Text := s.toList.map (fun c => c.val.toUInt16)
private def name : Above → String
  | .paragraph => "paragraph"
  | .list => "list"
  | .table => "table"
  | .heading => "heading"
  | .hr => "hr"
  | .code => "code"
  | .other => "other"

-- The consumer independently verifies the observed top-level boundary.
private def emit (above : Above) (raw next : String) (table := false)
    (gap := "") (more := ["x", " more", "\nNext", "\n---", "\n\nDone"])
    (changes := false) : IO Unit := do
  let before := bmp (raw ++ gap)
  let accepted := accept above table before (bmp next)
  if accepted && changes then throw (IO.userError "Unsafe counterexample")
  let mut tail := next
  for chunk in more do
    tail := tail ++ chunk
    if accepted && !accept above table before (bmp tail) then
      throw (IO.userError "The witness disappeared")
  IO.println (Json.mkObj [
    ("above", toJson (name above)), ("raw", toJson raw), ("gap", toJson gap),
    ("next", toJson next), ("table", toJson table), ("more", toJson more),
    ("accepted", toJson accepted), ("changes", toJson changes)]).compress

def main : IO Unit := do
  for (above, raw) in [(Above.paragraph, "a\nb\n"), (.list, "10) List\n"),
      (.table, "|A|\n|-|\n|v|\n"), (.heading, "Title\n===\n"), (.hr, "---\n"),
      (.code, "    code\n")] do
    for next in ["# ", "#\t", "###\n", "   ###### Title", "  ##\tTitle\n", "~~~\n", "  ~~~~x`\n",
        " ```js\n", "   ```` js\n", "- **A", "  * __A", "   + *_*B", "  1.    C", "- [id]"] do
      emit above raw next
  for gap in ["\n \n", "\n\t\n"] do
    emit .paragraph "a" "# Heading\n" (gap := gap)
    emit .list "- A" "2) **B**" (gap := gap)
  -- Same ordered status but a different marker tests the number rule
  -- independently of the separate rule for adjacent lists.
  for next in ["0) A", "2) x", "11) ***", "  2) :", "   123456789) -", "09)   文"] do
    emit .list "10. A\n" next
  for next in ["|A|\n|-|\n", "A\n-|\n", "  A|B\n  :--|--:\n", "A | B\n| - | - |\n",
      "Header\n|:-|\nrow"] do
    emit .paragraph "a\n" next true
  -- A shape alone is insufficient. Here the second token is a list.
  emit .paragraph "a\n" "2. header\n|-|\n"
  for next in ["- -", "- ***", "- \tB", "- ****x"] do
    emit .paragraph "a\n" next
  -- In every negative control the very next write changes the first
  -- token, although Marked can see a separate block at this prefix.
  -- Before Marked 18.4.5 a line separator turned this heading back into text.
  emit .paragraph "a\n" "# A" (more := ["\u2028x"])
  emit .paragraph "a\n" "|H|\n|-|" true (more := ["x"]) (changes := true)
  emit .paragraph "a\n" "```x" (more := ["`"]) (changes := true)
  -- Isolating this table lets a late definition erase the interruption.
  emit .paragraph "a\n" "[\n-|\n" true (more := ["]:>"])
  -- These headers are rows only because they cannot interrupt the paragraph.
  for header in ["    A", "\tA", "<b>A</b>", "[A"] do
    emit .paragraph "a\n" (header ++ "\n-|\n") true
